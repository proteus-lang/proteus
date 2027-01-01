#!/usr/bin/env bash
set -euo pipefail

# E2E Verification Suite for Issue #1437:
# Consolidate 14 AOT verification/generation tools onto
# bin/proteus --mode=cng --cng-whole-module --ucng-cache build/ucng_cache

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

if [ ! -x ./bin/proteus ]; then
  echo "[SKIP] ./bin/proteus not present"
  exit 0
fi

TMP_CACHE="$(mktemp -d "${TMPDIR:-/tmp}/proteus_cng_tools_1437.XXXXXX")"
trap 'rm -rf "$TMP_CACHE"' EXIT INT TERM

echo "=== [test_cng_tools_consolidation] 1/3: All 14 tools cold miss + warm hit ==="
python3 - "$TMP_CACHE" <<'PY'
import glob, os, subprocess, sys, time

cache_dir = sys.argv[1]
cng = ["./bin/proteus", "--mode=cng", "--cng-whole-module", "--ucng-cache", cache_dir]

# (name, args, expect_rc)
tools = [
    ("lint_sexpr", ["-l", "scripts/lint_sexpr_core.scm", "scripts/lint_sexpr.scm", "-q", "scripts/lint_sexpr.scm"], 0),
    ("verify_module_headers", ["-l", "scripts/verify_module_headers_core.scm", "scripts/verify_module_headers.scm", "--help"], 0),
    ("verify_r7rs_traceability", ["-l", "scripts/verify_r7rs_traceability_core.scm", "scripts/verify_r7rs_traceability.scm"], 0),
    ("gen_lib_registry", ["-l", "scripts/gen_lib_registry_core.scm", "scripts/gen_lib_registry.scm", "--help"], 0),
    ("gen_stdlib_bundle", ["-l", "scripts/gen_stdlib_bundle_core.scm", "scripts/gen_stdlib_bundle.scm", "--help"], 0),
    ("verify_markdown_links", ["-l", "scripts/verify_markdown_links_core.scm", "scripts/verify_markdown_links.scm", "--check"], 0),
    ("verify_public_claims", ["-l", "lib/core/json.scm", "-l", "scripts/verify_sha256_core.scm", "-l", "scripts/verify_public_claims_core.scm", "scripts/verify_public_claims.scm", "--check"], 0),
    ("verify_pages_site", ["-l", "lib/core/json.scm", "-l", "scripts/verify_sha256_core.scm", "-l", "scripts/gen_playground_r7rs_samples_core.scm", "-l", "scripts/verify_pages_site_core.scm", "scripts/verify_pages_site.scm"], 0),
    ("gen_playground_r7rs_samples", ["-l", "scripts/verify_sha256_core.scm", "-l", "scripts/gen_playground_r7rs_samples_core.scm", "scripts/gen_playground_r7rs_samples.scm", "--help"], 0),
    ("verify_wasm_stubs_parity", ["-l", "scripts/verify_wasm_stubs_parity_core.scm", "scripts/verify_wasm_stubs_parity.scm"], 0),
    ("verify_backend_opcode_conformance", ["-l", "scripts/verify_backend_opcode_conformance_core.scm", "scripts/verify_backend_opcode_conformance.scm"], 0),
    ("verify_symtab_collisions", ["-l", "scripts/verify_symtab_collisions_core.scm", "scripts/verify_symtab_collisions.scm", "--self-test"], 0),
    ("gen_interp_sbi", ["scripts/gen_interp_sbi.scm", "--help"], 1),
    ("embed_c99_grammar", ["scripts/embed_c99_grammar.scm", "--help"], 0),
]

