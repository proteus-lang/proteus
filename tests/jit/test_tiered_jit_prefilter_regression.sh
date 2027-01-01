#!/usr/bin/env bash
set -euo pipefail

# Regression Test Suite: Tier-1 JIT host-gc r12 heap-pointer rewind (#1442)
ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
PROTEUS="$ROOT_DIR/bin/proteus"
TMP_DIR="$ROOT_DIR/build/tests/test_tiered_jit_prefilter_regression"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

check_eq() {
  local name="$1"
  local actual="$2"
  local expected="$3"
  if [ "$actual" = "$expected" ]; then
    echo "  [PASS] $name"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $name: expected='$expected' actual='$actual'"
    FAIL=$((FAIL + 1))
  fi
}

echo "=== [Test Suite: Tier-1 JIT Prefilter & r12 Rewind Regression (#1442)] ==="

echo "--- Group 1: Default Tiered JIT num-vectors=16,32 ---"
for n in 16 32; do
  OUT="$(PROTEUS_LIB_PATH="$ROOT_DIR/lib" "$PROTEUS" -e "(import (scheme base) (scheme write) (proteus axiom equiv)) (display (axiom-vm-prefilter (quote ((%add %ret %arg0 0))) (quote ((%mov %ret %arg0))) (quote ()) (quote (%ret)) 42 $n)) (newline)" 2>&1 || echo "CRASHED")"
  check_eq "default tiered JIT n=$n" "$OUT" "(prefilter-pass $n 42)"
done

echo "--- Group 2: --tier1-threshold sweep (1, 5, 20, 32, 37) on n=16 ---"
for th in 1 5 20 32 37; do
  OUT="$(PROTEUS_LIB_PATH="$ROOT_DIR/lib" "$PROTEUS" --tier1-threshold="$th" -e '(import (scheme base) (scheme write) (proteus axiom equiv)) (display (axiom-vm-prefilter (quote ((%add %ret %arg0 0))) (quote ((%mov %ret %arg0))) (quote ()) (quote (%ret)) 42 16)) (newline)' 2>&1 || echo "CRASHED")"
  check_eq "tiered JIT th=$th n=16" "$OUT" "(prefilter-pass 16 42)"
done

echo "--- Group 3: PRNG/Bignum Heap-Rewind Parity vs --no-jit (50 vectors) ---"
GEN_SCM="$TMP_DIR/gen_vectors.scm"
{
  echo '(import (scheme base) (scheme write) (scheme cxr))'
  cat "$ROOT_DIR/lib/proteus/axiom/equiv_compat.scm"
  cat "$ROOT_DIR/src/axiom/equiv/obs_spec.scm"
  cat "$ROOT_DIR/src/axiom/equiv/prefilter.scm"
  echo '(write (axiom-vm-generate-vectors (quote ()) (quote (%arg0)) 42 50)) (newline)'
} > "$GEN_SCM"

REF_OUT="$("$PROTEUS" --no-jit "$GEN_SCM" 2>&1 || echo "CRASHED")"
for th in 1 32 38; do
  CUR_OUT="$("$PROTEUS" --tier1-threshold="$th" "$GEN_SCM" 2>&1 || echo "CRASHED")"
  check_eq "generate-vectors 50 parity th=$th == --no-jit" "$CUR_OUT" "$REF_OUT"
done

echo "=== Summary: $PASS passed, $FAIL failed ==="
if [ "$FAIL" -ne 0 ]; then
  exit 1
fi
