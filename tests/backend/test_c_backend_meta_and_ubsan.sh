#!/bin/bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$DIR"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_c_ubsan_1274.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

UBSAN_FLAGS="-Wall -Wextra -Werror -Wno-unused-label -O2 -fsanitize=undefined -fno-sanitize-recover=all"
PASS=0

pass_msg() {
    PASS=$((PASS + 1))
    echo "  [PASS] $1"
}

echo "======================================================="
echo " Portable C Meta-Clause & GCC/Clang UBSan Diff (#1274)"
echo " Flags: $UBSAN_FLAGS"
echo "======================================================="

echo "--- Group 1: R7RS Scheme GCC vs Clang UBSan Differential ---"
run_scheme_case() {
    local name="$1"
    local expr="$2"
    local expected="$3"
    local scm_f="$TMP_DIR/${name}.scm"
    local c_f="$TMP_DIR/${name}.c"
    printf '(!target c)\n%s\n' "$expr" > "$scm_f"
    env PROTEUS_GC_PROFILE=compiler bin/proteus-boot "$scm_f" > "$c_f"
    local out_gcc out_clang
    gcc $UBSAN_FLAGS "$c_f" -o "$TMP_DIR/${name}_gcc"
    out_gcc="$(env PROTEUS_PRINT_RESULT=1 "$TMP_DIR/${name}_gcc")"
    clang $UBSAN_FLAGS "$c_f" -o "$TMP_DIR/${name}_clang"
    out_clang="$(env PROTEUS_PRINT_RESULT=1 "$TMP_DIR/${name}_clang")"
    if [ "$out_gcc" != "$expected" ] || [ "$out_clang" != "$expected" ]; then
        echo "  [FAIL] $name: expected='$expected' gcc='$out_gcc' clang='$out_clang'" >&2
        exit 1
    fi
    pass_msg "scheme/$name => $expected (GCC & Clang UBSan clean)"
}

run_scheme_case "arith_neg" '(let ((a -100) (b 7)) (+ (* a b) (quotient -97 5)))' '-719'
run_scheme_case "closure_fib" '(letrec ((fib (lambda (n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2))))))) (fib 16))' '987'
run_scheme_case "pair_str_vec" '(let ((p (cons -42 "proteus")) (v (vector 1 2 3))) (list (car p) (string-length (cdr p)) (vector-ref v 2)))' '(-42 7 3)'
run_scheme_case "gc_alloc_loop" '(letrec ((build (lambda (n acc) (if (<= n 0) (car acc) (build (- n 1) (cons n acc)))))) (build 20000 '\''()))' '1'

echo "--- Group 2: C99 (--target=c -S) GCC vs Clang UBSan Differential ---"
cat > "$TMP_DIR/c99_ub_cases.c" <<'EOF'
#include <stdint.h>
#include <stdio.h>
#include <limits.h>

struct Packed { char a; int b; char c; int64_t d; };

static int wrap_add(int x, int y) { return (int)((unsigned int)x + (unsigned int)y); }
static int64_t sar_neg(int64_t x, int n) { return x >> n; }
static int64_t mul_wrap(int64_t a, int64_t b) { return (int64_t)((uint64_t)a * (uint64_t)b); }

int main(void) {
    struct Packed p = { 7, 123456, -3, -9876543210LL };
    int w = wrap_add(2147483640, 20);
    int64_t s1 = sar_neg(-1024LL, 3);
    int64_t s2 = sar_neg(-1LL, 5);
    int64_t m = mul_wrap(1000000000000LL, 1000000000000LL);
    double fp = 3.5 * 2.0 - 0.25;
    printf("%d %lld %d ",
           (int)p.a + p.b + (int)p.c,
           (long long)p.d,
           w);
    printf("%lld %lld %lld %.2f\n",
           (long long)s1,
           (long long)s2,
           (long long)m,
           fp);
    return 0;
}
EOF

gcc -O2 "$TMP_DIR/c99_ub_cases.c" -o "$TMP_DIR/c99_ref"
REF_OUT="$("$TMP_DIR/c99_ref")"
./bin/proteus-cc --target=c -S "$TMP_DIR/c99_ub_cases.c" -o "$TMP_DIR/c99_gen.c"
gcc $UBSAN_FLAGS "$TMP_DIR/c99_gen.c" -o "$TMP_DIR/c99_gen_gcc"
clang $UBSAN_FLAGS "$TMP_DIR/c99_gen.c" -o "$TMP_DIR/c99_gen_clang"
GEN_GCC="$("$TMP_DIR/c99_gen_gcc")"
GEN_CLANG="$("$TMP_DIR/c99_gen_clang")"
if [ "$GEN_GCC" != "$REF_OUT" ] || [ "$GEN_CLANG" != "$REF_OUT" ]; then
    echo "  [FAIL] c99_ub_cases: ref='$REF_OUT' gcc='$GEN_GCC' clang='$GEN_CLANG'" >&2
    exit 1
fi
pass_msg "c99/packed_wrap_sar_fp => '$REF_OUT' (ref==GCC==Clang UBSan clean)"

