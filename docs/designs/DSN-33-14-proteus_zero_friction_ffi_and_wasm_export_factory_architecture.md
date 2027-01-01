# [DSN-33-14] 外部 ABI 輸出工場 ＆ Polyglot 双方向連携設計書（`.so`/`.o`・Wasm/WIT・Safe Rust / Pure Go）
## 〜 言語の輸出工場：既存システム全体を置き換えずに、検証済み DSL・高速コアだけを共有ライブラリ・オブジェクト・Wasm Component・安全ソースとして即座に組み込む 〜

- **文書番号**: `DSN-33-14` *(旧 `DSN-33-50` C99 ↔ Scheme シームレス双方向連携統合)*
- **親文書**: [[DSN-33] Proteus 全体アーキテクチャ設計書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **階層**: 第 1 層（コアコンパイラ：バックエンド・外部 ABI 輸出）
- **文書ステータス**: `ACTIVE (Mode 1 c-lib/shared, Wasm32 Dual-Mode & Phase F0–F3 Implemented; Mode 2 / Bindings / Attestation / Safe Rust / Pure Go / WIT Tracked in #1325–#1329, #1333–#1334, #1336–#1338)`
- **上位・関連文書**:
  - [[REQ-01] システム要求事項定義書](../requirements/REQ-01-system_requirements.md)
  - [[REQ-02] 主要機能一覧](../requirements/REQ-02-feature_list.md)
  - [[MNG-01] 文書管理・ドキュメント台帳](../processes/MNG-01-document_ledger.md)
  - [[DSN-33] Proteus ネイティブ AOT コンパイラ包括設計仕様書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
  - [[DSN-33-13] 型付き機械語 LIR・2層 Dialect・ABI ＆ 多重ターゲットバックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-50] C99 ↔ Scheme シームレス双方向連携（Unified Polyglot Interop）アーキテクチャ設計書](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [[DSN-33-22] 言語ワークベンチ・PEG・Direct Cogen 設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [[DSN-33-31] Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [[DSN-33-42] LIR 実行可能意味論・参照 VM（`<lir-vm>`）＆ 翻訳検証（TV）設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [[DSN-33-45] コンパイラ内蔵 Self-SAST / IR DAST・多層差分オラクル ＆ ハードニング C99 設計書](DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md)
  - [[DSN-33-46] Axiom 形式検証カーネル・宣言的証明 DSL ＆ 翻訳検証（equiv / Superopt）設計書](DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [[DSN-37] Synapse 二面並行処理ランタイム設計書](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [[DSN-33-25] 検証付きメタコンパイラ＆言語ワークベンチ統合アーキテクチャ設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- **関連 Issue**:
  - [Issue #1138 (C ABI ライブラリ輸出 `--target=c-lib` / `--target=shared` ＆ Python/Go/Rust FFI 実証)](../issues/closed/1000-1499/1138-implement-c-abi-shared-library-export-and-ffi-templates.md)
  - [Issue #1140 (Zero-dep C99 経由の Wasm32 / WASI 輸出 `--target=wasm-via-c`)](../issues/closed/1000-1499/1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md)
  - [Issue #1141 (LIR 直接出力ネイティブ Wasm32 バックエンド ＆ 組み込み Cogen DSL)](../issues/closed/1000-1499/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md)
- **【主査・報告】**: Systems Architect (SA) / IT Specialist (PLC) / Software Development (SWD)
- **【共同主査】**: Embedded Systems Specialist (EMB) / Information Security Specialist (SEC) / Project Manager (PM)
- **【参画・協調】**: 全 16 大専門エージェント参画（PM, SEC, SA, QA, DB, NET, IR, STR, SM, EMB, AUD, DES, EDU, SWD, APS, PLC）

---

## 体系目次

- [1. 概要・設計理念（「言語の輸出工場」— 摩擦ゼロ導入）](#1-概要設計理念言語の輸出工場-摩擦ゼロ導入)
  - [1.1 背景：全面書き換えを強いない採用戦略](#11-背景全面書き換えを強いない採用戦略)
  - [1.2 現行コードベース実態と輸出パイプライン全体図](#12-現行コードベース実態と輸出パイプライン全体図)
- [2. C ABI 輸出契約 ＆ ホスト非干渉メモリモデル](#2-c-abi-輸出契約--ホスト非干渉メモリモデル)
  - [2.1 `(define-export ...)` 宣言構文と ABI 型マッピング](#21-define-export-宣言構文と-abi-型マッピング)
  - [2.2 ホスト非干渉コンテキスト（`proteus_ctx_t`）とバンプアリーナ管理](#22-ホスト非干渉コンテキストproteus_ctx_tとバンプアリーナ管理)
- [3. `--target=c-lib` ＆ `--target=shared` コード生成](#3-targetc-lib--targetshared-コード生成)
  - [3.1 Portable C99 ライブラリ出力（`160_backend_c.scm` 拡張）](#31-portable-c99-ライブラリ出力160_backend_cscm-拡張)
  - [3.2 自動生成 C99 ヘッダ仕様と共有ライブラリ（`.so` / `.dylib`）構築](#32-自動生成-c99-ヘッダ仕様と共有ライブラリso--dylib構築)
  - [3.3 Python / Go / Rust 連携リファレンステンプレート](#33-python--go--rust-連携リファレンステンプレート)
- [4. WebAssembly（Wasm32 / WASI）2 段階輸出アーキテクチャ](#4-webassemblywasm32--wasi2-段階輸出アーキテクチャ)
  - [4.1 Phase 1: Zero-dep C99 経由輸出（`--target=wasm-via-c`）](#41-phase-1-zero-dep-c99-経由輸出targetwasm-via-c)
  - [4.2 Phase 2: ネイティブ Wasm32 バックエンド（`src/backends/wasm/`）](#42-phase-2-ネイティブ-wasm32-バックエンドsrcbackendswasm)
- [5. FFI / Wasm セキュリティ脅威モデル ＆ 品質ゲート](#5-ffi--wasm-セキュリティ脅威モデル--品質ゲート)
  - [5.1 セキュリティ契約（CWE-125 / 787 / 416 / 400 防御）](#51-セキュリティ契約cwe-125--787--416--400-防御)
  - [5.2 必須検証ゲート](#52-必須検証ゲート)
- [6. 段階的導入ロードマップ ＆ 全 16 大専門エージェントレビュー総括](#6-段階的導入ロードマップ--全-16-大専門エージェントレビュー総括)
- [7. C99 ↔ Scheme シームレス双方向連携（Unified Polyglot Interop / 旧 DSN-33-50 統合）](#7-c99--scheme-シームレス双方向連携unified-polyglot-interop--旧-dsn-33-50-統合)

---

## 1. 概要・設計理念（「言語の輸出工場」— 摩擦ゼロ導入）

### 1.1 背景：全面書き換えを強いない採用戦略

既存の実運用システム（Python 製バックエンド、Go 製マイクロサービス、Rust 製コアエンジン、ブラウザ／エッジワーカー等）は、全体を Proteus へ移行することは現実的でない。真に実用的で普及しやすい導入経路は、**「性能ボトルネックやビジネスルール DSL だけを Proteus（`DSN-33-25` ワークベンチ）で記述・Axiom 検証し、既存言語から呼べる依存ゼロの成果物として輸出する」**ことである。

本設計書（`DSN-33-14`）は、Proteus LIR を起点として外部エコシステムへ摩擦ゼロで成果物を届ける **3 つの標準輸出ターゲット** を規定する。

1. **Zero-dep C99 ライブラリ（`--target=c-lib`）**: 外部ランタイム／libc 依存ゼロの単一 `.c` + `.h` ペア（どの C/C++ ビルドシステムにも無改造で同梱可能）。
2. **ネイティブ共有ライブラリ（`--target=shared`）**: `-fPIC -shared` により Python (`ctypes`)・Go (`cgo`)・Rust (`extern "C"`) から即座にロード可能な `.so` / `.dylib`。
3. **WebAssembly モジュール（`--target=wasm-via-c` → `--target=wasm`）**: ブラウザ・Cloudflare Workers・WASI ランタイム向け `.wasm`。

### 1.2 現行コードベース実態と輸出パイプライン全体図

現在、[160_backend_c.scm](../../src/backends/c/160_backend_c.scm) は実行可能プログラム用（`main()` 出力または C99 フロントエンド用 TU）であり、[c_driver.scm](../../src/driver/c_driver.scm) の `-fPIC` フラグも C99 ソース入力経路に限られている。これを Scheme / Direct Cogen 出力側と統合し、以下の輸出工場パイプラインを構築する。

```mermaid
flowchart LR
    subgraph Input ["1. 検証済みソース / Cogen DSL"]
        SRC["Scheme / Cogen DSL<br/>+ (define-export ...)"]
        AX["Axiom 等価性 / 境界 /<br/>停止性検証 (DSN-33-46)"]
    end

    subgraph Core ["2. 共通 LIR ＆ FFI スタブ合成"]
        LIR["Typed Machine LIR<br/>(src/lir/)"]
        ABI["C ABI 境界検査スタブ<br/>+ proteus_ctx_t アリーナ"]
    end

    subgraph Targets ["3. 外部輸出ターゲット"]
        CLIB["--target=c-lib<br/>(Zero-dep .c + .h)"]
        SHARED["--target=shared<br/>(-fPIC -shared .so / .dylib)"]
        WASMC["Phase 1: --target=wasm-via-c<br/>(clang wasm32 / WASI)"]
        WASM["Phase 2: --target=wasm<br/>(src/backends/wasm/ 直接生成)"]
    end

    subgraph Hosts ["4. ホストエコシステム"]
        PY["Python (ctypes)"]
        GO["Go (cgo)"]
        RS["Rust (extern C)"]
        WEB["Browser / WASI Edge"]
    end

    SRC --> AX --> LIR --> ABI
    ABI --> CLIB
    ABI --> SHARED
    CLIB --> WASMC
    ABI --> WASM
    SHARED --> PY
    SHARED --> GO
    SHARED --> RS
    WASMC --> WEB
    WASM --> WEB
```

---

## 2. C ABI 輸出契約 ＆ ホスト非干渉メモリモデル

### 2.1 `(define-export ...)` 宣言構文と ABI 型マッピング

外部から呼び出し可能なエントリポイントを明示するため、コンパイル時に検証される型付き輸出宣言 `(define-export ...)` を導入する（[Issue #1138](../issues/closed/1000-1499/1138-implement-c-abi-shared-library-export-and-ffi-templates.md)）。

```scheme
(define-export (eval-discount (tier i64) (amount f64) (payload bytes-slice)) -> status-i32
  ...)
```

| Proteus Export 型 | 生成 C99 シグネチャ（`.h`） | 境界・所有権契約 |
| :--- | :--- | :--- |
| `i32` / `i64` / `u64` / `f64` | `int32_t` / `int64_t` / `uint64_t` / `double` | 値渡し。C99 整数・浮動小数点と 1:1 対応（Tagged Fixnum 変換は自動生成ラッパが担う）。 |
| `bool` | `int32_t`（`0` = `#f`, 非 `0` = `#t`） | C99 ABI 互換性のため固定幅 `int32_t` に統一。 |
| `bytes-slice`（入力） | `const uint8_t* ptr, size_t len` | 読み取り専用借用。NULL かつ `len > 0` は自動拒否（`PROTEUS_ERR_NULL_ARG`）。保持不可（借用スコープ限定）。 |
| `bytes-out`（出力） | `uint8_t* out_ptr, size_t out_cap, size_t* out_len` | ホスト提供バッファへの境界検査付き書き込み。容量超過時は `PROTEUS_ERR_BUFFER_TOO_SMALL`。 |
| `status-i32`（戻り値） | `int32_t` | `0 = PROTEUS_OK`, `< 0 = エラーコード`（`-1: INVALID_ARG`, `-2: BOUNDS`, `-3: FUEL_EXHAUSTED`, `-4: ARENA_OOM`）。 |

### 2.2 ホスト非干渉コンテキスト（`proteus_ctx_t`）とバンプアリーナ管理

Python（CPython GIL / GC）、Go（ランタイムスケジューラ / スタック成長）、Rust（スレッド安全アロケータ）に読み込まれる `.so` は、**ホストプロセスのグローバル状態（シグナルハンドラ、`brk`、グローバル GC スレッド、標準出力バッファ）を汚染してはならない**。

そのため生成コードは以下の自己完結コンテキストモデルを採用する:

1. **`proteus_ctx_t` 不透明ハンドル**:
   - 各モジュールは独立した軽量アリーナ＋Fuel カウンタ＋最終エラー詳細を保持する `proteus_ctx_t` を持つ。
   - 生成ヘッダには標準で以下のライフサイクル関数をエクスポートする:
     - `proteus_ctx_t* <mod>_ctx_create(size_t arena_bytes, uint64_t fuel_limit);`（静的バッファ指定版 `<mod>_ctx_init_static(void* buf, size_t cap, uint64_t fuel_limit)` も提供し、ヒープ `malloc` すら不要な構成をサポート）
     - `void <mod>_ctx_reset(proteus_ctx_t* ctx);`（リクエスト完了時に O(1) でアリーナをゼロコスト巻き戻し）
     - `void <mod>_ctx_destroy(proteus_ctx_t* ctx);`
2. **STW-GC ゼロ実行**:
   - 輸出対象の DSL・関数は原則として Synapse Data Plane モデル（[DSN-37](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md) / [DSN-33-25](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) §4）で動作し、呼び出し終了時の `reset` によって決定論的メモリ利用を保証する。
3. **スレッド安全性**:
   - 可変グローバル状態を一切生成せず、各呼び出しが明示的 `proteus_ctx_t*`（またはスレッドローカルコンテキスト）を受け取るため、Go の並列 goroutine や Rust のマルチスレッド環境からロックフリーで同時実行できる。

---

## 3. `--target=c-lib` ＆ `--target=shared` コード生成

### 3.1 Portable C99 ライブラリ出力（`160_backend_c.scm` 拡張）

[160_backend_c.scm](../../src/backends/c/160_backend_c.scm) にライブラリモード（`*c-backend-lib-mode*`）を追加し、以下を実現する:

- `main(int argc, char** argv)` 関数を生成しない。
- 全内部関数・静的データラベルにモジュールプレフィックス（`--module-name <mod>`）と `static` 記憶クラスを付与し、ホストや他の Proteus 生成ライブラリとのリンク時シンボル衝突をゼロにする。
- 外部依存を `<stdint.h>`, `<stddef.h>`, `<string.h>`（あるいは自前インライン `proteus_memcpy` 選択時ゼロヘッダ）に限定する。
- [DSN-33-45](DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md) の `--emit-hardened-c99` 契約と互換性を保ち、未定義動作（符号付きオーバーフロー・負シフト）を発生させない。

### 3.2 自動生成 C99 ヘッダ仕様と共有ライブラリ（`.so` / `.dylib`）構築

`proteus build --target=c-lib -o out_dir/libmod --module-name mod input.scm`（または `--target=shared -o libmod.so`）を実行すると、以下を出力する:

1. **`<mod>.h`（自動生成 C99 ヘッダ）**:
   - `#ifndef PROTEUS_MOD_<MOD>_H` インクルードガード ＆ `#ifdef __cplusplus extern "C" { #endif`
   - クロスプラットフォーム可視性マクロ（`PROTEUS_API` = `__attribute__((visibility("default")))` / `__declspec(dllexport)`）
   - エラーコード列挙体・`proteus_ctx_t` 前方宣言・`(define-export ...)` 対応関数プロトタイプ
   - Axiom 検証済みの場合、生成元ソースハッシュと検証証明ダイジェストのトレーサビリティコメントを埋め込む。
2. **`--target=shared` 直接コンパイル**:
   - C99 ライブラリ生成後、`CC` により `-fPIC -shared -fvisibility=hidden -O2` でネイティブ共有ライブラリ（Linux `.so` / macOS `.dylib`）を出力する（C99 出力経路のため既存の GCC / Clang / MinGW 環境でそのままクロス生成可能）。

### 3.3 Python / Go / Rust 連携リファレンステンプレート

実際に外部エコシステムから数行で呼び出せることを CI で常時証明するため、リポジトリ内に最小連携テンプレート `examples/export/{python,go,rust}/` を整備する。

- **Python (`examples/export/python/`)**: 標準 `ctypes` のみ（追加パッケージ不要）で `.so` をロードし、`bytes-slice` 引数・構造化エラーコードを往復テスト。
- **Go (`examples/export/go/`)**: `// #cgo LDFLAGS: -L. -l...` ＋ `#include "<mod>.h"` でゼロコピー `unsafe.Slice` / `[]byte` を渡す実例。
- **Rust (`examples/export/rust/`)**: `build.rs` + `extern "C"` 安全ラッパによる所有権境界越え呼び出し実例。

---

## 4. WebAssembly（Wasm32 / WASI）2 段階輸出アーキテクチャ

Wasm 輸出は、最小コストで早期に実用化する Phase 1 と、外部 C コンパイラ依存を完全に排除する Phase 2 の 2 段階で実装する。

### 4.1 Phase 1: Zero-dep C99 経由輸出（`--target=wasm-via-c`）

[Issue #1140](../issues/closed/1000-1499/1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md) として以下を実施する。

1. **C99 Wasm32 ポータビリティ契約の確立**:
   - `--target=c-lib` が出力するコードが 32-bit アドレス空間（ILP32 / Wasm32）でも破綻しないよう、Tagged Value 表現（`int64_t` 固定、ポインタ→整数キャスト時の `uintptr_t` 明示、構造体アライメントの `sizeof(void*)` 非依存化）を保証する。
   - システムコール直接呼び出しや POSIX ソケット等に依存しない純粋計算・DSL コアに適用し、外部 `libc`（WASI libc すら不要な freestanding `wasm32-unknown-unknown` を含む）へのリンク依存をゼロにする。
2. **CLI 統合 ＆ ブラウザ／WASI 実証**:
   - `proteus build --target=wasm-via-c`（オプションで WASI / freestanding 切替）で `clang --target=wasm32-unknown-unknown -nostdlib -Wl,--no-entry -Wl,--export-dynamic` 等を呼び出して `.wasm` を生成。
   - `examples/export/wasm/` にブラウザ JS（`WebAssembly.instantiate`）および WASI CLI 実行テストを追加する。

### 4.2 Phase 2: ネイティブ Wasm32 バックエンド（`src/backends/wasm/`）

[Issue #1141](../issues/closed/1000-1499/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md) として、外部 `clang` / LLVM すら不要な **純粋 Scheme 実装の LIR → Wasm32 直接コードジェネレータ** を構築する。

1. **LIR → Wasm 構造化制御フロー復元**:
   - Typed Machine LIR（`%lir-program` / Braun SSA CFG）から、Wasm 構造化制御フロー（`block` / `loop` / `if` / `br` / `br_if` / `br_table`）へ変換する Stackifier パスを実装する。
2. **純粋 Scheme Wasm バイナリエミッタ**:
   - LEB128 可変長整数エンコーダ・Wasm Section（Type / Function / Memory / Export / Code / Data）バイナリ生成を外部ツールゼロで出力する（既存の自前 ELF バイナリエミッタと同じ完全自己完結思想）。
3. **Zero-libc 組み込み向け Cogen DSL パッケージ連携**:
   - [DSN-33-31](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) のベアメタル実行体と Wasm32 ランタイム双方をターゲットにできる組み込み向け Cogen DSL パッケージ基盤を整備する。

---

## 5. FFI / Wasm セキュリティ脅威モデル ＆ 品質ゲート

### 5.1 セキュリティ契約（CWE-125 / 787 / 416 / 400 防御）

| 脅威・CWE | 発生境界 | 防御メカニズム |
|---|---|---|
| **CWE-125 / CWE-787**（境界外読取・書込） | ホスト言語から渡された `ptr, len` および `out_ptr, out_cap` | 自動生成 C ABI ラッパでエントリ直後に NULL チェック・`len > MAX_INPUT` 検査・範囲検査を実行。LIR 生成側も配列アクセス境界チェックを保持（Axiom 証明済み時のみ安全省略）。 |
| **CWE-416 / CWE-415**（解放後使用・二重解放） | FFI 境界越えのデータ保持・コンテキスト破棄 | `bytes-slice` の関数呼び出し外保持を禁止し、戻りデータが必要な場合は `out_ptr`（ホスト所有）へコピーまたは `proteus_ctx_t` アリーナ寿命に束縛する。 |
| **CWE-400**（CPU/メモリ枯渇） | ホストプロセス内での DSL 暴走 | `proteus_ctx_t` 作成時に `arena_bytes` と `fuel_limit` をハードキャップ必須とし、超過時は即座に `-3` (`FUEL_EXHAUSTED`) / `-4` (`ARENA_OOM`) を返してホストをクラッシュさせない。 |
| **シンボル衝突・内部攻撃面露出** | `.so` ダイナミックシンボルテーブル | `-fvisibility=hidden` をデフォルトとし、`(define-export ...)` で明示宣言されたシンボルと `ctx` 管理 API のみを公開する。 |

### 5.2 必須検証ゲート

本仕様に基づく全変更は以下をすべて満たすことを完了条件とする:
1. `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr` PASS。
2. `make check_scheme_no_diff` PASS（既存の Scheme 実行ファイルコード生成へ一切の回帰・差分を与えないこと）。
3. `./bootstrap.sh`（`stage2 == stage3` ビット完全一致）PASS。
4. `examples/export/` の **Python / Go / Rust FFI 往復テスト**（正常系・NULL ポインタ・バッファ不足・Fuel 超過・マルチスレッド並列呼び出し）全 PASS。
5. Phase 1/2 での Wasm32 ビルド＆実行検証 PASS。

---

## 6. 段階的導入ロードマップ ＆ 全 16 大専門エージェントレビュー総括

### 6.1 段階的導入ロードマップ

| Phase | Issue ID | 対象範囲 | 完了基準 |
| :---: | :---: | :--- | :--- |
| **Phase 1** | **#1138** | `(define-export ...)`、`--target=c-lib` / `--target=shared`、`.h` 自動生成、`proteus_ctx_t`、Python/Go/Rust 実証 | 3言語 FFI E2E ＋境界負例テスト PASS、`check_scheme_no_diff` 0 差分 |
| **Phase 2** | **#1140** | `--target=wasm-via-c`（ILP32/freestanding C99 制約準拠）、ブラウザ JS / WASI 実証 | `.wasm` 外部 libc ゼロ生成 ＆ JS/WASI テスト PASS |
| **Phase 3** | **#1141** | `src/backends/wasm/` 直接バイナリ生成（LEB128/Stackifier）＆ Zero-libc 組み込み Cogen DSL | `clang` 非依存の `.wasm` 直接出力 ＆ 組み込みデモ PASS |

### 6.2 全 16 大専門エージェントレビュー総括

| 役割 | 評価 | 所見 |
| :--- | :---: | :--- |
| **SA / PLC / SWD** | **APPROVED** | `160_backend_c.scm` の既存基盤を再利用し、`define-export` による厳格な型付き ABI 境界と将来的な直接 Wasm バックエンドへの自然な接続を確認。 |
| **EMB / SEC** | **APPROVED** | ホストプロセス非干渉 `proteus_ctx_t`（静的バッファ初期化対応含む）、`-fvisibility=hidden`、Fuel/Arena ハードキャップによる CWE-400/125/416 防御を承認。 |
| **STR / APS / NET** | **APPROVED** | Python/Go/Rust への即座の組み込み導線により、既存インフラへの摩擦ゼロ導入が可能になる点を高く評価。 |
| **PM / QA / AUD / SM / DB / IR / DES / EDU** | **APPROVED** | 既存コード生成不変性 (`check_scheme_no_diff`) と 3 段階セルフホスト維持を前提とした段階的検証ゲートを承認。 |

---

## 7. C99 ↔ Scheme シームレス双方向連携（Unified Polyglot Interop / 旧 DSN-33-50 統合）

> [!NOTE]
> 本節は旧 `DSN-33-50`（Issue #1288 により本正本 `DSN-33-14` へ SSOT 統合）の仕様を保持する。Phase F0-a/b/c（Issue #1268〜#1270）は実装・クローズ済み。

### 1. 概要・設計理念 ＆ 現行コードベース資産の棚卸し

Proteus は Scheme（R7RS）と C99 の双方のフロントエンドを自前で保持し、どちらも同一の **Typed Machine LIR（`src/lir/`）** へ降格するコンパイラ基盤である。  
従来の他言語処理系における FFI（`ctypes` / `cgo` / 手書き `c-declare` 等）は、「人間が別ファイルに型宣言を二重記述し、外部ツールチェインで `.so` を作って動的リンクする」という摩擦・型不整合（CWE-704）・Wasm32 非対応という限界を抱えていた。

本設計書（`DSN-33-50`）は、[[DSN-33-14]](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)（外部輸出工場）と [[DSN-33-11]](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)（多言語フロントエンド）を架橋し、**C99 ↔ Scheme 間のシームレスな双方向相互運用** を以下の原則のもとで規定する。

- **Single Source of Truth（手書き FFI ゼロ）**: C ヘッダ（`.h`）および Scheme `(define-export ...)` を唯一の型契約とし、ABI ラッパ・構造体アクセサ・ヘッダを双方から自動生成する。
- **Unified LIR First（Native / Wasm32 共通）**: 外部 `.so` 依存を必須とせず、同一 `%lir-program` 結合により x86-64 / AArch64 ELF64 と単一 Wasm32 モジュール（ブラウザ Playground 含む）の両方で直接連携を実現する。
- **Zero-Cost Default & Opt-In Reentrancy**: 再入しない通常の Scheme → C99 呼び出しはレジスタ退避ほぼゼロ・ゼロコピーを既定とし、再入コールバック時のみ GC ルート保護と `%hp`/`%hlim` 同期を行う。
- **Zero Regression Invariant**: 既存 Scheme 単体コンパイル経路（`make check_scheme_no_diff` 0 差分）および 3 段階ブートストラップ不動点（`stage2 == stage3`）を絶対条件とする。

#### 1.1 Proteus が双方向シームレス連携で持つ 3 つの独自優位性

1. **内蔵 C99 フロントエンドによる直接ヘッダ解析**:  
   [preprocessor.scm](../../src/frontends/c99/preprocessor.scm) → [parser.scm](../../src/frontends/c99/parser.scm) → [sema.scm](../../src/frontends/c99/sema.scm) → [type_layout.scm](../../src/frontends/c99/type_layout.scm)（`c99-compute-struct-layout!` / `c99-classify-sysv-aggregate` / `c99-plan-sysv-abi`）がコンパイラ内部に Scheme 関数として存在する。これにより外部の `libclang` / `bindgen` に頼らず、C99 ヘッダから直接・決定論的に FFI バインディングと構造体レイアウトを生成できる。
2. **Scheme と SysV AMD64 ABI の Callee-Saved レジスタ一致**:  
   [calling_convention.scm](../../src/core/calling_convention.scm) において、`*sysv-callee-saved-gprs*` と `*scheme-fast-callee-saved*` はともに `(%tmp2 %sp %fp %hp %env %hlim %tmp3)` を採用している。Scheme のヒープポインタ（`%hp`）・クロージャ環境（`%env`）・ヒープ上限（`%hlim`）が C99 側の callee-saved レジスタに配置されているため、**コールバックを行わない C99 呼び出し（`(callback #f)`）ではレジスタ退避コストほぼゼロで直接呼出できる**。
3. **統一 `%lir-program` とマルチモジュール LIR マージャ**:  
   [sbi.scm](../../src/core/sbi.scm) の `sbi-merge-lir-modules` を拡張し、Scheme LIR と C99 LIR を 1 つの `%lir-program` へ統合できる。これにより動的リンクが存在しない **ブラウザ Wasm32（Playground）や Zero-libc ベアメタル（[[DSN-33-31]](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)）でも Scheme ↔ C99 直接連携が完結する**。

#### 1.2 統一パイプライン全体構成図

```mermaid
flowchart TB
    subgraph Frontends ["1. フロントエンド (SSOT 型・構文解析)"]
        SCM["Scheme ソース (.scm) / import-c / define-export"]
        HDR["C99 ヘッダ (.h)"]
        CSRC["C99 ソース (.c)"]
        C99FE["C99 フロントエンド (preprocessor / parser / sema / type_layout)"]
    end

    subgraph Bridge ["2. 自動ブリッジ生成 (Polyglot ABI Layer)"]
        GEN_S2C["Scheme to C99 ラッパ (型検査・unbox/box・struct アクセサ)"]
        GEN_C2S["C99 to Scheme ラッパ (export_abi・.h 出力・共有 RT/Ctx)"]
    end

    subgraph UnifiedLIR ["3. 統一 Typed Machine LIR (関数単位 ABI 属性)"]
        LIR["Merged %lir-program (abi: scheme-fast | sysv-abi, 共通 data/strings/stackmaps)"]
        OPT["クロス言語 LIR 最適化 (直接呼出・小関数インライン・Shadow Memory)"]
    end

    subgraph Targets ["4. 統一バックエンド"]
        NAT["x86-64 / AArch64 ELF (.o / 実行ファイル / .so)"]
        WASM["Wasm32 単一モジュール (.wasm / Playground)"]
    end

    HDR --> C99FE
    CSRC --> C99FE
    C99FE -->|"型・レイアウト・SysV ABI"| GEN_S2C
    SCM --> GEN_S2C --> LIR
    SCM --> GEN_C2S --> LIR
    GEN_C2S -->|".h 自動生成"| C99FE
    C99FE -->|"C99 LIR"| LIR
    LIR --> OPT --> NAT
    OPT --> WASM
```

#### 1.3 現行資産と未解消ギャップの棚卸し

| 領域 | 既存実装（SSOT ファイル） | 現状の到達度 | 本設計書で解消するギャップ |
| :--- | :--- | :--- | :--- |
| **C99 → Scheme 輸出** | [export_abi.scm](../../src/backends/common/export_abi.scm), [160_backend_c.scm](../../src/backends/c/160_backend_c.scm), [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm) | `--target=c-lib` / `shared` / `wasm` 実装済み（`proteus_ctx_t` 独立アリーナ、Python/Go/Rust E2E 実証済み） | 共有ランタイム（Mode 2）・`proteus_handle_t`・ネイティブ ELF64 `--target=obj` 直接輸出・再入コールバック |
| **Scheme → C99 LIR 呼出** | [130_lir.scm](../../src/lir/130_lir.scm), [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm) | `%c-call` / `%call-foreign` で SysV GPR/XMM/スタック配置と `fixnum`/`f64`/`cstr` 変換を実装済み | `i8..u64` / `bignum` 変換、構造体値渡し（`sret` / 16B 分割）、`bytevector` スライス、Scheme フロントエンド透過 |
| **C99 型・ABI 解析** | [preprocessor.scm](../../src/frontends/c99/preprocessor.scm), [parser.scm](../../src/frontends/c99/parser.scm), [sema.scm](../../src/frontends/c99/sema.scm), [type_layout.scm](../../src/frontends/c99/type_layout.scm) | `c99-compute-struct-layout!`, `c99-classify-sysv-aggregate`, `c99-plan-sysv-abi` 実装済み | Scheme `(import-c "foo.h")` からの直接呼び出し・構造体アクセサ自動合成 |
| **レジスタ規約** | [calling_convention.scm](../../src/core/calling_convention.scm) | `*sysv-callee-saved-gprs*` と `*scheme-fast-callee-saved*` が完全一致 | 再入境界での `%hp`/`%hlim` 退避・再ロードと `exit-frame` 連鎖ポインタ |
| **LIR マージャ / バックエンド** | [sbi.scm](../../src/core/sbi.scm)（`sbi-merge-lir-modules`）, [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm), [export_abi.scm](../../src/backends/common/export_abi.scm)（`*c-backend-c-tu*`） | Scheme モジュール同士の LIR マージは実装済み | `(data ...)` / `weak-fns` / `weak-data` / `aliases` / `top-asm` のマージ、関数単位 `(abi ...)`/`(lang ...)` メタデータ化 |
| **ドライバ統合** | [driver.scm](../../src/driver/driver.scm), [c_driver.scm](../../src/driver/c_driver.scm) | `proteus`（`.scm`）と `proteus-cc`（`.c`）が別ドライバ（バッチ `.o`/`.a` リンクは既存） | 単一コマンド混在ビルド（`proteus build app.scm kernel.c`）、Wasm32 混在ビルド |

---

### 2. 3 層インターオペラビリティモデル（Tier 1〜3）

利用シナリオ・セキュリティ要件・対象プラットフォームに応じて、以下の 3 層モデルを提供する。

| Tier | 名称 | 連携経路 | 主な用途・強み |
| :---: | :--- | :--- | :--- |
| **Tier 1** | **Zero-Friction C ABI Bridge** | `.h` 自動解析（Scheme→C99）＋ `(define-export ...)`（C99→Scheme）、`.o` / `.a` / `.so` リンク | 既存 C99 ライブラリ（libc / zlib / SQLite / 数値カーネル等）の手書き FFI なし利用、ホスト言語組み込み |
| **Tier 2** | **Unified Polyglot LIR LTO** | `proteus build app.scm kernel.c` で双方を単一 `%lir-program` へ結合（ELF64 / AArch64 / Wasm32） | 外部リンカ不要・1 コマンドビルド、**Wasm32 / Playground での直接混在実行**、クロス言語小関数インライン展開 |
| **Tier 3** | **Safe Bidirectional Reentrant Runtime** | `proteus_rt_init()`＋`proteus_handle_t`＋`exit-frame`＋例外/継続バリア＋Shadow Memory | C99 ↔ Scheme の双方向コールバック（Scheme→C99→Scheme）、クロージャの C99 保持、メモリ破壊からの Scheme 保護 |

---

### 3. Scheme → C99 シームレス呼び出し仕様

#### 3.1 `(import-c ...)` ヘッダ直接インポート構文と `(define-foreign ...)`

主系は C99 ヘッダをそのままインポートする `(import-c ...)` 宣言とし、ヘッダが存在しない特殊用途（生シンボル・手書き ABI）向けに低レベル逃げ道 `(define-foreign ...)` を提供する。

```scheme
;; 主系: C99 ヘッダ直接インポート（C99 フロントエンドが型・構造体を自動抽出）
(import-c "math_kernel.h"
          (prefix c:)
          (only dot_product vec3_t vec3_norm)
          (sources "math_kernel.c")    ; 任意: 同一ビルドで LIR 結合 (Tier 2)
          (callback #f))               ; 既定 #f = 非再入・ゼロコピー高速パス

;; 構造体も type_layout.scm から自動生成されたアクセサで型安全に操作
(define v (c:make-vec3_t 3.0 4.0 0.0))
(c:vec3_t-z-set! v 12.0)
(display (c:vec3_norm v))              ; => 13.0 (f64 自動 unbox/box)

;; 低レベル逃げ道: ヘッダなしの直接外部関数宣言（Phase F1）
(define-foreign (c-sin (x f64)) -> f64
  (symbol "sin")
  (abi sysv-abi)
  (callback #f))
```

オプション仕様:

| オプション | 既定値 | 契約・セキュリティ検査 |
| :--- | :--- | :--- |
| `(prefix <sym>)` | なし | インポートされる全関数・構造体アクセサ・定数（`enum`）へ接頭辞を付与 |
| `(only <id> ...)` / `(except <id> ...)` | 全公開宣言 | 必要な宣言のみを可視化し、名前衝突と生成コードを最小化 |
| `(include-dirs "dir" ...)` | カレント／`-I` | 許可ディレクトリ外へのパス脱出を拒否（CWE-22） |
| `(sources "a.c" ...)` | なし | 指定された `.c` TU を同一ビルド内で C99→LIR 変換して結合（Tier 2） |
| `(callback #f \| #t)` | `#f` | `#f`: 非再入高速パス（生ポインタゼロコピー可・静的コールグラフ検証対象）。`#t`: 再入可能パス（ハンドル／ピン留め必須） |
| `(sanitize #f \| #t)` | ビルド設定継承 | `#t`: C99 側へ Shadow Memory 境界・UAF 検査を適用（[[DSN-33-45]](DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md)） |

#### 3.2 型マッピング・SysV 構造体渡し・自動生成アクセサ

`src/frontends/c99/type_layout.scm` の型情報と `c99-plan-sysv-abi` を単一正本として、以下の変換規則を適用する。

| C99 型 | Scheme 表現 | 境界変換契約（Scheme → C99 / C99 → Scheme） |
| :--- | :--- | :--- |
| `_Bool` | Boolean (`#t`/`#f`) | `0` / `1` 変換（非 0 は `#t` へ正規化） |
| `int8_t`..`int32_t`, `uint8_t`..`uint32_t` | Fixnum | 範囲検査付き unbox（範囲外は R7RS エラー、CWE-190/681） |
| `int64_t`, `uint64_t`, `size_t`, `ptrdiff_t` | Fixnum / Bignum | Fixnum 範囲内は即シフト、超過時は Bignum 変換＋範囲検査 |
| `float`, `double` | Flonum | `%unbox-flonum` / `%alloc` + `%store-typed f64`（`f32` は丸め変換） |
| `const char *` | String / `#f` | `#f` は `NULL`。`(callback #f)` は NUL 終端検査＋直接参照（または一時コピー）、`(callback #t)` は必ずコピー |
| `const T *` / `T *` (bytevector / slice) | Bytevector / Typed Vector / Foreign Ptr | 長さ引数が対になる場合は `(ptr, len)` ゼロコピー渡し（`(callback #f)` のみ）。`(callback #t)` はピン留め／コピーのみ許可 |
| `struct S` / `union U`（値渡し） | 自動生成レコード（`make-S`, `S-field`, `S-field-set!`） | `c99-classify-sysv-aggregate` に従い、16B 以下は GPR/XMM 分割、超過は `sret` 隠れポインタで受渡し |
| `struct S *`（不透明含む） | 型付き Foreign Pointer（タグ付き） | 型タグ不一致を拒否（CWE-704）、`#f` は `NULL` へ変換 |
| `enum E` | 整数定数バインディング | コンパイル時定数として直接畳み込み |
| 関数ポインタ `R (*)(A...)` | Trampoline / Foreign Fn | Phase F3（Tier 3）にて `(callback #t)` 検証付きで Scheme クロージャから生成可能（`proteus_handle_t` 経由） |

#### 3.3 Scheme フロントエンド各パスでの `%call-foreign` 透過規則

現行の `%call-foreign` は LIR 層（[130_lir.scm](../../src/lir/130_lir.scm)、[124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm)）にのみ存在し、Scheme フロントエンド各パスでは一般ユーザー向けに公開されていない。これを正規の内部特殊形式として以下へ統合する。

- `src/frontends/scheme/010_library.scm`: `(import-c ...)` 認識・C99 ヘッダ解析キャッシュ（`.sbi` 連携）・ラッパ定義注入
- `src/frontends/scheme/030_desugar.scm` / `029b_desugar_boxing.scm`: `(define-foreign ...)` から `%call-foreign` への降格・引数評価順序保全
- `src/frontends/scheme/040_analysis.scm`: アリティ検査・型タグ整合性チェック
- `src/frontends/scheme/070_anf.scm`: 引数式の ANF 正規化（副作用順序を壊さない一時変数束縛）
- `src/frontends/scheme/110_closure_convert.scm`: `%call-foreign` を自由変数・クロージャ変換対象外として透過し、LIR 層へそのまま渡す
- `src/lir/124_lir_call_abi.scm`: `i8..u64` / `bignum` 変換・SysV 構造体分割・`sret` 対応を拡張

---

### 4. C99 → Scheme シームレス呼び出し仕様（2 モード体制）

現行の `(define-export ...)`（[[DSN-33-14]](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)）を破棄せず、用途に応じて **2 つのモード** を選択できる体系に拡張する。

#### 4.1 Mode 1: Isolated Context（`proteus_ctx_t` 独立アリーナ）

既存の `--target=c-lib` / `--target=shared` / `--target=wasm` における標準モデルをそのまま継承し、**ネイティブ ELF64 `--target=obj` 直接輸出** と **Tier 2 統一 LIR マージ** を追加する。

- 共有可変状態ゼロ・スレッド安全・`main()` 不要。
- 独立バンプアリーナ＋Fuel 制限により、ホスト C99 アプリのメモリ・GC・シグナルへ非干渉。
- プラグイン・DSL 評価・並列ワーカー・Wasm32 輸出に最適。

#### 4.2 Mode 2: Shared Runtime（`proteus_rt_init` ＋ `proteus_handle_t`）

同一プロセス内で C99 と Scheme がオブジェクトやクロージャを共有し、双方向コールバック（Scheme → C99 → Scheme）を行うための拡張モードである。

- `proteus_rt_init(void)` / `proteus_rt_shutdown(void)`: 共有 Proteus GC ヒープおよびルートハンドルテーブルを初期化・解放する（冪等）。
- `proteus_handle_t`: 世代カウンタ付きスロットインデックス（64-bit: `gen:32 | slot:32`）。Copying GC によるオブジェクト移動の影響を受けず、解放済みハンドルへの再アクセス（UAF）を O(1) で検出・拒否する（CWE-416）。
- 境界 API の戻り値は `proteus_status_t`（`PROTEUS_OK`, `PROTEUS_ERR_NULL`, `PROTEUS_ERR_TYPE`, `PROTEUS_ERR_BOUNDS`, `PROTEUS_ERR_FUEL`, `PROTEUS_ERR_OOM`, `PROTEUS_ERR_EXCEPTION`, `PROTEUS_ERR_CONT_BARRIER`）を統一契約とする。

#### 4.3 C99 側利用例と自動生成ヘッダ契約

```c
#include "rules_export.h"   /* Scheme の (define-export ...) から自動生成 */

int main(void) {
    /* Mode 1: 独立コンテキスト（現行どおり・スレッド安全） */
    proteus_ctx_t *ctx = rules_ctx_create(65536, 100000);
    int64_t price = rules_eval_discount(ctx, 2, 1000);
    rules_ctx_destroy(ctx);

    /* Mode 2: 共有ランタイム ＋ クロージャハンドル保持・呼出（Phase F3） */
    if (proteus_rt_init() != PROTEUS_OK) {
        return 1;
    }
    proteus_handle_t fn = rules_make_scorer(10);
    int64_t score = 0;
    proteus_status_t st = rules_call_scorer(fn, 42, &score);
    if (st != PROTEUS_OK) {
        const char *msg = proteus_last_error_message();
        /* ログ出力等のエラー処理 */
    }
    proteus_handle_release(fn);
    return (st == PROTEUS_OK) ? (int)(price + score) : 1;
}
```

---

### 5. 核心技術課題の解決設計

#### 5.1 Moving GC と生ポインタ（`callback #f` / `#t` 2 層ポリシー）

Proteus の Scheme GC はコピー GC であり、GC 発生時にヒープオブジェクトのアドレスが移動する。これを放置したまま生ポインタを C99 に渡すと、再入時に致命的な UAF（CWE-416）を起こす。本設計では **2 層ポリシー** で安全性とゼロコピー性能を両立する。

1. **`(callback #f)`（既定・非再入高速パス）**:
   - C99 関数が Scheme を一切再入しない契約の下では GC は絶対に発生しないため、`bytevector` / 文字列内部バッファを **ゼロコピーで生ポインタ渡し** できる。
   - **静的検証（Tier 2 統一 LIR 時）**: コールグラフ到達可能性解析（Self-SAST）により、`(callback #f)` の呼び出し先から Scheme 関数への逆呼び出し経路が存在しないことをコンパイル時に検査し、違反はビルドエラー（Fail-Closed）とする。
2. **`(callback #t)`（再入可能パス）**:
   - Scheme オブジェクトの生 GC ポインタを C99 へ直接渡すことを **型・コンパイラレベルで禁止** する。
   - 代わりに、**間接ハンドル `proteus_handle_t`（GC ルート自動登録）** または **一時コピー済み C バッファ / ピン留め領域** のみを許可する。

#### 5.2 `%hp` / `%hlim` レジスタ同期と `exit-frame` GC スタックウォーク

`Scheme → C99 → Scheme` の再入では、外側の Scheme フレームが `%hp`/`%hlim` をレジスタに保持したまま中間の C99 フレーム（Scheme スタックマップを持たない）を挟む。これを安全に処理するため、**`(callback #t)` 境界トランポリン** においてのみ以下のプロトコルを実行する。

1. **Scheme → C99 出発時**: `%hp` / `%hlim` をスレッドローカルのランタイム状態構造体 `proteus_rt_state` へ書き戻し、現在の `%sp` と直前の exit-frame ポインタを連結した **exit-frame レコード** をスタック上に積む。
2. **C99 → Scheme 再入時**: 境界ラッパが `proteus_rt_state` から最新の `%hp` / `%hlim` をロードし、再入 Scheme コードを実行する。再入中に GC が走った場合、GC スタックウォーカーは exit-frame の連鎖に従って **中間の C99 フレーム群を丸ごとスキップし、外側の Scheme フレームのスタックマップへジャンプ** する。
3. **Scheme → C99 → Scheme 復帰時**: 復帰前に最新 `%hp` / `%hlim` を書き戻し、exit-frame を pop し、外側の Scheme 側が `%hp` / `%hlim` を再ロードする。

`(callback #f)` の場合は `%hp`/`%hlim` が callee-saved で不変であり GC も起きないため、トランポリン自体を省略できる。

#### 5.3 例外（`raise`）と継続（`call/cc`）の境界バリア（Fail-Closed）

Scheme の例外送出や継続ジャンプが C99 のスタックフレームを飛び越えて巻き戻すと、C99 側の `malloc`・ファイル記述子・ロックがリークし、再入 `call/cc` で C99 スタックを複製すると未定義動作になる。

- **例外バリア（C99 → Scheme 境界）**: 未捕捉の Scheme 例外は必ず境界ラッパで捕捉し、`PROTEUS_ERR_EXCEPTION` ＋エラーメッセージ文字列（TLS 格納・有界長）として C99 へ返却する。C99 フレームを越えた異常巻き戻しは一切行わない。
- **継続バリア（Prompt / Barrier）**: C99 境界フレームを跨ぐ `call/cc` キャプチャおよび再入ジャンプは禁止する。境界に継続バリアフラグを立て、越境試行時は明確な R7RS エラー（`PROTEUS_ERR_CONT_BARRIER`）として Fail-Closed 拒否する。Wasm32 の選択的 CPS トランポリン（`170e_wasm_cps.scm`）においても同様に C99 境界を継続バリアとして扱う。

#### 5.4 統一 `%lir-program`・事前局所再編成（Phase F0-a〜F0-c）と非対象範囲

全面的な Nanopass 再編成は不要であるが、現行コードベースの構造上、混在 LIR 実装前に **以下の 3 点に絞った局所的な事前再編成（Phase F0-a〜F0-c）** を実施する。

1. **F0-a（[Issue #1268](../issues/closed/1000-1499/1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)）: `%lir-program` 正規アクセサ SSOT 化・`%func` 属性導入・`sbi-merge-lir-modules` 拡張**:
   - 現状、`%lir-program` は Scheme 側が 5 要素 `(strings stackmaps %lir-functions %lir-main)` であるのに対し、C99 側（[lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)）は条件付き `(data ...)` と末尾メタデータ（`weak-fns`, `weak-data`, `aliases`, `top-asm`）を追加する可変長構造であり、`sbi-merge-lir-modules` 等の `(list-ref prog 3)` / `(list-ref prog 4)` のような位置決め打ちアクセスが破綻する。
   - [lir_lang.scm](../../src/lir/lir_lang.scm) に各セクション正規アクセサ群を SSOT 定義し、位置決め打ちを排除する。
   - 各 `%func` へオプション属性として `(lang scheme | c99)` / `(abi scheme-fast | sysv-abi)` / `(no-callback #t | #f)` を付与する（未指定時は既存互換デフォルト＝`make check_scheme_no_diff` 0 差分）。
   - [sbi.scm](../../src/core/sbi.scm) の `sbi-merge-lir-modules` を拡張し、`(data ...)`（ラベル衝突防止付き）・`weak-fns`・`weak-data`・`aliases`・`top-asm` を欠落なく結合・重複排除するとともに、初期化順序（C99 静的データ → Scheme モジュール初期化 → エントリ）を規定する。
2. **F0-b（[Issue #1269](../issues/closed/1000-1499/1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md) — Closed）: `c99?` / `c-tu` 判定の関数単位ディスパッチ化**:
   - 現状、[133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm) の `lir-body-scheme-lir?` は引数の `insts` を使わずグローバル変数 `(not (car *lir-c99-mode*))` を返し、x86-64 バックエンド群（`140d`, `140e`, `143`, `143c`）や [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)（`*c-backend-c-tu*`）の **60 箇所以上** が TU 全体フラグで C99/Scheme を判定している。
   - 各最適化ロジック本体を書き換えるのではなく、**関数反復ループの入口** で現在関数の `(lang ...)` / `(abi ...)` 属性に応じて `*lir-c99-mode*` 等を動的に保存・切替・復元する構造へ集約し、低コストかつゼロ回帰で混在 LIR に対応する。
3. **F0-c（[Issue #1270](../issues/closed/1000-1499/1270-polyglot-f0c-split-c99-frontend-sources.md) — Closed）: `mk/sources.mk` の C99 フロントエンド 2 層分離**:
   - 現状、[mk/sources.mk](../../mk/sources.mk) の `C99_FRONTEND_SOURCES` はヘッダ解析層と LIR 降格・ランタイムビルトイン層が単一変数に混在し、`bin/proteus-cc` にのみリンクされている。このまま Scheme 側へ抱え込むと循環依存および `proteus-compiler.wasm` の `10 MiB` 予算圧迫を招く。
   - 以下の 2 層に分離する：
     - **`C99_PARSE_SEMA_SOURCES`**: `c_lang`, `float_ieee754`, `type_layout`, `lexer`, `preprocessor`, `parser`, `generated_c99_parser`, `sema`（ヘッダ・型・ABI 抽出専用）
     - **`C99_LOWER_SOURCES`**: `c99_lower_mir`, `c99_lower_abi`, `c99_lower_inline_asm`, `lower_to_lir` 等（`.c` 実装の LIR 降格用）

> [!NOTE]
> **事前再編成の対象外（Non-Goals — 触るべきでない領域）**
> - **Scheme フロントエンド Nanopass 群（`pass-010`〜`pass-121`）**: 責務・DAG・検証契約が既に整理済み。必要なのは `%call-foreign` 透過のみ。
> - **C99 フロントエンド内部の Nanopass（`c99_lower_mir` / `c99_lower_abi` / `c99_lower_inline_asm`）**: 分割済みで Lua 5.4.7 / Gauche 0.9.15 / CPython P0 で安定稼働中。
> - **x86-64 / AArch64 / Wasm32 バックエンドの命令選択・アセンブラ本体**: 共通 LIR 入力構造のまま F0-b の関数単位ディスパッチ化で連携可能。

#### 5.5 Wasm32 ＆ Playground 単一モジュール静的融合・Shadow Memory 保護

動的リンク（`.so`）が存在しない Wasm32 環境では、**Tier 2（統一 LIR マージ）が最も威力を発揮する**。

- **単一 `.wasm` への静的融合**: Scheme LIR と C99 LIR を 1 つの `%lir-program` に統合し、既存の `170_backend_wasm.scm` と `--wasm-ld --gc-sections` で単一 `.wasm` を生成する。全関数が同一線形メモリと関数テーブルを共有するため、Scheme の `%call-foreign` はネイティブより小さいオーバーヘッドで直接 Wasm `call` に降格できる。
- **インポート上限・サンドボックス不変条件**: Playground 実行時は既存の厳格 4-import ホワイトリスト（`env.proteus_host_{write,read,clock_ns,io}`）とバイナリサイズ上限を維持する。
- **Shadow Memory 保護（[[DSN-33-45]](DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md) 連携）**: C99 側に Shadow Memory サニタイザ（Issue `#1266`）を有効化して結合することで、Scheme から呼び出した C99 関数がバッファオーバーフローや UAF を起こした場合でも、**Scheme ヒープを破壊する前に構造化安全トラップとして捕捉する** ことが可能になる。

---

### 6. セキュリティ脅威モデル（CWE）＆ 品質ゲート

#### 6.1 セキュリティ契約・CWE 対策マトリクス

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-22**（パストラバーサル） | `(import-c "../../etc/passwd")` や `(sources ...)` による意図しないファイル読込 | 許可インクルードディレクトリ allowlist・正規化後の境界検査（既存 `diagnostic-safe-output-path?` 等と同等規約） |
| **CWE-416**（Use-After-Free） | Moving GC 移動後の生ポインタ参照、または解放済みハンドルの再利用 | `(callback #f)` 静的コールグラフ検査、`(callback #t)` 生 GC ポインタ越境禁止、`proteus_handle_t` 世代カウンタ検証 |
| **CWE-125 / CWE-787**（境界外 R/W） | `bytevector` スライス長不整合、C99 配列アクセスによる Scheme ヒープ破壊 | `(ptr, len)` 境界契約検査、およびオプションの C99 Shadow Memory サニタイザ保護（Wasm32 / Native） |
| **CWE-704**（型混同） | 手書き FFI 宣言と実 C99 実装の型不一致 | `(import-c ...)` による C99 フロントエンド SSOT 解析、構造体ポインタの型タグ検証 |
| **CWE-400**（リソース枯渇） | 再入ループ（Scheme→C99→Scheme）での Fuel 制限回避・スタック枯渇 | `proteus_ctx_t` / 共有ランタイムで Fuel 残高を境界越しに引き継ぎ、再入深度上限を設定 |
| **CWE-20**（不正入力・ABI 違反） | `NULL` ポインタ渡し・整数範囲外・不正 `abi`/`callback` 属性 | 境界スタブでの `NULL` 検査（`PROTEUS_ERR_NULL`）、`i8..u64` 範囲検査、属性ホワイトリスト検証 |

#### 6.2 必須品質ゲート

各 Phase 完了時は以下をすべて PASS させることとする。

1. **非干渉性・不動点**: `make check_scheme_no_diff`（0 差分）、`./bootstrap.sh`（`stage2 == stage3` ビット完全一致）。
2. **静的・トレーサビリティ規約**: `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`（2 引数 `+`/`*`、第一級 `car`/`cdr` 禁止）。
3. **双方向 E2E テスト（新設予定）**:
   - Native ELF64（`x86-64` / `AArch64`）：スカラー・`bignum`・`f32`/`f64`・構造体値渡し（16B 以下・`sret`）・`bytevector` スライス・再入コールバック・GC 強制発火ストレステスト・例外/継続バリア負例。
   - Wasm32 単一モジュール：Scheme + C99 混在コンパイル・実行、Shadow Memory 保護下での C99 OOB/UAF トラップ隔離、4-import ホワイトリスト維持。

---

### 7. 段階的実装ロードマップ（Phase F0〜F4）＆ 意思決定マトリクス

#### 7.1 Phase F0〜F4 詳細計画

| Phase | テーマ | 主な対象ファイル | 完了条件（Exit Criteria） |
| :---: | :--- | :--- | :--- |
| **F0-a** | **%lir-program 正規アクセサ・%func 属性・LIR マージャ拡張**（[#1268](../issues/closed/1000-1499/1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)） | [lir_lang.scm](../../src/lir/lir_lang.scm), [sbi.scm](../../src/core/sbi.scm), [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm), [130_lir.scm](../../src/lir/130_lir.scm) | 位置決め打ち `list-ref` を排除、`%func` に `(lang ...)`/`(abi ...)` を付与、`sbi-merge-lir-modules` が `(data ...)`・C99 メタデータを欠落なく結合。`check_scheme_no_diff` 0 差分 |
| **F0-b** | **`c99?` / `c-tu` 判定の関数単位ディスパッチ化**（[#1269](../issues/closed/1000-1499/1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md) — Closed） | `src/lir/lir_semantics.scm`, `src/lir/{128,132b,133,133a,133d}_*.scm`, [export_abi.scm](../../src/backends/common/export_abi.scm), `src/backends/x86_64/14{0c,0d,0e,3,3a}_*.scm`, [150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm), [160_backend_c.scm](../../src/backends/c/160_backend_c.scm), [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm) | 関数ループ境界での動的モード切替により混在 LIR で誤適用ゼロ（`test_polyglot_dispatch` `35/35`）。`check_scheme_no_diff` 0 差分・`./bootstrap.sh` 不動点一致 |
| **F0-c** | **`mk/sources.mk` C99 フロントエンド 2 層分離**（[#1270](../issues/closed/1000-1499/1270-polyglot-f0c-split-c99-frontend-sources.md) — Closed） | [sources.mk](../../mk/sources.mk), [build.mk](../../mk/build.mk), [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm), [c_lang.scm](../../src/frontends/c99/c_lang.scm), [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm) | `C99_PARSE_SEMA_SOURCES` と `C99_LOWER_SOURCES` に分離し、`test_c99_parse_sema_standalone` `16/16`・ELF `nm -u` 重複 0。`proteus-cc`・`proteus-cc.wasm`・`proteus-compiler.wasm` 回帰ゼロ |
| **F1** | **Scheme → C99 低レベル FFI 解放 ＆ 統合ビルド**（[#1291](../issues/closed/1000-1499/1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md) — Closed） | `src/frontends/scheme/{010_library,011_polyglot_ffi,025_top_level,050_cp0,070_anf,080_annotator}.scm`, [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm), [c_driver.scm](../../src/driver/c_driver.scm), [170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm) | `(define-foreign ...)` と `%call-foreign` 透過、`proteus-cc` 混在ビルド（Native ELF64 + Wasm32 `0 imports`）で整数・浮動小数点・文字列・`bytevector` スライスが動作（Zero-libc 保全のため静的 LTO / `.a` 優先、動的 `--dynamic`/`dlopen` はオプトイン分離） |
| **F2** | **C99 ヘッダ直接インポート `(import-c "foo.h")`**（[#1291](../issues/closed/1000-1499/1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md) — Closed） | [011_polyglot_ffi.scm](../../src/frontends/scheme/011_polyglot_ffi.scm), `src/frontends/c99/{sema,type_layout}.scm`, [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm) | 手書き FFI 宣言ゼロで `.h` から関数プロトタイプ・`enum`・構造体アクセサ・SysV 値渡し（16B 分割 / `sret`）を自動生成し外部 `.sld` ラッパーを提供。CWE-22 / CWE-704 負例 PASS |
| **F3** | **C99 → Scheme 共有ランタイム ＆ 双方向再入** | [export_abi.scm](../../src/backends/common/export_abi.scm), `src/runtime/`, `src/backends/{x86_64,aarch64,c,wasm}/`, [driver.scm](../../src/driver/driver.scm) | `proteus_rt_init()`・`proteus_handle_t`・`exit-frame` GC スタックウォーク・`%hp`/`%hlim` 同期・例外/継続バリア・`--target=obj` 直接輸出が動作。GC 強制発火時の再入ストレス PASS |
| **F4** | **クロス言語 LIR 最適化 ＆ Shadow Memory / Playground 統合** | [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm), [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm), `site/playground*`, `tests/backend/` | 境界の小関数インライン化・unbox/box 消去によるオーバーヘッド低減、Shadow Memory 保護下での Scheme→C99 実行、Playground 混在デモの E2E PASS |

> [!NOTE]
> **Dual-Mode `.sld` 連携**: Phase F1/F2（[Issue #1291](../issues/closed/1000-1499/1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md)）のネイティブ `(import-c ... (sources ...))` 経路と、`--target=scheme-lib`（[Issue #1289](../issues/closed/1000-1499/1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md) / [Issue #1290](../issues/closed/1000-1499/1290-c-derived-sld-library-factory-pilot-and-governance-gates.md)）の純 R7RS 変換経路は、[Issue #1292](../issues/closed/1000-1499/1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md) の `cond-expand` 機能識別子 `proteus-native-ffi` と 2 層 Dual-Mode `.sld` 規約（公開ファサード `lib/proteus/contrib/<name>.sld` ＋自動生成 `lib/proteus/contrib/<name>/portable.sld`）で単一公開ライブラリとして統合される。

#### 7.2 優先トラック選択マトリクス

着手順序は以下の 3 トラックから目的に応じて選択できる。

| トラック | 推奨順序 | 最短で得られる価値 |
| :--- | :--- | :--- |
| **Track A: C ライブラリ資産活用重視** | `F0 → F1 → F2` | Scheme から既存の C99 コード／ヘッダ（zlib, SQLite, 数値計算等）を 1 コマンド・手書き宣言ゼロで直接利用 |
| **Track B: 双方向アプリ統合重視** | `F0 → F3 → F1` | C99 ホストと Scheme が共有ヒープ＋世代ハンドルで安全に相互コールバック（プラグイン／スクリプトエンジン） |
| **Track C: Wasm32 / Playground 実証重視** | `F0 → F1 → F4` | ブラウザ上の単一 `.wasm` 内で Scheme と C99 が直接呼び合い、Shadow Memory で安全性を実証 |

#### 7.3 全 16 大専門エージェント多角的レビュー総括

| エージェント | 主な観点・合意事項 |
| :--- | :--- |
| **PM** | F0〜F4 の 5 段階分割と `Track A/B/C` の選択自由度によりリスクと工数を制御 |
| **SA** | 統一 `%lir-program` と関数単位 ABI 属性を単一正本とし、グローバル TU フラグ依存を解消 |
| **PLC** | 内蔵 C99 フロントエンドと `calling_convention.scm` の callee-saved 一致を最大活用 |
| **SWD** | 既存の `124_lir_call_abi.scm`・`export_abi.scm`・`sbi-merge-lir-modules` を段階拡張し二重実装を回避 |
| **SEC** | CWE-22（ヘッダパス）・CWE-416（ハンドル世代＋`no-callback` 検査）・CWE-125/787（Shadow Memory）を Fail-Closed で強制 |
| **AUD** | `(callback #f)` の静的コールグラフ検証と `check_scheme_no_diff` 0 差分を必須ゲート化 |
| **QA** | Native ELF64 / Wasm32 双方の双方向 E2E・GC 強制発火ストレステスト・例外/継続バリア負例を網羅 |
| **EMB** | Mode 1（`proteus_ctx_t` 独立アリーナ）および Zero-libc 単一モジュール結合を維持 |
| **APS** | Direct Cogen 生成 DSL からも `(import-c ...)` 済み C99 カーネルを呼び出せる拡張余地を担保 |
| **STR** | クロス言語インライン化・unbox/box 消去（Phase F4）で FFI 境界コストを極小化 |
| **DBA** | `.sbi` キャッシュと C99 ヘッダ解析結果の依存追跡を整合させ増分ビルドを高速化 |
| **NET** | Synapse（`DSN-37`）の非同期 I/O・ワーカー上で Mode 1（共有状態ゼロ）を安全に並列実行可能 |
| **IR** | C99 フロントエンドのエラー・型不一致診断を構造化 `(diagnostic ...)`（`DSN-33-25`）と統一 |
| **SM** | 3 段階ブートストラップ不動点と `proteus-compiler.wasm` サイズ・4-import 制約を継続監視 |
| **DES / EDU** | `(import-c ...)` と 2 モード体制の明確な語彙により学習コストと記述摩擦を低減 |

---

## 8. 輸出工場実戦化・次世代輸出先（Safe Rust / Pure Go / WIT）ロードマップ（SSOT）

| トラック | 対象内容 | 状態 / Issue |
| :---: | :--- | :--- |
| **基盤完了** | C ABI `--target=c-lib` / `shared`・Dual-Mode `.sld` 工場・Polyglot ドライバ統合 ＆ Phase F3 双方向コールバック | **完了** ([#1138](../issues/closed/1000-1499/1138-implement-c-abi-shared-library-export-and-ffi-templates.md), [#1305](../issues/closed/1000-1499/1305-dual-mode-sld-facade-codegen-and-lz4-json-rollout.md), [#1306](../issues/closed/1000-1499/1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md)) |
| **Wave 1（外部 ABI 実戦化）** | C ホスト Mode 2 共有ランタイム API（`proteus_rt_init` / `proteus_handle_t`）＆ ネイティブ `--target=obj` 直接輸出、クロス OS `.dylib`/`.dll` ＆ CMake/`pkg-config`、`export_abi.scm` SSOT 多言語型付きバインディング（`--emit-bindings=python,rust,go,cpp`）、Proof-Carrying ABI マニフェスト（`.proteus-attestation.json`）、Phase F4 言語境界越え LIR 最適化＆Shadow Memory | **完了** ([#1325](../issues/closed/1000-1499/1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md), [#1326](../issues/closed/1000-1499/1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md), [#1327](../issues/closed/1000-1499/1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md), [#1328](../issues/closed/1000-1499/1328-proof-carrying-abi-attestation-manifest-export.md), [#1329](../issues/closed/1000-1499/1329-polyglot-phase-f4-cross-language-lir-opt-and-shadow-memory.md)) |
| **Wave 2（品質保証 ＆ ショーケース）** | Export 層クロスバックエンド差分オラクル（`<lir-vm>` × `.so` × `wasm` × ソース輸出）＆ 「Direct Cogen × 輸出工場」1 コマンド製品出荷ショーケース | **完了** ([#1337](../issues/closed/1000-1499/1337-export-layer-cross-backend-differential-oracle.md), [#1338](../issues/closed/1000-1499/1338-direct-cogen-export-factory-e2e-showcase-pipeline.md)) |
| **Wave 3（次世代輸出先）** | **Proof-Carrying Safe Rust**（`--target=rust-lib`: O3 Uniqueness / Axiom `:borrow` 写像による `#![forbid(unsafe_code)]` / `no_std` クレート）、**Zero-`cgo` Pure Go**（`--target=go-lib`: ゼロ依存パッケージ）、**Wasm Component Model (WIT)**（`--target=wasm-component`） | **完了** ([#1333](../issues/closed/1000-1499/1333-proof-carrying-safe-rust-source-export-backend.md), [#1334](../issues/closed/1000-1499/1334-zero-cgo-pure-go-source-export-backend.md), [#1336](../issues/closed/1000-1499/1336-wasm-component-model-wit-export-target.md)) |
