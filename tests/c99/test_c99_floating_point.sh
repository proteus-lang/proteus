#!/usr/bin/env bash
# ==============================================================================
# Proteus C99 Floating-Point Sema, IEEE 754 Encoder & Core LIR Lowering Oracle (#923)
# Verifies:
#   1. 3-way Oracle Parity (Host GCC -O2 vs Native ELF -O0/-O2 vs Portable C -O0/-O2):
#      - Decimal & C99 hex float literals (f32/f64), subnormals, -0.0, single-rounding
#      - Runtime +/-/*/div including 1.0/0.0, -1.0/0, NaN IEEE comparisons & (bool)NaN
#      - Unary - preserving -(0.0) == -0.0 and -(0.0f) == -0.0f
#      - Float pre/post ++/-- and mixed compound assignments (int += double, float += double)
#      - All 8 control-flow condition sites (if/while/do-while/for/?:/struct?:/&&/||) & !x
#      - Int <-> Float conversions (negative s64, u64 >= 2^63, i64/u64 -> f32 single-rounding,
#        double -> u64 >= 2^63) and 80-bit x87 long double (f80, sizeof=16, st(0)) (#1386)
#      - Bit-exact static global/struct/array float initializers (-0.0, -0.0f, subnormals)
#   2. x86-64 Assembly (-S -O2) .section .rodata & .L_c99_fp64_/fp32_ pool verification
#   3. Multi-TU separate compilation (-c + ld & --target=c merge) shared .rodata dedup
#   4. Negative CLI checks confirming C99-FP-001 and C99-FP-002 diagnostics fail cleanly
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(dirname "$(dirname "$SCRIPT_DIR")")"
ROOT_DIR="$(dirname "$PROTEUS_DIR")"
BUILD_DIR="$PROTEUS_DIR/build/test_c99_fp_$$"
DRIVER_RUNNER="$PROTEUS_DIR/build/c_driver_runner.scm"

if [ -x "$ROOT_DIR/.venv/bin/python" ]; then
    PYTHON="$ROOT_DIR/.venv/bin/python"
else
    PYTHON="python3"
fi

run_ucc() {
    if [ -n "${PROTEUS_CC_BIN:-}" ] && [ -x "${PROTEUS_CC_BIN}" ]; then
        "$PROTEUS_CC_BIN" "$@"
    elif [ "${USE_GOSH:-0}" = "1" ] && command -v gosh >/dev/null 2>&1; then
        gosh -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I "$PROTEUS_DIR" -I "$ROOT_DIR" "$DRIVER_RUNNER" "$@"
    else
        PYTHONPATH="$ROOT_DIR" "$PYTHON" -m ilisp "$DRIVER_RUNNER" -- "$@"
    fi
}

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"
trap 'rm -rf "$BUILD_DIR"' EXIT

PASS_COUNT=0
TOTAL_COUNT=0

assert_eq() {
    local label="$1"
    local expected="$2"
    local actual="$3"
    TOTAL_COUNT=$((TOTAL_COUNT + 1))
    if [ "$expected" = "$actual" ]; then
        echo "  [PASS] $label"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  [FAIL] $label"
        echo "         expected: '$expected'"
        echo "         actual:   '$actual'"
        exit 1
    fi
}

assert_grep() {
    local label="$1"
    local pattern="$2"
    local file="$3"
    TOTAL_COUNT=$((TOTAL_COUNT + 1))
    if grep -q -E "$pattern" "$file"; then
        echo "  [PASS] $label"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  [FAIL] $label (pattern '$pattern' not found in $file)"
        exit 1
    fi
}

echo "========================================================================"
echo " Starting C99 Floating-Point Sema & Core LIR Lowering Suite (#923)"
echo "========================================================================"

# ------------------------------------------------------------------------------
# 1. 3-Way Oracle Parity (Host GCC -O2 vs Native ELF -O0/-O2 vs Portable C -O0/-O2)
#    (Every printf keeps <= 5 total args for Portable C varargs parity)
# ------------------------------------------------------------------------------
cat > "$BUILD_DIR/fp_oracle.c" << 'EOF'
typedef unsigned int u32_t;
typedef unsigned long long u64_t;
typedef long long s64_t;

