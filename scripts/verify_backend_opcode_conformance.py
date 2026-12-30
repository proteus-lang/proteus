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
    },
    "aarch64": {
        "%managed-alloc": "pass131-managed (#835): lowered before backend",
        "%managed-alloc-stack": "pass131-managed (#835): lowered before backend",
        "%managed-box": "pass131-managed (#835): lowered before backend",
        "%managed-region-mark": "pass131-managed (#1299): lowered before backend",
        "%managed-region-rewind": "pass131-managed (#1299): lowered before backend",
        "%managed-unbox": "pass131-managed (#835): lowered before backend",
        "%managed-write-barrier": "pass131-managed (#835): lowered before backend",
        "%nop": "legacy-pseudo: no-op pseudo instruction",
        "%tail-call-closure": "lowered-upstream: lowered before AArch64 emission",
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


VALID_SIDE_EFFECTS: Set[str] = {
    "pure", "read-mem", "write-mem", "trap", "call", "control", "barrier", "meta"
}
VALID_ABI_RESOURCES: Set[str] = {
    "mem", "heap", "sp", "tls", "fregs", "flags", "io", "cc"
}
NON_PURE_REQUIRED_OPS: Set[str] = {
    "%idiv", "%udiv", "%urem", "%fdiv", "%vdiv-f64x2",
    "%raise", "%c-unreachable",
    "%store", "%store-byte", "%store-typed", "%vstore-128", "%global-set!",
    "%inline-asm", "%alloc", "%managed-alloc", "%safepoint-poll",
    "%managed-write-barrier", "%syscall",
    "%osal-io-open", "%osal-io-read", "%osal-io-write", "%osal-io-close",
    "%osal-clock-mono-ns",
    "%osal-net-socket", "%osal-net-bind-listen", "%osal-net-accept", "%osal-net-connect",
    "%osal-poll-create", "%osal-poll-ctl", "%osal-poll-wait",
    "%osal-mmap", "%osal-munmap",
}


def extract_exact_opcodes(path: pathlib.Path, macro_name: str) -> Set[str]:
    text = path.read_text(encoding="utf-8")
    return set(re.findall(rf"\({re.escape(macro_name)}\s+(%[a-z0-9_!-]+)", text))


def extract_meta_entries(meta_path: pathlib.Path) -> Dict[str, Tuple[str, Set[str]]]:
    text = meta_path.read_text(encoding="utf-8")
    entries: Dict[str, Tuple[str, Set[str]]] = {}
    pat = re.compile(
        r"\(define-lir-op-meta\s+(%[a-z0-9_!-]+)\s+"
        r"'([a-z-]+)\s+'([a-z0-9-]+)\s+'([a-z0-9-]+)\s+'([a-z-]+)\s+"
        r"(?:'\(([^)]*)\)|(\*lir-abi-all-resources\*))\)"
    )
    for m in pat.finditer(text):
        op = m.group(1)
        se = m.group(2)
        if m.group(7):
            res = set(VALID_ABI_RESOURCES)
        else:
            res = {tok for tok in m.group(6).split() if tok}
        if op in entries:
            raise RuntimeError(f"Duplicate define-lir-op-meta entry for {op}")
        entries[op] = (se, res)
    return entries


def check_meta_bijection(
    sem_ops: Set[str],
    meta_entries: Dict[str, Tuple[str, Set[str]]],
) -> List[str]:
    errors: List[str] = []
    meta_ops = set(meta_entries.keys())
    missing = sorted(sem_ops - meta_ops)
    extra = sorted(meta_ops - sem_ops)
    if missing:
        errors.append(f"[lir_op_meta] MISSING opcodes from lir_semantics.scm: {missing}")
    if extra:
        errors.append(f"[lir_op_meta] EXTRA opcodes not in lir_semantics.scm: {extra}")
    for op, (se, res) in sorted(meta_entries.items()):
        if se not in VALID_SIDE_EFFECTS:
            errors.append(f"[lir_op_meta] {op}: invalid side-effect '{se}'")
        bad_res = sorted(res - VALID_ABI_RESOURCES)
        if bad_res:
            errors.append(f"[lir_op_meta] {op}: invalid abi-resources {bad_res}")
        if op in NON_PURE_REQUIRED_OPS and se == "pure":
            errors.append(f"[lir_op_meta] SAFETY: {op} must NOT be classified 'pure'")
    return errors


def run_conformance() -> int:
    sem_path = ROOT / "src/lir/lir_semantics.scm"
    meta_path = ROOT / "src/lir/lir_op_meta.scm"
    ssot_ops = extract_ssot_opcodes(sem_path)
    sem_exact = extract_exact_opcodes(sem_path, "define-lir-op")
    meta_entries = extract_meta_entries(meta_path)
    meta_errors = check_meta_bijection(sem_exact, meta_entries)
    print(f"=== LIR Opcode Meta SSOT Bijection (meta: {len(meta_entries)}, sem: {len(sem_exact)}) ===")
    if meta_errors:
        print("  [FAIL] lir_op_meta bijection / safety check failed")
    else:
        print(f"  [PASS] 1:1 bijection & safety invariants verified ({len(meta_entries)}/{len(sem_exact)} opcodes)")

    print(f"=== Backend LIR Opcode Conformance Matrix (SSOT: {len(ssot_ops)} opcodes) ===")
    all_errors: List[str] = list(meta_errors)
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
    print("[PASS] All 5 backends & lir_op_meta SSOT satisfy the Fail-Closed LIR opcode ratchet.")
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

    # Negative 4: missing meta opcode must fail closed
    errs4 = check_meta_bijection({"%mov", "%add"}, {"%mov": ("pure", set())})
    if not any("MISSING opcodes" in e and "%add" in e for e in errs4):
        print(f"[FAIL] Negative 4 did not catch missing meta opcode: {errs4}", file=sys.stderr)
        return 1
    print("  [PASS] Negative 4: missing lir_op_meta opcode '%add' fails closed")

    # Negative 5: invalid side-effect enum must fail closed
    errs5 = check_meta_bijection({"%mov"}, {"%mov": ("bogus-effect", set())})
    if not any("invalid side-effect" in e for e in errs5):
        print(f"[FAIL] Negative 5 did not catch invalid side-effect: {errs5}", file=sys.stderr)
        return 1
    print("  [PASS] Negative 5: invalid side-effect 'bogus-effect' fails closed")

    # Negative 6: trapping opcode %idiv marked pure must fail closed
    errs6 = check_meta_bijection({"%idiv"}, {"%idiv": ("pure", {"flags"})})
    if not any("SAFETY" in e and "%idiv" in e for e in errs6):
        print(f"[FAIL] Negative 6 did not catch %idiv marked pure: {errs6}", file=sys.stderr)
        return 1
    print("  [PASS] Negative 6: trapping opcode '%idiv' marked 'pure' fails closed")

    print("[PASS] Conformance verifier self-test passed (6/6 negative cases).")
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
