#!/usr/bin/env bash
set -euo pipefail

# E2E Verification Suite for Issue #1438:
# Route short-lived unit tests to RUN_PROTEUS_VM (bin/proteus-vm)
# and compute-heavy verifier suites to RUN_PROTEUS_CNG (bin/proteus --mode=cng --cng-whole-module --ucng-cache).

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

if [ ! -x ./bin/proteus-vm ] || [ ! -x ./bin/proteus ]; then
  echo "[SKIP] ./bin/proteus-vm or ./bin/proteus not present"
  exit 0
fi

echo "=== [test_vm_script_routing] 1/3: Verify RUN_PROTEUS_VM / RUN_PROTEUS_CNG routing via make -n ==="
vm_targets=(
  test_lint_sexpr
  test_verify_module_headers
  test_verify_md_links
  test_gen_stdlib_bundle
  test_gen_lib_registry
  test_verify_r7rs_traceability
  test_verify_regression
)
for tgt in "${vm_targets[@]}"; do
  plan="$(make -n "$tgt")"
  if ! printf '%s\n' "$plan" | grep -q './bin/proteus-vm'; then
    echo "FAIL: target '$tgt' did not route to ./bin/proteus-vm:" >&2
    printf '%s\n' "$plan" >&2
    exit 1
  fi
  echo "  [PASS] $tgt -> ./bin/proteus-vm"
done

cng_plan="$(make -n test_verify_sha256_and_verifiers)"
if ! printf '%s\n' "$cng_plan" | grep -q './bin/proteus --mode=cng --cng-whole-module --ucng-cache build/ucng_cache'; then
  echo "FAIL: test_verify_sha256_and_verifiers did not route to RUN_PROTEUS_CNG:" >&2
  printf '%s\n' "$cng_plan" >&2
  exit 1
fi
echo "  [PASS] test_verify_sha256_and_verifiers -> RUN_PROTEUS_CNG"

echo "=== [test_vm_script_routing] 2/3: Verify FULL_BOOTSTRAP=1 bypasses ./bin/proteus-vm ==="
fb_plan="$(make -n FULL_BOOTSTRAP=1 test_lint_sexpr)"
if printf '%s\n' "$fb_plan" | grep -q './bin/proteus-vm'; then
  echo "FAIL: FULL_BOOTSTRAP=1 must bypass ./bin/proteus-vm:" >&2
  printf '%s\n' "$fb_plan" >&2
  exit 1
fi
echo "  [PASS] FULL_BOOTSTRAP=1 bypasses ./bin/proteus-vm"

echo "=== [test_vm_script_routing] 3/3: Execute routed unit tests end-to-end ==="
make --no-print-directory \
  test_lint_sexpr \
  test_verify_module_headers \
  test_verify_md_links \
  test_gen_stdlib_bundle \
  test_gen_lib_registry \
  test_verify_r7rs_traceability \
  test_verify_sha256_and_verifiers

echo "[PASS] test_vm_script_routing (all routing checks + 7 test targets verified)"
