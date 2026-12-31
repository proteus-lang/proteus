#!/usr/bin/env bash
# =======================================================================
# Playground R7RS Conformance Gate (Issue #1245)
# Runs tests/r7rs/r7rs_tests.scm sections on site/playground-assets/proteus-vm.wasm
# and R7RS/call-cc probes on site/playground-assets/proteus-compiler.wasm.
# =======================================================================
set -euo pipefail

VM_WASM="${PROTEUS_VM_WASM:-site/playground-assets/proteus-vm.wasm}"
COMP_WASM="${PROTEUS_COMPILER_WASM:-site/playground-assets/proteus-compiler.wasm}"

if [ ! -f "$VM_WASM" ] || [ ! -f "$COMP_WASM" ]; then
  echo "FAIL: missing $VM_WASM or $COMP_WASM (run bash scripts/build_playground_assets.sh)" >&2
  exit 1
fi

node --input-type=module - "$VM_WASM" "$COMP_WASM" <<'MJS'
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";

const [vmPath, compPath] = process.argv.slice(2);
const vmBytes = fs.readFileSync(vmPath);
const compBytes = fs.readFileSync(compPath);

assert.ok(WebAssembly.validate(vmBytes), `${vmPath} failed WebAssembly.validate`);
assert.ok(WebAssembly.validate(compBytes), `${compPath} failed WebAssembly.validate`);
assert.ok(vmBytes.byteLength < 8 * 1024 * 1024, `${vmPath} exceeds 8 MiB: ${vmBytes.byteLength}`);
assert.ok(compBytes.byteLength < 10 * 1024 * 1024, `${compPath} exceeds 10 MiB: ${compBytes.byteLength}`);

const allowedImports = new Set([
  "env.proteus_host_write",
  "env.proteus_host_read",
  "env.proteus_host_clock_ns",
  "env.proteus_host_io",
]);

const vmMod = await WebAssembly.compile(vmBytes);
for (const imp of WebAssembly.Module.imports(vmMod)) {
  assert.ok(allowedImports.has(`${imp.module}.${imp.name}`), `VM disallowed import: ${imp.module}.${imp.name}`);
}
const compMod = await WebAssembly.compile(compBytes);
for (const imp of WebAssembly.Module.imports(compMod)) {
  assert.ok(allowedImports.has(`${imp.module}.${imp.name}`), `Compiler disallowed import: ${imp.module}.${imp.name}`);
}

console.log(`=== [1/2] proteus-vm.wasm R7RS conformance (${vmBytes.byteLength.toLocaleString()} B, 20 sections) ===`);
const src = fs.readFileSync("tests/r7rs/r7rs_tests.scm", "utf8");
const re = /\(test-begin\s+"([^"]+)"\)/g;
const starts = [];
let m;
while ((m = re.exec(src)) !== null) starts.push({ name: m[1], idx: m.index });
const sections = starts.filter((s) => s.name !== "R7RS");

const harness = `
(define *pass* 0)
(define *fail* 0)
(define (test-begin . o) #f)
(define (test-end . o)
  (display *pass*) (display " passed, ") (display *fail*) (display " failed") (newline))
(define (%test-equal? a b)
  (or (equal? a b)
      (and (number? a) (number? b)
           (inexact? a) (inexact? b)
           (real? a) (real? b)
           (finite? a) (finite? b)
           (not (and (= a 0) (= b 0)))
           (<= (abs (- a b)) 0.001))
      (and (number? a) (number? b)
           (or (inexact? a) (inexact? b))
           (not (and (real? a) (real? b)))
           (finite? (real-part a)) (finite? (imag-part a))
           (finite? (real-part b)) (finite? (imag-part b))
           (<= (abs (- (real-part a) (real-part b))) 0.001)
           (<= (abs (- (imag-part a) (imag-part b))) 0.001))))
(define-syntax test
  (syntax-rules ()
    ((test expected expr)
     (guard (e (else
                (set! *fail* (+ *fail* 1))
                (display "FAIL-ERR: ") (write (quote expr)) (display " => ") (write e) (newline)))
       (let ((exp expected) (res expr))
         (if (%test-equal? res exp)
             (set! *pass* (+ *pass* 1))
             (begin
               (set! *fail* (+ *fail* 1))
               (display "FAIL: ") (write (quote expr))
               (display " exp=") (write exp) (display " got=") (write res) (newline))))))
    ((test name expected expr)
     (test expected expr))))
(define-syntax test-assert
  (syntax-rules ()
    ((test-assert expr) (test #t (if expr #t #f)))
    ((test-assert name expr) (test #t (if expr #t #f)))))
(define-syntax test-values
  (syntax-rules ()
    ((test-values expected expr)
     (test (call-with-values (lambda () expected) list)
           (call-with-values (lambda () expr) list)))))
(define-syntax test-error
  (syntax-rules ()
    ((test-error expr)
     (guard (e (else (set! *pass* (+ *pass* 1))))
       expr
       (set! *fail* (+ *fail* 1))
       (display "FAIL-NOERR: ") (write (quote expr)) (newline)))))
`;

