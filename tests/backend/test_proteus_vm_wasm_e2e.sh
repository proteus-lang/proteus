#!/usr/bin/env bash
# =======================================================================
# E2E Test Suite: Real proteus-vm.wasm (wasm-minimal via --target=wasm-js-via-c)
# Conforms to Issue #1194 (7 Groups + WebAssembly.validate + import whitelist)
# =======================================================================
set -euo pipefail

WASM_BIN="${PROTEUS_VM_WASM:-build/proteus-vm.wasm}"
if [ ! -f "$WASM_BIN" ]; then
  echo "FAIL: $WASM_BIN not found (run 'make wasm-vm' first)" >&2
  exit 1
fi

node --input-type=module - "$WASM_BIN" <<'MJS'
import fs from "node:fs";
import assert from "node:assert/strict";
import { createProteusHost } from "./examples/export/wasm/proteus-wasm-host.js";

const wasmPath = process.argv[2];
const bytes = fs.readFileSync(wasmPath);

// Validate binary & strict 4-import whitelist (CWE-20 / Fail-Closed)
assert.ok(WebAssembly.validate(bytes), `${wasmPath} failed WebAssembly.validate`);
const mod = await WebAssembly.compile(bytes);
const allowed = new Set([
  "env.proteus_host_write",
  "env.proteus_host_read",
  "env.proteus_host_clock_ns",
  "env.proteus_host_io",
]);
const imps = WebAssembly.Module.imports(mod).map((i) => `${i.module}.${i.name}`);
for (const imp of imps) {
  assert.ok(allowed.has(imp), `Disallowed import detected: ${imp}`);
}
assert.ok(bytes.length < 8 * 1024 * 1024, `proteus-vm.wasm exceeds 8 MiB cap: ${bytes.length}`);
console.log(`  [PASS] validate & import whitelist (${bytes.length.toLocaleString()} B, imports=[${imps.join(", ")}])`);

async function runVm(stdin) {
  const host = createProteusHost({ stdin, maxOutputBytes: 256 * 1024 });
  const inst = await WebAssembly.instantiate(mod, host.imports);
  host.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  return { rc, out: host.getStdout(), err: host.getStderr() };
}

// Group 1: Basic arithmetic, recursion, closures, HOF, quicksort
{
  const r1 = await runVm("(+ 1 1)");
  assert.equal(r1.rc, 0);
  assert.equal(r1.out, "\x1f2");

  const r2 = await runVm('(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2))))) (display "fib=") (display (fib 10)) (newline) (fib 10)');
  assert.equal(r2.rc, 0);
  assert.equal(r2.out, "fib=55\n\x1f55");

  const r3 = await runVm('(define (make-adder k) (lambda (x) (+ k x))) (define add10 (make-adder 10)) (display "add10(32) = ") (display (add10 32)) (newline) (add10 32)');
  assert.equal(r3.rc, 0);
  assert.equal(r3.out, "add10(32) = 42\n\x1f42");

  const r4 = await runVm("(define nums (list 1 2 3 4 5 6 7 8 9 10)) (fold-left (lambda (acc x) (+ acc x)) 0 (map (lambda (x) (* x x)) (filter even? nums)))");
  assert.equal(r4.rc, 0);
  assert.equal(r4.out, "\x1f220");

  const r5 = await runVm('(define (qsort xs) (if (null? xs) (quote ()) (let* ((p (car xs)) (rest (cdr xs)) (lo (filter (lambda (x) (< x p)) rest)) (hi (filter (lambda (x) (>= x p)) rest))) (append (qsort lo) (list p) (qsort hi))))) (define data (list 3 1 4 1 5 9 2 6)) (display "sorted = ") (display (qsort data)) (newline) (length (qsort data))');
  assert.equal(r5.rc, 0);
  assert.equal(r5.out, "sorted = (1 1 2 3 4 5 6 9)\n\x1f8");
}
console.log("  [PASS] Group 1: arithmetic, fib(10), closures, HOF, quicksort");

// Group 2: Real copying GC stress (tak(12, 6, 0) = 1 without OOM)
{
  const r = await runVm("#!fuel=100000\n(define (tak x y z) (if (<= x y) z (tak (tak (- x 1) y z) (tak (- y 1) z x) (tak (- z 1) x y)))) (tak 12 6 0)");
  assert.equal(r.rc, 0);
  assert.equal(r.out, "\x1f1");
}
console.log("  [PASS] Group 2: copying GC stress tak(12,6,0) = 1");

