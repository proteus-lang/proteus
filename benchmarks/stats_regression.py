#!/usr/bin/env python3
"""Zero-dependency Welch's t-test statistical regression utilities for Proteus benchmarks.

Ported and adapted from the statistical core of tools/regression_detector.py (DSN-33 / Issue #903).
Uses only the Python standard library to compute Lentz continued-fraction regularized
incomplete beta functions, Student's t survival probabilities, Welch–Satterthwaite degrees
of freedom, and one-tailed Welch's t-test evaluations with CWE-22/369/400 guards.
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple, Union

DEFAULT_P_VALUE = 0.05
MAX_FILE_SIZE_BYTES = 5 * 1024 * 1024  # 5 MB DoS protection (CWE-400)


def validate_safe_path(path: Union[Path, str], root_dir: Path) -> Path:
    """Validate and resolve a path safely within root_dir or /tmp (CWE-22 / CWE-73)."""
    p = Path(path)
    root_resolved = root_dir.resolve()
    resolved = (root_resolved / p).resolve() if not p.is_absolute() else p.resolve()
    tmp_root = Path("/tmp").resolve()
    if resolved.is_relative_to(root_resolved) or resolved.is_relative_to(tmp_root):
        return resolved
    raise ValueError(f"Security Alert: Path '{path}' traverses outside repository root (CWE-22)")


def load_json_safe(file_path: Path, max_bytes: int = MAX_FILE_SIZE_BYTES) -> Dict[str, Any]:
    """Load a JSON object safely after checking existence and maximum size (CWE-400)."""
    if not file_path.exists():
        raise FileNotFoundError(f"File not found: {file_path}")
    size = file_path.stat().st_size
    if size > max_bytes:
        raise ValueError(
            f"File size {size} bytes exceeds limit of {max_bytes} bytes (CWE-400)"
        )
    with file_path.open("r", encoding="utf-8") as f:
        data: Dict[str, Any] = json.load(f)
    return data


def _betacf(a: float, b: float, x: float, max_iter: int = 100, eps: float = 3.0e-12) -> float:
    """Continued fraction evaluation for the regularized incomplete beta function (Lentz's method)."""
    qab = a + b
    qap = a + 1.0
    qam = a - 1.0
    c = 1.0
    d = 1.0 - qab * x / qap
    if abs(d) < eps:
        d = eps
    d = 1.0 / d
    h = d
    for m in range(1, max_iter + 1):
        m2 = 2 * m
        # Even step
        aa = m * (b - m) * x / ((qam + m2) * (a + m2))
        d = 1.0 + aa * d
        if abs(d) < eps:
            d = eps
        c = 1.0 + aa / c
        if abs(c) < eps:
            c = eps
        d = 1.0 / d
        h *= d * c

        # Odd step
        aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2))
        d = 1.0 + aa * d
        if abs(d) < eps:
            d = eps
        c = 1.0 + aa / c
        if abs(c) < eps:
            c = eps
        d = 1.0 / d
        del_h = d * c
        h *= del_h
        if abs(del_h - 1.0) < eps:
            break
    return h


def incbeta(a: float, b: float, x: float) -> float:
    """Compute the regularized incomplete beta function I_x(a, b)."""
    if x <= 0.0:
        return 0.0
    if x >= 1.0:
        return 1.0

    factor = math.exp(
        math.lgamma(a + b)
        - math.lgamma(a)
        - math.lgamma(b)
        + a * math.log(x)
        + b * math.log(1.0 - x)
    )
    if x < (a + 1.0) / (a + b + 2.0):
        return factor * _betacf(a, b, x) / a
    return 1.0 - factor * _betacf(b, a, 1.0 - x) / b


