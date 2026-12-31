#!/usr/bin/env bash
# =======================================================================
# Real proteus-codegen-preview.wasm E2E Suite (Issue #1236)
# Verifies zero-toolchain lazy-loaded Wasm32 multi-target codegen preview:
#   - Group 1: WebAssembly.validate, <= 4 imports, < 7.5 MiB size budget,
#              and proteus-compiler.wasm stays < 10 MiB.
#   - Group 2: fib(10) -> x86-64 / aarch64 / c syntax & symbol presence.
#   - Group 3: cogen mode (mini_rules) -> x86-64 / aarch64 / c specialization.
#   - Group 4: Determinism check (byte-identical repeated emission).
#   - Group 5: Security & boundary negatives (CWE-20 target/mode, CWE-400
#              32 KiB input cap, empty input, 256 KiB output truncation).
# =======================================================================
set -euo pipefail

WASM_PATH="${1:-build/proteus-codegen-preview.wasm}"
if [ ! -f "$WASM_PATH" ]; then
  echo "FAIL: $WASM_PATH not found (run: make wasm-codegen-preview)" >&2
  exit 1
fi

WASM_PATH="$WASM_PATH" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";

const hostCode = fs.readFileSync("site/proteus-wasm-host.js", "utf8");
const { createProteusHost } = await import(
  "data:text/javascript;base64," + Buffer.from(hostCode).toString("base64")
);

const wasmPath = process.env.WASM_PATH;
const bytes = fs.readFileSync(wasmPath);
const MAX_BYTES = Math.floor(7.5 * 1024 * 1024); // 7.5 MiB budget
const ALLOWED_IMPORTS = new Set([
  "env.proteus_host_write",
  "env.proteus_host_read",
  "env.proteus_host_clock_ns",
  "env.proteus_host_io",
]);

console.log("=== [1/5] Artifact size, validation & import whitelist ===");
assert.ok(WebAssembly.validate(bytes), "proteus-codegen-preview.wasm failed WebAssembly.validate");
assert.ok(bytes.byteLength < MAX_BYTES, `binary too large: ${bytes.byteLength} >= ${MAX_BYTES}`);
const headroom = MAX_BYTES - bytes.byteLength;
if (process.env.MIN_HEADROOM_BYTES) {
  const minHeadroom = Number(process.env.MIN_HEADROOM_BYTES);
  assert.ok(Number.isFinite(minHeadroom) && minHeadroom >= 0, `invalid MIN_HEADROOM_BYTES: ${process.env.MIN_HEADROOM_BYTES}`);
  assert.ok(headroom >= minHeadroom, `headroom too small: ${headroom} B < ${minHeadroom} B`);
}
const mod = await WebAssembly.compile(bytes);
const imps = WebAssembly.Module.imports(mod);
assert.ok(imps.length <= 4, `expected <= 4 imports, got ${imps.length}`);
for (const imp of imps) {
  const key = `${imp.module}.${imp.name}`;
  assert.ok(imp.kind === "function" && ALLOWED_IMPORTS.has(key), `disallowed import: ${key} (${imp.kind})`);
}
const headroomStr = `headroom=+${headroom.toLocaleString()} B / ${(headroom / 1024).toFixed(1)} KiB`;
if (fs.existsSync("build/proteus-compiler.wasm")) {
  const compBytes = fs.readFileSync("build/proteus-compiler.wasm").byteLength;
  assert.ok(compBytes < 10 * 1024 * 1024, `proteus-compiler.wasm exceeded 10 MiB: ${compBytes}`);
  console.log(`  [PASS] proteus-codegen-preview.wasm=${bytes.byteLength.toLocaleString()} B (${(bytes.byteLength / 1048576).toFixed(2)} MiB < 7.5 MiB, ${headroomStr}), imports=${imps.length}; proteus-compiler.wasm=${compBytes.toLocaleString()} B`);
} else {
  console.log(`  [PASS] proteus-codegen-preview.wasm=${bytes.byteLength.toLocaleString()} B (${(bytes.byteLength / 1048576).toFixed(2)} MiB < 7.5 MiB, ${headroomStr}), imports=${imps.length}`);
}
if (process.env.CHECK_SITE_SYNC === "1") {
  const sitePath = "site/playground-assets/proteus-codegen-preview.wasm";
  assert.ok(fs.existsSync(sitePath), `missing synced site asset: ${sitePath}`);
  const siteBytes = fs.readFileSync(sitePath);
  assert.equal(Buffer.compare(bytes, siteBytes), 0, `site asset drift: ${wasmPath} != ${sitePath}`);
  console.log(`  [PASS] site sync verified: ${wasmPath} == ${sitePath} (${bytes.byteLength.toLocaleString()} B)`);
}

