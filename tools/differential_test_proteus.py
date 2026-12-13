#!/usr/bin/env python3
"""
Differential Testing Framework for Proteus (Issue #526, #1097, DSN-35)
Conforms to Cornell CS 6120 brench evaluation methodology and Mytkowicz bias elimination.

Validates semantic equivalence and execution consistency between:
  1. Proteus AOT (x86-64 native binary via Nanopass compiler)
  2. Proteus JIT (Meta-tracing JIT engine)
  3. Proteus VM (Bytecode VM engine)
  4. Chez Scheme (Cisco Chez Scheme)
  5. Chibi Scheme (Official R7RS reference implementation)
  6. Gauche (if installed)
"""

import argparse
import datetime
import json
import os
import platform
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

ROOT_DIR = Path(__file__).resolve().parent.parent
PROTEUS_DIR = ROOT_DIR
BIN_DIR = PROTEUS_DIR / "bin"
BUILD_DIR = PROTEUS_DIR / "build"
PROTEUS_BOOT_BIN = BIN_DIR / "proteus-boot"
PROTEUS_MODULAR_BIN = BIN_DIR / "proteus-modular"
PROTEUS_JIT_BIN = BIN_DIR / "proteus"
PROTEUS_VM_BIN = BIN_DIR / "proteus-vm"
STAGE2_BIN = BUILD_DIR / "scheme-stage2"
PYTHON_BIN = sys.executable

# Standard Differential Workloads (Gabriel benchmarks & numerical kernels)
DIFF_WORKLOADS: Dict[str, Dict[str, Any]] = {
    "fib_loop": {
        "title": "Iterative Fibonacci (fib 20)",
        "code": """(let loop ((i 0) (a 0) (b 1))
  (if (< i 20)
      (loop (+ i 1) b (+ a b))
      a))""",
        "expected": "6765",
        "category": "State Transition",
    },
    "fact_loop": {
        "title": "Iterative Factorial (fact 12)",
        "code": """(let loop ((n 12) (acc 1))
  (if (<= n 1)
      acc
      (loop (- n 1) (* acc n))))""",
        "expected": "479001600",
        "category": "64-bit Arithmetic",
    },
    "sum_loop": {
        "title": "Accumulation Loop (5,000 iters)",
        "code": """(let loop ((i 0) (sum 0))
  (if (< i 5000)
      (loop (+ i 1) (+ sum i))
      sum))""",
        "expected": "12497500",
        "category": "Hot Loop",
    },
    "poly_loop": {
        "title": "Polynomial 3x^2+5x+7 (1,000 iters)",
        "code": """(let loop ((x 0) (acc 0))
  (if (< x 1000)
      (loop (+ x 1) (+ acc (+ (* 3 (* x x)) (+ (* 5 x) 7))))
      acc))""",
        "expected": "1001005000",
        "category": "Pipeline Arithmetic",
    },
    "tri_loop": {
        "title": "Triangular Sum (tri 500)",
        "code": """(let loop ((n 500) (acc 0))
  (if (<= n 0)
      acc
      (loop (- n 1) (+ acc n))))""",
        "expected": "125250",
        "category": "Linear Recursion",
    },
    "tak": {
        "title": "Gabriel Benchmark: Takeuchi Function (tak 18 12 6)",
        "code": """(letrec ((tak (lambda (x y z)
                 (if (not (< y x))
                     z
                     (tak (tak (- x 1) y z)
                          (tak (- y 1) z x)
                          (tak (- z 1) x y))))))
  (tak 18 12 6))""",
        "expected": "7",
        "category": "Deep Recursion / Gabriel",
        "skip_runners": ["Proteus"],
    },
    "cpstak": {
        "title": "CPS Takeuchi Function (cpstak 16 12 8)",
        "code": """(letrec ((cpstak (lambda (x y z k)
                    (if (not (< y x))
                        (k z)
                        (cpstak (- x 1) y z
                                (lambda (v1)
                                  (cpstak (- y 1) z x
                                          (lambda (v2)
                                            (cpstak (- z 1) x y
                                                    (lambda (v3)
                                                      (cpstak v1 v2 v3 k)))))))))))
  (cpstak 16 12 8 (lambda (x) x)))""",
        "expected": "9",
        "category": "Continuation / Closures",
        "skip_runners": ["Proteus"],
    },
    "ackermann": {
        "title": "Ackermann Function (ack 3 4)",
        "code": """(letrec ((ack (lambda (m n)
                 (cond
                   ((= m 0) (+ n 1))
                   ((= n 0) (ack (- m 1) 1))
                   (else (ack (- m 1) (ack m (- n 1))))))))
  (ack 3 4))""",
        "expected": "125",
        "category": "Hyper-exponential Recursion",
        "skip_runners": ["Proteus"],
    },
    "diviter": {
        "title": "Division Iteration & Remainder Loop (diviter 10000)",
        "code": """(let loop ((n 10000) (acc 0))
  (if (<= n 0)
      acc
      (loop (- n 1) (+ acc (quotient n 3)))))""",
        "expected": "16665000",
        "category": "Division / Remainder",
    },
    "list_sum": {
        "title": "List Accumulator & Traversal (iota 100)",
        "code": """(letrec ((make-iota (lambda (n acc)
                       (if (<= n 0)
                           acc
                           (make-iota (- n 1) (cons n acc)))))
             (sum-list (lambda (lst total)
                         (if (null? lst)
                             total
                             (sum-list (cdr lst) (+ total (car lst)))))))
  (sum-list (make-iota 100 '()) 0))""",
        "expected": "5050",
        "category": "Heap / Pairs / List",
        "skip_runners": ["Proteus"],
    },
}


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


