#!/usr/bin/env bash
# =======================================================================
# Issue #1243: Boehm GC 8.2.4 C99 Compatibility Native E2E Suite
# Verifies with bin/proteus-cc -O2:
#   1. __builtin_frame_address(0) returns a valid stack frame pointer
#      above local vars and properly preserves rbp/rsp across calls.
#   2. __builtin_return_address(0) returns a valid return address inside
#      the caller function.
#   3. asm volatile("" ::: "memory") + volatile ordering + sigsetjmp
#      non-volatile local preservation at -O2.
#   4. GNU '$' identifiers, __int128_t/struct layout, and zero-length
#      arrays T a[0] cross-link cleanly with GCC.
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

TMPDIR_G4="build/test_c99_boehm_gc_compat"
rm -rf "$TMPDIR_G4"
mkdir -p "$TMPDIR_G4"
trap 'rm -rf "$TMPDIR_G4"' EXIT

CC_BIN="$ROOT_DIR/bin/proteus-cc"
if [ ! -x "$CC_BIN" ]; then
  echo "ERROR: $CC_BIN not found or not executable" >&2
  exit 1
fi

SYS_INCS=(-isystem /usr/include/x86_64-linux-gnu -isystem /usr/include)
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

echo "=== [E2E Test Suite: Boehm GC C99 Compatibility (Issue #1243)] ==="

# 1. Native __builtin_frame_address(0) & __builtin_return_address(0)
cat > "$TMPDIR_G4/frame_ret_addr.c" <<'EOF'
#include <stdint.h>

static void *callee_fp(int marker) {
  int local = marker;
  void *fp = __builtin_frame_address(0);
  if (fp == 0) return 0;
  /* Local stack variable must lie below or at frame pointer on x86-64 */
  if ((uintptr_t)&local > (uintptr_t)fp) return 0;
  if (((uintptr_t)fp & 7ul) != 0ul) return 0;
  return fp;
}

static void *callee_ra(void) {
  return __builtin_return_address(0);
}

int main(void) {
  int top_local = 123;
  void *c_fp = callee_fp(42);
  if (c_fp == 0) return 1;
  if ((uintptr_t)c_fp >= (uintptr_t)&top_local) return 2;

  void *ra = callee_ra();
  uintptr_t m_addr = (uintptr_t)main;
  uintptr_t r_addr = (uintptr_t)ra;
  if (ra == 0) return 3;
  /* Return address must be within main's code region */
  if (r_addr <= m_addr || (r_addr - m_addr) > 4096ul) return 4;

  /* Second call verifies balanced rbp/rsp */
  void *c_fp2 = callee_fp(99);
  if (c_fp2 != c_fp) return 5;
  return 0;
}
EOF

"$CC_BIN" -O2 "${SYS_INCS[@]}" "$TMPDIR_G4/frame_ret_addr.c" -o "$TMPDIR_G4/frame_ret_addr"
if "$TMPDIR_G4/frame_ret_addr"; then
  pass "__builtin_frame_address(0) & __builtin_return_address(0) verified natively at -O2"
else
  fail "frame_ret_addr failed (rc=$?)"
fi

# 2. volatile + asm volatile("" ::: "memory") + sigsetjmp preservation at -O2
cat > "$TMPDIR_G4/gc_barrier_sigjmp.c" <<'EOF'
#include <setjmp.h>
#include <stdint.h>

static volatile int g_state = 0;

static void step_and_jump(sigjmp_buf env) {
  g_state = 10;
  __asm__ __volatile__("" : : : "memory");
  g_state += 32;
  siglongjmp(env, 7);
}

int main(void) {
  sigjmp_buf env;
  int a = 11;
  int b = 22;
  int r = sigsetjmp(env, 0);
  if (r == 0) {
    a = 100;
    b = 200;
    step_and_jump(env);
    return 1;
  }
  if (r != 7) return 2;
  if (g_state != 42) return 3;
  if (a != 100 || b != 200) return 4;
  return 0;
}
EOF

