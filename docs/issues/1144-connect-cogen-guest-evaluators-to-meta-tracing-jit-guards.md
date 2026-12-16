---
ID: 1144
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen 導出ゲスト評価器へのメタトレーシング JIT (jit-merge-point! / jit-guard-type!) 自動接続 (ID: 1144)

## 1. 概要 / Summary
現在 [`src/jit/core/annotations.scm`](../../src/jit/core/annotations.scm) の `(jit-merge-point! ...)`・`(jit-guard-type! ...)` と [`src/jit/runtime/deopt.scm`](../../src/jit/runtime/deopt.scm) のスナップショット機構は実装されているが、[`src/workbench/`](../../src/workbench/) 側のゲスト言語評価器から直接利用できる自動配線が未接続となっている。[DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) §6.1 および [DSN-33-23](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md) に基づき、ゲスト評価器ループ／型分岐への `@loop-header` / `@guard` アノテーションから内因的メタトレーシング JIT および Deopt 復元を自動有効化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-22 §6.1 (インタプリタへの `@loop-header` / `@guard` アノテーションによる JIT 自動有効化)](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md#61-インタプリタへの-loop-header--guard-アノテーションによる-jit-自動有効化)
  - [DSN-33-23 (内因的メタトレーシング JIT アーキテクチャ設計書)](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
  - [REQ-01 (REQ-FR-04, REQ-FR-05)](../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm), [frame.scm](../../src/workbench/frame.scm)
- [ ] [annotations.scm](../../src/jit/core/annotations.scm), [deopt.scm](../../src/jit/runtime/deopt.scm), [case_b_eval.scm](../../src/jit/case_b_eval.scm)
- [ ] `tests/workbench/`, `tests/jit/`

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1144-connect-cogen-guest-evaluators-to-meta-tracing-jit-guards`

1. （`polish-issue` にてワークベンチアノテーション構文・ゲストフレーム→Deopt スナップショット変換・トレース特化ベンチマーク基準を確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] ゲスト評価器の `@loop-header` / `@guard` アノテーション付き DSL でホットループがトレース JIT コンパイルされ、型ガード失敗時に損失ゼロでインタプリタ状態へ Deopt 復元すること。
- [ ] 非 JIT 実行（`Now`）と JIT トレース実行の出力意味論が 100% 一致すること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）を PASS すること。