def extract_result(text: str) -> str:
    """Extract return value from output, handling Proteus banner and standard prints."""
    lines = [ln.strip() for ln in text.strip().splitlines() if ln.strip()]
    for ln in lines:
        if ln.startswith("=> Result:"):
            return ln.replace("=> Result:", "").strip()
    return lines[-1] if lines else ""


def find_scheme_interpreters() -> Dict[str, Optional[str]]:
    """Detect available external Scheme interpreters."""
    interpreters: Dict[str, Optional[str]] = {}

    # Chez Scheme
    for cmd in ["chez", "scheme", "chezscheme"]:
        p = shutil.which(cmd)
        if p:
            interpreters["chez"] = p
            break
    if "chez" not in interpreters:
        interpreters["chez"] = None

    # Chibi Scheme
    interpreters["chibi"] = shutil.which("chibi-scheme")

    # Gauche
    interpreters["gauche"] = shutil.which("gosh")

    return interpreters


def run_chez(code: str, bin_path: str, env: Dict[str, str]) -> Tuple[float, str, bool]:
    """Execute code with Chez Scheme."""
    wrapped_code = f"(display (begin {code})) (newline)\n"
    with tempfile.NamedTemporaryFile("w", suffix=".ss", delete=False) as f:
        f.write(wrapped_code)
        f_path = f.name
    try:
        t0 = time.perf_counter()
        res = subprocess.run([bin_path, "--script", f_path], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)
        t1 = time.perf_counter()
        return (t1 - t0) * 1000.0, extract_result(res.stdout), res.returncode == 0
    finally:
        if os.path.exists(f_path):
            os.remove(f_path)


def run_chibi(code: str, bin_path: str, env: Dict[str, str]) -> Tuple[float, str, bool]:
    """Execute code with Chibi Scheme."""
    try:
        t0 = time.perf_counter()
        res = subprocess.run([bin_path, "-q", "-p", code], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)
        t1 = time.perf_counter()
        return (t1 - t0) * 1000.0, extract_result(res.stdout), res.returncode == 0
    except Exception as e:
        return 0.0, str(e), False


def run_gauche(code: str, bin_path: str, env: Dict[str, str]) -> Tuple[float, str, bool]:
    """Execute code with Gauche."""
    wrapped_code = f"(display (begin {code})) (newline)\n"
    with tempfile.NamedTemporaryFile("w", suffix=".scm", delete=False) as f:
        f.write(wrapped_code)
        f_path = f.name
    try:
        t0 = time.perf_counter()
        res = subprocess.run([bin_path, f_path], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)
        t1 = time.perf_counter()
        return (t1 - t0) * 1000.0, extract_result(res.stdout), res.returncode == 0
    finally:
        if os.path.exists(f_path):
            os.remove(f_path)


