#!/usr/bin/env bash
# ==============================================================================
# Proteus CPython 3.12 Phase P2 E2E Suite (Issue #1258)
# Verifies:
#   1. GNU builtins runtime accuracy (clz/ctz/popcount/bswap/unreachable/constant_p/types_compatible_p)
#   2. __builtin_{add,sub,mul}_overflow exhaustive matrix vs GCC reference AND
#      Portable C (--target=c) under GCC -fsanitize=undefined
#   3. _Atomic implicit load/store/compound-assign/++/--/ptr/struct/array + <stdatomic.h>
#   4. 4-thread pthread contention test (exact sum 600,000, zero lost updates)
#   5. POSIX fn-ptr <-> void* & [0] array runtime test + -std=c99 -pedantic-errors rejection
#   6. CC=./bin/proteus-cc self-exec fork-bomb prevention & PROTEUS_HOST_CC override
#   7. CPython 3.12 ./configure probe (checking whether the C compiler works... yes)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(dirname "$(dirname "$SCRIPT_DIR")")"
BUILD_DIR="$PROTEUS_DIR/build/test_c99_c11_p2_$$"
PCC="$PROTEUS_DIR/bin/proteus-cc"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"
trap 'rm -rf "$BUILD_DIR"' EXIT

PASS=0
ok() {
    echo "  [PASS] $1"
    PASS=$((PASS + 1))
}

echo "========================================================================"
echo " Starting CPython 3.12 Phase P2 E2E Suite (Issue #1258)"
echo "========================================================================"

# ------------------------------------------------------------------------------
# 1. GNU Builtins & Overflow Matrix (native x86-64 vs GCC + Portable C UBSan)
# ------------------------------------------------------------------------------
cat > "$BUILD_DIR/builtins_test.c" << 'EOF'
#include <stdio.h>
#include <stdint.h>
#include <limits.h>

static int side_eff = 0;
static int bump(void) { side_eff += 1; return 7; }

static int check_unreachable(int x) {
    if (x == 0) __builtin_unreachable();
    return x + 10;
}

