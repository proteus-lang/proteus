---
ID: 1398
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 第3二村射影（`futamura-third-projection`）のカリー化脱却：宣言的言語仕様から専用 Direct Cogen を合成するメタ生成器 ＆ 既存バックエンドとのハイブリッド境界固定 (ID: 1398)

## 1. 概要 / Summary
現行の `futamura-third-projection`（[eval_in_language.scm](../../src/core/eval_in_language.scm) L4678–4684）は、`runtime-model` 引数をカリー化して `(lambda (spec) (futamura-second-projection spec runtime-model))` を返すだけの薄いクロージャラッパーに留まっており、真の意味で「言語仕様・値表現・ターゲット IR 契約から特化済み Direct Cogen コード（コンパイラ生成器）自体を合成する」第3二村射影としては未完成である。

同時に、[DSN-33-21](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) §1.1 が指摘する通り、古典的な自己適用 $\mathrm{mix}(\mathrm{mix}, \mathrm{mix})$ のナイーブな実行は停止性爆発とコード膨張を招き、また低水準バックエンド（レジスタ割付・命令スケジューリング・ABI・アセンブラ・ELF/DWARF 生成）は組合せ最適化・バイナリ合成領域であるため部分評価の責務外である。

本 Issue では、古典的自己適用の破綻を避けつつ **「値表現（Tagging / NaN-Boxing / Raw C ABI）・BTA 束・LIR 降格 Picopass 群の宣言的メタ仕様」から特化済み Direct Cogen モジュール自体を生成・融合出力する実質的な第3二村射影エンジン**へ `futamura-third-projection` を刷新し、あわせて **「Direct Cogen 層（フロントエンド＋ステージ特殊化）」と「共通ネイティブ基盤層（LIR 組合せ最適化＋多ターゲットバックエンド）」のハイブリッド境界契約・停止性／3-Stage 不動点ゲート**を明確に固定する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-22 言語ワークベンチ・Direct Cogen 設計書](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-13 型付き機械語 LIR ＆ 多重バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1026 (Core ANF ステージ多相評価器 ＆ 二村射影統合)](./closed/1000-1499/1026-unify-core-anf-stage-poly-evaluator-and-futamura-projections.md)
- 連携 Issue:
  - [Issue #1394 (Direct Cogen の R7RS 実用意味論拡張 ＆ 本番 MIR/LIR 直結)](./closed/1000-1499/1394-cogen-r7rs-full-semantics-and-production-mir-bridge.md)
  - [Issue #1395 (Proteus Scheme フロントエンドの第2二村射影導出化)](./closed/1000-1499/1395-scheme-frontend-second-futamura-projection-derivation-and-self-host.md)
  - [Issue #1396 (工学的第3二村射影 Picopass 合成の中下位パス展開)](./closed/1000-1499/1396-engineering-third-futamura-picopass-synthesis-for-lir-and-backends.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [eval_in_language.scm](../../src/core/eval_in_language.scm)
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [value_tagging.scm](../../src/workbench/value_tagging.scm) / [nan_boxing.scm](../../src/workbench/nan_boxing.scm) / [frame.scm](../../src/workbench/frame.scm)
- [ ] [nanopass_meta.scm](../../src/core/nanopass_meta.scm)
- [ ] [DSN-33-21](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
- [ ] `tests/workbench/test_third_futamura_cogen_synthesis.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1398-true-third-futamura-cogen-meta-generator`

> （`polish-issue` フェーズで詳細化予定）

1. メタ仕様レコード（値表現モデル、BTA 束規則、ターゲット境界 IR スキーマ、`define-picopass` 降格規則群、CWE-400 Fuel/深度上限）を定義し、`futamura-third-projection` が実行時分岐（`runtime-model` 判定等）を事前蒸発させた**スタンドアロン Direct Cogen ソースコード（Scheme モジュール）**を直接合成できるようにする。
2. 合成された Cogen が生成するコンパイラ出力と、手書き `derive-cogen-compiler` の生成結果・実行結果が 5-Way 差分オラクル（`verify-core-anf-five-way-equivalence`）で 100% 一致し、かつ不要な実行時モデル分岐が消去されていることを検証する。
3. 「Direct Cogen が生成する上位層（構文・意味論・特殊化）」と「固定基盤として維持する下位層（レジスタ割付・命令スケジューリング・ABI・ELF/DWARF 生成）」の IR 境界契約（`L_anf` / Typed `L_mir_ssa`）および 3-Stage 固定点検証ルールを [DSN-33-21](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) と自動テストに固定する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `futamura-third-projection` が単なるクロージャカリー化ではなく、メタ仕様（値表現・BTA・ターゲット契約）に特化したスタンドアロン Direct Cogen コードを合成し、実行時モデル分岐を消去できること
- [ ] 合成された Cogen から導出したコンパイラが、既存 `futamura-second-projection` および `Now` オラクルと 5-Way 等価性検証で 100% 一致すること
- [ ] CWE-400 停止性上限（Fuel / 深度 / コードサイズ）およびハイブリッド境界契約テスト（生成 Cogen の出力が `verify-anf` / `verify-mir-ssa` を通過し下流バックエンドへ無改修で接続できること）が 100% PASS すること
- [ ] Proteus 5 大品質ゲート（`verify_zero_gauche`, `lint_sexpr`, `verify_module_headers`, `./bootstrap.sh`, 回帰テスト群）を全通過すること
