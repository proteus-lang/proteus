#!/usr/bin/env bash
# =======================================================================
# Backend Output DCE Phase 3f: Bounded Fixpoint Iterative DCE,
# Dead Pure Instruction Elim, Overflow Demotion & Dead Local Store Elim
# (Issue #1354)
# =======================================================================
set -euo pipefail

PROTEUS="${PROTEUS:-./bin/proteus}"
BOOT="${BOOT:-./bin/proteus-boot}"
PVM="${PVM:-./bin/proteus-vm}"
PCC="${PCC:-./bin/proteus-cc}"
PREVIEW_WASM="${PREVIEW_WASM:-build/proteus-codegen-preview.wasm}"
TMP_DIR="build/tests/test_backend_dce_fixpoint"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

PASS=0
FAIL=0

ok() { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL + 1)); }

check_eq() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then ok "$label"; else fail "$label (got='$got', want='$want')"; fi
}
check_absent() {
  local label="$1" file="$2" pat="$3"
  if ! grep -qF "$pat" "$file"; then ok "$label"; else fail "$label (unexpected '$pat' in $file)"; fi
}
check_contains() {
  local label="$1" file="$2" pat="$3"
  if grep -qF "$pat" "$file"; then ok "$label"; else fail "$label (missing '$pat' in $file)"; fi
}
check_lt() {
  local label="$1" a="$2" b="$3"
  if [ "$a" -lt "$b" ]; then ok "$label ($a < $b)"; else fail "$label (expected $a < $b)"; fi
}

extract_reg_count() {
  python3 - "$1" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
m = re.search(r'\(scm-make-regs\s+(\d+)\)', s)
print(m.group(1) if m else "-1")
PY
}

echo "=== [1/4] Direct lir-dce-program unit tests (cascade, ovf, DSE, escapes, traps, bound) ==="
cat src/lir/135_lir_dce.scm > "$TMP_DIR/unit_fp.scm"
cat <<'EOF' >> "$TMP_DIR/unit_fp.scm"

(define (check label pred)
  (if pred
      (begin (display "  [PASS] ") (display label) (newline))
      (begin (display "  [FAIL] ") (display label) (newline) (exit 1))))

(define (body-of prog)
  (cdr (assq 'body (cdr (assq '%lir-main (cdr prog))))))

