---
ID: 1196
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Wasm 化 Stage 4: ネイティブ Wasm32 バックエンド（`src/backends/wasm/`）動的メモリ・セミスペース GC・ランタイム拡張 ＆ ゼロツールチェーン self-build 移行 (ID: 1196)

## 1. 概要 / Summary

Stage 1〜3（[#1193](closed/1000-1499/1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md) / [#1194](closed/1000-1499/1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md) / [#1195](closed/1000-1499/1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)）で `wasm-via-c` 経由にて検証済みの `proteus-vm.wasm` / `proteus-compiler.wasm` を、**`clang` 等の外部ツールチェーン一切なし（`PATH=/nonexistent ./bin/proteus`）で Proteus 自身のネイティブ Wasm32 バックエンドから直接自己生成**できるように拡張・移行する。

- **動的線形メモリ（`memory.grow`）＆ 可変 `.rodata` レイアウト**: 固定 2 MB ヒープ・64 KB `.rodata` 上限を撤廃し、モジュールデータサイズに応じた動的オフセット配置を実装。
- **ネイティブ Wasm32 セミスペースコピー GC**: Stage 1 で実証したコピー GC（グローバルレジスタ `0..36`・仮想スタック・`values_buf`・トップレベル変数群のルート走査）をネイティブ Wasm32 ヘルパ関数群として出力。
- **ランタイム＆Host Export テーブルのネイティブ Wasm 化**: `proteus_hexp_bounds`・`proteus_symbol_table` を `.rodata` へ配置し、`wasm-minimal` ランタイム・浮動小数点（`ieee754`）・多値・例外巻き戻しをネイティブ Wasm32 で完結。
- **1:1 パリティ検証 ＆ 切替**: Stage 2/3（`wasm-via-c`）と Stage 4（ネイティブ Wasm32）で同一テストスイートを通過させ、Playground アセットビルドをゼロツールチェーン経路へ切り替える。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行・前提 Issue:
  - [#1141 (LIR 直接出力ネイティブ Wasm32 バックエンド)](closed/1000-1499/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md)（Closed）
  - [#1188 (LIR → Wasm32 ホスト抽象化 `--target=wasm-js` ＆ WAT プレビュー出力)](closed/1000-1499/1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md)（Closed）
  - [#1193 (Stage 1: C99 バックエンド `--target=wasm-via-c` 拡張)](closed/1000-1499/1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md)（Closed・前提）
  - [#1194 (Stage 2: 本物の `proteus-vm.wasm` ビルド ＆ Playground 統合)](closed/1000-1499/1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)（Closed・前提）
  - [#1195 (Stage 3: 本物の `proteus-compiler.wasm` ＆ リアルタイムコンパイル)](closed/1000-1499/1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed・前提）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [src/backends/wasm/170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [src/backends/wasm/170a_wasm_stackifier.scm](../../src/backends/wasm/170a_wasm_stackifier.scm)
- [ ] [src/backends/wasm/170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm)
- [ ] [src/backends/wasm/170c_wasm_wat.scm](../../src/backends/wasm/170c_wasm_wat.scm)
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)
- [ ] [scripts/build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [tests/backend/test_wasm_native_e2e.sh](../../tests/backend/test_wasm_native_e2e.sh)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm`

TBD: `/polish-issue` で詳細化。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] TBD: `/polish-issue` で詳細化。
