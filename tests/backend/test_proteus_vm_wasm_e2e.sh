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

// Group 11: Issue #1245 VM-native call/cc, dynamic-wind, closure eqv?, 4-byte UTF-8 I/O, apply validation & fuel-bounded bignum
{
  // 11a. All 6 tests/r7rs/test_call_cc.scm scenarios
  const rEsc = await runVm('(call-with-current-continuation (lambda (k) (+ 1 (k 41))))');
  assert.equal(rEsc.rc, 0, `call/cc escape failed: ${rEsc.out}`);
  assert.equal(rEsc.out, "\x1f41");

  const rNorm = await runVm('(call-with-current-continuation (lambda (k) (+ 1 41)))');
  assert.equal(rNorm.rc, 0, `call/cc normal failed: ${rNorm.out}`);
  assert.equal(rNorm.out, "\x1f42");

  const rNest = await runVm('(call-with-current-continuation (lambda (outer) (+ 10 (call-with-current-continuation (lambda (inner) (outer 15))))))');
  assert.equal(rNest.rc, 0, `call/cc nested failed: ${rNest.out}`);
  assert.equal(rNest.out, "\x1f15");

  const rMulti = await runVm('(let ((k #f) (count 0)) (let ((res (call-with-current-continuation (lambda (c) (set! k c) 10)))) (if (< count 1) (begin (set! count (+ count 1)) (k 200)) res)))');
  assert.equal(rMulti.rc, 0, `call/cc multishot failed: ${rMulti.out}`);
  assert.equal(rMulti.out, "\x1f200");

  const rDwBasic = await runVm('(let ((log (quote ()))) (let ((r (dynamic-wind (lambda () (set! log (cons (quote a) log))) (lambda () (set! log (cons (quote t) log)) 7) (lambda () (set! log (cons (quote b) log)))))) (cons r (reverse log))))');
  assert.equal(rDwBasic.rc, 0, `dynamic-wind basic failed: ${rDwBasic.out}`);
  assert.equal(rDwBasic.out, "\x1f(7 a t b)");

  const rDwEsc = await runVm('(let ((log (quote ()))) (let ((r (call-with-current-continuation (lambda (k) (dynamic-wind (lambda () (set! log (cons (quote a1) log))) (lambda () (dynamic-wind (lambda () (set! log (cons (quote a2) log))) (lambda () (k 888)) (lambda () (set! log (cons (quote b2) log))))) (lambda () (set! log (cons (quote b1) log)))))))) (cons r (reverse log))))');
  assert.equal(rDwEsc.rc, 0, `dynamic-wind escape failed: ${rDwEsc.out}`);
  assert.equal(rDwEsc.out, "\x1f(888 a1 a2 b2 b1)");

  const rDwRe = await runVm('(let ((log (quote ())) (k #f) (n 0)) (let ((r (dynamic-wind (lambda () (set! log (cons (quote a) log))) (lambda () (call-with-current-continuation (lambda (c) (set! k c) 1))) (lambda () (set! log (cons (quote b) log)))))) (set! n (+ n 1)) (set! log (cons n log)) (if (< n 2) (k 2) (cons r (reverse log)))))');
  assert.equal(rDwRe.rc, 0, `dynamic-wind re-entry failed: ${rDwRe.out}`);
  assert.equal(rDwRe.out, "\x1f(2 a b 1 a b 2)");

  const rMv1 = await runVm('(call-with-values (lambda () (call-with-current-continuation (lambda (k) (k 10 20)))) (lambda (a b) (+ a b)))');
  assert.equal(rMv1.rc, 0, `call/cc multi-value direct failed: ${rMv1.out}`);
  assert.equal(rMv1.out, "\x1f30");

  const rMv2 = await runVm('(call-with-values (lambda () (call-with-current-continuation (lambda (k) (call-with-values (lambda () (values 10 20)) k)))) (lambda (a b) (+ a b)))');
  assert.equal(rMv2.rc, 0, `call/cc multi-value via values failed: ${rMv2.out}`);
  assert.equal(rMv2.out, "\x1f30");

  // 11b. Macro-wrapped dynamic-wind + call/cc re-entry (R7RS §6.10)
  const rMacroDw = await runVm('(define-syntax run-test (syntax-rules () ((run-test e) (guard (ex (else ex)) e)))) (run-test (let ((path (quote ())) (c #f)) (let ((add (lambda (s) (set! path (cons s path))))) (dynamic-wind (lambda () (add (quote connect))) (lambda () (add (call-with-current-continuation (lambda (c0) (set! c c0) (quote talk1))))) (lambda () (add (quote disconnect)))) (if (< (length path) 4) (c (quote talk2)) (reverse path)))))');
  assert.equal(rMacroDw.rc, 0, `macro-wrapped dynamic-wind call/cc failed: ${rMacroDw.out}`);
  assert.equal(rMacroDw.out, "\x1f(connect talk1 disconnect connect talk2 disconnect)");

  // 11c. eqv? closure identity (direct, first-class, apply, macro-wrapped)
  const rEqv = await runVm('(define-syntax idm (syntax-rules () ((idm x) x))) (let ((g (lambda () 1))) (list (eqv? g g) (let ((f eqv?)) (f g g)) (apply eqv? (list g g)) (idm (eqv? g g))))');
  assert.equal(rEqv.rc, 0, `eqv? closure identity failed: ${rEqv.out}`);
  assert.equal(rEqv.out, "\x1f(#t #t #t #t)");

  // 11d. 4-byte UTF-8 supplementary-plane I/O (#\x10F700..#\x10F702)
  const rUtf8 = await runVm('(let ((in (open-input-string (string #\\x10F700 #\\x10F701 #\\x10F702)))) (let* ((c0 (peek-char in)) (c1 (read-char in)) (c2 (read-char in)) (c3 (read-char in)) (out (open-output-string))) (write-char #\\x10F700 out) (list (char=? c0 #\\x10F700) (char=? c1 #\\x10F700) (char=? c2 #\\x10F701) (char=? c3 #\\x10F702) (string=? (get-output-string out) (string #\\x10F700)))))');
  assert.equal(rUtf8.rc, 0, `4-byte UTF-8 I/O failed: ${rUtf8.out}`);
  assert.equal(rUtf8.out, "\x1f(#t #t #t #t #t)");

  // 11e. Improper/non-list apply caught by guard (no Wasm OOB trap)
  const rApplyErr = await runVm('(list (guard (e (else (quote ok1))) (apply + 3)) (guard (e (else (quote ok2))) (apply + (quote (2 3 . 4)))))');
  assert.equal(rApplyErr.rc, 0, `apply error guard failed: ${rApplyErr.out}`);
  assert.equal(rApplyErr.out, "\x1f(ok1 ok2)");

  // 11f. #1304 IEEE-754 binary64 flonum epsilon convergence + CWE-400 exact bignum fuel guard
  const rEps = await runVm('(do ((eps 1.0 (* eps 2.0))) ((= eps (+ eps 1.0)) eps))');
  assert.equal(rEps.rc, 0, `expected binary64 epsilon convergence rc=0, got ${rEps.rc} out=${rEps.out}`);
  assert.equal(rEps.out, "\x1f9007199254740992.0");

  const t0 = Date.now();
  const rBnFuel = await runVm('#!fuel=400000\n(do ((n 1 (* n 2))) (#f n))');
  const elapsed = Date.now() - t0;
  assert.equal(rBnFuel.rc, -1, `expected fuel error rc=-1, got ${rBnFuel.rc} out=${rBnFuel.out}`);
  assert.ok(rBnFuel.out.includes("fuel limit exceeded"), `unexpected bignum fuel output: ${rBnFuel.out}`);
  assert.ok(elapsed < 3000, `bignum fuel guard took too long: ${elapsed}ms`);
}
console.log("  [PASS] Group 11: #1245 VM call/cc (6 scenarios + macro dynamic-wind), closure eqv?, UTF-8 #\\x10F700 I/O, apply guard, fuel-bounded bignum");

