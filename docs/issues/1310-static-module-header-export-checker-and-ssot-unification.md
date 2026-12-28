---
ID: 1310
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] モジュールヘッダ二重管理解消とクロスモジュール export 静的整合性ゲート (ID: 1310)

## 1. 概要 / Summary
クロスモジュール関数・大域変数を追加するたびに [module_header.scm](../../src/core/module_header.scm) と [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm) の両方を手動更新する必要があり、1 件でも export が漏れると数分かかる Stage 1 モジュラーリンク時まで検出できない（[Issue #1296](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md) でも `typed_lir.scm`・`132c` 由来の 11 シンボルが未 export だった）。

1 秒未満で完了する静的 export 整合性チェッカーを `make lint_sexpr` / `.githooks/pre-commit` に導入し、さらに中期的には両ヘッダの共通 export 定義を単一正本（SSOT）化して二重保守を廃止する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR 直接ミューテーション DAST)](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1297 (最適化基盤 Phase O1: 6 大モノリス Pass の物理分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm)
- [ ] [lint_sexpr.scm](../../scripts/lint_sexpr.scm)
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [pre-commit](../../.githooks/pre-commit)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1310-static-module-header-export-checker`

> （`polish-issue` フェーズで詳細化予定）

1. 別モジュールから参照されるトップレベル定義の export 漏れ・重複 export・存在しないシンボルの export を高速検出する静的チェッカー（例：`scripts/verify_module_headers.scm` または `scripts/lint_sexpr.scm` 拡張）を設計する。
2. `mk/test_compiler.mk` と `.githooks/pre-commit` へ組み込み、ブートストラップ前の早期 Fail-Closed ゲート化する。
3. 両ヘッダ共通の export 群を SSOT 化する方針を整理し、ゼロ挙動変更で段階移行する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] export 漏れ・重複・未定義シンボル export を 1 秒未満で検出する静的チェッカーが追加され、正例/負例テストが PASS すること
- [ ] `make lint_sexpr` および `bash .githooks/pre-commit` から自動実行されること
- [ ] `module_header.scm` と `c_driver_module_header.scm` の共通 export 二重保守を削減または SSOT 化すること
- [ ] `BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3`）および `make check_scheme_no_diff`（`0 diff`）が PASS すること