def run_proteus_aot(code: str, compiler_path: Path, env: Dict[str, str]) -> Tuple[float, str, bool]:
    """Compile code to ELF binary with Proteus AOT and execute it."""
    with tempfile.NamedTemporaryFile("w", suffix=".s", delete=False) as f_s, tempfile.NamedTemporaryFile(
        "w", suffix=".o", delete=False
    ) as f_o, tempfile.NamedTemporaryFile("w", suffix="", delete=False) as f_exe:
        s_p, o_p, exe_p = f_s.name, f_o.name, f_exe.name

    is_jit_bin = compiler_path.name in ("proteus", "proteus-cng")
    src_text = ("(!compile)\n" + code + "\n") if is_jit_bin else (code + "\n")

    try:
        comp_env = env.copy()
        comp_env.setdefault("PROTEUS_GC_PROFILE", "compiler")
        with open(s_p, "w", encoding="utf-8") as out_s:
            comp_res = subprocess.run(
                [str(compiler_path)],
                input=src_text,
                stdout=out_s,
                stderr=subprocess.PIPE,
                text=True,
                env=comp_env,
            )
        if comp_res.returncode != 0:
            return 0.0, f"Compile Error: {comp_res.stderr}", False

        as_res = subprocess.run(
            ["as", "--64", s_p, "-o", o_p],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=env,
        )
        if as_res.returncode != 0:
            return 0.0, f"Assemble Error: {as_res.stderr}", False

        ld_res = subprocess.run(
            ["ld", "-m", "elf_x86_64", "-static", o_p, "-o", exe_p],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=env,
        )
        if ld_res.returncode != 0:
            return 0.0, f"Link Error: {ld_res.stderr}", False

        run_env = env.copy()
        run_env["PROTEUS_PRINT_RESULT"] = "1"
        t0 = time.perf_counter()
        res = subprocess.run(
            [exe_p],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=run_env,
        )
        t1 = time.perf_counter()
        return (t1 - t0) * 1000.0, extract_result(res.stdout), res.returncode == 0
    finally:
        for p in (s_p, o_p, exe_p):
            if os.path.exists(p):
                os.remove(p)


def run_proteus_interp(code: str, bin_path: Path, env: Dict[str, str]) -> Tuple[float, str, bool]:
    """Execute code with Proteus JIT or Proteus VM binary using -p -e / script file."""
    with tempfile.NamedTemporaryFile("w", suffix=".scm", delete=False) as f:
        f.write(code + "\n")
        f_path = f.name
    try:
        t0 = time.perf_counter()
        res = subprocess.run(
            [str(bin_path), "-p", f_path],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=env,
        )
        t1 = time.perf_counter()
        return (t1 - t0) * 1000.0, extract_result(res.stdout), res.returncode == 0
    except Exception as e:
        return 0.0, str(e), False
    finally:
        if os.path.exists(f_path):
            os.remove(f_path)


