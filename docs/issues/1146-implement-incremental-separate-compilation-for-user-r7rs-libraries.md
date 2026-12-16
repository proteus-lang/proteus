---
ID: 1146
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] ユーザー R7RS define-library プロジェクト向け分割コンパイル・増分ビルド（.sbi / .o 依存解決）基盤の実装 (ID: 1146)

## 1. 概要 / Summary
現在 [`src/driver/c_driver.scm`](../../src/driver/c_driver.scm)（C99 側）とコンパイラ本体のモジュラービルド（14 モジュール）は `.sbi` メタデータと分割 `.o` による増分ビルドを備えているが、一般の Scheme ユーザーコードの `--target-elf` コンパイル経路（[`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)）は推移的 `(import ...)` を毎回単一ソースへ結合展開している。[DSN-33-11](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) / [DSN-33-12](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) に基づき、ユーザー定義 `(define-library ...)` モジュール単位の `.sbi` + `.o` 分割コンパイル・依存グラフ解決・増分キャッシュリンクを実装し、大規模 DSL プロジェクトのビルド時間を短縮する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-11 (多言語フロントエンド ＆ .sbi キャッシュアーキテクチャ)](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-12 (階層型パス ＆ 分割コンパイル基盤)](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-25 (統一 `proteus build` 導線)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
  - [REQ-01 (REQ-FR-01, REQ-FR-08)](../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sbi.scm](../../src/core/sbi.scm)
- [ ] [010_library.scm](../../src/frontends/scheme/010_library.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)
- [ ] `tests/compiler/`（分割コンパイル E2E・キャッシュ整合テスト）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1146-implement-incremental-separate-compilation-for-user-r7rs-libraries`

1. （`polish-issue` にて `.sld` ハッシュ検証付き `.sbi` 形式・静的 ELF リンカ複数 `.o` 結合手順・依存無効化規則を詳細化する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 複数のユーザー `(define-library ...)` を持つプロジェクトを `proteus build` で分割コンパイル・リンクでき、一括コンパイル版と同一実行結果を返すこと。
- [ ] 変更のないライブラリモジュールの再コンパイルがスキップされ、ソースまたは依存インターフェース変更時のみ再ビルドされること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）を PASS すること。