int main(void) {
    int fails = 0;

    /* clz / ctz / popcount (avoid 0 for GCC oracle parity) */
    uint32_t u32_vals[] = { 1U, 2U, 0x80U, 0x80000000U, 0xFFFFFFFFU, 0x12345678U };
    for (int i = 0; i < 6; i++) {
        uint32_t v = u32_vals[i];
        printf("b32 %u %d %d %d\n", v, __builtin_clz(v), __builtin_ctz(v), __builtin_popcount(v));
    }
    uint64_t u64_vals[] = { 1ULL, 0x100ULL, 0x8000000000000000ULL, 0xFFFFFFFFFFFFFFFFULL, 0x0123456789ABCDEFULL };
    for (int i = 0; i < 5; i++) {
        uint64_t v = u64_vals[i];
        printf("b64 %llu %d %d %d\n", (unsigned long long)v,
               __builtin_clzl(v), __builtin_ctzl(v), __builtin_popcountl(v));
        printf("b64ll %llu %d %d %d\n", (unsigned long long)v,
               __builtin_clzll(v), __builtin_ctzll(v), __builtin_popcountll(v));
    }

    /* bswap */
    printf("bs16 %u %u\n", (unsigned)__builtin_bswap16(0x1234U), (unsigned)__builtin_bswap16(0xABCDU));
    printf("bs32 %u %u\n", __builtin_bswap32(0x12345678U), __builtin_bswap32(0xDEADBEEFU));
    printf("bs64 %llu\n", (unsigned long long)__builtin_bswap64(0x0123456789ABCDEFULL));

    /* constant_p side-effect-free */
    int c1 = __builtin_constant_p(123);
    int c2 = __builtin_constant_p(bump());
    printf("cp %d %d %d\n", c1, c2, side_eff);

    /* types_compatible_p */
    printf("tc %d %d %d %d\n",
           __builtin_types_compatible_p(int, const int),
           __builtin_types_compatible_p(int, unsigned int),
           __builtin_types_compatible_p(int[], int[5]),
           __builtin_types_compatible_p(int *, void *));

    /* unreachable in dead branch */
    printf("ur %d\n", check_unreachable(5));

    /* overflow matrix: i32, u32, i64, u64, mixed, narrowing */
    int32_t r32 = 0; uint32_t ru32 = 0;
    int64_t r64 = 0; uint64_t ru64 = 0;
    int8_t r8 = 0; uint8_t ru8 = 0;
    int ov;

    ov = __builtin_add_overflow((int32_t)2147483647, (int32_t)1, &r32);
    printf("o1 %d %d\n", ov, r32);
    ov = __builtin_sub_overflow((int32_t)-2147483648, (int32_t)1, &r32);
    printf("o2 %d %d\n", ov, r32);
    ov = __builtin_mul_overflow((int32_t)-2147483648, (int32_t)-1, &r32);
    printf("o3 %d %d\n", ov, r32);
    ov = __builtin_sub_overflow((uint32_t)0U, (uint32_t)1U, &ru32);
    printf("o4 %d %u\n", ov, ru32);
    ov = __builtin_add_overflow((int32_t)-1, (uint32_t)1U, &ru32);
    printf("o5 %d %u\n", ov, ru32);
    ov = __builtin_add_overflow((int32_t)-1, (uint32_t)1U, &r32);
    printf("o6 %d %d\n", ov, r32);

    ov = __builtin_add_overflow((int64_t)9223372036854775807LL, (int64_t)1LL, &r64);
    printf("o7 %d %lld\n", ov, (long long)r64);
    ov = __builtin_sub_overflow((int64_t)(-9223372036854775807LL - 1LL), (int64_t)1LL, &r64);
    printf("o8 %d %lld\n", ov, (long long)r64);
    ov = __builtin_mul_overflow((int64_t)(-9223372036854775807LL - 1LL), (int64_t)-1LL, &r64);
    printf("o9 %d %lld\n", ov, (long long)r64);
    ov = __builtin_add_overflow((uint64_t)18446744073709551615ULL, (uint64_t)1ULL, &ru64);
    printf("o10 %d %llu\n", ov, (unsigned long long)ru64);
    ov = __builtin_mul_overflow((uint64_t)18446744073709551615ULL, (uint64_t)2ULL, &ru64);
    printf("o11 %d %llu\n", ov, (unsigned long long)ru64);
    ov = __builtin_sub_overflow((uint64_t)0ULL, (uint64_t)1ULL, &ru64);
    printf("o12 %d %llu\n", ov, (unsigned long long)ru64);

    /* Mixed 64-bit */
    ov = __builtin_add_overflow((int64_t)-1LL, (uint64_t)18446744073709551615ULL, &ru64);
    printf("o13 %d %llu\n", ov, (unsigned long long)ru64);
    ov = __builtin_add_overflow((int64_t)-5LL, (uint64_t)2ULL, &r64);
    printf("o14 %d %lld\n", ov, (long long)r64);
    ov = __builtin_add_overflow((int64_t)-5LL, (uint64_t)2ULL, &ru64);
    printf("o15 %d %llu\n", ov, (unsigned long long)ru64);
    ov = __builtin_sub_overflow((int64_t)-1LL, (uint64_t)18446744073709551615ULL, &r64);
    printf("o16 %d %lld\n", ov, (long long)r64);
    ov = __builtin_sub_overflow((uint64_t)0ULL, (int64_t)(-9223372036854775807LL - 1LL), &ru64);
    printf("o17 %d %llu\n", ov, (unsigned long long)ru64);
    ov = __builtin_mul_overflow((int64_t)(-9223372036854775807LL - 1LL), (uint64_t)1ULL, &r64);
    printf("o18 %d %lld\n", ov, (long long)r64);
    ov = __builtin_mul_overflow((int64_t)-2LL, (uint64_t)9223372036854775807ULL, &r64);
    printf("o19 %d %lld\n", ov, (long long)r64);

    /* Narrowing destinations */
    ov = __builtin_add_overflow((int32_t)100, (int32_t)27, &r8);
    printf("o20 %d %d\n", ov, (int)r8);
    ov = __builtin_add_overflow((int32_t)100, (int32_t)28, &r8);
    printf("o21 %d %d\n", ov, (int)r8);
    ov = __builtin_mul_overflow((uint32_t)16U, (uint32_t)16U, &ru8);
    printf("o22 %d %u\n", ov, (unsigned)ru8);
    ov = __builtin_mul_overflow((uint32_t)16U, (uint32_t)15U, &ru8);
    printf("o23 %d %u\n", ov, (unsigned)ru8);

    return fails;
}
EOF

gcc -std=gnu11 -O1 "$BUILD_DIR/builtins_test.c" -o "$BUILD_DIR/builtins_gcc"
"$BUILD_DIR/builtins_gcc" > "$BUILD_DIR/builtins_gcc.out"
ok "GCC reference built for GNU builtins & overflow matrix"

