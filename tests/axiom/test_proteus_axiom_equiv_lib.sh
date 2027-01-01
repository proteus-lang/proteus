#!/usr/bin/env bash
set -euo pipefail

# Test Suite: (proteus axiom equiv) Multi-Mode R7RS Library E2E (#1356)
ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
PROTEUS="$ROOT_DIR/bin/proteus"
PROTEUS_VM="$ROOT_DIR/bin/proteus-vm"
TEST_SCM="$ROOT_DIR/tests/axiom/test_proteus_axiom_equiv_lib.scm"
SLD_FILE="$ROOT_DIR/lib/proteus/axiom/equiv.sld"
TMP_DIR="$ROOT_DIR/build/tests/test_proteus_axiom_equiv_lib"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

run_check() {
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

echo "=== [Test Suite: (proteus axiom equiv) 4-Mode E2E (#1356)] ==="

echo "--- Group 1: Static Capability Isolation Check (CWE-807 / CWE-269) ---"
if grep -qE "^\s*(\*proof-seal-cap\*|proof-make-seal|axiom-equiv-seal!)\s*$" "$SLD_FILE"; then
  echo "  [FAIL] equiv.sld exports forbidden TCB capability symbol!"
  FAIL=$((FAIL + 1))
else
  echo "  [PASS] equiv.sld does not export *proof-seal-cap* / proof-make-seal / axiom-equiv-seal!"
  PASS=$((PASS + 1))
fi

echo "--- Group 2: Runtime 5-Mode Import & Execution ---"
run_check "mode 1: bin/proteus --no-jit (interpreter)" \
  env PROTEUS_LIB_PATH="$ROOT_DIR/lib" "$PROTEUS" --no-jit "$TEST_SCM"

run_check "mode 2: bin/proteus-vm (VM)" \
  env PROTEUS_LIB_PATH="$ROOT_DIR/lib" "$PROTEUS_VM" "$TEST_SCM"

run_check "mode 3: bin/proteus --mode=cng (CNG JIT)" \
  env PROTEUS_LIB_PATH="$ROOT_DIR/lib" "$PROTEUS" --mode=cng "$TEST_SCM"

run_check "mode 4: bin/proteus (tiered JIT)" \
  env PROTEUS_LIB_PATH="$ROOT_DIR/lib" "$PROTEUS" "$TEST_SCM"

AOT_BIN="$TMP_DIR/test_aot"
run_check "mode 5a: bin/proteus build (AOT ELF compile)" \
  env PROTEUS_LIB_PATH="$ROOT_DIR/lib" "$PROTEUS" build -o "$AOT_BIN" "$TEST_SCM"
if [ -x "$AOT_BIN" ]; then
  run_check "mode 5b: AOT ELF execute" "$AOT_BIN"
else
  echo "  [FAIL] AOT ELF binary missing"
  FAIL=$((FAIL + 1))
fi

echo "--- Group 3: Runtime Forbidden Capability Unbound Check ---"
CAP_SCM="$TMP_DIR/cap_leak.scm"
cat > "$CAP_SCM" <<'EOF'
(import (scheme base) (proteus axiom equiv))
(display *proof-seal-cap*)
EOF
if PROTEUS_LIB_PATH="$ROOT_DIR/lib" "$PROTEUS_VM" "$CAP_SCM" >"$TMP_DIR/cap.out" 2>"$TMP_DIR/cap.err"; then
  echo "  [FAIL] *proof-seal-cap* unexpectedly accessible!"
  FAIL=$((FAIL + 1))
else
  echo "  [PASS] *proof-seal-cap* inaccessible at runtime (CWE-807/269)"
  PASS=$((PASS + 1))
fi

echo "=== Summary: $PASS passed, $FAIL failed ==="
if [ "$FAIL" -ne 0 ]; then
  exit 1
fi
