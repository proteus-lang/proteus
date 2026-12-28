#!/usr/bin/env bash
set -euo pipefail

PROTEUS_CC="${PROTEUS_CC:-./bin/proteus-cc}"
HOST_CC="${HOST_CC:-gcc}"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

PASS=0
FAIL=0

pass() {
  echo "  [PASS] $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "  [FAIL] $1: $2"
  FAIL=$((FAIL + 1))
}

echo "===================================================================="
echo " C99 PCO Auto-Seal & Disjoint Base E2E Suite (Issue #1311)"
echo "===================================================================="

# Test 1: restrict EBB heap CSE -> pco-alias > 0 & runtime parity vs -O0 / gcc -O2
cat > "$TMPDIR/t1_restrict.c" <<'EOF'
int foo(int * restrict dst, const int * restrict src) {
    int a = src[0];
    dst[0] = a + 1;
    int b = src[0];
    return a + b;
}

int main(void) {
    int s = 20;
    int d = 0;
    return foo(&d, &s) + d;
}
EOF

if "$PROTEUS_CC" -O2 --proof-stats "$TMPDIR/t1_restrict.c" -o "$TMPDIR/t1_o2" >/dev/null 2>"$TMPDIR/t1_o2.err"; then
  cat "$TMPDIR/t1_o2.err"
  if grep -qE "pco-alias=[1-9][0-9]*" "$TMPDIR/t1_o2.err"; then
    pass "t1_restrict emits non-zero pco-alias under -O2 --proof-stats"
  else
    fail "t1_restrict emits non-zero pco-alias" "stats=$(cat "$TMPDIR/t1_o2.err")"
  fi
else
  fail "t1_restrict compiles with -O2 --proof-stats" "$(cat "$TMPDIR/t1_o2.err")"
fi

"$PROTEUS_CC" -O0 "$TMPDIR/t1_restrict.c" -o "$TMPDIR/t1_o0"
"$HOST_CC" -std=c99 -O2 "$TMPDIR/t1_restrict.c" -o "$TMPDIR/t1_gcc"
r_o2=0; "$TMPDIR/t1_o2" || r_o2=$?
r_o0=0; "$TMPDIR/t1_o0" || r_o0=$?
r_gcc=0; "$TMPDIR/t1_gcc" || r_gcc=$?
if [ "$r_o2" -eq "$r_o0" ] && [ "$r_o2" -eq "$r_gcc" ] && [ "$r_o2" -eq 61 ]; then
  pass "t1_restrict runtime parity (o2=$r_o2 o0=$r_o0 gcc=$r_gcc)"
else
  fail "t1_restrict runtime parity" "o2=$r_o2 o0=$r_o0 gcc=$r_gcc expected=61"
fi

# Test 2: restrict with 2 reloads across write using __restrict__ spelling
cat > "$TMPDIR/t2_restrict_kw.c" <<'EOF'
int bar(int * __restrict__ out, const int * __restrict__ in) {
    int x = in[0];
    out[0] = x + 3;
    int y = in[0];
    out[1] = y + 5;
    return x + y;
}

int main(void) {
    int in[2] = { 10, 20 };
    int out[2] = { 0, 0 };
    return bar(out, in) + out[0] + out[1];
}
EOF

if "$PROTEUS_CC" -O2 --proof-stats "$TMPDIR/t2_restrict_kw.c" -o "$TMPDIR/t2_o2" >/dev/null 2>"$TMPDIR/t2_o2.err"; then
  if grep -qE "pco-alias=[1-9][0-9]*" "$TMPDIR/t2_o2.err"; then
    pass "t2_restrict_kw (__restrict__) emits non-zero pco-alias"
  else
    fail "t2_restrict_kw (__restrict__) emits non-zero pco-alias" "stats=$(cat "$TMPDIR/t2_o2.err")"
  fi
else
  fail "t2_restrict_kw compiles" "$(cat "$TMPDIR/t2_o2.err")"
fi
"$HOST_CC" -std=c99 -O2 "$TMPDIR/t2_restrict_kw.c" -o "$TMPDIR/t2_gcc"
r_o2=0; "$TMPDIR/t2_o2" || r_o2=$?
r_gcc=0; "$TMPDIR/t2_gcc" || r_gcc=$?
if [ "$r_o2" -eq "$r_gcc" ] && [ "$r_o2" -eq 48 ]; then
  pass "t2_restrict_kw runtime parity (o2=$r_o2 gcc=$r_gcc)"
else
  fail "t2_restrict_kw runtime parity" "o2=$r_o2 gcc=$r_gcc expected=48"
fi

# Test 3: non-restrict aliasing soundness -> pco-alias=0 and exact aliased result
cat > "$TMPDIR/t3_aliased.c" <<'EOF'
int aliased(int *dst, int *src) {
    int a = src[0];
    dst[0] = a + 7;
    int b = src[0];
    return a + b;
}

int main(void) {
    int x = 10;
    return aliased(&x, &x);
}
EOF