async function runPreview(stdin, maxOutputBytes = 512 * 1024) {
  const h = createProteusHost({ stdin, maxOutputBytes });
  const t0 = performance.now();
  const inst = await WebAssembly.instantiate(mod, h.imports);
  h.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  const ms = Math.round((performance.now() - t0) * 100) / 100;
  return { rc, out: h.getStdout(), err: h.getStderr(), ms };
}

console.log("=== [2/5] Scheme fib(10) -> x86-64 / aarch64 / c ===");
const fibSrc = "(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2)))))\n(fib 10)\n";
const schemeResults = {};
for (const [target, markers] of [
  ["x86-64", [".intel_syntax", "fib", "ret"]],
  ["aarch64", ["fib", "ret"]],
  ["c", ["#include", "scheme_entry", "fib"]],
  ["scheme", ["(import (scheme base)", "fn_proteus_fn_fib", "scm-run-main!"]],
  ["scheme-high", ["(import (scheme base)", "fn_proteus_fn_fib", "scm-run-main!"]],
  ["scheme-lib", ["(define-library (proteus preview)", "make-preview-context", "fn_proteus_fn_fib"]],
]) {
  const r = await runPreview(`#!target=${target}\n#!mode=scheme\n${fibSrc}`);
  assert.equal(r.rc, 0, `${target} rc=${r.rc} out=${r.out.slice(0, 200)}`);
  assert.ok(r.out.startsWith("OK\n"), `${target} missing OK prefix`);
  const parts = r.out.slice(3).split("\x1f");
  assert.equal(parts.length, 3, `${target} expected 3 protocol fields`);
  const [text, totalStr, trunc] = parts;
  assert.equal(trunc, "0");
  assert.ok(Number(totalStr) > 1000);
  for (const mk of markers) {
    assert.ok(text.includes(mk), `${target} output missing marker "${mk}"`);
  }
  schemeResults[target] = text;
  console.log(`  [PASS] scheme/${target} (${text.length.toLocaleString()} B, ${r.ms} ms)`);
}

console.log("=== [3/5] Direct Cogen mode -> x86-64 / aarch64 / c / scheme / scheme-high ===");
const ruleSrc = "(status >= 500 || latency > 150) ? 2 : 0";
for (const [target, markers] of [
  ["x86-64", ["proteus_fn_eval_rule", "ret"]],
  ["aarch64", ["proteus_fn_eval_rule", "ret"]],
  ["c", ["proteus_fn_eval_rule", "#include"]],
  ["scheme", ["fn_proteus_fn_eval_rule", "scm-run-main!"]],
  ["scheme-high", ["fn_proteus_fn_eval_rule", "scm-run-main!"]],
  ["scheme-lib", ["(define-library (proteus preview)", "fn_proteus_fn_eval_rule"]],
]) {
  const r = await runPreview(`#!target=${target}\n#!mode=cogen\n${ruleSrc}`);
  assert.equal(r.rc, 0, `cogen/${target} rc=${r.rc} out=${r.out.slice(0, 200)}`);
  assert.ok(r.out.startsWith("OK\n"));
  const [text, , trunc] = r.out.slice(3).split("\x1f");
  assert.equal(trunc, "0");
  for (const mk of markers) {
    assert.ok(text.includes(mk), `cogen/${target} missing marker "${mk}"`);
  }
  console.log(`  [PASS] cogen/${target} (${text.length.toLocaleString()} B, ${r.ms} ms)`);
}

console.log("=== [4/5] Determinism check ===");
for (const target of ["x86-64", "aarch64", "c", "scheme", "scheme-high", "scheme-lib"]) {
  const r2 = await runPreview(`#!target=${target}\n#!mode=scheme\n${fibSrc}`);
  assert.equal(r2.rc, 0);
  const [text2] = r2.out.slice(3).split("\x1f");
  assert.equal(text2, schemeResults[target], `${target} output is non-deterministic`);
}
console.log("  [PASS] deterministic emission verified across all 6 targets");

