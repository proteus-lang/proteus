#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT_DIR"

TMP_DIR="$ROOT_DIR/build/tests/test_c99_opt_o5_e2e_$$"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

CC_BIN="$ROOT_DIR/bin/proteus-cc"
GCC_BIN="${CC:-gcc}"

cat <<'EOF' > "$TMP_DIR/o5_e2e.c"
#include <stdio.h>
#include <stdint.h>
#include <string.h>

__attribute__((noinline))
int64_t side_effect_fn(int64_t x) {
    return (x * 1315423911LL) ^ (x >> 7) ^ 0x5a5a5a5aLL;
}

/* Kernel 1: Multi-phase call-spanning register pressure (tests callee-saved sharing + coalescing) */
__attribute__((noinline))
int64_t multi_phase_pressure(int64_t seed, int n) {
    int64_t a1 = seed + 1, a2 = seed + 2, a3 = seed + 3, a4 = seed + 4;
    int64_t acc = 0;
    for (int i = 0; i < n; i++) {
        int64_t t = side_effect_fn(i + a1);
        a1 ^= t;
        a2 += (t >> 3) + a1;
        a3 ^= (a2 << 1) + a4;
        a4 += a3 ^ i;
        acc += a1 + a2 + a3 + a4;
    }
    /* Disjoint Phase 2: 4 fresh call-spanning loop vars share callee-saved regs with Phase 1 */
    int64_t b1 = acc ^ 17, b2 = acc + 31, b3 = acc - 13, b4 = acc ^ 97;
    for (int i = 0; i < n; i++) {
        int64_t u = side_effect_fn(i + b2);
        b1 += u ^ b4;
        b2 ^= b1 + u;
        b3 += (b2 >> 2) ^ b1;
        b4 ^= b3 + i;
        acc ^= (b1 + b2 + b3 + b4);
    }
    return acc;
}

/* Kernel 2: High-pressure floating-point kernel (exercises 10-XMM coloring + DAG load scheduling) */
__attribute__((noinline))
double fp_pressure_kernel(const double *a, const double *b, int n) {
    double s0 = 1.0, s1 = 2.0, s2 = 3.0, s3 = 4.0;
    double s4 = 5.0, s5 = 6.0, s6 = 7.0, s7 = 8.0;
    for (int i = 0; i < n; i++) {
        double va = a[i];
        double vb = b[i];
        s0 += va * 1.1 + vb * 0.5;
        s1 += va * 0.7 - vb * 1.3;
        s2 += vb * 1.7 + va * 0.25;
        s3 += va * 0.125 + vb * 2.0;
        s4 += s0 * 0.01 + va;
        s5 += s1 * 0.01 - vb;
        s6 += s2 * 0.01 + va * vb;
        s7 += s3 * 0.01 + (va - vb);
    }
    return s0 + s1 + s2 + s3 + s4 + s5 + s6 + s7;
}

/* Kernel 3: Negative CWE-362 alias test (overlapping pointers MUST preserve exact order) */
__attribute__((noinline))
void aliased_recurrence(int64_t *dst, const int64_t *src, int n) {
    for (int i = 0; i < n; i++) {
        dst[i] = src[i] * 3 + 7;
    }
}

/* Kernel 4: Negative CWE-362 inline-asm & volatile barrier test + shift/bitop peepholes */
__attribute__((noinline))
uint64_t barrier_and_bitops(volatile uint64_t *vp, uint64_t x, uint64_t y) {
    uint64_t a = *vp;
    uint64_t b = ((x << 1) << 2) ^ (y & ~0ULL);
    __asm__ volatile("" ::: "memory");
    *vp = a + b;
    uint64_t c = *vp;
    uint64_t idx = (x << 2) + y;
    return (c ^ idx) + ((~(~x)) - (y - y));
}

static uint64_t f64_bits(double d) {
    uint64_t u = 0;
    memcpy(&u, &d, 8);
    return u;
}