if "$PROTEUS_CC" -O2 --proof-stats "$TMPDIR/t3_aliased.c" -o "$TMPDIR/t3_o2" >/dev/null 2>"$TMPDIR/t3_o2.err"; then
  if grep -qE "pco-alias=0([^0-9]|$)" "$TMPDIR/t3_o2.err"; then
    pass "t3_aliased non-restrict keeps pco-alias=0"
  else
    fail "t3_aliased non-restrict keeps pco-alias=0" "stats=$(cat "$TMPDIR/t3_o2.err")"
  fi
else
  fail "t3_aliased compiles" "$(cat "$TMPDIR/t3_o2.err")"
fi
"$HOST_CC" -std=c99 -O2 "$TMPDIR/t3_aliased.c" -o "$TMPDIR/t3_gcc"
r_o2=0; "$TMPDIR/t3_o2" || r_o2=$?
r_gcc=0; "$TMPDIR/t3_gcc" || r_gcc=$?
if [ "$r_o2" -eq "$r_gcc" ] && [ "$r_o2" -eq 27 ]; then
  pass "t3_aliased runtime parity (o2=$r_o2 gcc=$r_gcc)"
else
  fail "t3_aliased runtime parity" "o2=$r_o2 gcc=$r_gcc expected=27"
fi

# Test 4: --sanitize-bounds C99 BCE PCO -> c99-bce > 0 & pco-bce > 0, and -O0 clean
cat > "$TMPDIR/t4_bce.c" <<'EOF'
int main(void) {
    int a[8];
    int sum = 0;
    for (int i = 0; i < 8; i++) {
        a[i] = i + 1;
        sum += a[i];
    }
    return sum;
}
EOF

if "$PROTEUS_CC" -O2 --sanitize-bounds --proof-stats "$TMPDIR/t4_bce.c" -o "$TMPDIR/t4_o2" >/dev/null 2>"$TMPDIR/t4_o2.err"; then
  cat "$TMPDIR/t4_o2.err"
  if grep -qE "c99-bce=[1-9][0-9]*" "$TMPDIR/t4_o2.err" && grep -qE "pco-bce=[1-9][0-9]*" "$TMPDIR/t4_o2.err"; then
    pass "t4_bce emits non-zero c99-bce and pco-bce under -O2 --sanitize-bounds"
  else
    fail "t4_bce emits non-zero c99-bce and pco-bce" "stats=$(cat "$TMPDIR/t4_o2.err")"
  fi
else
  fail "t4_bce compiles under -O2 --sanitize-bounds" "$(cat "$TMPDIR/t4_o2.err")"
fi

if "$PROTEUS_CC" -O0 --sanitize-bounds --proof-stats "$TMPDIR/t4_bce.c" -o "$TMPDIR/t4_o0" >/dev/null 2>"$TMPDIR/t4_o0.err"; then
  r_o2=0; "$TMPDIR/t4_o2" || r_o2=$?
  r_o0=0; "$TMPDIR/t4_o0" || r_o0=$?
  if [ "$r_o2" -eq 36 ] && [ "$r_o0" -eq 36 ]; then
    pass "t4_bce runtime parity under -O2 and -O0 (sum=$r_o2)"
  else
    fail "t4_bce runtime parity" "o2=$r_o2 o0=$r_o0 expected=36"
  fi
else
  fail "t4_bce compiles under -O0 --sanitize-bounds (no seal leak)" "$(cat "$TMPDIR/t4_o0.err")"
fi

# Test 5: Cross-TU static function isolation (TU1 restrict vs TU2 aliased non-restrict)
cat > "$TMPDIR/t5_tu1.c" <<'EOF'
static int helper(int * restrict dst, const int * restrict src) {
    int a = src[0];
    dst[0] = a + 1;
    return a + src[0];
}
int call_tu1(void) {
    int s = 5, d = 0;
    return helper(&d, &s) + d;
}
EOF

cat > "$TMPDIR/t5_tu2.c" <<'EOF'
int call_tu1(void);
static int helper(int *dst, int *src) {
    int a = src[0];
    dst[0] = a + 7;
    return a + src[0];
}
int main(void) {
    int x = 10;
    return call_tu1() + helper(&x, &x);
}
EOF

if "$PROTEUS_CC" -O2 --proof-stats "$TMPDIR/t5_tu1.c" "$TMPDIR/t5_tu2.c" -o "$TMPDIR/t5_bin" >/dev/null 2>"$TMPDIR/t5.err"; then
  r_t5=0; "$TMPDIR/t5_bin" || r_t5=$?
  # call_tu1() = (5 + 5) + 6 = 16; helper(&x, &x) = 10 + 17 = 27; total = 43
  if [ "$r_t5" -eq 43 ]; then
    pass "t5 cross-TU static isolation (result=$r_t5)"
  else
    fail "t5 cross-TU static isolation" "got=$r_t5 expected=43"
  fi
else
  fail "t5 cross-TU compiles" "$(cat "$TMPDIR/t5.err")"
fi

echo "===================================================================="
echo " Summary: PASS=$PASS FAIL=$FAIL"
echo "===================================================================="
[ "$FAIL" -eq 0 ]
