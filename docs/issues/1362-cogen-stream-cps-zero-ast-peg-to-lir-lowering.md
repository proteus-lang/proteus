---
ID: 1362
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen ストリーム / CPS 直結パース＆降格（PEG セマンティックアクション→Later 辞書直結による中間 AST 割付ゼロ化） (ID: 1362)

## 1. 概要 / Summary
現行の Direct Cogen ワークベンチ経路（[cogen.scm](../../src/workbench/cogen.scm) / [workbench_impl.scm](../../lib/proteus/workbench/workbench_impl.scm)）では、`.peg` パーサで一度ゲスト AST ノードをヒープ上に構築してからステージ多相特化器（`%cogen-host-specialize` 等）を走らせる 2 段階構成となっている。このため大規模な DSL ソースを入力した場合、中間 AST の大量割付と GC 負荷がコンパイル速度・メモリ消費のボトルネックになる。

本 Issue では、[DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) §3.3 の設計を Direct Cogen 生成物へ本接続し、PEG パーサ（[runtime.scm](../../src/peg/runtime.scm)）のセマンティックアクションへ CPS（継続渡しスタイル）で `stage-specialize`（Later 辞書）を直結することで、構文一致と同時に直接 LIR 命令をアペンドし、中間 AST ヒープ割付を完全消去する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-22 言語ワークベンチ・インタプリタ生成アーキテクチャ](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [Issue #1134 (Zero-Gauche Direct Cogen & Workbench Library)](./closed/1000-1499/1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
- 連携 Issue:
  - [Issue #1363 (PSDS フィールド粒度 BTA ＆ Fast/Opt コンパイルプロファイル)](./1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [workbench_impl.scm](../../lib/proteus/workbench/workbench_impl.scm)
- [ ] [stage_impl.scm](../../lib/proteus/workbench/stage_impl.scm)
- [ ] [runtime.scm](../../src/peg/runtime.scm)
- [ ] `tests/workbench/test_cogen_stream_cps_lowering.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1362-cogen-stream-cps-zero-ast-lowering`

> （`polish-issue` フェーズで詳細化予定）

1. PEG アクションのバックトラック安全性（選択演算子 `/` 失敗時の未確定 LIR 出力ロールバック＝トランザクションマーク／リワインドバッファ）を設計し、誤った副作用出力を防止する。
2. `derive-cogen-compiler` に `--stream-cps`（デフォルト有効化可能な融合パス）を実装し、PEG マッチ成功時に AST コンストラクタ生成をスキップして Later 辞書の LIR エミッタへ直接値・`DualSourceSpan` を渡す。
3. 従来の 2 段階 AST 経路と Stream/CPS 直結経路の間で生成 LIR・実行結果が完全一致すること、および大規模入力時のヒープ割付量・コンパイル時間が有意に削減されることをベンチマーク検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Stream / CPS 直結モードで中間 AST ノードの割付を行わずに PEG 入力から直接 LIR 命令列が生成されること
- [ ] PEG 選択演算子 `/` のバックトラック発生時に未確定 LIR 命令が完全に巻き戻され、2 段階 AST 経路と出力結果が 100% 一致すること
- [ ] `DualSourceSpan` の行・列情報欠落がなく、大規模 DSL 入力でのメモリ使用量・コンパイル時間が有意に改善すること
- [ ] `make test_workbench_cogen`、`make test_peg_self_hosting`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
