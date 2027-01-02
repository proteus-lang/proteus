---
ID: 1364
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen --verify-oracle × PEG 反転ファザー × SRFI 252 Shrinking 統合（最小反例＋DualSourceSpan 構造化 S 式診断ループ） (ID: 1364)

## 1. 概要 / Summary
現行の Direct Cogen 自動差動オラクル `--verify-oracle`（[cogen.scm](../../src/workbench/cogen.scm) L1986〜2136 / [Issue #1137](./closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)）は、指定された単一入力ソースに対して LCG 乱数で変数環境ベクトルを振る実装に留まっている。

一方で Proteus にはすでに **`.peg` 文法反転ファザー（[fuzzer.scm](../../src/peg/fuzzer.scm) / [Issue #996](./closed/0500-0999/996-implement-self-dast-peg-fuzzing-triple-oracle-and-shrinking.md)）** と **SRFI 252 準拠 Shrinking 機構（[shrinker.sld](../../lib/proteus/property/shrinker.sld) / [Issue #1179](./closed/1000-1499/1179-implement-proteus-property-extensions-and-shrinker-integration.md)）** が存在するが、`--verify-oracle` に統合されていないため、
- `.peg` 文法から多様な合法・境界ゲストプログラムを自動生成して評価器バグを網羅探索できない、
- 複雑な入力で `Now` 評価とネイティブ ELF の不一致が出た際に最小反例へ自動縮約できない、
という課題が残っている。

本 Issue では `--verify-oracle` へ PEG 反転ファザー＋SRFI 252 Shrinking を統合し、最小反例・`DualSourceSpan`（ゲスト行/列＋評価器行/列）を `--diag-format=sexpr` の `(diagnostic ...)` で出力する AI 自己修復閉ループを完成させる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-22 言語ワークベンチ・インタプリタ生成アーキテクチャ](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [Issue #996 (Self-DAST PEG Fuzzing Triple Oracle & Shrinking)](./closed/0500-0999/996-implement-self-dast-peg-fuzzing-triple-oracle-and-shrinking.md)
  - [Issue #1137 (Unify Axiom AI Repair Protocol & Cogen Differential Oracle)](./closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [Issue #1179 (Proteus Property Extensions & Shrinker Integration)](./closed/1000-1499/1179-implement-proteus-property-extensions-and-shrinker-integration.md)
- 連携 Issue:
  - [Issue #1348 (Axiom 信頼境界仕様 ＆ 統一 AI 自己修復 (diagnostic ...) プロトコル)](./closed/1000-1499/1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)
  - [Issue #1361 (自律 AI スーパーオプティマイザ CLI ＆ 反例修復ループ)](./closed/1000-1499/1361-axiom-equiv-autonomous-superopt-cli-and-oracle-repair-loop.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [fuzzer.scm](../../src/peg/fuzzer.scm)
- [ ] [shrinker.sld](../../lib/proteus/property/shrinker.sld)
- [ ] [diagnostic.scm](../../src/core/diagnostic.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/workbench/test_cogen_oracle_fuzz_shrink.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1364-cogen-oracle-peg-fuzz-shrinking`

> （`polish-issue` フェーズで詳細化予定）

1. `--verify-oracle` に `--oracle-fuzz-grammar` / `--oracle-seed <N>` / `--oracle-cases <N>`（CWE-400 上限クランプ付き）を追加し、[fuzzer.scm](../../src/peg/fuzzer.scm) の最小導出高さベース文法反転で合法かつエッジケース（深ネスト・境界整数・空分岐等）のゲストプログラムを自動生成して `Now` 評価 vs コンパイル済み出力を差動比較する。
2. 不一致検出時、構文木・入力トークン列および環境値の双方に対して決定論的 Shrinking（DDMin / SRFI 252 Shrinker）を予算上限内で実行し、最小再現ゲストコード＋最小入力環境を自動抽出する。
3. 抽出した最小反例・期待値・実測値・`DualSourceSpan`（ゲスト側位置＋インタプリタ定義位置）を `--diag-format=sexpr` の統一 `(diagnostic ...)` S 式として出力する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--verify-oracle --oracle-fuzz-grammar` が `.peg` 文法から合法ゲストコードを自動生成し、意図的に注入した評価器/特化バグを確実に検出すること
- [ ] 検出された複雑な反例が Shrinking により最小再現ケースへ自動縮約され、同じシードで決定論的に再現すること
- [ ] `--diag-format=sexpr` 出力に最小反例と `DualSourceSpan`（ゲスト位置＋評価器位置）が完全な S 式として含まれること
- [ ] `make test_cogen_verify_oracle`、`make test_ai_repair_protocol`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
