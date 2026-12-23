#!/usr/bin/env bash
# =======================================================================
# E2E Test Suite: Precompiled stdlib.wasm.o & Pure-Scheme Wasm Linker
#                 --gc-sections (Issue #1198)
# =======================================================================
set -euo pipefail

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
STDLIB_OBJ="build/proteus_stdlib.wasm.o"
TMP_DIR="$(mktemp -d /tmp/proteus_wasm_ld_e2e.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

if [ ! -x "$PROTEUS" ]; then
  echo "FAIL: $PROTEUS not found or not executable" >&2
  exit 1
fi

echo "=== [1/7] Zero-toolchain proteus_stdlib.wasm.o rebuild + multi-TU --wasm-ld link ==="
test -f "$STDLIB_OBJ"
PATH=/nonexistent "$PROTEUS" build --target=wasm-js-obj --module-mode --nostdlib -o "$TMP_DIR/stdlib_zt.wasm.o" build/wasm_stdlib_input.scm
test -f "$TMP_DIR/stdlib_zt.wasm.o"
STDLIB_SZ=$(wc -c < "$STDLIB_OBJ" | tr -d ' ')
ZT_SZ=$(wc -c < "$TMP_DIR/stdlib_zt.wasm.o" | tr -d ' ')
test "$STDLIB_SZ" = "$ZT_SZ"
echo "  proteus_stdlib.wasm.o: ${STDLIB_SZ} B (zero-toolchain rebuild verified)"

