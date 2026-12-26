# [DSN-33-50] C99 ↔ Scheme シームレス双方向連携（Unified Polyglot Interop）アーキテクチャ設計書
## 〜 共通 Typed Machine LIR と内蔵 C99 フロントエンドを活かした、手書き FFI ゼロ・Wasm32 統合・GC/例外安全な双方向相互運用 〜

- **文書番号**: `DSN-33-50`
- **親文書**: [[DSN-33] PROTEUS 包括設計仕様書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **階層**: 第 1 層（フロントエンド・統一 LIR・ABI・ランタイム統合）
- **文書ステータス**: `PROPOSED (Bidirectional Polyglot Interop Architecture)`
- **上位・関連文書**:
  - [[REQ-01] システム要求事項定義書](../requirements/REQ-01-system_requirements.md)
  - [[REQ-02] 主要機能一覧](../requirements/REQ-02-feature_list.md)
  - [[MNG-01] 文書管理・ドキュメント台帳](../processes/MNG-01-document_ledger.md)
  - [[DSN-33] PROTEUS 包括設計仕様書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
  - [[DSN-33-11] 多言語フロントエンド（C99/Scheme）共通基盤 ＆ CTFE アーキテクチャ設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [[DSN-33-13] 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重バックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-14] 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [[DSN-33-31] Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [[DSN-33-42] LIR 実行可能形式意味論・参照 VM ＆ 翻訳検証アーキテクチャ設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [[DSN-33-45] 内蔵 SAST / DAST ＆ ハードニング C99 アーキテクチャ設計書](DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md)
  - [[DSN-33-46] 内蔵証明検証器（Axiom）＆ 関係等価性検証アーキテクチャ設計書](DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md)
  - [[DSN-33-48] Zero-libc ELF 向け seccomp-bpf 自動サンドボックス設計書](DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md)
  - [[DSN-33-49] CPython 3.12 (C11) コンパイル ＆ 段階的 C11 拡張アーキテクチャ設計書](DSN-33-49-proteus_cpython_c11_compilation_architecture.md)
  - [[DSN-37] Synapse 二面並行処理ランタイム設計書](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
- **関連 Issue（Phase F0 事前再編成）**:
  - [Issue #1268 (F0-a: `%lir-program` 正規アクセサ・`%func` 属性・`sbi-merge-lir-modules` 拡張)](../issues/closed/1000-1499/1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)
  - [Issue #1269 (F0-b: LIR・バックエンドの `c99?`/`c-tu` 関数単位ディスパッチ化)](../issues/closed/1000-1499/1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)（Closed）
  - [Issue #1270 (F0-c: `mk/sources.mk` C99 フロントエンド 2 層分離)](../issues/closed/1000-1499/1270-polyglot-f0c-split-c99-frontend-sources.md)（Closed）
- **【主査・報告】**: Systems Architect (SA) / IT Specialist (PLC) / Software Development (SWD)
- **【共同主査】**: Information Security Specialist (SEC) / Embedded Systems Specialist (EMB) / Project Manager (PM)
- **【参画・協調】**: 全 16 大専門エージェント参画（PM, SEC, SA, QA, DBA, NET, IR, STR, SM, EMB, AUD, DES, EDU, SWD, APS, PLC）

---

## 体系目次

- [1. 概要・設計理念 ＆ 現行コードベース資産の棚卸し](#1-概要設計理念--現行コードベース資産の棚卸し)
  - [1.1 Proteus が双方向シームレス連携で持つ 3 つの独自優位性](#11-proteus-が双方向シームレス連携で持つ-3-つの独自優位性)
  - [1.2 統一パイプライン全体構成図](#12-統一パイプライン全体構成図)
  - [1.3 現行資産と未解消ギャップの棚卸し](#13-現行資産と未解消ギャップの棚卸し)
- [2. 3 層インターオペラビリティモデル（Tier 1〜3）](#2-3-層インターオペラビリティモデルtier-13)
- [3. Scheme → C99 シームレス呼び出し仕様](#3-scheme--c99-シームレス呼び出し仕様)
  - [3.1 `(import-c ...)` ヘッダ直接インポート構文と `(define-foreign ...)`](#31-import-c--ヘッダ直接インポート構文と-define-foreign-)
  - [3.2 型マッピング・SysV 構造体渡し・自動生成アクセサ](#32-型マッピングsysv-構造体渡し自動生成アクセサ)
  - [3.3 Scheme フロントエンド各パスでの `%call-foreign` 透過規則](#33-scheme-フロントエンド各パスでの-call-foreign-透過規則)
- [4. C99 → Scheme シームレス呼び出し仕様（2 モード体制）](#4-c99--scheme-シームレス呼び出し仕様2-モード体制)
  - [4.1 Mode 1: Isolated Context（`proteus_ctx_t` 独立アリーナ）](#41-mode-1-isolated-contextproteus_ctx_t-独立アリーナ)
  - [4.2 Mode 2: Shared Runtime（`proteus_rt_init` ＋ `proteus_handle_t`）](#42-mode-2-shared-runtimeproteus_rt_init--proteus_handle_t)
  - [4.3 C99 側利用例と自動生成ヘッダ契約](#43-c99-側利用例と自動生成ヘッダ契約)
- [5. 核心技術課題の解決設計](#5-核心技術課題の解決設計)
  - [5.1 Moving GC と生ポインタ（`callback #f` / `#t` 2 層ポリシー）](#51-moving-gc-と生ポインタcallback-f--t-2-層ポリシー)
  - [5.2 `%hp` / `%hlim` レジスタ同期と `exit-frame` GC スタックウォーク](#52-hp--hlim-レジスタ同期と-exit-frame-gc-スタックウォーク)
  - [5.3 例外（`raise`）と継続（`call/cc`）の境界バリア（Fail-Closed）](#53-例外raiseと継続callccの境界バリアfail-closed)
  - [5.4 統一 `%lir-program`・事前局所再編成（Phase F0-a〜F0-c）と非対象範囲](#54-統一-lir-program事前局所再編成phase-f0-af0-cと非対象範囲)
  - [5.5 Wasm32 ＆ Playground 単一モジュール静的融合・Shadow Memory 保護](#55-wasm32--playground-単一モジュール静的融合shadow-memory-保護)
- [6. セキュリティ脅威モデル（CWE）＆ 品質ゲート](#6-セキュリティ脅威モデルcwe--品質ゲート)
  - [6.1 セキュリティ契約・CWE 対策マトリクス](#61-セキュリティ契約cwe-対策マトリクス)
  - [6.2 必須品質ゲート](#62-必須品質ゲート)
- [7. 段階的実装ロードマップ（Phase F0〜F4）＆ 意思決定マトリクス](#7-段階的実装ロードマップphase-f0f4--意思決定マトリクス)
  - [7.1 Phase F0〜F4 詳細計画](#71-phase-f0f4-詳細計画)
  - [7.2 優先トラック選択マトリクス](#72-優先トラック選択マトリクス)
  - [7.3 全 16 大専門エージェント多角的レビュー総括](#73-全-16-大専門エージェント多角的レビュー総括)

---

## 1. 概要・設計理念 ＆ 現行コードベース資産の棚卸し

Proteus は Scheme（R7RS）と C99 の双方のフロントエンドを自前で保持し、どちらも同一の **Typed Machine LIR（`src/lir/`）** へ降格するコンパイラ基盤である。  
従来の他言語処理系における FFI（`ctypes` / `cgo` / 手書き `c-declare` 等）は、「人間が別ファイルに型宣言を二重記述し、外部ツールチェインで `.so` を作って動的リンクする」という摩擦・型不整合（CWE-704）・Wasm32 非対応という限界を抱えていた。

本設計書（`DSN-33-50`）は、[[DSN-33-14]](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)（外部輸出工場）と [[DSN-33-11]](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)（多言語フロントエンド）を架橋し、**C99 ↔ Scheme 間のシームレスな双方向相互運用** を以下の原則のもとで規定する。

- **Single Source of Truth（手書き FFI ゼロ）**: C ヘッダ（`.h`）および Scheme `(define-export ...)` を唯一の型契約とし、ABI ラッパ・構造体アクセサ・ヘッダを双方から自動生成する。
- **Unified LIR First（Native / Wasm32 共通）**: 外部 `.so` 依存を必須とせず、同一 `%lir-program` 結合により x86-64 / AArch64 ELF64 と単一 Wasm32 モジュール（ブラウザ Playground 含む）の両方で直接連携を実現する。
- **Zero-Cost Default & Opt-In Reentrancy**: 再入しない通常の Scheme → C99 呼び出しはレジスタ退避ほぼゼロ・ゼロコピーを既定とし、再入コールバック時のみ GC ルート保護と `%hp`/`%hlim` 同期を行う。
- **Zero Regression Invariant**: 既存 Scheme 単体コンパイル経路（`make check_scheme_no_diff` 0 差分）および 3 段階ブートストラップ不動点（`stage2 == stage3`）を絶対条件とする。

### 1.1 Proteus が双方向シームレス連携で持つ 3 つの独自優位性

1. **内蔵 C99 フロントエンドによる直接ヘッダ解析**:  
   [preprocessor.scm](../../src/frontends/c99/preprocessor.scm) → [parser.scm](../../src/frontends/c99/parser.scm) → [sema.scm](../../src/frontends/c99/sema.scm) → [type_layout.scm](../../src/frontends/c99/type_layout.scm)（`c99-compute-struct-layout!` / `c99-classify-sysv-aggregate` / `c99-plan-sysv-abi`）がコンパイラ内部に Scheme 関数として存在する。これにより外部の `libclang` / `bindgen` に頼らず、C99 ヘッダから直接・決定論的に FFI バインディングと構造体レイアウトを生成できる。
2. **Scheme と SysV AMD64 ABI の Callee-Saved レジスタ一致**:  
   [calling_convention.scm](../../src/core/calling_convention.scm) において、`*sysv-callee-saved-gprs*` と `*scheme-fast-callee-saved*` はともに `(%tmp2 %sp %fp %hp %env %hlim %tmp3)` を採用している。Scheme のヒープポインタ（`%hp`）・クロージャ環境（`%env`）・ヒープ上限（`%hlim`）が C99 側の callee-saved レジスタに配置されているため、**コールバックを行わない C99 呼び出し（`(callback #f)`）ではレジスタ退避コストほぼゼロで直接呼出できる**。
3. **統一 `%lir-program` とマルチモジュール LIR マージャ**:  
   [sbi.scm](../../src/core/sbi.scm) の `sbi-merge-lir-modules` を拡張し、Scheme LIR と C99 LIR を 1 つの `%lir-program` へ統合できる。これにより動的リンクが存在しない **ブラウザ Wasm32（Playground）や Zero-libc ベアメタル（[[DSN-33-31]](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)）でも Scheme ↔ C99 直接連携が完結する**。

### 1.2 統一パイプライン全体構成図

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

### 1.3 現行資産と未解消ギャップの棚卸し

| 領域 | 既存実装（SSOT ファイル） | 現状の到達度 | 本設計書で解消するギャップ |
| :--- | :--- | :--- | :--- |
| **C99 → Scheme 輸出** | [export_abi.scm](../../src/backends/common/export_abi.scm), [160_backend_c.scm](../../src/backends/c/160_backend_c.scm), [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm) | `--target=c-lib` / `shared` / `wasm` 実装済み（`proteus_ctx_t` 独立アリーナ、Python/Go/Rust E2E 実証済み） | 共有ランタイム（Mode 2）・`proteus_handle_t`・ネイティブ ELF64 `--target=obj` 直接輸出・再入コールバック |
| **Scheme → C99 LIR 呼出** | [130_lir.scm](../../src/lir/130_lir.scm), [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm) | `%c-call` / `%call-foreign` で SysV GPR/XMM/スタック配置と `fixnum`/`f64`/`cstr` 変換を実装済み | `i8..u64` / `bignum` 変換、構造体値渡し（`sret` / 16B 分割）、`bytevector` スライス、Scheme フロントエンド透過 |
| **C99 型・ABI 解析** | [preprocessor.scm](../../src/frontends/c99/preprocessor.scm), [parser.scm](../../src/frontends/c99/parser.scm), [sema.scm](../../src/frontends/c99/sema.scm), [type_layout.scm](../../src/frontends/c99/type_layout.scm) | `c99-compute-struct-layout!`, `c99-classify-sysv-aggregate`, `c99-plan-sysv-abi` 実装済み | Scheme `(import-c "foo.h")` からの直接呼び出し・構造体アクセサ自動合成 |
| **レジスタ規約** | [calling_convention.scm](../../src/core/calling_convention.scm) | `*sysv-callee-saved-gprs*` と `*scheme-fast-callee-saved*` が完全一致 | 再入境界での `%hp`/`%hlim` 退避・再ロードと `exit-frame` 連鎖ポインタ |
| **LIR マージャ / バックエンド** | [sbi.scm](../../src/core/sbi.scm)（`sbi-merge-lir-modules`）, [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm), [export_abi.scm](../../src/backends/common/export_abi.scm)（`*c-backend-c-tu*`） | Scheme モジュール同士の LIR マージは実装済み | `(data ...)` / `weak-fns` / `weak-data` / `aliases` / `top-asm` のマージ、関数単位 `(abi ...)`/`(lang ...)` メタデータ化 |
| **ドライバ統合** | [driver.scm](../../src/driver/driver.scm), [c_driver.scm](../../src/driver/c_driver.scm) | `proteus`（`.scm`）と `proteus-cc`（`.c`）が別ドライバ（バッチ `.o`/`.a` リンクは既存） | 単一コマンド混在ビルド（`proteus build app.scm kernel.c`）、Wasm32 混在ビルド |

---

## 2. 3 層インターオペラビリティモデル（Tier 1〜3）

利用シナリオ・セキュリティ要件・対象プラットフォームに応じて、以下の 3 層モデルを提供する。

| Tier | 名称 | 連携経路 | 主な用途・強み |
| :---: | :--- | :--- | :--- |
| **Tier 1** | **Zero-Friction C ABI Bridge** | `.h` 自動解析（Scheme→C99）＋ `(define-export ...)`（C99→Scheme）、`.o` / `.a` / `.so` リンク | 既存 C99 ライブラリ（libc / zlib / SQLite / 数値カーネル等）の手書き FFI なし利用、ホスト言語組み込み |
| **Tier 2** | **Unified Polyglot LIR LTO** | `proteus build app.scm kernel.c` で双方を単一 `%lir-program` へ結合（ELF64 / AArch64 / Wasm32） | 外部リンカ不要・1 コマンドビルド、**Wasm32 / Playground での直接混在実行**、クロス言語小関数インライン展開 |
| **Tier 3** | **Safe Bidirectional Reentrant Runtime** | `proteus_rt_init()`＋`proteus_handle_t`＋`exit-frame`＋例外/継続バリア＋Shadow Memory | C99 ↔ Scheme の双方向コールバック（Scheme→C99→Scheme）、クロージャの C99 保持、メモリ破壊からの Scheme 保護 |

---

## 3. Scheme → C99 シームレス呼び出し仕様

### 3.1 `(import-c ...)` ヘッダ直接インポート構文と `(define-foreign ...)`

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
| `(sanitize #f \| #t)` | ビルド設定継承 | `#t`: C99 側へ Shadow Memory 境界・UAF 検査を適用（[[DSN-33-45]](DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md)） |

### 3.2 型マッピング・SysV 構造体渡し・自動生成アクセサ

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

### 3.3 Scheme フロントエンド各パスでの `%call-foreign` 透過規則

現行の `%call-foreign` は LIR 層（[130_lir.scm](../../src/lir/130_lir.scm)、[124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm)）にのみ存在し、Scheme フロントエンド各パスでは一般ユーザー向けに公開されていない。これを正規の内部特殊形式として以下へ統合する。

- `src/frontends/scheme/010_library.scm`: `(import-c ...)` 認識・C99 ヘッダ解析キャッシュ（`.sbi` 連携）・ラッパ定義注入
- `src/frontends/scheme/030_desugar.scm` / `029b_desugar_boxing.scm`: `(define-foreign ...)` から `%call-foreign` への降格・引数評価順序保全
- `src/frontends/scheme/040_analysis.scm`: アリティ検査・型タグ整合性チェック
- `src/frontends/scheme/070_anf.scm`: 引数式の ANF 正規化（副作用順序を壊さない一時変数束縛）
- `src/frontends/scheme/110_closure_convert.scm`: `%call-foreign` を自由変数・クロージャ変換対象外として透過し、LIR 層へそのまま渡す
- `src/lir/124_lir_call_abi.scm`: `i8..u64` / `bignum` 変換・SysV 構造体分割・`sret` 対応を拡張

---

## 4. C99 → Scheme シームレス呼び出し仕様（2 モード体制）

現行の `(define-export ...)`（[[DSN-33-14]](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)）を破棄せず、用途に応じて **2 つのモード** を選択できる体系に拡張する。

### 4.1 Mode 1: Isolated Context（`proteus_ctx_t` 独立アリーナ）

既存の `--target=c-lib` / `--target=shared` / `--target=wasm` における標準モデルをそのまま継承し、**ネイティブ ELF64 `--target=obj` 直接輸出** と **Tier 2 統一 LIR マージ** を追加する。

- 共有可変状態ゼロ・スレッド安全・`main()` 不要。
- 独立バンプアリーナ＋Fuel 制限により、ホスト C99 アプリのメモリ・GC・シグナルへ非干渉。
- プラグイン・DSL 評価・並列ワーカー・Wasm32 輸出に最適。

### 4.2 Mode 2: Shared Runtime（`proteus_rt_init` ＋ `proteus_handle_t`）

同一プロセス内で C99 と Scheme がオブジェクトやクロージャを共有し、双方向コールバック（Scheme → C99 → Scheme）を行うための拡張モードである。

- `proteus_rt_init(void)` / `proteus_rt_shutdown(void)`: 共有 Proteus GC ヒープおよびルートハンドルテーブルを初期化・解放する（冪等）。
- `proteus_handle_t`: 世代カウンタ付きスロットインデックス（64-bit: `gen:32 | slot:32`）。Copying GC によるオブジェクト移動の影響を受けず、解放済みハンドルへの再アクセス（UAF）を O(1) で検出・拒否する（CWE-416）。
- 境界 API の戻り値は `proteus_status_t`（`PROTEUS_OK`, `PROTEUS_ERR_NULL`, `PROTEUS_ERR_TYPE`, `PROTEUS_ERR_BOUNDS`, `PROTEUS_ERR_FUEL`, `PROTEUS_ERR_OOM`, `PROTEUS_ERR_EXCEPTION`, `PROTEUS_ERR_CONT_BARRIER`）を統一契約とする。

### 4.3 C99 側利用例と自動生成ヘッダ契約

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

## 5. 核心技術課題の解決設計

### 5.1 Moving GC と生ポインタ（`callback #f` / `#t` 2 層ポリシー）

Proteus の Scheme GC はコピー GC であり、GC 発生時にヒープオブジェクトのアドレスが移動する。これを放置したまま生ポインタを C99 に渡すと、再入時に致命的な UAF（CWE-416）を起こす。本設計では **2 層ポリシー** で安全性とゼロコピー性能を両立する。

1. **`(callback #f)`（既定・非再入高速パス）**:
   - C99 関数が Scheme を一切再入しない契約の下では GC は絶対に発生しないため、`bytevector` / 文字列内部バッファを **ゼロコピーで生ポインタ渡し** できる。
   - **静的検証（Tier 2 統一 LIR 時）**: コールグラフ到達可能性解析（Self-SAST）により、`(callback #f)` の呼び出し先から Scheme 関数への逆呼び出し経路が存在しないことをコンパイル時に検査し、違反はビルドエラー（Fail-Closed）とする。
2. **`(callback #t)`（再入可能パス）**:
   - Scheme オブジェクトの生 GC ポインタを C99 へ直接渡すことを **型・コンパイラレベルで禁止** する。
   - 代わりに、**間接ハンドル `proteus_handle_t`（GC ルート自動登録）** または **一時コピー済み C バッファ / ピン留め領域** のみを許可する。

### 5.2 `%hp` / `%hlim` レジスタ同期と `exit-frame` GC スタックウォーク

`Scheme → C99 → Scheme` の再入では、外側の Scheme フレームが `%hp`/`%hlim` をレジスタに保持したまま中間の C99 フレーム（Scheme スタックマップを持たない）を挟む。これを安全に処理するため、**`(callback #t)` 境界トランポリン** においてのみ以下のプロトコルを実行する。

1. **Scheme → C99 出発時**: `%hp` / `%hlim` をスレッドローカルのランタイム状態構造体 `proteus_rt_state` へ書き戻し、現在の `%sp` と直前の exit-frame ポインタを連結した **exit-frame レコード** をスタック上に積む。
2. **C99 → Scheme 再入時**: 境界ラッパが `proteus_rt_state` から最新の `%hp` / `%hlim` をロードし、再入 Scheme コードを実行する。再入中に GC が走った場合、GC スタックウォーカーは exit-frame の連鎖に従って **中間の C99 フレーム群を丸ごとスキップし、外側の Scheme フレームのスタックマップへジャンプ** する。
3. **Scheme → C99 → Scheme 復帰時**: 復帰前に最新 `%hp` / `%hlim` を書き戻し、exit-frame を pop し、外側の Scheme 側が `%hp` / `%hlim` を再ロードする。

`(callback #f)` の場合は `%hp`/`%hlim` が callee-saved で不変であり GC も起きないため、トランポリン自体を省略できる。

### 5.3 例外（`raise`）と継続（`call/cc`）の境界バリア（Fail-Closed）

Scheme の例外送出や継続ジャンプが C99 のスタックフレームを飛び越えて巻き戻すと、C99 側の `malloc`・ファイル記述子・ロックがリークし、再入 `call/cc` で C99 スタックを複製すると未定義動作になる。

- **例外バリア（C99 → Scheme 境界）**: 未捕捉の Scheme 例外は必ず境界ラッパで捕捉し、`PROTEUS_ERR_EXCEPTION` ＋エラーメッセージ文字列（TLS 格納・有界長）として C99 へ返却する。C99 フレームを越えた異常巻き戻しは一切行わない。
- **継続バリア（Prompt / Barrier）**: C99 境界フレームを跨ぐ `call/cc` キャプチャおよび再入ジャンプは禁止する。境界に継続バリアフラグを立て、越境試行時は明確な R7RS エラー（`PROTEUS_ERR_CONT_BARRIER`）として Fail-Closed 拒否する。Wasm32 の選択的 CPS トランポリン（`170e_wasm_cps.scm`）においても同様に C99 境界を継続バリアとして扱う。

### 5.4 統一 `%lir-program`・事前局所再編成（Phase F0-a〜F0-c）と非対象範囲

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

### 5.5 Wasm32 ＆ Playground 単一モジュール静的融合・Shadow Memory 保護

動的リンク（`.so`）が存在しない Wasm32 環境では、**Tier 2（統一 LIR マージ）が最も威力を発揮する**。

- **単一 `.wasm` への静的融合**: Scheme LIR と C99 LIR を 1 つの `%lir-program` に統合し、既存の `170_backend_wasm.scm` と `--wasm-ld --gc-sections` で単一 `.wasm` を生成する。全関数が同一線形メモリと関数テーブルを共有するため、Scheme の `%call-foreign` はネイティブより小さいオーバーヘッドで直接 Wasm `call` に降格できる。
- **インポート上限・サンドボックス不変条件**: Playground 実行時は既存の厳格 4-import ホワイトリスト（`env.proteus_host_{write,read,clock_ns,io}`）とバイナリサイズ上限を維持する。
- **Shadow Memory 保護（[[DSN-33-45]](DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md) 連携）**: C99 側に Shadow Memory サニタイザ（Issue `#1266`）を有効化して結合することで、Scheme から呼び出した C99 関数がバッファオーバーフローや UAF を起こした場合でも、**Scheme ヒープを破壊する前に構造化安全トラップとして捕捉する** ことが可能になる。

---

## 6. セキュリティ脅威モデル（CWE）＆ 品質ゲート

### 6.1 セキュリティ契約・CWE 対策マトリクス

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-22**（パストラバーサル） | `(import-c "../../etc/passwd")` や `(sources ...)` による意図しないファイル読込 | 許可インクルードディレクトリ allowlist・正規化後の境界検査（既存 `diagnostic-safe-output-path?` 等と同等規約） |
| **CWE-416**（Use-After-Free） | Moving GC 移動後の生ポインタ参照、または解放済みハンドルの再利用 | `(callback #f)` 静的コールグラフ検査、`(callback #t)` 生 GC ポインタ越境禁止、`proteus_handle_t` 世代カウンタ検証 |
| **CWE-125 / CWE-787**（境界外 R/W） | `bytevector` スライス長不整合、C99 配列アクセスによる Scheme ヒープ破壊 | `(ptr, len)` 境界契約検査、およびオプションの C99 Shadow Memory サニタイザ保護（Wasm32 / Native） |
| **CWE-704**（型混同） | 手書き FFI 宣言と実 C99 実装の型不一致 | `(import-c ...)` による C99 フロントエンド SSOT 解析、構造体ポインタの型タグ検証 |
| **CWE-400**（リソース枯渇） | 再入ループ（Scheme→C99→Scheme）での Fuel 制限回避・スタック枯渇 | `proteus_ctx_t` / 共有ランタイムで Fuel 残高を境界越しに引き継ぎ、再入深度上限を設定 |
| **CWE-20**（不正入力・ABI 違反） | `NULL` ポインタ渡し・整数範囲外・不正 `abi`/`callback` 属性 | 境界スタブでの `NULL` 検査（`PROTEUS_ERR_NULL`）、`i8..u64` 範囲検査、属性ホワイトリスト検証 |

### 6.2 必須品質ゲート

各 Phase 完了時は以下をすべて PASS させることとする。

1. **非干渉性・不動点**: `make check_scheme_no_diff`（0 差分）、`./bootstrap.sh`（`stage2 == stage3` ビット完全一致）。
2. **静的・トレーサビリティ規約**: `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`（2 引数 `+`/`*`、第一級 `car`/`cdr` 禁止）。
3. **双方向 E2E テスト（新設予定）**:
   - Native ELF64（`x86-64` / `AArch64`）：スカラー・`bignum`・`f32`/`f64`・構造体値渡し（16B 以下・`sret`）・`bytevector` スライス・再入コールバック・GC 強制発火ストレステスト・例外/継続バリア負例。
   - Wasm32 単一モジュール：Scheme + C99 混在コンパイル・実行、Shadow Memory 保護下での C99 OOB/UAF トラップ隔離、4-import ホワイトリスト維持。

---

## 7. 段階的実装ロードマップ（Phase F0〜F4）＆ 意思決定マトリクス

### 7.1 Phase F0〜F4 詳細計画

| Phase | テーマ | 主な対象ファイル | 完了条件（Exit Criteria） |
| :---: | :--- | :--- | :--- |
| **F0-a** | **%lir-program 正規アクセサ・%func 属性・LIR マージャ拡張**（[#1268](../issues/closed/1000-1499/1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)） | [lir_lang.scm](../../src/lir/lir_lang.scm), [sbi.scm](../../src/core/sbi.scm), [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm), [130_lir.scm](../../src/lir/130_lir.scm) | 位置決め打ち `list-ref` を排除、`%func` に `(lang ...)`/`(abi ...)` を付与、`sbi-merge-lir-modules` が `(data ...)`・C99 メタデータを欠落なく結合。`check_scheme_no_diff` 0 差分 |
| **F0-b** | **`c99?` / `c-tu` 判定の関数単位ディスパッチ化**（[#1269](../issues/closed/1000-1499/1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md) — Closed） | `src/lir/lir_semantics.scm`, `src/lir/{128,132b,133,133a,133d}_*.scm`, [export_abi.scm](../../src/backends/common/export_abi.scm), `src/backends/x86_64/14{0c,0d,0e,3,3a}_*.scm`, [150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm), [160_backend_c.scm](../../src/backends/c/160_backend_c.scm), [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm) | 関数ループ境界での動的モード切替により混在 LIR で誤適用ゼロ（`test_polyglot_dispatch` `35/35`）。`check_scheme_no_diff` 0 差分・`./bootstrap.sh` 不動点一致 |
| **F0-c** | **`mk/sources.mk` C99 フロントエンド 2 層分離**（[#1270](../issues/closed/1000-1499/1270-polyglot-f0c-split-c99-frontend-sources.md) — Closed） | [sources.mk](../../mk/sources.mk), [build.mk](../../mk/build.mk), [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm), [c_lang.scm](../../src/frontends/c99/c_lang.scm), [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm) | `C99_PARSE_SEMA_SOURCES` と `C99_LOWER_SOURCES` に分離し、`test_c99_parse_sema_standalone` `16/16`・ELF `nm -u` 重複 0。`proteus-cc`・`proteus-cc.wasm`・`proteus-compiler.wasm` 回帰ゼロ |
| **F1** | **Scheme → C99 低レベル FFI 解放 ＆ 統合ビルド** | `src/frontends/scheme/{030_desugar,040_analysis,070_anf,110_closure_convert}.scm`, [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm), [driver.scm](../../src/driver/driver.scm), [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm) | `(define-foreign ...)` と `%call-foreign` 透過、`proteus build app.scm kernel.c` 混在ビルド（Native ELF64 + Wasm32）で整数・浮動小数点・文字列・`bytevector` スライスが動作 |
| **F2** | **C99 ヘッダ直接インポート `(import-c "foo.h")`** | [010_library.scm](../../src/frontends/scheme/010_library.scm), `src/frontends/c99/{preprocessor,parser,sema,type_layout}.scm`, [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm) | 手書き FFI 宣言ゼロで `.h` から関数プロトタイプ・`enum`・構造体アクセサ・SysV 値渡し（16B 分割 / `sret`）を自動生成。CWE-22 / CWE-704 負例 PASS |
| **F3** | **C99 → Scheme 共有ランタイム ＆ 双方向再入** | [export_abi.scm](../../src/backends/common/export_abi.scm), `src/runtime/`, `src/backends/{x86_64,aarch64,c,wasm}/`, [driver.scm](../../src/driver/driver.scm) | `proteus_rt_init()`・`proteus_handle_t`・`exit-frame` GC スタックウォーク・`%hp`/`%hlim` 同期・例外/継続バリア・`--target=obj` 直接輸出が動作。GC 強制発火時の再入ストレス PASS |
| **F4** | **クロス言語 LIR 最適化 ＆ Shadow Memory / Playground 統合** | [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm), [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm), `site/playground*`, `tests/backend/` | 境界の小関数インライン化・unbox/box 消去によるオーバーヘッド低減、Shadow Memory 保護下での Scheme→C99 実行、Playground 混在デモの E2E PASS |

### 7.2 優先トラック選択マトリクス

着手順序は以下の 3 トラックから目的に応じて選択できる。

| トラック | 推奨順序 | 最短で得られる価値 |
| :--- | :--- | :--- |
| **Track A: C ライブラリ資産活用重視** | `F0 → F1 → F2` | Scheme から既存の C99 コード／ヘッダ（zlib, SQLite, 数値計算等）を 1 コマンド・手書き宣言ゼロで直接利用 |
| **Track B: 双方向アプリ統合重視** | `F0 → F3 → F1` | C99 ホストと Scheme が共有ヒープ＋世代ハンドルで安全に相互コールバック（プラグイン／スクリプトエンジン） |
| **Track C: Wasm32 / Playground 実証重視** | `F0 → F1 → F4` | ブラウザ上の単一 `.wasm` 内で Scheme と C99 が直接呼び合い、Shadow Memory で安全性を実証 |

### 7.3 全 16 大専門エージェント多角的レビュー総括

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