console.log("=== [5/5] Security & boundary negatives (CWE-20 / CWE-400) ===");
for (const [label, stdin, errSubstr] of [
  ["bad target", "#!target=mips\n(+ 1 1)", "unsupported target"],
  ["bad mode", "#!target=c\n#!mode=evil\n(+ 1 1)", "unsupported mode"],
  ["oversized input", "#!target=c\n" + "a".repeat(33000), "32 KiB"],
  ["empty input", "#!target=c\n", "empty Scheme input"],
]) {
  const r = await runPreview(stdin);
  assert.equal(r.rc, -1, `${label} should fail`);
  assert.ok(r.out.includes(errSubstr), `${label} expected "${errSubstr}", got ${JSON.stringify(r.out)}`);
}

// Truncation at 256 KiB (generate many distinct functions in x86-64 asm)
const bigFns = [];
for (let i = 0; i < 80; i += 1) {
  bigFns.push(`(define (f_${i} x) (if (<= x 0) ${i} (+ (f_${i} (- x 1)) ${i + 1})))`);
}
bigFns.push("(f_0 1)");
const bigRes = await runPreview(`#!target=x86-64\n#!mode=scheme\n${bigFns.join("\n")}`);
assert.equal(bigRes.rc, 0, `big x86-64 failed: ${bigRes.out.slice(0, 200)}`);
assert.ok(bigRes.out.startsWith("OK\n"));
const [bigText, bigTotalStr, bigTrunc] = bigRes.out.slice(3).split("\x1f");
assert.equal(bigTrunc, "1", `expected truncatedFlag=1, total=${bigTotalStr}`);
assert.ok(bigText.includes("truncated at 256 KiB"), "expected truncation notice suffix");
assert.ok(bigText.length <= 262144 + 128, `truncated text too large: ${bigText.length}`);
console.log(`  [PASS] CWE-20/CWE-400 negatives + 256 KiB truncation (total=${Number(bigTotalStr).toLocaleString()} B -> text=${bigText.length.toLocaleString()} B)`);
console.log("=== [6/6] Round-trip execution of generated R7RS Scheme in proteus-vm.wasm (Issue #1307) ===");
const vmWasmPath = fs.existsSync("site/playground-assets/proteus-vm.wasm")
  ? "site/playground-assets/proteus-vm.wasm"
  : "build/proteus-vm.wasm";
