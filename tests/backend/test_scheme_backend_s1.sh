#!/usr/bin/env bash
# E2E Verification Suite for Scheme Backend Phase S1 (Issue #1285)
# Zero Gauche dependencies: uses bin/proteus-boot, bin/proteus-cc, bin/proteus-vm only.
set -euo pipefail

PROTEUS_AOT="${PROTEUS_AOT:-./bin/proteus-boot}"
PROTEUS_CC="${PROTEUS_CC:-./bin/proteus-cc}"
PROTEUS_VM="${PROTEUS_VM:-./bin/proteus-vm}"

TMP_DIR="build/test_scheme_s1_tmp"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

check_eq() {
    local name="$1"
    local got="$2"
    local want="$3"
    if [ "$got" = "$want" ]; then
        echo "  [PASS] $name ($got)"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name: got=[$got] want=[$want]"
        FAIL=$((FAIL + 1))
    fi
}

check_trap() {
    local name="$1"
    local scm_file="$2"
    local rc=0
    "$PROTEUS_VM" "$scm_file" >/dev/null 2>&1 || rc=$?
    if [ "$rc" -ne 0 ]; then
        echo "  [PASS] $name trapped (rc=$rc)"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name did NOT trap!"
        FAIL=$((FAIL + 1))
    fi
}

run_c99_case() {
    local name="$1"
    local ldflags="${2:-}"
    local src="$TMP_DIR/${name}.c"
    local emitted="$TMP_DIR/${name}_out.scm"
    local nat_bin="$TMP_DIR/${name}_nat"
    local rt_bin="$TMP_DIR/${name}_rt"
    cat > "$src"

    if [ -n "$ldflags" ]; then
        "$PROTEUS_CC" "$src" $ldflags -o "$nat_bin"
    else
        "$PROTEUS_CC" "$src" -o "$nat_bin"
    fi
    local nat_rc=0 nat_out=""
    nat_out="$("$nat_bin")" || nat_rc=$?

    "$PROTEUS_CC" --target=scheme "$src" -o "$emitted"

    local sv_rc=0 sv_out=""
    sv_out="$("$PROTEUS_VM" "$emitted")" || sv_rc=$?
    check_eq "c99/${name} vm rc" "$sv_rc" "$nat_rc"
    check_eq "c99/${name} vm stdout" "$sv_out" "$nat_out"

    "$PROTEUS_AOT" --target=elf "$emitted" -o "$rt_bin"
    local rt_rc=0 rt_out=""
    rt_out="$("$rt_bin")" || rt_rc=$?
    check_eq "c99/${name} aot-rt rc" "$rt_rc" "$nat_rc"
    check_eq "c99/${name} aot-rt stdout" "$rt_out" "$nat_out"
}

echo "=== Scheme Backend Phase S1 E2E Tests ==="

# 1. Structs, unions, nested arrays, _Alignas(32)
run_c99_case "struct_union_align" <<'EOF'
#include <stdalign.h>
struct Inner { int a; short b; char c; };
struct Outer {
    struct Inner in;
    union { int i; unsigned char bs[4]; } u;
    int arr[4];
};
_Alignas(32) static int aligned_buf[4] = {10, 20, 30, 40};
int main(void) {
    struct Outer o;
    o.in.a = 7;
    o.in.b = -3;
    o.in.c = 5;
    o.u.i = 0x04030201;
    int s = 0;
    for (int i = 0; i < 4; i++) {
        o.arr[i] = aligned_buf[i] + o.u.bs[i];
        s += o.arr[i];
    }
    int is_aligned = (((unsigned long)aligned_buf) % 32UL) == 0UL ? 1 : 0;
    return (s + o.in.a + o.in.b + o.in.c + is_aligned) & 255;
}
EOF

