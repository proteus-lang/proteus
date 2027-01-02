#!/usr/bin/env bash
# =======================================================================
# E2E Test Suite: Direct Cogen Real PEG Embedding & LIR-LOOP / LIR-MEM (#1455)
# Isolated under build/tests/test_cogen_peg_loop_mem/ (#1314)
# Verifies:
#   1. Real emitted PEG parser (cg-peg-program / peg-ds:parse-result) in minic_c
#   2. Bounded while loop + CWE-400 fuel trap across elf, eval, c
#   3. Fixed array read/write + CWE-125/787 bounds trap + oversized alloc across elf, eval, c
#   4. #1368 AXIOM-SEC-003 rejection on :secret loop condition and array index/store
#   5. CWE-94 malicious grammar identifier rejection
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PROTEUS_COGEN="${PROTEUS_COGEN_BIN:-./bin/proteus-cogen}"
WORK="build/tests/test_cogen_peg_loop_mem"
FIXTURES="tests/fixtures/cogen_minic"
INTERP="$FIXTURES/minic_interp.scm"
GRAMMAR="$FIXTURES/minic.peg"

rm -rf "$WORK"
mkdir -p "$WORK"

expect_fail_code() {
  local label="$1"
  local exp_code="$2"
  shift 2
  set +e
  "$@" >"$WORK/fail.out" 2>"$WORK/fail.err"
  local rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then
    echo "FAIL: '$label' unexpectedly succeeded (expected $exp_code)" >&2
    exit 1
  fi
  if ! grep -qF "$exp_code" "$WORK/fail.err"; then
    echo "FAIL: '$label' missing '$exp_code' in stderr (rc=$rc): $(cat "$WORK/fail.err")" >&2
    exit 1
  fi
  echo "  [PASS] $label (rc=$rc, $exp_code)"
}

echo "=== [1/5] Synthesize minic_c and verify real embedded PEG parser ==="
"$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$GRAMMAR" --embed-peg-parser --emit-scheme-only -o "$WORK/minic_c.scm" >/dev/null
grep -q "(define (cg-peg-program " "$WORK/minic_c.scm"
grep -q "peg-ds:parse-result" "$WORK/minic_c.scm"
grep -q "%cg-peg-cst->lir" "$WORK/minic_c.scm"
"$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$GRAMMAR" --embed-peg-parser -o "$WORK/minic_c" >/dev/null
readelf -h "$WORK/minic_c" | grep -q "ELF64"
echo "  [PASS] Real PEG parser embedded in minic_c"

echo "=== [2/5] Bounded while loop + CWE-400 fuel trap (elf, eval, c) ==="
cat > "$WORK/loop_dyn.mc" <<'EOF'
fn main(n) {
  int i = 0;
  int acc = 0;
  while (i < n) {
    acc = acc + i;
    i = i + 1;
  }
  return acc;
}
EOF
cat > "$WORK/loop_const.mc" <<'EOF'
fn main() {
  int i = 0;
  int acc = 0;
  while (i < 10) {
    acc = acc + i;
    i = i + 1;
  }
  return acc;
}
EOF
cat > "$WORK/loop_inf.mc" <<'EOF'
fn main() {
  int i = 0;
  while (1) {
    i = i + 1;
  }
  return i;
}
EOF

