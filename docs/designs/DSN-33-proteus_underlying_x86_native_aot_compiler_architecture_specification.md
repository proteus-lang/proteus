# [DSN-33] PROTEUS 包括設計仕様書: 検証付きメタコンパイラ＆言語ワークベンチ基盤（x86-64 / AArch64 / C99 / Wasm32 / R7RS Scheme ＆ JIT / VM）アーキテクチャ全体地図
## 〜 人間と AI エージェントが数学的正しさの保証付きで言語・DSL・最適化を安全に量産するための、Pure Scheme 完結型メタコンパイラ＆言語ワークベンチ基盤 〜

- **文書番号**: `DSN-33`
- **SSOT 4層アーキテクチャ構成（全 11 文書：親 1 ＋ 子 10）**:
  - **【10番台: コアコンパイラ（Frontend → Middle-End → Target Backend ＆ 相互運用/輸出）】**
    - [[DSN-33-11] Proteus 多言語フロントエンド（C99・C11 / Scheme）共通基盤 ＆ 構文・意味解析・CTFE アーキテクチャ設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) *(旧 DSN-33-02)*
    - [[DSN-33-12] Proteus 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) *(旧 DSN-33-01)*
    - [[DSN-33-13] Proteus 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド（x86-64 / AArch64 / Portable C / Wasm32 / R7RS Scheme / ELF リンカ）アーキテクチャ設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) *(旧 DSN-33-08 / 旧 DSN-33-51 統合)*
    - [[DSN-33-14] Proteus 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場 ＆ C99 ↔ Scheme 双方向連携アーキテクチャ設計書](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) *(旧 DSN-33-50 統合)*
  - **【20番台: 特殊化・JIT・言語ワークベンチ（Meta-Compilation & Specialization）】**
    - [[DSN-33-21] Proteus ステージ多相メタコンパイラ ＆ 二村射影フラクタル実行基盤設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) *(旧 DSN-33-03 / 旧 DSN-33-43 / 旧 DSN-33-24 統合)*
    - [[DSN-33-22] Proteus 言語ワークベンチ（Language Workbench）: PEG 構文解析・Direct Cogen・AI 自律修復閉ループ統合設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) *(旧 DSN-33-04 / 旧 DSN-33-25 統合)*
    - [[DSN-33-23] Proteus 内因的メタトレーシング JIT アーキテクチャ包括設計書](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md) *(旧 DSN-33-05 / 旧 DSN-34)*
  - **【30番台: ランタイム・OS境界（Runtime Substrate）】**
    - [[DSN-33-31] Proteus Zero-libc / Freestanding Pure Scheme ベアメタルランタイム ＆ `seccomp-bpf` 自動サンドボックス設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) *(旧 DSN-33-07 / 旧 DSN-36 / 旧 DSN-33-48 統合)*
  - **【40番台: 検証・ベンチマーク・形式証明（Verification, Security & Benchmarking）】**
    - [[DSN-33-41] ILisp・Proteus AOT・Proteus JIT 3種実行系 継続的性能評価・ベンチマーク基盤設計書](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md) *(旧 DSN-33-06 / 旧 DSN-35)*
    - [[DSN-33-42] Proteus LIR 形式意味論・参照 VM（`<lir-vm>`）・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) *(旧 DSN-33-45 / 旧 DSN-33-46 統合)*
- **外部 OSS 実証ケーススタディ（`docs/case_studies/` へ分離）**:
  - [[CS-01] Lua 5.4.7 ＆ musl libc セルフホスト実証](../case_studies/CS-01-lua_547_and_musl_self_hosting.md) *(旧 DSN-33-44 / 旧 DSN-33-32 / 旧 DSN-33-09)*
  - [[CS-02] Gauche 0.9.15 ＆ Boehm GC コンパイル・クロスブートストラップ実証](../case_studies/CS-02-gauche_0915_and_boehm_gc.md) *(旧 DSN-33-47)*
  - [[CS-03] CPython 3.12 (C11) コンパイル実証 ＆ Phase P0〜P4 ベースライン](../case_studies/CS-03-cpython_312_c11_compilation.md) *(旧 DSN-33-49)*
