#!/usr/bin/env bash
set -euo pipefail

PROTEUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$PROTEUS_DIR"

COMPILER_BIN="${PROTEUS_BIN:-./build/proteus-modular}"
if [ ! -x "$COMPILER_BIN" ]; then
    COMPILER_BIN="./bin/proteus-boot"
fi
if [ ! -x "$COMPILER_BIN" ]; then
    echo "FAIL: Compiler binary not found or not executable: $COMPILER_BIN"
    exit 1
fi

TMPDIR="$(mktemp -d /tmp/proteus_emit_perf_test.XXXXXX)"
trap 'rm -rf "$TMPDIR"' EXIT

echo "=== [1] Static string-append ratchet (Issue #1372) ==="
COUNT_140D=$(grep -c "string-append" src/backends/x86_64/140d_x86_emit.scm || true)
COUNT_150B=$(grep -c "string-append" src/backends/aarch64/150b_aarch64_emit.scm || true)
COUNT_140E=$(grep -c "string-append" src/backends/x86_64/140e_x86_runtime_stubs.scm || true)
COUNT_160B_EMIT=$(grep -c "(emit (string-append" src/backends/c/160b_c_isel.scm || true)
COMBINED=$((COUNT_140D + COUNT_150B))
echo "  140d=$COUNT_140D, 150b=$COUNT_150B, combined=$COMBINED (limit <= 39, baseline 156)"
echo "  140e=$COUNT_140E (limit <= 10, baseline 53)"
echo "  160b '(emit (string-append'=$COUNT_160B_EMIT (limit == 0, baseline 251)"

test "$COMBINED" -le 39 || { echo "FAIL: 140d+150b string-append count $COMBINED > 39"; exit 1; }
test "$COUNT_140E" -le 10 || { echo "FAIL: 140e string-append count $COUNT_140E > 10"; exit 1; }
test "$COUNT_160B_EMIT" -eq 0 || { echo "FAIL: 160b (emit (string-append count $COUNT_160B_EMIT != 0"; exit 1; }
echo "  [PASS] Static string-append ratchet passed."

echo "=== [2] O(1) helpers, linear escapers, and emit-pieces* sink parity ==="
if [ ! -f "build/compiler_passes.scm" ]; then
    echo "FAIL: build/compiler_passes.scm not found (run make build/compiler_passes.scm)"
    exit 1
fi

cat > "$TMPDIR/check_helpers_and_emit.scm" << 'EOF'
(define (fail-if cond msg)
  (if cond
      (begin
        (display "FAIL: ")
        (display msg)
        (newline)
        (exit 1))))

(define (str-equal-assert label got expected)
  (fail-if (not (string=? got expected))
           (string-append label ": expected=" expected " got=" got)))

