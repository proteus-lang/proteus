#!/usr/bin/env python3
"""
Trio Performance Benchmark Suite: Reference Interp vs Proteus AOT vs Proteus JIT
Conforms to Issue #515, #1097, DSN-31, DSN-33.

Continuously evaluates and compares execution latency, throughput, and memory
across three execution tiers:
  1. Ref-Interp (Gauche gosh / Chibi Scheme / Proteus VM bytecode engine)
  2. Proteus AOT (Ahead-Of-Time compiled x86-64 freestanding native binary)
  3. Proteus JIT (Meta-tracing JIT / CNG accelerated in-process engine)
"""

import argparse
import datetime
import json
import os
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

ROOT_DIR = Path(__file__).resolve().parent.parent
BENCH_DIR = Path(__file__).resolve().parent
PROTEUS_DIR = ROOT_DIR
BIN_DIR = PROTEUS_DIR / "bin"
BUILD_DIR = PROTEUS_DIR / "build"
PROTEUS_BOOT_BIN = BIN_DIR / "proteus-boot"
PROTEUS_MODULAR_BIN = BIN_DIR / "proteus-modular"
PROTEUS_JIT_BIN = BIN_DIR / "proteus"
PROTEUS_VM_BIN = BIN_DIR / "proteus-vm"
STAGE2_BIN = BUILD_DIR / "scheme-stage2"

DEFAULT_P_VALUE = 0.05
JSON_LIB_PATH = ROOT_DIR / "lib" / "core" / "json.scm"
STATS_REGRESSION_PATH = BENCH_DIR / "stats_regression.scm"
VERIFY_REGRESSION_SCM_PATH = BENCH_DIR / "verify_regression.scm"

PYTHON_BIN = sys.executable
DEFAULT_SUBPROCESS_TIMEOUT_SEC = 60  # CWE-400 DoS defense: terminate runaway benchmark processes

# Standard Benchmarks
WORKLOADS: Dict[str, Dict[str, Any]] = {
    "fib_loop": {
        "title": "Iterative Fibonacci (fib 20)",
        "code": """(let loop ((i 0) (a 0) (b 1))
  (if (< i 20)
      (loop (+ i 1) b (+ a b))
      a))
""",
        "expected": "6765",
        "description": "Multi-variable state transition and sequential additions",
    },
    "fact_loop": {
        "title": "Iterative Factorial (fact 12)",
        "code": """(let loop ((n 12) (acc 1))
  (if (<= n 1)
      acc
      (loop (- n 1) (* acc n))))
""",
        "expected": "479001600",
        "description": "64-bit integer multiplication and accumulator updates",
    },
    "sum_loop": {
        "title": "Hot Loop Accumulation (5,000 iters)",
        "code": """(let loop ((i 0) (sum 0))
  (if (< i 5000)
      (loop (+ i 1) (+ sum i))
      sum))
""",
        "expected": "12497500",
        "description": "Named-let hot loop: tests JIT loop trace recording & branch prediction",
    },
    "poly_loop": {
        "title": "Polynomial Loop 3x^2+5x+7 (1,000 iters)",
        "code": """(let loop ((x 0) (acc 0))
  (if (< x 1000)
      (loop (+ x 1) (+ acc (+ (* 3 (* x x)) (+ (* 5 x) 7))))
      acc))
""",
        "expected": "1001005000",
        "description": "Heavy arithmetic instruction pipeline, register allocation, and loop optimization",
    },
    "tri_loop": {
        "title": "Triangular Sum (tri 500)",
        "code": """(let loop ((n 500) (acc 0))
  (if (<= n 0)
      acc
      (loop (- n 1) (+ acc n))))
""",
        "expected": "125250",
        "description": "Linear iteration counter decrement and accumulator addition",
    },
}


def validate_output_path(path_str: str) -> Path:
    """Validate and sanitize output paths to prevent path traversal (CWE-22 / CWE-73)."""
    p = Path(path_str)
    if not p.is_absolute():
        p = (ROOT_DIR / p).resolve()
    else:
        p = p.resolve()
    try:
        p.relative_to(ROOT_DIR)
    except ValueError:
        raise ValueError(f"Security Alert: Output path {path_str} traverses outside repository root (CWE-22)")
    return p


def extract_result(text: str) -> str:
    """Extract return value from output, handling Proteus banner and standard prints."""
    lines = [ln.strip() for ln in text.strip().splitlines() if ln.strip()]
    for ln in lines:
        if ln.startswith("=> Result:"):
            return ln.replace("=> Result:", "").strip()
    return lines[-1] if lines else ""


