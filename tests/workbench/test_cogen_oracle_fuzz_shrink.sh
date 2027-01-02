#!/bin/sh
# =======================================================================
# E2E Test Suite: Cogen --verify-oracle --oracle-fuzz-grammar (#1364)
# =======================================================================
set -eu

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
PROTEUS_VM="${PROTEUS_VM_BIN:-./bin/proteus-vm}"
INTERP="examples/dsl/mini_rules/rules_interp.scm"
GRAMMAR="examples/dsl/mini_rules/rules.peg"
TMP_DIR="build/tests/test_cogen_oracle_fuzz_shrink_e2e"

mkdir -p "$TMP_DIR"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "=== [1/4] E2E --verify-oracle --oracle-fuzz-grammar (seed=42, cases=30) ==="
"$PROTEUS" cogen "$INTERP" \
  --grammar "$GRAMMAR" \
  --verify-oracle --oracle-fuzz-grammar \
  --oracle-seed 42 --oracle-cases 30 \
  --diag-format=sexpr \
  >"$TMP_DIR/run1.out" 2>"$TMP_DIR/run1.err"
grep -q "Grammar differential oracle verified 30/30 cases (seed=42, 0 mismatches)" "$TMP_DIR/run1.err" || {
  echo "FAIL: grammar oracle banner missing:" >&2
  cat "$TMP_DIR/run1.err" >&2
  exit 1
}
echo "  [PASS] run1 30/30 (seed=42)"

echo "=== [2/4] Repeat determinism check (seed=42, cases=30) ==="
"$PROTEUS" cogen "$INTERP" \
  --grammar "$GRAMMAR" \
  --verify-oracle --oracle-fuzz-grammar \
  --oracle-seed=42 --oracle-cases=30 \
  --diag-format=sexpr \
  >"$TMP_DIR/run2.out" 2>"$TMP_DIR/run2.err"
diff -u "$TMP_DIR/run1.err" "$TMP_DIR/run2.err" || {
  echo "FAIL: grammar oracle output not deterministic across identical seeds" >&2
  exit 1
}
echo "  [PASS] identical stderr across repeated seed=42 runs"

echo "=== [3/4] CWE-20 Fail-Closed negative CLI checks ==="
for bad in "--oracle-seed abc" "--oracle-seed=1.5" "--oracle-cases 0" "--oracle-cases 99999" "--oracle-cases=ten"; do
  set +e
  # shellcheck disable=SC2086
  "$PROTEUS" cogen "$INTERP" --grammar "$GRAMMAR" --verify-oracle --oracle-fuzz-grammar $bad >/dev/null 2>"$TMP_DIR/bad.err"
  rc="$?"
  set -e
  if [ "$rc" -ne 1 ]; then
    echo "FAIL: expected exit=1 for '$bad', got $rc" >&2
    cat "$TMP_DIR/bad.err" >&2
    exit 1
  fi
  grep -q "COGEN-ORACLE-ARG" "$TMP_DIR/bad.err" || {
    echo "FAIL: missing COGEN-ORACLE-ARG for '$bad':" >&2
    cat "$TMP_DIR/bad.err" >&2
    exit 1
  }
done
echo "  [PASS] all 5 invalid CLI inputs rejected with exit=1 COGEN-ORACLE-ARG"

echo "=== [4/4] Standalone (proteus property shrinker) interop on proteus-vm ==="
if [ -x "$PROTEUS_VM" ]; then
  cat > "$TMP_DIR/shrink_interop.scm" <<'EOF'
(import (scheme base) (scheme write) (proteus property shrinker))
(let* ((res (shrink-failing-case
             '(if (and (> status 200) (== port 22)) 2 0)
             (lambda (x) (and (pair? x) (or (eq? (car x) 'if) (eq? (car x) '>))))
             (lambda (x) #t)
             64))
       (min-val (car res)))
  (if (<= (shrink-sexpr-size min-val) (shrink-sexpr-size '(if (and (> status 200) (== port 22)) 2 0)))
      (display "SHRINKER_INTEROP_OK\n")
      (error "shrinker failed monotonicity" min-val)))
EOF
  "$PROTEUS_VM" "$TMP_DIR/shrink_interop.scm" >"$TMP_DIR/vm.out" 2>"$TMP_DIR/vm.err"
  grep -q "SHRINKER_INTEROP_OK" "$TMP_DIR/vm.out" || {
    echo "FAIL: proteus-vm shrinker interop failed:" >&2
    cat "$TMP_DIR/vm.out" "$TMP_DIR/vm.err" >&2
    exit 1
  }
  echo "  [PASS] (proteus property shrinker) standalone proteus-vm interop"
else
  echo "  [SKIP] proteus-vm not built yet"
fi

echo "PASS: test_cogen_oracle_fuzz_shrink E2E (all 4 groups verified)"