;; 1. sanitize-label-str
(str-equal-assert "sanitize empty" (sanitize-label-str "") "")
(str-equal-assert "sanitize plain" (sanitize-label-str "foo_bar123") "foo_bar123")
(str-equal-assert "sanitize special" (sanitize-label-str "a+b-c!d?e") "a_plusb_c_excld_pe")
(let* ((long-in (make-string 256 #\a))
       (long-out (sanitize-label-str long-in)))
  (fail-if (not (= (string-length long-out) 256)) "sanitize 256 length"))

;; 2. c-inline-asm-escape
(str-equal-assert "asm-esc empty" (c-inline-asm-escape "") "")
(str-equal-assert "asm-esc plain" (c-inline-asm-escape "mov eax, 1") "mov eax, 1")
(str-equal-assert "asm-esc special" (c-inline-asm-escape "a\\b\"c\\\"d") "a\\\\b\\\"c\\\\\\\"d")
(let* ((big (make-string 200 #\\))
       (esc (c-inline-asm-escape big)))
  (fail-if (not (= (string-length esc) 400)) "asm-esc 200 backslashes -> 400"))

;; 3. register-source-file! / register-function-source-loc! / lookup-function-source-span / loc + reset
(reset-compiler-context!)
(reset-source-file-table!)
(reset-function-source-loc-table!)
(let ((id1 (register-source-file! "a.scm"))
      (id2 (register-source-file! "b.scm"))
      (id1b (register-source-file! "a.scm")))
  (fail-if (not (= id1 id1b)) "register-source-file! idempotent")
  (fail-if (= id1 id2) "register-source-file! distinct IDs")
  (register-function-source-loc! 'my-fn! "a.scm" 10 2)
  (fail-if (not (lookup-function-source-span 'my-fn!)) "span lookup by raw sym")
  (fail-if (not (lookup-function-source-span (mangle-fn-label 'my-fn!)))
           "span lookup by mangled sym")
  (fail-if (not (lookup-function-source-loc 'my-fn!)) "loc lookup by raw sym")
  (fail-if (not (lookup-function-source-loc (mangle-fn-label 'my-fn!)))
           "loc lookup by mangled sym"))
(reset-compiler-context!)
(reset-source-file-table!)
(reset-function-source-loc-table!)
(fail-if (lookup-function-source-span 'my-fn!) "span cleared after reset")
(fail-if (lookup-function-source-loc 'my-fn!) "loc cleared after reset")
(fail-if (not (null? (get-source-file-table))) "source file table cleared after reset")

;; 4. emit-pieces2..6 and emit-pieces-list sink parity
(define (run-pieces)
  (emit-pieces2 "ab" "cd")
  (emit-pieces3 "a" "b" "c")
  (emit-pieces4 "1" "2" "3" "4")
  (emit-pieces5 "p" "q" "r" "s" "t")
  (emit-pieces6 "u" "v" "w" "x" "y" "z")
  (emit-pieces-list '("    " "mov " "rax" ", " "rbx" " ; " "ok")))

(define (read-file-bytes path)
  (let* ((p (open-input-file path))
         (chunks '()))
    (let loop ()
      (let ((ch (read-char p)))
        (if (eof-object? ch)
            (begin
              (close-input-port p)
              (list->string (reverse chunks)))
            (begin
              (set! chunks (cons ch chunks))
              (loop)))))))

(define (capture-direct path thunk)
  (set-emit-line-sink! #f)
  (with-output-to-file path thunk)
  (read-file-bytes path))

(define (capture-sink path thunk)
  (let ((lines '()))
    (set-emit-line-sink! (lambda (s) (set! lines (cons s lines))))
    (thunk)
    (set-emit-line-sink! #f)
    (with-output-to-file path
      (lambda ()
        (for-each (lambda (s)
                    (write-string s)
                    (write-char #\newline))
                  (reverse lines))))
    (read-file-bytes path)))

(let ((d (capture-direct "__EMIT_TMPDIR__/pieces_direct.out" run-pieces))
      (s (capture-sink "__EMIT_TMPDIR__/pieces_sink.out" run-pieces)))
  (str-equal-assert "emit-pieces* direct vs sink" d s))

;; 5. Full backend emitter parity: x86-64, AArch64, and Portable C
(define test-exprs
  '((define (fact n)
      (if (<= n 1) 1 (* n (fact (- n 1)))))
    (define (greet x)
      (if (= x 0) "hello, \"world\"\\!" "proteus"))
    (define (sum-loop n acc)
      (if (= n 0) acc (sum-loop (- n 1) (+ acc n))))
    (let ((r (+ (fact 5) (sum-loop 10 0))))
      (greet r)
      r)))

(define (check-backend-parity label emit-fn)
  (reset-compiler-context!)
  (reset-label-caches!)
  (let* ((lir (run-pass-pipeline test-exprs #f #f))
         (saved-lbl (car *label-counter*))
         (run-emit (lambda ()
                     (set-car! *label-counter* saved-lbl)
                     (emit-fn lir 'none))))
    (let ((d (capture-direct (string-append "__EMIT_TMPDIR__/" label "_direct.out") run-emit))
          (s (capture-sink (string-append "__EMIT_TMPDIR__/" label "_sink.out") run-emit)))
      (fail-if (= (string-length d) 0) (string-append label " empty output"))
      (fail-if (not (string=? d s))
               (string-append label " direct-port vs *emit-line-sink* mismatch")))))

(check-backend-parity "emit-x86-64" emit-x86-64)
(check-backend-parity "emit-aarch64" emit-aarch64)
(check-backend-parity "emit-c" emit-c)

(display "  [PASS] All helper, escaper, emit-pieces*, and 3-backend sink parity checks passed.\n")
EOF

sed -i "s|__EMIT_TMPDIR__|$TMPDIR|g" "$TMPDIR/check_helpers_and_emit.scm"
cat build/compiler_passes.scm "$TMPDIR/check_helpers_and_emit.scm" > "$TMPDIR/runner.scm"
if [ -n "${RUN_SCHEME:-}" ]; then
    # shellcheck disable=SC2086
    $RUN_SCHEME "$TMPDIR/runner.scm"
elif command -v gosh >/dev/null 2>&1; then
    gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I . "$TMPDIR/runner.scm"
else
    python3 -m ilisp "$TMPDIR/runner.scm"
fi
for label in pieces emit-x86-64 emit-aarch64 emit-c; do
    cmp -s "$TMPDIR/${label}_direct.out" "$TMPDIR/${label}_sink.out" || { echo "FAIL: cmp mismatch for $label"; exit 1; }
done

echo "=== [3] CLI --emit-obj vs legacy .s -> --as byte identity ==="
cat > "$TMPDIR/prog.scm" << 'EOF'
(define (fib n)
  (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF
"$COMPILER_BIN" --safepoint-mode=flag --nostdlib "$TMPDIR/prog.scm" > "$TMPDIR/prog.s"
"$COMPILER_BIN" --as --64 "$TMPDIR/prog.s" -o "$TMPDIR/prog_legacy.o"
"$COMPILER_BIN" --safepoint-mode=flag --emit-obj --nostdlib "$TMPDIR/prog.scm" -o "$TMPDIR/prog_direct.o"
cmp -s "$TMPDIR/prog_legacy.o" "$TMPDIR/prog_direct.o" || { echo "FAIL: direct .o != legacy .s -> --as .o"; exit 1; }
echo "  [PASS] CLI --emit-obj matches legacy .s -> --as byte-for-byte."

echo "=== [4] Live compile time & Peak RSS check (backend_x86_codegen_in.scm) ==="
if [ -f "build/backend_x86_codegen_in.scm" ]; then
    START_NS=$(date +%s%N)
    if command -v /usr/bin/time >/dev/null 2>&1; then
        /usr/bin/time -f "  MaxRSS_KB=%M User_s=%U Wall_s=%e" \
            "$COMPILER_BIN" --time-passes build/backend_x86_codegen_in.scm > "$TMPDIR/bx86.s" 2> "$TMPDIR/bx86.err"
        grep -E "MaxRSS_KB=|pass-133|pass-140|Total" "$TMPDIR/bx86.err" || true
    else
        "$COMPILER_BIN" --time-passes build/backend_x86_codegen_in.scm > "$TMPDIR/bx86.s" 2> "$TMPDIR/bx86.err"
        grep -E "pass-133|pass-140|Total" "$TMPDIR/bx86.err" || true
    fi
    END_NS=$(date +%s%N)
    WALL_MS=$(( (END_NS - START_NS) / 1000000 ))
    echo "  Wall time: ${WALL_MS} ms (baseline: 6390 ms wall / 5876 ms pass total)"
    test -s "$TMPDIR/bx86.s" || { echo "FAIL: empty output for backend_x86_codegen_in.scm"; exit 1; }
    echo "  [PASS] Live compile completed cleanly."
else
    echo "  [SKIP] build/backend_x86_codegen_in.scm not present."
fi

echo "SUCCESS: test_compiler_emit_perf_and_determinism PASSED!"