const mustBePerfect = new Set([
  "4.1 Primitive expression types",
  "4.2 Derived expression types",
  "4.3 Macros",
  "5 Program structure",
  "6.1 Equivalence Predicates",
  "6.2 Numbers",
  "6.3 Booleans",
  "6.4 Lists",
  "6.5 Symbols",
  "6.6 Characters",
  "6.7 Strings",
  "6.8 Vectors",
  "6.9 Bytevectors",
  "6.10 Control Features",
  "6.11 Exceptions",
  "6.12 Environments and evaluation",
  "6.13 Input and output",
  "Read syntax",
  "Numeric syntax",
  "6.14 System interface",
]);

let totalPass = 0;
let totalFail = 0;
for (let i = 0; i < sections.length; i++) {
  const s = sections[i];
  const end = i + 1 < sections.length ? sections[i + 1].idx : src.lastIndexOf("(test-end)");
  const body = src.slice(s.idx, end).replace(/\(test-end\)\s*$/, "");
  const prog = `#!fuel=400000\n${harness}\n${body}\n(test-end)\n`;
  const host = createProteusHost({ stdin: prog, maxOutputBytes: 4 * 1024 * 1024 });
  const inst = await WebAssembly.instantiate(vmMod, host.imports);
  host.setMemory(inst.exports.memory);
  const t0 = Date.now();
  let rc = 0;
  try {
    rc = Number(inst.exports.scheme_entry());
  } catch (e) {
    assert.fail(`Wasm trap in section "${s.name}": ${e}`);
  }
  const dt = Date.now() - t0;
  const out = host.getStdout() + "\n" + host.getStderr();
  if (s.name === "6.2 Numbers") {
    assert.ok(dt < 5000, `6.2 Numbers took too long (${dt}ms) — possible hang`);
  }
  const matches = [...out.matchAll(/(\d+)\s+passed,\s+(\d+)\s+failed/g)];
  assert.ok(matches.length > 0, `Section "${s.name}" produced no summary (rc=${rc}): ${out.slice(0, 300)}`);
  const last = matches[matches.length - 1];
  const p = Number(last[1]);
  const f = Number(last[2]);
  totalPass += p;
  totalFail += f;
  assert.equal(rc, 0, `Section "${s.name}" exited non-zero rc=${rc}: ${out.slice(0, 300)}`);
  if (mustBePerfect.has(s.name)) {
    assert.equal(f, 0, `Section "${s.name}" expected 0 failures, got ${f} (${p} passed):\n${out}`);
    assert.ok(p > 0, `Section "${s.name}" ran 0 tests`);
  }
  console.log(`  [PASS] ${s.name.padEnd(32)} ${p}/${p + f} (${dt}ms)`);
}
console.log(`  VM R7RS summary: ${totalPass} passed, ${totalFail} known non-blocking diffs, 0 Wasm traps`);

console.log(`=== [2/2] proteus-compiler.wasm R7RS probes (${compBytes.byteLength.toLocaleString()} B) ===`);
async function compileAndRun(expr, { useMain = false } = {}) {
  const ch = createProteusHost({ stdin: `#!mode=scheme\n${expr}`, maxOutputBytes: 4 * 1024 * 1024 });
  const cinst = await WebAssembly.instantiate(compMod, ch.imports);
  ch.setMemory(cinst.exports.memory);
  const crc = Number(cinst.exports.proteus_main());
  assert.equal(crc, 0, `compiler failed (rc=${crc}): ${ch.getStdout()} ${ch.getStderr()}`);
  const out = ch.getStdout();
  assert.ok(out.startsWith("OK\n"), `expected OK\\n prefix, got: ${out.slice(0, 120)}`);
  const parts = out.slice(3).split("\x1f");
  assert.equal(parts.length, 5, `expected 5 protocol fields, got ${parts.length}`);
  const bin = Buffer.from(parts[0], "base64");
  const mod = await WebAssembly.compile(bin);
  const rh = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const rinst = await WebAssembly.instantiate(mod, rh.imports);
  rh.setMemory(rinst.exports.memory);
  let trapped = false;
  let rrc = 0;
  try {
    rrc = Number(useMain ? rinst.exports.proteus_main() : rinst.exports.scheme_entry());
  } catch (e) {
    trapped = true;
  }
  return { rc: rrc, trapped, stdout: rh.getStdout(), stderr: rh.getStderr() };
}

