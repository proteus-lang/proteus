#!/usr/bin/env bash
# =======================================================================
# Real proteus-cc.wasm C99 Compiler & Checked LIR VM E2E Suite (#1237)
# Verifies:
#   - Group 1: WebAssembly.validate, <= 4 imports, < 7.5 MiB budget
#   - Group 2: printf/puts/putchar + fib(10), exit(42), built-in virtual
#              headers (<alloca.h>, <stdatomic.h>, <sys/stat.h>)
#   - Group 3: Structs, pointers, malloc/free, qsort, <math.h> IEEE-754
#   - Group 4: Shadow Memory UAF & OOB traps + Fuel exhaustion trap
#   - Group 5: 2-stage codegen preview (#!mode=lir -> proteus-codegen-preview.wasm)
#   - Group 6: Security & boundary negatives (CWE-20, CWE-22 #include,
#              CWE-400 32 KiB input cap & 64 KiB stdout truncation, empty input)
# =======================================================================
set -euo pipefail

WASM_PATH="${1:-build/proteus-cc.wasm}"
PREVIEW_WASM="${2:-build/proteus-codegen-preview.wasm}"
if [ ! -f "$WASM_PATH" ]; then
  echo "FAIL: $WASM_PATH not found (run: make wasm-cc)" >&2
  exit 1
fi
if [ ! -f "$PREVIEW_WASM" ]; then
  echo "FAIL: $PREVIEW_WASM not found (run: make wasm-codegen-preview)" >&2
  exit 1
fi

WASM_PATH="$WASM_PATH" PREVIEW_WASM="$PREVIEW_WASM" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";

const hostCode = fs.readFileSync("site/proteus-wasm-host.js", "utf8");
const { createProteusHost } = await import(
  "data:text/javascript;base64," + Buffer.from(hostCode).toString("base64")
);

const bytes = fs.readFileSync(process.env.WASM_PATH);
const previewBytes = fs.readFileSync(process.env.PREVIEW_WASM);
const MAX_BYTES = Math.floor(7.5 * 1024 * 1024);
const ALLOWED_IMPORTS = new Set([
  "env.proteus_host_write",
  "env.proteus_host_read",
  "env.proteus_host_clock_ns",
  "env.proteus_host_io",
]);

console.log("=== [1/6] Artifact size, validation & import whitelist ===");
assert.ok(WebAssembly.validate(bytes), "proteus-cc.wasm failed WebAssembly.validate");
assert.ok(bytes.byteLength < MAX_BYTES, `binary too large: ${bytes.byteLength} >= ${MAX_BYTES}`);
const mod = await WebAssembly.compile(bytes);
const imps = WebAssembly.Module.imports(mod);
assert.ok(imps.length <= 4, `expected <= 4 imports, got ${imps.length}`);
for (const imp of imps) {
  const key = `${imp.module}.${imp.name}`;
  assert.ok(imp.kind === "function" && ALLOWED_IMPORTS.has(key), `disallowed import: ${key}`);
}
console.log(`  [PASS] proteus-cc.wasm=${bytes.byteLength.toLocaleString()} B (${(bytes.byteLength / 1048576).toFixed(2)} MiB < 7.5 MiB), imports=${imps.length}`);

async function runCC(stdin, maxOutputBytes = 1024 * 1024) {
  const h = createProteusHost({ stdin, maxOutputBytes });
  const t0 = performance.now();
  const inst = await WebAssembly.instantiate(mod, h.imports);
  h.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  const ms = Math.round((performance.now() - t0) * 100) / 100;
  return { rc, out: h.getStdout(), err: h.getStderr(), ms };
}

console.log("=== [2/6] stdio (printf/puts/putchar), exit(42) & 24 built-in virtual headers ===");
const helloSrc = `#include <stdio.h>
int fib(int n) { return n <= 1 ? n : fib(n - 1) + fib(n - 2); }
int main(void) {
  int f = fib(10);
  puts("Hello C99!");
  printf("fib(10)=%d\\n", f);
  putchar(65);
  return f;
}`;
const r1 = await runCC(`#!mode=run\n${helloSrc}`);
assert.equal(r1.rc, 0, r1.out);
assert.ok(r1.out.startsWith("OK\n"));
const [exit1, steps1, stdout1, lir1] = r1.out.slice(3).split("\x1f");
assert.equal(exit1, "55");
assert.ok(Number(steps1) > 100);
assert.equal(stdout1, "Hello C99!\nfib(10)=55\nA");
assert.ok(lir1.includes("%lir-program"));

