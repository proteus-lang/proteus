#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

TMPDIR_G2="build/test_c99_gauche_g2"
rm -rf "$TMPDIR_G2"
mkdir -p "$TMPDIR_G2"

PASS=0
FAIL=0

pass() {
  echo "  [PASS] $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "  [FAIL] $1"
  FAIL=$((FAIL + 1))
}

CC_BIN="./bin/proteus-cc"
if [ ! -x "$CC_BIN" ]; then
  echo "ERROR: $CC_BIN not found or not executable" >&2
  exit 1
fi

echo "=== [E2E Test Suite: Gauche Phase G2 Features (Issue #1241)] ==="

# -----------------------------------------------------------------------
# 1. Atomics: real x86-64 instructions + 4-thread pthread contention test
# -----------------------------------------------------------------------
cat > "$TMPDIR_G2/atomics_mt.c" <<'EOF'
#include <stdatomic.h>
#include <pthread.h>
#include <stdint.h>

static _Atomic(unsigned int) g_cnt = 0;
static _Atomic(unsigned long) g_cas_cnt = 0;
static _Atomic(unsigned char) g_b = 0;
static _Atomic(unsigned short) g_s = 0;
static atomic_flag g_flag = ATOMIC_FLAG_INIT;

static void cas_inc(void) {
  unsigned long old = atomic_load(&g_cas_cnt);
  while (!atomic_compare_exchange_weak(&g_cas_cnt, &old, old + 1)) {
    /* retry */
  }
}

static void *worker(void *arg) {
  (void)arg;
  int i;
  for (i = 0; i < 20000; i++) {
    atomic_fetch_add(&g_cnt, 1);
    cas_inc();
    atomic_fetch_add(&g_b, 1);
    atomic_fetch_add(&g_s, 1);
    while (atomic_flag_test_and_set(&g_flag)) {}
    atomic_flag_clear(&g_flag);
  }
  return 0;
}

int atomic_insn_probe(_Atomic(unsigned int) *p, unsigned int *exp, unsigned int des) {
  atomic_thread_fence(memory_order_seq_cst);
  atomic_store(p, des);
  unsigned int x = atomic_exchange(p, des + 1);
  atomic_fetch_add(p, 3);
  int ok = atomic_compare_exchange_strong(p, exp, des + 7);
  return (int)(x + (unsigned int)ok);
}

int main(void) {
  pthread_t th[4];
  int i;
  for (i = 0; i < 4; i++) {
    if (pthread_create(&th[i], 0, worker, 0) != 0) return 10 + i;
  }
  for (i = 0; i < 4; i++) {
    pthread_join(th[i], 0);
  }
  unsigned int v = atomic_load(&g_cnt);
  unsigned long cv = atomic_load(&g_cas_cnt);
  unsigned char bv = atomic_load(&g_b);
  unsigned short sv = atomic_load(&g_s);
  if (v != 80000u) return 1;
  if (cv != 80000ul) return 2;
  if (bv != (unsigned char)(80000u & 0xFFu)) return 3;
  if (sv != (unsigned short)(80000u & 0xFFFFu)) return 4;
  return 0;
}
EOF

"$CC_BIN" -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include -c "$TMPDIR_G2/atomics_mt.c" -o "$TMPDIR_G2/atomics_mt.o"
DISASM="$(objdump -d "$TMPDIR_G2/atomics_mt.o")"
if printf '%s\n' "$DISASM" | grep -q 'mfence'; then
  pass "atomics objdump: mfence emitted"
else
  fail "atomics objdump: mfence missing"
fi
if printf '%s\n' "$DISASM" | grep -q 'xchg'; then
  pass "atomics objdump: xchg emitted"
else
  fail "atomics objdump: xchg missing"
fi
if printf '%s\n' "$DISASM" | grep -q 'lock xadd'; then
  pass "atomics objdump: lock xadd emitted"
else
  fail "atomics objdump: lock xadd missing"
fi
if printf '%s\n' "$DISASM" | grep -q 'lock cmpxchg'; then
  pass "atomics objdump: lock cmpxchg emitted"
else
  fail "atomics objdump: lock cmpxchg missing"
fi

cc "$TMPDIR_G2/atomics_mt.o" -lpthread -o "$TMPDIR_G2/atomics_mt"
if "$TMPDIR_G2/atomics_mt"; then
  pass "atomics 4-thread pthread contention (80000 fetch_add + 80000 CAS + flag spinlock)"
else
  fail "atomics 4-thread pthread contention failed (rc=$?)"
fi

# -----------------------------------------------------------------------
# 2. __builtin_alloca / <alloca.h> & local C99 VLA + >6 stack args + rbp
# -----------------------------------------------------------------------
cat > "$TMPDIR_G2/alloca_test.c" <<'EOF'
#include <alloca.h>
#include <stdint.h>

static int sum8_args(int a0, int a1, int a2, int a3, int a4, int a5, int a6, int a7) {
  return a0 + a1 + a2 + a3 + a4 + a5 + a6 + a7;
}

static int test_alloca_args(int a0, int a1, int a2, int a3, int a4, int a5, int a6, int a7, int n) {
  int total = 0;
  int k;
  unsigned char *first = (unsigned char *)alloca((size_t)(n + 1));
  if (((uintptr_t)first & 15ul) != 0ul) return -1;
  for (k = 0; k < 5; k++) {
    unsigned char *p = (unsigned char *)__builtin_alloca((size_t)(17 + k * 5));
    if (((uintptr_t)p & 15ul) != 0ul) return -2;
    p[0] = (unsigned char)(k + 1);
    total += (int)p[0];
  }
  int vla[n];
  if (((uintptr_t)vla & 15ul) != 0ul) return -3;
  for (k = 0; k < n; k++) {
    vla[k] = k + 1;
    total += vla[k];
  }
  total += sum8_args(a0, a1, a2, a3, a4, a5, a6, a7);
  return total;
}

