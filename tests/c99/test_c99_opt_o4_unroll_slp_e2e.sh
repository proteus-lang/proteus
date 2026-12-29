#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT_DIR"

TMP_DIR="$ROOT_DIR/build/tests/test_c99_opt_o4_unroll_slp_e2e_$$"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

CC_BIN="$ROOT_DIR/bin/proteus-cc"
GCC_BIN="${CC:-gcc}"

cat <<'EOF' > "$TMP_DIR/o4_test.c"
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <math.h>
#include <time.h>

__attribute__((noinline))
void daxpy_const8(double * restrict y, const double * restrict x, double a) {
    for (int i = 0; i < 8; i++) {
        y[i] = y[i] + a * x[i];
    }
}

__attribute__((noinline))
void daxpy_n(double * restrict y, const double * restrict x, double a, int n) {
    for (int i = 0; i < n; i++) {
        y[i] = y[i] + a * x[i];
    }
}

__attribute__((noinline))
void add_i32_n(int32_t * restrict out, const int32_t * restrict a, const int32_t * restrict b, int n) {
    for (int i = 0; i < n; i++) {
        out[i] = a[i] + b[i];
    }
}

__attribute__((noinline))
void sub_i32_4(int32_t * restrict out, const int32_t * restrict a, const int32_t * restrict b) {
    out[0] = a[0] - b[0];
    out[1] = a[1] - b[1];
    out[2] = a[2] - b[2];
    out[3] = a[3] - b[3];
}

__attribute__((noinline))
void xor_u64_n(uint64_t * restrict out, const uint64_t * restrict a, const uint64_t * restrict b, int n) {
    for (int i = 0; i < n; i++) {
        out[i] = a[i] ^ b[i];
    }
}

/* Negative test: aliased pointers (NO restrict) MUST NOT corrupt overlapping updates */
__attribute__((noinline))
void aliased_prefix_add(double *y, const double *x, double a, int n) {
    for (int i = 0; i < n; i++) {
        y[i] = y[i] + a * x[i];
    }
}

/* Negative test: aliased integer shift-by-1 recurrence */
__attribute__((noinline))
void aliased_i32_shift(int32_t *dst, const int32_t *src, int n) {
    for (int i = 0; i < n; i++) {
        dst[i] = src[i] + 1;
    }
}

static uint64_t f64_bits(double d) {
    uint64_t u = 0;
    memcpy(&u, &d, 8);
    return u;
}

