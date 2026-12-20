#!/bin/sh
# =======================================================================
# E2E Test Suite: examples/dsl/mini_rules/ & Unified proteus CLI (#1135)
# Verifies:
#   1. Now interpreter execution (proteus run) exit codes
#   2. Direct Cogen 1st Futamura specialization (Tower Collapse check)
#   3. AOT Zero-libc ELF build (proteus build) & parity with Now stage
#   4. Additional rule with unary !, logical ||, and constant folding
#   5. Invalid/missing integer argument rejection (exit 64)
#   6. Unified subcommands & 100% backward compatibility
# =======================================================================
set -eu

PROTEUS="${PROTEUS_BIN:-./bin/proteus}"
RESIDUAL="build/mini_rules_compiled.scm"
ELF_BIN="build/mini_rules_bin"
ALT_RULE="build/mini_rules_alt.rules"
ALT_RESIDUAL="build/mini_rules_alt_compiled.scm"
ALT_ELF="build/mini_rules_alt_bin"
DIRECT_ELF="build/mini_rules_direct_bin"
C_EXPORT="build/mini_rules_export.c"

cleanup() {
  rm -f "$RESIDUAL" "$ELF_BIN" "$ALT_RULE" "$ALT_RESIDUAL" "$ALT_ELF" "$DIRECT_ELF" "$C_EXPORT"
}
trap cleanup EXIT

run_expect_rc() {
  expected="$1"
  label="$2"
  shift 2
  set +e
  "$@" >/dev/null 2>&1
  actual="$?"
  set -e
  if [ "$actual" -ne "$expected" ]; then
    echo "FAIL [$label]: expected exit=$expected, got exit=$actual" >&2
    exit 1
  fi
  echo "  [PASS] $label -> exit=$actual"
}

echo "=== [1/6] Now Interpreter Execution (proteus run) ==="
run_expect_rc 0 "Now ALLOW (200 50 443 1)" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules -- 200 50 443 1
run_expect_rc 1 "Now DROP (200 50 22 1)" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules -- 200 50 22 1
run_expect_rc 2 "Now ALERT (503 250 443 1)" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules -- 503 250 443 1
run_expect_rc 2 "Now boundary ALERT (500 201 80 0)" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules -- 500 201 80 0
run_expect_rc 0 "Now boundary ALLOW (500 200 80 0)" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules -- 500 200 80 0
run_expect_rc 0 "Now boundary internal SSH (200 50 22 0)" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules -- 200 50 22 0
run_expect_rc 64 "Now invalid int arg rejected (abc)" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules -- abc 50 443 1
run_expect_rc 64 "Now missing arg rejected" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules -- 200 50

echo "=== [2/6] Direct Cogen 1st Futamura & Tower Collapse Check ==="
"$PROTEUS" cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  -o "$RESIDUAL"
test -s "$RESIDUAL" || { echo "FAIL: residual file missing or empty" >&2; exit 1; }
if grep -qE "eval-mini-rules|eval-dispatch|assq|make-stage-now|stage-residual-code" "$RESIDUAL"; then
  echo "FAIL: Tower Collapse check failed — interpreter dispatch found in $RESIDUAL" >&2
  cat "$RESIDUAL" >&2
  exit 1
fi
echo "  [PASS] Tower Collapse verified (0 interpreter dispatch symbols)"

echo "=== [3/6] Zero-libc AOT ELF Build & Parity Check (proteus build) ==="
"$PROTEUS" build "$RESIDUAL" -o "$ELF_BIN"
test -x "$ELF_BIN" || { echo "FAIL: $ELF_BIN not executable" >&2; exit 1; }
run_expect_rc 0  "ELF ALLOW (200 50 443 1)"             "./$ELF_BIN" 200 50 443 1
run_expect_rc 1  "ELF DROP (200 50 22 1)"               "./$ELF_BIN" 200 50 22 1
run_expect_rc 2  "ELF ALERT (503 250 443 1)"            "./$ELF_BIN" 503 250 443 1
run_expect_rc 2  "ELF boundary ALERT (500 201 80 0)"    "./$ELF_BIN" 500 201 80 0
run_expect_rc 0  "ELF boundary ALLOW (500 200 80 0)"    "./$ELF_BIN" 500 200 80 0
run_expect_rc 0  "ELF boundary internal SSH (200 50 22 0)" "./$ELF_BIN" 200 50 22 0
run_expect_rc 64 "ELF invalid int arg rejected (abc)"   "./$ELF_BIN" abc 50 443 1
run_expect_rc 64 "ELF missing arg rejected"             "./$ELF_BIN" 200 50
run_expect_rc 64 "ELF extra arg rejected"               "./$ELF_BIN" 200 50 443 1 9

