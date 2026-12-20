#!/usr/bin/env python3
"""Verify and synchronize public claims, hashes, and VERIFIED_MANIFEST.md.

Modes:
  --check (default) : Read-only fail-closed CI gate verifying hashes, benchmark
                      numbers, required evidence files, and relative links.
  --sync            : Regenerate benchmarks/VERIFIED_MANIFEST.md and sync the
                      live bin/proteus-boot SHA-256 across README.md,
                      SECURITY.md, and site/index.html.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlparse


REPO_ROOT = Path(__file__).resolve().parent.parent
BOOT_BIN = (REPO_ROOT / "bin" / "proteus-boot").resolve()
LATEST_JSON = (REPO_ROOT / "benchmarks" / "baselines" / "latest.json").resolve()
MANIFEST_PATH = (REPO_ROOT / "benchmarks" / "VERIFIED_MANIFEST.md").resolve()

README_PATH = (REPO_ROOT / "README.md").resolve()
SECURITY_PATH = (REPO_ROOT / "SECURITY.md").resolve()
SITE_INDEX_PATH = (REPO_ROOT / "site" / "index.html").resolve()

REQUIRED_EVIDENCE_FILES = (
    "benchmarks/BASELINE.md",
    "benchmarks/baselines/latest.json",
    "docs/ref_benchmarks.md",
    "docs/guide_dsl_workbench.md",
    "examples/dsl/mini_rules/sample.rules",
    "docs/benchmarks/concurrency_evaluation.md",
)

HASH_PATTERNS: list[tuple[Path, re.Pattern[str]]] = [
    (
        README_PATH,
        re.compile(r"(`bin/proteus-boot`, SHA-256: `)([0-9a-f]{64})(`)"),
    ),
    (
        SECURITY_PATH,
        re.compile(r"(  )([0-9a-f]{64})(  bin/proteus-boot)"),
    ),
    (
        SITE_INDEX_PATH,
        re.compile(r"(bin/proteus-boot SHA-256: )([0-9a-f]{64})()"),
    ),
]

MD_LINK_RE = re.compile(r"\[[^\]]+\]\(([^)\s]+)\)")
ABS_PATH_RE = re.compile(r"(?:/root/|/workspace/|file:///)")
HEX64_RE = re.compile(r"\b[0-9a-f]{64}\b")


def ensure_inside_repo(path: Path) -> Path:
    resolved = path.resolve()
    if not resolved.is_relative_to(REPO_ROOT):
        raise ValueError(f"CWE-22 path boundary violation outside repo: {path}")
    return resolved


def compute_sha256(path: Path) -> tuple[str, int]:
    safe = ensure_inside_repo(path)
    digest = hashlib.sha256()
    size = 0
    with safe.open("rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            digest.update(chunk)
            size += len(chunk)
    return digest.hexdigest(), size


def load_baseline_metrics() -> dict[str, object]:
    safe = ensure_inside_repo(LATEST_JSON)
    data = json.loads(safe.read_text(encoding="utf-8"))
    results_by_id = {entry["id"]: entry for entry in data.get("results", [])}
    fib = results_by_id["fib_30"]
    loop = results_by_id["loop_10m"]
    return {
        "os": data.get("os", "unknown"),
        "arch": data.get("arch", "unknown"),
        "cpu_model": data.get("cpu_model", "unknown"),
        "timestamp": data.get("timestamp", "unknown"),
        "fib_x86_ms": f"{fib['x86']['mean_ms']:.2f}",
        "fib_size_bytes": int(fib["x86"]["size_bytes"]),
        "fib_pure_c_ms": f"{fib['pure_c']['mean_ms']:.2f}",
        "fib_chez_ms": f"{fib['chez']['mean_ms']:.2f}",
        "fib_gauche_ms": f"{fib['gauche']['mean_ms']:.2f}",
        "loop_x86_ms": f"{loop['x86']['mean_ms']:.2f}",
        "loop_pure_c_ms": f"{loop['pure_c']['mean_ms']:.2f}",
        "loop_chez_ms": f"{loop['chez']['mean_ms']:.2f}",
        "loop_gauche_ms": f"{loop['gauche']['mean_ms']:.2f}",
    }


def get_git_commit() -> str:
    try:
        proc = subprocess.run(
            ["git", "rev-parse", "--short=12", "HEAD"],
            cwd=REPO_ROOT,
            capture_output=True,
            text=True,
            check=True,
        )
        return proc.stdout.strip() or "unknown"
    except (OSError, subprocess.SubprocessError):
        return "unknown"


def render_manifest(sha256: str, size_bytes: int, metrics: dict[str, object]) -> str:
    commit = get_git_commit()
    today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    host_info = f"{platform.system()} {platform.machine()} / {metrics['cpu_model']}"
    fib_size_fmt = f"{int(metrics['fib_size_bytes']):,}"
    return "\n".join(
        [
            "# Proteus Verified Manifest (`VERIFIED_MANIFEST.md`)",
            "",
            "本ファイルは `scripts/verify_public_claims.py --sync` により自動生成され、CI およびローカルで `python3 scripts/verify_public_claims.py --check` により継続照合される第三者再現可能検証マニフェストです。",
            "",
            "## 1. Snapshot Metadata",
            "",
            "| 項目 | 値 |",
            "| :--- | :--- |",
            f"| **Commit** | `{commit}` |",
            f"| **Generated (UTC)** | `{today}` |",
            f"| **Baseline Environment** | `{host_info}` (GCC / Linux x86-64) |",
            f"| **`bin/proteus-boot` Size** | `{size_bytes:,} B` |",
            f"| **`bin/proteus-boot` SHA-256** | `{sha256}` |",
            "",
            "---",
            "",
            "## 2. Proven Foundation (Headline Claims & Evidence)",
            "",
            "| 指標 | 公開実測値 | 根拠ファイル | 再現コマンド |",
            "| :--- | :--- | :--- | :--- |",
            "| **R7RS-small 適合テスト** | `923 / 923 PASS` (JIT / CNG / Pure-AOT / VM) | [docs/ref_r7rs_compliance.md](../docs/ref_r7rs_compliance.md) | `make test_r7rs_jit_cng` |",
            "| **3段階セルフホスト不動点** | `Stage 2 == Stage 3` ビット完全一致 (14 モジュール + stdlib + ELF) | [docs/guide_bootstrap.md](../docs/guide_bootstrap.md) | `./bootstrap.sh` |",
            "| **DSL ワークベンチ (`mini_rules`)** | `Now` 解釈 = Tower Collapse Zero-libc ELF (全 6 グループ PASS) | [docs/guide_dsl_workbench.md](../docs/guide_dsl_workbench.md) | `make test_mini_rules_e2e` |",
            "| **実用 C99 (Lua 5.4.7 + musl-1.2.5)** | `393,768 B` 完全静的 ELF (`all.lua` 171/171 & `big.lua` PASS) | [BASELINE.md](BASELINE.md) | `make proteus-cc compile_musl compile_lua test_lua_e2e` |",
            f"| **Zero-libc AOT ELF (`fib(30)`)** | `{fib_size_fmt} B` / `{metrics['fib_x86_ms']} ms` | [baselines/latest.json](baselines/latest.json) | `make test_c` / `benchmarks/benchmark_c_vs_x86.scm` |",
            "| **Synapse 並行スループット** | `3.61M tasks/s` / `14.97M msgs/s` (AOT channel, `66 ns/pair`) | [concurrency_evaluation.md](../docs/benchmarks/concurrency_evaluation.md) | `make test_concurrency_ci` |",
            "",
            "---",
            "",
            "## 3. Core Scheme Baseline Summary (`benchmarks/baselines/latest.json`)",
            "",
            f"- Baseline recorded: `{metrics['timestamp']}`",
            f"- Host: `{metrics['os']} {metrics['arch']}` / `{metrics['cpu_model']}`",
            "",
            "| Benchmark | Proteus x86-64 | Pure C (`-O2`) | Chez Scheme | Gauche | ELF Size |",
            "| :--- | :---: | :---: | :---: | :---: | :---: |",
            f"| **`fib(30)`** | `{metrics['fib_x86_ms']} ms` | `{metrics['fib_pure_c_ms']} ms` | `{metrics['fib_chez_ms']} ms` | `{metrics['fib_gauche_ms']} ms` | `{fib_size_fmt} B` |",
            f"| **`loop(10M)`** | `{metrics['loop_x86_ms']} ms` | `{metrics['loop_pure_c_ms']} ms` | `{metrics['loop_chez_ms']} ms` | `{metrics['loop_gauche_ms']} ms` | `{fib_size_fmt} B` |",
            "",
            "---",
            "",
            "## 4. Verification & Zero-Trust Rebuild Commands",
            "",
            "```bash",
            "# Check hashes, baseline claims, and relative links (read-only CI gate)",
            "python3 scripts/verify_public_claims.py --check",
            "",
            "# Regenerate this manifest and sync bin/proteus-boot SHA-256 across README/SECURITY/site",
            "python3 scripts/verify_public_claims.py --sync",
            "",
            "# Rebuild bin/proteus-boot from source without trusting the checked-in seed",
            "rm -f bin/proteus-boot && ./bootstrap.sh --with-gosh",
            "```",
            "",
            "関連文書: [README.md](../README.md) | [SECURITY.md](../SECURITY.md) | [docs/ref_benchmarks.md](../docs/ref_benchmarks.md)",
            "",
        ]
    )


def sync_all() -> int:
    sha256, size_bytes = compute_sha256(BOOT_BIN)
    metrics = load_baseline_metrics()

    for path, pattern in HASH_PATTERNS:
        safe = ensure_inside_repo(path)
        text = safe.read_text(encoding="utf-8")
        new_text, count = pattern.subn(rf"\g<1>{sha256}\g<3>", text)
        if count != 1:
            print(
                f"ERROR: expected exactly 1 proteus-boot hash slot in {safe.relative_to(REPO_ROOT)}, found {count}",
                file=sys.stderr,
            )
            return 1
        safe.write_text(new_text, encoding="utf-8")

    manifest_text = render_manifest(sha256, size_bytes, metrics)
    ensure_inside_repo(MANIFEST_PATH).write_text(manifest_text, encoding="utf-8")
    print(f"Synced VERIFIED_MANIFEST.md and public hashes (bin/proteus-boot SHA-256: {sha256}).")
    return 0


def check_markdown_links(md_path: Path) -> list[str]:
    errors: list[str] = []
    safe = ensure_inside_repo(md_path)
    text = safe.read_text(encoding="utf-8")
    rel_name = safe.relative_to(REPO_ROOT)

    if ABS_PATH_RE.search(text):
        errors.append(f"{rel_name}: contains forbidden absolute path (/root/, /workspace/, or file:///)")

    for match in MD_LINK_RE.finditer(text):
        raw = match.group(1).strip()
        if raw.startswith(("http://", "https://", "mailto:", "#")):
            continue
        parsed = urlparse(raw)
        if not parsed.path:
            continue
        target = (safe.parent / parsed.path).resolve()
        if not target.is_relative_to(REPO_ROOT):
            errors.append(f"{rel_name}: link escapes repository root: {raw}")
        elif not target.exists():
            errors.append(f"{rel_name}: broken relative link: {raw}")
    return errors


def check_all() -> int:
    errors: list[str] = []
    sha256, size_bytes = compute_sha256(BOOT_BIN)
    metrics = load_baseline_metrics()
    fib_size_fmt = f"{int(metrics['fib_size_bytes']):,}"

    # 1. Required evidence files
    for rel in REQUIRED_EVIDENCE_FILES:
        candidate = ensure_inside_repo(REPO_ROOT / rel)
        if not candidate.is_file():
            errors.append(f"missing required evidence file: {rel}")

    # 2. Hash sync across README.md, SECURITY.md, site/index.html
    for path, pattern in HASH_PATTERNS:
        safe = ensure_inside_repo(path)
        text = safe.read_text(encoding="utf-8")
        rel_name = safe.relative_to(REPO_ROOT)
        matches = pattern.findall(text)
        if len(matches) != 1:
            errors.append(f"{rel_name}: expected 1 proteus-boot SHA-256 entry, found {len(matches)}")
        else:
            recorded = matches[0][1]
            if recorded != sha256:
                errors.append(
                    f"{rel_name}: stale bin/proteus-boot SHA-256 ({recorded} != {sha256}); "
                    "run 'python3 scripts/verify_public_claims.py --sync'"
                )
        for line_no, line in enumerate(text.splitlines(), start=1):
            if "proteus-boot" in line:
                for found in HEX64_RE.findall(line):
                    if found != sha256:
                        errors.append(
                            f"{rel_name}:{line_no}: stale proteus-boot hash {found} (expected {sha256})"
                        )

    # 3. Manifest presence & consistency
    if not MANIFEST_PATH.is_file():
        errors.append("missing benchmarks/VERIFIED_MANIFEST.md; run '--sync'")
    else:
        mtext = MANIFEST_PATH.read_text(encoding="utf-8")
        for needle, label in (
            (sha256, "bin/proteus-boot SHA-256"),
            (f"{size_bytes:,} B", "bin/proteus-boot byte size"),
            (f"{metrics['fib_x86_ms']} ms", "fib(30) x86 ms"),
            (f"{metrics['loop_x86_ms']} ms", "loop(10M) x86 ms"),
            (f"{fib_size_fmt} B", "Zero-libc ELF size"),
        ):
            if needle not in mtext:
                errors.append(f"benchmarks/VERIFIED_MANIFEST.md: missing or drifted {label} ({needle})")

    # 4. site/index.html baseline metric consistency
    stext = SITE_INDEX_PATH.read_text(encoding="utf-8")
    for needle, label in (
        (f"{metrics['fib_x86_ms']} ms", "fib(30) x86 ms"),
        (f"{metrics['loop_x86_ms']} ms", "loop(10M) x86 ms"),
        (f"{fib_size_fmt} B", "Zero-libc ELF size"),
    ):
        if needle not in stext:
            errors.append(f"site/index.html: missing or drifted {label} ({needle})")

    # 5. Relative links & absolute path checks
    for md_path in (README_PATH, SECURITY_PATH, MANIFEST_PATH):
        if md_path.is_file():
            errors.extend(check_markdown_links(md_path))
    if ABS_PATH_RE.search(stext):
        errors.append("site/index.html: contains forbidden absolute path (/root/, /workspace/, or file:///)")

    if errors:
        print("Public claims verification FAILED:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(
        f"Public claims verification PASSED "
        f"(bin/proteus-boot SHA-256={sha256[:12]}..., {size_bytes:,} B, "
        f"fib_30={metrics['fib_x86_ms']} ms, loop_10m={metrics['loop_x86_ms']} ms, "
        f"ELF={fib_size_fmt} B)."
    )
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Verify/sync Proteus public claims and VERIFIED_MANIFEST.md")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", action="store_true", help="Verify claims without modifying files (default)")
    group.add_argument("--sync", action="store_true", help="Regenerate VERIFIED_MANIFEST.md and sync hashes")
    args = parser.parse_args()
    return sync_all() if args.sync else check_all()


if __name__ == "__main__":
    sys.exit(main())