void *memcpy(void *dst, const void *src, unsigned long n);
int printf(const char *fmt, ...);

static u64_t d2bits(double x) {
    u64_t b = 0;
    memcpy(&b, &x, 8);
    return b;
}

static u32_t f2bits(float x) {
    u32_t b = 0;
    memcpy(&b, &x, 4);
    return b;
}

static int is_nan_d(double x) {
    return (d2bits(x) & 0x7fffffffffffffffULL) > 0x7ff0000000000000ULL;
}

struct FPStatic {
    double nz;
    float fnz;
    double sub;
    float s1;
};

static double g_nz = -0.0;
static float g_fnz = -0.0f;
static double g_pinf = 1.0 / 0.0;
static double g_ninf = -1.0 / 0.0;
static struct FPStatic g_st = { -0.0, -0.0f, 0x1p-1074, 0x1.00000100000000000001p0f };

struct Pair {
    int tag;
    double val;
};

static int test_conds(double x, struct Pair a, struct Pair b) {
    int c1 = x ? 1 : 0;
    int c2 = !x;
    int c3 = (_Bool)x;
    int c4 = 0;
    if (x) c4 = 1;
    int c5 = 0;
    while (x) {
        c5 = 1;
        break;
    }
    int c6 = 0;
    double dvar = x;
    do {
        c6++;
        if (c6 > 1) break;
        dvar = 0.0;
    } while (dvar);
    int c7 = 0;
    for (double f = x; f; f = 0.0) {
        c7++;
        if (c7 > 1) break;
    }
    int c8 = (x && 1) ? 1 : 0;
    int c9 = (0 || x) ? 1 : 0;
    struct Pair p = x ? a : b;
    return (c1 << 0) | (c2 << 1) | (c3 << 2) | (c4 << 3) |
           (c5 << 4) | ((c6 - 1) << 5) | (c7 << 6) | (c8 << 7) |
           (c9 << 8) | ((p.tag & 1) << 9);
}