int main(void) {
  /* loop: 1+2+3+4+5=15, vla(6): 1+2+3+4+5+6=21, args(1..8): 36 => 72 */
  int r1 = test_alloca_args(1, 2, 3, 4, 5, 6, 7, 8, 6);
  if (r1 != 72) return 1;
  /* second call verifies caller rbp/rsp stayed balanced */
  int r2 = test_alloca_args(2, 2, 2, 2, 2, 2, 2, 2, 10);
  /* loop: 15, vla(10): 55, args: 16 => 86 */
  if (r2 != 86) return 2;
  return 0;
}
EOF

"$CC_BIN" "$TMPDIR_G2/alloca_test.c" -o "$TMPDIR_G2/alloca_test"
if "$TMPDIR_G2/alloca_test"; then
  pass "alloca & VLA: 16B alignment, loop alloc, >6 incoming/outgoing args, rbp preservation"
else
  fail "alloca & VLA test failed (rc=$?)"
fi

# -----------------------------------------------------------------------
# 3. _Complex SysV AMD64 ABI cross-link test (proteus-cc <-> gcc)
# -----------------------------------------------------------------------
cat > "$TMPDIR_G2/complex_common.h" <<'EOF'
struct WrapC64 { double _Complex z; };
float _Complex gcc_add_cf32(float _Complex a, float _Complex b);
double _Complex gcc_mul_cf64(double _Complex a, double _Complex b);
float _Complex pcc_add_cf32(float _Complex a, float _Complex b);
double _Complex pcc_mul_cf64(double _Complex a, double _Complex b);
double _Complex gcc_wrap_cf64(struct WrapC64 w);
double _Complex pcc_wrap_cf64(struct WrapC64 w);
EOF

cat > "$TMPDIR_G2/complex_gcc.c" <<'EOF'
#include "complex_common.h"
float _Complex gcc_add_cf32(float _Complex a, float _Complex b) { return a + b; }
double _Complex gcc_mul_cf64(double _Complex a, double _Complex b) { return a * b; }
double _Complex gcc_wrap_cf64(struct WrapC64 w) { return w.z + (1.0 + 2.0i); }

int gcc_verify_pcc(void) {
  float _Complex sf = pcc_add_cf32(1.5f + 2.5fi, 3.0f + 4.0fi);
  if (__real__(sf) != 4.5f || __imag__(sf) != 6.5f) return 11;
  double _Complex pd = pcc_mul_cf64(1.0 + 2.0i, 3.0 + 4.0i);
  if (__real__(pd) != -5.0 || __imag__(pd) != 10.0) return 12;
  struct WrapC64 w;
  w.z = 5.0 + 6.0i;
  double _Complex wr = pcc_wrap_cf64(w);
  if (__real__(wr) != 6.0 || __imag__(wr) != 8.0) return 13;
  return 0;
}
EOF

cat > "$TMPDIR_G2/complex_pcc.c" <<'EOF'
#include "complex_common.h"
int gcc_verify_pcc(void);

float _Complex pcc_add_cf32(float _Complex a, float _Complex b) { return a + b; }
double _Complex pcc_mul_cf64(double _Complex a, double _Complex b) { return a * b; }
double _Complex pcc_wrap_cf64(struct WrapC64 w) { return w.z + (1.0 + 2.0i); }

int main(void) {
  /* proteus-cc calling gcc */
  float _Complex sf = gcc_add_cf32(1.5f + 2.5fi, 3.0f + 4.0fi);
  if (crealf(sf) != 4.5f || cimagf(sf) != 6.5f) return 1;
  double _Complex pd = gcc_mul_cf64(1.0 + 2.0i, 3.0 + 4.0i);
  if (creal(pd) != -5.0 || cimag(pd) != 10.0) return 2;
  struct WrapC64 w;
  w.z = 5.0 + 6.0i;
  double _Complex wr = gcc_wrap_cf64(w);
  if (creal(wr) != 6.0 || cimag(wr) != 8.0) return 3;
  /* gcc calling proteus-cc */
  return gcc_verify_pcc();
}
EOF

cc -c -I"$TMPDIR_G2" "$TMPDIR_G2/complex_gcc.c" -o "$TMPDIR_G2/complex_gcc.o"
"$CC_BIN" -c -I"$TMPDIR_G2" "$TMPDIR_G2/complex_pcc.c" -o "$TMPDIR_G2/complex_pcc.o"
cc "$TMPDIR_G2/complex_gcc.o" "$TMPDIR_G2/complex_pcc.o" -o "$TMPDIR_G2/complex_xabi"
if "$TMPDIR_G2/complex_xabi"; then
  pass "_Complex SysV AMD64 cross-ABI link (proteus-cc <-> gcc, cf32/cf64/struct field)"
else
  fail "_Complex cross-ABI test failed (rc=$?)"
fi

echo "-------------------------------------------------------"
echo " [RESULT] Gauche Phase G2 E2E: $PASS passed, $FAIL failed"
echo "-------------------------------------------------------"
[ "$FAIL" -eq 0 ]