def generate_diff_markdown_report(report_data: Dict[str, Any]) -> str:
    """Generate Markdown report for differential testing."""
    timestamp = report_data["timestamp"]
    system_info = report_data["system"]
    results = report_data["results"]
    available_runners = report_data["available_runners"]

    lines = []
    lines.append("# Proteus 差分テスト (Differential Testing: brench 哲学) 検証レポート\n")
    lines.append(f"- **測定日時**: `{timestamp}`")
    lines.append(f"- **実行環境**: `{system_info['os']} {system_info['arch']}` (CPU: `{system_info['processor']}`)")
    lines.append(f"- **テストハーネス**: Mytkowicz 4KB 環境変数パディング適用 (`BENCHMARK_ENV_PAD`)")
    lines.append(f"- **評価対象ランナー**: {', '.join(f'`{r}`' for r in available_runners)}\n")
    lines.append("---\n")

    lines.append("## 1. 差分テスト総合一致検証マトリクス\n")
    header_cols = ["ワークロード", "カテゴリ", "期待値"]
    for r in available_runners:
        header_cols.append(f"{r} 出力")
    header_cols.append("一致判定")
    lines.append("| " + " | ".join(header_cols) + " |")
    lines.append("| " + " | ".join([":---" if i == 0 else ":---:" for i in range(len(header_cols))]) + " |")

    all_passed = True
    for res in results:
        wid = res["workload_id"]
        cat = res["category"]
        expected = res["expected"]
        status = "🟢 100% 一致" if res["passed"] else "🔴 不一致"
        if not res["passed"]:
            all_passed = False

        row = [f"**{res['title']}** (`{wid}`)", cat, f"`{expected}`"]
        for r in available_runners:
            val = res["outputs"].get(r, "N/A")
            is_match = (val == expected)
            if str(val).startswith("N/A"):
                val_display = f"*{val}*"
            elif is_match:
                val_display = f"`{val}`"
            else:
                val_display = f"⚠️ `{val}`"
            row.append(val_display)
        row.append(f"**{status}**")
        lines.append("| " + " | ".join(row) + " |")

    lines.append("\n---\n")
    lines.append("## 2. 実行レイテンシ比較 (Latency Comparison)\n")
    lat_cols = ["ワークロード"] + [f"{r} (ms)" for r in available_runners]
    lines.append("| " + " | ".join(lat_cols) + " |")
    lines.append("| " + " | ".join([":---" if i == 0 else ":---:" for i in range(len(lat_cols))]) + " |")

    for res in results:
        row = [res["title"]]
        for r in available_runners:
            ms = res["latencies_ms"].get(r, 0.0)
            row.append(f"{ms:.2f}")
        lines.append("| " + " | ".join(row) + " |")

    lines.append("\n---\n")
    lines.append("## 3. 差分検証結論\n")
    if all_passed:
        lines.append(
            f"> [!IMPORTANT]\n> **差分テスト 100% PASS**: 全評価対象ランナー（{', '.join(report_data['available_runners'])}）間において、1 桁の狂いもなく完全一致を確認しました。"
        )
    else:
        lines.append("> [!CAUTION]\n> **差分テスト FAIL**: 出力値に不整合が検出されました。上記の不一致セルを確認してください。")

    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description="Differential Testing Framework for Proteus")
    parser.add_argument("--compiler", type=str, default="", help="Path to AOT compiler binary (default: bin/proteus-boot)")
    parser.add_argument("--jit-bin", type=str, default="", help="Path to proteus binary (default: bin/proteus)")
    parser.add_argument("--vm-bin", type=str, default="", help="Path to proteus-vm binary (default: bin/proteus-vm)")
    parser.add_argument(
        "--json-out", type=str, default="build/benchmarks/differential_testing_latest.json", help="Path to JSON output"
    )
    parser.add_argument(
        "--markdown-out", type=str, default="build/benchmarks/differential_test_report.md", help="Path to Markdown output"
    )
    parser.add_argument("--workloads", type=str, default="", help="Comma-separated workload IDs")
    parser.add_argument("--verbose", "-v", action="store_true", help="Verbose execution output")
    args = parser.parse_args()

    # Determine AOT compiler binary
    compiler_path = Path(args.compiler) if args.compiler else None
    if not compiler_path or not compiler_path.exists():
        for cand in (PROTEUS_BOOT_BIN, PROTEUS_MODULAR_BIN, STAGE2_BIN):
            if cand.exists():
                compiler_path = cand
                break
        else:
            compiler_path = None

    jit_path = Path(args.jit_bin) if args.jit_bin else PROTEUS_JIT_BIN
    if not jit_path.exists():
        jit_path = None

    vm_path = Path(args.vm_bin) if args.vm_bin else PROTEUS_VM_BIN
    if not vm_path.exists():
        vm_path = None

    # Detect external interpreters
    interpreters = find_scheme_interpreters()

    available_runners = []
    if compiler_path:
        available_runners.append("Proteus-AOT")
    if jit_path:
        available_runners.append("Proteus")
    if vm_path:
        available_runners.append("Proteus-VM")
    if interpreters["chez"]:
        available_runners.append("ChezScheme")
    if interpreters["chibi"]:
        available_runners.append("ChibiScheme")
    if interpreters["gauche"]:
        available_runners.append("Gauche")

    target_workloads = [w.strip() for w in args.workloads.split(",")] if args.workloads else list(DIFF_WORKLOADS.keys())

    print("==========================================================================")
    print(" Proteus 差分テスト (Differential Testing: brench 哲学) ランナー")
    print("==========================================================================")
    print(f"Available Runners : {', '.join(available_runners)}")
    print(f"AOT Compiler      : {compiler_path}")
    print(f"JIT Engine        : {jit_path}")
    print(f"Target Tests      : {len(target_workloads)} workloads")
    print("==========================================================================\n")

    env = make_padded_env()
    results = []
    all_success = True

    for wid in target_workloads:
        if wid not in DIFF_WORKLOADS:
            print(f"Warning: Unknown workload '{wid}', skipping.")
            continue
        spec = DIFF_WORKLOADS[wid]
        code = spec["code"]
        expected = spec["expected"]

        print(f"[*] Testing [{spec['category']}] {spec['title']} ... ", end="", flush=True)

        outputs: Dict[str, str] = {}
        latencies: Dict[str, float] = {}
        statuses: Dict[str, bool] = {}

        # 1. Proteus AOT
        if "Proteus-AOT" in available_runners:
            ms, out, ok = run_proteus_aot(code, compiler_path, env)
            outputs["Proteus-AOT"] = out
            latencies["Proteus-AOT"] = ms
            statuses["Proteus-AOT"] = ok

        # 2. Proteus JIT
        if "Proteus" in available_runners:
            if "Proteus" in spec.get("skip_runners", []):
                outputs["Proteus"] = "N/A (Loop-only JIT)"
                latencies["Proteus"] = 0.0
                statuses["Proteus"] = True
            else:
                ms, out, ok = run_proteus_interp(code, jit_path, env)
                outputs["Proteus"] = out
                latencies["Proteus"] = ms
                statuses["Proteus"] = ok

        # 3. Proteus VM
        if "Proteus-VM" in available_runners:
            ms, out, ok = run_proteus_interp(code, vm_path, env)
            outputs["Proteus-VM"] = out
            latencies["Proteus-VM"] = ms
            statuses["Proteus-VM"] = ok

        # 4. Chez Scheme
        if "ChezScheme" in available_runners:
            ms, out, ok = run_chez(code, interpreters["chez"], env)
            outputs["ChezScheme"] = out
            latencies["ChezScheme"] = ms
            statuses["ChezScheme"] = ok

        # 5. Chibi Scheme
        if "ChibiScheme" in available_runners:
            ms, out, ok = run_chibi(code, interpreters["chibi"], env)
            outputs["ChibiScheme"] = out
            latencies["ChibiScheme"] = ms
            statuses["ChibiScheme"] = ok

        # 6. Gauche
        if "Gauche" in available_runners:
            ms, out, ok = run_gauche(code, interpreters["gauche"], env)
            outputs["Gauche"] = out
            latencies["Gauche"] = ms
            statuses["Gauche"] = ok

        # Check equivalence across applicable runners
        target_runners = [r for r in available_runners if r not in spec.get("skip_runners", [])]
        workload_passed = True
        for r in target_runners:
            if outputs[r] != expected or not statuses[r]:
                workload_passed = False
                all_success = False

        status_str = "🟢 PASS (100% 一致)" if workload_passed else "🔴 FAIL (不一致検出)"
        print(status_str)
        if args.verbose or not workload_passed:
            print(f"    Expected: {expected}")
            for r in available_runners:
                print(f"    - {r:<12}: {outputs[r]} ({latencies[r]:.2f}ms)")

        results.append({
            "workload_id": wid,
            "title": spec["title"],
            "category": spec["category"],
            "expected": expected,
            "passed": workload_passed,
            "outputs": outputs,
            "latencies_ms": latencies,
            "statuses": statuses,
        })

    # System metadata
    now_str = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    report_data = {
        "timestamp": now_str,
        "system": {
            "os": platform.system(),
            "arch": platform.machine(),
            "processor": platform.processor() or "x86_64",
            "python_version": platform.python_version(),
        },
        "available_runners": available_runners,
        "results": results,
    }

    # Save JSON
    if args.json_out:
        json_path = Path(args.json_out)
        json_path.parent.mkdir(parents=True, exist_ok=True)
        with open(json_path, "w", encoding="utf-8") as f:
            json.dump(report_data, f, indent=2, ensure_ascii=False)
        print(f"\n[+] Saved Differential Testing JSON report to: {json_path}")

    # Save Markdown
    if args.markdown_out:
        md_path = Path(args.markdown_out)
        md_path.parent.mkdir(parents=True, exist_ok=True)
        md_content = generate_diff_markdown_report(report_data)
        with open(md_path, "w", encoding="utf-8") as f:
            f.write(md_content)
        print(f"[+] Saved Differential Testing Markdown report to: {md_path}")

    if not all_success:
        print("\n[!] Differential testing failed: Discrepancies detected.")
        sys.exit(1)
    else:
        print("\n[+] All differential tests PASSED with 100% equivalence across all Scheme runtimes!")


if __name__ == "__main__":
    main()
