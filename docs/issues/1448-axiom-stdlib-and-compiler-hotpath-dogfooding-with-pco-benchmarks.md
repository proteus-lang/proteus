---
ID: 1448
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Proteus 標準ライブラリ・ランタイムホットパスへの define/verified・define/total・定数時間検証ドッグフーディング ＆ PCO 実測ベンチマーク (ID: 1448)

## 1. 概要 / Summary
現状、`define/total`・`define/verified`・`with-reuse` の利用は [verified_stdlib.scm](../../lib/proteus/axiom/verified_stdlib.scm) と単体テストに限られ、`lib/core/` や `src/` の本番コードには未展開である。境界アクセス・暗号・エンコード処理（SHA-256・UTF-8 デコーダ・バイトベクタ操作・バイナリ出力等）へ `define/verified`・`define/total`・定数時間検証（`AXIOM-SEC-003`）を段階適用し、Axiom による BCE / Fuel 省略・FBIP 再利用が実ベンチマークに与える効果を `benchmarks/` で定量計測して Proof-Carrying Optimization (PCO) の実効性を実証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [guide_axiom_verification.md](../guides/guide_axiom_verification.md)
  - [Issue #1339 (define/verified Refinement Types and Hybrid BCE)](closed/1000-1499/1339-axiom-define-verified-refinement-types-and-hybrid-bce.md)
  - [Issue #1341 (with-reuse FBIP DSL and Perceus Contract Bridge)](closed/1000-1499/1341-axiom-user-with-reuse-fbip-dsl-and-perceus-contract-bridge.md)
  - [Issue #1342 (Tactic and Stdlib Dogfooding)](closed/1000-1499/1342-axiom-tactic-and-stdlib-dogfooding-define-total-and-theorems.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [verified_stdlib.scm](../../lib/proteus/axiom/verified_stdlib.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] [test_axiom_tactics_and_dogfood.scm](../../tests/axiom/test_axiom_tactics_and_dogfood.scm)
- [ ] `lib/core/`（対象ホットパスの選定・段階適用）
- [ ] `benchmarks/`（PCO BCE / Fuel 省略 / FBIP 実効ベンチマーク追加）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1448-axiom-stdlib-hotpath-dogfooding-and-bench`

1. <!-- polish-issue フェーズで詳細化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで詳細化 -->