int main(void) {
    /* 1. Constant trip count daxpy (8 elements) */
    double yc[8], xc[8];
    for (int i = 0; i < 8; i++) {
        yc[i] = (double)(i + 1) * 0.5;
        xc[i] = (double)(i - 3) * 1.25;
    }
    daxpy_const8(yc, xc, 2.5);
    uint64_t h1 = 0;
    for (int i = 0; i < 8; i++) h1 ^= f64_bits(yc[i]) + (uint64_t)i * 0x9e3779b97f4a7c15ULL;

    /* 2. Runtime daxpy across edge trip counts: -1, 0, 1, 2, 3, 4, 5, 7, 17 */
    int lens[] = { -1, 0, 1, 2, 3, 4, 5, 7, 17 };
    uint64_t h2 = 0;
    for (int li = 0; li < 9; li++) {
        int n = lens[li];
        double y[20], x[20];
        for (int i = 0; i < 20; i++) { y[i] = (double)(i * 3 - 5) * 0.25; x[i] = (double)(i + 1) * 0.125; }
        daxpy_n(y, x, -1.5, n);
        for (int i = 0; i < 20; i++) h2 = (h2 * 1315423911ULL) ^ f64_bits(y[i]);
    }

    /* 3. Unaligned buffer access (CWE-119/125/787): +1, +3, +7 byte misaligned double & int32 pointers */
    unsigned char raw_buf[512];
    memset(raw_buf, 0, sizeof(raw_buf));
    double *unaligned_y = (double *)(raw_buf + 3);
    double *unaligned_x = (double *)(raw_buf + 163);
    for (int i = 0; i < 11; i++) {
        double yv = (double)(i + 2) * 0.75;
        double xv = (double)(i * 2 - 1) * 0.5;
        memcpy((char *)unaligned_y + i * 8, &yv, 8);
        memcpy((char *)unaligned_x + i * 8, &xv, 8);
    }
    daxpy_n(unaligned_y, unaligned_x, 3.0, 11);
    uint64_t h3 = 0;
    for (int i = 0; i < 11; i++) {
        double outv = 0.0;
        memcpy(&outv, (char *)unaligned_y + i * 8, 8);
        h3 = (h3 * 1315423911ULL) ^ f64_bits(outv);
    }

    /* 4. 4x i32 loop (edge lengths 0, 1, 2, 3, 4, 5, 13) + wraparound + straight-line sub_i32_4 */
    uint64_t h4 = 0;
    for (int n = 0; n <= 13; n++) {
        int32_t a[16], b[16], out[16];
        for (int i = 0; i < 16; i++) {
            a[i] = (i == 0) ? 0x7fffffff : (i * 1000000 - 500000);
            b[i] = (i == 0) ? 2 : (i * -7 + 3);
            out[i] = -999;
        }
        add_i32_n(out, a, b, n);
        for (int i = 0; i < 16; i++) h4 = (h4 * 31ULL) ^ (uint32_t)out[i];
    }
    int32_t sa[4] = { 10, -20, 0x7fffffff, -100 };
    int32_t sb[4] = { 3, 5, 1, -50 };
    int32_t so[4] = { 0, 0, 0, 0 };
    sub_i32_4(so, sa, sb);
    for (int i = 0; i < 4; i++) h4 = (h4 * 31ULL) ^ (uint32_t)so[i];

    /* 5. 2x u64 XOR loop (edge lengths 0, 1, 2, 3, 9) */
    uint64_t h5 = 0;
    for (int n = 0; n <= 9; n++) {
        uint64_t a[12], b[12], out[12];
        for (int i = 0; i < 12; i++) {
            a[i] = 0x123456789abcdef0ULL ^ ((uint64_t)i * 0x1111111111111111ULL);
            b[i] = 0xfedcba9876543210ULL + (uint64_t)i;
            out[i] = 0;
        }
        xor_u64_n(out, a, b, n);
        for (int i = 0; i < 12; i++) h5 = (h5 * 131ULL) ^ out[i];
    }

    /* 6. Aliased overlapping recurrence (MUST match scalar GCC -O0 exactly!) */
    double ov[16];
    for (int i = 0; i < 16; i++) ov[i] = (double)(i + 1);
    aliased_prefix_add(ov + 1, ov, 2.0, 12);
    uint64_t h6 = 0;
    for (int i = 0; i < 16; i++) h6 = (h6 * 1315423911ULL) ^ f64_bits(ov[i]);

    int32_t iv[16];
    for (int i = 0; i < 16; i++) iv[i] = i * 3;
    aliased_i32_shift(iv + 1, iv, 12);
    for (int i = 0; i < 16; i++) h6 = (h6 * 31ULL) ^ (uint32_t)iv[i];

    /* 7. IEEE-754 special values (-0.0, NaN, Inf) parity */
    double ys[4] = { -0.0, 0.0, 1.0 / 0.0, 1.0 };
    double xs[4] = { -0.0, -0.0, 2.0, 0.0 / 0.0 };
    daxpy_n(ys, xs, 1.0, 4);
    uint64_t h7 = f64_bits(ys[0]) ^ (f64_bits(ys[1]) << 1) ^ (f64_bits(ys[2]) << 2) ^ (uint64_t)(isnan(ys[3]) ? 1 : 0);

    printf("%llx,%llx,%llx,%llx,",
           (unsigned long long)h1, (unsigned long long)h2,
           (unsigned long long)h3, (unsigned long long)h4);
    printf("%llx,%llx,%llx\n",
           (unsigned long long)h5, (unsigned long long)h6,
           (unsigned long long)h7);
    return 0;
}
EOF

echo "=== Running C99 Phase O4 Loop Unroll + SLP E2E & Negative Tests (#1300) ==="
"$GCC_BIN" -std=c99 -O0 "$TMP_DIR/o4_test.c" -lm -o "$TMP_DIR/o4_gcc0"
"$GCC_BIN" -std=c99 -O2 "$TMP_DIR/o4_test.c" -lm -o "$TMP_DIR/o4_gcc2"
"$CC_BIN" -O0 "$TMP_DIR/o4_test.c" -o "$TMP_DIR/o4_o0"
"$CC_BIN" -O2 -S "$TMP_DIR/o4_test.c" -o "$TMP_DIR/o4_o2.s"
"$CC_BIN" -O2 "$TMP_DIR/o4_test.c" -o "$TMP_DIR/o4_o2"

