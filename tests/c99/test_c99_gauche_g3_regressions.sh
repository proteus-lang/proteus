#!/usr/bin/env bash
# =======================================================================
# Issue #1242: Gauche Phase G3 E2E Regression Suite
# Verifies glibc __sigsetjmp / siglongjmp ABI compatibility with:
#   1. pthread_cleanup_push + pthread_cancel unwinding (no SIGSEGV)
#   2. sigsetjmp(buf, 1) / siglongjmp signal-mask restoration
#   3. Bidirectional GCC <-> proteus-cc cross-ABI sigsetjmp/siglongjmp
#   4. ELF symbol hygiene (imports __sigsetjmp/siglongjmp, no __proteus_setjmp)
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

TMPDIR_G3="build/test_c99_gauche_g3"
rm -rf "$TMPDIR_G3"
mkdir -p "$TMPDIR_G3"
trap 'rm -rf "$TMPDIR_G3"' EXIT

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

echo "=== [E2E Test Suite: Gauche Phase G3 Regressions (Issue #1242)] ==="

# -----------------------------------------------------------------------
# 1. pthread_cleanup_push + pthread_cancel unwind + ELF symbol check
# -----------------------------------------------------------------------
cat > "$TMPDIR_G3/pthread_cancel_test.c" <<'EOF'
#include <pthread.h>
#include <unistd.h>

static volatile int g_cleanup_ran = 0;

static void on_cancel(void *arg) {
  int *flag = (int *)arg;
  *flag = 42;
}

static void *worker(void *arg) {
  pthread_cleanup_push(on_cancel, arg);
  for (;;) {
    sleep(10);
  }
  pthread_cleanup_pop(0);
  return 0;
}

int main(void) {
  pthread_t th;
  int res = 0;
  if (pthread_create(&th, 0, worker, &res) != 0) return 1;
  usleep(20000);
  if (pthread_cancel(th) != 0) return 2;
  void *ret = 0;
  if (pthread_join(th, &ret) != 0) return 3;
  if (ret != PTHREAD_CANCELED) return 4;
  if (res != 42) return 5;
  return 0;
}
EOF

"$CC_BIN" -O2 "${SYS_INCS[@]}" -c "$TMPDIR_G3/pthread_cancel_test.c" -o "$TMPDIR_G3/pthread_cancel_test.o"
if nm -u "$TMPDIR_G3/pthread_cancel_test.o" | grep -qE '(^|\s)__sigsetjmp($|\s)'; then
  pass "ELF imports glibc __sigsetjmp for pthread_cleanup_push"
else
  fail "ELF missing __sigsetjmp import in pthread_cancel_test.o"
fi
if nm "$TMPDIR_G3/pthread_cancel_test.o" | grep -q '__proteus_setjmp\|__proteus_longjmp'; then
  fail "ELF unexpectedly contains __proteus_setjmp/__proteus_longjmp"
else
  pass "ELF does NOT define/import __proteus_setjmp/__proteus_longjmp"
fi

cc "$TMPDIR_G3/pthread_cancel_test.o" -lpthread -o "$TMPDIR_G3/pthread_cancel_test"
if timeout 10 "$TMPDIR_G3/pthread_cancel_test"; then
  pass "pthread_cleanup_push + pthread_cancel unwind executed cleanly (cleanup ran=42)"
else
  fail "pthread_cancel_test failed (rc=$?)"
fi

# -----------------------------------------------------------------------
# 2. sigsetjmp(buf, 1) + siglongjmp signal-mask restoration at -O2
# -----------------------------------------------------------------------
cat > "$TMPDIR_G3/sigmask_test.c" <<'EOF'
#include <setjmp.h>
#include <signal.h>

static int check_sigmask(void) {
  sigset_t orig, cur;
  sigemptyset(&orig);
  sigaddset(&orig, SIGUSR1);
  if (sigprocmask(SIG_BLOCK, &orig, 0) != 0) return 10;

  sigjmp_buf env;
  int r = sigsetjmp(env, 1);
  if (r == 0) {
    /* Unblock SIGUSR1 before jumping back */
    if (sigprocmask(SIG_UNBLOCK, &orig, 0) != 0) return 11;
    if (sigprocmask(SIG_SETMASK, 0, &cur) != 0) return 12;
    if (sigismember(&cur, SIGUSR1) != 0) return 13;
    siglongjmp(env, 7);
    return 14;
  }
  if (r != 7) return 15;
  /* siglongjmp must have restored SIGUSR1 in signal mask */
  if (sigprocmask(SIG_SETMASK, 0, &cur) != 0) return 16;
  if (sigismember(&cur, SIGUSR1) != 1) return 17;
  return 0;
}