"$PCC" -std=c11 "$BUILD_DIR/builtins_test.c" -o "$BUILD_DIR/builtins_pcc"
"$BUILD_DIR/builtins_pcc" > "$BUILD_DIR/builtins_pcc.out"
diff -u "$BUILD_DIR/builtins_gcc.out" "$BUILD_DIR/builtins_pcc.out"
ok "proteus-cc x86-64 GNU builtins & overflow matrix matches GCC 100%"

# Portable C UBSan verification for %c-bitop, %c-unreachable & overflow helpers
"$PCC" -std=c11 -S --target=c "$BUILD_DIR/builtins_test.c" -o "$BUILD_DIR/builtins_c.c"
gcc -O1 -fsanitize=undefined -fno-sanitize-recover=undefined "$BUILD_DIR/builtins_c.c" -o "$BUILD_DIR/builtins_c_ubsan"
"$BUILD_DIR/builtins_c_ubsan" > "$BUILD_DIR/builtins_c_ubsan.out"
diff -u "$BUILD_DIR/builtins_gcc.out" "$BUILD_DIR/builtins_c_ubsan.out"
ok "Portable C backend + GCC UBSan matches GCC reference 100%"

# Also verify deterministic clz/ctz(0) in proteus-cc (must not trap!)
cat > "$BUILD_DIR/bitop_zero.c" << 'EOF'
#include <stdio.h>
int main(void) {
    unsigned int z32 = 0;
    unsigned long long z64 = 0;
    printf("%d %d %d %d\n", __builtin_clz(z32), __builtin_ctz(z32), __builtin_clzll(z64), __builtin_ctzll(z64));
    return 0;
}
EOF
"$PCC" -std=c11 "$BUILD_DIR/bitop_zero.c" -o "$BUILD_DIR/bitop_zero_pcc"
test "$("$BUILD_DIR/bitop_zero_pcc")" = "32 32 64 64"
"$PCC" -std=c11 -S --target=c "$BUILD_DIR/bitop_zero.c" -o "$BUILD_DIR/bitop_zero_gen.c"
gcc -O1 -fsanitize=undefined -fno-sanitize-recover=undefined "$BUILD_DIR/bitop_zero_gen.c" -o "$BUILD_DIR/bitop_zero_ubsan"
test "$("$BUILD_DIR/bitop_zero_ubsan")" = "32 32 64 64"
ok "Deterministic UB-safe clz/ctz(0) == 32/64 on x86-64 & Portable C UBSan"

# ------------------------------------------------------------------------------
# 2. _Atomic implicit load/store/RMW + <stdatomic.h> + 4-thread pthread test
# ------------------------------------------------------------------------------
cat > "$BUILD_DIR/atomic_test.c" << 'EOF'
#include <stdio.h>
#include <stdint.h>
#include <stdatomic.h>
#include <pthread.h>

_Atomic int g_counter = 0;
atomic_int g_hdr_int = 10;
_Atomic uint64_t g_hdr_u64 = 100ULL;

struct Node {
    _Atomic int count;
    int id;
};

static void *worker(void *arg) {
    (void)arg;
    for (int i = 0; i < 50000; i++) {
        ++g_counter;     /* +1 via lock xadd */
        g_counter += 2;  /* +2 via lock xadd */
        g_counter *= 1;  /* *1 via CAS retry loop */
    }
    return 0;
}

int main(void) {
    _Atomic int a = 5;
    _Atomic int b = 0;
    int c = (b = (a = 7));
    if (a != 7 || b != 7 || c != 7) return 1;
    int p1 = a++;
    int p2 = ++a;
    int p3 = a--;
    int p4 = --a;
    if (p1 != 7 || p2 != 9 || p3 != 9 || p4 != 7 || a != 7) return 2;
    a += 3;  /* 10 */
    a -= 2;  /* 8 */
    a |= 5;  /* 13 */
    a &= 11; /* 9 */
    a ^= 6;  /* 15 */
    a *= 4;  /* 60 */
    a /= 3;  /* 20 */
    a %= 7;  /* 6 */
    a <<= 2; /* 24 */
    a >>= 1; /* 12 */
    if (a != 12) return 3;

    /* _Atomic pointer arithmetic */
    int arr[4] = { 10, 20, 30, 40 };
    _Atomic(int *) ap = arr;
    ap++;
    ap += 2;
    if (*ap != 40) return 4;

    /* _Atomic struct member & array element */
    struct Node nd = { 1, 99 };
    nd.count += 4;
    if (nd.count != 5 || nd.id != 99) return 5;
    _Atomic int aarr[2] = { 10, 20 };
    aarr[1] += 5;
    if (aarr[0] != 10 || aarr[1] != 25) return 6;

    /* <stdatomic.h> typed API */
    int exp = 10;
    if (!atomic_compare_exchange_strong(&g_hdr_int, &exp, 42)) return 7;
    if (g_hdr_int != 42) return 8;
    g_hdr_u64 += 23ULL;
    if (g_hdr_u64 != 123ULL) return 9;

    /* 4-thread pthread contention test */
    pthread_t th[4];
    for (int i = 0; i < 4; i++) {
        if (pthread_create(&th[i], 0, worker, 0) != 0) return 10;
    }
    for (int i = 0; i < 4; i++) {
        if (pthread_join(th[i], 0) != 0) return 11;
    }
    printf("counter=%d\n", (int)g_counter);
    if (g_counter != 600000) return 12;
    return 0;
}
EOF

