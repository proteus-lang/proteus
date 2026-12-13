---
ID: 1107
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Phase 1: 統計回帰検証スクリプト群（stats_regression / verify_regression）の Proteus Scheme 移行 (ID: 1107)

## 1. 概要 / Summary
Welch の t 検定（連分数・`lgamma` Lanczos 近似）および JSON ベースライン比較を行う `benchmarks/stats_regression.py`, `benchmarks/verify_regression.py`, `tests/compiler/test_verify_regression.py` を [lib/core/json.scm](../../lib/core/json.scm) を用いて Proteus Scheme へ移行する。

---

## 2. トレーサビリティ / Traceability
- 関連資料: [benchmarks/README.md](../../benchmarks/README.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [benchmarks/stats_regression.py](../../benchmarks/stats_regression.py)
- [ ] [benchmarks/verify_regression.py](../../benchmarks/verify_regression.py)
- [ ] [tests/compiler/test_verify_regression.py](../../tests/compiler/test_verify_regression.py)
- [ ] [lib/core/json.scm](../../lib/core/json.scm)
- [ ] [lib/core/math.scm](../../lib/core/math.scm)
- [ ] [mk/bench.mk](../../mk/bench.mk)
- [ ] [.github/workflows/ci.yml](../../.github/workflows/ci.yml)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1107-migrate-statistical-regression-scripts-to-scheme`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 統計計算・JSON 比較・単体テストが Proteus Scheme で実装され、既存 Python 版と同等の判定精度を満たすこと
- [ ] `mk/bench.mk` および CI の検証ゲートを通過すること