def student_t_sf(t: float, df: float) -> float:
    """One-tailed upper-tail survival function P(T >= t) for Student's t-distribution."""
    if df <= 0.0:
        return 1.0
    if t == 0.0:
        return 0.5
    if df > 100.0:
        return 0.5 * math.erfc(t / math.sqrt(2.0))

    x = df / (df + t * t)
    prob = 0.5 * incbeta(0.5 * df, 0.5, x)
    return prob if t > 0.0 else 1.0 - prob


def welch_t_test(
    sample1: Optional[List[float]],
    sample2: Optional[List[float]],
    mean1: Optional[float] = None,
    std1: Optional[float] = None,
    n1: Optional[int] = None,
    mean2: Optional[float] = None,
    std2: Optional[float] = None,
    n2: Optional[int] = None,
) -> Tuple[float, float, float]:
    """Perform Welch's t-test comparing sample2 (candidate) against sample1 (baseline).

    Returns:
        (t_statistic, degrees_of_freedom, p_value_upper_tail)
        where p_value_upper_tail = P(candidate >= baseline under H0).
    """
    if sample1 and len(sample1) >= 2:
        eff_n1 = len(sample1)
        eff_mean1 = sum(sample1) / eff_n1
        eff_var1 = sum((x - eff_mean1) ** 2 for x in sample1) / (eff_n1 - 1)
    else:
        eff_n1 = int(n1) if n1 is not None else (len(sample1) if sample1 else 1)
        eff_mean1 = float(mean1) if mean1 is not None else (float(sample1[0]) if sample1 else 0.0)
        eff_var1 = max(0.0, float(std1 or 0.0)) ** 2

    if sample2 and len(sample2) >= 2:
        eff_n2 = len(sample2)
        eff_mean2 = sum(sample2) / eff_n2
        eff_var2 = sum((x - eff_mean2) ** 2 for x in sample2) / (eff_n2 - 1)
    else:
        eff_n2 = int(n2) if n2 is not None else (len(sample2) if sample2 else 1)
        eff_mean2 = float(mean2) if mean2 is not None else (float(sample2[0]) if sample2 else 0.0)
        eff_var2 = max(0.0, float(std2 or 0.0)) ** 2

    # Division-by-zero guards (CWE-369)
    if eff_n1 <= 1 or eff_n2 <= 1:
        diff = eff_mean2 - eff_mean1
        return (0.0, 1.0, 0.5 if abs(diff) < 1e-9 else (0.001 if diff > 0 else 0.999))

    se1 = eff_var1 / eff_n1
    se2 = eff_var2 / eff_n2
    se_total = math.sqrt(se1 + se2)

    if se_total < 1e-12:
        diff = eff_mean2 - eff_mean1
        fallback_df = float(eff_n1 + eff_n2 - 2)
        if abs(diff) < 1e-12:
            return (0.0, fallback_df, 0.5)
        if diff > 0:
            return (999.0, fallback_df, 0.0)
        return (-999.0, fallback_df, 1.0)

    t_stat = (eff_mean2 - eff_mean1) / se_total

    # Welch–Satterthwaite degrees of freedom
    denom = (se1 ** 2) / (eff_n1 - 1) + (se2 ** 2) / (eff_n2 - 1)
    df = (se1 + se2) ** 2 / denom if denom > 1e-12 else 1.0
    df = max(1.0, df)

    p_val = student_t_sf(t_stat, df)
    return (t_stat, df, p_val)


def _resolve_sample_count(metrics: Dict[str, Any], samples: List[float], default_n: int) -> int:
    if len(samples) >= 2:
        return len(samples)
    raw_iter = metrics.get("iterations")
    if raw_iter is not None:
        try:
            iter_val = int(raw_iter)
            if iter_val >= 2:
                return iter_val
        except (TypeError, ValueError):
            pass
    std_val = float(metrics.get("std_ms", 0.0) or 0.0)
    if std_val > 0.0 and default_n >= 2:
        return default_n
    return 1


