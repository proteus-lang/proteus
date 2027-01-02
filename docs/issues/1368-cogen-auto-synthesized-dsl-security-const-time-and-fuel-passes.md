---
ID: 1368
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Direct Cogen による DSL 特化セキュリティ検証パス自動合成（:secret 定数時間性・境界安全・Fuel 上限を生成 <dsl>c へ焼き込み） (ID: 1368)

## 1. 概要 / Summary
暗号プロトコル・パケットフィルタ・セキュリティ検知ルール（`cti-ql` 等）・金融ルールのような高信頼ドメイン DSL では、DSL スクリプトの作者（人間または AI）が誤って「秘密値に依存する分岐（タイミングサイドチャネル：CWE-208）」「境界外メモリアクセス（CWE-119/125）」「無限ループ（CWE-835）」を混入させるリスクがある。

Proteus にはすでに Axiom の定数時間・ABI 安全チェッカ（[security_check.scm](../../src/axiom/equiv/security_check.scm)）・`typed_lir.scm`・Self-SAST ルールエンジン・Fuel 強制注入機構が存在するが、現状は Direct Cogen が生成する `<dsl>c` の内部パイプラインへドメイン固有の強制不変条件を自動合成・焼き込む仕組みがない。

本 Issue では、DSL 評価器定義に付与したセキュリティポリシー属性（`:secret-fields`, `:max-fuel`, `:require-const-time #t`, `:forbid-heap-alloc #t`）を `derive-cogen-compiler` が読み取り、**生成される `<dsl>c` 自体に必須検証パスを自動焼き込み**することで、「どのユーザーがどんな DSL スクリプトを書いても `<dsl>c` を通過した出力は必ず定数時間・境界安全・停止保証を満たす」仕組みを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-22 言語ワークベンチ・インタプリタ生成アーキテクチャ](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [security_check.scm](../../src/axiom/equiv/security_check.scm)
  - [sast.scm](../../src/core/sast.scm)
  - [cogen.scm](../../src/workbench/cogen.scm)
- 連携 Issue:
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./closed/1000-1499/1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1348 (Axiom 信頼境界仕様 ＆ 統一 AI 自己修復 (diagnostic ...) プロトコル)](./closed/1000-1499/1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)
  - [Issue #1366 (生成 <dsl>c マルチバックエンド輸出工場対応)](./closed/1000-1499/1366-cogen-generated-dslc-multi-backend-export-and-dsl-examples.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [workbench_impl.scm](../../lib/proteus/workbench/workbench_impl.scm)
- [ ] [security_check.scm](../../src/axiom/equiv/security_check.scm)
- [ ] [sast.scm](../../src/core/sast.scm)
- [ ] [diagnostic.scm](../../src/core/diagnostic.scm)
- [ ] `tests/workbench/test_cogen_dsl_security_policy.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1368-cogen-auto-synthesized-dsl-security-passes`

> （`polish-issue` フェーズで詳細化予定）

1. DSL 評価器仕様（`define-dsl-policy` / 評価器メタデータ）に `:secret-fields`・`:require-const-time`・`:max-fuel`・`:memory-budget`・`:forbid-unbounded-loops` の宣言スキーマを導入する。
2. `derive-cogen-compiler` がポリシーに応じて生成 `<dsl>c` のコンパイルパイプラインへ以下を自動合成・固定する（ユーザーがフラグで迂回できない Fail-Closed 構成）：
   - 秘密フィールドへの `:secret` テイント付与 → [security_check.scm](../../src/axiom/equiv/security_check.scm) による定数時間性検査（`AXIOM-SEC-003` / CWE-208）
   - ループ・再帰への自動 Fuel カウンタ注入または `define/total` 停止性強制
   - 違反時にゲスト DSL の行・列（`DualSourceSpan`）を特定して `(diagnostic ...)` を出力
3. 秘密キー比較 DSL およびパケット／ルール評価 DSL において、意図的な秘密分岐・無限ループが `<dsl>c` コンパイル時に確実に拒否され、分岐レス（`%cmov`/ビットマスク）実装が通過することを検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `:require-const-time #t` を宣言した DSL 評価器から生成された `<dsl>c` が、秘密値に依存する分岐・テーブル参照を含むゲスト DSL を `AXIOM-SEC-003` + `DualSourceSpan` で Fail-Closed 拒否すること
- [ ] `:max-fuel` 指定時にゲスト DSL のループ／再帰へ燃料上限または静的停止性検査が自動焼き込みされ、CWE-400/CWE-835 を防止すること
- [ ] ポリシー検査を通過した分岐レス DSL コードが正常コンパイル・実行され、通常実行と結果一致すること
- [ ] `make test_axiom_security_check`、`make test_workbench_cogen`、`make verify_kernel_boundary`、`./bootstrap.sh` がすべて PASS すること
