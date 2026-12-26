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
  assert.equal(snippets.length, 10, `expected 10 non-infinite Scheme snippets, found ${snippets.length}`);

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

console.log("=== [10/10] Issue #1245 escape call/cc, dynamic-wind, multi-shot error, raise-continuable & stdlib ===");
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

  // Multi-shot reentrant call/cc:
  // (a) Guarded: raises clean R7RS error-object with zero trap
  const msInner = "(let ((k #f) (n 0)) (let ((r (call/cc (lambda (c) (set! k c) 1)))) (set! n (+ n 1)) (if (< n 2) (k 2) r)))";
  const msGuarded = `(guard (e (else (display (error-object-message e)) 99)) ${msInner})`;
  const crG = await runCompiler(`#!mode=scheme\n${msGuarded}`);
  assert.equal(crG.rc, 0, `guarded multi-shot compile failed: ${crG.stdout} ${crG.stderr}`);
  const cpG = parseOk(crG.stdout);
  const cmG = await WebAssembly.compile(cpG.wasmBytes);
  const chG = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const cinstG = await WebAssembly.instantiate(cmG, chG.imports);
  chG.setMemory(cinstG.exports.memory);
  const rcG = Number(cinstG.exports.proteus_main());
  assert.equal(rcG, 99, `guarded multi-shot expected rc=99, got rc=${rcG} out=${chG.getStdout()} err=${chG.getStderr()}`);
  assert.ok(chG.getStdout().includes("Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode"),
            `unexpected guarded multi-shot stdout: ${chG.getStdout()}`);
  console.log(`  [PASS] multi-shot call/cc guarded clean R7RS error (rc=${rcG}, 0 trap)`);

  // (b) Bare unguarded: emits clear diagnostic to stderr before terminating
  const crB = await runCompiler(`#!mode=scheme\n(display ${msInner})`);
  assert.equal(crB.rc, 0, `bare multi-shot compile failed: ${crB.stdout} ${crB.stderr}`);
  const cpB = parseOk(crB.stdout);
  const cmB = await WebAssembly.compile(cpB.wasmBytes);
  const chB = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const cinstB = await WebAssembly.instantiate(cmB, chB.imports);
  chB.setMemory(cinstB.exports.memory);
  let bareTrapped = false;
  let rcB = 0;
  try {
    rcB = Number(cinstB.exports.proteus_main());
  } catch (e) {
    bareTrapped = true;
  }
  assert.ok(bareTrapped || rcB !== 0, `bare multi-shot call/cc must not succeed with rc=0`);
  assert.ok(chB.getStderr().includes("Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode"),
            `unexpected bare multi-shot stderr: ${JSON.stringify(chB.getStderr())}`);
  console.log(`  [PASS] multi-shot call/cc bare diagnostic on stderr (${JSON.stringify(chB.getStderr().trim())})`);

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

  const userSampleComp = [
    "(import (scheme base) (scheme write))",
    "(define (product-until-zero lst)",
    "  (call/cc",
    "   (lambda (exit)",
    "     (let loop ((xs lst) (acc 1))",
    "       (cond",
    "         ((null? xs) acc)",
    "         ((= (car xs) 0) (display \"  [ZERO]\") (newline) (exit 0))",
    "         (else (loop (cdr xs) (* acc (car xs)))))))))",
    "(display (product-until-zero (quote (2 3 4)))) (newline)",
    "(display (product-until-zero (quote (2 3 0 99)))) (newline)",
    "(define saved-cont #f)",
    "(let ((result (+ 10 (call/cc (lambda (k) (set! saved-cont k) 5)))))",
    "  (display result) (newline))",
    "(when saved-cont",
    "  (let ((k saved-cont))",
    "    (set! saved-cont #f)",
    "    (k 100)))",
  ].join("\n");
  const crUS = await runCompiler(`#!mode=scheme\n${userSampleComp}`);
  assert.equal(crUS.rc, 0, `user sample compile failed (expected no proteus_gvar_set_excl): ${crUS.stdout} ${crUS.stderr}`);
  const cpUS = parseOk(crUS.stdout);
  const cmUS = await WebAssembly.compile(cpUS.wasmBytes);
  const chUS = createProteusHost({ maxOutputBytes: 256 * 1024 });
  const cinstUS = await WebAssembly.instantiate(cmUS, chUS.imports);
  chUS.setMemory(cinstUS.exports.memory);
  let usTrapped = false;
  let usRc = 0;
  try {
    usRc = Number(cinstUS.exports.proteus_main());
  } catch (e) {
    usTrapped = true;
  }
  const usOut = chUS.getStdout();
  const usErr = chUS.getStderr();
  assert.ok(usOut.includes("24\n") && usOut.includes("0\n") && usOut.includes("15"),
            `user sample AOT expected 24, 0, 15 before re-entry, got: ${JSON.stringify(usOut)}`);
  assert.ok(usTrapped || usRc !== 0, "user sample multi-shot re-entry must fail explicitly in Wasm32 AOT");
  assert.ok(usErr.includes("Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode"),
            `unexpected user sample AOT stderr: ${JSON.stringify(usErr)}`);
  console.log(`  [PASS] #1255 user sample compiles cleanly & reports explicit multi-shot diagnostic (${cpUS.wasmBytes.byteLength} B)`);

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

console.log("PASS: test_proteus_compiler_wasm_e2e (all 12 groups verified)");
'

