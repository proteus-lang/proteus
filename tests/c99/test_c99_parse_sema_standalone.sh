#!/usr/bin/env bash
# =======================================================================
# ELF Link-Boundary & Wasm Budget Verification (Issue #1270 / DSN-33-50 F0-c)
# Verifies:
#   1. Split objects build/c99_parse_sema.o, c99_lower.o, c99_vm.o, c99_driver.o exist.
#   2. U(c99_parse_sema.o) ∩ D(c99_lower.o ∪ c99_vm.o ∪ c99_driver.o) == ∅ (zero reverse-layer deps).
#   3. build/proteus-compiler.wasm < 10 MiB and build/proteus-cc.wasm is non-empty.
# =======================================================================
set -euo pipefail

for obj in build/c99_parse_sema.o build/c99_lower.o build/c99_vm.o build/c99_driver.o; do
  if [ ! -f "$obj" ]; then
    echo "[FAIL] Missing required modular object: $obj" >&2
    exit 1
  fi
done

if [ -f build/c99_frontend.o ]; then
  echo "[FAIL] Stale monolithic build/c99_frontend.o still exists" >&2
  exit 1
fi

python3 - <<'PY'
import subprocess, sys, os

def nm_syms(flag, paths):
    out = subprocess.check_output(["nm", flag] + paths, text=True)
    syms = set()
    for line in out.splitlines():
        parts = line.split()
        if not parts:
            continue
        if flag == "-u":
            # Lines look like: "                 U sym_name"
            if len(parts) >= 2 and parts[0] == "U":
                syms.add(parts[1])
        else:
            # Lines look like: "0000000000000000 T sym_name"
            if len(parts) >= 3:
                syms.add(parts[2])
    return syms

u_parse = nm_syms("-u", ["build/c99_parse_sema.o"])
d_lower = nm_syms("--defined-only", ["build/c99_lower.o"])
d_vm = nm_syms("--defined-only", ["build/c99_vm.o"])
d_driver = nm_syms("--defined-only", ["build/c99_driver.o"])

for label, dset in (
    ("c99_lower.o", d_lower),
    ("c99_vm.o", d_vm),
    ("c99_driver.o", d_driver),
):
    overlap = sorted(u_parse & dset)
    if overlap:
        print(f"[FAIL] Reverse-layer dependency from c99_parse_sema.o to {label}: {overlap}", file=sys.stderr)
        sys.exit(1)
    print(f"  [PASS] U(c99_parse_sema.o) ∩ D({label}) == ∅ (0 symbols, checked {len(u_parse)} undef vs {len(dset)} def)")

# Verify Wasm artifact budgets
comp_wasm = "build/proteus-compiler.wasm"
cc_wasm = "build/proteus-cc.wasm"
budget = 10 * 1024 * 1024
comp_sz = os.path.getsize(comp_wasm)
cc_sz = os.path.getsize(cc_wasm)
if comp_sz >= budget:
    print(f"[FAIL] {comp_wasm} exceeds 10 MiB budget: {comp_sz} B", file=sys.stderr)
    sys.exit(1)
if cc_sz <= 0:
    print(f"[FAIL] {cc_wasm} is empty: {cc_sz} B", file=sys.stderr)
    sys.exit(1)
print(f"  [PASS] {comp_wasm}: {comp_sz:,} B ({comp_sz / (1024*1024):.2f} MiB < 10.00 MiB)")
print(f"  [PASS] {cc_wasm}: {cc_sz:,} B ({cc_sz / (1024*1024):.2f} MiB)")
PY

echo "[PASS] C99 parse/sema ELF link-boundary & Wasm budget checks passed."