# 2. Floating-point: double/float, IEEE bitcast, -0.0, NaN, fptosi/fptoui, libm
run_c99_case "fp_ieee_libm" "-lm" <<'EOF'
#include <stdio.h>
#include <stdint.h>
#include <math.h>
union Bits { double d; uint64_t u; };
int main(void) {
    double a = 1.5;
    double b = 2.25;
    double c = (a + b) * 2.0 - 0.5;
    float f = (float)(c / 2.0);
    double r = (double)f;
    union Bits bu;
    bu.d = -0.0;
    uint64_t nz = bu.u;
    double z = 0.0;
    double my_nan = z / z;
    int eq_nan = (my_nan == my_nan) ? 1 : 0;
    int ne_nan = (my_nan != my_nan) ? 1 : 0;
    int lt_nan = (my_nan < 1.0) ? 1 : 0;
    double sq = sqrt(16.0);
    double fa = fabs(-3.5);
    int ti = (int)(-7.9);
    unsigned int tu = (unsigned int)42.9;
    printf("%.1f %.1f %.1f %d %d %d %d %u %llu\n",
           c, r, sq + fa, eq_nan, ne_nan, lt_nan, ti, tu,
           (unsigned long long)(nz >> 63));
    return 0;
}
EOF

# 3. Function pointers, indirect dispatch, qsort & bsearch
run_c99_case "fnptr_qsort_bsearch" <<'EOF'
#include <stdio.h>
#include <stdlib.h>
typedef int (*binop_t)(int, int);
int add_op(int a, int b) { return a + b; }
int mul_op(int a, int b) { return a * b; }
int cmp_int(const void *pa, const void *pb) {
    int a = *(const int *)pa;
    int b = *(const int *)pb;
    return (a > b) - (a < b);
}
int main(void) {
    binop_t ops[2] = { add_op, mul_op };
    int v = ops[0](3, 4) + ops[1](5, 6);
    int arr[6] = { 42, 7, 19, 3, 88, 12 };
    qsort(arr, 6, sizeof(int), cmp_int);
    int key = 19;
    int *found = (int *)bsearch(&key, arr, 6, sizeof(int), cmp_int);
    int idx = found ? (int)(found - arr) : -1;
    printf("%d:%d,%d,%d,%d,%d,%d:%d\n",
           v, arr[0], arr[1], arr[2], arr[3], arr[4], arr[5], idx);
    return 0;
}
EOF

# 4. setjmp / longjmp (normal, nested, val=0 -> 1 normalization)
run_c99_case "setjmp_longjmp" <<'EOF'
#include <stdio.h>
#include <setjmp.h>
static jmp_buf jb_outer;
static jmp_buf jb_inner;
static void inner_jump(int code) {
    longjmp(jb_inner, code);
}
static void outer_jump(int code) {
    longjmp(jb_outer, code);
}
int main(void) {
    volatile int stage = 0;
    int r1 = setjmp(jb_outer);
    if (r1 == 0) {
        stage = 1;
        int r2 = setjmp(jb_inner);
        if (r2 == 0) {
            stage = 2;
            inner_jump(0);
        }
        printf("inner=%d stage=%d ", r2, stage);
        outer_jump(77);
    }
    printf("outer=%d stage=%d\n", r1, stage);
    return 0;
}
EOF

# 5. _Thread_local (.tdata/.tbss) & _Atomic RMW/CAS
run_c99_case "tls_and_atomics" <<'EOF'
#include <stdio.h>
#include <stdatomic.h>
_Thread_local int tls_init = 123;
_Thread_local int tls_zero;
int main(void) {
    _Atomic int acc = 10;
    int old1 = atomic_fetch_add(&acc, 5);
    int old2 = atomic_fetch_xor(&acc, 3);
    int old3 = atomic_exchange(&acc, 20);
    int exp = 99;
    int ok_fail = atomic_compare_exchange_strong(&acc, &exp, 50);
    int exp2 = 20;
    int ok_pass = atomic_compare_exchange_strong(&acc, &exp2, 50);
    tls_zero += tls_init;
    printf("%d %d %d %d %d %d %d %d\n",
           old1, old2, old3, ok_fail, exp, ok_pass, atomic_load(&acc), tls_zero);
    return 0;
}
EOF

