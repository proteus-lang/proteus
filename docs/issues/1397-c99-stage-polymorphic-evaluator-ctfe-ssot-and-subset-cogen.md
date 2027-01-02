---
ID: 1397
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] C99 フロントエンドのステージ多相評価器・CTFE 単一ソース化 ＆ Stream/CPS・PSDS 統合による C サブセット第2二村射影導出 (ID: 1397)

## 1. 概要 / Summary
現在の C99/C11 フロントエンド（[sema.scm](../../src/frontends/c99/sema.scm)・[c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm)・[lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)）では、コンパイル時定数式評価（ICE / CTFE）と実行時 MIR/LIR 降格が別々の評価ロジックとして手書きされており、Direct Cogen（第2二村射影）の対象にもなっていない。

一方で、C99/C11 全体（複雑なプリプロセッサや CPython 3.12 級の大規模 TU）をナイーブな部分評価にそのまま載せるとコンパイル時間・メモリ消費が破綻しやすい。本 Issue では、[Issue #1362](./closed/1000-1499/1362-cogen-stream-cps-zero-ast-peg-to-lir-lowering.md)（Stream/CPS ゼロ AST 降格）・[Issue #1363](./closed/1000-1499/1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)（PSDS BTA）・[Issue #1388](./closed/1000-1499/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)（Strict Typed `L_mir_ssa`）を前提に、まず **C サブセットの式・文・型レイアウト評価をステージ多相評価器（`Now` = CTFE・参照オラクル / `Later` = Typed `L_mir_ssa` 残余化）として単一ソース化**し、Direct Cogen による第2二村射影コンパイラ導出および大規模 TU（Lua/CPython 級）での時間・RSS 予算適合性を実証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-11 多言語フロントエンド（C99/Scheme）共通基盤 ＆ CTFE アーキテクチャ設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
- 前提・連携 Issue:
  - [Issue #1362 (Stream / CPS 直結パース＆降格)](./closed/1000-1499/1362-cogen-stream-cps-zero-ast-peg-to-lir-lowering.md)
  - [Issue #1363 (PSDS フィールド粒度 BTA ＆ Fast/Opt プロファイル)](./closed/1000-1499/1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)
  - [Issue #1369 (Direct Cogen 自己再生固定点 ＆ 多言語拡張)](./closed/1000-1499/1369-cogen-multilang-fixpoint-and-quadruple-oracle-ci-gate.md)
  - [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./closed/1000-1499/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm)
- [ ] [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [eval_in_language.scm](../../src/core/eval_in_language.scm)
- [ ] `tests/c99/test_c99_stage_poly_ctfe_and_cogen.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1397-c99-stage-poly-ctfe-and-subset-cogen`

> （`polish-issue` フェーズで詳細化予定）

1. C99 の整数定数式・型サイズ・配列／構造体オフセット・制御構文・関数呼出しを扱うステージ多相評価器（`<c-stage-dict>`：`Now`＝CTFE ＆ 参照意味論、`Later`＝Typed `L_mir_ssa` 発行）を設計し、既存の二重化された CTFE 評価と式降格を段階的に単一ソース化する。
2. Stream/CPS 降格（`#1362`）と PSDS フィールド粒度 BTA（`#1363`）を接続し、構造体レイアウトや静的型情報をコンパイル時に完全蒸発させつつ、C サブセットに対する第2二村射影導出コンパイラを自動生成する。
3. 既存の C99 コンパイラ（`bin/proteus-cc`）・ホスト GCC・`Now` 評価器間の 3 者差分オラクルおよび `test_c99_large_tu_budget` 相当のコンパイル時間・Peak RSS 予算計測を行い、本編 C99 フロントエンドへの段階移行可否を定量判定する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] C99 定数式（CTFE）と式降格の共通サブセットが単一のステージ多相評価器から駆動され、`Now` 評価・第2射影導出コード・既存 `proteus-cc`・ホスト GCC の 4 者結果が 100% 一致すること
- [ ] 構造体・配列・ポインタ・制御構造・関数を持つ C サブセットに対して Direct Cogen でコンパイラを導出でき、生成コードに残余型ディスパッチが残らないこと
- [ ] 既存の C99 全テスト群（`test_c99_*` / `test_c99_large_tu_budget` / `test_cpython_tu_budget`）にリグレッション（時間・RSS・出力）がなく、Proteus 5 大品質ゲートを全通過すること