echo "=== [4/6] Direct Cogen Single-Step ELF & ! / || / Constant Folding ==="
printf '(!is_external || port == 443 || (1 == 2)) ? 0 : 1\n' > "$ALT_RULE"
"$PROTEUS" cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input "$ALT_RULE" \
  -o "$ALT_RESIDUAL"
if grep -q "= 1 2" "$ALT_RESIDUAL"; then
  echo "FAIL: constant folding did not fold (1 == 2) in $ALT_RESIDUAL" >&2
  cat "$ALT_RESIDUAL" >&2
  exit 1
fi
echo "  [PASS] Constant folding eliminated (1 == 2)"
"$PROTEUS" build "$ALT_RESIDUAL" -o "$ALT_ELF"
run_expect_rc 0 "Alt Now internal (0 80)" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg --input "$ALT_RULE" -- 0 80
run_expect_rc 0 "Alt ELF internal (0 80)" "./$ALT_ELF" 0 80
run_expect_rc 0 "Alt Now external HTTPS (1 443)" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg --input "$ALT_RULE" -- 1 443
run_expect_rc 0 "Alt ELF external HTTPS (1 443)" "./$ALT_ELF" 1 443
run_expect_rc 1 "Alt Now external HTTP (1 80)" \
  "$PROTEUS" run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg --input "$ALT_RULE" -- 1 80
run_expect_rc 1 "Alt ELF external HTTP (1 80)" "./$ALT_ELF" 1 80

# Direct ELF output from proteus cogen without intermediate .scm
"$PROTEUS" cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  -o "$DIRECT_ELF"
run_expect_rc 2 "Direct cogen ELF ALERT (503 250 443 1)" "./$DIRECT_ELF" 503 250 443 1

echo "=== [5/6] Unified Subcommands (verify / cc / export) ==="
"$PROTEUS" verify --model-boundary >/dev/null
echo "  [PASS] proteus verify --model-boundary"
echo 'int main(void) { return 0; }' > build/mini_rules_tiny.c
"$PROTEUS" cc -E build/mini_rules_tiny.c >/dev/null
rm -f build/mini_rules_tiny.c
echo "  [PASS] proteus cc -E"
echo '(+ 20 22)' > build/mini_rules_tiny_export.scm
"$PROTEUS" export build/mini_rules_tiny_export.scm -o "$C_EXPORT"
rm -f build/mini_rules_tiny_export.scm
test -s "$C_EXPORT" || { echo "FAIL: proteus export produced empty file" >&2; exit 1; }
echo "  [PASS] proteus export -> C99"

echo "=== [6/6] Backward Compatibility (proteus / proteus-cng / proteus-vm / proteus-cogen) ==="
for cmd in "./bin/proteus" "./bin/proteus-cng" "./bin/proteus-vm"; do
  out="$($cmd -e '(display 42)')"
  if [ "$out" != "42" ]; then
    echo "FAIL: backward compat $cmd -> '$out' (expected 42)" >&2
    exit 1
  fi
  echo "  [PASS] $cmd -e '(display 42)' -> 42"
done
./bin/proteus-cogen --help >/dev/null
echo "  [PASS] ./bin/proteus-cogen --help"
./bin/proteus --help | grep -q "Subcommands:"
echo "  [PASS] ./bin/proteus --help lists Subcommands"

echo "PASS: test_mini_rules_e2e (all 6 groups verified)"