int main(void) {
    /* 1. Literals, subnormals, -0.0, single rounding */
    double d_pi = 0x1.921fb54442d18p+1;
    double d_dec = 0.1 + 0.2;
    double d_sub = 0x1p-1074;
    double d_sub_dec = 1e-320;
    double d_neg_zero = -0.0;
    double d_ovf = 1e500;
    double d_udf = 1e-500;
    float f_sr1 = 0x1.000001p0f;
    float f_sr2 = 0x1.00000100000000000001p0f;
    float f_max = 0x1.fffffep+127f;
    float f_sub = 0x1p-149f;

    printf("L1:%016llx:%016llx\n", (unsigned long long)d2bits(d_pi), (unsigned long long)d2bits(d_dec));
    printf("L2:%016llx:%016llx\n", (unsigned long long)d2bits(d_sub), (unsigned long long)d2bits(d_sub_dec));
    printf("L3:%016llx:%016llx:%016llx\n", (unsigned long long)d2bits(d_neg_zero), (unsigned long long)d2bits(d_ovf), (unsigned long long)d2bits(d_udf));
    printf("L4:%08x:%08x:%08x:%08x\n", (unsigned)f2bits(f_sr1), (unsigned)f2bits(f_sr2), (unsigned)f2bits(f_max), (unsigned)f2bits(f_sub));

    /* 2. Static initializers & unary neg */
    double z = 0.0;
    double nz_u = -z;
    double pz_u = -nz_u;
    float fz = 0.0f;
    float fnz_u = -fz;
    printf("S1:%016llx:%08x:%016llx\n", (unsigned long long)d2bits(g_nz), (unsigned)f2bits(g_fnz), (unsigned long long)d2bits(g_st.sub));
    printf("S2:%08x:%016llx:%016llx\n", (unsigned)f2bits(g_st.s1), (unsigned long long)d2bits(g_pinf), (unsigned long long)d2bits(g_ninf));
    printf("N1:%016llx:%016llx:%08x\n", (unsigned long long)d2bits(nz_u), (unsigned long long)d2bits(pz_u), (unsigned)f2bits(fnz_u));

    /* 3. NaN, Inf & IEEE 754 comparisons */
    volatile double vzero = 0.0;
    volatile double vone = 1.0;
    double r_pinf = vone / 0;
    double r_ninf = -vone / vzero;
    double r_nan = vzero / vzero;
    int nan_eq = (r_nan == r_nan) | ((r_nan == 1.0) << 1);
    int nan_ne = (r_nan != r_nan) | ((r_nan != 1.0) << 1);
    int nan_ord = (r_nan < 1.0) | ((r_nan <= 1.0) << 1) | ((r_nan > 1.0) << 2) | ((r_nan >= 1.0) << 3);
    int z_cmp = (d_neg_zero == z) | ((d_neg_zero != z) << 1) | ((d_neg_zero < z) << 2) | ((d_neg_zero <= z) << 3);
    printf("C1:%016llx:%016llx:%d\n", (unsigned long long)d2bits(r_pinf), (unsigned long long)d2bits(r_ninf), is_nan_d(r_nan));
    printf("C2:%d:%d:%d:%d\n", nan_eq, nan_ne, nan_ord, z_cmp);

    /* 4. Control-flow conditions & logical ops with +0.0, -0.0, NaN, 2.5 */
    struct Pair pa = { 1, 10.0 };
    struct Pair pb = { 0, 20.0 };
    printf("F1:%d:%d:%d:%d\n",
           test_conds(0.0, pa, pb),
           test_conds(d_neg_zero, pa, pb),
           test_conds(r_nan, pa, pb),
           test_conds(2.5, pa, pb));

    /* 5. Float ++/-- and mixed compound assignments */
    double d_inc = 1.5;
    double pre_d = ++d_inc;
    double post_d = d_inc--;
    float f_inc = 2.25f;
    float post_f = f_inc++;
    int mi = 10;
    mi += 2.75;
    double md = 3.0;
    md += 4;
    float mf = 2.0f;
    mf += 0x1.0000008p-23; /* checks double-precision intermediate before float store */
    printf("M1:%016llx:%016llx:%08x:%d\n",
           (unsigned long long)d2bits(pre_d), (unsigned long long)d2bits(post_d), (unsigned)f2bits(post_f), mi);
    printf("M2:%016llx:%08x:%08x\n",
           (unsigned long long)d2bits(d_inc), (unsigned)f2bits(f_inc), (unsigned)f2bits(mf));
    printf("M3:%016llx:%016llx\n", (unsigned long long)d2bits(md), (unsigned long long)d2bits((double)1.5L));

    /* 6. Integer <-> Float & i64/u64 -> f32 single-rounding & double -> u64 */
    s64_t neg_s = -42;
    s64_t big_neg_s = -0x7fffffbfffffffffLL;
    u64_t big_u = 0x8000017FFFFFFFFFULL;
    u64_t high_u = 0xFFFFFFFFFFFFF800ULL;
    double d_from_neg = (double)neg_s;
    double d_from_highu = (double)high_u;
    float f_from_u64 = (float)big_u;
    float f_from_i64 = (float)big_neg_s;
    double big_d = 9223372036854775808.0 + 4096.0;
    u64_t u_from_d = (u64_t)big_d;
    u64_t u_from_neg = (u64_t)(-0.5);
    printf("I1:%016llx:%016llx:%08x:%08x\n",
           (unsigned long long)d2bits(d_from_neg),
           (unsigned long long)d2bits(d_from_highu),
           (unsigned)f2bits(f_from_u64),
           (unsigned)f2bits(f_from_i64));
    printf("I2:%016llx:%016llx:%016llx\n",
           (unsigned long long)u_from_d,
           (unsigned long long)u_from_neg,
           (unsigned long long)d2bits((double)(long double)3.25L));

    /* 7. 80-bit x87 long double (f80) precision, NaN, u64 roundtrip, zero padding (#1386) */
    {
        unsigned long long sig = 0, hi = 0;
        long double ld1 = 1.0L + 1e-18L;
        long double ld2 = 1.0L / 3.0L;
        long double ld_nz = -0.0L;
        long double ld_z = 0.0L;
        long double ld_nan = ld_z / ld_z;
        u64_t umax = 0xffffffffffffffffULL;
        long double ld_umax = (long double)umax;
        u64_t uback = (u64_t)ld_umax;
        unsigned char raw16[16];
        for (int k = 0; k < 16; k++) raw16[k] = 0xAA;
        memcpy(raw16, &ld1, 16);
        memcpy(&sig, raw16, 8);
        memcpy(&hi, raw16 + 8, 8);
        int ld_nan_ok = (!(ld_nan == ld_nan) && (ld_nan != ld_nan) &&
                         !(ld_nan < 1.0L) && !(ld_nan <= 1.0L) &&
                         !(ld_nan > 1.0L) && !(ld_nan >= 1.0L) &&
                         (ld_nz == ld_z) && !(ld_nz != ld_z) &&
                         (ld_nan ? 1 : 0) && !(ld_nz ? 1 : 0));
        u64_t sig2 = 0, hi2 = 0;
        memcpy(&sig2, &ld2, 8);
        memcpy(&hi2, ((const char *)&ld2) + 8, 8);
        printf("LD1:%lu:%lu:%016llx:%04llx\n",
               (unsigned long)sizeof(long double),
               (unsigned long)_Alignof(long double),
               (unsigned long long)sig,
               (unsigned long long)(hi & 0xffffULL));
        printf("LD2:%016llx:%04llx:%016llx:%d\n",
               (unsigned long long)sig2,
               (unsigned long long)(hi2 & 0xffffULL),
               (unsigned long long)uback,
               ld_nan_ok);
    }
    return 0;
}
EOF