"$PCC" -std=c11 -pthread -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$BUILD_DIR/atomic_test.c" -o "$BUILD_DIR/atomic_pcc"
AT_OUT="$("$BUILD_DIR/atomic_pcc")"
test "$AT_OUT" = "counter=600000"
ok "_Atomic implicit load/store/RMW + <stdatomic.h> + 4-thread pthread contention (600000 exact)"

# ------------------------------------------------------------------------------
# 3. POSIX compat runtime & -std=c99 -pedantic-errors rejection
# ------------------------------------------------------------------------------
cat > "$BUILD_DIR/posix_compat.c" << 'EOF'
#include <stdio.h>
typedef int (*unary_fn)(int);
struct Slot { void *fn; };
static int add1(int x) { return x + 1; }
struct Flex { int len; unsigned char data[0]; };
static struct Slot s = { add1 };
int main(void) {
    unary_fn fp = s.fn;
    int eq = (s.fn == add1);
    printf("%d %d %zu\n", fp(41), eq, sizeof(struct Flex));
    return 0;
}
EOF

"$PCC" -std=c11 "$BUILD_DIR/posix_compat.c" -o "$BUILD_DIR/posix_compat_pcc"
test "$("$BUILD_DIR/posix_compat_pcc")" = "42 1 4"
ok "POSIX fn-ptr <-> void* & [0] array runtime test PASS under -std=c11"

if "$PCC" -std=c99 -pedantic-errors -c "$BUILD_DIR/posix_compat.c" -o "$BUILD_DIR/bad.o" >/dev/null 2>&1; then
    echo "  [FAIL] expected -std=c99 -pedantic-errors to reject fn-ptr <-> void* / [0]"
    exit 1
fi
ok "-std=c99 -pedantic-errors strictly rejects fn-ptr <-> void* / [0]"

# ------------------------------------------------------------------------------
# 4. Self-exec fork-bomb prevention (CC=$PCC) & PROTEUS_HOST_CC override
# ------------------------------------------------------------------------------
cat > "$BUILD_DIR/hello.c" << 'EOF'
int main(void) { return 0; }
EOF
timeout 10 env CC="$PCC" "$PCC" "$BUILD_DIR/hello.c" -o "$BUILD_DIR/hello_self"
"$BUILD_DIR/hello_self"
ok "CC=bin/proteus-cc does NOT self-exec (completed cleanly within 10s)"

timeout 10 env CC="$PCC" PROTEUS_HOST_CC="/usr/bin/gcc" "$PCC" "$BUILD_DIR/hello.c" -o "$BUILD_DIR/hello_override"
"$BUILD_DIR/hello_override"
ok "PROTEUS_HOST_CC override works with CC=bin/proteus-cc"

# ------------------------------------------------------------------------------
# 5. CPython 3.12 ./configure probe (if source tree exists locally)
# ------------------------------------------------------------------------------
CPY_SRC="$PROTEUS_DIR/build/third_party/Python-3.12.12"
if [ -x "$CPY_SRC/configure" ]; then
    CFG_DIR="$BUILD_DIR/cpy_configure"
    mkdir -p "$CFG_DIR"
    (
        cd "$CFG_DIR"
        timeout 30 env CC="$PCC" "$CPY_SRC/configure" >cfg.out 2>&1 || true
    )
    if grep -q "checking whether the C compiler works... yes" "$CFG_DIR/cfg.out"; then
        ok "CPython 3.12 ./configure passed 'checking whether the C compiler works... yes'"
    else
        echo "  [FAIL] CPython 3.12 ./configure did not pass C compiler check"
        tail -n 40 "$CFG_DIR/cfg.out" || true
        exit 1
    fi
else
    echo "  [SKIP] CPython 3.12 source tree not present at $CPY_SRC"
fi

echo "========================================================================"
echo " [PASS] CPython 3.12 Phase P2 E2E Suite: $PASS/$PASS checks PASSED"
echo "========================================================================"
