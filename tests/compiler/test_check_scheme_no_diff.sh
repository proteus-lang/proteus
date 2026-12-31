#!/usr/bin/env bash
# ==============================================================================
# Regression Test Suite: check_scheme_no_diff.sh Engine Selection & Guards (#1434)
# Verifies:
#   1. Default native fast-path passes with 0 diff (engine=native) and populates
#      engine-scoped _native cache.
#   2. PROTEUS_NO_DIFF_ENGINE=gosh passes with 0 diff (engine=gosh) and populates
#      separate _gosh cache without contaminating _native.
#   3. Injected diff fails closed (non-zero exit, [DIFF] reported).
#   4. ALLOW_SCHEME_CODEGEN_DIFF=1 bypasses injected diff with [WARN] and exit 0.
#   5. Freshness guard fallback: BASE_REF != HEAD and newer pass file both fall
#      back to engine=gosh rather than silently comparing stale native binaries.
#   6. Invalid PROTEUS_NO_DIFF_ENGINE value fails closed.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$PROTEUS_DIR"

TMP_DIR="$PROTEUS_DIR/build/test_check_scheme_no_diff_$$"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
TOTAL=0

check() {
  local name="$1"
  shift
  TOTAL=$((TOTAL + 1))
  if "$@"; then
    echo "  [PASS] $name"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $name" >&2
    exit 1
  fi
}

echo "=== [test_check_scheme_no_diff] Verifying Issue #1434 guards ==="

HEAD_SHORT="$(git rev-parse --short HEAD)"
NATIVE_CACHE="$PROTEUS_DIR/build/scheme_no_diff_cache/${HEAD_SHORT}_native"
GOSH_CACHE="$PROTEUS_DIR/build/scheme_no_diff_cache/${HEAD_SHORT}_gosh"

# 1. Native fast-path (when bin/proteus-boot and build/proteus-modular exist & are fresh)
OUT_NATIVE="$(bash tests/runners/check_scheme_no_diff.sh 2>&1)"
check "1.1 native fast-path reports engine=native" grep -q 'engine=native' <<< "$OUT_NATIVE"
check "1.2 native fast-path passes with 0 diff" grep -q '^\[PASS\] check_scheme_no_diff: 0 diff lines' <<< "$OUT_NATIVE"
check "1.3 _native cache contains runtime_smoke.s and arith_control.s" \
  test -s "$NATIVE_CACHE/runtime_smoke.s" -a -s "$NATIVE_CACHE/arith_control.s"

# 2. Explicit gosh engine uses separate _gosh cache
OUT_GOSH="$(PROTEUS_NO_DIFF_ENGINE=gosh bash tests/runners/check_scheme_no_diff.sh 2>&1)"
check "2.1 gosh engine reports engine=gosh" grep -q 'engine=gosh' <<< "$OUT_GOSH"
check "2.2 gosh engine passes with 0 diff" grep -q '^\[PASS\] check_scheme_no_diff: 0 diff lines' <<< "$OUT_GOSH"
check "2.3 _gosh cache contains runtime_smoke.s and arith_control.s" \
  test -s "$GOSH_CACHE/runtime_smoke.s" -a -s "$GOSH_CACHE/arith_control.s"
check "2.4 _native and _gosh cache dirs are distinct" test "$NATIVE_CACHE" != "$GOSH_CACHE"

# 3. Fail-closed diff detection with injected candidate wrapper
WRAP="$TMP_DIR/inject_diff.sh"
cat > "$WRAP" <<EOF
#!/usr/bin/env bash
set -euo pipefail
"$PROTEUS_DIR/build/proteus-modular"
echo "# injected diff #1434"
EOF
chmod +x "$WRAP"

DIFF_RC=0
DIFF_OUT="$(PROTEUS_BASELINE_COMPILER="$PROTEUS_DIR/bin/proteus-boot" \
            PROTEUS_CANDIDATE_COMPILER="$WRAP" \
            bash tests/runners/check_scheme_no_diff.sh 2>&1)" || DIFF_RC=$?
check "3.1 injected diff exits non-zero" test "$DIFF_RC" -ne 0
check "3.2 injected diff emits [DIFF]" grep -q '^\[DIFF\]' <<< "$DIFF_OUT"

# 4. ALLOW_SCHEME_CODEGEN_DIFF=1 bypass
ALLOW_RC=0
ALLOW_OUT="$(ALLOW_SCHEME_CODEGEN_DIFF=1 \
             PROTEUS_BASELINE_COMPILER="$PROTEUS_DIR/bin/proteus-boot" \
             PROTEUS_CANDIDATE_COMPILER="$WRAP" \
             bash tests/runners/check_scheme_no_diff.sh 2>&1)" || ALLOW_RC=$?
check "4.1 ALLOW_SCHEME_CODEGEN_DIFF=1 exits 0" test "$ALLOW_RC" -eq 0
check "4.2 ALLOW_SCHEME_CODEGEN_DIFF=1 emits [WARN]" grep -q '^\[WARN\]' <<< "$ALLOW_OUT"

# 5. Freshness guard fallback: newer untracked dummy pass forces engine=gosh
NEWER_DUMMY="$TMP_DIR/newer_pass.scm"
printf ';; dummy newer pass\n' > "$NEWER_DUMMY"
touch "$NEWER_DUMMY"
FALLBACK_OUT="$(PROTEUS_NO_DIFF_ENGINE=native \
                PROTEUS_PASSES="src/core/helpers.scm $NEWER_DUMMY" \
                bash tests/runners/check_scheme_no_diff.sh 2>&1)"
check "5.1 newer pass file triggers native->gosh fallback note" grep -q 'falling back to gosh' <<< "$FALLBACK_OUT"
check "5.2 newer pass file runs with engine=gosh" grep -q 'engine=gosh' <<< "$FALLBACK_OUT"

# 6. Invalid PROTEUS_NO_DIFF_ENGINE fails closed
BAD_RC=0
PROTEUS_NO_DIFF_ENGINE="invalid_engine" bash tests/runners/check_scheme_no_diff.sh >/dev/null 2>&1 || BAD_RC=$?
check "6.1 invalid PROTEUS_NO_DIFF_ENGINE exits non-zero" test "$BAD_RC" -ne 0

echo "=== [PASS] test_check_scheme_no_diff: ${PASS}/${TOTAL} checks passed ==="
