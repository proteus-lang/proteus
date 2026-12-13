#!/usr/bin/env python3
"""Compile and run emitted Proteus C99 backend test cases natively on Windows (or via runner)."""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path


WINDOWS_GCC_CANDIDATE_DIRS = (
    r"C:\msys64\mingw64\bin",
    r"C:\msys64\ucrt64\bin",
    r"C:\ProgramData\mingw64\mingw64\bin",
    r"C:\mingw64\bin",
)

TEST_CASES = (
    ("01_arith.c", "integer arithmetic", "1", "exact", "120"),
    ("02_bool_true.c", "boolean true", "1", "exact", "#t"),
    ("03_bool_false.c", "boolean false", "1", "exact", "#f"),
    ("04_pairs.c", "pairs and lists", "1", "exact", "2"),
    ("05_closures.c", "closures", "1", "exact", "20"),
    ("06_factorial.c", "recursion factorial", "1", "exact", "720"),
    ("07_string_ref.c", "string indexing", "1", "exact", r"#\W"),
    ("08_write_string.c", "standard output write-string", "0", "contains", "Hello_Windows_Proteus"),
    ("09_gc_alloc.c", "heap allocation and GC", "1", "exact", "1"),
)


def resolve_compiler(cc: str, env: dict[str, str]) -> str:
    """Locate C compiler on PATH or well-known Windows MinGW installation paths."""
    found = shutil.which(cc, path=env.get("PATH"))
    if found:
        return found

    if os.name == "nt" and cc in ("gcc", "gcc.exe"):
        for candidate_dir in WINDOWS_GCC_CANDIDATE_DIRS:
            candidate_exe = Path(candidate_dir) / "gcc.exe"
            if candidate_exe.is_file():
                env["PATH"] = f"{candidate_dir}{os.pathsep}{env.get('PATH', '')}"
                return str(candidate_exe)

    raise FileNotFoundError(f"C compiler '{cc}' not found in PATH or standard Windows MinGW directories")


def filter_output(stdout: str, runner: str) -> str:
    """Filter Wine diagnostic noise when running cross-compiled binaries via wine64."""
    if not runner or "wine" not in Path(runner).name.lower():
        return stdout.strip()
    lines = [
        line
        for line in stdout.splitlines()
        if not (line.startswith("wine:") or "fixme:" in line or "err:" in line)
    ]
    return "\n".join(lines).strip()


def run_suite(cases_dir: Path, cc: str, runner: str) -> int:
    cases_root = cases_dir.resolve()
    if not cases_root.is_dir():
        print(f"[FAIL] Cases directory not found: {cases_root}", file=sys.stderr)
        return 1

    env = os.environ.copy()
    try:
        compiler_path = resolve_compiler(cc, env)
    except FileNotFoundError as exc:
        print(f"[FAIL] {exc}", file=sys.stderr)
        return 1

    ver = subprocess.run([compiler_path, "--version"], env=env, capture_output=True, text=True, check=False)
    first_line = ver.stdout.splitlines()[0] if ver.stdout else compiler_path
    print(f"=== Proteus Native Windows C99 Tests ({first_line}) ===")

    passed = 0
    failed = 0

    for filename, label, print_result, match_mode, expected in TEST_CASES:
        c_path = (cases_root / filename).resolve()
        if not c_path.is_relative_to(cases_root):
            print(f"[FAIL] CWE-22 path boundary violation: {filename}", file=sys.stderr)
            failed += 1
            continue
        if not c_path.is_file():
            print(f"[FAIL] {label}: missing emitted C file {c_path}", file=sys.stderr)
            failed += 1
            continue

        exe_path = c_path.with_suffix(".exe")
        try:
            compile_cmd = [
                compiler_path,
                "-O2",
                "-Wall",
                "-Wextra",
                "-Werror",
                str(c_path),
                "-o",
                str(exe_path),
            ]
            compile_proc = subprocess.run(compile_cmd, env=env, capture_output=True, text=True, check=False)
            if compile_proc.returncode != 0 or not exe_path.is_file():
                print(f"[FAIL] {label}: MinGW GCC compilation failed (rc={compile_proc.returncode})", file=sys.stderr)
                if compile_proc.stdout:
                    print(compile_proc.stdout, file=sys.stderr)
                if compile_proc.stderr:
                    print(compile_proc.stderr, file=sys.stderr)
                failed += 1
                continue

            run_env = env.copy()
            run_env["PROTEUS_PRINT_RESULT"] = print_result
            if runner and "wine" in Path(runner).name.lower():
                run_env["WINEDEBUG"] = "-all"

            run_cmd = [runner, str(exe_path)] if runner else [str(exe_path)]
            run_proc = subprocess.run(
                run_cmd,
                env=run_env,
                capture_output=True,
                text=True,
                timeout=30,
                check=False,
            )
            actual = filter_output(run_proc.stdout, runner)

            if run_proc.returncode != 0:
                print(
                    f"[FAIL] {label}: executable exited with rc={run_proc.returncode} (stdout={actual!r}, stderr={run_proc.stderr.strip()!r})",
                    file=sys.stderr,
                )
                failed += 1
                continue

            ok = (actual == expected) if match_mode == "exact" else (expected in actual)
            if not ok:
                print(
                    f"[FAIL] {label}: expected {expected!r} ({match_mode}), got {actual!r}",
                    file=sys.stderr,
                )
                failed += 1
                continue

            print(f"  [PASS] {label} -> {actual!r}")
            passed += 1
        finally:
            exe_path.unlink(missing_ok=True)

    print(f"=== Result: {passed}/{len(TEST_CASES)} passed, {failed} failed ===")
    return 0 if failed == 0 else 1


def main() -> int:
    parser = argparse.ArgumentParser(description="Compile and run emitted Proteus C99 Windows test cases.")
    parser.add_argument("cases_dir", type=Path, help="Directory containing emitted 01_arith.c .. 09_gc_alloc.c")
    parser.add_argument("--cc", default="gcc", help="MinGW GCC executable or path (default: gcc)")
    parser.add_argument("--runner", default="", help="Optional wrapper runner such as wine64")
    args = parser.parse_args()
    return run_suite(args.cases_dir, args.cc, args.runner)


if __name__ == "__main__":
    sys.exit(main())