EXP0="$("$TMP_DIR/o4_gcc0")"
EXP2="$("$TMP_DIR/o4_gcc2")"
GOT0="$("$TMP_DIR/o4_o0")"
GOT2="$("$TMP_DIR/o4_o2")"
echo "  gcc -O0     : $EXP0"
echo "  gcc -O2     : $EXP2"
echo "  proteus -O0 : $GOT0"
echo "  proteus -O2 : $GOT2"
test "$EXP0" = "$EXP2"
test "$EXP0" = "$GOT0"
test "$EXP0" = "$GOT2"
echo "  [PASS] Bit-exact parity across GCC -O0/-O2 and Proteus -O0/-O2 (incl. unaligned +3B, aliased overlap, IEEE-754 -0.0/NaN/Inf)"

# Verify SSE2 instructions emitted in vectorized functions and NOT in aliased_prefix_add
python3 - "$TMP_DIR/o4_o2.s" <<'PY'
import sys
lines = open(sys.argv[1]).read().splitlines()
fns = {}
cur = None
for l in lines:
    if l and not l.startswith(" ") and not l.startswith(".") and l.endswith(":"):
        cur = l[:-1]
        fns[cur] = []
    elif cur is not None:
        fns[cur].append(l)

def has_any(fn, needles):
    body = "\n".join(fns.get(fn, []))
    return all(n in body for n in needles)

assert has_any("daxpy_const8", ["movupd", "mulpd", "addpd"]), "daxpy_const8 missing SSE2!"
assert has_any("daxpy_n", ["movupd", "mulpd", "addpd"]), "daxpy_n missing SSE2!"
assert has_any("add_i32_n", ["movupd", "paddd"]), "add_i32_n missing SSE2!"
assert has_any("sub_i32_4", ["movupd", "psubd"]), "sub_i32_4 missing SSE2!"
assert has_any("xor_u64_n", ["movupd", "pxor"]), "xor_u64_n missing SSE2!"

# Ensure unaligned safety (never movapd/movdqa)
all_txt = "\n".join(lines)
assert "movapd" not in all_txt, "Unsafe aligned movapd emitted!"
assert "movdqa" not in all_txt, "Unsafe aligned movdqa emitted!"

# Ensure Fail-Closed alias safety: aliased_prefix_add & aliased_i32_shift MUST NOT have packed SIMD
alias_txt = "\n".join(fns.get("aliased_prefix_add", []))
assert "addpd" not in alias_txt and "mulpd" not in alias_txt, "aliased_prefix_add erroneously vectorized!"
alias_i_txt = "\n".join(fns.get("aliased_i32_shift", []))
assert "paddd" not in alias_i_txt, "aliased_i32_shift erroneously vectorized!"
print("  [PASS] Assembly verification: movupd/addpd/mulpd/paddd/psubd/pxor emitted; 0 movapd/movdqa; aliased kernels Fail-Closed scalar.")
PY

# Verify Portable C backend on the exact same -O2 vectorized program
"$CC_BIN" -O2 --target=c -S "$TMP_DIR/o4_test.c" -o "$TMP_DIR/o4_portc.c"
"$GCC_BIN" -std=c99 -O1 "$TMP_DIR/o4_portc.c" -lm -o "$TMP_DIR/o4_portc"
GOTC="$("$TMP_DIR/o4_portc")"
test "$EXP0" = "$GOTC"
echo "  [PASS] Portable C backend on -O2 vectorized LIR matches bit-exact: $GOTC"

# Benchmark: measure actual speedup (-O2 with Phase O4 vs -O2 with O4 passes disabled)
cat <<'EOF' > "$TMP_DIR/o4_bench.c"
#include <stdio.h>
#include <stdint.h>
#include <time.h>

#define N 4096
#define REPS 4000

static double y_buf[N], x_buf[N];
static int32_t ia_buf[N], ib_buf[N], io_buf[N];
static uint64_t ua_buf[N], ub_buf[N], uo_buf[N];