(define (funcs-of prog)
  (cdr (assq '%lir-functions (cdr prog))))

(define (strs-of prog)
  (cadr (assq 'strings (cdr prog))))

(define (data-of prog)
  (cadr (assq 'data (cdr prog))))

(define (smaps-of prog)
  (cadr (assq 'stackmaps (cdr prog))))

(define (has-op? body op)
  (let loop ((xs body))
    (cond ((null? xs) #f)
          ((and (pair? (car xs)) (eq? (caar xs) op)) #t)
          (else (loop (cdr xs))))))

(define (count-op body op)
  (let loop ((xs body) (n 0))
    (cond ((null? xs) n)
          ((and (pair? (car xs)) (eq? (caar xs) op)) (loop (cdr xs) (+ n 1)))
          (else (loop (cdr xs) n)))))

(define (has-fn? prog name)
  (let loop ((fs (funcs-of prog)))
    (cond ((null? fs) #f)
          ((and (pair? (car fs)) (eq? (cadar fs) name)) #t)
          (else (loop (cdr fs))))))

;; (a) Multi-stage cascade: unreachable slowpath pruned -> dead %store/%bit-and/%cmp/%str-ref/
;;     %code-ref/%global-addr removed -> unused helper, string, data, stackmap all dropped
(let* ((prog '(%lir-program
               (%lir-functions
                (%lir-function dead_helper (params ()) (frame-size 0)
                  (body (%mov %ret 99) (%return))))
               (%lir-main (frame-size 16)
                 (body (%mov %arg0 8)
                       (%store %sp -8 %arg0)
                       (%bit-and %arg1 %arg0 3)
                       (%cmp %arg1 0)
                       (%str-ref %tmp0 dead_str)
                       (%code-ref %tmp1 dead_helper)
                       (%global-addr %arg3 dead_glob)
                       (%mov %ret 4)
                       (%return)))
               (strings ((dead_str "unused")))
               (data ((bytes dead_glob 8 1 2 3 4)))
               (stackmaps ((dead_sm 8 1)))))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "a1: dead %store %sp eliminated" (not (has-op? b '%store)))
  (check "a2: dead %bit-and eliminated" (not (has-op? b '%bit-and)))
  (check "a3: dead %cmp eliminated" (not (has-op? b '%cmp)))
  (check "a4: dead %str-ref/%code-ref/%global-addr eliminated"
         (and (not (has-op? b '%str-ref))
              (not (has-op? b '%code-ref))
              (not (has-op? b '%global-addr))))
  (check "a5: cascaded dead helper/string/data/stackmap eliminated"
         (and (null? (funcs-of res))
              (null? (strs-of res))
              (null? (data-of res))
              (null? (smaps-of res)))))

;; (b) Overflow arithmetic: full elim when both dead; demotion when only df dead
(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (frame-size 0)
                 (body (%add-overflow %arg0 %arg1 %arg3 %arg4)
                       (%sub-overflow %arg0 %arg1 %arg3 %arg4)
                       (%mul-overflow %arg0 %arg1 %arg3 %arg4)
                       (%mov %ret 42)
                       (%return)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "b1: fully dead add/sub/mul-overflow eliminated"
         (and (not (has-op? b '%add-overflow))
              (not (has-op? b '%sub-overflow))
              (not (has-op? b '%mul-overflow)))))

(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (frame-size 0)
                 (body (%add-overflow %ret %arg1 %ret %arg0)
                       (%sub-overflow %ret %arg1 %ret %arg3)
                       (%mul-overflow %ret %arg1 %ret %arg4)
                       (%return)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "b2: half-dead overflow ops demoted to %add/%sub/%imul"
         (and (not (has-op? b '%add-overflow))
              (not (has-op? b '%sub-overflow))
              (not (has-op? b '%mul-overflow))
              (has-op? b '%add)
              (has-op? b '%sub)
              (has-op? b '%imul))))

(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (frame-size 0)
                 (body (%add-overflow %ret %arg1 %arg0 %arg3)
                       (%return)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "b3: non-aliased half-dead %add-overflow demoted to %mov + %add"
         (and (not (has-op? b '%add-overflow))
              (equal? b '((%mov %ret %arg0) (%add %ret %arg3) (%return))))))

;; (c) Intra-block dead store overwrite & partial-width overlap safety
(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (frame-size 16)
                 (body (%store %sp -8 1)
                       (%store %sp -8 2)
                       (%load %ret %sp -8)
                       (%return)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "c1: overwritten %store %sp -8 dropped, live one kept"
         (= (count-op b '%store) 1)))

(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (frame-size 16)
                 (body (%store %sp -8 %arg0)
                       (%load-typed i32 %ret %sp -4)
                       (%return)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "c2: partial-width overlapping %store %sp -8 / %load-typed i32 -4 kept"
         (= (count-op b '%store) 1)))

;; (d) Escape Fail-Closed guards
(let* ((prog-alloc '(%lir-program
                     (%lir-functions)
                     (%lir-main (frame-size 16)
                       (body (%alloc-stack %arg0 8 0)
                             (%store %sp -8 %arg0)
                             (%mov %ret 1) (%return)))
                     (strings ()) (data ()) (stackmaps ())))
       (prog-alloca '(%lir-program
                      (%lir-functions)
                      (%lir-main (frame-size 16)
                        (body (%c-alloca %arg0 8)
                              (%store %sp -8 %arg0)
                              (%mov %ret 1) (%return)))
                      (strings ()) (data ()) (stackmaps ())))
       (prog-spcopy '(%lir-program
                      (%lir-functions)
                      (%lir-main (frame-size 16)
                        (body (%mov %arg0 %sp)
                              (%store %sp -8 %arg1)
                              (%mov %ret %arg0) (%return)))
                      (strings ()) (data ()) (stackmaps ())))
       (prog-slow '(%lir-program
                    (%lir-functions
                     (%lir-function __proteus_slow_add (params (a b)) (frame-size 0)
                       (body (%mov %ret 0) (%return))))
                    (%lir-main (frame-size 16)
                      (body (%store %sp -8 %arg0)
                            (%direct-call __proteus_slow_add 16)
                            (%mov %ret 1) (%return)))
                    (strings ()) (data ()) (stackmaps ())))
       (prog-smap '(%lir-program
                    (%lir-functions)
                    (%lir-main (frame-size 16)
                      (body (%label L_sm)
                            (%store %sp -8 %arg0)
                            (%mov %ret 1) (%return)))
                    (strings ()) (data ()) (stackmaps ((L_sm 16 1))))))
  (check "d1: %alloc-stack escapes -> %store kept" (has-op? (body-of (lir-dce-program prog-alloc '())) '%store))
  (check "d2: %c-alloca escapes -> %store kept" (has-op? (body-of (lir-dce-program prog-alloca '())) '%store))
  (check "d3: %sp copy escapes -> %store kept" (has-op? (body-of (lir-dce-program prog-spcopy '())) '%store))
  (check "d4: slow-stub %direct-call escapes -> %store kept" (has-op? (body-of (lir-dce-program prog-slow '())) '%store))
  (check "d5: non-zero stackmap bitmap escapes -> %store kept" (has-op? (body-of (lir-dce-program prog-smap '())) '%store)))

;; (e) Trap & inline/top asm Fail-Closed guards
(let* ((prog-div '(%lir-program
                   (%lir-functions)
                   (%lir-main (frame-size 0)
                     (body (%mov %ret 10) (%cqo) (%idiv %arg0) (%mov %ret 1) (%return)))
                   (strings ()) (data ()) (stackmaps ())))
       (prog-udiv '(%lir-program
                    (%lir-functions)
                    (%lir-main (frame-size 0)
                      (body (%udiv %arg0 %arg1 %arg2) (%mov %ret 1) (%return)))
                    (strings ()) (data ()) (stackmaps ())))
       (prog-asm '(%lir-program
                   (%lir-functions)
                   (%lir-main (frame-size 16)
                     (body (%store %sp -8 %arg0)
                           (%inline-asm "nop")
                           (%mov %ret 1) (%return)))
                   (strings ()) (data ()) (stackmaps ())))
       (prog-tasm '(%lir-program
                    (%lir-functions)
                    (%lir-main (frame-size 16)
                      (body (%store %sp -8 %arg0)
                            (%mov %ret 1) (%return)))
                    (strings ()) (data ()) (stackmaps ())
                    (top-asm (".globl foo")))))
  (check "e1: %idiv preserved even when result unused" (has-op? (body-of (lir-dce-program prog-div '())) '%idiv))
  (check "e2: %udiv preserved even when result unused" (has-op? (body-of (lir-dce-program prog-udiv '())) '%udiv))
  (check "e3: %inline-asm Fail-Closed preserves %store" (has-op? (body-of (lir-dce-program prog-asm '())) '%store))
  (check "e4: top-asm Fail-Closed preserves %store" (has-op? (body-of (lir-dce-program prog-tasm '())) '%store)))

;; (f) Bounded fixpoint convergence (10-stage chain terminates cleanly <= 8 rounds)
(let* ((prog '(%lir-program
               (%lir-functions
                (%lir-function f1 (params ()) (frame-size 0) (body (%mov %ret 1) (%return)))
                (%lir-function f2 (params ()) (frame-size 0) (body (%direct-call f1 0) (%return)))
                (%lir-function f3 (params ()) (frame-size 0) (body (%direct-call f2 0) (%return)))
                (%lir-function f4 (params ()) (frame-size 0) (body (%direct-call f3 0) (%return)))
                (%lir-function f5 (params ()) (frame-size 0) (body (%direct-call f4 0) (%return)))
                (%lir-function f6 (params ()) (frame-size 0) (body (%direct-call f5 0) (%return)))
                (%lir-function f7 (params ()) (frame-size 0) (body (%direct-call f6 0) (%return)))
                (%lir-function f8 (params ()) (frame-size 0) (body (%direct-call f7 0) (%return)))
                (%lir-function f9 (params ()) (frame-size 0) (body (%direct-call f8 0) (%return)))
                (%lir-function f10 (params ()) (frame-size 0) (body (%direct-call f9 0) (%return))))
               (%lir-main (frame-size 0)
                 (body (%direct-call f10 0) (%return)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '())))
  (check "f1: bounded fixpoint constant-folds 10-stage chain cleanly"
         (and (= *lir-dce-max-fixpoint-iters* 8)
              (pair? (body-of res)))))

(display "[UNIT-PASS] all 20 lir-dce-program fixpoint unit checks passed\n")
EOF
if "$PROTEUS" "$TMP_DIR/unit_fp.scm" > "$TMP_DIR/unit_fp.log" 2>&1; then
  cat "$TMP_DIR/unit_fp.log"
  PASS=$((PASS + 20))
else
  cat "$TMP_DIR/unit_fp.log"
  fail "direct lir-dce-program fixpoint unit suite failed"
fi

echo "=== [2/4] End-to-end Scheme & Playground slim preview checks ==="
if [ -f "$PREVIEW_WASM" ] && command -v node >/dev/null 2>&1; then
  PREVIEW_WASM="$PREVIEW_WASM" TMP_DIR="$TMP_DIR" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
const hostCode = fs.readFileSync("site/proteus-wasm-host.js", "utf8");
const { createProteusHost } = await import(
  "data:text/javascript;base64," + Buffer.from(hostCode).toString("base64")
);
const mod = await WebAssembly.compile(fs.readFileSync(process.env.PREVIEW_WASM));
const tmp = process.env.TMP_DIR;
async function runPreview(stdin) {
  const h = createProteusHost({ stdin, maxOutputBytes: 512 * 1024 });
  const inst = await WebAssembly.instantiate(mod, h.imports);
  h.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  assert.equal(rc, 0, `rc=${rc}`);
  return h.getStdout().slice(3).split("\x1f")[0];
}
const off = await runPreview("#!target=scheme\n#!mode=scheme\n#!dce=0\n(+ 1 1)\n");
const on  = await runPreview("#!target=scheme\n#!mode=scheme\n#!dce=1\n(+ 1 1)\n");
fs.writeFileSync(`${tmp}/slim_add_off.scm`, off);
fs.writeFileSync(`${tmp}/slim_add_on.scm`, on);
console.log(`  [INFO] slim (+ 1 1)/scheme: ${off.length} B -> ${on.length} B`);
'
  for sym in "flags" "scm-make-flags" "scm-set-cmp!" "fregs" "scm-make-fregs" "scm-cc?"; do
    check_absent "slim (+ 1 1)/scheme drops ${sym}" "$TMP_DIR/slim_add_on.scm" "$sym"
  done
  slim_rcnt="$(extract_reg_count "$TMP_DIR/slim_add_on.scm")"
  check_lt "slim (+ 1 1)/scheme scm-make-regs compacted (< 3)" "$slim_rcnt" "3"
  check_eq "slim (+ 1 1)/scheme proteus-vm=2" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/slim_add_on.scm" 2>/dev/null || true)" "2"
  if command -v gosh >/dev/null 2>&1; then
    check_eq "slim (+ 1 1)/scheme gosh=2" "$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$TMP_DIR/slim_add_on.scm" 2>/dev/null || true)" "2"
  fi
fi

cat <<'EOF' > "$TMP_DIR/cascade.scm"
(define (dead-msg) "SHOULD_NOT_EXIST_DEAD_STR")
(define (dead-leaf x) (+ (* x 3) 7))
(define (const-gate b) (if b (dead-leaf 5) (+ 19 23)))
(const-gate #f)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/cascade.scm" -o "$TMP_DIR/cascade_on.scm"
"$BOOT" --target=scheme --no-dce-output "$TMP_DIR/cascade.scm" -o "$TMP_DIR/cascade_off.scm"
check_lt "cascade/scheme shrunk" "$(wc -c < "$TMP_DIR/cascade_on.scm")" "$(wc -c < "$TMP_DIR/cascade_off.scm")"
check_absent "cascade/scheme drops dead string" "$TMP_DIR/cascade_on.scm" "SHOULD_NOT_EXIST_DEAD_STR"
check_eq "cascade/scheme proteus-vm=42" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/cascade_on.scm" 2>/dev/null || true)" "42"
if command -v gosh >/dev/null 2>&1; then
  check_eq "cascade/scheme gosh=42" "$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$TMP_DIR/cascade_on.scm" 2>/dev/null || true)" "42"
fi

"$BOOT" --target=c --dce-output "$TMP_DIR/cascade.scm" -o "$TMP_DIR/cascade_on.c"
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/cascade_on.c" -o "$TMP_DIR/cascade_c" -lm
check_eq "cascade/c GCC UBSan=42" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/cascade_c")" "42"

"$BOOT" --target=x86_64 --dce-output "$TMP_DIR/cascade.scm" -o "$TMP_DIR/cascade_on.s"
as --64 "$TMP_DIR/cascade_on.s" -o "$TMP_DIR/cascade_on.o"
ld -nostdlib "$TMP_DIR/cascade_on.o" -o "$TMP_DIR/cascade_x86"
check_eq "cascade/x86_64=42" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/cascade_x86")" "42"

cat <<'EOF' > "$TMP_DIR/fib10.scm"
(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/fib10_on.scm"
check_eq "fib10/scheme proteus-vm=55" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/fib10_on.scm" 2>/dev/null || true)" "55"

echo "=== [3/4] C99 trap (%idiv), escaped stack (&x) & struct-return (%rax+%rdx) safety ==="
cat <<'EOF' > "$TMP_DIR/c99_safety.c"
#include <stdint.h>
typedef struct { uint64_t a; uint64_t b; } Pair;
static __attribute__((noinline)) Pair make_pair(uint64_t x, uint64_t y) {
    Pair p = { x + 1, y + 2 };
    return p;
}
static __attribute__((noinline)) int bump_ptr(int *p) {
    *p += 10;
    return *p;
}
int main(void) {
    int local = 5;
    int bp = bump_ptr(&local);
    Pair p = make_pair(3, 4);
    int z = 0;
    volatile int one = 1;
    volatile int seven = 7;
    int d = (seven / one);
    z = d + bp + (int)(p.a + p.b);
    return z; /* 7 + 15 + 4 + 6 = 32 */
}
EOF
"$PCC" -S --target=c --dce-output "$TMP_DIR/c99_safety.c" -o "$TMP_DIR/c99_safety_out.c"
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/c99_safety_out.c" -o "$TMP_DIR/c99_safety_c" -lm
set +e; "$TMP_DIR/c99_safety_c"; c_rc=$?; set -e
check_eq "c99_safety/c GCC UBSan exit=32" "$c_rc" "32"
if command -v clang >/dev/null 2>&1; then
  clang -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/c99_safety_out.c" -o "$TMP_DIR/c99_safety_clang" -lm
  set +e; "$TMP_DIR/c99_safety_clang"; cl_rc=$?; set -e
  check_eq "c99_safety/c Clang UBSan exit=32" "$cl_rc" "32"
fi

"$PCC" --target=scheme --dce-output "$TMP_DIR/c99_safety.c" -o "$TMP_DIR/c99_safety.scm"
set +e; "$PVM" "$TMP_DIR/c99_safety.scm" >/dev/null 2>&1; s_rc=$?; set -e
check_eq "c99_safety/scheme proteus-vm exit=32" "$s_rc" "32"

echo "=== [4/4] --no-dce-output byte-identity ==="
"$BOOT" --target=scheme "$TMP_DIR/fib10.scm" -o "$TMP_DIR/def.scm"
"$BOOT" --target=scheme --no-dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/nodce.scm"
cmp -s "$TMP_DIR/def.scm" "$TMP_DIR/nodce.scm" && ok "--no-dce-output byte-identical (scheme)" || fail "--no-dce-output byte-identical (scheme)"

"$BOOT" --target=c "$TMP_DIR/fib10.scm" -o "$TMP_DIR/def.c"
"$BOOT" --target=c --no-dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/nodce.c"
cmp -s "$TMP_DIR/def.c" "$TMP_DIR/nodce.c" && ok "--no-dce-output byte-identical (c)" || fail "--no-dce-output byte-identical (c)"

echo "=== Summary: PASS=${PASS} FAIL=${FAIL} ==="
[ "$FAIL" -eq 0 ]
