#!/usr/bin/env python3
"""
Proteus Performance Regression Verifier:
Compares the latest benchmark results against the canonical performance baseline.
Uses Welch's t-test statistical significance testing to distinguish genuine
performance regressions from measurement noise, and checks binary footprint bloat
and instruction count growth.
Conforms to Issue #623, Issue #903, Issue #1096, and DSN-33.
"""

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional

BENCH_DIR = Path(__file__).resolve().parent
PROTEUS_DIR = BENCH_DIR.parent
ROOT_DIR = PROTEUS_DIR

if str(BENCH_DIR) not in sys.path:
    sys.path.insert(0, str(BENCH_DIR))

from stats_regression import (  # noqa: E402
    DEFAULT_P_VALUE,
    evaluate_latency_regression,
    load_json_safe,
    validate_safe_path,
)

DEFAULT_BASELINE = ROOT_DIR / "benchmarks" / "baselines" / "canonical_baseline.json"
DEFAULT_CURRENT = ROOT_DIR / "benchmarks" / "baselines" / "latest.json"
DEFAULT_REPORT = ROOT_DIR / "build" / "regression_report.md"


def get_system_metadata(data: Dict[str, Any]) -> str:
    env_parts = []
    if "os" in data:
        env_parts.append(str(data["os"]))
    if "arch" in data:
        env_parts.append(str(data["arch"]))
    if "gcc" in data:
        env_parts.append(f"GCC {data['gcc']}")
    if "cpu_model" in data:
        env_parts.append(str(data["cpu_model"]))
    return ", ".join(env_parts) if env_parts else "Unknown"


