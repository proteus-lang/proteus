#!/bin/sh
# =======================================================================
# E2E Test Suite: Cogen --verify-oracle, verify superopt & AI Kit (#1137)
# =======================================================================
set -eu

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
ORACLE_BIN="build/oracle_mini_rules_bin"
ORACLE_SCM="build/oracle_mini_rules.scm"
VALID_BUNDLE="build/test_1137_e2e_valid.sexpr"
BAD_BUNDLE="build/test_1137_e2e_bad.sexpr"
OUT_LOG="build/test_1137_e2e.log"

cleanup() {
  rm -f "$ORACLE_BIN" "$ORACLE_SCM" "$VALID_BUNDLE" "$BAD_BUNDLE" "$OUT_LOG"
}
trap cleanup EXIT

echo "=== [1/4] Cogen --verify-oracle (ELF64, 40 deterministic+PRNG cases) ==="
"$PROTEUS" cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  --verify-oracle --fuzz-cases 40 \
  --diag-format=sexpr \
  -o "$ORACLE_BIN" 2>"$OUT_LOG"
grep -q "Differential oracle verified 40/40 cases (0 mismatches)" "$OUT_LOG" || {
  echo "FAIL: oracle verification banner missing:" >&2
  cat "$OUT_LOG" >&2
  exit 1
}
echo "  [PASS] ELF64 --verify-oracle 40/40"

echo "=== [2/4] Cogen --verify-oracle (Residual .scm, 30 cases) ==="
"$PROTEUS" cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  --verify-oracle --fuzz-cases 30 \
  --diag-format=sexpr \
  -o "$ORACLE_SCM" 2>"$OUT_LOG"
grep -q "Differential oracle verified 30/30 cases (0 mismatches)" "$OUT_LOG" || {
  echo "FAIL: .scm oracle verification banner missing:" >&2
  cat "$OUT_LOG" >&2
  exit 1
}
echo "  [PASS] Residual .scm --verify-oracle 30/30"

echo "=== [3/4] proteus verify superopt (exit 0 valid / exit 2 invalid + sexpr) ==="
cat > "$VALID_BUNDLE" <<'EOF'
(equiv-bundle
  (:fn add0_e2e)
  (:orig ((%add %ret %arg0 0)))
  (:opt ((%mov %ret %arg0)))
  (:obs-regs (%ret)))
EOF
cat > "$BAD_BUNDLE" <<'EOF'
(equiv-bundle
  (:fn bad_e2e)
  (:orig ((%add %ret %arg0 1)))
  (:opt ((%add %ret %arg0 2)))
  (:obs-regs (%ret)))
EOF

"$PROTEUS" verify superopt "$VALID_BUNDLE" --diag-format=sexpr >/dev/null 2>"$OUT_LOG"
echo "  [PASS] verify superopt valid bundle -> exit=0"

set +e
"$PROTEUS" verify superopt "$BAD_BUNDLE" --diag-format=sexpr >/dev/null 2>"$OUT_LOG"
bad_rc="$?"
set -e
if [ "$bad_rc" -ne 2 ]; then
  echo "FAIL: expected exit=2 for invalid bundle, got $bad_rc" >&2
  cat "$OUT_LOG" >&2
  exit 1
fi
grep -q "(diagnostic" "$OUT_LOG" && grep -q "(phase " "$OUT_LOG" && grep -q "(counterexample " "$OUT_LOG" || {
  echo "FAIL: missing structured sexpr fields in verify superopt output:" >&2
  cat "$OUT_LOG" >&2
  exit 1
}
echo "  [PASS] verify superopt invalid bundle -> exit=2 with (phase ...) & (counterexample ...)"

echo "=== [4/4] Root CLAUDE.md & docs/AI_AGENT_GUIDE.md Checks ==="
test -s CLAUDE.md || { echo "FAIL: CLAUDE.md missing" >&2; exit 1; }
test -s docs/AI_AGENT_GUIDE.md || { echo "FAIL: docs/AI_AGENT_GUIDE.md missing" >&2; exit 1; }
if grep -nE "/root/|/workspace/|file:///" CLAUDE.md docs/AI_AGENT_GUIDE.md; then
  echo "FAIL: absolute path detected in CLAUDE.md or docs/AI_AGENT_GUIDE.md" >&2
  exit 1
fi
echo "  [PASS] CLAUDE.md & docs/AI_AGENT_GUIDE.md present with relative links only"

echo "PASS: test_cogen_verify_oracle (all 4 groups verified)"
