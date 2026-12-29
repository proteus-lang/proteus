---
ID: 1357
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom equiv normalize.scm の真の O(1) 整数 ID Hash-Consing E-DAG 化 ＆ mod 2^64 分配則・多倍長キャリー伝播正規化 (ID: 1357)

## 1. 概要 / Summary
現行の記号式正規化器（[normalize.scm](../../src/axiom/equiv/normalize.scm)）を監査したところ、`%equiv-intern`（L60〜85）は以下の実装になっている。
- 式全体を毎回 `open-output-string` + `write` で文字列へシリアライズし、連想リスト（`alist`）に対して `assoc` で線形探索している。
- このため、1 回のノード登録コストが $O(N \cdot |\text{expr}|)$ に悪化しており、大型基本ブロックや多倍長キャリー演算で `*proof-equiv-max-nodes* = 2048` のノード予算・ステップ予算に早期到達してしまう。
- また、mod $2^{64}$ 剰余環上の完全な多項式標準形（分配則 $2(x+y) \to 2x + 2y$、シフト→定数乗算統一、同類項集約）および多倍長加算のキャリー伝播正規化（`adc` / オーバーフローフラグの共通表現化）が部分的である。

本 Issue では、`%equiv-intern` を **整数ノード ID ベースのバケットハッシュテーブルによる真の $O(1)$ Hash-Consing DAG** へ刷新し、構造比較を整数比較（`=`）へ高速化すると同時に、mod $2^{64}$ 線形式・キャリー正規化を強化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1039 (Multi-Matching Points & Guarded Fallback Simulation)](./closed/1000-1499/1039-implement-multi-matching-points-and-guarded-fallback-simulation.md)
  - [normalize.scm](../../src/axiom/equiv/normalize.scm)
  - [symexec.scm](../../src/axiom/equiv/symexec.scm)
- 連携 Issue:
  - [Issue #1359 (Pass 128/132c/133 向けハイブリッド翻訳検証モード --tv-pass)](./1359-axiom-equiv-per-pass-hybrid-translation-validation-mode.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [normalize.scm](../../src/axiom/equiv/normalize.scm)
- [ ] [symexec.scm](../../src/axiom/equiv/symexec.scm)
- [ ] [simulation.scm](../../src/axiom/equiv/simulation.scm)
- [ ] `tests/axiom/test_axiom_hash_consing_dag.scm`（新規：O(1) 構造共有・mod 2^64・キャリー正規化・性能テスト）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1357-axiom-equiv-o1-hash-consing-dag-and-carry-norm`

> （`polish-issue` フェーズで詳細化予定）

1. [normalize.scm](../../src/axiom/equiv/normalize.scm) に固定バケット数（例：256/512）の純粋 Scheme ハッシュテーブルと一意整数ノード ID（`(op child-id1 child-id2 ...)` によるボトムアップハッシュ）を導入し、`open-output-string` + `assoc` を撤廃する（TCB 制約：ゼロローカル `set!`・2 引数算術・ノード数上限厳守）。
2. mod $2^{64}$ 剰余環上の標準形正規化（定数倍分配、`(shl x k)` → `(mul (2^k mod 2^64) x)`、加算項ソート＆同類項係数合算 mod $2^{64}$）と、多倍長キャリー／オーバーフロー表現（`sym-carry` / `sym-uaddo`）の共通正規化を追加する。
3. 既存の `test_axiom_simulation` / `test_axiom_equiv_of_meets` / `test_proof_equiv_v2` に加え、大型 DAG（500+ 命令）での検証レイテンシ比較テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `%equiv-intern` が `open-output-string` / 線形 `assoc` を使わず整数 ID バケットハッシュで $O(1)$ 平均時間動作すること
- [ ] 分配則・シフト統一・同類項集約・キャリー伝播を含む算術等価問題が `bv_solver` を呼ばずに DAG 正規化だけで即座に閉じ、誤変換はすべて拒否されること
- [ ] 大型基本ブロックに対する正規化スループットが従来比で大幅に改善すること
- [ ] `make test_axiom_simulation`、`make test_axiom_equiv_of_meets`、`make verify_kernel_boundary`、`./bootstrap.sh` がすべて PASS すること
