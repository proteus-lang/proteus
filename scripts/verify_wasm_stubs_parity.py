#!/usr/bin/env python3
"""Verify Wasm compiler feature-gate stubs and slim pipeline pass parity (Issue #1204)."""

import pathlib
import re
import sys


STUB_FILES = (
    "src/driver/wasm_compiler_stubs.scm",
    "src/driver/wasm_codegen_preview_stubs.scm",
    "src/driver/wasm_cc_stubs.scm",
)


def verify_stubs(root: pathlib.Path, rel_path: str) -> int:
    stubs_path = root / rel_path
    stubs_text = stubs_path.read_text(encoding="utf-8")
    stub_defs = re.findall(r"\(define\s+\(([^\s\)]+)([^\)]*)\)", stubs_text)
    if not stub_defs:
        print(f"[FAIL] No function stubs found in {rel_path}", file=sys.stderr)
        return 1

    excluded_names = {pathlib.Path(p).name for p in STUB_FILES}
    src_files = [
        p for p in (root / "src").rglob("*.scm") if p.name not in excluded_names
    ]
    src_cache = {p: p.read_text(encoding="utf-8", errors="ignore") for p in src_files}

    errors = 0
    for name, args in stub_defs:
        stub_arity = len(args.split())
        pat = re.compile(r"\(define\s+\(" + re.escape(name) + r"(?=[\s\)])([^\)]*)\)")
        hits = []
        for p, text in src_cache.items():
            for m in pat.finditer(text):
                real_arity = len(m.group(1).split())
                hits.append((p.relative_to(root), real_arity))
        if not hits:
            print(f"[FAIL] Stub '{name}' in {rel_path} has no real definition in src/", file=sys.stderr)
            errors += 1
        elif any(ra != stub_arity for _, ra in hits):
            print(
                f"[FAIL] Arity mismatch for '{name}' in {rel_path}: stub={stub_arity}, real={hits}",
                file=sys.stderr,
            )
            errors += 1

    if errors == 0:
        print(f"[PASS] All {len(stub_defs)} {pathlib.Path(rel_path).name} signatures match src/.")
    return errors


def verify_slim_pipeline_passes(root: pathlib.Path) -> int:
    pipeline_path = root / "src/backends/wasm/170d_wasm_pipeline.scm"
    text = pipeline_path.read_text(encoding="utf-8")
    m = re.search(
        r"\(define\s+\(wasm-pipeline-slim-compile-to-lir\b.*?\n\s+\(lower-managed-dialect\s+\w+\)\)",
        text,
        re.DOTALL,
    )
    if not m:
        print("[FAIL] Could not locate wasm-pipeline-slim-compile-to-lir body", file=sys.stderr)
        return 1

    body = m.group(0)
    pass_calls = sorted(
        {
            fn
            for fn in re.findall(r"\(([a-z][a-z0-9_-]*)\s+\w+\)", body)
            if fn not in {"define", "let*", "desugar-fn"}
        }
    )
    src_texts = "\n".join(
        p.read_text(encoding="utf-8", errors="ignore") for p in (root / "src").rglob("*.scm")
    )
    errors = 0
    for fn in pass_calls:
        if not re.search(r"\(define\s+\(" + re.escape(fn) + r"\b", src_texts):
            print(f"[FAIL] Slim pipeline pass '{fn}' not defined in src/", file=sys.stderr)
            errors += 1

    if errors == 0:
        print(f"[PASS] All {len(pass_calls)} slim pipeline passes verified in src/.")
    return errors


def main() -> int:
    root = pathlib.Path(__file__).resolve().parent.parent
    errs = sum(verify_stubs(root, rel) for rel in STUB_FILES) + verify_slim_pipeline_passes(root)
    return 1 if errs else 0


if __name__ == "__main__":
    raise SystemExit(main())