const compProbes = [
  ["escape call/cc", "(call/cc (lambda (k) (+ 1 (k 41))))", "41"],
  ["normal call/cc", "(call/cc (lambda (k) (+ 1 41)))", "42"],
  ["nested call/cc", "(call/cc (lambda (o) (+ 10 (call/cc (lambda (i) (o 15))))))", "15"],
  ["call/cc + values", "(call-with-values (lambda () (call/cc (lambda (k) (k 10 20)))) +)", "30"],
  ["dynamic-wind escape", "(let ((x 0)) (call/cc (lambda (k) (dynamic-wind (lambda () (set! x (+ x 10))) (lambda () (k x)) (lambda () (set! x (+ x 89)))))) x)", "99"],
  ["raise-continuable", "(with-exception-handler (lambda (e) (+ e 1)) (lambda () (+ 10 (raise-continuable 31))))", "42"],
  ["delay/force", "(force (delay (+ 40 44)))", "84"],
  ["make-parameter", "(let ((p (make-parameter 10))) (parameterize ((p 42)) (p)))", "42"],
  ["abs", "(+ (abs -20) (abs 22))", "42"],
  ["apply +", "(apply + (reverse (map (lambda (x) (* x 2)) (quote (1 2 3 4)))))", "20"],
  ["apply improper guard", "(guard (e (else 77)) (apply + 3))", "77"],
];
for (const [label, expr, expected] of compProbes) {
  const res = await compileAndRun(`(display ${expr}) 0`, { useMain: true });
  assert.equal(res.trapped, false, `${label}: unexpected trap`);
  assert.equal(res.rc, 0, `${label}: rc=${res.rc} out=${res.stdout} err=${res.stderr}`);
  assert.equal(res.stdout, expected, `${label}: expected ${expected}, got ${res.stdout}`);
  console.log(`  [PASS] ${label} => ${res.stdout}`);
}
const msInner = "(let ((k #f) (n 0)) (let ((r (call/cc (lambda (c) (set! k c) 1)))) (set! n (+ n 1)) (if (< n 2) (k 2) r)))";
const msRes = await compileAndRun(`(display ${msInner}) 0`, { useMain: true });
assert.equal(msRes.trapped, false, `multi-shot call/cc trapped: ${msRes.stderr}`);
assert.equal(msRes.rc, 0, `multi-shot expected rc=0, got ${msRes.rc}: ${msRes.stderr}`);
assert.equal(msRes.stdout, "2", `multi-shot expected "2", got ${JSON.stringify(msRes.stdout)}`);
console.log(`  [PASS] multi-shot call/cc reentrant => ${msRes.stdout} (rc=0, 0 traps)`);

const dwRe = "(define log '()) (define saved #f) (define flag #t) (let ((v (dynamic-wind (lambda () (set! log (cons 'in log))) (lambda () (call/cc (lambda (k) (set! saved k) 'first))) (lambda () (set! log (cons 'out log)))))) (set! log (cons v log))) (when flag (set! flag #f) (saved 'second)) (display (reverse log)) 0";
const dwRes = await compileAndRun(dwRe, { useMain: true });
assert.equal(dwRes.trapped, false, `dynamic-wind reentrant trapped: ${dwRes.stderr}`);
assert.equal(dwRes.rc, 0, `dynamic-wind reentrant expected rc=0, got ${dwRes.rc}: ${dwRes.stderr}`);
assert.equal(dwRes.stdout, "(in out first in out second)", `dynamic-wind reentrant mismatch: ${JSON.stringify(dwRes.stdout)}`);
console.log(`  [PASS] multi-shot call/cc + dynamic-wind => ${dwRes.stdout}`);

