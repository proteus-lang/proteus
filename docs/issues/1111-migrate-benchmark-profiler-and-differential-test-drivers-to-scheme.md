---
ID: 1111
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] Phase 3: ベンチマーク・プロファイラ・差分テストドライバ群およびインライン Python 呼び出しの Proteus Scheme 移行 (ID: 1111)

## 1. 概要 / Summary
Issue #1108 の POSIX/プロセス基盤を前提として、ベンチマーク・プロファイラ・差分テストの Python ドライバ 6 本およびシェルスクリプト内のインライン `python3` 呼び出しを Proteus Scheme へ移行する。なお Windows CI 専用の `tests/backend/run_windows_c99_native.py`、GitHub Pages 検証の `scripts/verify_pages_site.py`、`pytest` ベースの `tests/backend/test_bare_metal_proteus.py` は本 Issue のスコープ外（Python 維持）とする。

---

## 2. トレーサビリティ / Traceability
- 関連資料: [benchmarks/README.md](../../benchmarks/README.md)
- 前提 Issue: [1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md](1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [benchmarks/benchmark_stage2_vs_proteus.py](../../benchmarks/benchmark_stage2_vs_proteus.py)
- [ ] [benchmarks/run_bench_multi_scheme.py](../../benchmarks/run_bench_multi_scheme.py)
- [ ] [benchmarks/benchmark_proteus.py](../../benchmarks/benchmark_proteus.py)
- [ ] [benchmarks/benchmark_c_vs_x86.py](../../benchmarks/benchmark_c_vs_x86.py)
- [ ] [scripts/profile_lua_build.py](../../scripts/profile_lua_build.py)
- [ ] [tools/differential_test_proteus.py](../../tools/differential_test_proteus.py)
- [ ] [mk/bench.mk](../../mk/bench.mk)
- [ ] [tests/c99/](../../tests/c99/) 配下のシェルスクリプト（インライン `python3` 呼び出し整理）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1111-migrate-benchmark-profiler-and-differential-test-drivers-to-scheme`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 対象 6 ドライバおよびインライン `python3` 呼び出しが Proteus Scheme へ移行されること
- [ ] `mk/bench.mk` 配下のベンチマーク・プロファイル・差分テストターゲットが正常に完走すること