"$WORK/minic_c" "$WORK/loop_dyn.mc" --target=elf -o "$WORK/loop_dyn.elf" >/dev/null
test "$("$WORK/loop_dyn.elf" 10)" = "45"
test "$("$WORK/loop_dyn.elf" 5)" = "10"
test "$("$WORK/minic_c" "$WORK/loop_const.mc" --target=eval)" = "45"
"$WORK/minic_c" "$WORK/loop_inf.mc" --target=elf -o "$WORK/loop_inf.elf" >/dev/null
expect_fail_code "while infinite loop (elf)"  "COGEN-FUEL-EXCEEDED" "$WORK/loop_inf.elf"
expect_fail_code "while infinite loop (eval)" "COGEN-FUEL-EXCEEDED" "$WORK/minic_c" "$WORK/loop_inf.mc" --target=eval
if command -v cc >/dev/null 2>&1; then
  "$WORK/minic_c" "$WORK/loop_dyn.mc" --target=c -o "$WORK/loop_dyn.c" >/dev/null
  cc -O2 -Wall -Werror "$WORK/loop_dyn.c" -o "$WORK/loop_dyn_c.bin"
  test "$("$WORK/loop_dyn_c.bin" 10)" = "45"
  "$WORK/minic_c" "$WORK/loop_inf.mc" --target=c -o "$WORK/loop_inf.c" >/dev/null
  cc -O2 -Wall -Werror "$WORK/loop_inf.c" -o "$WORK/loop_inf_c.bin"
  expect_fail_code "while infinite loop (c)" "COGEN-FUEL-EXCEEDED" "$WORK/loop_inf_c.bin"
fi
echo "  [PASS] Bounded loop & CWE-400 fuel trap verified across targets"

echo "=== [3/5] Fixed array read/write + CWE-125/787 bounds trap (elf, eval, c) ==="
cat > "$WORK/arr_dyn.mc" <<'EOF'
fn main(idx) {
  int w[4] = { 10, 20, 30, 40 };
  w[1] = 25;
  return w[idx];
}
EOF
cat > "$WORK/arr_const.mc" <<'EOF'
fn main() {
  int w[4] = { 10, 20, 30, 40 };
  w[2] = 99;
  return w[2] + w[0];
}
EOF
cat > "$WORK/arr_oob_read.mc" <<'EOF'
fn main() {
  int w[4] = { 1, 2, 3, 4 };
  return w[4];
}
EOF
cat > "$WORK/arr_oob_write.mc" <<'EOF'
fn main() {
  int w[4] = { 1, 2, 3, 4 };
  w[5] = 99;
  return w[0];
}
EOF
cat > "$WORK/arr_huge.mc" <<'EOF'
fn main() {
  int huge[99999] = { 0 };
  return huge[0];
}
EOF

"$WORK/minic_c" "$WORK/arr_dyn.mc" --target=elf -o "$WORK/arr_dyn.elf" >/dev/null
test "$("$WORK/arr_dyn.elf" 0)" = "10"
test "$("$WORK/arr_dyn.elf" 1)" = "25"
test "$("$WORK/arr_dyn.elf" 3)" = "40"
expect_fail_code "array OOB read idx=4 (elf)"  "COGEN-BOUNDS-ERROR" "$WORK/arr_dyn.elf" 4
expect_fail_code "array OOB read idx=-1 (elf)" "COGEN-BOUNDS-ERROR" "$WORK/arr_dyn.elf" -1
test "$("$WORK/minic_c" "$WORK/arr_const.mc" --target=eval)" = "109"
expect_fail_code "array OOB read (eval)"       "COGEN-BOUNDS-ERROR" "$WORK/minic_c" "$WORK/arr_oob_read.mc" --target=eval
expect_fail_code "array OOB write (eval)"      "COGEN-BOUNDS-ERROR" "$WORK/minic_c" "$WORK/arr_oob_write.mc" --target=eval
expect_fail_code "array oversized alloc (elf)" "COGEN-BOUNDS-ERROR" "$WORK/minic_c" "$WORK/arr_huge.mc" --target=elf -o "$WORK/arr_huge.elf"
"$WORK/minic_c" "$WORK/arr_oob_write.mc" --target=elf -o "$WORK/arr_oob_write.elf" >/dev/null
expect_fail_code "array OOB write (elf)"       "COGEN-BOUNDS-ERROR" "$WORK/arr_oob_write.elf"
if command -v cc >/dev/null 2>&1; then
  "$WORK/minic_c" "$WORK/arr_dyn.mc" --target=c -o "$WORK/arr_dyn.c" >/dev/null
  cc -O2 -Wall -Werror "$WORK/arr_dyn.c" -o "$WORK/arr_dyn_c.bin"
  test "$("$WORK/arr_dyn_c.bin" 1)" = "25"
  expect_fail_code "array OOB read idx=4 (c)"  "COGEN-BOUNDS-ERROR" "$WORK/arr_dyn_c.bin" 4
  expect_fail_code "array OOB read idx=-1 (c)" "COGEN-BOUNDS-ERROR" "$WORK/arr_dyn_c.bin" -1
  "$WORK/minic_c" "$WORK/arr_oob_write.mc" --target=c -o "$WORK/arr_oob_write.c" >/dev/null
  cc -O2 -Wall -Werror "$WORK/arr_oob_write.c" -o "$WORK/arr_oob_write_c.bin"
  expect_fail_code "array OOB write (c)"       "COGEN-BOUNDS-ERROR" "$WORK/arr_oob_write_c.bin"
