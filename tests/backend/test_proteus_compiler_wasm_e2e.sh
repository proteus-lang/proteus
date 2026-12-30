#!/usr/bin/env bash
# =======================================================================
# E2E Test Suite: Real proteus-compiler.wasm (wasm-compiler, Issue #1195)
# Verifies in-browser Wasm32 & Direct Cogen live compilation protocol.
# =======================================================================
set -euo pipefail

COMPILER_WASM="${PROTEUS_COMPILER_WASM:-build/proteus-compiler.wasm}"

if [ ! -f "$COMPILER_WASM" ]; then
  echo "FAIL: $COMPILER_WASM not found (run 'make wasm-compiler')" >&2
  exit 1
fi

COMPILER_WASM="$COMPILER_WASM" node --input-type=module -e '
import fs from "node:fs";
import vm from "node:vm";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";

const wasmPath = process.env.COMPILER_WASM;
const compBytes = fs.readFileSync(wasmPath);

// [1/7] Size budget, WebAssembly.validate, allowed :wasm-js imports
console.log("=== [1/7] Artifact size, validation & import surface ===");
assert.ok(compBytes.byteLength > 0 && compBytes.byteLength < 10 * 1024 * 1024,
  `compiler wasm out of budget: ${compBytes.byteLength} bytes (limit 10 MiB)`);
assert.ok(WebAssembly.validate(compBytes), "proteus-compiler.wasm must validate");
const compMod = await WebAssembly.compile(compBytes);
const compImports = WebAssembly.Module.imports(compMod);
const allowedImports = new Set([
  "env.proteus_host_write",
  "env.proteus_host_read",
  "env.proteus_host_clock_ns",
  "env.proteus_host_io",
]);
for (const i of compImports) {
  const key = `${i.module}.${i.name}`;
  assert.ok(allowedImports.has(key), `disallowed import: ${key}`);
}
console.log(`  [PASS] ${compBytes.byteLength.toLocaleString()} B (${(compBytes.byteLength / 1048576).toFixed(2)} MiB), imports=${compImports.length}`);

async function runCompiler(stdin) {
  const host = createProteusHost({ stdin, maxOutputBytes: 4 * 1024 * 1024 });
  const t0 = performance.now();
  const inst = await WebAssembly.instantiate(compMod, host.imports);
  host.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  const ms = Math.round((performance.now() - t0) * 100) / 100;
  return { rc, ms, stdout: host.getStdout(), stderr: host.getStderr() };
}

function parseOk(out) {
  assert.ok(out.startsWith("OK\n"), `expected OK\\n prefix, got: ${out.slice(0, 120)}`);
  const parts = out.slice(3).split("\x1f");
  assert.equal(parts.length, 5, `expected 5 protocol fields, got ${parts.length}`);
  const [wasmBase64, wat, lir, residual, fields] = parts;
  const wasmBytes = Uint8Array.from(Buffer.from(wasmBase64, "base64"));
  assert.ok(wasmBytes.byteLength > 0, "generated wasm must be non-empty");
  assert.ok(WebAssembly.validate(wasmBytes), "generated wasm must validate");
  return { wasmBase64, wasmBytes, wat, lir, residual, fields };
}

async function execWasmJs(wasmBytes) {
  const m = await WebAssembly.compile(wasmBytes);
  const h = createProteusHost({ maxOutputBytes: 64 * 1024 });
  const inst = await WebAssembly.instantiate(m, h.imports);
  if (inst.exports.memory) {
    h.setMemory(inst.exports.memory);
  }
  const rc = Number(inst.exports.proteus_main());
  return { rc, stdout: h.getStdout(), stderr: h.getStderr(), exports: inst.exports };
}

// [2/7] #!mode=scheme compilation & execution
console.log("=== [2/7] #!mode=scheme compilation & execution ===");
{
  const r1 = await runCompiler("#!mode=scheme\n(+ 1 1)");
  assert.equal(r1.rc, 0, r1.stdout + r1.stderr);
  const p1 = parseOk(r1.stdout);
  const e1 = await execWasmJs(p1.wasmBytes);
  assert.equal(e1.rc, 2, `(+ 1 1) expected 2, got ${e1.rc}`);

  const r2 = await runCompiler("#!mode=scheme\n(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2))))) (fib 10)");
  assert.equal(r2.rc, 0, r2.stdout + r2.stderr);
  const p2 = parseOk(r2.stdout);
  const e2 = await execWasmJs(p2.wasmBytes);
  assert.equal(e2.rc, 55, `fib(10) expected 55, got ${e2.rc}`);

  const r3 = await runCompiler("#!mode=scheme\n(display \"hi\") (display (+ 40 2)) (newline) 0");
  assert.equal(r3.rc, 0, r3.stdout + r3.stderr);
  const p3 = parseOk(r3.stdout);
  const e3 = await execWasmJs(p3.wasmBytes);
  assert.equal(e3.rc, 0);
  assert.equal(e3.stdout, "hi42\n");
  console.log(`  [PASS] (+ 1 1)=2 (${r1.ms}ms, ${p1.wasmBytes.byteLength}B), fib(10)=55 (${r2.ms}ms, ${p2.wasmBytes.byteLength}B), display="hi42\\n" (${r3.ms}ms)`);
}