gcc -O2 -Wall "$BUILD_DIR/fp_oracle.c" -o "$BUILD_DIR/fp_gcc"
"$BUILD_DIR/fp_gcc" > "$BUILD_DIR/out_gcc.txt"

for opt in "-O0" "-O2"; do
    run_ucc $opt "$BUILD_DIR/fp_oracle.c" -o "$BUILD_DIR/fp_elf_${opt}"
    "$BUILD_DIR/fp_elf_${opt}" > "$BUILD_DIR/out_elf_${opt}.txt"
    assert_eq "3-way oracle Host GCC vs Native ELF ($opt)" "$(cat "$BUILD_DIR/out_gcc.txt")" "$(cat "$BUILD_DIR/out_elf_${opt}.txt")"

    run_ucc --target=c $opt "$BUILD_DIR/fp_oracle.c" -o "$BUILD_DIR/fp_c_${opt}"
    "$BUILD_DIR/fp_c_${opt}" > "$BUILD_DIR/out_c_${opt}.txt"
    assert_eq "3-way oracle Host GCC vs Portable C ($opt)" "$(cat "$BUILD_DIR/out_gcc.txt")" "$(cat "$BUILD_DIR/out_c_${opt}.txt")"
done

# ------------------------------------------------------------------------------
# 2. x86-64 Assembly (-S -O2) .section .rodata & .L_c99_fp64_/fp32_ Check
# ------------------------------------------------------------------------------
run_ucc -S -O2 "$BUILD_DIR/fp_oracle.c" -o "$BUILD_DIR/fp_oracle.s"
assert_grep "ASM emits .section .rodata" '\.section \.rodata' "$BUILD_DIR/fp_oracle.s"
assert_grep "ASM emits .L_c99_fp64_ pool entry" '\.L_c99_fp64_' "$BUILD_DIR/fp_oracle.s"
assert_grep "ASM emits .L_c99_fp32_ pool entry" '\.L_c99_fp32_' "$BUILD_DIR/fp_oracle.s"

# ------------------------------------------------------------------------------
# 3. Multi-TU Shared Content-Addressed Float Pool Deduplication (-c + ld & --target=c)
# ------------------------------------------------------------------------------
cat > "$BUILD_DIR/tu1.c" << 'EOF'
typedef unsigned long long u64_t;
void *memcpy(void *dst, const void *src, unsigned long n);
double tu2_calc(double x);
int printf(const char *fmt, ...);
int main(void) {
    double a = 1.5;
    double b = -0.0;
    double r = tu2_calc(a + b + 0x1.921fb54442d18p+1);
    u64_t bits = 0;
    memcpy(&bits, &r, 8);
    printf("%016llx\n", bits);
    return 0;
}
EOF

