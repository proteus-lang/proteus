# [DSN-33-14] 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書
## 〜 言語の輸出工場：既存システム全体を置き換えずに、検証済み DSL・高速コアだけを `.so` / Pure C99 / Wasm32 として即座に組み込む 〜

- **文書番号**: `DSN-33-14`
- **親文書**: [[DSN-33] PROTEUS 包括設計仕様書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **階層**: 第 1 層（コアコンパイラ：バックエンド・外部 ABI 輸出）
- **文書ステータス**: `PROPOSED (External Export Architecture Baseline)`
- **上位・関連文書**:
  - [[REQ-01] システム要求事項定義書](../requirements/REQ-01-system_requirements.md)
  - [[REQ-02] 主要機能一覧](../requirements/REQ-02-feature_list.md)
  - [[MNG-01] 文書管理・ドキュメント台帳](../processes/MNG-01-document_ledger.md)
  - [[DSN-33] Proteus ネイティブ AOT コンパイラ包括設計仕様書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
  - [[DSN-33-13] 型付き機械語 LIR・2層 Dialect・ABI ＆ 多重ターゲットバックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-50] C99 ↔ Scheme シームレス双方向連携（Unified Polyglot Interop）アーキテクチャ設計書](DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)
  - [[DSN-33-22] 言語ワークベンチ・PEG・Direct Cogen 設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [[DSN-33-31] Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [[DSN-33-45] 内蔵 SAST / DAST ＆ ハードニング C99 アーキテクチャ設計書](DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md)
  - [[DSN-33-46] 内蔵証明検証器（Axiom）＆ 関係等価性検証アーキテクチャ設計書](DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md)
  - [[DSN-37] Synapse 二面並行処理ランタイム設計書](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [[DSN-33-25] 検証付きメタコンパイラ＆言語ワークベンチ統合アーキテクチャ設計書](DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- **関連 Issue**:
  - [Issue #1138 (C ABI ライブラリ輸出 `--target=c-lib` / `--target=shared` ＆ Python/Go/Rust FFI 実証)](../issues/1138-implement-c-abi-shared-library-export-and-ffi-templates.md)
  - [Issue #1140 (Zero-dep C99 経由の Wasm32 / WASI 輸出 `--target=wasm-via-c`)](../issues/1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md)
  - [Issue #1141 (LIR 直接出力ネイティブ Wasm32 バックエンド ＆ 組み込み Cogen DSL)](../issues/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md)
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

外部から呼び出し可能なエントリポイントを明示するため、コンパイル時に検証される型付き輸出宣言 `(define-export ...)` を導入する（[Issue #1138](../issues/1138-implement-c-abi-shared-library-export-and-ffi-templates.md)）。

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
   - 輸出対象の DSL・関数は原則として Synapse Data Plane モデル（[DSN-37](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md) / [DSN-33-25](DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md) §4）で動作し、呼び出し終了時の `reset` によって決定論的メモリ利用を保証する。
3. **スレッド安全性**:
   - 可変グローバル状態を一切生成せず、各呼び出しが明示的 `proteus_ctx_t*`（またはスレッドローカルコンテキスト）を受け取るため、Go の並列 goroutine や Rust のマルチスレッド環境からロックフリーで同時実行できる。

---

## 3. `--target=c-lib` ＆ `--target=shared` コード生成

### 3.1 Portable C99 ライブラリ出力（`160_backend_c.scm` 拡張）

[160_backend_c.scm](../../src/backends/c/160_backend_c.scm) にライブラリモード（`*c-backend-lib-mode*`）を追加し、以下を実現する:

- `main(int argc, char** argv)` 関数を生成しない。
- 全内部関数・静的データラベルにモジュールプレフィックス（`--module-name <mod>`）と `static` 記憶クラスを付与し、ホストや他の Proteus 生成ライブラリとのリンク時シンボル衝突をゼロにする。
- 外部依存を `<stdint.h>`, `<stddef.h>`, `<string.h>`（あるいは自前インライン `proteus_memcpy` 選択時ゼロヘッダ）に限定する。
- [DSN-33-45](DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md) の `--emit-hardened-c99` 契約と互換性を保ち、未定義動作（符号付きオーバーフロー・負シフト）を発生させない。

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

[Issue #1140](../issues/1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md) として以下を実施する。

1. **C99 Wasm32 ポータビリティ契約の確立**:
   - `--target=c-lib` が出力するコードが 32-bit アドレス空間（ILP32 / Wasm32）でも破綻しないよう、Tagged Value 表現（`int64_t` 固定、ポインタ→整数キャスト時の `uintptr_t` 明示、構造体アライメントの `sizeof(void*)` 非依存化）を保証する。
   - システムコール直接呼び出しや POSIX ソケット等に依存しない純粋計算・DSL コアに適用し、外部 `libc`（WASI libc すら不要な freestanding `wasm32-unknown-unknown` を含む）へのリンク依存をゼロにする。
2. **CLI 統合 ＆ ブラウザ／WASI 実証**:
   - `proteus build --target=wasm-via-c`（オプションで WASI / freestanding 切替）で `clang --target=wasm32-unknown-unknown -nostdlib -Wl,--no-entry -Wl,--export-dynamic` 等を呼び出して `.wasm` を生成。
   - `examples/export/wasm/` にブラウザ JS（`WebAssembly.instantiate`）および WASI CLI 実行テストを追加する。

### 4.2 Phase 2: ネイティブ Wasm32 バックエンド（`src/backends/wasm/`）

[Issue #1141](../issues/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md) として、外部 `clang` / LLVM すら不要な **純粋 Scheme 実装の LIR → Wasm32 直接コードジェネレータ** を構築する。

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