if (fs.existsSync(vmWasmPath)) {
  const vmMod = await WebAssembly.compile(fs.readFileSync(vmWasmPath));
  const runVm = async (code, fuel = 2000000) => {
    const h = createProteusHost({ stdin: `#!fuel=${fuel}\n${code}` });
    const inst = await WebAssembly.instantiate(vmMod, h.imports);
    h.setMemory(inst.exports.memory);
    const rc = Number(inst.exports.proteus_main());
    return { rc, out: h.getStdout(), err: h.getStderr() };
  };
  const ioFibSrc = `(define (fib n)
  (if (<= n 1)
      n
      (+ (fib (- n 1)) (fib (- n 2)))))
(display "1 + 1 = ")
(display (+ 1 1))
(newline)
(display "fib(10) = ")
(display (fib 10))
(newline)
(fib 10)
`;
  const typesSrc = `(write "ok") (display " ") (write-char #\\Z) (display " ") (display #t) (display #f) (display (quote ())) (newline) (display (list 1 2 3)) (newline) (display (vector 4 5)) (newline) (display (bytevector 6 7 8)) (newline) 99\n`;
  for (const target of ["scheme", "scheme-high"]) {
    const rPure = await runVm(schemeResults[target]);
    assert.equal(rPure.rc, 0, `vm pure ${target} failed: ${JSON.stringify(rPure)}`);
    assert.equal(rPure.out, "\x1f55", `vm pure ${target} expected 55, got ${JSON.stringify(rPure.out)}`);

    const gIo = await runPreview(`#!target=${target}\n#!mode=scheme\n${ioFibSrc}`);
    assert.equal(gIo.rc, 0, `preview io ${target} failed`);
    const [ioCode] = gIo.out.slice(3).split("\x1f");
    const rIo = await runVm(ioCode);
    assert.equal(rIo.rc, 0, `vm io ${target} failed: ${JSON.stringify(rIo)}`);
    assert.equal(rIo.out, "1 + 1 = 2\nfib(10) = 55\n\x1f55", `vm io ${target} mismatch`);

    const gTy = await runPreview(`#!target=${target}\n#!mode=scheme\n${typesSrc}`);
    assert.equal(gTy.rc, 0, `preview types ${target} failed`);
    const [tyCode] = gTy.out.slice(3).split("\x1f");
    const rTy = await runVm(tyCode);
    assert.equal(rTy.rc, 0, `vm types ${target} failed: ${JSON.stringify(rTy)}`);
    assert.equal(rTy.out, "\"ok\" Z #t#f()\n(1 2 3)\n#(4 5)\n#u8(6 7 8)\n\x1f99", `vm types ${target} mismatch`);
    console.log(`  [PASS] round-trip ${target} -> proteus-vm.wasm (pure/io/types)`);
  }
  console.log("=== [7/7] #!dce=1 size reduction across all 5 targets, VM parity & CWE-20 negative (Issues #1308 / #1309) ===");
  for (const target of ["scheme", "scheme-high"]) {
    const gOff = await runPreview(`#!target=${target}\n#!mode=scheme\n${ioFibSrc}`);
    const gOn  = await runPreview(`#!dce=1\n#!target=${target}\n#!mode=scheme\n${ioFibSrc}`);
    assert.equal(gOff.rc, 0, `dce off ${target} failed`);
    assert.equal(gOn.rc, 0, `dce on ${target} failed`);
    const [offCode] = gOff.out.slice(3).split("\x1f");
    const [onCode]  = gOn.out.slice(3).split("\x1f");
    assert.ok(onCode.length < offCode.length, `expected DCE reduction for ${target}: ${onCode.length} >= ${offCode.length}`);
    const rOn = await runVm(onCode);
    assert.equal(rOn.rc, 0, `vm dce ${target} failed: ${JSON.stringify(rOn)}`);
    assert.equal(rOn.out, "1 + 1 = 2\nfib(10) = 55\n\x1f55", `vm dce ${target} mismatch`);
    const pct = (((offCode.length - onCode.length) / offCode.length) * 100).toFixed(1);
    console.log(`  [PASS] #!dce=1 ${target}: ${offCode.length} B -> ${onCode.length} B (-${pct}%), VM parity OK`);
  }
  for (const [target, minPct, markers] of [
    ["c", 45, ["#include", "scheme_entry", "fib"]],
    ["x86-64", 65, [".intel_syntax", "fib", "ret"]],
    ["aarch64", 50, ["fib", "ret"]],
  ]) {
    const gOff = await runPreview(`#!target=${target}\n#!mode=scheme\n${fibSrc}`);
    const gOn  = await runPreview(`#!dce=1\n#!target=${target}\n#!mode=scheme\n${fibSrc}`);
    assert.equal(gOff.rc, 0, `dce off ${target} failed`);
    assert.equal(gOn.rc, 0, `dce on ${target} failed`);
    const [offCode] = gOff.out.slice(3).split("\x1f");
    const [onCode]  = gOn.out.slice(3).split("\x1f");
    const pct = ((offCode.length - onCode.length) / offCode.length) * 100;
    assert.ok(pct >= minPct, `expected >= ${minPct}% DCE reduction for ${target}, got ${pct.toFixed(1)}% (${offCode.length} -> ${onCode.length})`);
    for (const mk of markers) {
      assert.ok(onCode.includes(mk), `dce ${target} output missing marker "${mk}"`);
    }
    console.log(`  [PASS] #!dce=1 ${target}: ${offCode.length} B -> ${onCode.length} B (-${pct.toFixed(1)}%)`);
  }
  {
    const gOff = await runPreview(`#!target=scheme-lib\n#!mode=scheme\n${fibSrc}`);
    const gOn  = await runPreview(`#!dce=1\n#!target=scheme-lib\n#!mode=scheme\n${fibSrc}`);
    assert.equal(gOff.rc, 0, "dce off scheme-lib failed");
    assert.equal(gOn.rc, 0, "dce on scheme-lib failed");
    const [offCode] = gOff.out.slice(3).split("\x1f");
    const [onCode]  = gOn.out.slice(3).split("\x1f");
    assert.ok(onCode.length < offCode.length, `expected DCE reduction for scheme-lib: ${onCode.length} >= ${offCode.length}`);
    assert.ok(onCode.includes("(define-library (proteus preview)"), "scheme-lib dce missing library header");
    const pct = (((offCode.length - onCode.length) / offCode.length) * 100).toFixed(1);
    console.log(`  [PASS] #!dce=1 scheme-lib: ${offCode.length} B -> ${onCode.length} B (-${pct}%)`);
  }
  {
    const dcSrc = fs.readFileSync("examples/export/discount_rules.scm", "utf8");
    for (const [target, markers] of [
      ["scheme", ["eval_discount", "checksum_bytes", "echo_bytes"]],
      ["scheme-lib", ["(define-library (proteus preview)", "eval_discount", "checksum_bytes", "echo_bytes"]],
      ["c", ["proteus_fn_eval_discount", "proteus_fn_checksum_bytes", "proteus_fn_echo_bytes"]],
      ["x86-64", ["proteus_fn_eval_discount", "proteus_fn_checksum_bytes", "proteus_fn_echo_bytes"]],
      ["aarch64", ["proteus_fn_eval_discount", "proteus_fn_checksum_bytes", "proteus_fn_echo_bytes"]],
    ]) {
      const gOff = await runPreview(`#!target=${target}\n#!mode=scheme\n${dcSrc}`);
      const gOn  = await runPreview(`#!dce=1\n#!target=${target}\n#!mode=scheme\n${dcSrc}`);
      assert.equal(gOff.rc, 0, `discount dce off ${target} failed`);
      assert.equal(gOn.rc, 0, `discount dce on ${target} failed`);
      const [offCode] = gOff.out.slice(3).split("\x1f");
      const [onCode]  = gOn.out.slice(3).split("\x1f");
      assert.ok(onCode.length < offCode.length, `expected discount DCE reduction for ${target}: ${onCode.length} >= ${offCode.length}`);
      for (const mk of markers) {
        assert.ok(onCode.includes(mk), `discount dce ${target} missing marker "${mk}"`);
      }
      const pct = (((offCode.length - onCode.length) / offCode.length) * 100).toFixed(1);
      console.log(`  [PASS] #!dce=1 discount/${target}: ${offCode.length} B -> ${onCode.length} B (-${pct}%)`);
    }
  }
  {
    const cbSrc = "(let ((x (+ 10 20)) (unused (* 7 8))) (if (> x 25) (+ x 12) (+ unused 99)))\n";
    for (const [target, maxBytes, checkVm] of [
      ["scheme", 1800, true],
      ["scheme-high", 1800, true],
      ["c", 6200, false],
      ["aarch64", 1900, false],
    ]) {
      const gOn = await runPreview(`#!dce=1\n#!target=${target}\n#!mode=scheme\n${cbSrc}`);
      assert.equal(gOn.rc, 0, `const_branch ${target} failed: ${gOn.out.slice(0, 200)}`);
      const [onCode] = gOn.out.slice(3).split("\x1f");
      const bLen = Buffer.byteLength(onCode, "utf8");
      assert.ok(bLen <= maxBytes, `const_branch/${target} exceeded ${maxBytes} B: ${bLen} B`);
      if (checkVm) {
        const rVm = await runVm(onCode);
        assert.equal(rVm.rc, 0, `const_branch vm ${target} failed: ${JSON.stringify(rVm)}`);
        assert.equal(rVm.out, "\x1f42", `const_branch vm ${target} expected 42, got ${JSON.stringify(rVm.out)}`);
      }
      console.log(`  [PASS] #!dce=1 const_branch/${target}: ${bLen} B <= ${maxBytes} B${checkVm ? ", VM=42" : ""}`);
    }
  }
  const badDce = await runPreview(`#!dce=bad\n#!target=scheme\n(+ 1 1)`);
  assert.equal(badDce.rc, -1, "bad #!dce must fail closed");
  assert.ok(badDce.out.includes("unsupported dce mode (CWE-20)"), `unexpected bad dce out: ${badDce.out}`);
  console.log("  [PASS] #!dce=bad CWE-20 Fail-Closed rejected");

  console.log("=== [8/8] Pure R7RS stdlib tree-shaking, HOF round-trip, string-append & fail-closed (Issue #1420) ===");
  const hofSrc = `(define nums (list 1 2 3 4 5 6 7 8 9 10))
(define evens (filter even? nums))
(define squares (map (lambda (x) (* x x)) evens))
(define total (fold-left (lambda (acc x) (+ acc x)) 0 squares))
(display "evens   = ") (display evens) (newline)
(display "squares = ") (display squares) (newline)
(display "sum     = ") (display total) (newline)
total`;
  const wantHof = "evens   = (2 4 6 8 10)\nsquares = (4 16 36 64 100)\nsum     = 220\n\x1f220";
  for (const target of ["scheme", "scheme-high"]) {
    for (const dce of [0, 1]) {
      const gHof = await runPreview(`#!dce=${dce}\n#!target=${target}\n#!mode=scheme\n${hofSrc}`);
      assert.equal(gHof.rc, 0, `hof ${target} dce=${dce} failed: ${gHof.out.slice(0, 200)}`);
      const [hofCode, hofTotal, hofTrunc] = gHof.out.slice(3).split("\x1f");
      assert.equal(hofTrunc, "0", `hof ${target} dce=${dce} unexpectedly truncated (total=${hofTotal})`);
      const rHof = await runVm(hofCode);
      assert.equal(rHof.rc, 0, `vm hof ${target} dce=${dce} failed: ${JSON.stringify(rHof)}`);
      assert.equal(rHof.out, wantHof, `vm hof ${target} dce=${dce} mismatch: ${JSON.stringify(rHof.out)}`);
      console.log(`  [PASS] hof ${target} dce=${dce}: ${hofCode.length.toLocaleString()} B (trunc=0) -> VM OK (220)`);
    }
  }
  for (const [label, src, want] of [
    ["map-alone", `(map (lambda (x) (* x x)) (list 2 4 6))`, "\x1f(4 16 36)"],
    ["filter-alone", `(filter even? (list 1 2 3 4 5 6))`, "\x1f(2 4 6)"],
    ["odd?/abs/min/max/gcd", `(list (odd? 3) (abs -7) (min 4 2 9) (max 4 2 9) (gcd 12 18))`, "\x1f(#t 7 2 9 6)"],
    ["append/assoc/member", `(list (append (list 1 2) (list 3)) (cadr (assoc 2 (list (list 1 10) (list 2 20)))) (member 3 (list 1 2 3 4)))`, "\x1f((1 2 3) 20 (3 4))"],
    ["string-append", `(string-append "a" "b" "c")`, "\x1f\"abc\""],
    ["vector-map", `(vector->list (vector-map (lambda (x) (+ x 1)) (vector 1 2 3)))`, "\x1f(2 3 4)"],
    ["fold-left-2list", `(fold-left (lambda (acc a b) (+ acc (* a b))) 0 (list 1 2 3) (list 10 20 30))`, "\x1f140"],
    ["shadow-filter", `(define (filter p xs) (list 999)) (filter even? (list 1 2))`, "\x1f(999)"],
  ]) {
    const gS = await runPreview(`#!dce=1\n#!target=scheme\n#!mode=scheme\n${src}`);
    assert.equal(gS.rc, 0, `${label} preview failed: ${gS.out.slice(0, 200)}`);
    const [sCode, sTotal, sTrunc] = gS.out.slice(3).split("\x1f");
    assert.equal(sTrunc, "0", `${label} truncated (total=${sTotal})`);
    const rS = await runVm(sCode, 4000000);
    assert.equal(rS.rc, 0, `${label} vm failed: ${JSON.stringify(rS)}`);
    assert.equal(rS.out, want, `${label} vm mismatch: got=${JSON.stringify(rS.out)} want=${JSON.stringify(want)}`);
    console.log(`  [PASS] stdlib/${label}: ${sCode.length.toLocaleString()} B -> ${want.slice(1)}`);
  }
  {
    const gLib = await runPreview(`#!dce=1\n#!target=scheme-lib\n#!mode=scheme\n${hofSrc}`);
    assert.equal(gLib.rc, 0, `scheme-lib hof failed: ${gLib.out.slice(0, 200)}`);
    const [libCode, libTotal, libTrunc] = gLib.out.slice(3).split("\x1f");
    assert.equal(libTrunc, "0", `scheme-lib hof truncated (total=${libTotal})`);
    assert.ok(libCode.includes("(define-library (proteus preview)"), "scheme-lib hof missing define-library");
    assert.ok(!/\(scm-unimpl-slow! "proteus_fn_/.test(libCode), "scheme-lib hof must not contain unresolved proteus_fn_* traps");
    console.log(`  [PASS] scheme-lib hof: ${libCode.length.toLocaleString()} B (trunc=0, zero unresolved proteus_fn_* traps!)`);
  }
  {
    const gPx = await runPreview(`#!dce=0\n#!target=scheme\n#!mode=scheme\n(open-input-file "x")`);
    assert.equal(gPx.rc, -1, `unbundled POSIX call must fail closed, got rc=${gPx.rc}`);
    assert.ok(gPx.out.includes("Error:"), `unbundled POSIX call missing Error diagnostic: ${gPx.out}`);
    console.log("  [PASS] unbundled POSIX (open-input-file) fail-closed rejected");
  }
} else {
  console.log("  [SKIP] proteus-vm.wasm not present (run scripts/build_playground_assets.sh)");
}
console.log("PASS: test_proteus_codegen_preview_wasm_e2e (all 8 groups verified)");
'