def evaluate_latency_regression(
    base_metrics: Dict[str, Any],
    cand_metrics: Dict[str, Any],
    threshold_pct: float = 15.0,
    p_value_threshold: float = DEFAULT_P_VALUE,
    default_n_base: int = 1,
    default_n_cand: int = 1,
    use_stats: bool = True,
) -> Dict[str, Any]:
    """Evaluate whether candidate latency exhibits a statistically confirmed regression.

    Returns a dictionary containing delta metrics, Welch t-test statistics, and
    status in {"PASS", "WARN", "FAIL"}.
    """
    base_samples = [float(x) for x in base_metrics.get("raw_samples_ms", [])]
    cand_samples = [float(x) for x in cand_metrics.get("raw_samples_ms", [])]

    base_n = _resolve_sample_count(base_metrics, base_samples, default_n_base)
    cand_n = _resolve_sample_count(cand_metrics, cand_samples, default_n_cand)

    base_mean = (
        sum(base_samples) / len(base_samples)
        if len(base_samples) >= 2
        else float(base_metrics.get("mean_ms", 0.0) or 0.0)
    )
    cand_mean = (
        sum(cand_samples) / len(cand_samples)
        if len(cand_samples) >= 2
        else float(cand_metrics.get("mean_ms", 0.0) or 0.0)
    )

    base_std = float(base_metrics.get("std_ms", 0.0) or 0.0)
    cand_std = float(cand_metrics.get("std_ms", 0.0) or 0.0)

    if base_mean <= 1e-9:
        delta_ratio = 0.0
    else:
        delta_ratio = (cand_mean - base_mean) / base_mean
    delta_percent = delta_ratio * 100.0

    t_stat, df, p_val = welch_t_test(
        base_samples,
        cand_samples,
        mean1=base_mean,
        std1=base_std,
        n1=base_n,
        mean2=cand_mean,
        std2=cand_std,
        n2=cand_n,
    )

    has_stats = (
        use_stats
        and base_n >= 2
        and cand_n >= 2
        and (bool(base_samples) or base_std > 0.0 or bool(cand_samples) or cand_std > 0.0)
    )

    if base_mean <= 1e-9:
        status = "PASS"
        reason = "Baseline latency <= 0; check skipped"
    elif delta_percent <= 0.0:
        status = "PASS"
        reason = f"Speedup of {abs(delta_percent):.2f}% ({base_mean:.2f} ms -> {cand_mean:.2f} ms)"
    elif delta_percent <= threshold_pct:
        status = "PASS"
        reason = f"Within threshold (+{delta_percent:.2f}% <= +{threshold_pct:.1f}%)"
    elif has_stats:
        if p_val < p_value_threshold:
            status = "FAIL"
            reason = (
                f"Statistically significant regression +{delta_percent:.2f}% "
                f"({base_mean:.2f} ms -> {cand_mean:.2f} ms, t={t_stat:.2f}, p={p_val:.4f} < {p_value_threshold:.2f}, limit: +{threshold_pct:.1f}%)"
            )
        else:
            status = "WARN"
            reason = (
                f"Latency increased +{delta_percent:.2f}% ({base_mean:.2f} ms -> {cand_mean:.2f} ms), "
                f"but high variance renders it not statistically significant (t={t_stat:.2f}, p={p_val:.4f} >= {p_value_threshold:.2f})"
            )
    else:
        status = "FAIL"
        reason = (
            f"Regression in latency: +{delta_percent:.2f}% "
            f"({base_mean:.2f} ms -> {cand_mean:.2f} ms, limit: +{threshold_pct:.1f}%, Welch test disabled/unavailable)"
        )

    return {
        "base_mean_ms": base_mean,
        "cand_mean_ms": cand_mean,
        "delta_ratio": delta_ratio,
        "delta_percent": delta_percent,
        "t_statistic": t_stat,
        "degrees_of_freedom": df,
        "p_value": p_val,
        "has_stats": has_stats,
        "base_n": base_n,
        "cand_n": cand_n,
        "status": status,
        "reason": reason,
    }