// [3/7] #!mode=scheme define-export (0-import)
console.log("=== [3/7] #!mode=scheme define-export (0-import) ===");
{
  const r = await runCompiler("#!mode=scheme\n(define-export (add2 (a i64) (b i64)) -> i64 (+ a b))");
  assert.equal(r.rc, 0, r.stdout + r.stderr);
  const p = parseOk(r.stdout);
  const m = await WebAssembly.compile(p.wasmBytes);
  assert.equal(WebAssembly.Module.imports(m).length, 0, "define-export module must have 0 imports");
  const inst = await WebAssembly.instantiate(m, {});
  const ctx = inst.exports.user_mod_ctx_create(4096, 100n);
  assert.equal(inst.exports.user_mod_add2(ctx, 19n, 23n), 42n);
  console.log(`  [PASS] 0-import user_mod_add2(19, 23) = 42 (${p.wasmBytes.byteLength} B, ${r.ms}ms)`);
}

// [4/7] #!mode=cogen live edited rule & constant folding
console.log("=== [4/7] #!mode=cogen live Direct Cogen specialization ===");
{
  const r1 = await runCompiler("#!mode=cogen\n(status == 200 && latency < 50) ? 0 : (is_external == 1) ? 1 : 2");
  assert.equal(r1.rc, 0, r1.stdout + r1.stderr);
  const p1 = parseOk(r1.stdout);
  assert.equal(p1.fields, "status latency is_external");
  assert.ok(p1.residual.includes("Tower-Collapsed"), "residual must be present");
  assert.ok(p1.wat.includes("(module"), "wat must be present");
  const m1 = await WebAssembly.compile(p1.wasmBytes);
  const h1 = createProteusHost();
  const inst1 = await WebAssembly.instantiate(m1, h1.imports);
  h1.setMemory(inst1.exports.memory);
  const ctx1 = inst1.exports.mini_rules_ctx_create(4096, 100n);
  assert.equal(inst1.exports.mini_rules_eval_rule(ctx1, 200n, 120n, 1n), 1n);
  assert.equal(inst1.exports.mini_rules_eval_rule(ctx1, 200n, 10n, 1n), 0n);
  assert.equal(inst1.exports.mini_rules_eval_rule(ctx1, 500n, 120n, 0n), 2n);

  const r2 = await runCompiler("#!mode=cogen\n(10 + 32) > 40 ? 9 : 0");
  assert.equal(r2.rc, 0, r2.stdout + r2.stderr);
  const p2 = parseOk(r2.stdout);
  assert.equal(p2.fields, "");
  const m2 = await WebAssembly.compile(p2.wasmBytes);
  const h2 = createProteusHost();
  const inst2 = await WebAssembly.instantiate(m2, h2.imports);
  h2.setMemory(inst2.exports.memory);
  const ctx2 = inst2.exports.mini_rules_ctx_create(4096, 100n);
  assert.equal(inst2.exports.mini_rules_eval_rule(ctx2), 9n);
  console.log(`  [PASS] edited rule (${p1.wasmBytes.byteLength} B, ${r1.ms}ms) & constant fold -> 9 (${p2.wasmBytes.byteLength} B, ${r2.ms}ms)`);
}

// [5/7] Error handling & CWE-20/CWE-400 negative cases
console.log("=== [5/7] Negative & security boundary cases (CWE-20 / CWE-400) ===");
{
  const eParse = await runCompiler("#!mode=cogen\n(status ==");
  assert.equal(eParse.rc, -1);
  assert.ok(eParse.stdout.includes("COGEN-PARSE-ERROR"), eParse.stdout);

  const eMode = await runCompiler("#!mode=evil\n(+ 1 1)");
  assert.equal(eMode.rc, -1);
  assert.ok(eMode.stdout.includes("CWE-20"), eMode.stdout);

  const eSize = await runCompiler("#!mode=scheme\n" + " ".repeat(33000) + "(+ 1 1)");
  assert.equal(eSize.rc, -1);
  assert.ok(eSize.stdout.includes("CWE-400"), eSize.stdout);

  const eEmpty = await runCompiler("#!mode=scheme\n");
  assert.equal(eEmpty.rc, -1);
  assert.ok(eEmpty.stdout.includes("empty"), eEmpty.stdout);
  console.log("  [PASS] COGEN-PARSE-ERROR, CWE-20 mode, CWE-400 size, and empty input rejected");
}

// [6/7] Preview bounding & pure in-memory zero-FS contract
console.log("=== [6/7] Preview bounding (WAT <= 256 KiB, LIR <= 64 KiB) ===");
{
  const r = await runCompiler("#!mode=scheme\n(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2))))) (fib 10)");
  assert.equal(r.rc, 0);
  const p = parseOk(r.stdout);
  assert.ok(Buffer.byteLength(p.wat, "utf8") <= 256 * 1024, `wat exceeds 256 KiB: ${Buffer.byteLength(p.wat, "utf8")}`);
  assert.ok(Buffer.byteLength(p.lir, "utf8") <= 64 * 1024, `lir exceeds 64 KiB: ${Buffer.byteLength(p.lir, "utf8")}`);
  console.log(`  [PASS] wat=${Buffer.byteLength(p.wat, "utf8")} B, lir=${Buffer.byteLength(p.lir, "utf8")} B`);
}

// [7/7] Deterministic output check
console.log("=== [7/7] Determinism check ===");
{
  const src = "#!mode=scheme\n(define (sq x) (* x x)) (sq 7)";
  const a = parseOk((await runCompiler(src)).stdout);
  const b = parseOk((await runCompiler(src)).stdout);
  assert.equal(a.wasmBase64, b.wasmBase64, "identical input must yield byte-identical Wasm");
  const e = await execWasmJs(a.wasmBytes);
  assert.equal(e.rc, 49);
  console.log(`  [PASS] deterministic Wasm output (${a.wasmBytes.byteLength} B, sq(7)=49)`);
}

