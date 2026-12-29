#!/usr/bin/env python3
"""Fail-Closed One-Way Ratchet Verifier for Backend LIR Opcode Conformance.

Issue #1272 / DSN-33-13 Phase B0 (§5.5, §6.2):
  - Extracts SSOT opcodes from `src/lir/lir_semantics.scm` (`(define-lir-op %...)`).
  - Scans `src/backends/{x86_64,aarch64,c,wasm}/*.scm` (comments stripped) for
    handled `%...` opcodes.
  - Compares each backend against an explicit, reason-annotated deferred
    allowlist using a bidirectional Fail-Closed ratchet:
      1. unexpected_missing = actual_missing - allowlist  -> FAIL
      2. stale_allowlist    = allowlist - actual_missing  -> FAIL
      3. empty reason string in allowlist                 -> FAIL
  - Use `--self-test` to verify negative failure modes in memory.
"""

from __future__ import annotations

import argparse
import glob
import pathlib
import re
import sys
from typing import Dict, List, Set, Tuple

ROOT = pathlib.Path(__file__).resolve().parent.parent

BACKENDS: Dict[str, str] = {
    "x86_64": "src/backends/x86_64/*.scm",
    "c": "src/backends/c/*.scm",
    "wasm": "src/backends/wasm/*.scm",
    "aarch64": "src/backends/aarch64/*.scm",
    "scheme": "src/backends/scheme/*.scm",
}

DEFERRED_ALLOWLIST: Dict[str, Dict[str, str]] = {
    "x86_64": {
        "%managed-box": "pass131-managed (#835): lowered before backend",
        "%managed-region-mark": "pass131-managed (#1299): lowered before backend",
        "%managed-region-rewind": "pass131-managed (#1299): lowered before backend",
        "%managed-safepoint-poll": "pass131-managed (#835): lowered before backend",
        "%managed-unbox": "pass131-managed (#835): lowered before backend",
        "%managed-write-barrier": "pass131-managed (#835): lowered before backend",
        "%nop": "legacy-pseudo: no-op pseudo instruction",
    },
    "c": {
        "%managed-alloc": "pass131-managed (#835): lowered before backend",
        "%managed-alloc-stack": "pass131-managed (#835): lowered before backend",
        "%managed-box": "pass131-managed (#835): lowered before backend",
        "%managed-region-mark": "pass131-managed (#1299): lowered before backend",
        "%managed-region-rewind": "pass131-managed (#1299): lowered before backend",
        "%managed-safepoint-poll": "pass131-managed (#835): lowered before backend",
        "%managed-unbox": "pass131-managed (#835): lowered before backend",
        "%managed-write-barrier": "pass131-managed (#835): lowered before backend",
        "%nop": "legacy-pseudo: no-op pseudo instruction",
        "%tail-call-closure": "lowered-upstream: lowered before Portable C emission",
        "%loc": "dwarf-meta: DWARF line metadata ignored by Portable C backend",
    },
    "wasm": {
        "%managed-alloc": "pass131-managed (#835): lowered before backend",
        "%managed-alloc-stack": "pass131-managed (#835): lowered before backend",
        "%managed-box": "pass131-managed (#835): lowered before backend",
        "%managed-region-mark": "pass131-managed (#1299): lowered before backend",
        "%managed-region-rewind": "pass131-managed (#1299): lowered before backend",
        "%managed-safepoint-poll": "pass131-managed (#835): lowered before backend",
        "%managed-unbox": "pass131-managed (#835): lowered before backend",
        "%managed-write-barrier": "pass131-managed (#835): lowered before backend",
        "%nop": "legacy-pseudo: no-op pseudo instruction",
        "%tail-call-closure": "lowered-upstream: lowered before Wasm32 emission",
        "%atomic-cas": "wasm32-mvp-deferred: native atomic CAS not in MVP Wasm target",
        "%c-alloca": "wasm32-mvp-deferred: C99 dynamic stack alloca not in MVP Wasm target",
        "%c-atomic-cmpxchg": "wasm32-mvp-deferred: C99 atomic cmpxchg not in MVP Wasm target",
        "%c-atomic-fetch-op": "wasm32-mvp-deferred: C99 atomic fetch-op not in MVP Wasm target",
        "%c-atomic-load": "wasm32-mvp-deferred: C99 atomic load not in MVP Wasm target",
        "%c-atomic-store": "wasm32-mvp-deferred: C99 atomic store not in MVP Wasm target",
        "%c-atomic-xchg": "wasm32-mvp-deferred: C99 atomic xchg not in MVP Wasm target",
        "%c-sp-adjust": "wasm32-mvp-deferred: C99 raw SP adjustment not applicable to Wasm32",
        "%inline-asm": "wasm32-mvp-deferred: host inline assembly not supported on Wasm32",
    },
    "aarch64": {
        "%managed-alloc": "pass131-managed (#835): lowered before backend",
        "%managed-alloc-stack": "pass131-managed (#835): lowered before backend",
        "%managed-box": "pass131-managed (#835): lowered before backend",
        "%managed-region-mark": "pass131-managed (#1299): lowered before backend",
        "%managed-region-rewind": "pass131-managed (#1299): lowered before backend",
        "%managed-safepoint-poll": "pass131-managed (#835): lowered before backend",
        "%managed-unbox": "pass131-managed (#835): lowered before backend",
        "%managed-write-barrier": "pass131-managed (#835): lowered before backend",
        "%nop": "legacy-pseudo: no-op pseudo instruction",
        "%tail-call-closure": "lowered-upstream: lowered before AArch64 emission",
        "%loc": "dwarf-meta: DWARF line metadata deferred on AArch64",
    },
    "scheme": {
        "%managed-alloc": "pass131-managed (#835): lowered before backend",
        "%managed-alloc-stack": "pass131-managed (#835): lowered before backend",
        "%managed-box": "pass131-managed (#835): lowered before backend",
        "%managed-region-mark": "pass131-managed (#1299): lowered before backend",
        "%managed-region-rewind": "pass131-managed (#1299): lowered before backend",
        "%managed-safepoint-poll": "pass131-managed (#835): lowered before backend",
        "%managed-unbox": "pass131-managed (#835): lowered before backend",
        "%managed-write-barrier": "pass131-managed (#835): lowered before backend",
        "%nop": "legacy-pseudo: no-op pseudo instruction",
        "%tail-call-closure": "lowered-upstream: lowered before Scheme emission",
        "%loc": "dwarf-meta: DWARF line metadata ignored by R7RS Scheme backend",
    },
}

