---
ID: 1292
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] Dual-Mode cond-expand 外部 .sld 規約: ネイティブ C99→LIR LTO と --target=scheme-lib ポータブル R7RS の透過切替 (ID: 1292)

## 1. 概要 / Summary
Route 1（[Issue #1289](./closed/1000-1499/1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md) / [Issue #1290](./closed/1000-1499/1290-c-derived-sld-library-factory-pilot-and-governance-gates.md) の `--target=scheme-lib` 純 R7RS 変換）と Route 2（[Issue #1291](./closed/1000-1499/1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md) の `(import-c ...)` 薄いネイティブ C バインディング）を、R7RS 標準の `cond-expand` による **単一の外部 `.sld` パッケージング規約（Dual-Mode `.sld`）** として統合する。

公開ライブラリ `(proteus contrib <name>)` は両モードで完全に同一のエクスポート手続きとエラー契約を提供し、実行環境に応じて最適な実装へ透過ディスパッチする。

- **ネイティブ高速アーム**: Proteus AOT / JIT かつネイティブ C99→LIR LTO 対応環境（例: `(cond-expand (proteus-native-ffi ...))`）では `(import-c ... (sources ...))` を選択し、ネイティブ C 性能を引き出す。
- **ポータブルフォールバックアーム**: Proteus VM、Wasm32 純 Scheme モード、および外部 R7RS-small 処理系（`else`）では、`--target=scheme-lib` が生成した純 R7RS 実装へ透過的に切り替える。

さらに、両アーム間で出力・境界エラー・決定論性が完全一致することを検証するクロスモード等価性テストスイートを整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出ファクトリ設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- 前提 Issue:
  - [Issue #1289 (Phase S1.5: --target=scheme-lib 外部 .sld 出力・隔離アリーナ・イディオマティックファサード)](./closed/1000-1499/1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
  - [Issue #1290 (Route 1: C 由来外部 .sld ライブラリ量産パイロット)](./closed/1000-1499/1290-c-derived-sld-library-factory-pilot-and-governance-gates.md)
  - [Issue #1291 (Route 2: Polyglot Phase F1+F2 / (import-c) 解放)](./closed/1000-1499/1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [010_library.scm](../../src/frontends/scheme/010_library.scm)
- [ ] `lib/contrib/`（Dual-Mode パイロット `.sld`）
- [ ] [tests/backend/](../../tests/backend/)
- [ ] [DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1292-dual-mode-cond-expand-sld-dispatch`

> （`polish-issue` フェーズで詳細化予定）

1. `010_library.scm` 等の `cond-expand` 機能識別子にネイティブ FFI/LTO ディスパッチ判定を定義し、VM / Wasm32 純 Scheme / 外部 R7RS では `else` へ倒れるようにする。
2. パイロット対象 1 本以上を Dual-Mode `.sld` 規約でパッケージングし、エクスポートシグネチャ・エラー契約・隔離アリーナ動作の単一仕様を定義する。
3. ネイティブ LTO アーム、Proteus VM/AOT ポータブルアーム、および外部 R7RS 処理系での出力・エラー完全一致を確認するクロスモード等価性テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] ネイティブ FFI/LTO ディスパッチ用の `cond-expand` 機能識別子が定義・文書化されること
- [ ] パイロット 1 本以上が Dual-Mode `.sld` として動作し、ネイティブ LTO アーム・Proteus VM/AOT ポータブルアーム・外部 R7RS で出力およびエラー契約が 100% 一致すること
- [ ] `make verify_kernel_boundary`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh` 不動点が PASS すること
