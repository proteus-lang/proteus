---
ID: 1449
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] --tv-pass × Csmith / EMI / セルフホスト Nightly 翻訳検証ファジング ＆ Tiered JIT（バイトコード ↔ 生成 x86-64 LIR）ミニ等価検証 (ID: 1449)

## 1. 概要 / Summary
最適化パスのサイレント誤コンパイルや #1442 のような Tiered JIT 固有の不具合を、テスト失敗やクラッシュの前に反例付きで自動検知するため、2 方向の継続検証網を整備する。第 1 に Csmith / EMI / セルフホストビルドの一部を `--tv-pass=128,132c,133` 付きで Nightly 実行する翻訳検証ファジング基盤を構築する。第 2 に VM バイトコード意味論と Tier 1 生成 x86-64 LIR のミニ等価検証へ Axiom `equiv` を転用し、JIT コード生成の回帰を早期捕捉する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1359 (Per-Pass Hybrid Translation Validation Mode)](closed/1000-1499/1359-axiom-equiv-per-pass-hybrid-translation-validation-mode.md)
  - [Issue #1442 (Tiered JIT Segfault at Hot Loop Threshold)](closed/1000-1499/1442-tiered-jit-segfault-at-hot-loop-threshold-in-axiom-vm-prefilter.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [hybrid_tv.scm](../../src/axiom/equiv/hybrid_tv.scm)
- [ ] [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [ci.yml](../../.github/workflows/ci.yml)
- [ ] `src/jit/`（Tier 1 生成 LIR 抽出フック・境界確認）
- [ ] `tests/axiom/`・`tests/jit/`（Nightly TV ファジング / JIT ミニ TV テスト）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1449-axiom-tv-fuzzing-and-tiered-jit-tv`

1. <!-- polish-issue フェーズで詳細化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで詳細化 -->