def make_padded_env(base_env: Optional[Dict[str, str]] = None, target_total_bytes: int = 4096) -> Dict[str, str]:
    """
    Pad environment variables to a fixed length (Mytkowicz Stack Alignment Bias Elimination).
    Ensures consistent %rsp stack alignment across all benchmark iterations.
    """
    env = (base_env or os.environ).copy()
    env.pop("BENCHMARK_ENV_PAD", None)

    current_size = sum(len(k.encode("utf-8")) + len(v.encode("utf-8")) + 2 for k, v in env.items())
    pad_key = "BENCHMARK_ENV_PAD"
    prefix_len = len(pad_key) + 2

    if current_size + prefix_len < target_total_bytes:
        pad_len = target_total_bytes - (current_size + prefix_len)
        env[pad_key] = "X" * pad_len
    else:
        next_multiple = ((current_size + prefix_len + 4095) // 4096) * 4096
        pad_len = next_multiple - (current_size + prefix_len)
        env[pad_key] = "X" * pad_len
    return env


def run_with_perf(cmd: List[str], env: Dict[str, str]) -> Tuple[subprocess.CompletedProcess, Dict[str, Optional[int]]]:
    """
    Run command under Linux perf stat, parsing instructions, branch-misses, cycles, and page-faults.
    """
    perf_cmd = [
        "perf", "stat", "-x,",
        "-e", "instructions,branch-misses,cycles,page-faults",
        "--"
    ] + cmd
    res = subprocess.run(
        perf_cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        env=env,
        timeout=DEFAULT_SUBPROCESS_TIMEOUT_SEC,
    )

    perf_stats: Dict[str, Optional[int]] = {
        "instructions": None,
        "branch_misses": None,
        "cycles": None,
        "page_faults": None,
    }
    for line in res.stderr.splitlines():
        parts = line.split(",")
        if len(parts) >= 3:
            val_str = parts[0].strip()
            event = parts[2].strip()
            if val_str.isdigit():
                val = int(val_str)
                if event == "instructions":
                    perf_stats["instructions"] = val
                elif event == "branch-misses":
                    perf_stats["branch_misses"] = val
                elif event == "cycles":
                    perf_stats["cycles"] = val
                elif event == "page-faults":
                    perf_stats["page_faults"] = val
    return res, perf_stats


def detect_ref_interp(requested: str = "") -> Tuple[str, str]:
    """Detect installed reference Scheme interpreter (Gauche gosh -> Chibi Scheme -> Proteus VM)."""
    if requested:
        req = requested.strip().lower()
        if req == "gosh":
            p = shutil.which("gosh")
            if p:
                return ("Gauche", p)
        elif req in ("chibi", "chibi-scheme"):
            p = shutil.which("chibi-scheme")
            if p:
                return ("ChibiScheme", p)
        elif req in ("proteus-vm", "vm") and PROTEUS_VM_BIN.exists():
            return ("Proteus-VM", str(PROTEUS_VM_BIN))
        elif Path(requested).exists():
            return (Path(requested).name, str(Path(requested)))
        raise FileNotFoundError(f"Requested reference interpreter '{requested}' not found.")

    gosh = shutil.which("gosh")
    if gosh:
        return ("Gauche", gosh)
    chibi = shutil.which("chibi-scheme")
    if chibi:
        return ("ChibiScheme", chibi)
    if PROTEUS_VM_BIN.exists():
        return ("Proteus-VM", str(PROTEUS_VM_BIN))
    raise FileNotFoundError("No reference Scheme interpreter found (tried gosh, chibi-scheme, bin/proteus-vm).")


def run_ref_interp(code: str, ref_label: str, ref_bin: str, env_vars: Optional[Dict[str, str]] = None) -> Tuple[float, str]:
    """Execute code with reference interpreter using padded environment."""
    with tempfile.NamedTemporaryFile("w", suffix=".scm", delete=False) as f:
        if ref_label == "Gauche":
            f.write(f"(display (begin {code})) (newline)\n")
        else:
            f.write(code + "\n")
        f_path = f.name

    try:
        if ref_label == "ChibiScheme":
            cmd = [ref_bin, "-q", "-p", code]
        elif ref_label == "Proteus-VM":
            cmd = [ref_bin, "-p", f_path]
        else:
            cmd = [ref_bin, f_path]

        env = make_padded_env()
        if env_vars:
            env.update(env_vars)

        t0 = time.perf_counter()
        res = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=env,
            timeout=DEFAULT_SUBPROCESS_TIMEOUT_SEC,
        )
        t1 = time.perf_counter()

        if res.returncode != 0:
            raise RuntimeError(f"{ref_label} execution failed (code {res.returncode}): {res.stderr}")

        output = extract_result(res.stdout)
        return (t1 - t0) * 1000.0, output
    finally:
        if os.path.exists(f_path):
            os.remove(f_path)


