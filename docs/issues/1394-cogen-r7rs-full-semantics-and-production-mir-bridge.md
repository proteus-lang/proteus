---
ID: 1394
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen（第2二村射影）の R7RS 実用意味論拡張（クロージャ・末尾再帰・多値・継続・可変束縛）＆ 既存本番 MIR/LIR パイプライン直結 (ID: 1394)

## 1. 概要 / Summary
現行の Direct Cogen エンジン（[cogen.scm](../../src/workbench/cogen.scm) の `cogen-lower-ast` および [scheme_interp.scm](../../src/workbench/scheme_interp.scm)）は、主として小規模な式木（`LIR-CONST` / `LIR-BINOP` / `LIR-IF` / `LIR-SLOT-*` 等）を独自小 LIR へ降格して `lir-eval` で評価する構成に留まっており、R7RS-small の実用機能（クロージャ・自由変数捕獲・末尾再帰／相互 `letrec`・多値 `values`/`call-with-values`・可変束縛ボックス化・例外／継続境界）をカバーできていない。また、生成される残余表現が既存の本番 AOT/JIT パイプライン（`L_anf` → `100_contify` → `110_closure_convert` → `130_lir` → x86-64/AArch64/C/Wasm32）へ直接接続されていない。

本 Issue では、Direct Cogen の残余ターゲットを独自小 LIR から既存の本番 `L_anf` / `L_mir_ssa` パイプラインへ直結し、R7RS 実用サブセット全体（クロージャ・末尾呼び出し・多値・可変束縛・例外・衛生的マクロ展開済み構文）を第2二村射影でコンパイル可能にする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-22 言語ワークベンチ・Direct Cogen 設計書](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [Issue #1026 (Core ANF ステージ多相評価器 ＆ 二村射影統合)](./closed/1000-1499/1026-unify-core-anf-stage-poly-evaluator-and-futamura-projections.md)
- 連携・後続 Issue:
  - [Issue #1363 (PSDS フィールド粒度 BTA ＆ Fast/Opt プロファイル)](./closed/1000-1499/1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)
  - [Issue #1395 (Proteus Scheme フロントエンドの第2二村射影導出化)](./1395-scheme-frontend-second-futamura-projection-derivation-and-self-host.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [scheme_interp.scm](../../src/workbench/scheme_interp.scm)
- [ ] [eval_in_language.scm](../../src/core/eval_in_language.scm)
- [ ] [stage_impl.scm](../../lib/proteus/workbench/stage_impl.scm)
- [ ] [workbench_impl.scm](../../lib/proteus/workbench/workbench_impl.scm)
- [ ] [070_anf.scm](../../src/frontends/scheme/070_anf.scm)
- [ ] [100_contify.scm](../../src/frontends/scheme/100_contify.scm)
- [ ] [110_closure_convert.scm](../../src/frontends/scheme/110_closure_convert.scm)
- [ ] `tests/workbench/test_cogen_r7rs_production_bridge.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1394-cogen-r7rs-semantics-and-production-mir-bridge`

> （`polish-issue` フェーズで詳細化予定）

1. `derive-cogen-compiler` / `cogen-lower-ast` に本番 `L_anf`（`L-Residual-ANF` 互換）出力モードを追加し、`lambda`・`letrec`・末尾呼出し・`set!` ボックス化・`values`/`call-with-values`・`guard`/`raise`・`call/cc` 境界を直接残余化できるようにする。
2. ステージ多相評価器（`eval-core-anf` / `scheme_interp.scm`）の `Later` 辞書を拡張し、環境探索・構文ディスパッチ・静的アリティ検査を `Now` で蒸発させた残余 `L_anf` をそのまま `100_contify` → `110_closure_convert` → `130_lir` → ネイティブ ELF/C/Wasm32 へ流すブリッジを実装する。
3. 既存の `lir-eval` 向け小 LIR 経路との後方互換を維持しつつ、クロージャ・相互再帰・多値・例外を含む R7RS テスト群で `Now` 評価 vs Direct Cogen 導出ネイティブ実行の完全一致を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Direct Cogen（第2二村射影）がクロージャ・相互末尾再帰・多値・可変束縛・例外を含む R7RS 実用サブセットを既存本番 `L_anf` → LIR パイプラインへ残余化できること
- [ ] 残余 `L_anf` にメタ構文（`stage-*`）が残存せず（Tower Collapse）、ネイティブ ELF 実行結果が `Now` オラクルおよび手書き AOT コンパイラと 100% 一致すること
- [ ] 既存の `make test_workbench_cogen`・`make test_quadruple_futamura_oracle`・`make test_residual_anf_to_lir` にリグレッションがなく、Proteus 5 大品質ゲートを全通過すること
