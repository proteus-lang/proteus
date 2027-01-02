---
ID: 1456
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] src/workbench/cogen.scm 機能別モジュール分割 ＆ proteus-codegen-preview.wasm サイズ余白拡張 (ID: 1456)

## 1. 概要 / Summary
[cogen.scm](../../src/workbench/cogen.scm) が単一ファイルで 4,069 行に達しており、生成 CLI の Scheme ソース文字列リテラルが大半を占めている。また `proteus-codegen-preview.wasm` は Issue #1368 時点で `7,656,720 B`（上限 7.5 MiB に対して残り約 202.7 KiB）まで接近している。

本 Issue では、`cogen.scm` を機能別モジュール（`cogen_core.scm` / `cogen_cli_template.scm` / `cogen_export.scm` / `cogen_security.scm` 等）へ分割し、Wasm プレビューに不要な CLI テンプレート・セキュリティ生成系を `BACKEND_GPU_PASSES` 同様に除外して保守性と Wasm サイズ余白を回復する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1367 (異種混合 CPU+GPU 同時特化フロントエンド)](./closed/1000-1499/1367-cogen-heterogeneous-cpu-gpu-dual-specialization-frontend.md)
  - [Issue #1368 (DSL 特化セキュリティ検証パス自動合成)](./closed/1000-1499/1368-cogen-auto-synthesized-dsl-security-const-time-and-fuel-passes.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [build_manifest.sexp](../../scripts/build_manifest.sexp)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [wasm_codegen_preview_stubs.scm](../../src/driver/wasm_codegen_preview_stubs.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1456-split-cogen-scm-wasm-preview-budget`

1. <!-- polish-issue フェーズで具体化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで具体化 -->