def run_proteus_jit(code: str, jit_bin: Path) -> Tuple[float, str]:
    """Execute code using Proteus JIT engine (-p) with padded environment."""
    with tempfile.NamedTemporaryFile("w", suffix=".scm", delete=False) as f:
        f.write(code + "\n")
        f_path = f.name

    try:
        cmd = [str(jit_bin), "-p", f_path]
        env = make_padded_env()
        t0 = time.perf_counter()
        res = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=env,
            timeout=DEFAULT_SUBPROCESS_TIMEOUT_SEC,
        )
        t1 = time.perf_counter()

        if res.returncode != 0:
            raise RuntimeError(f"Proteus JIT execution failed (code {res.returncode}): {res.stderr}")

        output = extract_result(res.stdout)
        return (t1 - t0) * 1000.0, output
    finally:
        if os.path.exists(f_path):
            os.remove(f_path)


def measure_workload(
    name: str,
    spec: Dict[str, Any],
    iterations: int,
    compiler_path: Path,
    jit_bin: Path,
    ref_label: str,
    ref_bin: str,
    use_perf: bool = False,
) -> Dict[str, Any]:
    """Run all 3 execution tiers for a given workload across multiple iterations."""
    code = spec["code"]
    expected = spec["expected"]
    env = make_padded_env()

    # 1. Reference Interpreter
    ref_times = []
    ref_out = ""
    for _ in range(iterations):
        ms, out = run_ref_interp(code, ref_label, ref_bin)
        ref_times.append(ms)
        ref_out = out

    # 2. Proteus AOT
    with tempfile.NamedTemporaryFile("w", suffix=".s", delete=False) as f_s, tempfile.NamedTemporaryFile(
        "w", suffix=".o", delete=False
    ) as f_o, tempfile.NamedTemporaryFile("w", suffix="", delete=False) as f_exe:
        s_p, o_p, exe_p = f_s.name, f_o.name, f_exe.name

    is_jit_bin = compiler_path.name in ("proteus", "proteus-cng")
    src_text = ("(!compile)\n" + code + "\n") if is_jit_bin else (code + "\n")

    perf_data: Dict[str, Any] = {}
    comp_env = env.copy()
    comp_env.setdefault("PROTEUS_GC_PROFILE", "compiler")
    env["PROTEUS_PRINT_RESULT"] = "1"
    try:
        t0_comp = time.perf_counter()
        with open(s_p, "w", encoding="utf-8") as out_s:
            subprocess.run(
                [str(compiler_path)],
                input=src_text,
                stdout=out_s,
                stderr=subprocess.PIPE,
                text=True,
                env=comp_env,
                check=True,
                timeout=DEFAULT_SUBPROCESS_TIMEOUT_SEC,
            )
        subprocess.run(
            ["as", "--64", s_p, "-o", o_p],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=True,
            timeout=DEFAULT_SUBPROCESS_TIMEOUT_SEC,
        )
        subprocess.run(
            ["ld", "-m", "elf_x86_64", "-static", o_p, "-o", exe_p],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=True,
            timeout=DEFAULT_SUBPROCESS_TIMEOUT_SEC,
        )
        t1_comp = time.perf_counter()
        aot_comp_ms = (t1_comp - t0_comp) * 1000.0

        aot_exec_times = []
        aot_out = ""
        for _ in range(iterations):
            t0 = time.perf_counter()
            res = subprocess.run(
                [exe_p],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                env=env,
                timeout=DEFAULT_SUBPROCESS_TIMEOUT_SEC,
            )
            t1 = time.perf_counter()
            if res.returncode != 0:
                raise RuntimeError(f"AOT run failed: {res.stderr}")
            aot_exec_times.append((t1 - t0) * 1000.0)
            aot_out = extract_result(res.stdout)

        # Linux perf profiling
        if use_perf:
            _, aot_perf = run_with_perf([exe_p], env=env)
            with tempfile.NamedTemporaryFile("w", suffix=".scm", delete=False) as f_jit_perf:
                f_jit_perf.write(code + "\n")
                jit_perf_p = f_jit_perf.name
            try:
                _, jit_perf = run_with_perf([str(jit_bin), "-p", jit_perf_p], env=env)
            finally:
                if os.path.exists(jit_perf_p):
                    os.remove(jit_perf_p)
            perf_data = {
                "proteus_aot": aot_perf,
                "proteus_jit": jit_perf,
            }
    finally:
        for p in (s_p, o_p, exe_p):
            if os.path.exists(p):
                os.remove(p)

    # 3. Proteus JIT
    jit_times = []
    jit_out = ""
    for _ in range(iterations):
        ms, out = run_proteus_jit(code, jit_bin)
        jit_times.append(ms)
        jit_out = out

    # Verify correctness
    correctness = {
        "ref_valid": (ref_out == expected),
        "aot_valid": (aot_out == expected),
        "jit_valid": (jit_out == expected),
        "expected": expected,
        "actual_ref": ref_out,
        "actual_aot": aot_out,
        "actual_jit": jit_out,
    }

    ref_mean = statistics.mean(ref_times)
    aot_mean = statistics.mean(aot_exec_times)
    jit_mean = statistics.mean(jit_times)

    speedup_aot_vs_ref = ref_mean / aot_mean if aot_mean > 0 else 0.0
    speedup_jit_vs_ref = ref_mean / jit_mean if jit_mean > 0 else 0.0
    ratio_aot_vs_jit = jit_mean / aot_mean if aot_mean > 0 else 0.0

    return {
        "workload_id": name,
        "title": spec["title"],
        "description": spec["description"],
        "iterations": iterations,
        "ref_label": ref_label,
        "correctness": correctness,
        "ref_interp": {
            "mean_ms": ref_mean,
            "std_ms": statistics.stdev(ref_times) if len(ref_times) > 1 else 0.0,
            "min_ms": min(ref_times),
            "max_ms": max(ref_times),
            "raw_samples_ms": ref_times,
        },
        "proteus_aot": {
            "compile_ms": aot_comp_ms,
            "mean_ms": aot_mean,
            "std_ms": statistics.stdev(aot_exec_times) if len(aot_exec_times) > 1 else 0.0,
            "min_ms": min(aot_exec_times),
            "max_ms": max(aot_exec_times),
            "raw_samples_ms": aot_exec_times,
        },
        "proteus_jit": {
            "mean_ms": jit_mean,
            "std_ms": statistics.stdev(jit_times) if len(jit_times) > 1 else 0.0,
            "min_ms": min(jit_times),
            "max_ms": max(jit_times),
            "raw_samples_ms": jit_times,
        },
        "speedups": {
            "aot_vs_ref": speedup_aot_vs_ref,
            "jit_vs_ref": speedup_jit_vs_ref,
            "aot_vs_jit": ratio_aot_vs_jit,
        },
        "perf": perf_data,
    }