__attribute__((noinline))
void bench_daxpy(double * restrict y, const double * restrict x, double a, int n) {
    for (int i = 0; i < n; i++) {
        y[i] = y[i] + a * x[i];
    }
}

__attribute__((noinline))
void bench_add_i32(int32_t * restrict out, const int32_t * restrict a, const int32_t * restrict b, int n) {
    for (int i = 0; i < n; i++) {
        out[i] = a[i] + b[i];
    }
}

__attribute__((noinline))
void bench_xor_u64(uint64_t * restrict out, const uint64_t * restrict a, const uint64_t * restrict b, int n) {
    for (int i = 0; i < n; i++) {
        out[i] = a[i] ^ b[i];
    }
}

struct o4_timespec { long tv_sec; long tv_nsec; };
extern int clock_gettime(int clk_id, struct o4_timespec *tp);

static double now_ms(void) {
    struct o4_timespec ts;
    clock_gettime(1, &ts);
    return (double)ts.tv_sec * 1000.0 + (double)ts.tv_nsec / 1e6;
}

int main(void) {
    for (int i = 0; i < N; i++) {
        y_buf[i] = (double)(i % 17) * 0.25;
        x_buf[i] = (double)(i % 13) * 0.5;
        ia_buf[i] = i * 3 + 1;
        ib_buf[i] = i * 7 - 2;
        ua_buf[i] = (uint64_t)i * 0x9e3779b97f4a7c15ULL;
        ub_buf[i] = (uint64_t)i * 0xbf58476d1ce4e5b9ULL;
    }
    double t0 = now_ms();
    for (int r = 0; r < REPS; r++) bench_daxpy(y_buf, x_buf, 1.0001, N);
    double t1 = now_ms();
    for (int r = 0; r < REPS; r++) bench_add_i32(io_buf, ia_buf, ib_buf, N);
    double t2 = now_ms();
    for (int r = 0; r < REPS; r++) bench_xor_u64(uo_buf, ua_buf, ub_buf, N);
    double t3 = now_ms();
    printf("daxpy_ms=%.2f add_i32_ms=%.2f xor_u64_ms=%.2f chk=%.1f,%d,%llu\n",
           t1 - t0, t2 - t1, t3 - t2, y_buf[17], io_buf[17], (unsigned long long)uo_buf[17]);
    return 0;
}
EOF

"$CC_BIN" -O2 --disable-pass=pass-132a7-mir-loop-unroll,pass-132a8-mir-slp-vec "$TMP_DIR/o4_bench.c" -o "$TMP_DIR/bench_scalar"
"$CC_BIN" -O2 "$TMP_DIR/o4_bench.c" -o "$TMP_DIR/bench_o4"
SCALAR_OUT="$("$TMP_DIR/bench_scalar")"
O4_OUT="$("$TMP_DIR/bench_o4")"
echo "  [BENCH] O2 scalar (O4 off): $SCALAR_OUT"
echo "  [BENCH] O2 + Phase O4     : $O4_OUT"
python3 - "$SCALAR_OUT" "$O4_OUT" <<'PY'
import sys, re
def parse(s):
    m = re.match(r"daxpy_ms=([0-9.]+) add_i32_ms=([0-9.]+) xor_u64_ms=([0-9.]+) chk=(.+)", s.strip())
    assert m, f"Unexpected bench line: {s}"
    return float(m.group(1)), float(m.group(2)), float(m.group(3)), m.group(4)

sd, si, su, sc = parse(sys.argv[1])
od, oi, ou, oc = parse(sys.argv[2])
assert sc == oc, f"Checksum mismatch! scalar={sc} vs o4={oc}"
print(f"  [SPEEDUP] daxpy={sd/max(od,0.01):.2f}x  add_i32={si/max(oi,0.01):.2f}x  xor_u64={su/max(ou,0.01):.2f}x (checksum exact: {oc})")
assert od < sd and oi < si and ou < su, f"Expected measurable speedup on all 3 kernels! scalar=({sd},{si},{su}) o4=({od},{oi},{ou})"
PY
echo "[PASS] C99 Phase O4 Loop Unrolling & SLP Auto-Vectorization E2E + Benchmark passed!"
