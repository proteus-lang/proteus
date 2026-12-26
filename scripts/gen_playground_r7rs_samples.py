#!/usr/bin/env python3
"""Generate deterministic Playground R7RS conformance sample assets from SSOT.

Reads tests/r7rs/r7rs_tests.scm (never modified) and emits:
  - site/playground-assets/r7rs_aot_sample.scm  (VM + Wasm32 AOT compatible, 0 fail)
  - site/playground-assets/r7rs_full_sample.scm (All 19 browser-runnable sections, VM)

Preserves the verbatim Chibi-Scheme 3-Clause BSD license header in both outputs.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SSOT_PATH = REPO_ROOT / "tests" / "r7rs" / "r7rs_tests.scm"
DEFAULT_OUT_DIR = REPO_ROOT / "site" / "playground-assets"

# Sections extracted verbatim from tests/r7rs/r7rs_tests.scm for the dual VM + Wasm32 AOT sample.
# All sections use only (scheme base) and (scheme write) (strictly inside the #1261 AOT allowlist).
AOT_SECTIONS = (
    "4.1 Primitive expression types",
    "6.1 Equivalence Predicates",
    "6.3 Booleans",
    "6.4 Lists",
    "6.5 Symbols",
    "6.8 Vectors",
    "6.9 Bytevectors",
)

# Excluded from the single-shot browser full sample because it intentionally stresses
# massive bignum fuel limits (still verified separately by tests/backend/test_playground_r7rs_wasm.sh).
FULL_OMITTED_SECTIONS = ("6.2 Numbers",)

HARNESS_CODE = """(define *pass* 0)
(define *fail* 0)
(define (test-begin . o)
  (when (pair? o)
    (display "=== ")
    (display (car o))
    (display " ===")
    (newline)))
(define (test-end . o)
  (display *pass*)
  (display " passed, ")
  (display *fail*)
  (display " failed")
  (newline))
(define (%test-equal? a b)
  (or (equal? a b)
      (and (number? a) (number? b)
           (inexact? a) (inexact? b)
           (real? a) (real? b)
           (finite? a) (finite? b)
           (not (and (= a 0) (= b 0)))
           (<= (abs (- a b)) 0.001))))
(define-syntax test
  (syntax-rules ()
    ((test expected expr)
     (guard (e (else
                (set! *fail* (+ *fail* 1))
                (display "FAIL-ERR: ") (write (quote expr))
                (display " => ") (write e) (newline)))
       (let ((exp expected) (res expr))
         (if (%test-equal? res exp)
             (set! *pass* (+ *pass* 1))
             (begin
               (set! *fail* (+ *fail* 1))
               (display "FAIL: ") (write (quote expr))
               (display " exp=") (write exp) (display " got=") (write res) (newline))))))
    ((test name expected expr)
     (test expected expr))))