def verify_regression(
    baseline_path: Path,
    current_path: Path,
    threshold_latency_pct: float = 15.0,
    threshold_size_pct: float = 5.0,
    threshold_instructions_pct: float = 10.0,
    report_path: Optional[Path] = None,
    json_out_path: Optional[Path] = None,
    p_value_threshold: float = DEFAULT_P_VALUE,
    baseline_iters: int = 30,
    current_iters: int = 10,
    use_stats: bool = True,
    strict: bool = False,
    verbose: bool = False,
) -> int:
    try:
        safe_baseline = validate_safe_path(baseline_path, ROOT_DIR)
        baseline_data = load_json_safe(safe_baseline)
    except FileNotFoundError:
        print(f"[ERROR] Baseline file not found: {baseline_path}", file=sys.stderr)
        print("Please run 'make bench_baseline' first to establish canonical metrics.", file=sys.stderr)
        return 1
    except Exception as e:
        print(f"[ERROR] Failed to load baseline JSON ({baseline_path}): {e}", file=sys.stderr)
        return 1

    try:
        safe_current = validate_safe_path(current_path, ROOT_DIR)
        current_data = load_json_safe(safe_current)
    except FileNotFoundError:
        print(f"[ERROR] Current benchmark file not found: {current_path}", file=sys.stderr)
        print("Please run 'make bench' first to produce latest benchmark metrics.", file=sys.stderr)
        return 1
    except Exception as e:
        print(f"[ERROR] Failed to load current benchmark JSON ({current_path}): {e}", file=sys.stderr)
        return 1

    baseline_results: Dict[str, Dict[str, Any]] = {
        r["id"]: r for r in baseline_data.get("results", []) if "id" in r
    }
    current_results: List[Dict[str, Any]] = current_data.get("results", [])

    if not baseline_results:
        print("[ERROR] Baseline data contains no workload results.", file=sys.stderr)
        return 1
    if not current_results:
        print("[ERROR] Current benchmark data contains no workload results.", file=sys.stderr)
        return 1

    stats_label = (
        f"Welch t-test p < {p_value_threshold:.2f} (strict={strict})"
        if use_stats
        else "Disabled (--no-stats)"
    )

    print("=" * 114)
    print(" Proteus Performance Regression Verification (Welch's t-test Integrated)")
    print(f" Baseline  : {safe_baseline.name} ({get_system_metadata(baseline_data)})")
    print(f" Current   : {safe_current.name} ({get_system_metadata(current_data)})")
    print(
        f" Thresholds: Latency +{threshold_latency_pct:.1f}%, Binary Size +{threshold_size_pct:.1f}% | Stats: {stats_label}"
    )
    print("=" * 114)

    failures: List[str] = []
    warnings: List[str] = []
    checks: List[Dict[str, Any]] = []

    for curr in current_results:
        w_id = curr.get("id")
        w_name = curr.get("name", w_id)
        if w_id not in baseline_results:
            if verbose:
                print(f"[WARN] Workload '{w_id}' not found in baseline. Skipping.")
            continue

        base = baseline_results[w_id]

        # 1. Latency check (x86 mean_ms + Welch's t-test)
        curr_x86 = curr.get("x86", {})
        base_x86 = base.get("x86", {})
        lat_eval = evaluate_latency_regression(
            base_x86,
            curr_x86,
            threshold_pct=threshold_latency_pct,
            p_value_threshold=p_value_threshold,
            default_n_base=baseline_iters,
            default_n_cand=current_iters,
            use_stats=use_stats,
        )

        lat_status = lat_eval["status"]
        if lat_status == "WARN" and strict:
            lat_status = "FAIL"
            failures.append(f"{w_name} (strict mode): {lat_eval['reason']}")
        elif lat_status == "FAIL":
            failures.append(f"{w_name}: {lat_eval['reason']}")
        elif lat_status == "WARN":
            warnings.append(f"{w_name}: {lat_eval['reason']}")

        welch_col = (
            f"t={lat_eval['t_statistic']:.2f}, p={lat_eval['p_value']:.4f}"
            if lat_eval["has_stats"]
            else "N/A"
        )

        checks.append({
            "workload_id": w_id,
            "workload": w_name,
            "metric": "Latency (mean_ms)",
            "baseline": f"{lat_eval['base_mean_ms']:.2f} ms",
            "current": f"{lat_eval['cand_mean_ms']:.2f} ms",
            "delta": f"{lat_eval['delta_percent']:+.2f}%",
            "welch": welch_col,
            "t_statistic": lat_eval["t_statistic"] if lat_eval["has_stats"] else None,
            "p_value": lat_eval["p_value"] if lat_eval["has_stats"] else None,
            "degrees_of_freedom": lat_eval["degrees_of_freedom"] if lat_eval["has_stats"] else None,
            "status": lat_status,
            "reason": lat_eval["reason"],
        })

        # 2. Binary size check (x86 size_bytes)
        curr_size = curr_x86.get("size_bytes", 0)
        base_size = base_x86.get("size_bytes", 0)
        size_status = "PASS"
        size_diff_pct = 0.0
        size_reason = "Within threshold"
        if base_size > 0:
            size_diff_pct = ((curr_size - base_size) / base_size) * 100.0
            if size_diff_pct > threshold_size_pct:
                size_status = "FAIL"
                size_reason = (
                    f"Binary bloat in {w_name}: Size grew by {size_diff_pct:+.2f}% "
                    f"({base_size:,} B -> {curr_size:,} B, limit: +{threshold_size_pct:.1f}%)"
                )
                failures.append(size_reason)

        checks.append({
            "workload_id": w_id,
            "workload": w_name,
            "metric": "Binary Size",
            "baseline": f"{base_size:,} B",
            "current": f"{curr_size:,} B",
            "delta": f"{size_diff_pct:+.2f}%",
            "welch": "-",
            "t_statistic": None,
            "p_value": None,
            "degrees_of_freedom": None,
            "status": size_status,
            "reason": size_reason,
        })

        # 3. Instruction count check (if perf data exists)
        curr_perf = curr.get("perf", {}).get("x86")
        base_perf = base.get("perf", {}).get("x86")
        if curr_perf and base_perf and "instructions" in curr_perf and "instructions" in base_perf:
            c_ins = curr_perf["instructions"]
            b_ins = base_perf["instructions"]
            if b_ins > 0:
                ins_diff_pct = ((c_ins - b_ins) / b_ins) * 100.0
                ins_status = "PASS"
                ins_reason = "Within threshold"
                if ins_diff_pct > threshold_instructions_pct:
                    ins_status = "WARN"
                    ins_reason = f"Instruction count increased by {ins_diff_pct:+.2f}%"
                    warnings.append(f"{w_name}: {ins_reason}")
                checks.append({
                    "workload_id": w_id,
                    "workload": w_name,
                    "metric": "Instructions",
                    "baseline": f"{b_ins:,}",
                    "current": f"{c_ins:,}",
                    "delta": f"{ins_diff_pct:+.2f}%",
                    "welch": "-",
                    "t_statistic": None,
                    "p_value": None,
                    "degrees_of_freedom": None,
                    "status": ins_status,
                    "reason": ins_reason,
                })

    # Print summary table
    print(
        f"{'Workload':<32} | {'Metric':<17} | {'Baseline':<11} | {'Current':<11} | {'Delta':<9} | {'Welch t / p':<17} | {'Status'}"
    )
    print("-" * 114)
    for c in checks:
        status_str = (
            "[\033[32mPASS\033[0m]"
            if c["status"] == "PASS"
            else (
                "[\033[31mFAIL\033[0m]"
                if c["status"] == "FAIL"
                else f"[\033[33m{c['status']}\033[0m]"
            )
        )
        print(
            f"{c['workload']:<32} | {c['metric']:<17} | {c['baseline']:<11} | {c['current']:<11} | {c['delta']:<9} | {c['welch']:<17} | {status_str}"
        )
    print("=" * 114)

    overall_status = "FAILED" if failures else ("WARNING" if warnings else "PASS")

    # Markdown Report Generation
    if report_path:
        safe_report = validate_safe_path(report_path, ROOT_DIR)
        safe_report.parent.mkdir(parents=True, exist_ok=True)
        md_lines = [
            "# Proteus Continuous Performance Regression Verification Report",
            "",
            f"- **Baseline Reference**: `{safe_baseline.name}`",
            f"- **Current Evaluation**: `{safe_current.name}`",
            f"- **Latency Threshold**: `+{threshold_latency_pct:.1f}%`",
            f"- **Size Threshold**: `+{threshold_size_pct:.1f}%`",
            f"- **Statistical Significance (Welch's t-test)**: `{stats_label}`",
            f"- **Overall Verification Status**: `{overall_status}`",
            "",
            "## 1. 測定値差分・統計検定結果",
            "",
            "| ワークロード | 評価項目 | 正典ベースライン | 最新測定値 | 乖離率 (Delta) | Welch's t / p値 | 判定結果 |",
            "|---|---|---|---|---|---|---:|",
        ]
        for c in checks:
            badge = (
                "✅ PASS"
                if c["status"] == "PASS"
                else ("❌ **FAIL**" if c["status"] == "FAIL" else "⚠️ WARN")
            )
            md_lines.append(
                f"| **{c['workload']}** | {c['metric']} | {c['baseline']} | {c['current']} | `{c['delta']}` | `{c['welch']}` | {badge} |"
            )

        if failures:
            md_lines.extend([
                "",
                "## 2. 検出された性能回帰 / 障害詳細",
                "",
            ])
            for f_msg in failures:
                md_lines.append(f"- ❌ **{f_msg}**")

        if warnings:
            section_num = 3 if failures else 2
            md_lines.extend([
                "",
                f"## {section_num}. 警告事項 (高分散 / 閾値監視)",
                "",
            ])
            for w_msg in warnings:
                md_lines.append(f"- ⚠️ {w_msg}")

        with open(safe_report, "w", encoding="utf-8") as f:
            f.write("\n".join(md_lines) + "\n")
        print(f"[INFO] Regression report written to: {safe_report}")

    # Optional JSON output
    if json_out_path:
        safe_json_out = validate_safe_path(json_out_path, ROOT_DIR)
        safe_json_out.parent.mkdir(parents=True, exist_ok=True)
        payload = {
            "status": overall_status,
            "baseline": str(safe_baseline),
            "current": str(safe_current),
            "thresholds": {
                "latency_pct": threshold_latency_pct,
                "size_pct": threshold_size_pct,
                "instructions_pct": threshold_instructions_pct,
                "p_value": p_value_threshold,
                "use_stats": use_stats,
                "strict": strict,
            },
            "checks": checks,
            "failures": failures,
            "warnings": warnings,
        }
        with open(safe_json_out, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2, ensure_ascii=False)
            f.write("\n")
        print(f"[INFO] Regression JSON written to: {safe_json_out}")

    if warnings and not failures:
        print("\n\033[33m[WARNING]\033[0m Non-blocking variance/metric warnings detected:")
        for w_msg in warnings:
            print(f"  - ⚠️ {w_msg}")

    if failures:
        print("\n\033[31m[REGRESSION DETECTED]\033[0m The following performance regressions were detected:")
        for f_msg in failures:
            print(f"  - ❌ {f_msg}")
        return 1

    print(
        "\n\033[32m[VERIFICATION SUCCESS]\033[0m All benchmark metrics are within acceptable thresholds (0 regressions)."
    )
    return 0