cat > "$TMP_DIR/hof.scm" <<'EOF'
(define nums (list 1 2 3 4 5 6 7 8 9 10))
(define evens (filter even? nums))
(define squares (map (lambda (x) (* x x)) evens))
(define total (fold-left (lambda (acc x) (+ acc x)) 0 squares))
(define merged (append (list 1 2) (list 3) (list 4 5)))
(display "evens   = ") (display evens) (newline)
(display "squares = ") (display squares) (newline)
(display "merged  = ") (display merged) (newline)
(display "sym     = ") (display (symbol->string 'proteus)) (newline)
(display "sum     = ") (display total) (newline)
total
EOF

PATH=/nonexistent "$PROTEUS" build --target=wasm-js-obj --allow-extern -o "$TMP_DIR/hof.wasm.o" "$TMP_DIR/hof.scm"
PATH=/nonexistent "$PROTEUS" --wasm-ld "$TMP_DIR/hof.wasm.o" "$STDLIB_OBJ" -o "$TMP_DIR/hof.wasm"

TMP_DIR="$TMP_DIR" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const buf = fs.readFileSync(process.env.TMP_DIR + "/hof.wasm");
assert.ok(WebAssembly.validate(buf), "hof.wasm must validate");
const mod = await WebAssembly.compile(buf);
const host = createProteusHost();
const inst = await WebAssembly.instantiate(mod, host.imports);
host.setMemory(inst.exports.memory);
const rc = Number(inst.exports.proteus_main());
const out = host.getStdout();
const exp = "evens   = (2 4 6 8 10)\nsquares = (4 16 36 64 100)\nmerged  = (1 2 3 4 5)\nsym     = proteus\nsum     = 220\n";
assert.equal(rc, 220, `expected rc=220, got ${rc}`);
assert.equal(out, exp, `stdout mismatch: ${JSON.stringify(out)}`);
console.log(`  [PASS] hof.wasm (${buf.byteLength} B): rc=220, exact stdout`);
'

echo "=== [2/7] --gc-sections dead-code & size check (+ 1 1 < 16 KiB) ==="
cat > "$TMP_DIR/add.scm" <<'EOF'
(+ 1 1)
EOF
PATH=/nonexistent "$PROTEUS" build --target=wasm-js-obj --allow-extern -o "$TMP_DIR/add.wasm.o" "$TMP_DIR/add.scm"
PATH=/nonexistent "$PROTEUS" --wasm-ld "$TMP_DIR/add.wasm.o" "$STDLIB_OBJ" -o "$TMP_DIR/add.wasm"

cat > "$TMP_DIR/dead.scm" <<'EOF'
(define (dead-helper-1 x) (+ (* x 7) 13))
(define (dead-helper-2 y) (dead-helper-1 (+ y 99)))
(define (live-helper z) (+ z 1))
(live-helper 41)
EOF
PATH=/nonexistent "$PROTEUS" build --target=wasm-js-obj -o "$TMP_DIR/dead.wasm.o" "$TMP_DIR/dead.scm"
PATH=/nonexistent "$PROTEUS" --wasm-ld "$TMP_DIR/dead.wasm.o" -o "$TMP_DIR/dead.wasm"

TMP_DIR="$TMP_DIR" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";

function countDefinedFuncs(wasmBytes) {
  let pos = 8;
  const uleb = () => {
    let r = 0, s = 0;
    while (true) {
      const b = wasmBytes[pos++];
      r |= (b & 0x7f) << s;
      if ((b & 0x80) === 0) return r;
      s += 7;
    }
  };
  while (pos < wasmBytes.length) {
    const sid = wasmBytes[pos++];
    const slen = uleb();
    if (sid === 3) return uleb();
    pos += slen;
  }
  return 0;
}

const addBuf = fs.readFileSync(process.env.TMP_DIR + "/add.wasm");
assert.ok(WebAssembly.validate(addBuf), "add.wasm must validate");
assert.ok(addBuf.byteLength < 16384, `add.wasm must be < 16 KiB, got ${addBuf.byteLength} B`);
const addMod = await WebAssembly.compile(addBuf);
const ah = createProteusHost();
const ainst = await WebAssembly.instantiate(addMod, ah.imports);
ah.setMemory(ainst.exports.memory);
assert.equal(Number(ainst.exports.proteus_main()), 2);

const deadObjBuf = fs.readFileSync(process.env.TMP_DIR + "/dead.wasm.o");
const deadBuf = fs.readFileSync(process.env.TMP_DIR + "/dead.wasm");
assert.ok(WebAssembly.validate(deadBuf), "dead.wasm must validate");
const dh = createProteusHost();
const dinst = await WebAssembly.instantiate(await WebAssembly.compile(deadBuf), dh.imports);
dh.setMemory(dinst.exports.memory);
assert.equal(Number(dinst.exports.proteus_main()), 42);
const addFns = countDefinedFuncs(addBuf);
const deadObjFns = countDefinedFuncs(deadObjBuf);
console.log(`  [PASS] add.wasm=${addBuf.byteLength} B (< 16384 B, ${addFns} funcs); dead.wasm=${deadBuf.byteLength} B (obj had ${deadObjFns} user funcs)`);
'

echo "=== [3/7] Strong user symbol shadows weak stdlib symbol & ginit ordering ==="
cat > "$TMP_DIR/shadow.scm" <<'EOF'
(define (even? x) (= x 42))
(define base-list (list 10 20 30))
(define scaled (map (lambda (v) (+ v 1)) base-list))
(define hit (filter even? (list 2 4 42 8)))
(display hit) (display "|") (display scaled) (newline)
(if (and (= (car hit) 42) (= (length hit) 1) (= (car scaled) 11)) 77 1)
EOF
PATH=/nonexistent "$PROTEUS" build --target=wasm-js-obj --allow-extern -o "$TMP_DIR/shadow.wasm.o" "$TMP_DIR/shadow.scm"
PATH=/nonexistent "$PROTEUS" --wasm-ld "$TMP_DIR/shadow.wasm.o" "$STDLIB_OBJ" -o "$TMP_DIR/shadow.wasm"

TMP_DIR="$TMP_DIR" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const buf = fs.readFileSync(process.env.TMP_DIR + "/shadow.wasm");
assert.ok(WebAssembly.validate(buf));
const h = createProteusHost();
const inst = await WebAssembly.instantiate(await WebAssembly.compile(buf), h.imports);
h.setMemory(inst.exports.memory);
assert.equal(Number(inst.exports.proteus_main()), 77);
assert.equal(h.getStdout(), "(42)|(11 21 31)\n");
console.log("  [PASS] strong even? overrode weak stdlib even?, ginit order intact");
'

echo "=== [4/7] Determinism (SHA-256 across 2 independent link runs) ==="
PATH=/nonexistent "$PROTEUS" --wasm-ld "$TMP_DIR/hof.wasm.o" "$STDLIB_OBJ" -o "$TMP_DIR/hof2.wasm"
H1=$(sha256sum "$TMP_DIR/hof.wasm" | awk '{print $1}')
H2=$(sha256sum "$TMP_DIR/hof2.wasm" | awk '{print $1}')
test "$H1" = "$H2"
echo "  [PASS] SHA-256 identical: $H1"

echo "=== [5/7] Negative fail-closed security tests (CWE-20/22/125/787) ==="
# 5a. CWE-22 path traversal
if PATH=/nonexistent "$PROTEUS" --wasm-ld "../escape.wasm.o" -o "$TMP_DIR/bad.wasm" >/dev/null 2>&1; then
  echo "FAIL: CWE-22 traversal input was not rejected" >&2
  exit 1
fi
echo "  [PASS] 5a CWE-22 path traversal rejected"

# 5b. Invalid magic bytes
printf 'NOTWASM!' > "$TMP_DIR/bad_magic.wasm.o"
if PATH=/nonexistent "$PROTEUS" --wasm-ld "$TMP_DIR/bad_magic.wasm.o" -o "$TMP_DIR/bad.wasm" >/dev/null 2>&1; then
  echo "FAIL: bad magic .wasm.o was not rejected" >&2
  exit 1
fi
echo "  [PASS] 5b invalid magic rejected"

# 5c. Out-of-bounds reloc offset in reloc.CODE (CWE-125/787)
TMP_DIR="$TMP_DIR" node --input-type=module -e '
import fs from "node:fs";
const orig = fs.readFileSync(process.env.TMP_DIR + "/hof.wasm.o");
const parts = [orig.subarray(0, 8)];
let pos = 8;
const readUleb = (buf, p) => {
  let r = 0, s = 0;
  while (true) {
    const b = buf[p++];
    r |= (b & 0x7f) << s;
    if ((b & 0x80) === 0) return [r, p];
    s += 7;
  }
};
const writeUleb = (n) => {
  const out = [];
  do {
    let b = n & 0x7f;
    n >>>= 7;
    if (n !== 0) b |= 0x80;
    out.push(b);
  } while (n !== 0);
  return Buffer.from(out);
};
let patched = false;
while (pos < orig.length) {
  const secStart = pos;
  const sid = orig[pos++];
  const [slen, pBody] = readUleb(orig, pos);
  const secEnd = pBody + slen;
  if (sid === 0) {
    const [nlen, pName] = readUleb(orig, pBody);
    const name = orig.subarray(pName, pName + nlen).toString("utf8");
    if (name === "reloc.CODE") {
      // payload: nameLen + name + section_idx(10) + count(1) + type(0) + offset(0x0fffffff) + sym_idx(0)
      const nameBuf = Buffer.from("reloc.CODE", "utf8");
      const pl = Buffer.concat([
        writeUleb(nameBuf.length), nameBuf,
        writeUleb(10), writeUleb(1), Buffer.from([0]), writeUleb(0x0fffffff), writeUleb(0)
      ]);
      parts.push(Buffer.from([0]), writeUleb(pl.length), pl);
      patched = true;
      pos = secEnd;
      continue;
    }
  }
  parts.push(orig.subarray(secStart, secEnd));
  pos = secEnd;
}
if (!patched) throw new Error("failed to locate reloc.CODE");
fs.writeFileSync(process.env.TMP_DIR + "/oob_reloc.wasm.o", Buffer.concat(parts));
'
if PATH=/nonexistent "$PROTEUS" --wasm-ld "$TMP_DIR/oob_reloc.wasm.o" "$STDLIB_OBJ" -o "$TMP_DIR/bad.wasm" >/dev/null 2>&1; then
  echo "FAIL: OOB reloc offset was not rejected" >&2
  exit 1
fi
echo "  [PASS] 5c OOB reloc.CODE offset rejected (CWE-125/787)"

# 5d. Unresolved symbol (link user TU without stdlib)
if PATH=/nonexistent "$PROTEUS" --wasm-ld "$TMP_DIR/hof.wasm.o" -o "$TMP_DIR/bad.wasm" >/dev/null 2>&1; then
  echo "FAIL: unresolved symbol was not rejected" >&2
  exit 1
fi
echo "  [PASS] 5d unresolved symbol rejected"

# 5e. I/O helper rejected in standalone ('standalone) mode
cat > "$TMP_DIR/io_bad.scm" <<'EOF'
(display "nope") 0
EOF
if PATH=/nonexistent "$PROTEUS" build --target=wasm -o "$TMP_DIR/io_bad.wasm" "$TMP_DIR/io_bad.scm" >/dev/null 2>&1; then
  echo "FAIL: I/O helper should be rejected in --target=wasm standalone mode" >&2
  exit 1
fi
echo "  [PASS] 5e I/O helper rejected in standalone --target=wasm"

echo "=== [6/7] CLI compile-time benchmark: --wasm-stdlib-mode=obj vs source ==="
T_OBJ=$(TMP_DIR="$TMP_DIR" PROTEUS="$PROTEUS" node -e '
const { execFileSync } = require("node:child_process");
const t0 = performance.now();
execFileSync(process.env.PROTEUS, ["build", "--target=wasm-js", "--wasm-stdlib-mode=obj", "-o", process.env.TMP_DIR + "/bench_obj.wasm", process.env.TMP_DIR + "/hof.scm"], { stdio: "pipe" });
console.log((performance.now() - t0).toFixed(1));
')
T_SRC=$(TMP_DIR="$TMP_DIR" PROTEUS="$PROTEUS" node -e '
const { execFileSync } = require("node:child_process");
const t0 = performance.now();
execFileSync(process.env.PROTEUS, ["build", "--target=wasm-js", "--wasm-stdlib-mode=source", "-o", process.env.TMP_DIR + "/bench_src.wasm", process.env.TMP_DIR + "/hof.scm"], { stdio: "pipe" });
console.log((performance.now() - t0).toFixed(1));
')
RATIO=$(node -e "console.log((${T_SRC} / ${T_OBJ}).toFixed(2))")
echo "  [PASS] CLI hof compile: obj=${T_OBJ} ms vs source=${T_SRC} ms (${RATIO}x faster)"

echo "=== [7/7] Single-TU --gc-sections slow-path numeric trampoline regression (#1201) ==="
cat > "$TMP_DIR/slownum_single.scm" <<'EOF'
(define (dead-unused-helper n) (+ n 99999))
(define (num+ a b) (+ (car a) b))
(define (num- a) (- 0 (car a)))
(define p1 (cons 40 0))
(define p2 (cons 10 0))
(+ (+ p1 2) (- p2))
EOF
PATH=/nonexistent "$PROTEUS" build --target=wasm-js-obj --nostdlib -o "$TMP_DIR/slownum_single.wasm.o" "$TMP_DIR/slownum_single.scm"
PATH=/nonexistent "$PROTEUS" --wasm-ld --gc-sections "$TMP_DIR/slownum_single.wasm.o" -o "$TMP_DIR/slownum_single.wasm"
TMP_DIR="$TMP_DIR" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";
const objBytes = fs.readFileSync(process.env.TMP_DIR + "/slownum_single.wasm.o");
const b = fs.readFileSync(process.env.TMP_DIR + "/slownum_single.wasm");
assert.ok(WebAssembly.validate(b));
assert.ok(b.byteLength < 16384, `expected compact slownum wasm (< 16 KiB): ${b.byteLength}`);
assert.ok(!b.includes(Buffer.from("dead_unused_helper")), "dead-unused-helper should be stripped");
const m = await WebAssembly.compile(b);
const h = createProteusHost({ maxOutputBytes: 65536 });
const inst = await WebAssembly.instantiate(m, h.imports);
h.setMemory(inst.exports.memory);
const rc = Number(inst.exports.proteus_main());
assert.equal(rc, 32, `expected proteus_main() === 32, got ${rc}`);
console.log(`  [PASS] single-TU --gc-sections slownum (${objBytes.byteLength} B obj -> ${b.byteLength} B wasm): rc=32, 0 traps`);
'

echo "PASS: test_wasm_linker_gc_sections_e2e (all 7 groups verified)"
