---
ID: 1443
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom ハイブリッド翻訳検証（--tv-pass）のメモリ・多幅・キャリー命令対応 ＆ ループ自動カットポイント推論拡張 (ID: 1443)

## 1. 概要 / Summary
現状の [hybrid_tv.scm](../../src/axiom/equiv/hybrid_tv.scm) における `*htv-core-ops*` は純粋なレジスタ ALU・比較・条件分岐に限定されており、メモリアクセス（`%load` / `%store` / `%lea`）・多幅変換（`%sext` / `%zext` / `%trunc`）・キャリー演算（`%adc`）やループを含む実関数が `vm-only-unsupported-op` へフォールバックしやすい。下層の [symexec.scm](../../src/axiom/equiv/symexec.scm) および [normalize.scm](../../src/axiom/equiv/normalize.scm) はすでに RoW メモリ正規化や多幅・キャリーを扱えるため、入口側の命令・CFG カバレッジを拡張し、`--tv-pass=all` の実プログラム証明率を大幅に向上させる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md](../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1359 (Per-Pass Hybrid Translation Validation Mode)](closed/1000-1499/1359-axiom-equiv-per-pass-hybrid-translation-validation-mode.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [hybrid_tv.scm](../../src/axiom/equiv/hybrid_tv.scm)
- [ ] [prefilter.scm](../../src/axiom/equiv/prefilter.scm)
- [ ] [symexec.scm](../../src/axiom/equiv/symexec.scm)
- [ ] [simulation.scm](../../src/axiom/equiv/simulation.scm)
- [ ] [test_pass_hybrid_tv.scm](../../tests/axiom/test_pass_hybrid_tv.scm)
- [ ] [test_pass_hybrid_tv.sh](../../tests/axiom/test_pass_hybrid_tv.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1443-axiom-hybrid-tv-memory-and-loop-coverage`

1. <!-- polish-issue フェーズで詳細化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで詳細化 -->