// Group 12: #1255 (import (scheme base)) call/cc preservation, cross-form top-level continuation re-entry & CWE-400 fuel bound
{
  const userSample = [
    "(import (scheme base)",
    "        (scheme write))",
    "(define (product-until-zero lst)",
    "  (call/cc",
    "   (lambda (exit)",
    "     (let loop ((xs lst) (acc 1))",
    "       (cond",
    "         ((null? xs) acc)",
    "         ((= (car xs) 0)",
    '          (display "  [0を検出！残りをスキップします]")',
    "          (newline)",
    "          (exit 0))",
    "         (else",
    "          (loop (cdr xs) (* acc (car xs)))))))))",
    '(display "=== 例1: 大域脱出 ===\\n")',
    '(display "結果1 (2 3 4): ")',
    "(display (product-until-zero '(2 3 4)))",
    "(newline)",
    '(display "結果2 (2 3 0 99): ")',
    "(display (product-until-zero '(2 3 0 99)))",
    "(newline)",
    "(newline)",
    "(define saved-cont #f)",
    '(display "=== 例2: 継続の保存と再利用 ===\\n")',
    "(let ((result (+ 10 (call/cc",
    "                     (lambda (k)",
    "                       (set! saved-cont k)",
    "                       5)))))",
    '  (display "計算結果 (+ 10 x): ")',
    "  (display result)",
    "  (newline))",
    "(when saved-cont",
    '  (display "保存した継続を 100 で呼び出します...\\n")',
    "  (let ((k saved-cont))",
    "    (set! saved-cont #f)",
    "    (k 100)))",
  ].join("\n");

  const rUser = await runVm(`#!fuel=10000\n${userSample}`);
  assert.equal(rUser.rc, 0, `user sample failed: rc=${rUser.rc} out=${rUser.out}`);
  assert.ok(rUser.out.includes("結果1 (2 3 4): 24"), `missing 24: ${rUser.out}`);
  assert.ok(rUser.out.includes("[0を検出！残りをスキップします]"), `missing zero msg: ${rUser.out}`);
  assert.ok(rUser.out.includes("結果2 (2 3 0 99):   [0を検出！残りをスキップします]\n0"), `missing 0: ${rUser.out}`);
  assert.ok(rUser.out.includes("計算結果 (+ 10 x): 15"), `missing 15: ${rUser.out}`);
  assert.ok(rUser.out.includes("保存した継続を 100 で呼び出します..."), `missing reentry msg: ${rUser.out}`);
  assert.ok(rUser.out.includes("計算結果 (+ 10 x): 110"), `missing 110: ${rUser.out}`);

  // rename / r5rs / define-library preserve VM-native call/cc, dynamic-wind, values, call-with-values, procedure?
  const rRename = await runVm("(import (rename (scheme base) (call/cc my-cc))) (list (procedure? my-cc) (my-cc (lambda (k) (+ 1 (k 41)))))");
  assert.equal(rRename.rc, 0, `rename (scheme base) failed: ${rRename.out}`);
  assert.equal(rRename.out, "\x1f(#t 41)");

  const rR5rs = await runVm("(import (scheme r5rs)) (call-with-values (lambda () (call-with-current-continuation (lambda (k) (k 10 32)))) (lambda (a b) (+ a b)))");
  assert.equal(rR5rs.rc, 0, `import (scheme r5rs) failed: ${rR5rs.out}`);
  assert.equal(rR5rs.out, "\x1f42");

  const rLib = await runVm("(define-library (cc-test) (export run) (import (scheme base)) (begin (define (run) (call/cc (lambda (k) (k 77)))))) (import (cc-test)) (run)");
  assert.equal(rLib.rc, 0, `define-library call/cc failed: ${rLib.out}`);
  assert.equal(rLib.out, "\x1f77");

  // Cross-chunk continuation re-entry across define-syntax boundary
  const rCross = await runVm([
    "(import (scheme base) (scheme write))",
    "(define saved #f)",
    "(define out '())",
    "(let ((v (+ 10 (call/cc (lambda (k) (set! saved k) 5)))))",
    "  (set! out (cons v out)))",
    "(define-syntax id-m (syntax-rules () ((id-m x) x)))",
    "(when saved",
    "  (let ((k saved))",
    "    (set! saved #f)",
    "    (k (id-m 100))))",
    "(reverse out)",
  ].join("\n"));
  assert.equal(rCross.rc, 0, `cross-chunk re-entry failed: ${rCross.out}`);
  assert.equal(rCross.out, "\x1f(15 110)");

  // Tail-position call/cc cross-chunk re-entry (vm-cont-top-ret? path)
  const rTail = await runVm([
    "(import (scheme base))",
    "(define saved #f)",
    "(define done #f)",
    "(define r (call/cc (lambda (k) (set! saved k) 1)))",
    "(define-syntax id-t (syntax-rules () ((id-t x) x)))",
    "(when (not done)",
    "  (set! done #t)",
    "  (saved (id-t 99)))",
    "r",
  ].join("\n"));
  assert.equal(rTail.rc, 0, `tail cross-chunk re-entry failed: ${rTail.out}`);
  assert.equal(rTail.out, "\x1f99");

  // CWE-400 negative test: omitting (set! saved-cont #f) stops cleanly at fuel limit
  const t0Loop = Date.now();
  const rInf = await runVm([
    "#!fuel=10000",
    "(import (scheme base))",
    "(define saved-cont #f)",
    "(let ((r (+ 10 (call/cc (lambda (k) (set! saved-cont k) 5))))) r)",
    "(define-syntax id-inf (syntax-rules () ((id-inf x) x)))",
    "(when saved-cont (saved-cont (id-inf 100)))",
  ].join("\n"));
  const dtLoop = Date.now() - t0Loop;
  assert.equal(rInf.rc, -1, `expected fuel error rc=-1 for infinite re-entry, got ${rInf.rc} out=${rInf.out}`);
  assert.ok(rInf.out.includes("fuel limit exceeded"), `unexpected infinite re-entry out: ${rInf.out}`);
  assert.ok(dtLoop < 5000, `infinite re-entry fuel guard took too long: ${dtLoop}ms`);
}
console.log("  [PASS] Group 12: #1255 (scheme base)/rename/r5rs/lib call/cc, user sample verbatim, cross-chunk re-entry, CWE-400 fuel bound");