cat > "$BUILD_DIR/tu2.c" << 'EOF'
double tu2_calc(double x) {
    double a = 1.5;
    double c = 0x1.921fb54442d18p+1;
    return x + a - c;
}
EOF

gcc -O2 "$BUILD_DIR/tu1.c" "$BUILD_DIR/tu2.c" -o "$BUILD_DIR/multi_gcc"
"$BUILD_DIR/multi_gcc" > "$BUILD_DIR/multi_gcc.txt"

run_ucc -O2 -c "$BUILD_DIR/tu1.c" -o "$BUILD_DIR/tu1.o"
run_ucc -O2 -c "$BUILD_DIR/tu2.c" -o "$BUILD_DIR/tu2.o"
run_ucc "$BUILD_DIR/tu1.o" "$BUILD_DIR/tu2.o" -o "$BUILD_DIR/multi_elf"
"$BUILD_DIR/multi_elf" > "$BUILD_DIR/multi_elf.txt"
assert_eq "Multi-TU separate compilation -c + link" "$(cat "$BUILD_DIR/multi_gcc.txt")" "$(cat "$BUILD_DIR/multi_elf.txt")"

run_ucc --target=c -O2 "$BUILD_DIR/tu1.c" "$BUILD_DIR/tu2.c" -o "$BUILD_DIR/multi_c"
"$BUILD_DIR/multi_c" > "$BUILD_DIR/multi_c.txt"
assert_eq "Multi-TU --target=c merged .L_c99_fp64 dedup" "$(cat "$BUILD_DIR/multi_gcc.txt")" "$(cat "$BUILD_DIR/multi_c.txt")"

# ------------------------------------------------------------------------------
# 4. Negative CLI Diagnostic Checks (C99-FP-001 & C99-FP-002)
# ------------------------------------------------------------------------------
check_neg() {
    local label="$1"
    local code="$2"
    local csrc="$3"
    printf '%s\n' "$csrc" > "$BUILD_DIR/neg.c"
    local err_out=""
    local rc=0
    err_out="$(run_ucc "$BUILD_DIR/neg.c" -o "$BUILD_DIR/neg.bin" 2>&1)" || rc=$?
    TOTAL_COUNT=$((TOTAL_COUNT + 1))
    if [ "$rc" -ne 0 ] && echo "$err_out" | grep -q -E "$code"; then
        echo "  [PASS] $label ($code)"
        PASS_COUNT=$((PASS_COUNT + 1))
    else
        echo "  [FAIL] $label (expected rc!=0 and $code, got rc=$rc output='$err_out')"
        exit 1
    fi
}

check_neg "Reject float bitwise &" "C99-FP-001" "int main(void) { double d = 1.5; return (int)(d & 1); }"
check_neg "Reject float shift <<" "C99-FP-001" "int main(void) { float f = 1.0f; return (int)(f << 2); }"
check_neg "Reject float modulo %" "C99-FP-001" "int main(void) { double d = 3.5; return (int)(d % 2); }"
check_neg "Reject float compound %=" "C99-FP-001" "int main(void) { double d = 3.5; d %= 2; return 0; }"
check_neg "Reject malformed hex float without p" "C99-LEX-003|C99-PARSE-001|C99-FP-002" "int main(void) { double d = 0x1.0; return 0; }"
check_neg "Reject malformed decimal suffix" "C99-LEX-003|C99-PARSE-001|C99-FP-002" "int main(void) { double d = 1.5ff; return 0; }"
check_neg "Reject pointer cast from float" "C99-FP-002" "int main(void) { double d = 1.0; int *p = (int *)d; return p != 0; }"
check_neg "Reject float assignment from pointer" "C99-FP-002" "int main(void) { int x = 1; double d = 0.0; d = &x; return 0; }"

