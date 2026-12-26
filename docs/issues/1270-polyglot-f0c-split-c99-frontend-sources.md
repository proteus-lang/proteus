---
ID: 1270
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Polyglot Interop Phase F0-c: mk/sources.mk の C99 フロントエンド 2 層分離（解析・型層 vs LIR 降格層） (ID: 1270)

## 1. 概要 / Summary
[DSN-33-50](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md) の `(import-c "foo.h")` ヘッダ直接インポートおよび混在ビルドに向けた前提基盤として、現在単一変数になっている `mk/sources.mk` の `C99_FRONTEND_SOURCES` を以下の 2 層へ分離する。

- `C99_PARSE_SEMA_SOURCES`（`c_lang`, `float_ieee754`, `type_layout`, `lexer`, `preprocessor`, `parser`, `generated_c99_parser`, `sema`）— ヘッダ・型・ABI 抽出専用
- `C99_LOWER_SOURCES`（`c99_lower_mir`, `c99_lower_abi`, `c99_lower_inline_asm`, `lower_to_lir` 等）— `.c` 実装の LIR 降格・コード生成用

これにより、`bin/proteus` への循環依存および `proteus-compiler.wasm` の `< 10 MiB` 予算圧迫を避けながら必要な層だけを選択的にリンクできるようにする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)（§5.4, §7.1）
  - [DSN-33-11 多言語フロントエンド（C99/Scheme）共通基盤 ＆ CTFE アーキテクチャ設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-14 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [build.mk](../../mk/build.mk)
- [ ] [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [tests/c99/](../../tests/c99/)
- [ ] [test_wasm_pipeline_parity_e2e.sh](../../tests/backend/test_wasm_pipeline_parity_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1270-polyglot-f0c-split-c99-frontend-sources`

1. （`polish-issue` で詳細化）`mk/sources.mk` の `C99_FRONTEND_SOURCES` を `C99_PARSE_SEMA_SOURCES` と `C99_LOWER_SOURCES` に分割し、既存ターゲット（`bin/proteus-cc`, `proteus-cc.wasm`）は両者を合成して完全互換を維持。
2. （`polish-issue` で詳細化）`C99_PARSE_SEMA_SOURCES` 単体が `C99_LOWER_SOURCES`・ランタイムビルトインに依存しないことをビルド／テストで確認。
3. （`polish-issue` で詳細化）`bin/proteus-cc`・`proteus-cc.wasm`・`proteus-compiler.wasm` の回帰およびサイズ非悪化を確認。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で詳細な完了条件を確定し、全項目を検証・PASS させること
- [ ] `bin/proteus-cc`, `proteus-cc.wasm`, `proteus-compiler.wasm`（`< 10 MiB`）, および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