"$CC_BIN" -O2 "${SYS_INCS[@]}" -c "$TMPDIR_G4/gc_barrier_sigjmp.c" -o "$TMPDIR_G4/gc_barrier_sigjmp.o"
cc "$TMPDIR_G4/gc_barrier_sigjmp.o" -o "$TMPDIR_G4/gc_barrier_sigjmp"
if "$TMPDIR_G4/gc_barrier_sigjmp"; then
  pass "volatile ordering + asm volatile memory barrier + sigsetjmp local preservation (-O2)"
else
  fail "gc_barrier_sigjmp failed (rc=$?)"
fi

# 3. GNU '$' identifier, __int128_t, and zero-length array ABI parity vs GCC
cat > "$TMPDIR_G4/gnu_gc_feats_gcc.c" <<'EOF'
#include <stddef.h>
struct gc_regs { __int128_t u[2]; int tag; };
struct gc_zarr { int len; unsigned char buf[0]; };
int check_from_gcc(size_t s_regs, size_t off_tag, size_t s_zarr, int v) {
  if (s_regs != sizeof(struct gc_regs)) return 1;
  if (off_tag != offsetof(struct gc_regs, tag)) return 2;
  if (s_zarr != sizeof(struct gc_zarr)) return 3;
  if (v != 77) return 4;
  return 0;
}
EOF

cat > "$TMPDIR_G4/gnu_gc_feats_pcc.c" <<'EOF'
#include <stddef.h>
struct gc_regs { __int128_t u[2]; int tag; };
struct gc_zarr { int len; unsigned char buf[0]; };
int check_from_gcc(size_t s_regs, size_t off_tag, size_t s_zarr, int v);
static int val$gc$1 = 70;
static int helper$add(int x) { return x + 7; }
int main(void) {
  return check_from_gcc(
    sizeof(struct gc_regs),
    offsetof(struct gc_regs, tag),
    sizeof(struct gc_zarr),
    helper$add(val$gc$1));
}
EOF

cc -O2 -c "$TMPDIR_G4/gnu_gc_feats_gcc.c" -o "$TMPDIR_G4/gnu_gc_feats_gcc.o"
"$CC_BIN" -O2 "${SYS_INCS[@]}" -c "$TMPDIR_G4/gnu_gc_feats_pcc.c" -o "$TMPDIR_G4/gnu_gc_feats_pcc.o"
cc "$TMPDIR_G4/gnu_gc_feats_gcc.o" "$TMPDIR_G4/gnu_gc_feats_pcc.o" -o "$TMPDIR_G4/gnu_gc_feats"
if "$TMPDIR_G4/gnu_gc_feats"; then
  pass "GNU '$' ident + __int128_t + zero-length array layout parity vs GCC"
else
  fail "gnu_gc_feats failed (rc=$?)"
fi

# 4. x86-64 red-zone safety (>128 B below %rsp) for leaf, atomic, and inline-asm frames under SIGALRM
cat > "$TMPDIR_G4/redzone_signal_safety.c" <<'EOF'
#include <signal.h>
#include <stdint.h>
#include <sys/time.h>

static volatile sig_atomic_t g_sig_count = 0;
static volatile int g_atom = 1;

static void alarm_handler(int sig) {
  volatile uint64_t scrub[32];
  for (int i = 0; i < 32; i++) scrub[i] = 0xdeadbeefdeadbeefULL ^ (uint64_t)sig;
  g_sig_count++;
  (void)scrub[0];
}

static __attribute__((noinline)) uint64_t helper_mix(uint64_t x, uint64_t y) {
  volatile uint64_t pad = x ^ y;
  return pad + 17ULL;
}

static __attribute__((noinline)) uint64_t leaf_big_frame(uint64_t seed) {
  uint64_t buf[48];
  for (int i = 0; i < 48; i++) buf[i] = seed + (uint64_t)i * 13ULL;
  uint64_t sum = 0;
  for (int i = 0; i < 48; i++) sum += buf[i];
  for (int i = 0; i < 48; i++) {
    if (buf[i] != seed + (uint64_t)i * 13ULL) return 0;
  }
  return sum;
}