- **文書ステータス**: `APPROVED / MASTER-ARCHITECTURE-MAP (SSOT Consolidated via Issue #1288)`
- **上位・関連設計書**:
  - [[REQ-01] システム要求事項定義書](../requirements/REQ-01-system_requirements.md) / [[REQ-02] 主要機能一覧](../requirements/REQ-02-feature_list.md) / [[MNG-01] 文書管理台帳](../processes/MNG-01-document_ledger.md)
  - [[DSN-37] Synapse 二面並行処理ランタイム設計書](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [[DSN-38] TCP / HTTP サーバ ＆ Zero-libc ネットワーク基盤アーキテクチャ設計書](DSN-38-proteus_http_server_and_network_runtime_architecture.md)
- **【主査・報告】 IT Specialist (Programming Languages & Compilers / PLC) / Systems Architect (SA)**
- **【共同主査】 Project Manager (PM) / Software Development (SWD) / Software Quality Assurance Specialist (QA)**

---

## 目次

- [1. 概要とコアポジショニング](#1-概要とコアポジショニング)
- [2. 4層 SSOT 設計体系と責務境界マップ](#2-4層-ssot-設計体系と責務境界マップ)
- [3. 旧文書番号 → SSOT 正本マッピング表](#3-旧文書番号--ssot-正本マッピング表)
- [4. Phase 3 リポジトリ構成と必須品質ゲート](#4-phase-3-リポジトリ構成と必須品質ゲート)

---

## 1. 概要とコアポジショニング

本仕様書は、**PROTEUS (Self-Contained Verified Meta-Compiler & Language Workbench)** の最上位アーキテクチャ地図である。詳細仕様は 10〜40 番台の **10 本の個別正本設計書** および上位ランタイム設計書（`DSN-37` / `DSN-38`）へ SSOT 集約し、外部 OSS コンパイル実証レポートは `docs/case_studies/`（`CS-01`〜`CS-03`）へ分離して管理する。

```text
+=================================================================================+
|             1. Authoring Plane (Humans & Autonomous AI Agents)                  |
|   - PEG 文法 + ステージ多相評価器 (Now/Later) / DSL / C99・C11 / Scheme         |
|   - 統一構造化診断 S 式 (diagnostic ... (counterexample ...) (fix-hint ...))    |
+=================================================================================+
                                       │
                                       ▼
+=================================================================================+
|          2. Meta-Compiler & Verification Core (DSN-33-11..13, 21..23, 42)       |
|   - Scheme (R7RS) / C99・C11 多言語フロントエンド ＆ Packrat PEG パーサ合成     |
|   - 4層 Nanopass / Picopass DAG + Direct Cogen (Tower Collapse)                 |
|   - 内蔵 Axiom 証明カーネル (BV/LRAT 分離)・参照 VM (<lir-vm>)・Self-SAST/DAST |
|   - 型付き機械語 LIR ＆ 3 段階セルフホスティング (stage2 == stage3)             |
+=================================================================================+
           │                                 │                               │
           ▼                                 ▼                               ▼
+-----------------------+    +------------------------------+    +-------------------------+
| 3a. Multi-Target      |    | 3b. Synapse & Net Runtime    |    | 3c. Interop & Export    |
|   (DSN-33-13 / 31)    |    |     (DSN-37 / DSN-38)        |    |     (DSN-33-14)         |
| - x86-64 / AArch64    |    | - Control vs Data Plane 分離 |    | - C99 <-> Scheme 双方向 |
| - Portable C / Wasm32 |    | - Arena / Move / FBIP / Fuel |    | - .c/.h, .so/.dylib     |
| - R7RS Scheme / Zero- |    | - L4 TCP / L7 HTTP / epoll   |    | - Wasm32 / WASI 融合    |
|   libc + seccomp-bpf  |    |                              |    |                         |
+-----------------------+    +------------------------------+    +-------------------------+
```

> **客観的信頼性エビデンス**:
> 「R7RS-small 923/923 全モード合格」「3 段階セルフホスティング不動点一致（`stage2 == stage3`）」「無改変 Lua 5.4.7 / musl（[CS-01](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)）・Gauche 0.9.15 / Boehm GC（[CS-02](../case_studies/CS-02-gauche_0915_and_boehm_gc.md)）・CPython 3.12.12 コア（[CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md)）のビルド＆差動検証」により実証済み。

---

## 2. 4層 SSOT 設計体系と責務境界マップ

```mermaid
flowchart TB
    subgraph L10 ["10番台: コアコンパイラ ＆ 相互運用/輸出層"]
        D11["DSN-33-11<br/>多言語フロントエンド (Scheme/C99・C11) ＆ CTFE"]
        D12["DSN-33-12<br/>4階層パス (Pipeline/Pass/Nanopass/Picopass) ＆ DAG"]
        D13["DSN-33-13<br/>型付き LIR・x86-64/AArch64/C/Wasm/R7RS Scheme"]
        D14["DSN-33-14<br/>外部輸出工場 ＆ C99 <-> Scheme 双方向連携"]
        D11 --> D12 --> D13 --> D14
    end

    subgraph L20 ["20番台: 特殊化・JIT・言語ワークベンチ層"]
        D21["DSN-33-21<br/>ステージ多相部分評価・BTA・インタプリタ合成"]
        D22["DSN-33-22<br/>言語ワークベンチ・Direct Cogen・AI 閉ループ統合"]
        D23["DSN-33-23<br/>内因的メタトレーシング JIT (W^X / Deopt)"]
    end

    subgraph L30 ["30番台 ＆ 上位ランタイム層"]
        D31["DSN-33-31<br/>Zero-libc ランタイム ＆ seccomp-bpf サンドボックス"]
        D37["DSN-37 / DSN-38<br/>Synapse 二面並行ランタイム ＆ TCP/HTTP 基盤"]
    end

    subgraph L40 ["40番台: 検証・形式証明・ベンチマーク層"]
        D41["DSN-33-41<br/>継続的ベンチマーク ＆ 回帰検証基盤"]
        D42["DSN-33-42<br/>LIR 意味論・参照 VM・SAST/DAST・Axiom 証明検証器"]
    end

    CS["docs/case_studies/<br/>CS-01 Lua / CS-02 Gauche / CS-03 CPython"]

    L20 -->|"Lowering / .rodata"| D13
    D22 -->|"閉ループ統合"| D42
    D22 -->|"プレーン統合"| D37
    D13 -->|"実行基盤"| D31
    D13 <-->|"意味論オラクル / TV / Proof"| D42
    L10 -->|"実証ケース"| CS
```

| 層 | 正本番号 | 単一責務（SSOT） |
| :---: | :---: | :--- |
| **10** | **[DSN-33-11](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)** | Scheme / C99・C11 フロントエンド、Source Span、Binding ID、CTFE、数値塔、`.sbi` キャッシュ |
| **10** | **[DSN-33-12](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)** | 4階層パス、変換 (`pico`)・解析 (`femto`)・検査 (`atto`) の責務分離、融合・2次元 DAG |
| **10** | **[DSN-33-13](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)** | Core/Managed LIR 分離、`define-value-repr`、ABI、Braun SSA、全 5 バックエンド（x86-64 / AArch64 / C / Wasm32 / R7RS Scheme）・ELF リンカ |
| **10** | **[DSN-33-14](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)** | `(define-export ...)` / `(import-c ...)`、`--target=c-lib`/`shared`、`proteus_ctx_t` / `proteus_handle_t`、C99↔Scheme 双方向連携、Wasm32 融合 |
| **20** | **[DSN-33-21](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)** | `<stage-dict>` (`Now`/`Later`)、4値 BTA 束、PSDS、`.rodata` 凍結、3 方式 Scheme インタプリタ自動生成 |
| **20** | **[DSN-33-22](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)** | ゲストオブジェクトモデル、PEG、Direct Cogen CLI 合成、DWARF 透過性、Axiom×AI 閉ループ・Synapse 統合・GTM |
| **20** | **[DSN-33-23](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)** | 限定継続トレース記録、ガード除去・仮想化、W^X メモリ保護、Deopt トランポリン |
| **30** | **[DSN-33-31](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)** | Zero-libc ベアメタルランタイム、直接 syscall、静的単一バイナリ、`seccomp-bpf` 自動サンドボックス |
| **40** | **[DSN-33-41](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)** | Proteus AOT / CNG / Tiered JIT / VM 等の継続的性能評価・統計的回帰検知基盤 |
| **40** | **[DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)** | `define-lir-op` 形式意味論、参照 VM (`<lir-vm>`)、翻訳検証、Self-SAST/DAST・ハードニング C99、Axiom 証明検証器・AI Superopt |

### 横断不変条件
1. **64bit 値表現とプラグイン化**: `define-value-repr`（`DSN-33-13`）とワークベンチ表現（`DSN-33-22`）で統一管理。
2. **GC とアリーナ境界**: Cheney 2-Space GC と Synapse アフィンデータプレーン（`DSN-37`）の直交分離。
3. **3段階セルフホスティング不動点**: `stage2 == stage3` ビット完全一致および Zero-Gauche 原則。
4. **TCB 分離と ABI 非干渉**: Axiom チェッカーは非信頼探索器から分離（`DSN-33-42`）。外部輸出は独立 `proteus_ctx_t` アリーナ（`DSN-33-14`）。

---

## 3. 旧文書番号 → SSOT 正本マッピング表

ソースコードコメント・クローズ済み Issue 履歴に残存する旧番号を追跡するための正典マッピング：

| 旧文書番号 | 現行 SSOT 正本 / 移管先 |
| :--- | :--- |
| `DSN-33-01` | [DSN-33-12](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) |
| `DSN-33-02` | [DSN-33-11](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) |
| `DSN-33-03` | [DSN-33-21](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) |
| `DSN-33-04` | [DSN-33-22](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) |
| `DSN-33-05` / `DSN-34` | [DSN-33-23](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md) |
| `DSN-33-06` / `DSN-35` | [DSN-33-41](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md) |
| `DSN-33-07` / `DSN-36` | [DSN-33-31](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) |
| `DSN-33-08` | [DSN-33-13](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) |
| `DSN-33-09` / `DSN-33-32` / `DSN-33-44` | [CS-01](../case_studies/CS-01-lua_547_and_musl_self_hosting.md) |
| `DSN-33-24` / `DSN-33-43` | [DSN-33-21](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) §10 |
| `DSN-33-25` | [DSN-33-22](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) §9 |
| `DSN-33-45` | [DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) §10 |
| `DSN-33-46` | [DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) §11 |
| `DSN-33-47` | [CS-02](../case_studies/CS-02-gauche_0915_and_boehm_gc.md) |
| `DSN-33-48` | [DSN-33-31](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) §7 |
| `DSN-33-49` | [CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md) |
| `DSN-33-50` | [DSN-33-14](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) §7 |
| `DSN-33-51` | [DSN-33-13](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) §5.6 |

---

## 4. Phase 3 リポジトリ構成と必須品質ゲート

```text
proteus/
├── Makefile / mk/           # モジュラー Makefile 群 (sources, build, bootstrap, test_*, bench)
├── bootstrap.sh             # 3-Stage セルフホスト不動点検証 (stage2 == stage3)
├── src/                     # core/, frontends/{scheme,c99}/, lir/, backends/{common,x86_64,aarch64,c,wasm}/, vm/, jit/, runtime/, axiom/, workbench/, peg/, driver/
├── lib/                     # core/, scheme/, srfi/, proteus/{axiom,synapse,net}/
├── examples/                # DSL・TCP/HTTP・FFI 輸出サンプル群
├── tests/                   # ドメイン別テストスイート
├── benchmarks/              # 性能評価・回帰基盤
├── scripts/ / tools/        # リンタ・整合検証・差分ツール
├── docs/                    # processes/, requirements/, designs/ (SSOT), case_studies/ (CS-*), spec_*, guide_*, ref_*, issues/
└── site/                    # GitHub Pages 静的サイト
```

必須品質ゲート（詳細は [DSN-33-41](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)、[DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)、および [guide_testing.md](../guide_testing.md)）：
1. **静的・トレーサビリティ**: `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` および `bash .githooks/pre-commit`。
2. **不変性・回帰**: `make check_scheme_no_diff`（0 diff）、`make test_fast`、`make test_backend_opcode_conformance`、`make test_backend_4way_diff`。
3. **セルフホスト不動点**: `./bootstrap.sh`（`stage2 == stage3`）。
4. **ドキュメント整合**: 相対リンク切れ 0 件・絶対パス 0 件・`MNG-01` および `docs/issues/README.md` 同期。
