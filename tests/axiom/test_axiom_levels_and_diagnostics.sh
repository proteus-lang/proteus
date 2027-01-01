#!/usr/bin/env bash
set -euo pipefail

# Test Suite: Axiom Staged Levels (--axiom-level=0..3) & Unified Diagnostic CLI (#1348)
ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
PROTEUS="$ROOT_DIR/bin/proteus"
PROTEUS_CC="$ROOT_DIR/bin/proteus-cc"
TMP_DIR="$ROOT_DIR/build/tests/test_axiom_levels_and_diagnostics"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

assert_ok() {
  local name="$1"
  shift
  if "$@"; then
    echo "  [PASS] $name"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $name"
    FAIL=$((FAIL + 1))
  fi
}

echo "=== [Test Suite: Axiom Levels & Unified Diagnostic CLI (#1348)] ==="

SAMPLE_SCM="$TMP_DIR/sample.scm"
cat > "$SAMPLE_SCM" <<'EOF'
(import (scheme base))
(define (id x) x)
(display (id 42))
(newline)
EOF

SAMPLE_C="$TMP_DIR/sample.c"
cat > "$SAMPLE_C" <<'EOF'
int main(void) { return 0; }
EOF

echo "--- Group 1: bin/proteus build --axiom-level=0..3 & --proof-stats ---"
for lvl in 0 1 2 3; do
  LOG="$TMP_DIR/proteus_lvl_${lvl}.log"
  OUT="$TMP_DIR/proteus_lvl_${lvl}.elf"
  if "$PROTEUS" build --axiom-level="$lvl" --proof-stats --diagnostic-format=sexpr -o "$OUT" "$SAMPLE_SCM" >"$TMP_DIR/out.log" 2>"$LOG"; then
    assert_ok "proteus build --axiom-level=$lvl reports axiom-level=$lvl" grep -q "axiom-level=${lvl}" "$LOG"
  else
    echo "  [FAIL] proteus build --axiom-level=$lvl exited non-zero"
    cat "$LOG" || true
    FAIL=$((FAIL + 1))
  fi
done

echo "--- Group 2: bin/proteus build CWE-20 Fail-Closed Rejection ---"
for bad in 4 -1 abc; do
  LOG="$TMP_DIR/proteus_bad_${bad}.log"
  if "$PROTEUS" build --axiom-level="$bad" "$SAMPLE_SCM" >"$TMP_DIR/out.log" 2>"$LOG"; then
    echo "  [FAIL] proteus build --axiom-level=$bad unexpectedly succeeded"
    FAIL=$((FAIL + 1))
  else
    assert_ok "proteus build --axiom-level=$bad emits DRV-AXIOM-001" grep -q "DRV-AXIOM-001" "$LOG"
  fi
done

LOG="$TMP_DIR/proteus_missing_lvl.log"
if "$PROTEUS" build --axiom-level >"$TMP_DIR/out.log" 2>"$LOG"; then
  echo "  [FAIL] proteus build --axiom-level (missing arg) unexpectedly succeeded"
  FAIL=$((FAIL + 1))
else
  assert_ok "proteus build --axiom-level missing emits DRV-AXIOM-001" grep -q "DRV-AXIOM-001" "$LOG"
fi

for badfmt in invalid xml; do
  LOG="$TMP_DIR/proteus_badfmt_${badfmt}.log"
  if "$PROTEUS" build --diagnostic-format="$badfmt" "$SAMPLE_SCM" >"$TMP_DIR/out.log" 2>"$LOG"; then
    echo "  [FAIL] proteus build --diagnostic-format=$badfmt unexpectedly succeeded"
    FAIL=$((FAIL + 1))
  else
    assert_ok "proteus build --diagnostic-format=$badfmt emits DRV-DIAG-001" grep -q "DRV-DIAG-001" "$LOG"
  fi
done

echo "--- Group 3: bin/proteus verify --model-boundary ---"
MB_OUT="$TMP_DIR/model_boundary.log"
if "$PROTEUS" verify --model-boundary >"$MB_OUT" 2>&1; then
  assert_ok "proteus verify --model-boundary prints out-of-scope-trusted-boundary" grep -q "out-of-scope-trusted-boundary" "$MB_OUT"
else
  echo "  [FAIL] proteus verify --model-boundary exited non-zero"
  FAIL=$((FAIL + 1))
fi

echo "--- Group 4: bin/proteus-cc --axiom-level=0..3 & CWE-20 Rejection ---"
for lvl in 0 1 2 3; do
  LOG="$TMP_DIR/cc_lvl_${lvl}.log"
  OUT="$TMP_DIR/cc_lvl_${lvl}.elf"
  if "$PROTEUS_CC" --axiom-level="$lvl" --proof-stats --diagnostic-format=sexpr -o "$OUT" "$SAMPLE_C" >"$TMP_DIR/out.log" 2>"$LOG"; then
    assert_ok "proteus-cc --axiom-level=$lvl reports axiom-level=$lvl" grep -q "axiom-level=${lvl}" "$LOG"
  else
    echo "  [FAIL] proteus-cc --axiom-level=$lvl exited non-zero"
    cat "$LOG" || true
    FAIL=$((FAIL + 1))
  fi
done

LOG="$TMP_DIR/cc_bad_lvl.log"
if "$PROTEUS_CC" --axiom-level=9 "$SAMPLE_C" >"$TMP_DIR/out.log" 2>"$LOG"; then
  echo "  [FAIL] proteus-cc --axiom-level=9 unexpectedly succeeded"
  FAIL=$((FAIL + 1))
else
  assert_ok "proteus-cc --axiom-level=9 emits DRV-AXIOM-001" grep -q "DRV-AXIOM-001" "$LOG"
fi

LOG="$TMP_DIR/cc_bad_fmt.log"
if "$PROTEUS_CC" --diagnostic-format=xml "$SAMPLE_C" >"$TMP_DIR/out.log" 2>"$LOG"; then
  echo "  [FAIL] proteus-cc --diagnostic-format=xml unexpectedly succeeded"
  FAIL=$((FAIL + 1))
else
  assert_ok "proteus-cc --diagnostic-format=xml emits DRV-DIAG-001" grep -q "DRV-DIAG-001" "$LOG"
fi

echo "=== Summary: $PASS passed, $FAIL failed ==="
if [ "$FAIL" -ne 0 ]; then
  exit 1
fi