OPCODE_TOKEN_RE = re.compile(r"(?<!\w)(%[a-z][a-z0-9_-]*)(?!\w)")


def strip_scheme_comments(src: str) -> str:
    out: List[str] = []
    for line in src.splitlines():
        in_str = False
        esc = False
        buf: List[str] = []
        for ch in line:
            if esc:
                buf.append(ch)
                esc = False
            elif in_str:
                buf.append(ch)
                if ch == "\\":
                    esc = True
                elif ch == '"':
                    in_str = False
            else:
                if ch == ";":
                    break
                buf.append(ch)
                if ch == '"':
                    in_str = True
        out.append("".join(buf))
    return "\n".join(out)


def extract_ssot_opcodes(sem_path: pathlib.Path) -> Set[str]:
    text = sem_path.read_text(encoding="utf-8")
    ops = set(re.findall(r"\(define-lir-op\s+(%[a-z0-9_-]+)", text))
    if len(ops) < 117:
        raise RuntimeError(f"Expected >= 117 define-lir-op entries in {sem_path}, got {len(ops)}")
    return ops


def extract_backend_opcodes(pattern: str) -> Set[str]:
    paths = sorted(glob.glob(str(ROOT / pattern)))
    if not paths:
        raise RuntimeError(f"No backend source files matched {pattern}")
    found: Set[str] = set()
    for p in paths:
        code = strip_scheme_comments(pathlib.Path(p).read_text(encoding="utf-8"))
        found.update(OPCODE_TOKEN_RE.findall(code))
    return found