(define-syntax test-assert
  (syntax-rules ()
    ((test-assert expr) (test #t (if expr #t #f)))
    ((test-assert name expr) (test #t (if expr #t #f)))))
(define-syntax test-values
  (syntax-rules ()
    ((test-values expected expr)
     (test (call-with-values (lambda () expected) list)
           (call-with-values (lambda () expr) list)))))
(define-syntax test-error
  (syntax-rules ()
    ((test-error expr)
     (guard (e (else (set! *pass* (+ *pass* 1))))
       expr
       (set! *fail* (+ *fail* 1))
       (display "FAIL-NOERR: ") (write (quote expr)) (newline)))))
"""


def extract_license_header(src: str) -> str:
    marker = ";; -*- coding: utf-8 -*-"
    idx = src.find(marker)
    if idx < 0:
        raise ValueError(f"Could not find license header boundary '{marker}' in {SSOT_PATH}")
    return src[:idx].rstrip() + "\n"


def extract_import_form(src: str) -> str:
    idx = src.find("(import ")
    if idx < 0:
        idx = src.find("(import\n")
    if idx < 0:
        raise ValueError(f"Could not find top-level (import ...) form in {SSOT_PATH}")
    depth = 0
    in_str = False
    in_comment = False
    esc = False
    for i in range(idx, len(src)):
        ch = src[i]
        if in_comment:
            if ch == "\n":
                in_comment = False
            continue
        if in_str:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            continue
        if ch == ";":
            in_comment = True
        elif ch == '"':
            in_str = True
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0:
                return src[idx : i + 1].rstrip() + "\n"
    raise ValueError(f"Unbalanced (import ...) form in {SSOT_PATH}")


def extract_sections(src: str) -> list[tuple[str, str]]:
    re_begin = re.compile(r'\(test-begin\s+"([^"]+)"\)')
    starts = [(m.group(1), m.start()) for m in re_begin.finditer(src)]
    named = [(name, idx) for name, idx in starts if name != "R7RS"]
    last_end = src.rfind("(test-end)")
    if last_end < 0:
        raise ValueError(f"Could not find final (test-end) in {SSOT_PATH}")
    out: list[tuple[str, str]] = []
    for i, (name, start_idx) in enumerate(named):
        end_idx = named[i + 1][1] if i + 1 < len(named) else last_end
        body = src[start_idx:end_idx].rstrip()
        body = re.sub(r"\(test-end\)\s*$", "", body).rstrip()
        out.append((name, body))
    return out


def build_sample_texts(ssot_path: Path = SSOT_PATH) -> tuple[dict[str, str], dict[str, dict]]:
    src = ssot_path.read_text(encoding="utf-8")
    license_hdr = extract_license_header(src)
    orig_import = extract_import_form(src)
    sections = extract_sections(src)
    sec_map = dict(sections)

    missing = [s for s in AOT_SECTIONS if s not in sec_map]
    if missing:
        raise ValueError(f"Missing AOT section(s) in {ssot_path}: {missing}")

    aot_note = (
        ";; -------------------------------------------------------------------------\n"
        ";; Generated by scripts/gen_playground_r7rs_samples.py from\n"
        ";; tests/r7rs/r7rs_tests.scm (Issue #1267). Runs on BOTH proteus-vm.wasm\n"
        ";; and proteus-compiler.wasm (Wasm32 AOT, 0 failed).\n"
        ";; -------------------------------------------------------------------------\n"
    )
    aot_body = "\n\n".join(sec_map[s] for s in AOT_SECTIONS)
    aot_text = (
        f"{license_hdr}\n"
        f"{aot_note}\n"
        "(import (scheme base) (scheme write))\n\n"
        f"{HARNESS_CODE}\n"
        f"{aot_body}\n\n"
        "(test-end)\n"
        "0\n"
    )

    full_sections = [(name, body) for name, body in sections if name not in FULL_OMITTED_SECTIONS]
    full_note = (
        ";; -------------------------------------------------------------------------\n"
        ";; Generated by scripts/gen_playground_r7rs_samples.py from\n"
        ";; tests/r7rs/r7rs_tests.scm (Issue #1267). Contains all 19 browser-runnable\n"
        ";; R7RS sections for proteus-vm.wasm.\n"
        ";; Note: '6.2 Numbers' is omitted from the one-shot browser bundle because\n"
        ";; it intentionally stresses large-bignum fuel bounds; it remains verified\n"
        ";; by tests/backend/test_playground_r7rs_wasm.sh.\n"
        ";; -------------------------------------------------------------------------\n"
    )
    full_body = "\n\n".join(body for _, body in full_sections)
    full_text = (
        f"{license_hdr}\n"
        f"{full_note}\n"
        f"{orig_import}\n"
        f"{HARNESS_CODE}\n"
        f"{full_body}\n\n"
        "(test-end)\n"
    )

    texts = {
        "r7rs_aot_sample.scm": aot_text,
        "r7rs_full_sample.scm": full_text,
    }
    meta = {
        "aot": {
            "path": "playground-assets/r7rs_aot_sample.scm",
            "bytes": len(aot_text.encode("utf-8")),
            "sha256": hashlib.sha256(aot_text.encode("utf-8")).hexdigest(),
            "sections": len(AOT_SECTIONS),
            "defaultFuel": 200000,
        },
        "full": {
            "path": "playground-assets/r7rs_full_sample.scm",
            "bytes": len(full_text.encode("utf-8")),
            "sha256": hashlib.sha256(full_text.encode("utf-8")).hexdigest(),
            "sections": len(full_sections),
            "defaultFuel": 2000000,
        },
    }
    return texts, meta


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate or verify Playground R7RS samples from SSOT.")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--write", action="store_true", help="Write sample files to --out-dir and print manifest JSON.")
    group.add_argument("--check", action="store_true", help="Verify generated files match SSOT byte-for-byte.")
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR, help="Output directory (default: site/playground-assets)")
    args = parser.parse_args(argv)

    texts, meta = build_sample_texts(SSOT_PATH)
    out_dir = args.out_dir.resolve()

    if args.write:
        out_dir.mkdir(parents=True, exist_ok=True)
        for fname, content in texts.items():
            (out_dir / fname).write_text(content, encoding="utf-8", newline="\n")
        print(json.dumps(meta, indent=2))
        return 0

    errors: list[str] = []
    for fname, expected in texts.items():
        path = out_dir / fname
        if not path.is_file():
            errors.append(f"missing generated sample: {path}")
            continue
        actual = path.read_text(encoding="utf-8")
        if actual != expected:
            errors.append(f"out-of-date generated sample: {path} (re-run scripts/gen_playground_r7rs_samples.py --write)")
        if "3-Clause BSD License" not in actual or "Copyright (c) 2009-2021 Alex Shinn" not in actual:
            errors.append(f"missing 3-Clause BSD license header in: {path}")
    if errors:
        for e in errors:
            print(f"FAIL: {e}", file=sys.stderr)
        return 1
    print(
        f"OK: R7RS samples match SSOT ({meta['aot']['bytes']} B / {meta['aot']['sections']} sections AOT, "
        f"{meta['full']['bytes']} B / {meta['full']['sections']} sections full)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