// [8/8] Full 10-snippet Playground compile vs proteus-vm.wasm parity (Issue #1197)
const vmWasmPath = process.env.PROTEUS_VM_WASM || "build/proteus-vm.wasm";
if (fs.existsSync(vmWasmPath)) {
  console.log("=== [8/8] Full 10-snippet Playground parity (compiler vs VM) ===");
  const vmMod = await WebAssembly.compile(fs.readFileSync(vmWasmPath));
  const pgJs = fs.readFileSync("site/playground.js", "utf8");
  const manifest = JSON.parse(fs.readFileSync("site/playground-assets/manifest.json", "utf8"));
  const schemeDefault = manifest.presets.find((p) => p.id === "scheme").defaultSource;
  const snippets = [];
  const re = /(?:if|else if)\s*\(kind === "([^"]+)"\)\s*\{\s*(?:usingStarterDefault = true;\s*)?sourceArea\.value = (preset\.defaultSource|getStarterSource\(preset\)|\[[\s\S]*?\]\.join\("\\n"\)|"[^"]+");/g;
  let mm;
  while ((mm = re.exec(pgJs)) !== null) {
    const id = mm[1];
    if (id.startsWith("mr-") || id.startsWith("dc-") || id.startsWith("net-") || id.startsWith("c99-") || id.startsWith("vm-") || id.startsWith("loop-")) continue;
    const src = (mm[2] === "preset.defaultSource" || mm[2] === "getStarterSource(preset)")
      ? schemeDefault
      : vm.runInNewContext(`(${mm[2]})`, Object.create(null));
    snippets.push([id, Array.isArray(src) ? src.join("\n") : src]);
  }
  assert.equal(snippets.length, 11, `expected 11 non-infinite Scheme snippets, found ${snippets.length}`);

  function formatVal(rawVal, inst, host) {
    const v = BigInt(rawVal);
    if ((v & 3n) === 0n) return (v >> 2n).toString();
    if (v === 111n) return "#t";
    if (v === 47n) return "#f";
    if (v === 63n) return "()";
    if (v === 31n || v === 15n) return "(void)";
    if ((v & 255n) === 14n) return `#\\${String.fromCodePoint(Number(v >> 8n))}`;
    if (typeof inst.exports.proteus_print_val === "function") {
      const baseLen = host.getStdout().length;
      inst.exports.proteus_print_val(v);
      return host.getStdout().slice(baseLen);
    }
    return "#<value>";
  }

  for (const [id, src] of snippets) {
    // 1. Run in proteus-vm.wasm (tak calls tak(12,6,0) twice under shared fuel-box)
    const vmFuel = id === "tak" ? 200000 : 100000;
    const vh = createProteusHost({ stdin: `#!fuel=${vmFuel}\n${src}`, maxOutputBytes: 256 * 1024 });
    const vinst = await WebAssembly.instantiate(vmMod, vh.imports);
    vh.setMemory(vinst.exports.memory);
    const vrc = Number(vinst.exports.proteus_main());
    assert.equal(vrc, 0, `VM failed on snippet ${id}: ${vh.getStdout()}`);
    const voutFull = vh.getStdout();
    const sep = voutFull.indexOf("\x1f");
    const vStdout = sep >= 0 ? voutFull.slice(0, sep) : voutFull;
    const vResult = sep >= 0 ? voutFull.slice(sep + 1) : "";

    // 2. Compile in proteus-compiler.wasm and run generated Wasm
    const cr = await runCompiler(`#!mode=scheme\n${src}`);
    assert.equal(cr.rc, 0, `compiler failed on snippet ${id}: ${cr.stdout} ${cr.stderr}`);
    const cp = parseOk(cr.stdout);
    const cm = await WebAssembly.compile(cp.wasmBytes);
    const ch = createProteusHost({ maxOutputBytes: 256 * 1024 });
    const cinst = await WebAssembly.instantiate(cm, ch.imports);
    ch.setMemory(cinst.exports.memory);
    const rawVal = cinst.exports.scheme_entry();
    const cStdout = ch.getStdout();
    const cResult = formatVal(rawVal, cinst, ch);

    assert.equal(cStdout, vStdout, `stdout mismatch on ${id}: comp=${JSON.stringify(cStdout)} vs vm=${JSON.stringify(vStdout)}`);
    assert.equal(cResult, vResult, `result mismatch on ${id}: comp=${JSON.stringify(cResult)} vs vm=${JSON.stringify(vResult)}`);
    console.log(`  [PASS] snippet ${id.padEnd(8)} (${cp.wasmBytes.byteLength} B, ${cr.ms} ms, result=${cResult})`);
  }
}