# 6. GNU bitops
run_c99_case "gnu_bitops" <<'EOF'
#include <stdio.h>
#include <stdint.h>
int main(void) {
    unsigned int x32 = 0x00010020U;
    unsigned long long x64 = 0x0000010000000008ULL;
    uint16_t b16 = __builtin_bswap16(0x1234U);
    uint32_t b32 = __builtin_bswap32(0x12345678U);
    uint64_t b64 = __builtin_bswap64(0x0102030405060708ULL);
    printf("%d %d %d %d %d %d %x %x %llx\n",
           __builtin_clz(x32), __builtin_ctz(x32), __builtin_popcount(x32),
           __builtin_clzll(x64), __builtin_ctzll(x64), __builtin_popcountll(x64),
           b16, b32, (unsigned long long)b64);
    return 0;
}
EOF

# 7. libc & stdarg (printf, snprintf, vsnprintf, malloc/calloc/realloc/free, str*, mem*, errno)
run_c99_case "libc_stdarg" <<'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <errno.h>
static int my_fmt(char *buf, size_t n, const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    int r = vsnprintf(buf, n, fmt, ap);
    va_end(ap);
    return r;
}
int main(void) {
    char *p = (char *)malloc(32);
    memset(p, 0, 32);
    strcpy(p, "hi");
    strcat(p, "-world");
    int cmp = strcmp(p, "hi-world");
    int nc = strncmp(p, "hi-X", 3);
    char *hit = strstr(p, "world");
    char *z = (char *)calloc(4, sizeof(int));
    int zsum = z[0] + z[1] + z[2] + z[3];
    int *rz = (int *)realloc(z, 8 * sizeof(int));
    rz[7] = 55;
    char buf[64];
    int flen = my_fmt(buf, sizeof(buf), "%s:%04d:%X:%ld", p, 42, 255, strtol("  -19abc", NULL, 10));
    errno = 13;
    printf("%s|%d|%d|%d|%s|%d|%d|%d|%d\n",
           buf, flen, cmp, nc, hit, zsum, rz[7], errno, (int)strlen(p));
    free(p);
    free(rz);
    return 0;
}
EOF

# 8. Multi-TU merge (extern globals, static isolation, struct & fn-ptr)
cat > "$TMP_DIR/m1.c" <<'EOF'
struct Pair { int x; int y; };
static int s_secret = 10;
int g_shared = 5;
int pair_sum(struct Pair *p) {
    return p->x + p->y + s_secret + g_shared;
}
EOF
cat > "$TMP_DIR/m2.c" <<'EOF'
#include <stdio.h>
struct Pair { int x; int y; };
static int s_secret = 3;
extern int g_shared;
extern int pair_sum(struct Pair *p);
int main(void) {
    struct Pair p = { 7, 11 };
    int (*fn)(struct Pair *) = pair_sum;
    g_shared = 8;
    int r = fn(&p) + s_secret;
    printf("multi=%d\n", r);
    return r & 255;
}
EOF
"$PROTEUS_CC" "$TMP_DIR/m1.c" "$TMP_DIR/m2.c" -o "$TMP_DIR/m_nat"
m_nat_rc=0; m_nat_out="$("$TMP_DIR/m_nat")" || m_nat_rc=$?
"$PROTEUS_CC" --target=scheme "$TMP_DIR/m1.c" "$TMP_DIR/m2.c" -o "$TMP_DIR/m_out.scm"
m_vm_rc=0; m_vm_out="$("$PROTEUS_VM" "$TMP_DIR/m_out.scm")" || m_vm_rc=$?
check_eq "c99/multi_tu vm rc" "$m_vm_rc" "$m_nat_rc"
check_eq "c99/multi_tu vm stdout" "$m_vm_out" "$m_nat_out"
"$PROTEUS_AOT" --target=elf "$TMP_DIR/m_out.scm" -o "$TMP_DIR/m_rt"
m_rt_rc=0; m_rt_out="$("$TMP_DIR/m_rt")" || m_rt_rc=$?
check_eq "c99/multi_tu aot-rt rc" "$m_rt_rc" "$m_nat_rc"
check_eq "c99/multi_tu aot-rt stdout" "$m_rt_out" "$m_nat_out"