def check_backend_ratchet(
    backend: str,
    ssot_ops: Set[str],
    backend_ops: Set[str],
    allowlist: Dict[str, str],
) -> Tuple[List[str], int]:
    errors: List[str] = []
    for op, reason in sorted(allowlist.items()):
        if not isinstance(reason, str) or not reason.strip():
            errors.append(f"[{backend}] allowlist entry '{op}' is missing a non-empty reason")
        if op not in ssot_ops:
            errors.append(f"[{backend}] allowlist entry '{op}' does not exist in SSOT lir_semantics.scm")

    actual_missing = ssot_ops - backend_ops
    allow_set = set(allowlist.keys())
    unexpected_missing = sorted(actual_missing - allow_set)
    stale_allowlist = sorted(allow_set - actual_missing)

    if unexpected_missing:
        errors.append(
            f"[{backend}] UNEXPECTED MISSING opcodes (not in deferred allowlist): {unexpected_missing}"
        )
    if stale_allowlist:
        errors.append(
            f"[{backend}] STALE ALLOWLIST entries (now implemented; remove from allowlist): {stale_allowlist}"
        )
    covered = len(ssot_ops) - len(actual_missing)
    return errors, covered


def run_conformance() -> int:
    ssot_ops = extract_ssot_opcodes(ROOT / "src/lir/lir_semantics.scm")
    print(f"=== Backend LIR Opcode Conformance Matrix (SSOT: {len(ssot_ops)} opcodes) ===")
    all_errors: List[str] = []
    for backend, pattern in BACKENDS.items():
        backend_ops = extract_backend_opcodes(pattern)
        allowlist = DEFERRED_ALLOWLIST[backend]
        errs, covered = check_backend_ratchet(backend, ssot_ops, backend_ops, allowlist)
        all_errors.extend(errs)
        status = "PASS" if not errs else "FAIL"
        print(f"  [{status}] {backend:8s}: {covered:3d}/{len(ssot_ops)} covered (deferred {len(allowlist):2d})")

    if all_errors:
        print("\nCONFORMANCE GATE FAILED:", file=sys.stderr)
        for e in all_errors:
            print(f"  - {e}", file=sys.stderr)
        return 1
    print("[PASS] All 5 backends satisfy the Fail-Closed LIR opcode ratchet.")
    return 0


def run_self_test() -> int:
    print("=== Backend Opcode Conformance Self-Test (Negative Ratchet Cases) ===")
    synthetic_ssot = {"%mov", "%add", "%synthetic-unhandled"}
    synthetic_backend = {"%mov", "%add"}

    # Negative 1: undocumented missing opcode must fail closed
    errs1, _ = check_backend_ratchet("selftest", synthetic_ssot, synthetic_backend, {})
    if not any("UNEXPECTED MISSING" in e and "%synthetic-unhandled" in e for e in errs1):
        print(f"[FAIL] Negative 1 did not catch unexpected missing opcode: {errs1}", file=sys.stderr)
        return 1
    print("  [PASS] Negative 1: undocumented missing opcode '%synthetic-unhandled' fails closed")

    # Negative 2: stale allowlist entry for already-implemented opcode must fail closed
    errs2, _ = check_backend_ratchet(
        "selftest",
        {"%mov", "%add"},
        {"%mov", "%add"},
        {"%mov": "stale-test"},
    )
    if not any("STALE ALLOWLIST" in e and "%mov" in e for e in errs2):
        print(f"[FAIL] Negative 2 did not catch stale allowlist entry: {errs2}", file=sys.stderr)
        return 1
    print("  [PASS] Negative 2: stale allowlist entry '%mov' fails closed")

    # Negative 3: empty allowlist reason must fail closed
    errs3, _ = check_backend_ratchet(
        "selftest",
        {"%mov", "%add"},
        {"%mov"},
        {"%add": "   "},
    )
    if not any("missing a non-empty reason" in e for e in errs3):
        print(f"[FAIL] Negative 3 did not catch empty reason: {errs3}", file=sys.stderr)
        return 1
    print("  [PASS] Negative 3: empty allowlist reason fails closed")

    print("[PASS] Conformance verifier self-test passed (3/3 negative cases).")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true", help="Run negative ratchet self-tests")
    args = parser.parse_args()
    if args.self_test:
        return run_self_test()
    return run_conformance()


if __name__ == "__main__":
    raise SystemExit(main())
