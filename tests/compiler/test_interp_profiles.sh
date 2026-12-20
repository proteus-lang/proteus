#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT_DIR"

echo "=== [1/4] Verifying CWE-20 whitelist rejection for invalid PROTEUS_LIB_PROFILE ==="
if make PROTEUS_LIB_PROFILE=invalid -n vm >/dev/null 2>&1; then
    echo "  [FAIL] Invalid PROTEUS_LIB_PROFILE was NOT rejected!"
    exit 1
fi
echo "  [PASS] PROTEUS_LIB_PROFILE=invalid rejected cleanly"

echo "=== [2/4] Building & checking PROTEUS_LIB_PROFILE=standard sizes ==="
make PROTEUS_LIB_PROFILE=standard -j4 vm jit cng >/dev/null
STD_J="$(wc -c < bin/proteus | tr -d ' ')"
STD_V="$(wc -c < bin/proteus-vm | tr -d ' ')"
echo "  standard: bin/proteus=${STD_J} B, bin/proteus-vm=${STD_V} B"

echo "=== [3/4] Building & checking PROTEUS_LIB_PROFILE=minimal (nm=0 + smaller + 5-mode JSON) ==="
make PROTEUS_LIB_PROFILE=minimal -j4 vm jit cng >/dev/null
MIN_J="$(wc -c < bin/proteus | tr -d ' ')"
MIN_V="$(wc -c < bin/proteus-vm | tr -d ' ')"
echo "  minimal:  bin/proteus=${MIN_J} B, bin/proteus-vm=${MIN_V} B"
test "$MIN_J" -lt "$STD_J"
test "$MIN_V" -lt "$STD_V"

for sym in proteus_fn_json_read tcp_serve_ http_serve_ wb_make_evaluator; do
    cj="$(nm bin/proteus | grep -c "$sym" || true)"
    cv="$(nm bin/proteus-vm | grep -c "$sym" || true)"
    test "$cj" -eq 0
    test "$cv" -eq 0
done
echo "  [PASS] nm zero-embed verified on minimal profile (json/net/workbench = 0)"

JSON_EXPR='(import (scheme base) (scheme write) (scheme json)) (display (json->string (string->json "{\"p\":1184}"))) (newline)'
test "$(./bin/proteus-vm --no-lib-cache -e "$JSON_EXPR")" = '{"p": 1184}'
test "$(./bin/proteus --mode=tiered --no-lib-cache -e "$JSON_EXPR")" = '{"p": 1184}'
test "$(./bin/proteus-cng --no-lib-cache -e "$JSON_EXPR")" = '{"p": 1184}'
test "$(./bin/proteus --mode=trace --no-lib-cache -e "$JSON_EXPR")" = '{"p": 1184}'
test "$(./bin/proteus --mode=eval --no-lib-cache -e "$JSON_EXPR")" = '{"p": 1184}'
echo "  [PASS] All 5 modes loaded external (scheme json) cleanly in minimal profile"

echo "=== [4/4] Restoring default PROTEUS_LIB_PROFILE=standard & verifying kernel boundary ==="
make PROTEUS_LIB_PROFILE=standard -j4 vm jit cng >/dev/null
make verify_kernel_boundary >/dev/null
echo "  [PASS] Restored standard profile and verify_kernel_boundary PASSED"
echo "SUCCESS: test_interp_profiles PASSED!"