// Group 3: R7RS syntax-rules hygienic macros
{
  const r = await runVm(`
    (define-syntax my-when
      (syntax-rules ()
        ((my-when test body ...) (if test (begin body ...) #f))))
    (define-syntax swap!
      (syntax-rules ()
        ((swap! a b) (let ((tmp a)) (set! a b) (set! b tmp)))))
    (define x 10)
    (define y 32)
    (my-when (< x y) (swap! x y))
    (list x y)
  `);
  assert.equal(r.rc, 0);
  assert.equal(r.out, "\x1f(32 10)");
}
console.log("  [PASS] Group 3: R7RS syntax-rules hygienic macros");

// Group 4: In-memory define-library + import & built-in core libs
{
  const r1 = await runVm(`
    (define-library (demo math)
      (export square hypot2)
      (import (scheme base))
      (begin
        (define (square n) (* n n))
        (define (hypot2 a b) (+ (square a) (square b)))))
    (import (demo math))
    (hypot2 3 4)
  `);
  assert.equal(r1.rc, 0);
  assert.equal(r1.out, "\x1f25");

  const r2 = await runVm("(import (scheme char) (scheme cxr) (srfi 1)) (list (char-upcase #\\a) (cadr (quote (10 20 30))) (iota 4))");
  assert.equal(r2.rc, 0);
  assert.equal(r2.out, "\x1f(#\\A 20 (0 1 2 3))");
}
console.log("  [PASS] Group 4: define-library + import & (scheme char)/(scheme cxr)/(srfi 1)");

// Group 5: Numeric tower (exact bignum 50!, exact rational 1/3+1/6, inexact)
{
  const r1 = await runVm("(define (fact n) (if (<= n 1) 1 (* n (fact (- n 1))))) (fact 50)");
  assert.equal(r1.rc, 0);
  assert.equal(r1.out, "\x1f30414093201713378043612608166064768844377641568960512000000000000");

  const r2 = await runVm("(list (+ 1/3 1/6) (inexact (+ 1/3 1/6)))");
  assert.equal(r2.rc, 0);
  assert.ok(r2.out.startsWith("\x1f(1/2 0.5"), `unexpected numeric tower output: ${r2.out}`);
}
console.log("  [PASS] Group 5: numeric tower (50!, 1/3+1/6=1/2, inexact)");

// Group 6: Multiple values (call-with-values) & call/cc-free guard/raise + uncaught Error
{
  const r1 = await runVm("(call-with-values (lambda () (values 10 20)) (lambda (a b) (+ a b)))");
  assert.equal(r1.rc, 0);
  assert.equal(r1.out, "\x1f30");

  const r2 = await runVm("(define (boom) (raise (quote oops))) (guard (e ((eq? e (quote oops)) (quote caught)) (else (quote wrong))) (boom))");
  assert.equal(r2.rc, 0);
  assert.equal(r2.out, "\x1fcaught");

  const r3 = await runVm("(guard (e ((eq? e (quote outer)) 77)) (guard (e2 ((eq? e2 (quote inner)) 1)) (raise (quote outer))))");
  assert.equal(r3.rc, 0);
  assert.equal(r3.out, "\x1f77");

  const r4 = await runVm('(error "kaboom" 42)');
  assert.equal(r4.rc, -1);
  assert.ok(r4.out.startsWith("\x1fError: kaboom"), `unexpected uncaught error output: ${r4.out}`);
}
console.log("  [PASS] Group 6: call-with-values, guard/raise, nested re-raise, uncaught Error");

