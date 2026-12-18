---
ID: 1107
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-18
---

# [FEAT/ENH] Phase 1: 統計回帰検証スクリプト群（stats_regression / verify_regression）の Proteus Scheme 移行 (ID: 1107)

## 1. 概要 / Summary

Welch の t 検定（Lanczos 近似 `lgamma`・Lentz 連分数による正則化不完全ベータ関数 `incbeta`・Student-t 上側確率 `student-t-sf`・Welch–Satterthwaite 自由度算出）および JSON ベースライン比較・Markdown/JSON レポート生成を行う以下 3 本の Python スクリプトを、[`lib/core/json.scm`](../../../../lib/core/json.scm) および R7RS 互換の純粋 Scheme 実装へ移行した。

- `benchmarks/stats_regression.py` → [benchmarks/stats_regression.scm](../../../../benchmarks/stats_regression.scm)
- `benchmarks/verify_regression.py` → [benchmarks/verify_regression.scm](../../../../benchmarks/verify_regression.scm)
- `tests/compiler/test_verify_regression.py` → [tests/compiler/test_verify_regression.scm](../../../../tests/compiler/test_verify_regression.scm)

あわせて、Phase 3（[Issue #1111](../../1111-migrate-benchmark-profiler-and-differential-test-drivers-to-scheme.md)）で移行予定の [`benchmarks/benchmark_proteus.py`](../../../../benchmarks/benchmark_proteus.py) が利用していた `check_regression()` を、Scheme 側 `--trio-check` 経由の委譲へ切り替え、旧 Python スクリプト 3 本を重複なく削除した。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [benchmarks/README.md](../../../../benchmarks/README.md)（§6 正典性能ベースライン / §7 継続的性能監視と回帰検知）
  - [docs/requirements/REQ-01-system_requirements.md](../../../requirements/REQ-01-system_requirements.md)（`REQ-NFR-03` 性能 ＆ 統計的回帰防止）
  - [docs/processes/MNG-01-document_ledger.md](../../../processes/MNG-01-document_ledger.md)
- 関連 Issue:
  - 先行実績: [Issue #1106 (Phase 1: Tier 1 Python スクリプト群の Scheme 移行 ＆ RUN_PROTEUS_SCRIPT 基盤)](1106-migrate-tier1-codegen-and-verifier-scripts-to-scheme.md)
  - 元仕様: [Issue #1096 (ベースライン移植 ＆ Welch's t-test 統計回帰検定統合)](1096-port-benchmark-baselines-and-welch-t-test.md)
  - 後続移行: [Issue #1111 (Phase 3: ベンチマークドライバ群の Scheme 移行 — `benchmark_proteus.py` 含む)](../../1111-migrate-benchmark-profiler-and-differential-test-drivers-to-scheme.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成（Proteus Scheme 実装・テスト）
- [x] [`benchmarks/stats_regression.scm`](../../../../benchmarks/stats_regression.scm)（統計回帰コア・CWE ガード・`verify-regression-opts`・`check-trio-regression`・Markdown/JSON レポート生成）
- [x] [`benchmarks/verify_regression.scm`](../../../../benchmarks/verify_regression.scm)（薄い CLI エントリポイント：`--baseline`, `--current`, `--threshold-*`, `--p-value`, `--baseline-iters`, `--current-iters`, `--strict`, `--no-stats`, `--report`, `--json-out`, `--trio-check`, `--trio-threshold`, `-v`, `-h`）
- [x] [`tests/compiler/test_verify_regression.scm`](../../../../tests/compiler/test_verify_regression.scm)（統計関数単体テスト・正典 vs 最新 E2E・合成回帰/高分散/厳格/サイズ/命令数・Trio 互換・CWE-22/400 セキュリティテスト：73 アサーション）

### 置換・削除済み（旧 Python スクリプト）
- [x] `benchmarks/stats_regression.py`（削除）
- [x] `benchmarks/verify_regression.py`（削除）
- [x] `tests/compiler/test_verify_regression.py`（削除）

### 更新済み（ビルド・連携・ドキュメント）
- [x] [`benchmarks/benchmark_proteus.py`](../../../../benchmarks/benchmark_proteus.py)（`from stats_regression import ...` を撤去し、`check_regression()` を `benchmarks/verify_regression.scm --trio-check` 呼び出しへ委譲）
- [x] [`mk/bench.mk`](../../../../mk/bench.mk)（`bench_verify` および `test_verify_regression` を `$(RUN_PROTEUS_SCRIPT)` 実行へ切替）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`lint_sexpr` 対象へ新規 `.scm` 3 本を追加）
- [x] [`.github/workflows/ci.yml`](../../../../.github/workflows/ci.yml)（`make test_verify_regression` が `RUN_PROTEUS_SCRIPT` 経由の `gosh` フォールバックで動作することを確認）
- [x] [`benchmarks/README.md`](../../../../benchmarks/README.md)（§7 コマンド例を Scheme 版へ更新）
- [x] [`docs/processes/MNG-01-document_ledger.md`](../../../processes/MNG-01-document_ledger.md)（`verify_regression.py` → `verify_regression.scm` 更新）
- [x] [`.agents/skills/strategic-innovation-planning/SKILL.md`](../../../../.agents/skills/strategic-innovation-planning/SKILL.md) / [`.agents/skills/refine-existing-feature/SKILL.md`](../../../../.agents/skills/refine-existing-feature/SKILL.md) / [`.agents/agents/information-technology-strategist.agent.md`](../../../../.agents/agents/information-technology-strategist.agent.md)（`verify_regression.py` 参照を `verify_regression.scm` へ同期）

### 参照ライブラリ
- [`lib/core/json.scm`](../../../../lib/core/json.scm)（`json-read`, `json-write`, `json-nesting-depth-limit`, `json-number-of-character-limit`）
- [`lib/core/math.scm`](../../../../lib/core/math.scm)（`<flonum>` $10^6$ マイクロ単位仕様・`<ratnum>`/`<bignum>` 正確数仕様）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1107-migrate-statistical-regression-scripts-to-scheme`

### 4.1 設計要点
1. **Proteus `<flonum>` $10^6$ 精度制約の回避**: 標本統計量（`mean`, `var`, `se1`, `se2`, `denom`, `df`）は正確有理数（`<ratnum>`）、特殊関数群（`fp-exp`, `fp-log`, `fp-lgamma`, `fp-erfc`, `fp-betacf`, `incbeta`, `student-t-sf`）は $S = 10^{12}$ スケール正確整数演算で実装し、`bin/proteus` と `gosh` で同一精度（$10^{-10}$ 未満誤差）を達成した。
2. **RFC 8259 JSON 出力**: `json-write` へ渡す数値は `(inexact ...)` または整数へ正規化した。
3. **セキュリティ対策**: `validate-safe-path`（CWE-22/73）、`read-file-bounded`（5 MiB CWE-400 上限）＋`json-nesting-depth-limit` (`64`)、正確数 CWE-369 ゼロ除算ガード、有限反復上限（CWE-835）、CLI 引数 CWE-20 厳格検証、`shell=False` 委譲（CWE-78）を実装した。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] [`benchmarks/stats_regression.scm`](../../../../benchmarks/stats_regression.scm), [`benchmarks/verify_regression.scm`](../../../../benchmarks/verify_regression.scm), [`tests/compiler/test_verify_regression.scm`](../../../../tests/compiler/test_verify_regression.scm) が実装され、`./bin/proteus`（`make test_verify_regression`）と `gosh`（`RUN_SCHEME` フォールバック）の双方で 73/73 アサーション・CLI スモークが PASS した
- [x] `canonical_baseline.json` vs `latest.json` 比較において、既存 Python 版と一致する Welch `t` / `p` 値（`fib_30`: `t=-44.09, p=1.0000`, `vector_100k`: `t=-1.70, p=0.9500`）および妥当な Markdown / RFC 8259 JSON レポート出力を確認した
- [x] [`benchmarks/benchmark_proteus.py`](../../../../benchmarks/benchmark_proteus.py) の `check_regression()` が旧 `stats_regression.py` 無しで動作し、有意回帰・高分散 WARN・strict FAIL・非互換スキーマ全ケースを正しく判定した
- [x] 旧 Python 3 本が削除され、リポジトリ全体（`docs/issues/` 外）に残留参照がないことを確認した
- [x] 全必須品質ゲート PASS:
  - `make verify_zero_gauche` (PASS)
  - `make lint_sexpr` (420 files balanced, 新規 3 `.scm` 含む) ＆ `make test_lint_sexpr` (23/23 OK)
  - `make test_r7rs_traceability` (100% PASS)
  - `make test_verify_regression` (`./bin/proteus` 73/73 PASS & `gosh` フォールバック 73/73 PASS)
  - `bash .githooks/pre-commit` (PASS)
  - `./bootstrap.sh`（14 モジュール・`stage2-modular == stage3-modular` SHA-256 `3e286a0c588a001900769668e057a9effb506c153a892cfa5ae00517141e701d` 一致）
  - `make test_fast`（Tier 1–3 全 PASS）