def generate_markdown_report(benchmark_data: Dict[str, Any]) -> str:
    """Generate rich GitHub Flavored Markdown report with tables and Mermaid diagrams."""
    timestamp = benchmark_data["timestamp"]
    system_info = benchmark_data["system"]
    ref_label = benchmark_data.get("config", {}).get("ref_label", "Ref-Interp")
    results = benchmark_data["results"]
    has_perf = any(r.get("perf") for r in results)

    lines = []
    lines.append(f"# {ref_label} vs Proteus AOT vs Proteus JIT 3種実行系 性能評価レポート\n")
    lines.append(f"- **測定日時**: `{timestamp}`")
    lines.append(f"- **実行環境**: `{system_info['os']} {system_info['arch']}` (CPU: `{system_info['processor']}`)")
    lines.append(f"- **Python バージョン**: `{system_info['python_version']}`")
    lines.append(f"- **バイアス排除ハーネス**: Mytkowicz 4KB 環境変数パディング適用 (`BENCHMARK_ENV_PAD`)")
    if has_perf:
        lines.append("- **プロファイリング**: Linux `perf stat` 動的命令数 (`instructions`) & 分岐ミス計測有効")
    lines.append(f"- **評価対象**: {ref_label} (Ref), Proteus AOT (Native ELF), Proteus JIT (Engine)\n")
    lines.append("---\n")

    lines.append("## 1. 総合評価サマリー\n")
    if has_perf:
        lines.append(
            f"| ワークロード | {ref_label} [Ref] (ms) | Proteus AOT (ms) | Proteus JIT (ms) | AOT命令数 (inst) | JIT命令数 (inst) | AOT加速比 | JIT加速比 | 整合性検証 |"
        )
        lines.append("| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |")
        for r in results:
            w_title = r["title"]
            ref_m = f"{r['ref_interp']['mean_ms']:.2f} ± {r['ref_interp']['std_ms']:.2f}"
            aot_m = f"{r['proteus_aot']['mean_ms']:.2f} ± {r['proteus_aot']['std_ms']:.2f}"
            jit_m = f"{r['proteus_jit']['mean_ms']:.2f} ± {r['proteus_jit']['std_ms']:.2f}"
            p = r.get("perf", {})
            aot_inst = (
                f"{p.get('proteus_aot', {}).get('instructions', 'N/A'):,}"
                if p.get("proteus_aot", {}).get("instructions") is not None
                else "N/A"
            )
            jit_inst = (
                f"{p.get('proteus_jit', {}).get('instructions', 'N/A'):,}"
                if p.get("proteus_jit", {}).get("instructions") is not None
                else "N/A"
            )
            aot_speedup = f"**{r['speedups']['aot_vs_ref']:.1f}x**"
            jit_speedup = f"**{r['speedups']['jit_vs_ref']:.1f}x**"
            c = r["correctness"]
            is_ok = c["ref_valid"] and c["aot_valid"] and c["jit_valid"]
            status = "🟢 100% PASS" if is_ok else "🔴 FAIL"
            lines.append(
                f"| {w_title} | {ref_m} | {aot_m} | {jit_m} | {aot_inst} | {jit_inst} | {aot_speedup} | {jit_speedup} | {status} |"
            )
    else:
        lines.append(
            f"| ワークロード | {ref_label} [Ref] (ms) | Proteus AOT (ms) | Proteus JIT (ms) | AOT加速比 (vs Ref) | JIT加速比 (vs Ref) | 整合性検証 |"
        )
        lines.append("| :--- | :---: | :---: | :---: | :---: | :---: | :---: |")
        for r in results:
            w_title = r["title"]
            ref_m = f"{r['ref_interp']['mean_ms']:.2f} ± {r['ref_interp']['std_ms']:.2f}"
            aot_m = f"{r['proteus_aot']['mean_ms']:.2f} ± {r['proteus_aot']['std_ms']:.2f}"
            jit_m = f"{r['proteus_jit']['mean_ms']:.2f} ± {r['proteus_jit']['std_ms']:.2f}"
            aot_speedup = f"**{r['speedups']['aot_vs_ref']:.1f}x**"
            jit_speedup = f"**{r['speedups']['jit_vs_ref']:.1f}x**"
            c = r["correctness"]
            is_ok = c["ref_valid"] and c["aot_valid"] and c["jit_valid"]
            status = "🟢 100% PASS" if is_ok else "🔴 FAIL"
            lines.append(f"| {w_title} | {ref_m} | {aot_m} | {jit_m} | {aot_speedup} | {jit_speedup} | {status} |")

    lines.append("\n---\n")
    lines.append("## 2. ワークロード別詳細分析\n")

    for r in results:
        lines.append(f"### {r['title']} (`{r['workload_id']}`)\n")
        lines.append(f"- **概要**: {r['description']}")
        lines.append(f"- **反復回数**: {r['iterations']} 回")
        lines.append(
            f"- **期待値 / 実測値**: `{r['correctness']['expected']}` ({ref_label}: `{r['correctness']['actual_ref']}`, AOT: `{r['correctness']['actual_aot']}`, JIT: `{r['correctness']['actual_jit']}`)"
        )
        lines.append(f"- **AOT コンパイル所要時間**: `{r['proteus_aot']['compile_ms']:.2f} ms`\n")

        lines.append("| 実行系 | 平均時間 (ms) | 最小値 (ms) | 最大値 (ms) | 標準偏差 (ms) |")
        lines.append("| :--- | :---: | :---: | :---: | :---: |")
        lines.append(
            f"| **{ref_label}** (Ref Interp) | {r['ref_interp']['mean_ms']:.2f} | {r['ref_interp']['min_ms']:.2f} | {r['ref_interp']['max_ms']:.2f} | {r['ref_interp']['std_ms']:.2f} |"
        )
        lines.append(
            f"| **Proteus AOT** (Native ELF) | {r['proteus_aot']['mean_ms']:.2f} | {r['proteus_aot']['min_ms']:.2f} | {r['proteus_aot']['max_ms']:.2f} | {r['proteus_aot']['std_ms']:.2f} |"
        )
        lines.append(
            f"| **Proteus JIT** (Meta-Tracing) | {r['proteus_jit']['mean_ms']:.2f} | {r['proteus_jit']['min_ms']:.2f} | {r['proteus_jit']['max_ms']:.2f} | {r['proteus_jit']['std_ms']:.2f} |"
        )
        lines.append("")

        p = r.get("perf", {})
        if p and (p.get("proteus_aot") or p.get("proteus_jit")):
            aot_p = p.get("proteus_aot", {})
            jit_p = p.get("proteus_jit", {})
            lines.append("#### Mytkowicz ハードウェア性能カウンタ (perf stat)")
            lines.append("| 指標 | Proteus AOT (Native) | Proteus JIT (Meta-Tracing) |")
            lines.append("| :--- | :---: | :---: |")
            for metric, label in [
                ("instructions", "動的実行命令数 (instructions)"),
                ("branch_misses", "分岐予測ミス (branch-misses)"),
                ("cycles", "実行サイクル数 (cycles)"),
                ("page_faults", "ページフォールト (page-faults)"),
            ]:
                v_aot = f"{aot_p.get(metric, 'N/A'):,}" if aot_p.get(metric) is not None else "N/A"
                v_jit = f"{jit_p.get(metric, 'N/A'):,}" if jit_p.get(metric) is not None else "N/A"
                lines.append(f"| **{label}** | {v_aot} | {v_jit} |")
            lines.append("")

    lines.append("---\n")
    lines.append("## 3. アーキテクチャ階層と性能特性ダイアグラム\n")
    lines.append("```mermaid")
    lines.append("graph TD")
    lines.append(
        f'    A["{ref_label} (Ref Interp)"] -->|"外部処理系 / ベースライン解釈実行"| Slow["対比ベースライン"]'
    )
    lines.append(
        '    B["Proteus JIT (Meta-Tracing)"] -->|"ホットループ検知 & トレース即時コード化"| Med["適応型高スループット (動的最適化)"]'
    )
    lines.append(
        '    C["Proteus AOT (Native ELF)"] -->|"Nanopass AOT事前最適化 & 直接機械語"| Fast["極限低レイテンシ (ゼロオーバーヘッド)"]'
    )
    lines.append("```\n")

    return "\n".join(lines)