int main(void) {
  return check_sigmask();
}
EOF

"$CC_BIN" -O2 "${SYS_INCS[@]}" -c "$TMPDIR_G3/sigmask_test.c" -o "$TMPDIR_G3/sigmask_test.o"
if nm -u "$TMPDIR_G3/sigmask_test.o" | grep -qE '(^|\s)siglongjmp($|\s)'; then
  pass "ELF imports glibc siglongjmp"
else
  fail "ELF missing siglongjmp import in sigmask_test.o"
fi
cc "$TMPDIR_G3/sigmask_test.o" -o "$TMPDIR_G3/sigmask_test"
if "$TMPDIR_G3/sigmask_test"; then
  pass "sigsetjmp(buf, 1) / siglongjmp restored SIGUSR1 mask at -O2"
else
  fail "sigmask_test failed (rc=$?)"
fi

# -----------------------------------------------------------------------
# 3. Bidirectional Cross-ABI sigsetjmp/siglongjmp (proteus-cc <-> GCC)
# -----------------------------------------------------------------------
cat > "$TMPDIR_G3/xabi_gcc.c" <<'EOF'
#include <setjmp.h>
extern void pcc_do_siglongjmp(sigjmp_buf env, int val);
extern int pcc_set_and_call(void (*cb)(sigjmp_buf, int));

void gcc_do_siglongjmp(sigjmp_buf env, int val) {
  siglongjmp(env, val);
}

int main(void) {
  /* Direction A: GCC sigsetjmp, proteus-cc siglongjmp */
  sigjmp_buf env;
  volatile int a = 10;
  int r = sigsetjmp(env, 0);
  if (r == 0) {
    a = 20;
    pcc_do_siglongjmp(env, 13);
    return 1;
  }
  if (r != 13 || a != 20) return 2;

  /* Direction B: proteus-cc sigsetjmp, GCC siglongjmp */
  int res = pcc_set_and_call(gcc_do_siglongjmp);
  if (res != 1083) return 3;
  return 0;
}
EOF

cat > "$TMPDIR_G3/xabi_pcc.c" <<'EOF'
#include <setjmp.h>

void pcc_do_siglongjmp(sigjmp_buf env, int val) {
  siglongjmp(env, val);
}

int pcc_set_and_call(void (*cb)(sigjmp_buf, int)) {
  int param_x = 4;
  int a = param_x + 1;
  int b = 10;
  int c = 20;
  int d = 30;
  sigjmp_buf env;
  int r = sigsetjmp(env, 0);
  if (r == 0) {
    param_x += 5;
    a += 100;
    b += 200;
    c += 300;
    d += 400;
    cb(env, 9);
    return -1;
  }
  return param_x + a + b + c + d + r;
}
EOF

cc -O2 -c "$TMPDIR_G3/xabi_gcc.c" -o "$TMPDIR_G3/xabi_gcc.o"
"$CC_BIN" -O2 "${SYS_INCS[@]}" -c "$TMPDIR_G3/xabi_pcc.c" -o "$TMPDIR_G3/xabi_pcc.o"
cc "$TMPDIR_G3/xabi_gcc.o" "$TMPDIR_G3/xabi_pcc.o" -o "$TMPDIR_G3/xabi_sigjmp"
if "$TMPDIR_G3/xabi_sigjmp"; then
  pass "Bidirectional cross-ABI sigsetjmp/siglongjmp (proteus-cc <-> GCC, -O2)"
else
  fail "Bidirectional cross-ABI sigsetjmp/siglongjmp failed (rc=$?)"
fi

echo "-------------------------------------------------------"
echo " [RESULT] Gauche Phase G3 E2E: $PASS passed, $FAIL failed"
echo "-------------------------------------------------------"
[ "$FAIL" -eq 0 ]