static __attribute__((noinline)) uint64_t atomic_big_frame(uint64_t seed) {
  uint64_t buf[48];
  for (int i = 0; i < 48; i++) buf[i] = seed + (uint64_t)i * 29ULL;
  int old = __atomic_fetch_add(&g_atom, 1, __ATOMIC_SEQ_CST);
  __atomic_store_n(&g_atom, old + 1, __ATOMIC_RELEASE);
  int cur = __atomic_load_n(&g_atom, __ATOMIC_ACQUIRE);
  uint64_t m = helper_mix((uint64_t)cur, seed);
  for (int i = 0; i < 48; i++) {
    if (buf[i] != seed + (uint64_t)i * 29ULL) return 0;
  }
  return buf[0] + buf[47] + m;
}

static __attribute__((noinline)) uint64_t asm_big_frame(uint64_t seed) {
  uint64_t buf[48];
  for (int i = 0; i < 48; i++) buf[i] = seed + (uint64_t)i * 41ULL;
  uint64_t acc = seed;
  __asm__ __volatile__("" : "+r"(acc) : : "memory");
  uint64_t m = helper_mix(acc, buf[23]);
  __asm__ __volatile__("" : "+r"(m) : : "memory");
  for (int i = 0; i < 48; i++) {
    if (buf[i] != seed + (uint64_t)i * 41ULL) return 0;
  }
  return buf[0] + buf[47] + m;
}

int main(void) {
  struct sigaction sa;
  sa.sa_handler = alarm_handler;
  sigemptyset(&sa.sa_mask);
  sa.sa_flags = 0;
  if (sigaction(SIGALRM, &sa, 0) != 0) return 10;

  struct itimerval it;
  it.it_interval.tv_sec = 0;
  it.it_interval.tv_usec = 1000;
  it.it_value.tv_sec = 0;
  it.it_value.tv_usec = 1000;
  if (setitimer(ITIMER_REAL, &it, 0) != 0) return 11;

  for (uint64_t iter = 1; iter <= 2000; iter++) {
    uint64_t expected_leaf = 0;
    for (int i = 0; i < 48; i++) expected_leaf += iter + (uint64_t)i * 13ULL;
    if (leaf_big_frame(iter) != expected_leaf) return 1;
    if (atomic_big_frame(iter) == 0) return 2;
    if (asm_big_frame(iter) == 0) return 3;
  }

  it.it_interval.tv_usec = 0;
  it.it_value.tv_usec = 0;
  setitimer(ITIMER_REAL, &it, 0);
  if (g_sig_count < 1) return 4;
  return 0;
}
EOF

"$CC_BIN" -O2 "${SYS_INCS[@]}" -c "$TMPDIR_G4/redzone_signal_safety.c" -o "$TMPDIR_G4/redzone_signal_safety.o"
if python3 - "$TMPDIR_G4/redzone_signal_safety.o" <<'PY'
import re, subprocess, sys
out = subprocess.check_output(["objdump", "-d", sys.argv[1]], text=True)
bad = []
cur = None
for line in out.splitlines():
    m = re.match(r"^[0-9a-f]+ <([^>]+)>:", line)
    if m:
        cur = m.group(1)
        continue
    for m2 in re.finditer(r"-0x([0-9a-f]+)\(%rsp\)", line):
        if int(m2.group(1), 16) > 0x80:
            bad.append((cur, m2.group(0), line.strip()))
if bad:
    for item in bad[:10]:
        print("REDZONE VIOLATION:", item, file=sys.stderr)
    sys.exit(1)
PY
then
  cc "$TMPDIR_G4/redzone_signal_safety.o" -o "$TMPDIR_G4/redzone_signal_safety"
  if "$TMPDIR_G4/redzone_signal_safety"; then
    pass "x86-64 red-zone safety (leaf + atomic + inline-asm >256B frames under SIGALRM, 0 violations)"
  else
    fail "redzone_signal_safety runtime failed (rc=$?)"
  fi
else
  fail "redzone_signal_safety objdump check found >128B below %rsp accesses"
fi

echo "-------------------------------------------------------"
echo " [RESULT] Boehm GC C99 Compat E2E: $PASS passed, $FAIL failed"
echo "-------------------------------------------------------"
[ "$FAIL" -eq 0 ]