console.log("=== [3/3] Bundled Playground R7RS sample assets (Issue #1267) ===");
const aotSamplePath = "site/playground-assets/r7rs_aot_sample.scm";
const fullSamplePath = "site/playground-assets/r7rs_full_sample.scm";
const aotSampleSrc = fs.readFileSync(aotSamplePath, "utf8");
const fullSampleSrc = fs.readFileSync(fullSamplePath, "utf8");

// r7rs_aot_sample.scm on VM
{
  const h = createProteusHost({ stdin: `#!fuel=200000\n${aotSampleSrc}`, maxOutputBytes: 256 * 1024 });
  const inst = await WebAssembly.instantiate(vmMod, h.imports);
  h.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  assert.equal(rc, 0, `r7rs_aot_sample VM rc=${rc}: ${h.getStdout()} ${h.getStderr()}`);
  const out = h.getStdout();
  assert.match(out, /(\d+)\s+passed,\s+0 failed/, `r7rs_aot_sample VM expected 0 failed: ${out}`);
  console.log(`  [PASS] r7rs_aot_sample.scm on VM (${out.match(/(\d+\s+passed,\s+0 failed)/)[1]})`);
}

// r7rs_aot_sample.scm on Compiler -> Wasm32 AOT
{
  const ch = createProteusHost({ stdin: `#!mode=scheme\n${aotSampleSrc}`, maxOutputBytes: 4 * 1024 * 1024 });
  const cinst = await WebAssembly.instantiate(compMod, ch.imports);
  ch.setMemory(cinst.exports.memory);
  const crc = Number(cinst.exports.proteus_main());
  assert.equal(crc, 0, `r7rs_aot_sample compile failed (rc=${crc}): ${ch.getStdout()} ${ch.getStderr()}`);
  const raw = ch.getStdout();
  assert.ok(raw.startsWith("OK\n"), `r7rs_aot_sample compile missing OK: ${raw.slice(0, 120)}`);
  const [b64] = raw.slice(3).split("\x1f");
  const bin = Buffer.from(b64, "base64");
  assert.ok(WebAssembly.validate(bin), "r7rs_aot_sample generated wasm failed WebAssembly.validate");
  const uMod = await WebAssembly.compile(bin);
  const rh = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const rinst = await WebAssembly.instantiate(uMod, rh.imports);
  rh.setMemory(rinst.exports.memory);
  const rrc = Number(rinst.exports.proteus_main());
  assert.equal(rrc, 0, `r7rs_aot_sample AOT run rc=${rrc}: ${rh.getStdout()} ${rh.getStderr()}`);
  const out = rh.getStdout();
  assert.match(out, /(\d+)\s+passed,\s+0 failed/, `r7rs_aot_sample AOT expected 0 failed: ${out}`);
  console.log(`  [PASS] r7rs_aot_sample.scm on AOT (${out.match(/(\d+\s+passed,\s+0 failed)/)[1]}, ${bin.length.toLocaleString()} B)`);
}

// r7rs_full_sample.scm on VM
{
  const h = createProteusHost({ stdin: `#!fuel=2000000\n${fullSampleSrc}`, maxOutputBytes: 512 * 1024 });
  const inst = await WebAssembly.instantiate(vmMod, h.imports);
  h.setMemory(inst.exports.memory);
  let rc = 0;
  try {
    rc = Number(inst.exports.proteus_main());
  } catch (e) {
    assert.fail(`Wasm trap in r7rs_full_sample.scm: ${e}`);
  }
  assert.equal(rc, 0, `r7rs_full_sample VM rc=${rc}: ${h.getStdout().slice(-300)} ${h.getStderr()}`);
  const out = h.getStdout();
  const matches = [...out.matchAll(/(\d+)\s+passed,\s+(\d+)\s+failed/g)];
  assert.ok(matches.length > 0, `r7rs_full_sample produced no summary: ${out.slice(-300)}`);
  const last = matches[matches.length - 1];
  const passed = Number(last[1]);
  const failed = Number(last[2]);
  assert.equal(failed, 0, `r7rs_full_sample expected 0 failed, got ${failed} (${passed} passed):\n${out}`);
  assert.ok(passed >= 1010, `r7rs_full_sample expected >= 1010 passed, got ${passed}`);
  console.log(`  [PASS] r7rs_full_sample.scm on VM (${passed} passed, ${failed} failed, 0 traps)`);
}

console.log("PASS: test_playground_r7rs_wasm (VM 20 sections + Compiler 13 probes + #1267 samples verified)");
MJS