failures = 0
print(f"{'Tool':34s} | {'Cold (ms)':>9s} | {'Warm (ms)':>9s} | {'AOT (ms)':>9s} | Status")
print("-" * 82)
for name, args, expect_rc in tools:
    cmd = cng + args
    t0 = time.monotonic()
    r1 = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    cold_ms = (time.monotonic() - t0) * 1000.0
    t0 = time.monotonic()
    r2 = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    warm_ms = (time.monotonic() - t0) * 1000.0

    # Measure standalone AOT binary if present
    aot_bin = os.path.join("build", name)
    # Extract tool-specific args after entry .scm
    entry_idx = 0
    i = 0
    while i < len(args):
        if args[i] == "-l":
            i += 2
        else:
            entry_idx = i
            break
    tool_args = args[entry_idx + 1:]
    aot_str = "n/a"
    if os.path.isfile(aot_bin) and os.access(aot_bin, os.X_OK):
        t0 = time.monotonic()
        ra = subprocess.run([aot_bin] + tool_args, capture_output=True, text=True, timeout=60)
        aot_ms = (time.monotonic() - t0) * 1000.0
        aot_str = f"{aot_ms:9.1f}"

    ok = (r1.returncode == expect_rc and r2.returncode == expect_rc)
    if not ok:
        failures += 1
        err = (r1.stderr or r1.stdout or r2.stderr or r2.stdout).strip().splitlines()[:2]
        print(f"{name:34s} | {cold_ms:9.1f} | {warm_ms:9.1f} | {aot_str:>9s} | FAIL rc={r1.returncode}/{r2.returncode} {err}")
    else:
        print(f"{name:34s} | {cold_ms:9.1f} | {warm_ms:9.1f} | {aot_str:>9s} | PASS")

ucng_files = glob.glob(os.path.join(cache_dir, "*.ucng"))
print(f"\nGenerated .ucng cache entries: {len(ucng_files)}")
if len(ucng_files) < 14:
    print(f"FAIL: expected at least 14 .ucng cache files, got {len(ucng_files)}", file=sys.stderr)
    sys.exit(1)
if failures > 0:
    print(f"FAIL: {failures} tool(s) failed under CNG + ucng-cache", file=sys.stderr)
    sys.exit(1)
PY

echo "=== [test_cng_tools_consolidation] 2/3: Makefile PROTEUS_TOOLS_MODE selection ==="
cng_plan="$(make -n PROTEUS_TOOLS_MODE=cng verify_md_links)"
if ! printf '%s\n' "$cng_plan" | grep -q './bin/proteus --mode=cng --cng-whole-module --ucng-cache build/ucng_cache'; then
  echo "FAIL: PROTEUS_TOOLS_MODE=cng did not select CNG runner:" >&2
  printf '%s\n' "$cng_plan" >&2
  exit 1
fi
echo "  [PASS] PROTEUS_TOOLS_MODE=cng selects ./bin/proteus --mode=cng --cng-whole-module --ucng-cache"

aot_plan="$(make -n PROTEUS_TOOLS_MODE=aot verify_md_links)"
if ! printf '%s\n' "$aot_plan" | grep -q './build/verify_markdown_links'; then
  echo "FAIL: PROTEUS_TOOLS_MODE=aot did not fall back to ./build/verify_markdown_links:" >&2
  printf '%s\n' "$aot_plan" >&2
  exit 1
fi
echo "  [PASS] PROTEUS_TOOLS_MODE=aot falls back to ./build/verify_markdown_links"

auto_plan="$(make -n PROTEUS_TOOLS_MODE=auto verify_md_links)"
if ! printf '%s\n' "$auto_plan" | grep -q './bin/proteus --mode=cng --cng-whole-module --ucng-cache build/ucng_cache'; then
  echo "FAIL: PROTEUS_TOOLS_MODE=auto with bin/proteus present did not select CNG runner:" >&2
  printf '%s\n' "$auto_plan" >&2
  exit 1
fi
echo "  [PASS] PROTEUS_TOOLS_MODE=auto selects CNG runner when bin/proteus exists"

echo "=== [test_cng_tools_consolidation] 3/3: Bootstrap circularity safety (FULL_BOOTSTRAP=1) ==="
fb_plan="$(make -n FULL_BOOTSTRAP=1 verify_md_links)"
if printf '%s\n' "$fb_plan" | grep -q 'ucng-cache'; then
  echo "FAIL: FULL_BOOTSTRAP=1 must not select CNG ucng-cache runner:" >&2
  printf '%s\n' "$fb_plan" >&2
  exit 1
fi
echo "  [PASS] FULL_BOOTSTRAP=1 bypasses CNG ucng-cache runner"

echo "[PASS] test_cng_tools_consolidation (all 14 tools + mode switches verified)"
