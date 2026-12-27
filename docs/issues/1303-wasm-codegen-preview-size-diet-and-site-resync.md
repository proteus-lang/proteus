---
ID: 1303
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] proteus-codegen-preview.wasm サイズダイエット（余白 300〜500 KiB 確保）＆ site/playground-assets 再同期 (ID: 1303)

## 1. 概要 / Summary
`build/proteus-codegen-preview.wasm` が現在 `7,832,042 B`（`7.47 MiB`）に達しており、上限 `7.50 MiB`（`7,864,320 B`）に対する残余白が **`32,278 B`（約 31.5 KiB）** と極めて逼迫している。また `site/playground-assets/proteus-codegen-preview.wasm`（`7,764,493 B`）との再同期も未実施である。

今後のコンパイラ・バックエンド改修で容易に上限ゲートを超過するため、プレビュー専用スタブ分離および重複ランタイム文字列削減によって **300〜500 KiB 以上** の余白を回復し、`site/` アセットを最新ビルドへ同期する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1287 (Scheme Backend Phase S3: --target=scheme-high ＆ Playground プレビュー)](./closed/1000-1499/1287-scheme-backend-s3-high-level-mode-and-playground-preview.md)
  - [Issue #1291 (Polyglot Phase F1+F2: define-foreign / import-c / 外部 .sld FFI)](./closed/1000-1499/1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [build.mk](../../mk/build.mk)
- [ ] [wasm_codegen_preview_stubs.scm](../../src/driver/wasm_codegen_preview_stubs.scm)
- [ ] [wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm)
- [ ] [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm)
- [ ] [sbi.scm](../../src/core/sbi.scm)
- [ ] [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm)
- [ ] [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm)
- [ ] [150c_aarch64_runtime_stubs.scm](../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm)
- [ ] [proteus-codegen-preview.wasm](../../site/playground-assets/proteus-codegen-preview.wasm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `perf/1303-wasm-codegen-preview-size-diet`

> （`polish-issue` フェーズで詳細化予定）

1. `WASM_CODEGEN_PREVIEW_SRCS` に含まれる各モジュール・データセクションの Wasm サイズ内訳を計測し、削減ターゲットを特定する。
2. プレビュー用 Wasm ターゲットから不要な C-FFI / SysV 構造体マーシャリング（`124_lir_call_abi.scm` の一部）や未使用 SBI マージ・検証コード（`sbi.scm`）をスタブ分離する。
3. 静的ランタイム文字列雛形（`180a_scheme_runtime.scm` / `160a_c_runtime_header.scm` / `150c_aarch64_runtime_stubs.scm`）の重複削減・圧縮を検討・適用する。
4. `site/playground-assets/proteus-codegen-preview.wasm`（および `manifest.json`）を最新ビルドと再同期し、全 E2E テストを通す。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `build/proteus-codegen-preview.wasm` が `7.10 MiB` 以下となり、`7.50 MiB` 上限に対し 300〜500 KiB 以上の余白が確保されること（`imports=4` 維持）
- [ ] `site/playground-assets/proteus-codegen-preview.wasm` が最新ビルドと同期されていること
- [ ] `test_proteus_codegen_preview_wasm_e2e`、`test_playground_site_e2e`、`verify_wasm_stubs_parity`、`verify_pages_site` が PASS すること
- [ ] `./bootstrap.sh`（3-stage 不動点 `stage2 == stage3`）および `make check_scheme_no_diff`（0 diff）が PASS すること
