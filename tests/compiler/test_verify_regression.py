#!/usr/bin/env python3
"""Unit and integration tests for Welch's t-test statistical regression verification."""

import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent.parent
BENCH_DIR = ROOT_DIR / "benchmarks"
if str(BENCH_DIR) not in sys.path:
    sys.path.insert(0, str(BENCH_DIR))

import benchmark_proteus  # noqa: E402
import stats_regression  # noqa: E402
import verify_regression  # noqa: E402


class TestStatsRegression(unittest.TestCase):
    def test_incbeta_and_student_t_sf_symmetry_and_tails(self):
        self.assertEqual(stats_regression.incbeta(2.0, 3.0, 0.0), 0.0)
        self.assertEqual(stats_regression.incbeta(2.0, 3.0, 1.0), 1.0)
        self.assertAlmostEqual(stats_regression.student_t_sf(0.0, 10.0), 0.5, places=6)
        self.assertLess(stats_regression.student_t_sf(8.0, 10.0), 1e-4)
        self.assertGreater(stats_regression.student_t_sf(-3.0, 10.0), 0.99)
        # Large df (> 100) uses normal approximation branch
        p_large_df = stats_regression.student_t_sf(1.96, 150.0)
        self.assertGreater(p_large_df, 0.02)
        self.assertLess(p_large_df, 0.03)

    def test_welch_t_test_samples_and_summary(self):
        # Clear regression in raw samples
        t_stat, df, p_val = stats_regression.welch_t_test(
            [10.0, 10.2, 9.8, 10.1, 9.9, 10.0],
            [15.0, 15.1, 14.9, 15.2, 14.8, 15.0],
        )
        self.assertGreater(t_stat, 20.0)
        self.assertGreater(df, 1.0)
        self.assertLess(p_val, 0.001)

        # Identical distributions
        t_eq, _, p_eq = stats_regression.welch_t_test(
            [],
            [],
            mean1=5.0,
            std1=0.5,
            n1=10,
            mean2=5.0,
            std2=0.5,
            n2=10,
        )
        self.assertAlmostEqual(t_eq, 0.0, places=6)
        self.assertAlmostEqual(p_eq, 0.5, places=6)

        # Zero variance and n <= 1 edge guards (CWE-369)
        t_zero, _, p_zero = stats_regression.welch_t_test(
            [], [], mean1=1.0, std1=0.0, n1=5, mean2=2.0, std2=0.0, n2=5
        )
        self.assertEqual(t_zero, 999.0)
        self.assertEqual(p_zero, 0.0)

        t_n1, df_n1, p_n1 = stats_regression.welch_t_test(
            [1.0], [2.0], mean1=1.0, std1=0.1, n1=1, mean2=2.0, std2=0.1, n2=1
        )
        self.assertEqual(df_n1, 1.0)
        self.assertLess(p_n1, 0.01)

    def test_evaluate_latency_regression_classifications(self):
        # 1. Speedup -> PASS
        res_fast = stats_regression.evaluate_latency_regression(
            {"mean_ms": 10.0, "std_ms": 0.2},
            {"mean_ms": 5.0, "std_ms": 0.1},
            default_n_base=30,
            default_n_cand=10,
        )
        self.assertEqual(res_fast["status"], "PASS")

        # 2. Within threshold -> PASS
        res_ok = stats_regression.evaluate_latency_regression(
            {"mean_ms": 10.0, "std_ms": 0.2},
            {"mean_ms": 10.5, "std_ms": 0.2},
            threshold_pct=15.0,
            default_n_base=30,
            default_n_cand=10,
        )
        self.assertEqual(res_ok["status"], "PASS")

        # 3. Significant slowdown -> FAIL
        res_fail = stats_regression.evaluate_latency_regression(
            {"mean_ms": 10.0, "std_ms": 0.2},
            {"mean_ms": 14.0, "std_ms": 0.2},
            threshold_pct=15.0,
            p_value_threshold=0.05,
            default_n_base=30,
            default_n_cand=10,
        )
        self.assertEqual(res_fail["status"], "FAIL")
        self.assertTrue(res_fail["has_stats"])
        self.assertLess(res_fail["p_value"], 0.05)

        # 4. High variance noisy slowdown -> WARN
        res_warn = stats_regression.evaluate_latency_regression(
            {"mean_ms": 10.0, "std_ms": 0.5},
            {"mean_ms": 13.0, "std_ms": 8.0},
            threshold_pct=15.0,
            p_value_threshold=0.05,
            default_n_base=30,
            default_n_cand=5,
        )
        self.assertEqual(res_warn["status"], "WARN")
        self.assertGreaterEqual(res_warn["p_value"], 0.05)

        # 5. Disabled stats (--no-stats) -> FAIL regardless of variance
        res_no_stats = stats_regression.evaluate_latency_regression(
            {"mean_ms": 10.0, "std_ms": 0.5},
            {"mean_ms": 13.0, "std_ms": 8.0},
            threshold_pct=15.0,
            default_n_base=30,
            default_n_cand=5,
            use_stats=False,
        )
        self.assertEqual(res_no_stats["status"], "FAIL")
        self.assertFalse(res_no_stats["has_stats"])


