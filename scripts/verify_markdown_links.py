#!/usr/bin/env python3
"""Audit Markdown relative links and forbid absolute local paths (Issue #1313).

Enforces AGENTS.md Section 5 (Relative Link & Documentation Rules):
  - MD-ABS-001: Rejects /workspace/, /root/, and file:/// outside code blocks/spans.
  - MD-CWE-22:  Rejects relative links escaping the repository root.
  - MD-LINK-001: Rejects broken relative file/directory links.
  - CWE-59:     Uses os.walk(..., followlinks=False) and skips symlinks.
  - CWE-400:    Caps individual Markdown file size at 8 MiB.
  - CWE-1333:   Uses linear non-backtracking regexes only.

Modes:
  --check (default)  Audit active docs (README.md, SECURITY.md, docs/ excluding
                     docs/issues/closed/, benchmarks/, .agents/).
  --staged-closed    Additionally audit staged .md files under docs/issues/closed/.
  --include-closed   Audit all .md files including historical docs/issues/closed/.
  --paths ...        Audit only the explicitly provided file/directory paths.
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
import time
from pathlib import Path

MAX_FILE_BYTES = 8 * 1024 * 1024
ACTIVE_ROOT_FILES = ("README.md", "SECURITY.md")
ACTIVE_DIRS = ("docs", "benchmarks", ".agents")
CLOSED_ISSUES_PREFIX = "docs/issues/closed/"
IGNORE_MARKER = "<!-- link-audit-ignore -->"

# Linear, non-backtracking patterns (CWE-1333)
INLINE_CODE_RE = re.compile(r"`[^`]*`")
LINK_RE = re.compile(r'!?\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)')
ABS_PATH_RE = re.compile(r"(?:/root/|/workspace/|file:///)")


def _walk_md_files(base_dir: Path, repo_root: Path, include_closed: bool) -> list[Path]:
    found: list[Path] = []
    if not base_dir.exists() or base_dir.is_symlink():
        return found
    if base_dir.is_file():
        if base_dir.suffix.lower() == ".md":
            found.append(base_dir)
        return found
    for dirpath, dirnames, filenames in os.walk(base_dir, followlinks=False):
        dp = Path(dirpath)
        # Prune symlinks and optionally docs/issues/closed/
        kept_dirs: list[str] = []
        for d in sorted(dirnames):
            cand = dp / d
            if cand.is_symlink():
                continue
            if not include_closed and d == "closed" and dp.name == "issues":
                try:
                    rel = cand.resolve().relative_to(repo_root).as_posix() + "/"
                except (OSError, RuntimeError, ValueError):
                    continue
                if rel == CLOSED_ISSUES_PREFIX:
                    continue
            kept_dirs.append(d)
        dirnames[:] = kept_dirs
        for fname in sorted(filenames):
            if not fname.lower().endswith(".md"):
                continue
            fpath = dp / fname
            if fpath.is_symlink():
                continue
            found.append(fpath)
    return found


def _collect_staged_closed(repo_root: Path) -> list[Path]:
    try:
        proc = subprocess.run(
            ["git", "diff", "--cached", "--name-only", "--diff-filter=ACMR"],
            cwd=repo_root,
            capture_output=True,
            text=True,
            check=True,
        )
    except (OSError, subprocess.SubprocessError):
        return []
    out: list[Path] = []
    for line in proc.stdout.splitlines():
        rel = line.strip()
        if not rel or not rel.endswith(".md"):
            continue
        if not rel.startswith(CLOSED_ISSUES_PREFIX):
            continue
        cand = repo_root / rel
        if cand.exists() and not cand.is_symlink() and cand.is_file():
            out.append(cand)
    return out


def audit_file(
    md_file: Path,
    repo_root: Path,
    resolve_cache: dict[tuple[Path, str], tuple[str, str | None]] | None = None,
) -> list[tuple[str, int, str, str]]:
    """Return list of (rel_path, lineno, code, message)."""
    errors: list[tuple[str, int, str, str]] = []
    cache = resolve_cache if resolve_cache is not None else {}
    try:
        rel_str = md_file.resolve().relative_to(repo_root).as_posix()
    except (OSError, RuntimeError, ValueError):
        return [(str(md_file), 1, "MD-CWE-22", "file resolves outside repository root")]

    try:
        st = md_file.stat()
    except OSError as exc:
        return [(rel_str, 1, "MD-LINK-001", f"cannot stat file: {exc}")]

    if st.st_size > MAX_FILE_BYTES:
        return [(rel_str, 1, "MD-CWE-400", f"file exceeds {MAX_FILE_BYTES} bytes cap")]

    text = md_file.read_text(encoding="utf-8", errors="replace")
    in_fence = False
    fence_char = ""

    for lineno, line in enumerate(text.splitlines(), 1):
        stripped = line.lstrip()
        if stripped.startswith("```") or stripped.startswith("~~~"):
            ch = stripped[0]
            if not in_fence:
                in_fence = True
                fence_char = ch
            elif ch == fence_char:
                in_fence = False
                fence_char = ""
            continue
        if in_fence:
            continue
        if IGNORE_MARKER in line:
            continue

        no_code = INLINE_CODE_RE.sub("", line) if "`" in line else line

        if ("/root/" in no_code or "/workspace/" in no_code or "file:///" in no_code):
            abs_hit = ABS_PATH_RE.search(no_code)
            if abs_hit:
                errors.append(
                    (rel_str, lineno, "MD-ABS-001", f"forbidden absolute path '{abs_hit.group(0)}'")
                )

        if "](" not in no_code:
            continue

        for match in LINK_RE.finditer(no_code):
            raw = match.group(1)
            if raw.startswith(("http://", "https://", "mailto:", "#")):
                continue
            target = raw.split("#", 1)[0]
            if not target:
                continue
            key = (md_file.parent, target)
            cached = cache.get(key)
            if cached is None:
                try:
                    dest = (md_file.parent / target).resolve()
                except (OSError, RuntimeError) as exc:
                    cached = ("MD-CWE-22", f"cannot resolve '{raw}': {exc}")
                else:
                    if not dest.is_relative_to(repo_root):
                        cached = ("MD-CWE-22", f"link escapes repository root: '{raw}'")
                    elif not dest.exists():
                        cached = ("MD-LINK-001", f"broken relative link: '{raw}'")
                    else:
                        cached = ("OK", None)
                cache[key] = cached
            if cached[0] != "OK" and cached[1] is not None:
                errors.append((rel_str, lineno, cached[0], cached[1]))

    return errors


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Audit Markdown relative links and forbid absolute local paths."
    )
    parser.add_argument("--root", default=None, help="Repository root directory")
    parser.add_argument("--check", action="store_true", help="Audit active docs (default)")
    parser.add_argument(
        "--staged-closed",
        action="store_true",
        help="Also audit staged .md files under docs/issues/closed/",
    )
    parser.add_argument(
        "--include-closed",
        action="store_true",
        help="Include historical docs/issues/closed/ in scan",
    )
    parser.add_argument(
        "--paths",
        nargs="+",
        default=None,
        help="Explicit file or directory paths to audit",
    )
    parser.add_argument("-q", "--quiet", action="store_true", help="Quiet output on pass")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    t0 = time.monotonic()
    args = parse_args(sys.argv[1:] if argv is None else argv)
    default_root = Path(__file__).resolve().parent.parent
    repo_root = Path(args.root).resolve() if args.root else default_root

    targets: list[Path] = []
    seen: set[Path] = set()

    def add_file(p: Path) -> None:
        try:
            key = p.resolve()
        except (OSError, RuntimeError):
            key = p
        if key not in seen:
            seen.add(key)
            targets.append(p)

    if args.paths:
        for raw_p in args.paths:
            cand = Path(raw_p)
            if not cand.is_absolute():
                cand = repo_root / cand
            if not cand.exists():
                print(
                    f"{raw_p}:1: error[MD-LINK-001]: target path not found",
                    file=sys.stderr,
                )
                return 1
            for f in _walk_md_files(cand, repo_root, include_closed=True):
                add_file(f)
    else:
        for rf in ACTIVE_ROOT_FILES:
            cand = repo_root / rf
            if cand.is_file() and not cand.is_symlink():
                add_file(cand)
        for d in ACTIVE_DIRS:
            for f in _walk_md_files(repo_root / d, repo_root, include_closed=args.include_closed):
                add_file(f)
        if args.staged_closed and not args.include_closed:
            for f in _collect_staged_closed(repo_root):
                add_file(f)

    all_errors: list[tuple[str, int, str, str]] = []
    resolve_cache: dict[tuple[Path, str], tuple[str, str | None]] = {}
    for md_file in targets:
        all_errors.extend(audit_file(md_file, repo_root, resolve_cache))

    elapsed = time.monotonic() - t0
    if all_errors:
        for rel, ln, code, msg in all_errors:
            print(f"{rel}:{ln}: error[{code}]: {msg}", file=sys.stderr)
        print(
            f"[FAIL] Markdown link audit failed ({len(targets)} files, "
            f"{len(all_errors)} error(s), {elapsed:.3f}s).",
            file=sys.stderr,
        )
        return 1

    if not args.quiet:
        print(
            f"[PASS] Markdown link audit passed ({len(targets)} files, "
            f"0 errors, {elapsed:.3f}s)."
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