// Group 7: Fuel exhaustion + CWE-22 VFS traversal rejection + read-only -EROFS
{
  const r1 = await runVm("#!fuel=500\n(let loop ((i 0)) (loop (+ i 1)))");
  assert.equal(r1.rc, -1);
  assert.ok(r1.out.startsWith("\x1fError: proteus-vm: fuel limit exceeded"), `unexpected fuel output: ${r1.out}`);

  const r2 = await runVm('(list (file-exists? "../etc/passwd") (file-exists? "proteus/vfs-probe.txt"))');
  assert.equal(r2.rc, 0);
  assert.equal(r2.out, "\x1f(#f #t)");

  const r3 = await runVm('(open-input-file "../etc/passwd")');
  assert.equal(r3.rc, -1);
  assert.ok(r3.out.startsWith("\x1fError:"), `expected VFS rejection error, got: ${r3.out}`);

  const r4 = await runVm('(guard (e (else (quote ro-blocked))) (open-output-file "x.txt"))');
  assert.equal(r4.rc, 0);
  assert.equal(r4.out, "\x1fro-blocked");
}
console.log("  [PASS] Group 7: fuel exhaustion, CWE-22 VFS guard, and -EROFS write block");

// Group 8: SRFI 88 (disjoint 0x0A keywords), SRFI 89 (define*/lambda*), SRFI 139 (syntax-parameterize)
{
  const r1 = await runVm('(let ((k (string->keyword "alpha"))) (list (keyword? foo:) (keyword? k) (vector? foo:) (symbol? foo:) (keyword->string foo:) (eq? k alpha:)))');
  assert.equal(r1.rc, 0, `SRFI 88 failed: ${r1.out}`);
  assert.equal(r1.out, '\x1f(#t #t #f #f "foo" #t)');

  const r2 = await runVm('(define* (greet name (punct "!") (loud: loud #f)) (string-append (if loud "HI " "hi ") name punct)) (list (greet "w") (greet "w" "?") (greet "w" loud: #t))');
  assert.equal(r2.rc, 0, `SRFI 89 failed: ${r2.out}`);
  assert.equal(r2.out, '\x1f("hi w!" "hi w?" "HI w!")');

  const r3 = await runVm('(define-syntax-parameter it (syntax-rules () ((it) (quote default)))) (define-syntax with-it (syntax-rules () ((with-it v body ...) (syntax-parameterize ((it (syntax-rules () ((it) v)))) body ...)))) (list (it) (with-it 42 (it)) (it))');
  assert.equal(r3.rc, 0, `SRFI 139 failed: ${r3.out}`);
  assert.equal(r3.out, '\x1f(default 42 default)');
}
console.log("  [PASS] Group 8: SRFI 88 disjoint keywords, SRFI 89 define*, SRFI 139 syntax-parameterize");

// Group 9: Issues #1217, #1230, #1231, #1232, #1233 regressions in Wasm32 VM
{
  const r1 = await runVm('(list (cond-expand (srfi-88 (quote ok)) (else (quote no))) (if (memq (quote srfi-225) (features)) #t #f))');
  assert.equal(r1.rc, 0, `#1217 cond-expand/features failed: ${r1.out}`);
  assert.equal(r1.out, "\x1f(ok #t)");

  const r2 = await runVm('(guard (e ((file-error? e) (quote file-err)) (else (quote other))) (open-input-file "../etc/passwd"))');
  assert.equal(r2.rc, 0, `#1230 VFS file-error? failed: ${r2.out}`);
  assert.equal(r2.out, "\x1ffile-err");

  const r3 = await runVm('(list (call-with-values (lambda () (values 1 2 3 4 5 6 7 8)) (lambda xs xs)) (call-with-values (lambda () (call-with-values (lambda () (values 10 20 30)) (lambda (a b c) (values a b c (+ a b) (+ b c))))) (lambda (a b c d e) (list a b c d e))))');
  assert.equal(r3.rc, 0, `#1231/#1232 multi-value failed: ${r3.out}`);
  assert.equal(r3.out, "\x1f((1 2 3 4 5 6 7 8) (10 20 30 30 50))");

  const r4 = await runVm('(list (equal? #u8(0 1 255) (bytevector 0 1 255)) (quote (#u8(1 2) #(#u8(3 4)))))');
  assert.equal(r4.rc, 0, `#1233 #u8(...) literal failed: ${r4.out}`);
  assert.equal(r4.out, "\x1f(#t (#u8(1 2) #(#u8(3 4))))");
}
console.log("  [PASS] Group 9: #1217 cond-expand/features, #1230 VFS file-error?, #1231/#1232 8-value & nested values, #1233 #u8(...)");

console.log("PASS: test_proteus_vm_wasm_e2e (all 9 groups verified)");
MJS