fi
echo "  [PASS] Fixed array read/write & CWE-125/787 bounds traps verified across targets"

echo "=== [4/5] Constant-time #1368 AXIOM-SEC-003 rejection on secret loop/index ==="
cat > "$WORK/sec_interp.scm" <<'EOF'
(define-dsl-policy minic-ct-policy
  (:secret-fields k)
  (:require-const-time #t)
  (:max-fuel 500))
(define (eval-minic-sec x) x)
EOF
"$PROTEUS_COGEN" --interpreter "$WORK/sec_interp.scm" --grammar "$GRAMMAR" --embed-peg-parser -o "$WORK/sec_minic_c" >/dev/null
cat > "$WORK/sec_loop.mc" <<'EOF'
fn main(k) {
  int i = 0;
  while (i < k) {
    i = i + 1;
  }
  return i;
}
EOF
cat > "$WORK/sec_idx.mc" <<'EOF'
fn main(k) {
  int w[4] = { 1, 2, 3, 4 };
  return w[k];
}
EOF
cat > "$WORK/sec_store.mc" <<'EOF'
fn main(k) {
  int w[4] = { 1, 2, 3, 4 };
  w[k] = 7;
  return w[0];
}
EOF
expect_fail_code "secret loop cond (AXIOM-SEC-003)"   "AXIOM-SEC-003" "$WORK/sec_minic_c" "$WORK/sec_loop.mc" --target=elf -o "$WORK/sec_loop.elf"
expect_fail_code "secret array read (AXIOM-SEC-003)"  "AXIOM-SEC-003" "$WORK/sec_minic_c" "$WORK/sec_idx.mc" --target=elf -o "$WORK/sec_idx.elf"
expect_fail_code "secret array store (AXIOM-SEC-003)" "AXIOM-SEC-003" "$WORK/sec_minic_c" "$WORK/sec_store.mc" --target=elf -o "$WORK/sec_store.elf"

echo "=== [5/5] CWE-94 malicious grammar rejection ==="
cat > "$WORK/evil.peg" <<'EOF'
bad(exit) = "x"
EOF
set +e
"$PROTEUS_COGEN" --interpreter "$INTERP" --grammar "$WORK/evil.peg" --embed-peg-parser -o "$WORK/evil_c" >"$WORK/evil.out" 2>"$WORK/evil.err"
evil_rc=$?
set -e
if [ "$evil_rc" -eq 0 ]; then
  echo "FAIL: malicious grammar evil.peg was accepted (CWE-94)" >&2
  exit 1
fi
echo "  [PASS] Malicious grammar rejected (rc=$evil_rc, CWE-94)"

echo "[PASS] test_cogen_peg_loop_mem (Real PEG + LIR-LOOP/MEM + CWE-400/125/787/94/AXIOM-SEC-003 verified)"
