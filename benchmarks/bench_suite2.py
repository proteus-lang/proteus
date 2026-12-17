#!/usr/bin/env python3
"""Reproducible Suite 2 Benchmark (compiler_driver_in.scm -> x86-64 assembly).

Matches the exact STAGE1_COMPILE_CMD + prepare_proteus_expanded_compiler
workflow used by bootstrap.sh / mk/build.mk (Issue #1091):
  1. Ensures build/compiler.scm, build/meta/compiler_env.sbi, and
     build/compiler_driver_in.scm are up to date via `make`.
  2. Refreshes build/compiler_r7rs_expanded.scm when missing or stale via
     tools/r7rs_define_macro_loader.scm.
  3. Runs warmup + timed trials across selected engines (`tiered`, `vm`,
     `cng`, and optional `gosh`), recording wall-clock median/mean/min/max
     and per-process Peak RSS (VmHWM / ru_maxrss KiB).
  4. Verifies generated assembly validity and SHA-256 parity across all
     succeeding engines.
  5. Runs an untimed `--stats` pass on `proteus --mode=tiered` to capture
     `[Tiered JIT Stats]` and `[Tiered JIT Rejects]` into build/bench_suite2/.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import statistics
import subprocess
import sys
import time
from typing import Dict, List, Optional


ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
BUILD_DIR = os.path.join(ROOT, "build")
SUITE2_BUILD = os.path.join(BUILD_DIR, "bench_suite2")
COMPILER_SCM = os.path.join(BUILD_DIR, "compiler.scm")
EXPANDED_SCM = os.path.join(BUILD_DIR, "compiler_r7rs_expanded.scm")
DRIVER_IN = os.path.join(BUILD_DIR, "compiler_driver_in.scm")
SBI_ENV = os.path.join(BUILD_DIR, "meta", "compiler_env.sbi")
LOADER_SCM = os.path.join(ROOT, "tools", "r7rs_define_macro_loader.scm")
PROTEUS_BIN = os.path.join(ROOT, "bin", "proteus")
PROTEUS_CNG_BIN = os.path.join(ROOT, "bin", "proteus-cng")
PROTEUS_VM_BIN = os.path.join(ROOT, "bin", "proteus-vm")
RESULTS_JSON = os.path.join(SUITE2_BUILD, "results.json")


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def ensure_suite2_inputs() -> None:
    os.makedirs(SUITE2_BUILD, exist_ok=True)
    subprocess.run(
        [
            "make",
            "-C",
            ROOT,
            "build/compiler.scm",
            "build/meta/compiler_env.sbi",
            "build/compiler_driver_in.scm",
        ],
        check=True,
    )
    need_expand = False
    if not os.path.exists(EXPANDED_SCM) or os.path.getsize(EXPANDED_SCM) == 0:
        need_expand = True
    else:
        exp_mtime = os.path.getmtime(EXPANDED_SCM)
        if os.path.getmtime(COMPILER_SCM) > exp_mtime or os.path.getmtime(LOADER_SCM) > exp_mtime:
            need_expand = True
    if need_expand:
        interp = PROTEUS_VM_BIN if os.path.exists(PROTEUS_VM_BIN) else PROTEUS_BIN
        tmp_path = EXPANDED_SCM + ".bench_tmp"
        env = dict(os.environ)
        env.update(
            {
                "PROTEUS_GC_PROFILE": "compiler",
                "PROTEUS_COMPILER_ARENA_MB": env.get("PROTEUS_COMPILER_ARENA_MB", "128"),
                "PROTEUS_VM_MAX_STACK": "524288",
                "PROTEUS_VM_FUEL": "unlimited",
                "PROTEUS_LOADER_COMPAT": "1",
                "PROTEUS_LOADER_DUMP": "1",
                "PROTEUS_LOADER_SILENT": "1",
                "PROTEUS_LOADER_TARGET": COMPILER_SCM,
            }
        )
        print(f"[PREP] Expanding {os.path.relpath(COMPILER_SCM, ROOT)} via {os.path.basename(interp)}...", flush=True)
        with open(tmp_path, "wb") as out_f:
            subprocess.run(
                [interp, "--max-stack", "524288", "--fuel", "unlimited", LOADER_SCM],
                cwd=ROOT,
                env=env,
                stdout=out_f,
                check=True,
            )
        os.replace(tmp_path, EXPANDED_SCM)


def run_process_timed(cmd: List[str], env: Dict[str, str], in_path: str, out_path: str, err_path: str) -> tuple[float, int]:
    t0 = time.perf_counter()
    with open(in_path, "rb") as fin, open(out_path, "wb") as fout, open(err_path, "wb") as ferr:
        proc = subprocess.Popen(
            cmd,
            cwd=ROOT,
            env=env,
            stdin=fin,
            stdout=fout,
            stderr=ferr,
            shell=False,
        )
        _, status, rusage = os.wait4(proc.pid, 0)
        elapsed = time.perf_counter() - t0
    rc = os.waitstatus_to_exitcode(status)
    if rc != 0:
        err_txt = open(err_path, "r", encoding="utf-8", errors="replace").read()
        raise RuntimeError(f"Command failed rc={rc}: {' '.join(cmd)}\n{err_txt}")
    return elapsed, int(rusage.ru_maxrss)


def validate_asm(asm_path: str) -> tuple[int, str]:
    size_bytes = os.path.getsize(asm_path)
    if size_bytes < 1024:
        raise RuntimeError(f"Assembly output unexpectedly small ({size_bytes} bytes): {asm_path}")
    with open(asm_path, "r", encoding="utf-8", errors="replace") as fh:
        head = fh.read(4096)
    if ".text" not in head and ".globl" not in head:
        raise RuntimeError(f"Output does not look like x86-64 assembly: {asm_path}")
    return size_bytes, sha256_file(asm_path)


def make_engine_spec(engine: str, tier1_th: int, cng_warm: bool) -> tuple[str, List[str], Dict[str, str]]:
    base_env = dict(os.environ)
    base_env["PROTEUS_GC_PROFILE"] = "compiler"
    base_env["PROTEUS_COMPILER_ARENA_MB"] = base_env.get("PROTEUS_COMPILER_ARENA_MB", "128")
    if engine == "tiered":
        env = dict(base_env)
        env["PROTEUS_CNG_PROFILE"] = "bootstrap"
        env["PROTEUS_VM_MAX_STACK"] = "524288"
        env["PROTEUS_VM_FUEL"] = "unlimited"
        cmd = [
            PROTEUS_BIN,
            "--mode=tiered",
            f"--tier1-threshold={tier1_th}",
            "--max-stack",
            "524288",
            "--fuel",
            "unlimited",
            EXPANDED_SCM,
        ]
        return f"Proteus --mode=tiered (th={tier1_th})", cmd, env
    if engine == "cng":
        env = dict(base_env)
        env["PROTEUS_CNG_PROFILE"] = "bootstrap"
        env["PROTEUS_CNG_WORKER_ARENA_MB"] = env.get("PROTEUS_CNG_WORKER_ARENA_MB", "1536")
        env["PROTEUS_VM_MAX_STACK"] = "524288"
        env["PROTEUS_VM_FUEL"] = "unlimited"
        cmd = [
            PROTEUS_CNG_BIN,
            "--cng-whole-module",
        ]
        if not cng_warm:
            cmd.append("--no-ucng-cache")
        cmd.extend(["--max-stack", "524288", "--fuel", "unlimited", EXPANDED_SCM])
        label = "Proteus --cng (warm .ucng)" if cng_warm else "Proteus --cng (cold --no-ucng-cache)"
        return label, cmd, env
    if engine == "vm":
        env = dict(base_env)
        env["PROTEUS_VM_MAX_STACK"] = "524288"
        env["PROTEUS_VM_FUEL"] = "unlimited"
        cmd = [
            PROTEUS_VM_BIN,
            "--max-stack",
            "524288",
            "--fuel",
            "unlimited",
            EXPANDED_SCM,
        ]
        return "Proteus --vm (proteus-vm)", cmd, env
    if engine == "gosh":
        gosh_bin = shutil.which("gosh")
        if not gosh_bin:
            raise RuntimeError("gosh binary not found in PATH")
        return (
            "Gauche (gosh)",
            [
                gosh_bin,
                "-usrfi.9",
                "-ugauche.uvector",
                "-ugauche.process",
                "-uscheme.file",
                "-uscheme.bitwise",
                "-uscheme.process-context",
                "-I",
                ROOT,
                COMPILER_SCM,
            ],
            dict(os.environ),
        )
    raise ValueError(f"Unsupported engine: {engine}")


def parse_stats_lines(err_text: str) -> Dict[str, object]:
    stats_line = ""
    rejects_line = ""
    for line in err_text.splitlines():
        if "[Tiered JIT Stats]" in line:
            stats_line = line.strip()
        elif "[Tiered JIT Rejects]" in line:
            rejects_line = line.strip()
    parsed: Dict[str, object] = {
        "stats_line": stats_line,
        "rejects_line": rejects_line,
        "stats": {},
        "rejects": {},
    }
    if stats_line:
        sdict: Dict[str, object] = {}
        for m in re.finditer(r"([A-Za-z0-9_-]+)=([^\s]+)", stats_line):
            k, v = m.group(1), m.group(2)
            sdict[k] = int(v) if v.isdigit() else v
        parsed["stats"] = sdict
    if rejects_line:
        rdict: Dict[str, int] = {}
        for m in re.finditer(r"([A-Za-z0-9_-]+)=([0-9]+)", rejects_line):
            rdict[m.group(1)] = int(m.group(2))
        parsed["rejects"] = rdict
    return parsed


def main() -> int:
    parser = argparse.ArgumentParser(description="Proteus Suite 2 Reproducible Benchmark (#1091)")
    parser.add_argument("--trials", type=int, default=5, help="Timed trials per engine (1..30, default 5)")
    parser.add_argument("--warmup", type=int, default=1, help="Warmup runs per engine (0..10, default 1)")
    parser.add_argument("--tier1-threshold", type=int, default=8192, help="Tier-1 threshold (default 8192, matching bootstrap.sh)")
    parser.add_argument(
        "--engines",
        type=str,
        default="tiered,vm,gosh",
        help="Comma-separated engines: tiered,vm,cng,gosh (cng requires proteus-cng --cng-whole-module support)",
    )
    parser.add_argument("--skip-gosh", action="store_true", help="Skip gosh baseline even if installed")
    parser.add_argument("--cng-warm", action="store_true", help="Allow .ucng auto-cache on proteus-cng instead of --no-ucng-cache")
    parser.add_argument("--continue-on-error", action="store_true", help="Record engine failure and continue remaining engines")
    parser.add_argument("--no-stats-pass", action="store_true", help="Skip untimed --mode=tiered --stats diagnostics pass")
    args = parser.parse_args()

    if args.trials < 1 or args.trials > 30:
        raise SystemExit("--trials must be between 1 and 30")
    if args.warmup < 0 or args.warmup > 10:
        raise SystemExit("--warmup must be between 0 and 10")
    if args.tier1_threshold < 1 or args.tier1_threshold > 1000000:
        raise SystemExit("--tier1-threshold must be between 1 and 1000000")

    engines = [e.strip() for e in args.engines.split(",") if e.strip()]
    if args.skip_gosh or shutil.which("gosh") is None:
        if "gosh" in engines and shutil.which("gosh") is None and not args.skip_gosh:
            print("[INFO] gosh not found in PATH; skipping gosh baseline.", flush=True)
        engines = [e for e in engines if e != "gosh"]
    for e in engines:
        if e not in ("tiered", "vm", "cng", "gosh"):
            raise SystemExit(f"Unsupported engine '{e}' (allowed: tiered, vm, cng, gosh)")

    ensure_suite2_inputs()
    print(
        f"[SUITE2] Input: {os.path.relpath(DRIVER_IN, ROOT)} ({os.path.getsize(DRIVER_IN)} B) | "
        f"trials={args.trials} warmup={args.warmup} tier1_threshold={args.tier1_threshold}",
        flush=True,
    )

    results: List[Dict[str, object]] = []
    for eng in engines:
        label, cmd, env = make_engine_spec(eng, args.tier1_threshold, args.cng_warm)
        out_s = os.path.join(SUITE2_BUILD, f"suite2_{eng}.s")
        err_f = os.path.join(SUITE2_BUILD, f"suite2_{eng}.err")
        print(f"\n[ENGINE] {label}", flush=True)
        try:
            for w in range(args.warmup):
                wt, wrss = run_process_timed(cmd, env, DRIVER_IN, out_s, err_f)
                print(f"  warmup {w + 1}/{args.warmup}: {wt:.3f}s (rss={wrss / 1024.0:.1f} MiB)", flush=True)
            times: List[float] = []
            rss_vals: List[int] = []
            for t in range(args.trials):
                dt, rss = run_process_timed(cmd, env, DRIVER_IN, out_s, err_f)
                times.append(dt)
                rss_vals.append(rss)
                print(f"  trial {t + 1}/{args.trials}: {dt:.3f}s (rss={rss / 1024.0:.1f} MiB)", flush=True)
            asm_bytes, asm_sha = validate_asm(out_s)
            results.append(
                {
                    "engine": eng,
                    "label": label,
                    "status": "ok",
                    "trials_s": [round(x, 4) for x in times],
                    "median_s": round(statistics.median(times), 4),
                    "mean_s": round(statistics.mean(times), 4),
                    "min_s": round(min(times), 4),
                    "max_s": round(max(times), 4),
                    "peak_rss_kib": max(rss_vals),
                    "asm_bytes": asm_bytes,
                    "asm_sha256": asm_sha,
                }
            )
        except Exception as exc:
            if not args.continue_on_error:
                raise
            print(f"  [ERROR] {label}: {exc}", flush=True)
            results.append(
                {
                    "engine": eng,
                    "label": label,
                    "status": "error",
                    "error": str(exc),
                }
            )

    by_eng = {r["engine"]: r for r in results}
    ok_results = [r for r in results if r.get("status") != "error"]
    if len(ok_results) >= 2:
        ref_sha = ok_results[0]["asm_sha256"]
        for r in ok_results[1:]:
            if r["asm_sha256"] != ref_sha:
                raise RuntimeError(
                    f"Assembly mismatch between {ok_results[0]['engine']} ({ref_sha}) "
                    f"and {r['engine']} ({r['asm_sha256']})"
                )
        names = " == ".join(str(r["engine"]) for r in ok_results)
        print(f"\n[PARITY] PASS: {names} assembly SHA-256 ({str(ref_sha)[:16]}...)", flush=True)

    stats_summary: Dict[str, object] = {}
    if by_eng.get("tiered", {}).get("status") == "ok" and not args.no_stats_pass:
        _, t_cmd, t_env = make_engine_spec("tiered", args.tier1_threshold, False)
        stats_cmd = [t_cmd[0], t_cmd[1], "--stats"] + t_cmd[2:]
        out_stats_s = os.path.join(SUITE2_BUILD, "suite2_tiered_stats.s")
        err_stats_f = os.path.join(SUITE2_BUILD, "suite2_tiered_stats.err")
        dt_st, rss_st = run_process_timed(stats_cmd, t_env, DRIVER_IN, out_stats_s, err_stats_f)
        err_txt = open(err_stats_f, "r", encoding="utf-8", errors="replace").read()
        stats_summary = parse_stats_lines(err_txt)
        if not stats_summary.get("stats_line") or not stats_summary.get("rejects_line"):
            raise RuntimeError(
                "Expected [Tiered JIT Stats] and [Tiered JIT Rejects] from --stats pass, "
                f"got stderr:\n{err_txt}"
            )
        stats_summary["elapsed_s"] = round(dt_st, 4)
        stats_summary["peak_rss_kib"] = rss_st
        print(f"[STATS PASS] ({dt_st:.3f}s) {stats_summary.get('stats_line', '')}", flush=True)
        print(f"[REJECTS]    {stats_summary.get('rejects_line', '')}", flush=True)

    gosh_row = by_eng.get("gosh")
    gosh_med = gosh_row["median_s"] if gosh_row and gosh_row.get("status") == "ok" else None
    print("\n| Engine | Median (s) | Mean (s) | Min..Max (s) | Peak RSS (MiB) | vs Gauche | ASM SHA-256 |")
    print("| :--- | ---: | ---: | :---: | ---: | ---: | :--- |")
    for r in results:
        if r.get("status") == "error":
            print(f"| {r['label']} | ERROR | - | - | - | - | - |")
            continue
        med = float(r["median_s"])
        ratio_str = f"{med / float(gosh_med):.2f}x" if gosh_med else "-"
        rss_mib = float(r["peak_rss_kib"]) / 1024.0
        print(
            f"| {r['label']} | {med:.3f} | {float(r['mean_s']):.3f} | "
            f"{float(r['min_s']):.3f}..{float(r['max_s']):.3f} | {rss_mib:.1f} | "
            f"{ratio_str} | `{str(r['asm_sha256'])[:12]}` |"
        )

    payload = {
        "input": os.path.relpath(DRIVER_IN, ROOT),
        "input_bytes": os.path.getsize(DRIVER_IN),
        "trials": args.trials,
        "warmup": args.warmup,
        "tier1_threshold": args.tier1_threshold,
        "results": results,
        "tiered_stats": stats_summary,
    }
    with open(RESULTS_JSON, "w", encoding="utf-8") as fh:
        json.dump(payload, fh, indent=2)
    print(f"\n[DONE] Saved {os.path.relpath(RESULTS_JSON, ROOT)}", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
