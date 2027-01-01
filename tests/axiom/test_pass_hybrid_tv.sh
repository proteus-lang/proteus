#!/bin/sh
# E2E test suite for --tv-pass hybrid translation validation mode (Issue #1359)
set -eu

PASS=0
FAIL=0
TMPDIR="build/tests/test_pass_hybrid_tv_e2e"
mkdir -p "$TMPDIR"
cleanup() {
  rm -rf "$TMPDIR"
}
trap cleanup EXIT

ok() {
  PASS=$((PASS + 1))
  echo "  [PASS] $1"
}

ng() {
  FAIL=$((FAIL + 1))
  echo "  [FAIL] $1"
}

echo "=== [E2E Test Suite: --tv-pass Hybrid Translation Validation (#1359)] ==="

# 1. Scheme program via bin/proteus build --tv-pass=128,132c,133
cat > "$TMPDIR/tv_sample.scm" << 'EOF'
(import (scheme base) (scheme write))
(define (calc x y)
  (let ((z (+ (* x 2) (- y 0))))
    (if (> z 10)
        (+ z 3)
        (- z 1))))
(display (calc 6 4))
(newline)
EOF

if bin/proteus build --tv-pass=128,132c,133 -o "$TMPDIR/tv_scm_bin" "$TMPDIR/tv_sample.scm" 2> "$TMPDIR/scm.err"; then
  SCM_OUT=$("$TMPDIR/tv_scm_bin")
  if [ "$SCM_OUT" = "19" ]; then
    ok "1.1 Scheme binary compiles and evaluates to 19 under --tv-pass=128,132c,133"
  else
    ng "1.1 Scheme output mismatch: got '$SCM_OUT', expected '19'"
  fi
  if grep -q "\[axiom-tv\]" "$TMPDIR/scm.err" && grep -q "counterexample-failed=0" "$TMPDIR/scm.err"; then
    ok "1.2 Scheme build emitted [axiom-tv] summary with counterexample-failed=0"
  else
    ng "1.2 Scheme stderr missing [axiom-tv] summary: $(cat "$TMPDIR/scm.err")"
  fi
else
  ng "1.1 bin/proteus build --tv-pass=128,132c,133 failed: $(cat "$TMPDIR/scm.err")"
fi

# 2. C99 program via bin/proteus-cc -O2 --tv-pass=132c,133
cat > "$TMPDIR/tv_sample.c" << 'EOF'
#include <stdio.h>
int arith_branch(int a, int b) {
    int x = a * 2 + 0;
    int y = (x ^ 0) + b;
    if (a > 3) return y + 5;
    return y - 2;
}
int sum_loop(int n) {
    int s = 0;
    for (int i = 0; i < n; i = i + 1) s = s + i;
    return s;
}
int main(void) {
    printf("%d\n", arith_branch(5, 3) + sum_loop(6));
    return 0;
}
EOF

if bin/proteus-cc -O2 --tv-pass=132c,133 -o "$TMPDIR/tv_c_bin" "$TMPDIR/tv_sample.c" 2> "$TMPDIR/c.err"; then
  C_OUT=$("$TMPDIR/tv_c_bin")
  if [ "$C_OUT" = "33" ]; then
    ok "2.1 C99 binary compiles and evaluates to 33 under --tv-pass=132c,133"
  else
    ng "2.1 C99 output mismatch: got '$C_OUT', expected '33'"
  fi
  if grep -q "\[axiom-tv\]" "$TMPDIR/c.err" && grep -q "counterexample-failed=0" "$TMPDIR/c.err"; then
    ok "2.2 C99 build emitted [axiom-tv] summary with counterexample-failed=0"
  else
    ng "2.2 C99 stderr missing [axiom-tv] summary: $(cat "$TMPDIR/c.err")"
  fi
else
  ng "2.1 bin/proteus-cc -O2 --tv-pass=132c,133 failed: $(cat "$TMPDIR/c.err")"
fi

# 3. CWE-20 invalid CLI flags rejected with DRV-TV-001
if bin/proteus build --tv-pass=bogus -o "$TMPDIR/bad1" "$TMPDIR/tv_sample.scm" 2> "$TMPDIR/bad1.err"; then
  ng "3.1 bin/proteus accepted invalid --tv-pass=bogus"
else
  if grep -q "DRV-TV-001" "$TMPDIR/bad1.err"; then
    ok "3.1 bin/proteus rejected --tv-pass=bogus with DRV-TV-001"
  else
    ng "3.1 bin/proteus error missing DRV-TV-001: $(cat "$TMPDIR/bad1.err")"
  fi
fi

if bin/proteus-cc --tv-budget-ms=0 -o "$TMPDIR/bad2" "$TMPDIR/tv_sample.c" 2> "$TMPDIR/bad2.err"; then
  ng "3.2 bin/proteus-cc accepted invalid --tv-budget-ms=0"
else
  if grep -q "DRV-TV-001" "$TMPDIR/bad2.err"; then
    ok "3.2 bin/proteus-cc rejected --tv-budget-ms=0 with DRV-TV-001"
  else
    ng "3.2 bin/proteus-cc error missing DRV-TV-001: $(cat "$TMPDIR/bad2.err")"
  fi
fi

echo "=== Summary: $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
