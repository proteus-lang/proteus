---
ID: 1092
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Tier-1 昇格における極小関数の除外条件の精査 (ID: 1092)

## 1. 概要 / Summary
Issue #1083 の調査で、チェーン末端の関数本体が `(+ x 1)` のときだけ `promotions=0` となり、`(+ (* x 3) 1)` 等では `promotions=1` となることを確認した。昇格器の最小サイズ判定（`%cng-collect-tier1-closure` の `sz < 6`）またはバイトコード側のインライン化による除外の疑いがある。意図した最適化か、取りこぼしかを切り分ける。

---

## 2. トレーサビリティ / Traceability
- 関連: [Issue #1083](1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md) / [Issue #1091](1091-establish-suite2-baseline-and-tier1-promotion-diagnostics.md)
- 再現: 末端関数のみ差し替えた 5 段チェーン（定義順に f5→f0、`run` が 30 万回呼ぶ）。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [compile_and_go.scm](../../src/driver/compile_and_go.scm)（L1173- `%cng-collect-tier1-closure`）
- [ ] [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)（L661 `%vm-tier1-collect-callees-ctx`）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1092-review-tier1-promotion-minimum-size-condition`

1. #1091 の診断で除外理由を特定する（先行）。
2. 意図した最適化なら理由をコメント・ドキュメント化して Close。取りこぼしなら最小サイズ判定を見直す。
3. 修正する場合は再現ケースを回帰テスト化し、`fib`/`loop` が 10% 超退行しないことを確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 除外の原因が特定され、意図的か否かが記録されている。
- [ ] 修正した場合は回帰テストが追加され、全品質ゲートが PASS。