const rExit = await runCC(`#!mode=run\n#include <stdlib.h>\nint main(void){ exit(42); return 0; }`);
assert.equal(rExit.rc, 0);
assert.equal(rExit.out.slice(3).split("\x1f")[0], "42");

const rHdr = await runCC(`#!mode=run\n#include <alloca.h>\n#include <stdatomic.h>\n#include <sys/stat.h>\nint main(void){ atomic_int x = 7; return atomic_load(&x); }`);
assert.equal(rHdr.rc, 0, rHdr.out);
assert.equal(rHdr.out.slice(3).split("\x1f")[0], "7");
console.log(`  [PASS] printf/puts/putchar/fib(10)=55 (${r1.ms} ms), exit(42), alloca/stdatomic/sys/stat`);

console.log("=== [3/6] Structs, pointers, malloc/free, qsort & <math.h> ===");
const structSrc = `#include <stdio.h>
#include <stdlib.h>
typedef struct { int key; int val; } Pair;
static int cmp_pair(const void *a, const void *b) {
  return ((const Pair *)a)->key - ((const Pair *)b)->key;
}
int main(void) {
  Pair *arr = (Pair *)malloc(4 * sizeof(Pair));
  arr[0].key = 30; arr[0].val = 3;
  arr[1].key = 10; arr[1].val = 1;
  arr[2].key = 40; arr[2].val = 4;
  arr[3].key = 20; arr[3].val = 2;
  qsort(arr, 4, sizeof(Pair), cmp_pair);
  printf("%d,%d,%d,%d\\n", arr[0].val, arr[1].val, arr[2].val, arr[3].val);
  int sum = arr[0].val + arr[1].val + arr[2].val + arr[3].val;
  free(arr);
  return sum;
}`;
const rStruct = await runCC(`#!mode=run\n${structSrc}`);
assert.equal(rStruct.rc, 0, rStruct.out);
assert.ok(rStruct.out.startsWith("OK\n"));
const [exitS, , stdoutS] = rStruct.out.slice(3).split("\x1f");
assert.equal(exitS, "10");
assert.equal(stdoutS, "1,2,3,4\n");

const mathSrc = `#include <stdio.h>
#include <math.h>
int main(void) {
  double s = sqrt(16.0);
  double h = hypot(3.0, 4.0);
  double c = cos(0.0);
  double p = pow(2.0, 5.0);
  printf("%g/%g/%g/%d\\n", s, h, c, (int)(p + 0.5));
  return (int)(s + h + c + 0.5);
}`;
const rMath = await runCC(`#!mode=run\n${mathSrc}`);
assert.equal(rMath.rc, 0, rMath.out);
const [exitM, , stdoutM] = rMath.out.slice(3).split("\x1f");
assert.equal(exitM, "10");
assert.ok(stdoutM.startsWith("4") && stdoutM.endsWith("/32\n"), `unexpected math stdout: ${stdoutM}`);
console.log("  [PASS] struct/malloc/free/qsort (1,2,3,4 -> 10) & <math.h> (exit=10, " + stdoutM.trim() + ")");

console.log("=== [4/6] Shadow Memory UAF/OOB traps & Fuel exhaustion ===");
const rUaf = await runCC(`#!mode=run\n#include <stdlib.h>\nint main(void){ int *p = malloc(sizeof(int)); *p = 42; free(p); return *p; }`);
assert.equal(rUaf.rc, 0);
assert.ok(rUaf.out.startsWith("TRAP\n"), `UAF should trap: ${rUaf.out}`);
assert.ok(rUaf.out.includes("use-after-free"));

const rOob = await runCC(`#!mode=run\n#include <stdlib.h>\nint main(void){ int *p = malloc(4); return p[1]; }`);
assert.equal(rOob.rc, 0);
assert.ok(rOob.out.startsWith("TRAP\n"), `OOB should trap: ${rOob.out}`);

