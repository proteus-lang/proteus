#!/usr/bin/env bash
# ==============================================================================
# Proteus Pure-Scheme Build Orchestrator E2E Test Suite (Issue #1419)
# Verifies:
#   [1/6] Pure-Scheme unit suite (path/argv/clamp/DAG/cache/lint/manifest)
#   [2/6] CLI --help, graph, check-manifest & negative arg rejections
#   [3/6] Masked-PATH pre-commit (failing make/bash shims -> exit 0)
#   [4/6] Masked-PATH bootstrap --quick --skip-stage0 (preserves proteus-boot)
#   [5/6] Opt-in PROTEUS_SCHEME_ORCH=1 delegation via .githooks/pre-commit
#   [6/6] Incremental build cache hit on repeated target build
# ==============================================================================
set -euo pipefail

ORCH="./build/proteus-build"
[ -x "$ORCH" ] || { echo "[FAIL] $ORCH not built" >&2; exit 1; }

TMP_MASK="$(mktemp -d "${TMPDIR:-/tmp}/proteus_pb_mask.XXXXXX")"
trap 'rm -rf "$TMP_MASK"' EXIT INT TERM

for tool in make bash; do
    cat > "$TMP_MASK/$tool" <<EOF
#!/bin/sh
echo "FORBIDDEN TOOL CALLED: $tool \$*" >&2
exit 99
EOF
    chmod +x "$TMP_MASK/$tool"
done

echo "=== [1/6] Pure-Scheme Unit Suite ==="
./bin/proteus -l scripts/verify_sha256_core.scm -l scripts/proteus_build_core.scm \
    tests/compiler/test_proteus_build_orchestrator.scm

echo "=== [2/6] CLI --help, graph, check-manifest & negative checks ==="
"$ORCH" --help >/dev/null
"$ORCH" --version | grep -q '^proteus-build '
"$ORCH" graph | grep -q 'proteus_modular'
"$ORCH" check-manifest
if "$ORCH" bootstrap -j 0 >/dev/null 2>&1; then
    echo "[FAIL] expected -j 0 rejection" >&2; exit 1
fi
if "$ORCH" unknown-cmd >/dev/null 2>&1; then
    echo "[FAIL] expected unknown command rejection" >&2; exit 1
fi
if "$ORCH" clean ../outside >/dev/null 2>&1; then
    echo "[FAIL] expected CWE-22 clean rejection" >&2; exit 1
fi
echo "  [PASS] CLI & negative security checks passed"

echo "=== [3/6] Masked-PATH pre-commit (zero make / zero bash) ==="
PATH="$TMP_MASK:$PATH" "$ORCH" pre-commit
echo "  [PASS] pre-commit passed with make & bash masked"

echo "=== [4/6] Masked-PATH bootstrap --quick --skip-stage0 ==="
BOOT_SHA_BEFORE="$(sha256sum bin/proteus-boot | cut -d' ' -f1)"
PATH="$TMP_MASK:$PATH" "$ORCH" bootstrap --quick --skip-stage0
BOOT_SHA_AFTER="$(sha256sum bin/proteus-boot | cut -d' ' -f1)"
if [ "$BOOT_SHA_BEFORE" != "$BOOT_SHA_AFTER" ]; then
    echo "[FAIL] quick mode modified bin/proteus-boot!" >&2; exit 1
fi
echo "  [PASS] quick bootstrap passed with make & bash masked (proteus-boot preserved)"

echo "=== [5/6] Opt-in PROTEUS_SCHEME_ORCH=1 delegation ==="
JOBS_OUT="$(PROTEUS_SCHEME_ORCH=1 sh .githooks/pre-commit --print-jobs)"
case "$JOBS_OUT" in
    ''|*[!0-9]*) echo "[FAIL] unexpected --print-jobs output: $JOBS_OUT" >&2; exit 1 ;;
esac
PROTEUS_SCHEME_ORCH=1 sh .githooks/pre-commit
echo "  [PASS] PROTEUS_SCHEME_ORCH=1 delegation verified (jobs=$JOBS_OUT)"

echo "=== [6/6] Incremental build cache hit ==="
"$ORCH" build --no-cache verify_wasm_stubs_parity >/dev/null
CACHE_OUT="$("$ORCH" build verify_wasm_stubs_parity)"
printf '%s\n' "$CACHE_OUT" | grep -q '\[CACHE HIT\]' || {
    echo "[FAIL] expected [CACHE HIT] on second build, got: $CACHE_OUT" >&2; exit 1;
}
echo "  [PASS] Incremental build cache hit verified"

echo "PASS: test_proteus_build_orchestrator (all 6 groups verified)"