# 9. Security negative trap tests (invalid jmp_buf, double-free, UAF, calloc overflow)
cat > "$TMP_DIR/bad_jmp.c" <<'EOF'
#include <setjmp.h>
int main(void) {
    jmp_buf jb;
    longjmp(jb, 1);
    return 0;
}
EOF
"$PROTEUS_CC" --target=scheme "$TMP_DIR/bad_jmp.c" -o "$TMP_DIR/bad_jmp.scm"
check_trap "sec/invalid-jmp_buf" "$TMP_DIR/bad_jmp.scm"

cat > "$TMP_DIR/dfree.c" <<'EOF'
#include <stdlib.h>
int main(void) {
    void *p = malloc(16);
    free(p);
    free(p);
    return 0;
}
EOF
"$PROTEUS_CC" --target=scheme "$TMP_DIR/dfree.c" -o "$TMP_DIR/dfree.scm"
check_trap "sec/double-free" "$TMP_DIR/dfree.scm"

cat > "$TMP_DIR/uaf.c" <<'EOF'
#include <stdlib.h>
int main(void) {
    volatile int *p = (volatile int *)malloc(sizeof(int));
    *p = 42;
    free((void *)p);
    return *p;
}
EOF
"$PROTEUS_CC" --target=scheme "$TMP_DIR/uaf.c" -o "$TMP_DIR/uaf.scm"
check_trap "sec/use-after-free" "$TMP_DIR/uaf.scm"

cat > "$TMP_DIR/calloc_ovf.c" <<'EOF'
#include <stdlib.h>
int main(void) {
    void *p = calloc((size_t)1000000000UL, (size_t)1000000000UL);
    return p ? 1 : 0;
}
EOF
"$PROTEUS_CC" --target=scheme "$TMP_DIR/calloc_ovf.c" -o "$TMP_DIR/calloc_ovf.scm"
check_trap "sec/calloc-overflow" "$TMP_DIR/calloc_ovf.scm"

# 10. Polyglot mixed (lang scheme) + (lang c99) E2E via emit-scheme
cat > "$TMP_DIR/poly_gen.scm" <<'EOF'
(let ((prog '(%lir-program
              (strings ((.L_poly_str "poly-ok")))
              (data ((rodata g_poly_num 8 10 0 0 0 0 0 0 0)))
              (stackmaps ())
              (%lir-functions
               (%func c99_add_data (lang c99)
                 (body
                  (%global-addr %ret g_poly_num)
                  (%load-typed i32 %ret %ret 0)
                  (%raw-add %ret %arg0)
                  (%return)))
               (%func c99_print_str (lang c99)
                 (body
                  (%global-addr %arg0 .L_poly_str)
                  (%c-call puts 0)
                  (%return)))
               (%func scm_driver (lang scheme)
                 (body
                  (%str-ref %arg0 .L_poly_str)
                  (%c-call proteus_write_string 0)
                  (%mov %arg0 32)
                  (%direct-call c99_add_data 0)
                  (%box-fixnum %ret %ret)
                  (%return))))
              (%lir-main
               (body
                (%direct-call scm_driver 0)
                (%return))))))
  (emit-scheme prog 'gc))
EOF
cat build/compiler_passes.scm "$TMP_DIR/poly_gen.scm" > "$TMP_DIR/poly_runner.scm"
${RUN_SCHEME:-gosh} "$TMP_DIR/poly_runner.scm" > "$TMP_DIR/poly_out.scm"
poly_vm_out="$(PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "$TMP_DIR/poly_out.scm")"
check_eq "polyglot/mixed vm" "$poly_vm_out" "poly-ok42"
"$PROTEUS_AOT" --target=elf "$TMP_DIR/poly_out.scm" -o "$TMP_DIR/poly_rt"
poly_rt_out="$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/poly_rt")"
check_eq "polyglot/mixed aot-rt" "$poly_rt_out" "poly-ok42"