const rFuel = await runCC(`#!mode=run\n#!fuel=500\nint main(void){ while (1) {} return 0; }`);
assert.equal(rFuel.rc, 0);
assert.ok(rFuel.out.startsWith("TRAP\n") && rFuel.out.includes("out-of-fuel"), `Fuel should trap: ${rFuel.out}`);
console.log("  [PASS] UAF trap, OOB redzone trap, and Fuel exhaustion trap verified");

console.log("=== [5/6] 2-stage codegen preview (#!mode=lir -> proteus-codegen-preview.wasm) ===");
const rLir = await runCC(`#!mode=lir\nint add2(int a, int b) { return a + b; }\nint main(void) { return add2(3, 4); }`, 2 * 1024 * 1024);
assert.equal(rLir.rc, 0, rLir.out);
assert.ok(rLir.out.startsWith("LIR\n"));
const fullLir = rLir.out.slice(4);
const cgMod = await WebAssembly.compile(previewBytes);
for (const [target, marker] of [
  ["x86-64", ".intel_syntax"],
  ["aarch64", "add2"],
  ["c", "add2"],
  ["scheme", "fn_add2"],
  ["scheme-high", "fn_add2"],
]) {
  const h = createProteusHost({
    stdin: `#!target=${target}\n#!mode=lir\n#!gc=c-tu\n${fullLir}`,
    maxOutputBytes: 512 * 1024,
  });
  const inst = await WebAssembly.instantiate(cgMod, h.imports);
  h.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  const out = h.getStdout();
  assert.equal(rc, 0, `2-stage ${target} failed: ${out.slice(0, 200)}`);
  assert.ok(out.startsWith("OK\n") && out.includes(marker), `2-stage ${target} missing ${marker}`);
  const [txt] = out.slice(3).split("\x1f");
  if (target === "scheme-high") {
    assert.ok(!txt.includes("*scm-mem*"), `2-stage scheme-high should lift add2 without *scm-mem*: ${txt.slice(0, 300)}`);
  }
  console.log(`  [PASS] 2-stage c99 -> ${target} (${txt.length.toLocaleString()} B)`);
}

console.log("=== [6/6] Security & boundary negatives (CWE-20 / CWE-22 / CWE-400) ===");
for (const [label, stdin, expectSub] of [
  ["bad mode", "#!mode=evil\nint main(void){return 0;}", "unsupported C99 mode"],
  ["bad fuel", "#!fuel=abc\nint main(void){return 0;}", "invalid fuel value"],
  ["bad sanitize", "#!sanitize=9\nint main(void){return 0;}", "invalid sanitize flag"],
  ["CWE-22 include escape", "#include \"../../../etc/passwd\"\nint main(void){return 0;}", "Include file not found"],
  ["oversized input", "a".repeat(33000), "32 KiB"],
  ["empty input", "   \n", "empty C99 input"],
]) {
  const r = await runCC(stdin);
  assert.equal(r.rc, -1, `${label} should fail`);
  assert.ok(r.out.includes(expectSub), `${label} expected "${expectSub}", got ${JSON.stringify(r.out)}`);
}

// 64 KiB stdout truncation (CWE-400)
const spamSrc = `#include <stdio.h>
int main(void) {
  for (int i = 0; i < 1200; i++) {
    puts("012345678901234567890123456789012345678901234567890123456789012");
  }
  return 0;
}`;
const rSpam = await runCC(`#!mode=run\n#!fuel=2000000\n${spamSrc}`);
assert.equal(rSpam.rc, 0, rSpam.out.slice(0, 200));
assert.ok(rSpam.out.startsWith("OK\n"));
const [, , spamOut] = rSpam.out.slice(3).split("\x1f");
assert.ok(spamOut.includes("truncated at 64 KiB"), "expected 64 KiB stdout truncation notice");
assert.ok(spamOut.length <= 65536 + 128);
console.log(`  [PASS] CWE-20/CWE-22/CWE-400 negatives + 64 KiB stdout truncation (${spamOut.length.toLocaleString()} B)`);
console.log("PASS: test_proteus_cc_wasm_e2e (all 6 groups verified)");
'