# ------------------------------------------------------------------------------
# 5. GCC <-> Proteus Bidirectional 80-bit x87 long double Cross-Link & libffi (#1386)
# ------------------------------------------------------------------------------
cat > "$BUILD_DIR/ld_proteus.c" << 'EOF'
#include <stdarg.h>
#include <float.h>

struct LDWrap { long double v; };

long double p_tf_D(long double c) { return c / 3.0L; }
long double p_tf_bD(signed char x, long double c) { return (c + (long double)x) / 3.0L; }
long double p_testfunc_Ddd(double a, double b) { return (long double)(a * b); }
long double p_testfunc_DDD(long double a, long double b) { return a * b; }
long double p_testfunc_D_bhilfD(signed char b, short h, int i, long l, float f, long double d) {
    return (long double)(b + h + i + l + f + d);
}
struct LDWrap p_ret_wrap(struct LDWrap w) { w.v = w.v + 0.5L; return w; }
long double _Complex p_ret_cf80(long double _Complex z) { return z + 1.0L; }
long double p_sum_va(int n, ...) {
    va_list ap;
    va_start(ap, n);
    long double acc = 0.0L;
    for (int i = 0; i < n; i++) {
        acc += va_arg(ap, long double);
    }
    va_end(ap);
    return acc;
}
int p_ldbl_macros(void) {
    return (sizeof(long double) == 16 &&
            _Alignof(long double) == 16 &&
            LDBL_MANT_DIG == 64 &&
            LDBL_DIG == 18 &&
            LDBL_MIN_EXP == -16381 &&
            LDBL_MAX_EXP == 16384 &&
            LDBL_MIN_10_EXP == -4931 &&
            LDBL_MAX_10_EXP == 4932) ? 1 : 0;
}
/* Proteus calls GCC-compiled function returning/taking long double & strtold */
extern long double gcc_mul_add(long double a, long double b, long double c);
extern long double strtold(const char *nptr, char **endptr);
long double p_call_gcc_and_strtold(const char *s, long double b) {
    long double parsed = strtold(s, (char **)0);
    return gcc_mul_add(parsed, b, 1.0L);
}
/* CWE-457 upper 6 padding bytes zero check */
void p_write_f80(long double *dst, long double val) {
    *dst = val + 1.0L;
}
EOF

cat > "$BUILD_DIR/ld_gcc_driver.c" << 'EOF'
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <unistd.h>
#include <complex.h>
#ifdef HAVE_LIBFFI
#include <ffi.h>
#endif

struct LDWrap { long double v; };

extern long double p_tf_D(long double c);
extern long double p_tf_bD(signed char x, long double c);
extern long double p_testfunc_Ddd(double a, double b);
extern long double p_testfunc_DDD(long double a, long double b);
extern long double p_testfunc_D_bhilfD(signed char b, short h, int i, long l, float f, long double d);
extern struct LDWrap p_ret_wrap(struct LDWrap w);
extern long double _Complex p_ret_cf80(long double _Complex z);
extern long double p_sum_va(int n, ...);
extern int p_ldbl_macros(void);
extern long double p_call_gcc_and_strtold(const char *s, long double b);
extern void p_write_f80(long double *dst, long double val);

long double gcc_mul_add(long double a, long double b, long double c) {
    return a * b + c;
}

static void check_ld(const char *name, long double got, long double exp) {
    uint64_t gs = 0, es = 0; uint16_t ge = 0, ee = 0;
    memcpy(&gs, &got, 8); memcpy(&ge, ((const char*)&got) + 8, 2);
    memcpy(&es, &exp, 8); memcpy(&ee, ((const char*)&exp) + 8, 2);
    if (gs != es || ge != ee) {
        fprintf(stderr, "FAIL %s: got=%04x:%016llx (%.21Lg) exp=%04x:%016llx (%.21Lg)\n",
                name, ge, (unsigned long long)gs, got, ee, (unsigned long long)es, exp);
        _exit(1);
    }
}