def main():
    parser = argparse.ArgumentParser(description="Verify Proteus benchmark metrics against canonical baseline.")
    parser.add_argument("--baseline", type=Path, default=DEFAULT_BASELINE, help="Path to canonical baseline JSON")
    parser.add_argument("--current", type=Path, default=DEFAULT_CURRENT, help="Path to latest benchmark JSON")
    parser.add_argument(
        "--threshold-latency", type=float, default=15.0, help="Max allowed latency increase percentage (default: 15.0)"
    )
    parser.add_argument(
        "--threshold-size", type=float, default=5.0, help="Max allowed binary size increase percentage (default: 5.0)"
    )
    parser.add_argument(
        "--threshold-instructions",
        type=float,
        default=10.0,
        help="Max allowed instruction count increase percentage (default: 10.0)",
    )
    parser.add_argument(
        "--p-value",
        type=float,
        default=DEFAULT_P_VALUE,
        help="Welch's t-test one-tailed significance level alpha (default: 0.05)",
    )
    parser.add_argument(
        "--baseline-iters",
        type=int,
        default=30,
        help="Fallback baseline sample count when JSON lacks raw_samples_ms/iterations (default: 30)",
    )
    parser.add_argument(
        "--current-iters",
        type=int,
        default=10,
        help="Fallback current sample count when JSON lacks raw_samples_ms/iterations (default: 10)",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Treat high-variance statistical WARN findings as FAIL (exit code 1)",
    )
    parser.add_argument(
        "--no-stats",
        action="store_true",
        help="Disable Welch's t-test statistical significance check and evaluate purely on percentage threshold",
    )
    parser.add_argument("--report", type=Path, default=DEFAULT_REPORT, help="Path to generate markdown regression report")
    parser.add_argument("--json-out", type=Path, default=None, help="Optional path to generate JSON regression report")
    parser.add_argument("-v", "--verbose", action="store_true", help="Enable verbose diagnostics")

    args = parser.parse_args()
    ret = verify_regression(
        baseline_path=args.baseline,
        current_path=args.current,
        threshold_latency_pct=args.threshold_latency,
        threshold_size_pct=args.threshold_size,
        threshold_instructions_pct=args.threshold_instructions,
        report_path=args.report,
        json_out_path=args.json_out,
        p_value_threshold=args.p_value,
        baseline_iters=args.baseline_iters,
        current_iters=args.current_iters,
        use_stats=not args.no_stats,
        strict=args.strict,
        verbose=args.verbose,
    )
    sys.exit(ret)


if __name__ == "__main__":
    main()