def _build_scheme_runner_cmd() -> List[str]:
    if PROTEUS_JIT_BIN.exists():
        return [
            str(PROTEUS_JIT_BIN),
            "-l",
            str(JSON_LIB_PATH),
            "-l",
            str(STATS_REGRESSION_PATH),
            str(VERIFY_REGRESSION_SCM_PATH),
        ]
    gosh = shutil.which("gosh")
    if gosh:
        return [
            gosh,
            "-usrfi.9",
            "-ugauche.uvector",
            "-ugauche.process",
            "-uscheme.file",
            "-uscheme.bitwise",
            "-uscheme.process-context",
            "-I",
            str(ROOT_DIR),
            "-l",
            str(JSON_LIB_PATH),
            "-l",
            str(STATS_REGRESSION_PATH),
            str(VERIFY_REGRESSION_SCM_PATH),
        ]
    raise FileNotFoundError("Neither bin/proteus nor gosh found for verify_regression.scm")


def check_regression(
    current_results: List[Dict[str, Any]],
    base_file: Path,
    threshold: float = 1.5,
    p_value: float = DEFAULT_P_VALUE,
    strict: bool = False,
) -> Tuple[List[str], List[str]]:
    """Compare current benchmark results against baseline JSON using Scheme Welch's t-test.

    Returns:
        (failures, warnings)
    """
    if not base_file.exists():
        return ([], [f"Notice: Baseline file '{base_file}' does not exist. Skipping regression check."])

    cmd = _build_scheme_runner_cmd()
    with tempfile.TemporaryDirectory(dir="/tmp") as tmpdir:
        tmp = Path(tmpdir)
        curr_path = tmp / "trio_curr.json"
        out_path = tmp / "trio_out.json"
        curr_path.write_text(json.dumps({"results": current_results}), encoding="utf-8")

        args = cmd + [
            "--trio-check",
            "--baseline",
            str(base_file),
            "--current",
            str(curr_path),
            "--trio-threshold",
            str(threshold),
            "--p-value",
            str(p_value),
            "--json-out",
            str(out_path),
        ]
        if strict:
            args.append("--strict")

        env = os.environ.copy()
        env.setdefault("PROTEUS_ROOT_DIR", str(ROOT_DIR))
        res = subprocess.run(
            args,
            cwd=str(ROOT_DIR),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            shell=False,
            timeout=DEFAULT_SUBPROCESS_TIMEOUT_SEC,
        )
        if res.returncode != 0 or not out_path.exists():
            raise RuntimeError(
                f"verify_regression.scm --trio-check failed (code {res.returncode}): {res.stderr.strip()}"
            )
        payload = json.loads(out_path.read_text(encoding="utf-8"))
        return (list(payload.get("failures", [])), list(payload.get("warnings", [])))