class TestVerifyRegressionEndToEnd(unittest.TestCase):
    def test_ported_canonical_vs_latest_baselines(self):
        with tempfile.TemporaryDirectory(dir="/tmp") as tmpdir:
            tmp = Path(tmpdir)
            md_path = tmp / "report.md"
            json_path = tmp / "report.json"
            rc = verify_regression.verify_regression(
                baseline_path=verify_regression.DEFAULT_BASELINE,
                current_path=verify_regression.DEFAULT_CURRENT,
                report_path=md_path,
                json_out_path=json_path,
            )
            self.assertEqual(rc, 0)
            self.assertTrue(md_path.exists())
            self.assertTrue(json_path.exists())
            payload = json.loads(json_path.read_text(encoding="utf-8"))
            self.assertEqual(payload["status"], "PASS")
            self.assertEqual(len(payload["failures"]), 0)
            lat_checks = [c for c in payload["checks"] if c["metric"] == "Latency (mean_ms)"]
            self.assertEqual(len(lat_checks), 6)
            for chk in lat_checks:
                self.assertIn("t=", chk["welch"])
                self.assertIn("p=", chk["welch"])

    def _write_bench_pair(self, tmp: Path, base_x86: dict, curr_x86: dict):
        base_file = tmp / "base.json"
        curr_file = tmp / "curr.json"
        base_file.write_text(
            json.dumps({"results": [{"id": "w1", "name": "Workload 1", "x86": base_x86}]}),
            encoding="utf-8",
        )
        curr_file.write_text(
            json.dumps({"results": [{"id": "w1", "name": "Workload 1", "x86": curr_x86}]}),
            encoding="utf-8",
        )
        return base_file, curr_file

    def test_synthetic_significant_and_noisy_and_size_regressions(self):
        with tempfile.TemporaryDirectory(dir="/tmp") as tmpdir:
            tmp = Path(tmpdir)

            # Significant regression -> exit 1
            b1, c1 = self._write_bench_pair(
                tmp,
                {"mean_ms": 10.0, "std_ms": 0.2, "size_bytes": 10000},
                {"mean_ms": 15.0, "std_ms": 0.2, "size_bytes": 10000},
            )
            rc1 = verify_regression.verify_regression(
                baseline_path=b1, current_path=c1, report_path=tmp / "r1.md"
            )
            self.assertEqual(rc1, 1)

            # Noisy slowdown -> exit 0 default, exit 1 strict
            b2, c2 = self._write_bench_pair(
                tmp,
                {"mean_ms": 10.0, "std_ms": 0.5, "size_bytes": 10000},
                {"mean_ms": 13.0, "std_ms": 8.0, "size_bytes": 10000},
            )
            rc2_default = verify_regression.verify_regression(
                baseline_path=b2,
                current_path=c2,
                current_iters=5,
                report_path=tmp / "r2.md",
                strict=False,
            )
            self.assertEqual(rc2_default, 0)
            rc2_strict = verify_regression.verify_regression(
                baseline_path=b2,
                current_path=c2,
                current_iters=5,
                report_path=tmp / "r2s.md",
                strict=True,
            )
            self.assertEqual(rc2_strict, 1)

            # Binary bloat -> exit 1
            b3, c3 = self._write_bench_pair(
                tmp,
                {"mean_ms": 10.0, "std_ms": 0.2, "size_bytes": 10000},
                {"mean_ms": 10.0, "std_ms": 0.2, "size_bytes": 11000},
            )
            rc3 = verify_regression.verify_regression(
                baseline_path=b3, current_path=c3, report_path=tmp / "r3.md"
            )
            self.assertEqual(rc3, 1)

    def test_benchmark_proteus_check_regression(self):
        with tempfile.TemporaryDirectory(dir="/tmp") as tmpdir:
            tmp = Path(tmpdir)
            base_file = tmp / "trio_base.json"
            base_file.write_text(
                json.dumps(
                    {
                        "results": [
                            {
                                "workload_id": "fib_loop",
                                "proteus_aot": {
                                    "mean_ms": 10.0,
                                    "std_ms": 0.2,
                                    "raw_samples_ms": [9.8, 10.0, 10.2, 9.9, 10.1],
                                },
                                "proteus_jit": {
                                    "mean_ms": 20.0,
                                    "std_ms": 0.5,
                                    "raw_samples_ms": [19.5, 20.0, 20.5, 19.8, 20.2],
                                },
                            }
                        ]
                    }
                ),
                encoding="utf-8",
            )
            curr_sig = [
                {
                    "workload_id": "fib_loop",
                    "proteus_aot": {
                        "mean_ms": 18.0,
                        "std_ms": 0.2,
                        "raw_samples_ms": [17.8, 18.0, 18.2, 17.9, 18.1],
                    },
                    "proteus_jit": {
                        "mean_ms": 20.1,
                        "std_ms": 0.5,
                        "raw_samples_ms": [19.6, 20.1, 20.6, 19.9, 20.3],
                    },
                }
            ]
            failures, warnings = benchmark_proteus.check_regression(
                curr_sig, base_file, threshold=1.5, p_value=0.05, strict=False
            )
            self.assertEqual(len(failures), 1)
            self.assertIn("REGRESSION in fib_loop (Proteus AOT)", failures[0])
            self.assertIn("t=", failures[0])
            self.assertEqual(len(warnings), 0)

            # High-variance slowdown yields warning unless strict=True
            curr_noisy = [
                {
                    "workload_id": "fib_loop",
                    "proteus_aot": {
                        "mean_ms": 16.0,
                        "std_ms": 10.0,
                        "raw_samples_ms": [5.0, 10.0, 20.0, 29.0],
                    },
                    "proteus_jit": {
                        "mean_ms": 20.0,
                        "std_ms": 0.5,
                        "raw_samples_ms": [19.5, 20.0, 20.5, 19.8, 20.2],
                    },
                }
            ]
            failures_n, warnings_n = benchmark_proteus.check_regression(
                curr_noisy, base_file, threshold=1.5, p_value=0.05, strict=False
            )
            self.assertEqual(len(failures_n), 0)
            self.assertEqual(len(warnings_n), 1)

            failures_s, _ = benchmark_proteus.check_regression(
                curr_noisy, base_file, threshold=1.5, p_value=0.05, strict=True
            )
            self.assertEqual(len(failures_s), 1)

            # Incompatible schema (canonical_baseline.json) does not crash
            failures_incompat, warnings_incompat = benchmark_proteus.check_regression(
                curr_sig, verify_regression.DEFAULT_BASELINE
            )
            self.assertEqual(len(failures_incompat), 0)
            self.assertEqual(len(warnings_incompat), 1)


if __name__ == "__main__":
    unittest.main()
