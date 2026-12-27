---
ID: 1289
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Scheme Backend Phase S1.5: --target=scheme-lib 外部 .sld ライブラリ出力・隔離アリーナ・イディオマティック R7RS ファサード自動生成 (ID: 1289)

## 1. 概要 / Summary
[DSN-33-13](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) の Phase S1（[Issue #1285](./closed/1000-1499/1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md)）直後の **Phase S1.5** として、従来 Phase S3（[Issue #1287](./closed/1000-1499/1287-scheme-backend-s3-high-level-mode-and-playground-preview.md)）に配置していた `--target=scheme-lib` を前倒しで独立実装する。

`--target=scheme-high` や Playground UI を待たずに、C99 資産を外部 R7RS-small `.sld` ライブラリとして安全に量産できる基盤を確立する。主な柱は以下の 3 点とする。

- **外部 `.sld` ライブラリ出力**: `(define-library (<lib-name> ...) (export ...) (import ...) (begin ...))` 形式で出力し、コンパイラカーネル外（`lib/` または外部ライブラリ検索パス）へ配置可能にする。ライブラリ追加によって `bin/proteus` 本体サイズや 3 段階ブートストラップ不動点を膨張させない。
- **隔離アリーナと再入・多重インスタンス安全性**: 生成される各 `.sld` は独立した `bytevector` リニアメモリおよびヒープ/スタックポインタ状態をモジュール内アリーナまたは明示コンテキスト（`proteus_ctx_t` モデル）へ閉じ込め、複数の C 由来 `.sld` を同一プロセスで併用してもグローバルシンボル衝突やメモリ干渉を起こさない。
- **C ヘッダ由来イディオマティック R7RS ファサード自動生成**: `src/frontends/c99/sema.scm` / `src/frontends/c99/type_layout.scm`（`C99_PARSE_SEMA_SOURCES`）が抽出する型・構造体・ABI メタデータを消費し、R7RS `bytevector` / `string` / `fixnum` / `flonum` / レコードとリニアメモリポインタを相互変換する薄いラッパー手続きを自動生成する。境界検査（CWE-125/787/190）・識別子／ライブラリ名サニタイズ（CWE-94）・呼出ごとのスクラッチアリーナリセットを備え、利用者が生オフセットを直接扱わずに済む API を提供する。

あわせて、生成物が Proteus 自己ホスティングサブセット（`lint_sexpr.scm`）に適合し、`PROTEUS_LIB_PATH` 経由でのロードおよび `.ubc` / `.ucng` バイトコードキャッシュ（`make test_ucng_cache`, `make test_library_search_path`）・外部 R7RS 処理系で動作することを検証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.6 Scheme バックエンド）
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出ファクトリ設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- 前提 Issue:
  - [Issue #1285 (Phase S1: 全 120 オペコード網羅・C99 フル互換・Polyglot 混在)](./closed/1000-1499/1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md)
- 後続 Issue:
  - [Issue #1286 (Phase S2: 5-way 差動オラクル統合・ラウンドトリップ検証)](./closed/1000-1499/1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md)
  - [Issue #1290 (C 由来外部 .sld ライブラリ量産パイロット＆ガバナンスゲート)](./1290-c-derived-sld-library-factory-pilot-and-governance-gates.md)
  - [Issue #1292 (Dual-Mode cond-expand 外部 .sld 規約)](./1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/backends/scheme/180a_scheme_runtime.scm`
- [ ] `src/backends/scheme/180b_scheme_isel.scm`
- [ ] `src/backends/scheme/180_backend_scheme.scm`
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [type_layout.scm](../../src/frontends/c99/type_layout.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1289-scheme-backend-s15-scheme-lib-facade`

> （`polish-issue` フェーズで詳細化予定）

1. `180_backend_scheme.scm` に `--target=scheme-lib`（`(define-library ...)` ラッパー生成・エクスポート検証・ライブラリ名ホワイトリストサニタイズ）を追加し、`driver.scm` / `c_driver.scm` から指定可能にする。
2. `180a_scheme_runtime.scm` にモジュール単位の隔離 `bytevector` リニアメモリ＆明示コンテキスト（`proteus_ctx_t` モデル）と、呼出単位のスクラッチアリーナリセット機構を実装し、複数 `.sld` 併用時のシンボル衝突・メモリ共有ゼロを保証する。
3. `sema.scm` / `type_layout.scm` の型・ABI メタデータから、R7RS `bytevector` / `string` / `fixnum` / `flonum` / レコードとの境界変換および境界チェック（CWE-125/787/190）を行うイディオマティック R7RS ファサードを自動生成する。
4. 生成 `.sld` の `lint_sexpr` 適合、`PROTEUS_LIB_PATH` 経由のロード、`.ubc` / `.ucng` キャッシュ往復、および複数 `.sld` 同時インポートのテストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--target=scheme-lib` が隔離アリーナと自動生成イディオマティック R7RS ファサードを備えた有効な `define-library` `.sld` を出力すること
- [ ] 複数の C 由来 `.sld` ライブラリを同一プログラムで同時に `import`・実行してもシンボル衝突およびメモリ干渉が発生しないこと
- [ ] 境界外・型不整合・不正ライブラリ名に対する防御テスト（CWE-94/125/190/787）が PASS すること
- [ ] `make lint_sexpr`、`.ubc` / `.ucng` キャッシュロード（`make test_ucng_cache` / `make test_library_search_path`）、`make verify_compiler_kernel_boundary`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh` 不動点が PASS すること