int main(void) {
    if (p_ldbl_macros() != 1) { fprintf(stderr, "FAIL p_ldbl_macros\n"); return 1; }
    check_ld("tf_D(42)", p_tf_D(42.0L), 14.0L);
    check_ld("tf_bD(0,42)", p_tf_bD(0, 42.0L), 14.0L);
    check_ld("tf_bD(3,39)", p_tf_bD(3, 39.0L), 14.0L);
    check_ld("testfunc_Ddd", p_testfunc_Ddd(6.0, 3.5), 21.0L);
    check_ld("testfunc_DDD", p_testfunc_DDD(1.0L + 1e-18L, 2.0L), (1.0L + 1e-18L) * 2.0L);
    check_ld("D_bhilfD", p_testfunc_D_bhilfD(1, 2, 3, 4, 5.0f, 6.0L), 21.0L);
    struct LDWrap w = p_ret_wrap((struct LDWrap){ 13.5L });
    check_ld("ret_wrap", w.v, 14.0L);
    long double _Complex z = p_ret_cf80(2.0L + 3.0Li);
    check_ld("ret_cf80.re", creall(z), 3.0L);
    check_ld("ret_cf80.im", cimagl(z), 3.0L);
    check_ld("va_arg_ld", p_sum_va(3, 1.0L, 1e-18L, 2.5L), 1.0L + 1e-18L + 2.5L);
    check_ld("call_gcc_strtold", p_call_gcc_and_strtold("3.5", 4.0L), 15.0L);

    /* CWE-457 upper 6B zero padding check */
    unsigned char buf[16];
    memset(buf, 0xCC, 16);
    p_write_f80((long double *)buf, 41.0L);
    long double got_v = 0.0L;
    memcpy(&got_v, buf, 16);
    check_ld("write_f80", got_v, 42.0L);
    for (int i = 10; i < 16; i++) {
        if (buf[i] != 0) {
            fprintf(stderr, "FAIL CWE-457 padding byte %d = 0x%02x != 0\n", i, buf[i]);
            return 1;
        }
    }

#ifdef HAVE_LIBFFI
    {
        ffi_cif cif;
        ffi_type *args1[1] = { &ffi_type_longdouble };
        if (ffi_prep_cif(&cif, FFI_DEFAULT_ABI, 1, &ffi_type_longdouble, args1) != FFI_OK) return 2;
        long double in1 = 42.0L, out1 = 0.0L;
        void *vals1[1] = { &in1 };
        ffi_call(&cif, FFI_FN(p_tf_D), &out1, vals1);
        check_ld("libffi tf_D(42)", out1, 14.0L);

        ffi_type *args2[2] = { &ffi_type_schar, &ffi_type_longdouble };
        if (ffi_prep_cif(&cif, FFI_DEFAULT_ABI, 2, &ffi_type_longdouble, args2) != FFI_OK) return 3;
        signed char b0 = 0; long double in2 = 42.0L, out2 = 0.0L;
        void *vals2[2] = { &b0, &in2 };
        ffi_call(&cif, FFI_FN(p_tf_bD), &out2, vals2);
        check_ld("libffi tf_bD(0,42)", out2, 14.0L);
    }
#endif
    printf("XLINK_F80_OK\n");
    return 0;
}
EOF

for opt in "-O0" "-O2"; do
    run_ucc $opt -c "$BUILD_DIR/ld_proteus.c" -o "$BUILD_DIR/ld_proteus_${opt}.o"
    if pkg-config --exists libffi 2>/dev/null; then
        FFI_CFLAGS="$(pkg-config --cflags libffi) -DHAVE_LIBFFI"
        FFI_LIBS="$(pkg-config --libs libffi)"
    else
        FFI_CFLAGS=""
        FFI_LIBS=""
    fi
    gcc -O2 $FFI_CFLAGS "$BUILD_DIR/ld_gcc_driver.c" "$BUILD_DIR/ld_proteus_${opt}.o" $FFI_LIBS -lm -o "$BUILD_DIR/ld_xlink_${opt}"
    assert_eq "GCC <-> Proteus bidirectional 80-bit f80 cross-link + libffi ($opt)" "XLINK_F80_OK" "$("$BUILD_DIR/ld_xlink_${opt}")"
done

echo "========================================================================"
echo " C99 Floating-Point Shell Oracle Passed: $PASS_COUNT / $TOTAL_COUNT checks"
echo "========================================================================"
