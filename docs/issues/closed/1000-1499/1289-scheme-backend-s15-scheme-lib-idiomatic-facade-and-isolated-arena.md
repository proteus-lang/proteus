---
ID: 1289
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-27
---

# [FEAT/ENH] Scheme Backend Phase S1.5: --target=scheme-lib 外部 .sld ライブラリ出力・隔離アリーナ・イディオマティック R7RS ファサード自動生成 (ID: 1289)

## 1. 概要 / Summary
[DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) の Phase S1（[Issue #1285](./1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md)）直後の **Phase S1.5** として、従来 Phase S3（[Issue #1287](./1287-scheme-backend-s3-high-level-mode-and-playground-preview.md)）に配置していた `--target=scheme-lib` を独立実装する。

C99 資産をコンパイラカーネル外の外部 R7RS-small `.sld` ライブラリとして安全・再現可能に量産できる基盤を確立する。主な柱は以下の 3 点とする。

1. **外部 `.sld` ライブラリ出力**: `(define-library (<lib-name> ...) (export ...) (import ...) (cond-expand ...) (begin ...))` 形式で出力し、`lib/` または `PROTEUS_LIB_PATH` 配下へ配置可能にする。ライブラリ追加によって `bin/proteus` 本体サイズや 3 段階ブートストラップ不動点を膨張させない。
2. **隔離アリーナ・明示マルチインスタンスコンテキスト・呼出単位スクラッチ回収**: 生成される各 `.sld` は独立した `bytevector` リニアメモリおよびヒープ/スタック/TLS/errno/アロケータ状態をモジュール内隔離アリーナへ閉じ込め、明示コンテキスト API（`make-<stem>-context`, `<stem>-context?`, `<stem>-context-reset!`, `with-<stem>-context`）により複数ライブラリ・複数インスタンス併用時のシンボル衝突およびメモリ干渉をゼロ化する。さらにファサード引数マーシャリングは C の `malloc` ヒープ（`*scm-hp*`）と干渉しない **呼出単位スタックフレーム・スクラッチ領域**（`*scm-sp-top*` 基準）へ確保し、呼出復帰時・例外送出時に O(1) で回収する。
3. **C ヘッダ／型由来イディオマティック R7RS ファサード自動生成**: [sema.scm](../../../../src/frontends/c99/sema.scm) / [type_layout.scm](../../../../src/frontends/c99/type_layout.scm)（`C99_PARSE_SEMA_SOURCES`）が抽出する非 `static` 関数シグネチャ・完全構造体レイアウトメタデータ（`c99-extract-scheme-lib-api-meta`）を消費し、R7RS `bytevector` / `string` / `fixnum` / `flonum` / レコードとリニアメモリポインタを相互変換する薄いラッパー手続き（境界検査・型検査・CWE-94/125/190/787 防御付き）を自動生成する。

**Wasm32 ゼロ影響設計**: 新規 `src/backends/scheme/180d_scheme_lib.scm` は新設 `BACKEND_SCHEME_LIB_PASSES` → `BACKEND_MULTI_TOOLS_PASSES` **のみ**へ配置し、`BACKEND_SCHEME_PASSES`・`WASM_CODEGEN_PREVIEW_SRCS`・`WASM_COMPILER_SRCS`・`WASM_CC_SRCS` には含めない。これにより `proteus-codegen-preview.wasm`（`7.40 MiB < 7.50 MiB`）等への影響は **`+0 B`** とする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.6 Scheme バックエンド）
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出ファクトリ設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- 前提 Issue（完了済み）:
  - [Issue #1285 (Phase S1: 全 120 オペコード網羅・C99 フル互換・Polyglot 混在)](./1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md)
- 完了済み関連 Issue:
  - [Issue #1286 (Phase S2: 5-way 差動オラクル統合・ラウンドトリップ検証)](./1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md)
  - [Issue #1287 (Phase S3: 高水準 `--target=scheme-high` ＆ Playground プレビュー)](./1287-scheme-backend-s3-high-level-mode-and-playground-preview.md)
- 後続 Issue:
  - [Issue #1290 (C 由来外部 .sld ライブラリ量産パイロット＆ガバナンスゲート)](../../1290-c-derived-sld-library-factory-pilot-and-governance-gates.md)
  - [Issue #1292 (Dual-Mode cond-expand 外部 .sld 規約)](../../1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] 新規: `src/backends/scheme/180d_scheme_lib.scm`（`BACKEND_SCHEME_LIB_PASSES` → `BACKEND_MULTI_TOOLS_PASSES` 限定）
- [x] [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)（ライブラリモード用ランタイムヘッダ、`cond-expand` 内 `(scheme bitwise)` インポート、コンテキスト切替用ボックス化アリーナ状態、捕捉可能 R7RS 例外 `scm-trap!`）
- [x] [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)（`emit-scheme` / `emit-scheme-lib` 共通の `%scheme-emit-module-body!` 抽出）
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm)（`sema-env` へ `static-fns` 記録を追加し、`c-typed-unit` の `ext-meta` へ格納。既存 `c-typed-fn` タプル長および PCH スキーマは無変更）
- [x] [type_layout.scm](../../../../src/frontends/c99/type_layout.scm)（純粋関数 `c99-extract-scheme-lib-api-meta` および複数 TU メタデータマージヘルパ追加）
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm)（`--target=scheme-lib`, `--scheme-lib-name=`, `--scheme-lib-export=`, `--scheme-lib-prefix=`, `--scheme-lib-mem=`）
- [x] [sources.mk](../../../../mk/sources.mk) / [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile) / [ci.yml](../../../../.github/workflows/ci.yml)
- [x] 新規テスト: `tests/backend/test_scheme_backend_s15.scm`, `tests/backend/test_scheme_backend_s15.sh`

---

## 4. セキュリティ脅威モデル ＆ 品質制約 / Security Threat Model & Constraints

| CWE / 制約 | 脅威・リスク | 対策方針 |
| :--- | :--- | :--- |
| **CWE-20** | 不正な CLI オプション値（`--scheme-lib-name`, `--scheme-lib-export`, `--scheme-lib-prefix`, `--scheme-lib-mem`） | 厳格パース・型／範囲検証を行い、不正値は Fail-Closed エラーとする。 |
| **CWE-22** | 出力パス `-o` や `PROTEUS_LIB_PATH` 経由のパストラバーサル | CLI `-o` に `diagnostic-safe-output-path?` を強制。テストでは `PROTEUS_LIB_PATH` 境界内配置と `../` 拒否を確認する。 |
| **CWE-94 / CWE-116** | ライブラリ名・エクスポート名・プレフィックス経由の S 式注入、標準ライブラリ乗っ取り | ライブラリ名各セグメントを `^[a-zA-Z][a-zA-Z0-9_-]*$`（1..8 セグメント）に制限し、`(scheme ...)` / `(srfi ...)` 予約名前空間へのシャドウイングを Fail-Closed 拒否。全識別子を `scheme-sanitize-ident`、文字列を `scheme-escape-string` で無害化し、`top-asm` / `%inline-asm` は常時 Fail-Closed 拒否。 |
| **CWE-125 / CWE-787 / CWE-190** | ファサード変換時のバッファ範囲外読書き・スタック／ヒープ衝突・長さオーバーフロー | 引数マーシャリング前にスクラッチフレーム長・アライメント・`sp - req > hp + 4096`（スタック対ヒープ衝突）と非負整数・64-bit オーバーフローを検査し、違反時は捕捉可能例外を送出。C 文字列読取りは `*scm-max-cstr-len* = 65536` 上限を強制。 |
| **CWE-400** | 過大／過小アリーナ指定や呼出ごとのスクラッチリーク | `--scheme-lib-mem` を `[65536, 67108864]`（64 KiB〜64 MiB）へ厳格クランプ（範囲外は Fail-Closed 拒否）。呼出単位スクラッチは `dynamic-wind` 復帰時に O(1) で巻き戻す。 |
| **CWE-704** | ファサード型不一致・可変長／`static` 関数の誤公開・`exit` によるホストプロセス終了 | 生成ファサード先頭で R7RS 型述語検査を実施。可変長 C 関数は自動ファサード対象外（明示 `raw-` 公開時のみ）、`static` 関数はエクスポート対象外。ライブラリモードの `scm-trap!` は `(exit 1)` ではなく捕捉可能な R7RS `error` を送出する。 |

**セルフホスト ＆ 非干渉制約**:
- 追加・変更する全コンパイラソースおよび生成 `.sld` は `lint_sexpr` 準拠（固定アリティ・二項 `+`/`*`・レキシカル `set!` ゼロ・第一級 `car`/`cdr` 禁止）および `verify_zero_gauche` を満たすこと。
- `make check_scheme_no_diff`（0 diff）、`make verify_compiler_kernel_boundary` / `make verify_kernel_boundary`（Layer 1・外部ライブラリ混入 0）、および `proteus-codegen-preview.wasm` `+0 B`（`< 7.50 MiB`）を維持すること。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1289-scheme-backend-s15-scheme-lib-facade`

### Step 5.1: C99 API・構造体メタデータ抽出（`sema.scm` / `type_layout.scm`）
- [sema.scm](../../../../src/frontends/c99/sema.scm):
  - `sema-env` に `static-fns` フィールド（または同等の内部ボックス）を追加し、`static` 指定された関数定義シンボルを収集。
  - `%c99-finalize-typed-unit` が返す `c-typed-unit` の `ext-meta` 連想リストへ `(cons 'static-fns ...)` を追加する（既存 `c-typed-fn` タプル長および PCH スキーマは無変更）。
- [type_layout.scm](../../../../src/frontends/c99/type_layout.scm):
  - 純粋関数 `(c99-extract-scheme-lib-api-meta typed-unit)` を新設し、`ext-meta` の `static-fns` および `main` を除いた公開 C 関数一覧（名前・戻り値型・仮引数リスト・可変長フラグ）と、完全定義済み `<c-struct-layout>` 一覧（タグ・サイズ・アライメント・フィールドオフセット/型）を正規 S 式 alist として返す。
  - 複数 TU 用に `(c99-merge-scheme-lib-api-meta meta-list)` を追加する（重複関数・構造体の決定論的解決）。

### Step 5.2: Scheme バックエンドのライブラリモード基盤（`180a` / `180`）
- [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm):
  - `(scheme-emit-library-runtime-header-opts! ...)` を追加し、`define-library` 本体で安全に使えるランタイムヘッダを出力する（トップレベル `(import ...)` は出さず、呼び出し側の `(define-library ...)` ヘッダ部で `(import (scheme base) (scheme write) ...)` と `(cond-expand (proteus (import (scheme bitwise))) (else))` を宣言）。
  - アリーナ関連状態（`*scm-mem-box*`, `*scm-mem-size-box*`, `*scm-hp-box*`, `*scm-sp-top-box*`, `*scm-tls-base-box*`, `*scm-errno-box*`, `*scm-alloc-meta-box*`, `*scm-freed-ranges-box*`, `*scm-jmp-pool-box*`, `*scm-handler-stack-box*`, `*scm-values-count-box*`, `*scm-values-buf-box*`, `*scm-cc-table-box*`, `*scm-cc-seq-box*`, `*scm-gvar-boxes*`）を単一コンテキストベクタから退避・復元可能にする。
  - ライブラリモード時は `scm-trap!` を `(error msg)` 送出とし、ホストプロセスを `(exit 1)` で強制終了させない。
  - 呼出単位スクラッチ確保・回収ヘルパ（`scm-scratch-mark`, `scm-scratch-alloc!`, `scm-scratch-restore!`）を追加し、`*scm-sp-top*` 基準で `*scm-hp*`（C `malloc` ヒープ）との衝突（`sp - req <= hp + 4096`）を事前検査する。
- [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm):
  - 既存のメモリレイアウト計算・静的データ/TLS/文字列初期化・関数本体・`fn-table` 出力を共通ヘルパ `(%scheme-emit-module-body! prog gc-mode lib-opts)` へ抽出し、`emit-scheme` の既存挙動を 100% 不変に保つ（`make check_scheme_no_diff` 0 diff）。

### Step 5.3: 新規 `src/backends/scheme/180d_scheme_lib.scm`（`emit-scheme-lib`）
- **公開エントリポイント**:
  - `(emit-scheme-lib prog gc-mode lib-opts)`
  - `lib-opts` キー: `lib-name`（必須・リストまたはドット/スラッシュ区切り文字列）, `exports`（任意・省略時は公開非 `static` 関数全件）, `prefix`（任意・既定は `<last-segment>-`）, `mem-bytes`（任意・既定 `262144` または `uses-libc?` 時 `4194304`、`[65536, 67108864]` クランプ検証）, `api-meta`（任意・`c99-extract-scheme-lib-api-meta` 結果）。
- **入力検証・サニタイズ（CWE-20/94/116/400）**:
  - ライブラリ名各セグメントを `^[a-zA-Z][a-zA-Z0-9_-]*$`（1..8 セグメント）で検証し、`scheme` / `srfi` 予約先頭セグメントを Fail-Closed 拒否。
  - `prefix`・エクスポート識別子・文字列の完全サニタイズ。`top-asm` / `%inline-asm` は常時 Fail-Closed 拒否。
- **`(define-library ...)` 出力**:
  - ライブラリ内部シンボル（`*scm-mem*`, `fn_*`, `bb_*`, `d_*`, `s_*`, `gb_*`, ランタイムヘルパ）を一切 `export` せず、完全モジュール隔離する。
  - `(cond-expand (proteus (import (scheme bitwise))) (else))` を適切に配置する。
- **マルチインスタンス・コンテキスト ＆ 低水準バッファ API**:
  - `make-<stem>-context`, `<stem>-context?`, `<stem>-context-reset!`, `with-<stem>-context`（`dynamic-wind` による例外安全切替）。
  - `<prefix>alloc-bytes`, `<prefix>read-bytes`, `<prefix>write-bytes!`, `<prefix>free-ptr`（境界検査付き）。
- **自動イディオマティック R7RS ファサード生成**:
  - `api-meta` に基づき、以下を自動生成（非対応型・可変長関数は自動ファサードから安全に除外し、必要時 `<prefix>raw-<fn>` で提供）:
    - スカラ引数／戻り値: `bool`（`#t`/`#f` ⇄ `0`/`1`）, 符号付き／符号なし整数 `i8..i64` / `u8..u64` / `enum`（型・範囲正規化）, `f32` / `f64`（IEEE-754 ビット変換）。
    - 文字列: `char *` / `const char *`（copy-in NUL 終端・`*scm-max-cstr-len*` 65536 上限付き copy-out）。
    - バッファ＋長さペア: `(bytevector*, len)` パターン（copy-in および非 `const` バッファの mutable copy-out）。
    - 完全定義済み構造体: `define-record-type` とパック／アンパック変換ヘルパ。
  - 全ファサード呼出を `dynamic-wind` 付きスクラッチマーク＆リセットで囲み、反復呼出時のメモリリーク 0 と例外時回収を保証する。
  - `api-meta` 不在時（純 Scheme 入力や生 LIR 入力）は `<prefix><fn>` の直接ラッパーおよびコンテキスト／バッファ API のみを生成する。

### Step 5.4: ビルド・モジュールヘッダ・CLI 配線
- [sources.mk](../../../../mk/sources.mk):
  - `BACKEND_SCHEME_LIB_PASSES = src/backends/scheme/180d_scheme_lib.scm` を新設し、`BACKEND_MULTI_TOOLS_PASSES` の末尾（`$(BACKEND_SCHEME_PASSES)` の直後）に追加する。`BACKEND_SCHEME_PASSES` / `WASM_CODEGEN_PREVIEW_SRCS` / `WASM_COMPILER_SRCS` / `WASM_CC_SRCS` は無変更。
- [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) / [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm):
  - `180d_scheme_lib.scm` の `include`、および `emit-scheme-lib`・`c99-extract-scheme-lib-api-meta`・`c99-merge-scheme-lib-api-meta` のエクスポート追加。
- [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm):
  - `--target=scheme-lib`, `--scheme-lib-name=<name>`, `--scheme-lib-export=<sym1,sym2,...>`, `--scheme-lib-prefix=<prefix>`, `--scheme-lib-mem=<bytes>` を追加（CWE-20 引数検証 + CWE-22 `diagnostic-safe-output-path?`）。
  - `c_driver.scm` では単一 TU・複数 TU の双方で `c99-extract-scheme-lib-api-meta` / `c99-merge-scheme-lib-api-meta` を `emit-scheme-lib` へ渡し、`main` / `static` 関数をデフォルト公開集合から除外する。

### Step 5.5: 単体・E2E テスト ＆ CI ゲート統合
- 新規 `tests/backend/test_scheme_backend_s15.scm`（単体）:
  - ライブラリ名・予約名前空間（`scheme`/`srfi`）・`mem-bytes` 範囲外・`top-asm`/`%inline-asm`・不正識別子の Fail-Closed 拒否（CWE-20/94/116/400）。
  - `c99-extract-scheme-lib-api-meta` の `static` / 可変長除外、スカラ・文字列・バッファ+長・構造体メタ抽出確認。
  - 生成 `.sld` の `(define-library ...)` 構造、内部シンボル非エクスポート、レキシカル `set!` ゼロ・二項 `+`/`*`、`scm-trap!` 例外化確認。
- 新規 `tests/backend/test_scheme_backend_s15.sh`（E2E）:
  - 内部 C シンボル（例: `helper`, `g_state`）が衝突する **2 つの C99 由来 `.sld`** を生成し、同一プログラムで同時 `import`・実行しても相互干渉しないことを確認。
  - 同一ライブラリの複数コンテキスト（`make-<stem>-context` / `with-<stem>-context`）の状態隔離と、例外発生時のコンテキスト／スクラッチ復元を確認。
  - 1,000 回以上の反復ファサード呼出（文字列・bytevector・構造体）で `*scm-hp*` およびスクラッチ領域が増加・枯渇しないことを確認。
  - 6 エンジン一致検証: `bin/proteus-vm`, `bin/proteus-cng`（コールド＋ウォーム `.ubc`/`.ucng` キャッシュ）, `bin/proteus --target=elf`, `gosh -r7`, `guile --r7rs`, `chibi-scheme`（利用可能時）。
  - 生成 `.sld` に対する `lint_sexpr` 合格、`PROTEUS_LIB_PATH` 経由ロード確認、および境界外・型不一致・NULL/長大文字列・CWE-22 `-o` 拒否の負例確認。
- [test_compiler.mk](../../../../mk/test_compiler.mk) (`test_scheme_backend_s15`) / [Makefile](../../../../Makefile) (`.PHONY`) / [ci.yml](../../../../.github/workflows/ci.yml) へ組み込み。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_scheme_backend_s15` が単体・E2E（2 ライブラリ同時 `import` 衝突ゼロ、マルチインスタンス隔離・例外復帰、1,000 回反復スクラッチ回収、6 エンジン一致、生成 `.sld` の `lint_sexpr` 適合、`PROTEUS_LIB_PATH` ロード、CWE-20/22/94/125/190/400/704/787 負例）で全件 PASS すること
- [x] `make test_ucng_cache` および `make test_library_search_path` が PASS すること
- [x] `make verify_compiler_kernel_boundary` および `make verify_kernel_boundary` が PASS すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity check_scheme_no_diff`（0 diff）が全件 PASS すること
- [x] `make test_backend_opcode_conformance test_scheme_backend_s0 test_scheme_backend_s1 test_scheme_backend_s2 test_scheme_backend_s3 test_backend_5way_diff` が全件 PASS すること
- [x] `make test_proteus_codegen_preview_wasm_e2e` が PASS し、`build/proteus-codegen-preview.wasm` が `< 7.50 MiB`（`180d` 非混入で `+0 B` 維持）であること
- [x] `JOBS=2 ./bootstrap.sh`（`stage2 == stage3` ビット完全一致・対象変更ファイルの `SAST-SELFHOST-*` 新規警告 0 件）および `make -j2 bin/proteus bin/proteus-cc bin/proteus-vm jit cng` が PASS すること
- [x] [ci.yml](../../../../.github/workflows/ci.yml) に `test_scheme_backend_s15` が組み込まれ YAML 構文検証が PASS すること

---

## 7. 検証結果（2026-12-27）

- **ブートストラップ不動点**: `JOBS=2 ./bootstrap.sh` **PASS**（全 14 モジュール + `proteus_kernel_stdlib`、`stage2-modular == stage3-modular`、SHA-256: `2929e987a1c1f69b999ee3c85f8c9391c87c59a0a2174fddb232a704c95cc823`、`bin/proteus-boot`: `11,735,936 B`、対象変更ファイルの `SAST-SELFHOST-*` 新規警告 **0 件**）
- **Phase S1.5 専用テスト**: `make test_scheme_backend_s15` **PASS**（Unit **`21/21`** + E2E **`39/39`**、全 7 処理系: `proteus-vm`, `proteus-cng` cold+warm `.ucng`, `proteus-boot` AOT ELF, `gosh -r7`, `guile --r7rs`, `chibi-scheme` — `coexist`, `facade`, `ctx_scratch` [1,200 回反復 + 例外復元 + NULL ガード], `multi_tu`, 生成 `.sld` 全件 `lint_sexpr`, Scheme 入力, CWE 負例）
- **静的・境界・互換ゲート**:
  - `make verify_zero_gauche`: PASS
  - `make lint_sexpr`: PASS（`691` files）
  - `make test_lint_sexpr`: PASS（`27` tests）
  - `make test_r7rs_traceability`: PASS（`196` `.sld`, `86` `.scm`）
  - `make verify_wasm_stubs_parity`: PASS（`17/25/3/11`）
  - `make check_scheme_no_diff`: PASS（`0 diff lines`, baseline=`92f75d4`）
  - `make verify_compiler_kernel_boundary`: PASS（Layer 1 混入 `0`）
  - `make verify_kernel_boundary`: PASS（`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`）
- **キャッシュ・バックエンド回帰**:
  - `make test_ucng_cache`: PASS
  - `make test_library_search_path`: PASS（`6 sections`）
  - `make test_backend_opcode_conformance`: PASS（`9/9`, `scheme: 111/120` deferred 9 + `3/3` negative）
  - `make test_polyglot_dispatch`: PASS（`39/39`）
  - `make test_backend_common_shared`: PASS（`51/51`）
  - `make test_scheme_backend_s0`: PASS（`17/17 + 36/36`）
  - `make test_scheme_backend_s1`: PASS（`17/17 + 38/38`）
  - `make test_scheme_backend_s2`: PASS（`66/66`, `c99_fib10` `41,421 B`, `scm_arith42` `11,852 B`）
  - `make test_scheme_backend_s3`: PASS（`22/22 + 67/67`）
  - `make test_backend_5way_diff`: PASS（`24/24` × 5 + `5/5` negative）
- **Playground / Wasm / サイト・CI 検証**:
  - `make test_proteus_codegen_preview_wasm_e2e`: PASS（`5/5` groups、`proteus-codegen-preview.wasm`: **`7,764,493 B` / `7.40 MiB < 7.50 MiB`**, headroom `97.5 KiB`, `imports=4`、`proteus-compiler.wasm`: `9,658,093 B < 10 MiB`）
  - `make test_playground_site_e2e`: PASS（`4/4` groups, DOM `207/207`, HTTP 200 × `25`）
  - `python3 scripts/verify_pages_site.py`: PASS
  - `.github/workflows/ci.yml` YAML 構文検証: PASS
