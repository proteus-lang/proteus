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

// Group 10: Issue #1234 pure-computation R7RS-large / SRFI libraries + security negative tests
{
  const rJson = await runVm(`(import (scheme json)) (let* ((obj (string->json "{\\"lang\\":\\"scheme\\",\\"n\\":42}"))) (list (cdr (assoc (quote lang) obj)) (cdr (assoc (quote n) obj)) (string? (json->string obj))))`);
  assert.equal(rJson.rc, 0, `(scheme json) failed: ${rJson.out}`);
  assert.equal(rJson.out, '\x1f("scheme" 42 #t)');

  const rRegex = await runVm('(import (scheme regex)) (list (regexp-extract (quote (+ numeric)) "a12b345c6") (regexp-replace-all (rx (+ numeric)) "v1.23" "#"))');
  assert.equal(rRegex.rc, 0, `(scheme regex) failed: ${rRegex.out}`);
  assert.equal(rRegex.out, '\x1f(("12" "345" "6") "v#.#")');

  const rCharset = await runVm('(import (scheme charset)) (let ((cs (char-set-filter char-alphabetic? (string->char-set "a1B2c3")))) (list (char-set-size cs) (char-set-contains? cs #\\B) (char-set-contains? cs #\\2)))');
  assert.equal(rCharset.rc, 0, `(scheme charset) failed: ${rCharset.out}`);
  assert.equal(rCharset.out, '\x1f(3 #t #f)');

  const rTextFlex = await runVm('(import (scheme text) (scheme flexvector)) (let ((t (textual-upcase "proteus")) (fv (flexvector 1 2))) (flexvector-add-back! fv 3) (list (textual-length t) (textual->string t) (flexvector->list fv)))');
  assert.equal(rTextFlex.rc, 0, `(scheme text)/(scheme flexvector) failed: ${rTextFlex.out}`);
  assert.equal(rTextFlex.out, '\x1f(7 "PROTEUS" (1 2 3))');

  const rBsBv = await runVm('(import (srfi 207) (scheme bytevector)) (let ((bs (bytestring "A" 66 67)) (bv (make-bytevector 2 0))) (bytevector-u16-set! bv 0 #x1234 (quote big)) (list (bytestring->list bs) (bytevector-u16-ref bv 0 (quote big))))');
  assert.equal(rBsBv.rc, 0, `(srfi 207)/(scheme bytevector) failed: ${rBsBv.out}`);
  assert.equal(rBsBv.out, '\x1f((#\\A #\\B #\\C) 4660)');

  const rFlShowHv = await runVm('(import (scheme flonum) (srfi 159) (srfi 160 f64)) (let ((v (f64vector 1.5 2.5))) (list (fl+ 1.0 2.5) (show #f "n=" 42) (f64vector-ref v 1)))');
  assert.equal(rFlShowHv.rc, 0, `flonum/show/srfi-160 failed: ${rFlShowHv.out}`);
  assert.equal(rFlShowHv.out, '\x1f(3.5 "n=42" 2.5)');

  // (srfi 27) random-source-randomize! exercises sys-getrandom via env.proteus_host_io op=318 (crypto.getRandomValues)
  const rRand = await runVm('(import (srfi 27) (srfi 194)) (let* ((s (make-random-source))) (random-source-randomize! s) (let ((ri (random-integer 1000)) (g (make-random-integer-generator 10 20))) (let ((x (g))) (list (and (>= ri 0) (< ri 1000)) (and (>= x 10) (< x 20))))))');
  assert.equal(rRand.rc, 0, `(srfi 27)/(srfi 194) failed: ${rRand.out}`);
  assert.equal(rRand.out, '\x1f(#t #t)');

  const rSrfi64 = await runVm('(import (srfi 64)) (test-begin "vm-pure") (test-equal 4 (+ 2 2)) (let ((r (test-runner-current))) (let ((p (test-runner-pass-count r)) (f (test-runner-fail-count r))) (test-end "vm-pure") (list p f)))');
  assert.equal(rSrfi64.rc, 0, `(srfi 64) failed: ${rSrfi64.out}`);
  assert.ok(rSrfi64.out.endsWith('\x1f(1 0)'), `unexpected srfi-64 output: ${rSrfi64.out}`);

  const rPbt = await runVm('(import (srfi 64) (srfi 252) (srfi 194) (proteus property)) (property-random-seed-set! 42) (test-begin "pbt") (test-property (lambda (n) (= (+ n 0) n)) (list (make-random-integer-generator -100 100)) 10) (let ((r (test-runner-current))) (let ((p (test-runner-pass-count r)) (f (test-runner-fail-count r))) (test-end "pbt") (list p f)))');
  assert.equal(rPbt.rc, 0, `(srfi 252)/(proteus property) failed: ${rPbt.out}`);
  assert.ok(rPbt.out.endsWith('\x1f(1 0)'), `unexpected pbt output: ${rPbt.out}`);

  // Negative 1: CWE-400 JSON nesting depth limit
  const deepJson = "[".repeat(120) + "1" + "]".repeat(120);
  const rDeep = await runVm(`(import (scheme json)) (parameterize ((json-nesting-depth-limit 16)) (guard (e ((json-error? e) (quote depth-blocked)) (else (quote other-err))) (string->json "${deepJson}")))`);
  assert.equal(rDeep.rc, 0, `deep JSON guard failed: ${rDeep.out}`);
  assert.equal(rDeep.out, '\x1fdepth-blocked');

  // Negative 2: CWE-400 Fuel limit stops runaway regex/loop workload
  const rFuel = await runVm('#!fuel=500\n(import (scheme regex)) (define re (rx (+ numeric))) (let loop ((i 0)) (regexp-matches re "123456") (loop (+ i 1)))');
  assert.equal(rFuel.rc, -1, `expected fuel trap, got rc=${rFuel.rc} out=${rFuel.out}`);
  assert.ok(rFuel.out.startsWith("\x1fError: proteus-vm: fuel limit exceeded"), `unexpected fuel output: ${rFuel.out}`);

  // Negative 3: CWE-22 VFS blocks show from-file path traversal
  const rVfs = await runVm('(import (srfi 159 columnar)) (guard (e ((file-error? e) (quote vfs-blocked)) (else (quote blocked))) (show #f (from-file "../etc/passwd")))');
  assert.equal(rVfs.rc, 0, `from-file traversal guard failed: ${rVfs.out}`);
  assert.ok(rVfs.out === "\x1fvfs-blocked" || rVfs.out === "\x1fblocked", `unexpected VFS output: ${rVfs.out}`);

  // Negative 4: Sandbox isolation — OS libraries are NOT bundled in proteus-vm.wasm
  const r170 = await runVm('(import (srfi 170)) (pid)');
  assert.equal(r170.rc, -1, `expected (srfi 170) import rejection, got: ${r170.out}`);
  const rProc = await runVm('(import (proteus process)) (process-run (list "true"))');
  assert.equal(rProc.rc, -1, `expected (proteus process) import rejection, got: ${rProc.out}`);
}
console.log("  [PASS] Group 10: pure-computation libs (json, regex, charset, text, flexvector, srfi-207, bytevector, flonum, show, srfi-160, srfi-27/194, srfi-64, srfi-252) + 4 security negatives");

// Execute any vm-* curated snippets declared in site/playground.js
{
  const pgJs = fs.readFileSync("site/playground.js", "utf8");
  const vmModRef = await import("node:vm");
  const re = /(?:if|else if)\s*\(kind === "(vm-[^"]+)"\)\s*\{\s*sourceArea\.value = (\[[\s\S]*?\]\.join\("\\n"\)|"[^"]+");/g;
  let mm;
  let count = 0;
  while ((mm = re.exec(pgJs)) !== null) {
    const id = mm[1];
    const src = vmModRef.runInNewContext(`(${mm[2]})`, Object.create(null));
    const r = await runVm(`#!fuel=100000\n${src}`);
    assert.equal(r.rc, 0, `Playground snippet ${id} failed: ${r.out}`);
    count += 1;
    console.log(`  [PASS] Playground snippet ${id} ok`);
  }
  assert.ok(count >= 2, `expected >= 2 vm-* snippets in site/playground.js, found ${count}`);
}

console.log("PASS: test_proteus_vm_wasm_e2e (all 10 groups verified)");
MJS