int main(void) {
    int64_t r1 = multi_phase_pressure(42, 25);

    double fa[32], fb[32];
    for (int i = 0; i < 32; i++) {
        fa[i] = (double)(i + 1) * 0.25;
        fb[i] = (double)(32 - i) * 0.125;
    }
    double r2 = fp_pressure_kernel(fa, fb, 32);

    int64_t arr[16];
    for (int i = 0; i < 16; i++) arr[i] = i + 1;
    /* Overlapping dst = arr + 1, src = arr: tests strict memory alias ordering */
    aliased_recurrence(arr + 1, arr, 15);
    int64_t r3 = 0;
    for (int i = 0; i < 16; i++) r3 = (r3 * 131LL) ^ arr[i];

    volatile uint64_t vcell = 1000;
    uint64_t r4 = barrier_and_bitops(&vcell, 19, 37);
    r4 ^= vcell;

    printf("r1=%lld r2=0x%016llx r3=%lld r4=%llu\n",
           (long long)r1, (unsigned long long)f64_bits(r2),
           (long long)r3, (unsigned long long)r4);
    return 0;
}
EOF

echo "=== [O5 E2E] Compiling C99 parity + spill-reduction benchmark ==="
"$GCC_BIN" -std=c99 -O2 -Wall -Wextra "$TMP_DIR/o5_e2e.c" -o "$TMP_DIR/o5_gcc"

# Phase O5 ON (-O2 default: Graph Coloring + DAG Scheduling + Declarative Picopass)
"$CC_BIN" -O2 -S "$TMP_DIR/o5_e2e.c" -o "$TMP_DIR/o5_on.s"
"$CC_BIN" -O2 "$TMP_DIR/o5_e2e.c" -o "$TMP_DIR/o5_on"

# Phase O5 OFF (-O2 with Graph Coloring & DAG Scheduling disabled: Linear Scan baseline)
"$CC_BIN" -O2 --disable-pass=pass-133c2-regalloc-coloring --disable-pass=pass-143e-x86-sched -S "$TMP_DIR/o5_e2e.c" -o "$TMP_DIR/o5_off.s"
"$CC_BIN" -O2 --disable-pass=pass-133c2-regalloc-coloring --disable-pass=pass-143e-x86-sched "$TMP_DIR/o5_e2e.c" -o "$TMP_DIR/o5_off"

# Adaptive -O1 path (Linear Scan)
"$CC_BIN" -O1 "$TMP_DIR/o5_e2e.c" -o "$TMP_DIR/o5_o1"

out_gcc="$("$TMP_DIR/o5_gcc")"
out_on="$("$TMP_DIR/o5_on")"
out_off="$("$TMP_DIR/o5_off")"
out_o1="$("$TMP_DIR/o5_o1")"

echo "  gcc -O2    : $out_gcc"
echo "  proteus O5 : $out_on"
echo "  proteus OFF: $out_off"
echo "  proteus -O1: $out_o1"

if [ "$out_gcc" != "$out_on" ]; then
    echo "FAIL: GCC vs Proteus O5 mismatch!"
    exit 1
fi
if [ "$out_gcc" != "$out_off" ]; then
    echo "FAIL: GCC vs Proteus O5-OFF mismatch!"
    exit 1
fi
if [ "$out_gcc" != "$out_o1" ]; then
    echo "FAIL: GCC vs Proteus -O1 mismatch!"
    exit 1
fi

# Measure stack spill accesses in fp_pressure_kernel + multi_phase_pressure (ON vs OFF)
spills_off="$(grep -cE '\[rsp([[:space:]]*[\+\-][[:space:]]*[0-9]+)?\]' "$TMP_DIR/o5_off.s" || true)"
spills_on="$(grep -cE '\[rsp([[:space:]]*[\+\-][[:space:]]*[0-9]+)?\]' "$TMP_DIR/o5_on.s" || true)"
echo "  Stack [rsp+off] references: Linear-Scan(OFF)=$spills_off -> Graph-Coloring(ON)=$spills_on"

if [ "$spills_on" -ge "$spills_off" ]; then
    echo "FAIL: Expected Graph Coloring (ON) to strictly reduce stack spills vs Linear Scan (OFF) ($spills_on >= $spills_off)"
    exit 1
fi

echo "PASS: test_c99_opt_o5_e2e (4-way GCC parity + spill reduction $spills_off -> $spills_on)"