console.log("=== [9/9] Issues #1223, #1231, #1232, #1233 Wasm32 codegen regressions ===");
{
  const cases = [
    ["#1223 nested variadic 8 args",
     "(define (f) (define (g . xs) xs) (g 1 2 3 4 5 6 7 8)) (display (f))",
     "(1 2 3 4 5 6 7 8)"],
    ["#1231 7+ arg variadic call",
     "(define (v a b . r) (cons (+ a b) r)) (display (v 10 20 3 4 5 6 7 8))",
     "(30 3 4 5 6 7 8)"],
    ["#1232 5/8-value & nested call-with-values",
     "(display (list (call-with-values (lambda () (values 1 2 3 4 5)) (lambda xs xs)) (call-with-values (lambda () (values 1 2 3 4 5 6 7 8)) (lambda xs xs)) (call-with-values (lambda () (call-with-values (lambda () (values 10 20 30)) (lambda (a b c) (values a b c (+ a b) (+ b c))))) (lambda (a b c d e) (list a b c d e)))))",
     "((1 2 3 4 5) (1 2 3 4 5 6 7 8) (10 20 30 30 50))"],
    ["#1233 bare & nested #u8(...) literals",
     "(let* ((a #u8(9)) (c (quote (#u8(1 2) #(#u8(3 4))))) (bv1 (car c)) (bv2 (vector-ref (car (cdr c)) 0))) (display (+ (bytevector-u8-ref a 0) (+ (+ (bytevector-u8-ref bv1 0) (bytevector-u8-ref bv1 1)) (+ (bytevector-u8-ref bv2 0) (bytevector-u8-ref bv2 1))))))",
     "19"],
  ];

  for (const [label, src, expected] of cases) {
    const cr = await runCompiler(`#!mode=scheme\n${src}`);
    assert.equal(cr.rc, 0, `${label}: compiler failed: ${cr.stdout} ${cr.stderr}`);
    const cp = parseOk(cr.stdout);
    const cm = await WebAssembly.compile(cp.wasmBytes);
    const ch = createProteusHost({ maxOutputBytes: 256 * 1024 });
    const cinst = await WebAssembly.instantiate(cm, ch.imports);
    ch.setMemory(cinst.exports.memory);
    cinst.exports.scheme_entry();
    const got = ch.getStdout();
    assert.equal(got, expected, `${label}: expected ${expected}, got ${got}`);
    console.log(`  [PASS] ${label} (${cp.wasmBytes.byteLength} B, ${cr.ms} ms, result=${got})`);
  }
}