def main():
    parser = argparse.ArgumentParser(description="Benchmark Suite for Ref Interp, Proteus AOT, and Proteus JIT")
    parser.add_argument("--iterations", "-n", type=int, default=10, help="Number of benchmark iterations per workload")
    parser.add_argument(
        "--compiler", type=str, default="", help="Path to AOT compiler binary (default: bin/proteus-boot)"
    )
    parser.add_argument(
        "--jit-bin", type=str, default="", help="Path to proteus binary (default: bin/proteus)"
    )
    parser.add_argument(
        "--ref-interp",
        type=str,
        default="",
        help="Reference interpreter (gosh, chibi-scheme, proteus-vm, or binary path)",
    )
    parser.add_argument(
        "--json-out", type=str, default="build/benchmarks/latest.json", help="Path to write JSON results"
    )
    parser.add_argument(
        "--markdown-out",
        type=str,
        default="build/benchmarks/benchmark_report.md",
        help="Path to write Markdown report",
    )
    parser.add_argument("--compare", type=str, default="", help="Baseline JSON file for regression comparison")
    parser.add_argument("--threshold", type=float, default=1.5, help="Regression threshold ratio (default: 1.5x)")
    parser.add_argument(
        "--p-value", type=float, default=DEFAULT_P_VALUE, help="Welch's t-test significance level alpha (default: 0.05)"
    )
    parser.add_argument("--strict", action="store_true", help="Treat high-variance warnings as regression failures")
    parser.add_argument("--workloads", type=str, default="", help="Comma-separated list of workload IDs to run")
    parser.add_argument(
        "--perf",
        action="store_true",
        help="Enable Linux perf stat dynamic instruction and branch-miss profiling (Mytkowicz protocol)",
    )
    args = parser.parse_args()

    # Determine AOT compiler binary
    compiler_path = Path(args.compiler) if args.compiler else None
    if not compiler_path or not compiler_path.exists():
        for cand in (PROTEUS_BOOT_BIN, PROTEUS_MODULAR_BIN, STAGE2_BIN):
            if cand.exists():
                compiler_path = cand
                break
        else:
            raise FileNotFoundError(
                f"No AOT compiler found ({PROTEUS_BOOT_BIN}, {PROTEUS_MODULAR_BIN}, {STAGE2_BIN}). Run './bootstrap.sh' first."
            )

    jit_path = Path(args.jit_bin) if args.jit_bin else PROTEUS_JIT_BIN
    if not jit_path.exists():
        raise FileNotFoundError(f"Proteus JIT binary not found: {jit_path}. Please run 'make jit' first.")

    ref_label, ref_bin = detect_ref_interp(args.ref_interp)

    target_workloads = [w.strip() for w in args.workloads.split(",")] if args.workloads else list(WORKLOADS.keys())

    print("==========================================================================")
    print(f" {ref_label} vs Proteus AOT vs Proteus JIT - Trio Performance Benchmark Suite")
    if args.perf:
        print(" [Mytkowicz Bias Elimination & Linux perf stat Profiling Enabled]")
    print("==========================================================================")
    print(f"Ref Interp     : {ref_label} ({ref_bin})")
    print(f"Compiler (AOT) : {compiler_path}")
    print(f"JIT Engine     : {jit_path}")
    print(f"Iterations     : {args.iterations}")
    print(f"Target Tests   : {', '.join(target_workloads)}")
    print(f"Perf Profiling : {args.perf}")
    print("==========================================================================\n")

    results = []
    for wid in target_workloads:
        if wid not in WORKLOADS:
            print(f"Warning: Unknown workload '{wid}', skipping.")
            continue
        spec = WORKLOADS[wid]
        print(f"[*] Running: {spec['title']} ({args.iterations} iterations)...", end="", flush=True)
        res = measure_workload(
            wid, spec, args.iterations, compiler_path, jit_path, ref_label, ref_bin, use_perf=args.perf
        )
        results.append(res)
        extra = ""
        if args.perf and res.get("perf"):
            aot_ins = res["perf"].get("proteus_aot", {}).get("instructions")
            jit_ins = res["perf"].get("proteus_jit", {}).get("instructions")
            extra = f" | Inst (AOT: {aot_ins:,} / JIT: {jit_ins:,})" if aot_ins and jit_ins else ""
        print(
            f" Done! [{ref_label}: {res['ref_interp']['mean_ms']:.2f}ms | AOT: {res['proteus_aot']['mean_ms']:.2f}ms | JIT: {res['proteus_jit']['mean_ms']:.2f}ms{extra}]"
        )

    # System metadata
    now_str = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    benchmark_data = {
        "timestamp": now_str,
        "system": {
            "os": platform.system(),
            "arch": platform.machine(),
            "processor": platform.processor() or "x86_64",
            "python_version": platform.python_version(),
        },
        "config": {
            "iterations": args.iterations,
            "ref_label": ref_label,
            "ref_bin": ref_bin,
            "compiler": str(compiler_path.relative_to(ROOT_DIR)) if compiler_path.is_relative_to(ROOT_DIR) else str(compiler_path),
            "jit_bin": str(jit_path.relative_to(ROOT_DIR)) if jit_path.is_relative_to(ROOT_DIR) else str(jit_path),
            "perf_enabled": args.perf,
        },
        "results": results,
    }

    # Output JSON
    if args.json_out:
        json_path = validate_output_path(args.json_out)
        json_path.parent.mkdir(parents=True, exist_ok=True)
        with open(json_path, "w", encoding="utf-8") as f:
            json.dump(benchmark_data, f, indent=2, ensure_ascii=False)
        print(f"\n[+] Saved structured benchmark JSON to: {json_path}")

        # Also store to history
        hist_dir = json_path.parent / "history"
        hist_dir.mkdir(parents=True, exist_ok=True)
        hist_file = hist_dir / f"benchmark_{datetime.datetime.now().strftime('%Y%m%d_%H%M%S')}.json"
        with open(hist_file, "w", encoding="utf-8") as f:
            json.dump(benchmark_data, f, indent=2, ensure_ascii=False)
        print(f"[+] Saved historical snapshot to: {hist_file}")

    # Output Markdown
    if args.markdown_out:
        md_path = validate_output_path(args.markdown_out)
        md_path.parent.mkdir(parents=True, exist_ok=True)
        md_content = generate_markdown_report(benchmark_data)
        with open(md_path, "w", encoding="utf-8") as f:
            f.write(md_content)
        print(f"[+] Saved Markdown evaluation report to: {md_path}")

    # Print Summary Table to stdout
    print("\n" + "=" * 80)
    print(" BENCHMARK RESULTS SUMMARY")
    print("=" * 80)
    if args.perf:
        header = f"{'Workload':<26} | {ref_label + ' (ms)':<12} | {'AOT (ms)':<12} | {'JIT (ms)':<12} | {'AOT Inst':<10} | {'JIT Inst':<10} | {'AOT Speedup':<10}"
        print(header)
        print("-" * len(header))
        for r in results:
            w_title = r["title"][:24]
            ref_s = f"{r['ref_interp']['mean_ms']:.2f}"
            aot_s = f"{r['proteus_aot']['mean_ms']:.2f}"
            jit_s = f"{r['proteus_jit']['mean_ms']:.2f}"
            p = r.get("perf", {})
            aot_inst = f"{p.get('proteus_aot', {}).get('instructions', 0):,}"
            jit_inst = f"{p.get('proteus_jit', {}).get('instructions', 0):,}"
            aot_sp = f"{r['speedups']['aot_vs_ref']:.1f}x"
            print(f"{w_title:<26} | {ref_s:<12} | {aot_s:<12} | {jit_s:<12} | {aot_inst:<10} | {jit_inst:<10} | {aot_sp:<10}")
    else:
        header = f"{'Workload':<30} | {ref_label + ' (ms)':<14} | {'AOT (ms)':<14} | {'JIT (ms)':<14} | {'AOT Speedup':<12} | {'JIT Speedup':<12}"
        print(header)
        print("-" * len(header))
        for r in results:
            w_title = r["title"][:28]
            ref_s = f"{r['ref_interp']['mean_ms']:.2f} ± {r['ref_interp']['std_ms']:.2f}"
            aot_s = f"{r['proteus_aot']['mean_ms']:.2f} ± {r['proteus_aot']['std_ms']:.2f}"
            jit_s = f"{r['proteus_jit']['mean_ms']:.2f} ± {r['proteus_jit']['std_ms']:.2f}"
            aot_sp = f"{r['speedups']['aot_vs_ref']:.1f}x"
            jit_sp = f"{r['speedups']['jit_vs_ref']:.1f}x"
            print(f"{w_title:<30} | {ref_s:<14} | {aot_s:<14} | {jit_s:<14} | {aot_sp:<12} | {jit_sp:<12}")
    print("=" * 80)

    # Regression Check
    if args.compare:
        print("\n[*] Checking for performance regressions against baseline (Welch's t-test)...")
        failures, warnings = check_regression(
            results,
            Path(args.compare),
            threshold=args.threshold,
            p_value=args.p_value,
            strict=args.strict,
        )
        for w in warnings:
            print(f"[!] {w}")
        if failures:
            for f_msg in failures:
                print(f"[x] {f_msg}")
            sys.exit(1)
        elif not warnings:
            print("[+] No regressions detected. All workloads within performance threshold.")


if __name__ == "__main__":
    main()