echo "--- Group 3: Real C99 Meta-Clause Link & Execution (GCC & Clang UBSan) ---"
cat > "$TMP_DIR/emit_meta_runner.scm" <<EOF
(let ((out-path "$TMP_DIR/meta_gen.c"))
  (let ((lines (cons '() '()))
        (prev (car *emit-line-sink*)))
    (set-emit-line-sink! (lambda (s) (set-car! lines (cons s (car lines)))))
    (emit-c
     '(%lir-program
       (strings ())
       (data ((bytes g_weak_b2_buf 8 11 22 33 44)
              (bytes g_strong_b2_buf 8 55 66)))
       (weak-fns (b2_weak_target b2_weak_default))
       (weak-data (g_weak_b2_buf))
       (aliases ((b2_strong_alias b2_strong_target #f)
                 (b2_weak_alias b2_weak_default #t)))
       (top-asm (".globl proteus_meta_b2_marker"))
       (%lir-functions
        (%lir-function b2_weak_target (lang c99) (body (%mov %ret 10) (%return)))
        (%lir-function b2_weak_default (lang c99) (body (%mov %ret 20) (%return)))
        (%lir-function b2_strong_target (lang c99) (body (%mov %ret 30) (%return))))
       (%lir-main (frame-size 0) (body (%mov %ret 0) (%return))))
     'c-tu)
    (set-emit-line-sink! prev)
    (let ((p (open-output-file out-path)))
      (for-each (lambda (s) (display s p) (newline p)) (reverse (car lines)))
      (close-output-port p))))
EOF
cat build/compiler_passes.scm "$TMP_DIR/emit_meta_runner.scm" > "$TMP_DIR/meta_gen_runner.scm"
if [ -n "${RUN_SCHEME:-}" ]; then
    $RUN_SCHEME "$TMP_DIR/meta_gen_runner.scm"
else
    ./bin/proteus "$TMP_DIR/meta_gen_runner.scm"
fi

# Check ELF symbol bindings on compiled object
gcc $UBSAN_FLAGS -DPROTEUS_NO_MAIN -c "$TMP_DIR/meta_gen.c" -o "$TMP_DIR/meta_gen_gcc.o"
clang $UBSAN_FLAGS -DPROTEUS_NO_MAIN -c "$TMP_DIR/meta_gen.c" -o "$TMP_DIR/meta_gen_clang.o"
for obj in "$TMP_DIR/meta_gen_gcc.o" "$TMP_DIR/meta_gen_clang.o"; do
    nm "$obj" | grep -qE ' W proteus_c99_fn_b2_weak_target$'
    nm "$obj" | grep -qE ' W proteus_c99_fn_b2_weak_default$'
    nm "$obj" | grep -qE ' W proteus_c99_fn_b2_weak_alias$'
    nm "$obj" | grep -qE ' [VD] proteus_data_g_weak_b2_buf$'
    nm "$obj" | grep -qE ' T proteus_c99_fn_b2_strong_alias$'
done

cat > "$TMP_DIR/meta_host.c" <<'EOF'
#include <stdint.h>
#include <stdio.h>

extern void proteus_c99_fn_b2_weak_target(void);
extern void proteus_c99_fn_b2_strong_alias(void);
extern void proteus_c99_fn_b2_weak_alias(void);
extern uint8_t proteus_data_g_weak_b2_buf[4];

static int g_overridden = 0;
void proteus_c99_fn_b2_weak_target(void) { g_overridden = 99; }
uint8_t proteus_data_g_weak_b2_buf[4] = { 77, 88, 99, 100 };

int main(void) {
    proteus_c99_fn_b2_weak_target();
    proteus_c99_fn_b2_strong_alias();
    proteus_c99_fn_b2_weak_alias();
    printf("%d %u\n", g_overridden, (unsigned int)proteus_data_g_weak_b2_buf[0]);
    return 0;
}
EOF

gcc $UBSAN_FLAGS -DPROTEUS_NO_MAIN "$TMP_DIR/meta_gen.c" "$TMP_DIR/meta_host.c" -o "$TMP_DIR/meta_gcc"
clang $UBSAN_FLAGS -DPROTEUS_NO_MAIN "$TMP_DIR/meta_gen.c" "$TMP_DIR/meta_host.c" -o "$TMP_DIR/meta_clang"
M_GCC="$("$TMP_DIR/meta_gcc")"
M_CLANG="$("$TMP_DIR/meta_clang")"
if [ "$M_GCC" != "99 77" ] || [ "$M_CLANG" != "99 77" ]; then
    echo "  [FAIL] meta_link: expected='99 77' gcc='$M_GCC' clang='$M_CLANG'" >&2
    exit 1
fi
pass_msg "meta/weak_override_alias_topasm => '99 77' (nm weak/alias bindings + GCC & Clang UBSan clean)"

echo "======================================================="
echo " All $PASS GCC/Clang UBSan & Meta-Clause checks PASSED!"
echo "======================================================="