// Group 13: #1324 Controlled non-trapping (exit) / (emergency-exit), non-forgeable sentinel, dynamic-wind & CWE-400 fuel bound
{
  const rExit0 = await runVm("(exit)");
  assert.equal(rExit0.rc, 0);
  assert.equal(rExit0.out, "\x1f0");

  const rExitDisp0 = await runVm('(display "hi") (exit 0) (display "never")');
  assert.equal(rExitDisp0.rc, 0);
  assert.equal(rExitDisp0.out, "hi\x1f0");

  const rExit42 = await runVm('(display "hi") (exit 42) (display "never")');
  assert.equal(rExit42.rc, 0);
  assert.equal(rExit42.out, "hi\x1f42");

  for (const [expr, expected] of [
    ["(exit #t)", "\x1f0"],
    ["(exit #f)", "\x1f1"],
    ["(exit -1)", "\x1f-1"],
    ['(exit "bad")', "\x1f1"],
  ]) {
    const r = await runVm(expr);
    assert.equal(r.rc, 0, `${expr} failed: ${r.out}`);
    assert.equal(r.out, expected, `${expr} unexpected output: ${JSON.stringify(r.out)}`);
  }

  const rExitImp = await runVm("(import (scheme base) (scheme process-context)) (exit 55)");
  assert.equal(rExitImp.rc, 0);
  assert.equal(rExitImp.out, "\x1f55");

  const rExitRen = await runVm("(import (scheme base) (rename (scheme process-context) (exit my-exit))) (my-exit 7)");
  assert.equal(rExitRen.rc, 0);
  assert.equal(rExitRen.out, "\x1f7");

  // Uncatchable by user guard / with-exception-handler
  const rGuard = await runVm("(guard (e (else (quote caught))) (exit 13))");
  assert.equal(rGuard.rc, 0);
  assert.equal(rGuard.out, "\x1f13");

  const rWeh = await runVm("(with-exception-handler (lambda (e) (quote caught)) (lambda () (exit 14)))");
  assert.equal(rWeh.rc, 0);
  assert.equal(rWeh.out, "\x1f14");

  // Non-forgeable exit sentinel (CWE-704 / CWE-755)
  const rForge = await runVm("(guard (e (else (quote forged-caught))) (raise (cons (quote %vm-exit-escape) 0)))");
  assert.equal(rForge.rc, 0);
  assert.equal(rForge.out, "\x1fforged-caught");

  // dynamic-wind after-thunk runs on exit, skipped on emergency-exit
  const rDwExit = await runVm('(dynamic-wind (lambda () #f) (lambda () (exit 5)) (lambda () (display "after")))');
  assert.equal(rDwExit.rc, 0);
  assert.equal(rDwExit.out, "after\x1f5");

  const rDwEm = await runVm('(dynamic-wind (lambda () #f) (lambda () (emergency-exit 6)) (lambda () (display "after")))');
  assert.equal(rDwEm.rc, 0);
  assert.equal(rDwEm.out, "\x1f6");

  // Re-entrant (exit 99) inside dynamic-wind after-thunk terminates cleanly
  const rDwReExit = await runVm('(dynamic-wind (lambda () #f) (lambda () (exit 5)) (lambda () (exit 99)))');
  assert.equal(rDwReExit.rc, 0);
  assert.equal(rDwReExit.out, "\x1f99");

  // Infinite loop inside dynamic-wind after-thunk during exit stays Fuel-bounded (CWE-400)
  const t0Dw = Date.now();
  const rDwFuel = await runVm("#!fuel=20000\n(dynamic-wind (lambda () #f) (lambda () (exit 0)) (lambda () (let loop () (loop))))");
  const dtDw = Date.now() - t0Dw;
  assert.equal(rDwFuel.rc, -1, `expected fuel error rc=-1 inside after-thunk, got ${rDwFuel.rc} out=${rDwFuel.out}`);
  assert.ok(rDwFuel.out.includes("fuel limit exceeded"), `unexpected after-thunk fuel out: ${rDwFuel.out}`);
  assert.ok(dtDw < 5000, `after-thunk fuel guard took too long: ${dtDw}ms`);
}
console.log("  [PASS] Group 13: #1324 controlled (exit)/(emergency-exit), import/rename, non-forgeable tag, dynamic-wind & CWE-400 fuel bound");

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

console.log("PASS: test_proteus_vm_wasm_e2e (all 13 groups verified)");
MJS
