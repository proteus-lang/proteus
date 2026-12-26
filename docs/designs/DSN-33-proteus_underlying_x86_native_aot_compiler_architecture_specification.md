# [DSN-33] PROTEUS 包括設計仕様書: 検証付きメタコンパイラ＆言語ワークベンチ基盤（x86-64 / AArch64 / C99 / Wasm32 ＆ JIT / VM）アーキテクチャ全体地図
## 〜 人間と AI エージェントが数学的正しさの保証付きで言語・DSL・最適化を安全に量産するための、Pure Scheme 完結型メタコンパイラ＆言語ワークベンチ基盤 〜

- **文書番号**: `DSN-33`
- **4層アーキテクチャ構成（個別正本仕様書一覧）**:
  - **【10番台: コアコンパイラ（Frontend → Middle-End → Target Backend ＆ 外部輸出）】**
    - [[DSN-33-11] Proteus 多言語フロントエンド（C99/Scheme）共通基盤 ＆ 構文・意味解析・CTFE アーキテクチャ設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) *(旧 DSN-33-02)*
    - [[DSN-33-12] Proteus 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) *(旧 DSN-33-01)*
    - [[DSN-33-13] Proteus 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド（x86-64 / AArch64 / Portable C / ELF リンカ）アーキテクチャ設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) *(旧 DSN-33-08)*
    - [[DSN-33-14] Proteus 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
    - [[DSN-33-50] Proteus C99 ↔ Scheme シームレス双方向連携（Unified Polyglot Interop）アーキテクチャ設計書](DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)
  - **【20番台: 特殊化・JIT・言語ワークベンチ（Meta-Compilation & Specialization）】**
    - [[DSN-33-21] Proteus ステージ多相メタコンパイラ ＆ 二村射影フラクタル実行基盤設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) *(旧 DSN-33-03)*
    - [[DSN-33-22] Proteus 言語ワークベンチ（Language Workbench）: ゲスト言語オブジェクトモデル・PEG構文解析フロントエンド・Direct Cogen コンパイラ自動生成 ＆ デバッグ透過性アーキテクチャ設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) *(旧 DSN-33-04)*
    - [[DSN-33-23] Proteus 内因的メタトレーシング JIT アーキテクチャ包括設計書](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md) *(旧 DSN-33-05 / 旧 DSN-34)*
    - [[DSN-33-25] Proteus 検証付きメタコンパイラ＆言語ワークベンチ統合アーキテクチャ設計書](DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
  - **【30番台: ランタイム・OS境界（Runtime Substrate）】**
    - [[DSN-33-31] Proteus Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) *(旧 DSN-33-07 / 旧 DSN-36)*
  - **【40番台: 検証・実証・ベンチマーク（Verification, Reference VM & Case Studies）】**
    - [[DSN-33-41] ILisp・Proteus AOT・Proteus JIT 3種実行系 継続的性能評価・ベンチマーク基盤設計書](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md) *(旧 DSN-33-06 / 旧 DSN-35)*
    - [[DSN-33-42] Proteus LIR 実行可能形式意味論・参照 VM（`<lir-vm>`）＆ 翻訳検証・性質検証アーキテクチャ設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
    - [[DSN-33-43] Proteus 3方式統合・二村射影 Scheme インタプリタ自動生成・双対導出 ＆ メタ循環統合アーキテクチャ設計書](DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md) *(旧 DSN-33-24)*
    - [[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証アーキテクチャ設計書](DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md) *(旧 DSN-33-32 / 旧 DSN-33-09)*
    - [[DSN-33-45] Proteus コンパイラ内蔵 SAST / DAST・多層差分オラクル ＆ ハードニング C99 パイプラインアーキテクチャ設計書](DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md)
    - [[DSN-33-46] Proteus コンパイラ内蔵証明検証器（Lean 型契約・機能等価性検証 ＆ Verified AI Superoptimization）アーキテクチャ設計書](DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md)
    - [[DSN-33-47] Proteus Gauche (C言語実装) コンパイル ＆ クロスブートストラップアーキテクチャ設計書](DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
- **文書ステータス**: `APPROVED / MASTER-ARCHITECTURE-MAP`
- **上位・関連設計書**:
  - [[REQ-01] システム要求事項定義書](../requirements/REQ-01-system_requirements.md) / [[REQ-02] 主要機能一覧](../requirements/REQ-02-feature_list.md) / [[MNG-01] 文書管理台帳](../processes/MNG-01-document_ledger.md)
  - [[DSN-37] Synapse 二面並行処理ランタイム設計書](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [[DSN-38] TCP / HTTP サーバ ＆ Zero-libc ネットワーク基盤アーキテクチャ設計書](DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - *歴史的出自注記*: 本基盤は旧 `DSN-01`〜`DSN-32`（ALisp / ILisp）における記号処理設計の知見を出自としつつ、現在は完全に独立・自己完結した **Proteus Verified Meta-Compiler & Language Workbench**（`proteus-lang/proteus`）として構築・運用されている。
- **【主査・報告】 IT Specialist (Programming Languages & Compilers / PLC) / Systems Architect (SA)**
- **【共同主査】 Project Manager (PM) / Software Development (SWD) / Software Quality Assurance Specialist (QA)**
- **【参画・協調】 16 大専門エージェント全員 (PM, SEC, SA, QA, DBA, NET, IR, STR, SM, EMB, AUD, DES, EDU, SWD, APS, PLC)**

---

## 目次

- [1. 概要とコアポジショニング（検証付きメタコンパイラ＆言語ワークベンチ基盤）](#1-概要とコアポジショニング検証付きメタコンパイラ言語ワークベンチ基盤)
  - [1.1 自己完結型ワークベンチ全体俯瞰](#11-自己完結型ワークベンチ全体俯瞰)
  - [1.2 4つの技術柱と客観的信頼性エビデンス（Proven Foundation）](#12-4つの技術柱と客観的信頼性エビデンスproven-foundation)
- [2. 4層設計体系と責務境界マップ](#2-4層設計体系と責務境界マップ)
  - [2.1 全体データフローと 4 層構成](#21-全体データフローと-4-層構成)
  - [2.2 親文書が統括する横断不変条件（メモリ・GC・セルフホスト・検証・ABI 非干渉）](#22-親文書が統括する横断不変条件メモリgcセルフホスト検証abi-非干渉)
- [3. ディレクトリ構成（Phase 3 標準）と品質ゲート](#3-ディレクトリ構成phase-3-標準と品質ゲート)
  - [3.1 Phase 3 リポジトリディレクトリ構成](#31-phase-3-リポジトリディレクトリ構成)
  - [3.2 必須品質ゲートとテスト基準](#32-必須品質ゲートとテスト基準)

---

## 1. 概要とコアポジショニング（検証付きメタコンパイラ＆言語ワークベンチ基盤）

本仕様書は、**PROTEUS (Self-Contained Verified Meta-Compiler & Language Workbench)** の最上位アーキテクチャ地図である。各サブシステムの詳細仕様は 10〜40 番台の個別正本設計書および上位ランタイム設計書（`DSN-37` / `DSN-38`）へ分離・委譲し、本書では全体構造・層間境界・横断不変条件のみを規定する。

### 1.1 自己完結型ワークベンチ全体俯瞰

Proteus の核となる価値提案は、**「人間と AI エージェントが、数学的正しさの保証付きで言語・DSL・最適化を安全に量産するための、自己完結型メタコンパイラ＆言語ワークベンチ基盤」** である。PEG 構文解析、Nanopass 最適化、Direct Cogen（第 2 二村射影）、内蔵形式検証カーネル（Axiom）、そしてマルチバックエンド（x86-64 / AArch64 / C99 / Wasm32・JIT・VM）が単一の純粋 S 式コアに統合されている。

```text
+=================================================================================+
|             1. Authoring Plane (Humans & Autonomous AI Agents)                  |
|   - PEG 文法 (~20行) + ステージ多相評価器 (Now/Later) / DSL / LIR 最適化パッチ  |
|   - 統一構造化診断 S 式 (diagnostic ... (counterexample ...) (fix-hint ...))    |
+=================================================================================+
                                       │  [構文解析 / Direct Cogen / 最適化]
                                       ▼
+=================================================================================+
|          2. Meta-Compiler & Verification Core (DSN-33-11..13, 21..25, 42..46)   |
|   - Scheme (R7RS) / C99 多言語フロントエンド ＆ Packrat PEG パーサ合成          |
|   - 4層 Nanopass / Picopass DAG + Direct Cogen (Tower Collapse)                 |
|   - 内蔵 Axiom 証明カーネル (BV/LRAT 分離検証)・参照 VM (<lir-vm>)・Self-SAST    |
|   - 型付き機械語 LIR ＆ 外部ツールチェーン非依存の 3 段階セルフホスティング      |
+=================================================================================+
           │                                 │                               │
           ▼                                 ▼                               ▼
+-----------------------+    +------------------------------+    +-------------------------+
| 3a. Multi-Target ELF  |    | 3b. Synapse & Net Runtime    |    | 3c. Export Factory      |
|   (DSN-33-13 / 31)    |    |     (DSN-37 / DSN-38)        |    |     (DSN-33-14)         |
| - x86-64 / AArch64    |    | - Control vs Data Plane 分離 |    | - .c + .h (Zero-dep)    |
| - Zero-libc ELF64     |    | - Arena / Move / FBIP / Fuel |    | - .so / .dylib (FFI)    |
| - Tiered JIT / CNG/VM |    | - L4 TCP / L7 HTTP / epoll   |    | - Wasm32 / WASI         |
+-----------------------+    +------------------------------+    +-------------------------+
```

### 1.2 4つの技術柱と客観的信頼性エビデンス（Proven Foundation）

Proteus は以下の **4 つの技術的進化の柱** を軸に設計されている（統合ロードマップ詳細: [DSN-33-25](DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md) / 輸出工場詳細: [DSN-33-14](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)）：

1. **「薄いインタプリタ」からの専用コンパイラ・DSL 量産（Direct Cogen × ステージ多相）** [`DSN-33-21` / `DSN-33-22` / `DSN-33-25`]:
   - 宣言的 PEG 文法と `Now`/`Later` ステージ多相評価器から、ディスパッチループや環境探索をコンパイル時に蒸発（Tower Collapse）させ、Zero-Gauche / Zero-libc のスタンドアロン AOT コンパイラを合成する。
2. **形式検証（Axiom）と AI スーパーオプティマイザの閉ループ** [`DSN-33-42` / `DSN-33-45` / `DSN-33-46` / `DSN-33-25`]:
   - 外部の Lean / Z3 に頼らない純粋 Scheme 製の内蔵検証カーネル（非信頼探索と分離された極小 TCB）および参照 VM 差分オラクルにより、等価性・停止性・境界安全性・定数時間性を検算し、反例・`fix-hint` 付き `(diagnostic ...)` S 式で AI の自律パッチ修復を支える。
3. **二層分離ランタイム（Synapse）による柔軟性と確定性リアルタイム性能の両立** [`DSN-37` / `DSN-38` / `DSN-33-25`]:
   - 外側の柔軟な R7RS コントロールプレーンと、内側の GC レス・アフィンデータプレーン（独立バンプアリーナ、線形所有権 Move、Fuel プリエンプション、FBIP インプレース更新）の分離により、高並行ネットワークサーバからベアメタル組込みまで STW-GC 停止ゼロで動作する。
4. **外部エコシステムへの「摩擦ゼロ」輸出（言語の輸出工場）** [`DSN-33-14`]:
   - 既存システム全体の書き換えを強制せず、検証済み DSL・性能ホットパスのみを `(define-export ...)` 経由で依存ゼロ C99（`.c`+`.h`）、共有ライブラリ（`.so`/`.dylib`、Python/Go/Rust FFI 対応）、または Wasm32 として出力する。

> **客観的信頼性エビデンス（Proven Foundation）**:
> 「**R7RS-small 923/923 全モード 100% 合格**（AOT / CNG / Tiered / VM）」「**3 段階セルフホスティングのビット単位完全一致**（`Stage 2 == Stage 3`）」「**C99 フロントエンドによる無改変 Lua 5.4.7 + musl-1.2.5 の完全静的ビルド＆テスト全合格**」は、単なる個別機能の誇示ではなく、上記ワークベンチ・最適化・バックエンド群が実用規模の言語処理を破綻なく完遂できることを裏付ける客観的エビデンスである。

---

## 2. 4層設計体系と責務境界マップ

### 2.1 全体データフローと 4 層構成

Proteus コア設計文書群（`DSN-33-*`）は「仕組み（10/20/30番台）」と「検証・実証（40番台）」を明確に分離した 4 層構造を採り、さらに並行ランタイム（`DSN-37`）およびネットワーク基盤（`DSN-38`）と直交連携する。

```mermaid
flowchart TB
    subgraph L10 ["10番台: コアコンパイラ ＆ 輸出工場層"]
        D11["DSN-33-11<br/>多言語フロントエンド (Scheme/C99) ＆ CTFE"]
        D12["DSN-33-12<br/>4階層パス (Pipeline/Pass/Nanopass/Picopass) ＆ DAG"]
        D13["DSN-33-13<br/>型付き機械語 LIR・x86-64 / AArch64 / C / ELF リンカ"]
        D14["DSN-33-14<br/>外部輸出工場 (FFI / .so / C99-lib / Wasm32)"]
        D11 --> D12 --> D13 --> D14
    end

    subgraph L20 ["20番台: 特殊化・JIT・言語ワークベンチ層"]
        D21["DSN-33-21<br/>ステージ多相部分評価 ＆ 4値 BTA"]
        D22["DSN-33-22<br/>言語ワークベンチ (PEG / Frame / Direct Cogen)"]
        D23["DSN-33-23<br/>内因的メタトレーシング JIT (shift/reset / W^X)"]
        D25["DSN-33-25<br/>検証付き言語ワークベンチ ＆ AI プラットフォーム統合"]
    end

    subgraph L30 ["30番台 ＆ 上位ランタイム層"]
        D31["DSN-33-31<br/>Zero-libc / Bare-Metal Pure Scheme ランタイム"]
        D37["DSN-37 / DSN-38<br/>Synapse 二面並行ランタイム ＆ TCP/HTTP 基盤"]
    end

    subgraph L40 ["40番台: 検証・参照 VM・実証層"]
        D42["DSN-33-42<br/>LIR 形式意味論・参照 VM (&lt;lir-vm&gt;) ＆ 翻訳検証"]
        D41["DSN-33-41<br/>継続的ベンチマーク ＆ 回帰検証基盤"]
        D43["DSN-33-43 (旧24)<br/>実証: Scheme インタプリタ 3方式統合 ＆ 四重オラクル"]
        D44["DSN-33-44 (旧32)<br/>実証: Lua 5.4.7 / musl libc セルフホストビルド"]
        D45["DSN-33-45<br/>内蔵 SAST/DAST・多層オラクル ＆ ハードニング C99"]
        D46["DSN-33-46<br/>内蔵証明検証器 (Axiom・等価性・AI Superopt)"]
        D47["DSN-33-47<br/>実証: Gauche C99 コンパイル ＆ クロスブートストラップ"]
    end

    L20 -->|"Lowering / .rodata"| D13
    D25 -->|"閉ループ統合"| D46
    D25 -->|"プレーン統合"| D37
    D13 -->|"実行基盤"| D31
    D13 <-->|"意味論オラクル / TV"| D42
    L10 --> D44
    L10 --> D47
    L20 --> D43
    D42 --> D43
    L10 -->|"CST/IR/C99監査"| D45
    D42 <-->|"Shadow VM / 4重検証"| D45
    D42 -->|"SSOT意味論"| D46
    D45 <-->|"Proof封緘 / 契約連携"| D46
```

| 層 | 文書番号 | 単一責務（正本） |
| :---: | :---: | :--- |
| **10** | **[DSN-33-11](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)** | Scheme / C99 フロントエンド、Source Span、Binding ID、CTFE、数値塔、`.sbi` キャッシュ |
| **10** | **[DSN-33-12](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)** | 4階層パス、変換 (`pico`)・解析 (`femto`)・検査 (`atto`) の責務分離、融合・2次元 DAG |
| **10** | **[DSN-33-13](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)** | Core/Managed LIR 分離、`define-value-repr`、SysV/AAPCS64 ABI、Braun SSA、x86-64/AArch64/C/ELF バックエンド |
| **10** | **[DSN-33-14](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)** | `(define-export ...)` C ABI、`--target=c-lib` / `shared`、ホスト非干渉 `proteus_ctx_t`、2 段階 Wasm32 輸出 |
| **10** | **[DSN-33-50](DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)** | C99 ↔ Scheme 双方向連携（`(import-c ...)` ヘッダ自動解析、統一 LIR 結合、`proteus_handle_t` GC 安全再入、Wasm32 融合） |
| **20** | **[DSN-33-21](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)** | `<stage-dict>` (`Now`/`Later`)、4値 BTA 束、PSDS、`stage-poly-lower`、`.rodata` 凍結 |
| **20** | **[DSN-33-22](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)** | ゲストオブジェクトモデル、PEG 構文解析、`FrameDescriptor`、Direct Cogen CLI 合成、DWARF 透過性 |
| **20** | **[DSN-33-23](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)** | 限定継続トレース記録、ガード除去・仮想化、W^X メモリ保護、Deopt トランポリン |
| **20** | **[DSN-33-25](DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)** | 検証付き言語ワークベンチ統括（Direct Cogen 実体化・Axiom × AI 閉ループ・Synapse 統合・GTM/チュートリアル） |
| **30** | **[DSN-33-31](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)** | `libc` 完全排除、Linux 生システムコール、スタンドアロン実行バイナリランタイム |
| **40** | **[DSN-33-41](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)** | Proteus AOT / CNG / Tiered JIT / VM 等の継続的性能評価・統計的回帰検知基盤 |
| **40** | **[DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)** | `define-lir-op` 形式意味論、2層 UB モデル、参照 VM (`<lir-vm>`)、パス単位翻訳検証 |
| **40** | **[DSN-33-43](DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)** | Scheme インタプリタ自動生成 3 方式統合（Case-A/B/C）と四重差分オラクル実証 *(旧 DSN-33-24)* |
| **40** | **[DSN-33-44](DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md)** | C99 フロントエンド＋バックエンドによる Lua 5.4.7・musl libc セルフホストビルド実証 *(旧 DSN-33-32)* |
| **40** | **[DSN-33-45](DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md)** | コンパイラ内蔵 SAST（MIR テイント・CST/LIR 監査）・DAST（PEG 反転・4 重オラクル）・Pass 160 ハードニング C99 |
| **40** | **[DSN-33-46](DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md)** | コンパイラ内蔵証明検証器 Axiom（Lean 型契約・記号実行/Cut Point 機能等価性・LRAT TCB・AI Superoptimization） |
| **40** | **[DSN-33-47](DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)** | `proteus-cc` による Gauche 0.9.15 C コードベースコンパイル ＆ クロスブートストラップ実証 |

### 2.2 親文書が統括する横断不変条件（メモリ・GC・セルフホスト・検証・ABI 非干渉）

個別設計書を横断して常に維持されるコア不変条件を以下に定める：

1. **64ビット値表現と値表現プラグイン**:
   - 下位タグ付きポインタ（Tagged Pointer）および NaN-boxing は `define-value-repr`（`DSN-33-13`）とワークベンチ表現（`DSN-33-22`）を通じて統一管理される。
2. **Cheney's 2-Space コピー GC とシャドウスタック／Synapse アリーナ境界**:
   - 汎用ランタイムは Scheme 主導の Cheney 2-Space GC（＋ ライトバリア）を採用し、AOT / Tiered JIT（`DSN-33-23`）はセーフポイントおよびループ境界で GC ルート生存整合性を保証する。Synapse Data Plane（`DSN-37` / `DSN-33-25` §4）は独立バンプアリーナ＋アフィン Move＋Fuel プリエンプションにより STW-GC 停止を排除する。
3. **3段階セルフホスティング不動点（Determinism Fixpoint）と Zero-Gauche 原則**:
   - Stage 1（シードバイナリ生成）→ Stage 2（Stage 1 による自己コンパイル）→ Stage 3（Stage 2 による自己コンパイル）において、`Stage 2` と `Stage 3` の出力（アセンブリ / ELF64）がビット単位で完全一致する（`diff == 0`）。Cogen 導出コンパイラを含む本番ツールチェーンは外部 Scheme 処理系（Gauche 等）への実行時依存を持たない。
4. **形式検証 TCB 分離・機械可読診断 ＆ 外部 ABI 非干渉契約**:
   - Axiom 検証器（`DSN-33-46`）は非信頼探索器から分離された極小 TCB チェッカーで監査され、検証失敗・SAST 違反・アフィン違反は構造化 `(diagnostic ...)` S 式および標準終了コードとして出力される。外部輸出成果物（`DSN-33-14`）は独立 `proteus_ctx_t` アリーナによりホスト言語（Python / Go / Rust / Wasm）の GC・スレッド・シグナルに干渉しない。

---

## 3. ディレクトリ構成（Phase 3 標準）と品質ゲート

### 3.1 Phase 3 リポジトリディレクトリ構成

```text
proteus/
├── Makefile / mk/           # モジュラー Makefile 群 (sources, build, bootstrap, test_*, bench)
├── bootstrap.sh             # 3-Stage セルフホスト不動点検証スクリプト (stage2 == stage3)
├── build/compiler.scm       # $(PASSES) を結合して生成される統合コンパイラソース
├── src/
│   ├── core/                # Nanopass 基盤、SAST、PassManager、構造化診断 (diagnostic.scm)、Verifier
│   ├── frontends/
│   │   ├── scheme/          # R7RS Scheme フロントエンド ＆ 最適化パス群 (Pass 010〜120)
│   │   └── c99/             # C99 フロントエンド層 (Lexer/CPP/Parser/Sema/Lowering)
│   ├── lir/                 # Typed Machine LIR・Braun SSA・最適化・形式意味論
│   ├── backends/            # x86_64 / aarch64 / c / common コード生成・内蔵 Assembler・静的 ELF リンカ
│   ├── vm/                  # バイトコード VM ＆ LIR 参照仮想マシン (lir_interpreter.scm)
│   ├── jit/                 # 内因的メタトレーシング JIT・Tiered CNG 連携
│   ├── runtime/             # Zero-libc ランタイム ＆ Synapse 並行性ランタイム (concurrency/)
│   ├── axiom/               # 内蔵形式検証カーネル (proof_verifier.scm, equiv/, BV/LRAT)
│   ├── workbench/           # Direct Cogen・言語ワークベンチ (cogen.scm, frame.scm 等)
│   ├── peg/                 # Pure Scheme Packrat PEG コンパイラ・ファザー・grammars/
│   └── driver/              # CLI / JIT / CNG / C99 / net_libs ドライバ ＆ entries/
├── lib/
│   ├── core/                # R7RS コア・GC・継続・POSIX・グリーンスレッド実装群
│   ├── scheme/              # R7RS 標準ライブラリ群 (.sld)
│   ├── srfi/                # SRFI ライブラリ群 (.sld)
│   └── proteus/             # Proteus 固有ライブラリ群 (axiom/, synapse/, net/)
├── examples/                # 看板 DSL・TCP/HTTP・FFI 輸出サンプル群
├── tests/                   # ドメイン別テストスイート (axiom/, backend/, c99/, concurrency/, lir/, peg/, r7rs/, workbench/ 等)
├── benchmarks/              # AOT / JIT / C99 (Lua) / Synapse / Network 性能評価・回帰基盤
├── scripts/                 # リンタ (lint_sexpr.py)・トレーサビリティ検査・ドキュメント生成
├── tools/                   # 差分テスト・比較補助ツール
├── docs/                    # REQ / MNG / DSN / spec_* / guide_* / ref_* / issues/
└── site/                    # GitHub Pages 静的サイト
```

### 3.2 必須品質ゲートとテスト基準

すべての変更は、以下の品質ゲートを通過することを完了条件とする（詳細は [DSN-33-41](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)、[DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)、[DSN-33-45](DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md)、[DSN-33-46](DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md)、および [guide_testing.md](../guide_testing.md) を参照）：

1. **静的・トレーサビリティ・相対パスゲート**: `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` および `bash .githooks/pre-commit` がエラー 0 件。
2. **AOT 不変性・高速回帰 ＆ 全テストゲート**: `make check_scheme_no_diff`（Scheme コード生成意図外差分ゼロ）、`make -j4 test_fast`、`make test_r7rs_jit_cng`、`make -j4 jit cng vm`、および対象ドメインスイートが 100% PASS。
3. **セルフホスティング不動点ゲート**: `./bootstrap.sh`（3 段階ブートストラップ `Stage 2 == Stage 3`）のビット単位完全一致。
4. **ドキュメント・台帳整合ゲート**: `docs/` 配下の相対パスリンク切れ 0 件、絶対パス参照 0 件、[MNG-01-document_ledger.md](../processes/MNG-01-document_ledger.md) および [docs/issues/README.md](../issues/README.md) との完全同期。