console.log("=== [10/10] Issue #1245 / #1265 escape & reentrant multi-shot call/cc, dynamic-wind, raise-continuable & stdlib ===");
{
  const passCases = [
    ["escape call/cc", "(call/cc (lambda (k) (+ 1 (k 41))))", "41"],
    ["normal call/cc", "(call/cc (lambda (k) (+ 1 41)))", "42"],
    ["nested call/cc", "(call/cc (lambda (outer) (+ 10 (call/cc (lambda (inner) (outer 15))))))", "15"],
    ["call/cc + values", "(call-with-values (lambda () (call/cc (lambda (k) (k 10 20)))) (lambda (a b) (+ a b)))", "30"],
    ["dynamic-wind escape", "(let ((x 0)) (call/cc (lambda (k) (dynamic-wind (lambda () (set! x (+ x 10))) (lambda () (k x)) (lambda () (set! x (+ x 89)))))) x)", "99"],
    ["dynamic-wind basic", "(let ((x 0)) (dynamic-wind (lambda () (set! x (+ x 1))) (lambda () (set! x (+ x 10))) (lambda () (set! x (+ x 100)))) x)", "111"],
    ["raise-continuable", "(with-exception-handler (lambda (e) (+ e 1)) (lambda () (+ 10 (raise-continuable 31))))", "42"],
    ["delay/force", "(let ((p (delay (+ 40 44)))) (force p))", "84"],
    ["make-parameter/parameterize", "(let ((p (make-parameter 10))) (parameterize ((p 42)) (p)))", "42"],
    ["abs", "(+ (abs -20) (abs 22))", "42"],
    ["apply +", "(apply + (reverse (map (lambda (x) (* x 2)) (quote (1 2 3 4)))))", "20"],
    ["apply improper guard", "(guard (e (else 77)) (apply + 3))", "77"],
  ];

  for (const [label, expr, expected] of passCases) {
    const cr = await runCompiler(`#!mode=scheme\n(display ${expr})`);
    assert.equal(cr.rc, 0, `${label}: compiler failed: ${cr.stdout} ${cr.stderr}`);
    const cp = parseOk(cr.stdout);
    const cm = await WebAssembly.compile(cp.wasmBytes);
    const ch = createProteusHost({ maxOutputBytes: 256 * 1024 });
    const cinst = await WebAssembly.instantiate(cm, ch.imports);
    ch.setMemory(cinst.exports.memory);
    cinst.exports.scheme_entry();
    const got = ch.getStdout();
    assert.equal(got, expected, `${label}: expected ${expected}, got ${got}`);
    console.log(`  [PASS] ${label} (${cp.wasmBytes.byteLength} B, ${cr.ms} ms, result=${got})`);
  }

  // Multi-shot reentrant call/cc (#1265: opt-in CPS + O(1)-stack trampoline)
  // (a) Basic multi-shot re-entry
  const msInner = "(let ((k #f) (n 0)) (let ((r (call/cc (lambda (c) (set! k c) 1)))) (set! n (+ n 1)) (if (< n 2) (k 2) r)))";
  const crMS = await runCompiler(`#!mode=scheme\n(display ${msInner}) 0`);
  assert.equal(crMS.rc, 0, `multi-shot compile failed: ${crMS.stdout} ${crMS.stderr}`);
  const cpMS = parseOk(crMS.stdout);
  const cmMS = await WebAssembly.compile(cpMS.wasmBytes);
  const chMS = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const cinstMS = await WebAssembly.instantiate(cmMS, chMS.imports);
  chMS.setMemory(cinstMS.exports.memory);
  const rcMS = Number(cinstMS.exports.proteus_main());
  assert.equal(rcMS, 0, `multi-shot expected rc=0, got rc=${rcMS} out=${chMS.getStdout()} err=${chMS.getStderr()}`);
  assert.equal(chMS.getStdout(), "2", `multi-shot expected "2", got ${JSON.stringify(chMS.getStdout())}`);
  console.log(`  [PASS] #1265 multi-shot call/cc basic (${cpMS.wasmBytes.byteLength} B, result=2)`);

  // (b) dynamic-wind unwind + rewind trace on re-entering saved continuation
  const dwReentrant = [
    "(define log (quote ()))",
    "(define (push-ev x) (set! log (cons x log)))",
    "(define saved #f)",
    "(define flag #t)",
    "(let ((v (dynamic-wind",
    "           (lambda () (push-ev (quote in)))",
    "           (lambda () (call/cc (lambda (k) (set! saved k) (quote first))))",
    "           (lambda () (push-ev (quote out))))))",
    "  (push-ev v))",
    "(when flag (set! flag #f) (saved (quote second)))",
    "(display (reverse log))",
  ].join("\n");
  const crDW = await runCompiler(`#!mode=scheme\n${dwReentrant}\n0`);
  assert.equal(crDW.rc, 0, `dw reentrant compile failed: ${crDW.stdout} ${crDW.stderr}`);
  const cpDW = parseOk(crDW.stdout);
  const cmDW = await WebAssembly.compile(cpDW.wasmBytes);
  const chDW = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const cinstDW = await WebAssembly.instantiate(cmDW, chDW.imports);
  chDW.setMemory(cinstDW.exports.memory);
  const rcDW = Number(cinstDW.exports.proteus_main());
  assert.equal(rcDW, 0, `dw reentrant expected rc=0, got rc=${rcDW} err=${chDW.getStderr()}`);
  assert.equal(chDW.getStdout(), "(in out first in out second)", `dw reentrant mismatch: ${JSON.stringify(chDW.getStdout())}`);
  console.log(`  [PASS] #1265 dynamic-wind reentrant unwind/rewind (${chDW.getStdout()})`);

  // (c) Multi-value reentrant call/cc + guard/raise/raise-continuable + map/apply/case-lambda
  const cpsCombo = [
    "(define mk #f)",
    "(define mflag #t)",
    "(define mlog (quote ()))",
    "(let-values (((a b) (call/cc (lambda (k) (set! mk k) (values 10 20)))))",
    "  (set! mlog (cons (+ a b) mlog)))",
    "(when mflag (set! mflag #f) (mk 30 40))",
    "(define exc-res (guard (e (else (error-object-message e))) (apply + 3)))",
    "(define rc-res (with-exception-handler (lambda (e) (+ e 1)) (lambda () (+ 10 (raise-continuable 31)))))",
    "(define cl (case-lambda ((x) (* x 2)) ((x y) (+ x y))))",
    "(define map-res (map (lambda (x) (call/cc (lambda (k) (k (cl x))))) (quote (1 2 3))))",
    "(display (list (reverse mlog) (string? exc-res) rc-res map-res))",
  ].join("\n");
  const crCombo = await runCompiler(`#!mode=scheme\n${cpsCombo}\n0`);
  assert.equal(crCombo.rc, 0, `cps combo compile failed: ${crCombo.stdout} ${crCombo.stderr}`);
  const cpCombo = parseOk(crCombo.stdout);
  const cmCombo = await WebAssembly.compile(cpCombo.wasmBytes);
  const chCombo = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const cinstCombo = await WebAssembly.instantiate(cmCombo, chCombo.imports);
  chCombo.setMemory(cinstCombo.exports.memory);
  const rcCombo = Number(cinstCombo.exports.proteus_main());
  assert.equal(rcCombo, 0, `cps combo expected rc=0, got rc=${rcCombo} out=${chCombo.getStdout()} err=${chCombo.getStderr()}`);
  assert.equal(chCombo.getStdout(), "((30 70) #t 42 (2 4 6))", `cps combo mismatch: ${JSON.stringify(chCombo.getStdout())}`);
  console.log(`  [PASS] #1265 CPS combo (mv + guard + raise-continuable + case-lambda + map)`);

  // (d) CWE-400 O(1)-stack trampoline stress test: 3,000 reentrant bounces
  const cpsStress = [
    "(define sk #f)",
    "(define sn 0)",
    "(let ((v (call/cc (lambda (k) (set! sk k) 0))))",
    "  (set! sn (+ sn 1))",
    "  (if (< sn 3000) (sk sn) (display v)))",
  ].join("\n");
  const crStress = await runCompiler(`#!mode=scheme\n${cpsStress}\n0`);
  assert.equal(crStress.rc, 0, `cps stress compile failed: ${crStress.stdout} ${crStress.stderr}`);
  const cpStress = parseOk(crStress.stdout);
  const cmStress = await WebAssembly.compile(cpStress.wasmBytes);
  const chStress = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const cinstStress = await WebAssembly.instantiate(cmStress, chStress.imports);
  chStress.setMemory(cinstStress.exports.memory);
  const rcStress = Number(cinstStress.exports.proteus_main());
  assert.equal(rcStress, 0, `cps stress expected rc=0, got rc=${rcStress} err=${chStress.getStderr()}`);
  assert.equal(chStress.getStdout(), "2999", `cps stress mismatch: ${JSON.stringify(chStress.getStdout())}`);
  console.log(`  [PASS] #1265 CWE-400 trampoline 3000 bounces with O(1) stack (result=${chStress.getStdout()})`);

  // [11/11] #1255: (set! global ...) inside lambda must NOT emit unresolved proteus_gvar_set_excl
  const crSet = await runCompiler("#!mode=scheme\n(define x 1) ((lambda () (set! x 2))) (display x)");
  assert.equal(crSet.rc, 0, `lambda set! compile failed: ${crSet.stdout} ${crSet.stderr}`);
  const cpSet = parseOk(crSet.stdout);
  const cmSet = await WebAssembly.compile(cpSet.wasmBytes);
  const chSet = createProteusHost({ maxOutputBytes: 64 * 1024 });
  const cinstSet = await WebAssembly.instantiate(cmSet, chSet.imports);
  chSet.setMemory(cinstSet.exports.memory);
  cinstSet.exports.scheme_entry();
  assert.equal(chSet.getStdout(), "2", `lambda set! expected "2", got ${JSON.stringify(chSet.getStdout())}`);
  console.log(`  [PASS] #1255 lambda set! global compiles & runs cleanly (${cpSet.wasmBytes.byteLength} B, out="2")`);

  // Exact original Japanese user-reported sample (#1265: MUST run cleanly with rc=0 and 0 traps)
  const userSampleComp = [
    "(import (scheme base) (scheme write))",
    "(define (product-until-zero lst)",
    "  (call/cc",
    "   (lambda (exit)",
    "     (let loop ((xs lst) (acc 1))",
    "       (cond",
    "         ((null? xs) acc)",
    "         ((= (car xs) 0)",
    "          (display \"  [0を検出！残りをスキップします]\")",
    "          (newline)",
    "          (exit 0))",
    "         (else (loop (cdr xs) (* acc (car xs)))))))))",
    "(display \"=== 例1: 大域脱出 ===\\n\")",
    "(display \"結果1 (2 3 4): \") (display (product-until-zero (quote (2 3 4)))) (newline)",
    "(display \"結果2 (2 3 0 99): \") (display (product-until-zero (quote (2 3 0 99)))) (newline)",
    "(newline)",
    "(define saved-cont #f)",
    "(display \"=== 例2: 継続の保存と再利用 ===\\n\")",
    "(let ((result (+ 10 (call/cc (lambda (k) (set! saved-cont k) 5)))))",
    "  (display \"計算結果 (+ 10 x): \") (display result) (newline))",
    "(when saved-cont",
    "  (display \"保存した継続を 100 で呼び出します...\\n\")",
    "  (let ((k saved-cont))",
    "    (set! saved-cont #f)",
    "    (k 100)))",
  ].join("\n");
  const crUS = await runCompiler(`#!mode=scheme\n${userSampleComp}`);
  assert.equal(crUS.rc, 0, `user sample compile failed: ${crUS.stdout} ${crUS.stderr}`);
  const cpUS = parseOk(crUS.stdout);
  const cmUS = await WebAssembly.compile(cpUS.wasmBytes);
  const chUS = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const cinstUS = await WebAssembly.instantiate(cmUS, chUS.imports);
  chUS.setMemory(cinstUS.exports.memory);
  const usRc = Number(cinstUS.exports.proteus_main());
  const usOut = chUS.getStdout();
  const usErr = chUS.getStderr();
  assert.equal(usRc, 47, `user sample AOT expected tagged #f (47) after re-entry, got rc=${usRc} out=${JSON.stringify(usOut)} err=${JSON.stringify(usErr)}`);
  assert.ok(
    usOut.includes("24\n") && usOut.includes("0\n") && usOut.includes("15\n") && usOut.includes("110\n"),
    `user sample AOT expected 24, 0, 15, 110, got: ${JSON.stringify(usOut)}`
  );
  assert.equal(usErr, "", `unexpected user sample AOT stderr: ${JSON.stringify(usErr)}`);
  console.log(`  [PASS] #1265 original Japanese user sample runs cleanly in Wasm32 AOT (${cpUS.wasmBytes.byteLength} B, ret=#f(47), 0 traps)`);

  // [12/12] #1261: Fail-Closed AOT import allowlist (reject unbundled SRFIs cleanly, allow bundled & in-file define-library)
  for (const [libLabel, impSrc] of [
    ["(srfi 111)", "(import (scheme base) (srfi 111)) (unbox (box 1))"],
    ["(srfi 128)", "(import (scheme base) (srfi 128)) (boolean-comparator)"],
    ["(srfi 132)", "(import (scheme base) (srfi 132)) (list-sort < (list 2 1))"],
    ["(scheme hash-table)", "(import (scheme base) (scheme hash-table)) (make-hash-table)"],
    ["(scheme box)", "(import (scheme base) (scheme box)) (box 1)"],
    ["(scheme eval)", "(import (scheme base) (scheme eval)) (eval 1 (interaction-environment))"],
    ["(only (srfi 132) list-sort)", "(import (scheme base) (only (srfi 132) list-sort)) (list-sort < (list 2 1))"],
    ["define-library importing (srfi 132)", "(define-library (bad-lib) (export f) (import (scheme base) (srfi 132)) (begin (define (f x) (list-sort < x)))) (import (bad-lib)) (f (list 2 1))"],
  ]) {
    const r = await runCompiler(`#!mode=scheme\n${impSrc}`);
    assert.equal(r.rc, -1, `${libLabel} should be refused Fail-Closed`);
    assert.ok(r.stdout.includes("Wasm32 AOT does not bundle VM-only library"), `${libLabel} unexpected msg: ${r.stdout}`);
    assert.ok(!r.stdout.includes("unresolved function symbol"), `${libLabel} leaked raw linker error: ${r.stdout}`);
  }
  for (const [libLabel, impSrc] of [
    ["(scheme cxr)", "(import (scheme base) (scheme cxr)) (caar (quote ((1 2))))"],
    ["(scheme inexact)", "(import (scheme base) (scheme inexact)) (sqrt 9.0)"],
    ["(srfi 1)", "(import (scheme base) (srfi 1)) (iota 3)"],
    ["(srfi 26)", "(import (scheme base) (srfi 26)) ((cut + <> 1) 41)"],
    ["(srfi 151)", "(import (scheme base) (srfi 151)) (bitwise-and 6 3)"],
    ["in-file define-library", "(define-library (my-mod) (export sq) (import (scheme base)) (begin (define (sq x) (* x x)))) (import (my-mod)) (sq 7)"],
  ]) {
    const r = await runCompiler(`#!mode=scheme\n${impSrc}`);
    assert.equal(r.rc, 0, `${libLabel} should compile cleanly: ${r.stdout} ${r.stderr}`);
    parseOk(r.stdout);
  }
  console.log("  [PASS] #1261 Fail-Closed AOT import allowlist (8 unbundled refused cleanly, 6 bundled/in-file OK)");
}