# 11. Issue #1307: Scheme backend runtime I/O (display/write/newline/write-char) + return value decoding on proteus-vm
cat > "$TMP_DIR/io_fib_src.scm" <<'EOF'
(!allow-extern #t)
EOF
cat lib/core/stdlib_macros.scm >> "$TMP_DIR/io_fib_src.scm"
cat >> "$TMP_DIR/io_fib_src.scm" <<'EOF'
(define (fib n)
  (if (<= n 1)
      n
      (+ (fib (- n 1)) (fib (- n 2)))))
(display "1 + 1 = ")
(display (+ 1 1))
(newline)
(display "fib(10) = ")
(display (fib 10))
(newline)
(write "ok")
(display " ")
(write-char #\A)
(display " ")
(display (list 1 #t #f '()))
(newline)
(fib 10)
EOF
for tgt in scheme scheme-high; do
    emitted="$TMP_DIR/io_fib_${tgt}.scm"
    "$PROTEUS_AOT" --target="$tgt" "$TMP_DIR/io_fib_src.scm" -o "$emitted"
    want_io=$'1 + 1 = 2\nfib(10) = 55\n"ok" A (1 #t #f ())'
    want_pr=$'1 + 1 = 2\nfib(10) = 55\n"ok" A (1 #t #f ())\n55'
    got_io="$("$PROTEUS_VM" "$emitted")"
    got_pr="$(PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "$emitted")"
    check_eq "io-vm/${tgt} stdout" "$got_io" "$want_io"
    check_eq "io-vm/${tgt} print-result" "$got_pr" "$want_pr"
done

# 12. Issue #1420: Pure R7RS stdlib tree-shaking (no !allow-extern) + string-append + --nostdlib / typo rejection
cat > "$TMP_DIR/hof_1420.scm" <<'EOF'
(define nums (list 1 2 3 4 5 6 7 8 9 10))
(define evens (filter even? nums))
(define squares (map (lambda (x) (* x x)) evens))
(define total (fold-left (lambda (acc x) (+ acc x)) 0 squares))
(display "evens   = ") (display evens) (newline)
(display "squares = ") (display squares) (newline)
(display "sum     = ") (display total) (newline)
total
EOF
want_hof=$'evens   = (2 4 6 8 10)\nsquares = (4 16 36 64 100)\nsum     = 220\n220'
for tgt in scheme scheme-high; do
    for flag in "" "--dce-output"; do
        tag="${tgt}${flag:+_dce}"
        out_scm="$TMP_DIR/hof_${tag}.scm"
        if [ -n "$flag" ]; then
            "$PROTEUS_AOT" --target="$tgt" "$flag" "$TMP_DIR/hof_1420.scm" -o "$out_scm"
        else
            "$PROTEUS_AOT" --target="$tgt" "$TMP_DIR/hof_1420.scm" -o "$out_scm"
        fi
        got_hof="$(PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "$out_scm")"
        check_eq "hof-1420/${tag} vm" "$got_hof" "$want_hof"
    done
done
echo '(string-append "a" "b" "c")' > "$TMP_DIR/strapp_1420.scm"
"$PROTEUS_AOT" --target=scheme --dce-output "$TMP_DIR/strapp_1420.scm" -o "$TMP_DIR/strapp_out.scm"
got_strapp="$(PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "$TMP_DIR/strapp_out.scm")"
check_eq "strapp-1420/scheme vm" "$got_strapp" 'abc'
if "$PROTEUS_AOT" --nostdlib --target=scheme "$TMP_DIR/hof_1420.scm" -o "$TMP_DIR/hof_ns.scm" >/dev/null 2>&1; then
    echo "  [FAIL] hof-1420/--nostdlib should fail on even?"
    FAIL=$((FAIL + 1))
else
    echo "  [PASS] hof-1420/--nostdlib rejected even?"
    PASS=$((PASS + 1))
fi
echo '(foo-typo-1420 1)' > "$TMP_DIR/typo_1420.scm"
if "$PROTEUS_AOT" --target=scheme "$TMP_DIR/typo_1420.scm" -o "$TMP_DIR/typo_out.scm" >/dev/null 2>&1; then
    echo "  [FAIL] hof-1420/typo should fail"
    FAIL=$((FAIL + 1))
else
    echo "  [PASS] hof-1420/typo rejected"
    PASS=$((PASS + 1))
fi

echo "Result: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