// [13/13] Issue #1406: #!dce=1 zero-heap, initial-pages 32->5, WAT/LIR reduction & CWE-20
console.log("=== [13/13] Issue #1406: #!dce=1 zero-heap, initial-pages 32->5, WAT/LIR reduction & CWE-20 ===");
{
  function readWasmInitialPages(bytes) {
    const readUleb = (pos) => {
      let res = 0, shift = 0;
      while (true) {
        const b = bytes[pos++];
        res |= (b & 0x7f) << shift;
        if ((b & 0x80) === 0) return [res, pos];
        shift += 7;
      }
    };
    let pos = 8;
    while (pos < bytes.byteLength) {
      const sid = bytes[pos++];
      const [slen, start] = readUleb(pos);
      if (sid === 5) {
        const [cnt, p0] = readUleb(start);
        assert.ok(cnt >= 1, "memory section empty");
        const [, p1] = readUleb(p0); // flags
        const [lo] = readUleb(p1);
        return lo;
      }
      pos = start + slen;
    }
    return -1;
  }

  // (a) (+ 1 1): initial-pages 32 -> 5, binary/WAT/LIR shrink, both header orders
  const addOff = parseOk((await runCompiler("#!dce=0\n#!mode=scheme\n(+ 1 1)")).stdout);
  const addOn1 = parseOk((await runCompiler("#!dce=1\n#!mode=scheme\n(+ 1 1)")).stdout);
  const addOn2 = parseOk((await runCompiler("#!mode=scheme\n#!dce=1\n(+ 1 1)")).stdout);
  const addPagesOff = readWasmInitialPages(addOff.wasmBytes);
  const addPagesOn = readWasmInitialPages(addOn1.wasmBytes);
  assert.equal(addPagesOff, 32, `(+ 1 1) dce=0 expected 32 pages, got ${addPagesOff}`);
  assert.equal(addPagesOn, 5, `(+ 1 1) dce=1 expected 5 pages, got ${addPagesOn}`);
  assert.equal(addOn1.wasmBase64, addOn2.wasmBase64, "header order must be deterministic");
  assert.ok(addOn1.wasmBytes.byteLength < addOff.wasmBytes.byteLength,
    `(+ 1 1) dce=1 must shrink wasm: ${addOn1.wasmBytes.byteLength} >= ${addOff.wasmBytes.byteLength}`);
  assert.ok(addOn1.wat.length < addOff.wat.length,
    `(+ 1 1) dce=1 must shrink wat: ${addOn1.wat.length} >= ${addOff.wat.length}`);
  // Since #1409 (CP0+LVN), (+ 1 1) already folds to 2 (117 B LIR) before Pass 135 DCE.
  assert.ok(addOn1.lir.length <= addOff.lir.length && addOn1.lir.length <= 136,
    `(+ 1 1) dce=1 lir must stay minimal: ${addOn1.lir.length} vs ${addOff.lir.length}`);
  assert.equal((await execWasmJs(addOn1.wasmBytes)).rc, 2, "(+ 1 1) dce=1 rc mismatch");
  console.log(`  [PASS] (+ 1 1): ${addOff.wasmBytes.byteLength} -> ${addOn1.wasmBytes.byteLength} B, pages ${addPagesOff} -> ${addPagesOn}, wat ${addOff.wat.length} -> ${addOn1.wat.length}, lir ${addOff.lir.length} -> ${addOn1.lir.length}`);

  // (b) fib(10): initial-pages 32 -> 5, binary/WAT/LIR shrink, rc == 55
  const fibSrc = "(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2))))) (fib 10)";
  const fibOff = parseOk((await runCompiler(`#!mode=scheme\n${fibSrc}`)).stdout);
  const fibOn = parseOk((await runCompiler(`#!dce=1\n#!mode=scheme\n${fibSrc}`)).stdout);
  const fibPagesOff = readWasmInitialPages(fibOff.wasmBytes);
  const fibPagesOn = readWasmInitialPages(fibOn.wasmBytes);
  assert.equal(fibPagesOff, 32, `fib(10) dce=0 expected 32 pages, got ${fibPagesOff}`);
  assert.equal(fibPagesOn, 5, `fib(10) dce=1 expected 5 pages, got ${fibPagesOn}`);
  assert.ok(fibOn.wasmBytes.byteLength < fibOff.wasmBytes.byteLength,
    `fib(10) dce=1 must shrink wasm: ${fibOn.wasmBytes.byteLength} >= ${fibOff.wasmBytes.byteLength}`);
  assert.ok(fibOn.wat.length < fibOff.wat.length,
    `fib(10) dce=1 must shrink wat: ${fibOn.wat.length} >= ${fibOff.wat.length}`);
  assert.ok(fibOn.lir.length < fibOff.lir.length,
    `fib(10) dce=1 must shrink lir: ${fibOn.lir.length} >= ${fibOff.lir.length}`);
  assert.equal((await execWasmJs(fibOn.wasmBytes)).rc, 55, "fib(10) dce=1 rc mismatch");
  console.log(`  [PASS] fib(10): ${fibOff.wasmBytes.byteLength} -> ${fibOn.wasmBytes.byteLength} B, pages ${fibPagesOff} -> ${fibPagesOn}, wat ${fibOff.wat.length} -> ${fibOn.wat.length}, lir ${fibOff.lir.length} -> ${fibOn.lir.length}`);

  // (c) hof (stdlib.wasm.o linked): Fail-Closed heap preservation (pages >= 32), parity == 220
  const hofSrc = [
    "(define nums (list 1 2 3 4 5 6 7 8 9 10))",
    "(define evens (filter even? nums))",
    "(define squares (map (lambda (x) (* x x)) evens))",
    "(define total (fold-left (lambda (acc x) (+ acc x)) 0 squares))",
    "(display total) total",
  ].join("\n");
  const hofOff = parseOk((await runCompiler(`#!mode=scheme\n${hofSrc}`)).stdout);
  const hofOn = parseOk((await runCompiler(`#!dce=1\n#!mode=scheme\n${hofSrc}`)).stdout);
  const hofPagesOn = readWasmInitialPages(hofOn.wasmBytes);
  assert.ok(hofPagesOn >= 32, `hof dce=1 must keep heap >= 32 pages when stdlib linked, got ${hofPagesOn}`);
  const hofExecOff = await execWasmJs(hofOff.wasmBytes);
  const hofExecOn = await execWasmJs(hofOn.wasmBytes);
  assert.equal(hofExecOn.stdout, "220");
  assert.equal(hofExecOn.stdout, hofExecOff.stdout);
  assert.equal(hofExecOn.rc, hofExecOff.rc);
  console.log(`  [PASS] hof (stdlib Fail-Closed): ${hofOff.wasmBytes.byteLength} -> ${hofOn.wasmBytes.byteLength} B, pages=${hofPagesOn} (>=32), stdout="220"`);

  // (d) define-export (0-import) with unreachable dead-helper branch: dead_helper eliminated
  const expSrc = "(define (dead-helper x) (+ (* x 99) 7)) (define-export (add2 (a i64) (b i64)) -> i64 (if #f (dead-helper a) (+ a b)))";
  const expOff = parseOk((await runCompiler(`#!mode=scheme\n${expSrc}`)).stdout);
  const expOn = parseOk((await runCompiler(`#!dce=1\n#!mode=scheme\n${expSrc}`)).stdout);
  // Since #1409 (CP0+LVN), the dead (if #f (dead-helper a) ...) branch is already pruned before Pass 135 DCE.
  assert.ok(!expOn.lir.includes("dead_helper"), "dce=1 LIR must eliminate dead_helper");
  assert.ok(expOn.wasmBytes.byteLength <= expOff.wasmBytes.byteLength,
    `define-export dce=1 must not grow wasm: ${expOn.wasmBytes.byteLength} > ${expOff.wasmBytes.byteLength}`);
  assert.ok(expOn.lir.length <= expOff.lir.length, "define-export dce=1 must not grow LIR");
  const expMod = await WebAssembly.compile(expOn.wasmBytes);
  assert.equal(WebAssembly.Module.imports(expMod).length, 0, "define-export dce=1 must keep 0 imports");
  const expInst = await WebAssembly.instantiate(expMod, {});
  const expCtx = expInst.exports.user_mod_ctx_create(4096, 100n);
  assert.equal(expInst.exports.user_mod_add2(expCtx, 19n, 23n), 42n);
  console.log(`  [PASS] define-export (0-import): ${expOff.wasmBytes.byteLength} -> ${expOn.wasmBytes.byteLength} B, dead_helper eliminated, add2=42`);

  // (e) #!mode=cogen with #!dce=1
  const cgOff = parseOk((await runCompiler("#!mode=cogen\n(status == 200) ? 1 : 0")).stdout);
  const cgOn = parseOk((await runCompiler("#!dce=1\n#!mode=cogen\n(status == 200) ? 1 : 0")).stdout);
  assert.equal(cgOn.fields, "status");
  assert.ok(cgOn.wasmBytes.byteLength <= cgOff.wasmBytes.byteLength, "cogen dce=1 must not grow wasm");
  assert.ok(cgOn.lir.length <= cgOff.lir.length, "cogen dce=1 must not grow LIR");
  const cgMod = await WebAssembly.compile(cgOn.wasmBytes);
  const cgH = createProteusHost();
  const cgI = await WebAssembly.instantiate(cgMod, cgH.imports);
  cgH.setMemory(cgI.exports.memory);
  const cgCtx = cgI.exports.mini_rules_ctx_create(4096, 100n);
  assert.equal(cgI.exports.mini_rules_eval_rule(cgCtx, 200n), 1n);
  assert.equal(cgI.exports.mini_rules_eval_rule(cgCtx, 500n), 0n);
  console.log(`  [PASS] cogen #!dce=1: ${cgOff.wasmBytes.byteLength} -> ${cgOn.wasmBytes.byteLength} B, lir ${cgOff.lir.length} -> ${cgOn.lir.length}`);

  // (f) CWE-20 negative cases
  for (const badHdr of ["#!dce=bad\n#!mode=scheme\n(+ 1 1)", "#!mode=scheme\n#!dce=2\n(+ 1 1)"]) {
    const badRes = await runCompiler(badHdr);
    assert.equal(badRes.rc, -1, `invalid dce header must fail closed: ${badHdr}`);
    assert.ok(badRes.stdout.includes("unsupported dce mode (CWE-20)"), `unexpected msg: ${badRes.stdout}`);
  }
  console.log("  [PASS] CWE-20 invalid #!dce headers rejected Fail-Closed");
}

console.log("PASS: test_proteus_compiler_wasm_e2e (all 13 groups verified)");
'

