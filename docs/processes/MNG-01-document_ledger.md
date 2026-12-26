# [MNG-01] 文書管理・ドキュメント台帳 (Document Management & Ledger) — Proteus

本ドキュメントは、`proteus` プロジェクトにおける全ドキュメントの分類規則、役割分掌（`REQ` / `DSN` / `spec_*` / `guide_*` / `ref_*` / `ISS`）、承認・更新基準、および中央台帳を定義する文書管理規範です。

---

## 1. 文書管理方針 (Document Management Policy)

本プロジェクトにおける文書管理の基本理念は、`.agents/AGENTS.md` に規定された **全 16 大専門エージェントガバナンス（PM 主査）** に基づく「**ドキュメント・スキル・コードの三位一体モデル**」に立脚しています。

### 1.1 2 系統ドキュメント分類・命名規約 (Two-Track Taxonomy)

`Makefile`・ビルドスクリプト・品質ゲートから直接参照される実ファイル名を安定維持しつつ、階層性と責務境界を明確化するため、以下の **2 系統（系統 A / 系統 B）** で管理します。

- **系統 A: 管理番号付き上流・ガバナンス文書 (`MNG-*`, `REQ-*`, `DSN-*`, `ISS`)**
  - ファイル名自体に管理番号を持ち、システム全体の要求・高位設計・統治・課題履歴を管理します。
  - **`MNG-XX` (`docs/processes/`)**: 文書管理台帳、開発・監査プロセス規範。
  - **`REQ-XX` (`docs/requirements/`)**: システム要求事項定義書（`REQ-01`）・主要機能マスター一覧（`REQ-02`）（WHAT / WHY）。
  - **`DSN-XX` (`docs/designs/`)**: サブシステム別高位アーキテクチャ設計仕様書（`DSN-33*`, `DSN-37`, `DSN-38`）（HLD）。
  - **`ISS` (`docs/issues/`)**: Issue 台帳（`README.md`）および番号バケット別クローズアーカイブ（`closed/0001-0499/`, `0500-0999/`, `1000-1499/`）。

- **系統 B: 役割プレフィックス管理の技術・運用文書 (`spec_*`, `guide_*`, `ref_*`, `benchmarks/`)**
  - 台帳専用の便宜連番は振らず、役割プレフィックスと実ファイル名を正として管理します（`Makefile` / `scripts/` / `tests/` からの直接参照安定性を優先）。
  - **`spec_*.md` (`docs/`)**: パイプライン、Nanopass、LIR、継続・GC・バックエンドの形式契約仕様（自動生成文書含む）。
  - **`guide_*.md` ＆ `dev_cheatsheet.md` (`docs/`)**: ブートストラップ、ポータブルビルド、テスト検証等の運用手順書。
  - **`ref_*.md` (`docs/`)**: R7RS 規格準拠表、性能実測リファレンス。
  - **`benchmarks/` (`docs/benchmarks/`, `benchmarks/`)**: 並行性評価、Lua ビルドプロファイル、AOT/JIT/C 比較ハーネスおよび正典ベースライン。

> **`docs/README.md` との役割分担**:
> - **`MNG-01`（本書）**: 文書分類規約、階層優先順位、承認者、更新契機を規定するガバナンス台帳。
> - **[docs/README.md](../README.md)**: 開発者向けの技術リファレンス詳細目次（各仕様の要約・ディレクトリ構造・主要コマンド集）。

#### 文書管理策 (Document Controls)
1. **事前登録・台帳同期**: 新規設計書・仕様書・ガイドの新設および改廃時は、本書（`MNG-01`）と [docs/README.md](../README.md) を同期更新します。
2. **完全相対パス管理**: `.md` 文書間のリンクには厳格に相対パスのみを使用し、環境依存の絶対ファイルシステムパスを混入させません。
3. **品質ゲート連携**: `verify-quality-gates` スキルおよび `.githooks/pre-commit` により、トレーサビリティ、S 式制約、残留記述チェック、相対パス整合性を自動検証します。

---

## 2. ドキュメント台帳 (Document Ledger)

### 2.1 系統 A-1: 管理・目次・課題台帳 (`MNG` / `README` / `ISS`)

| 管理番号 / 識別名 | 相対ファイルパス | 役割・対象領域 | 主な参照者 | 承認者 | 更新タイミング |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **[MNG-01] 文書管理台帳** | [processes/MNG-01-document_ledger.md](MNG-01-document_ledger.md) | 全ドキュメントの 2 系統分類規約、階層分掌、承認・更新契機を規定する中央台帳。 | PM, SA, AUD, 全 16 エージェント | PM | 文書の新設・改廃・分掌変更時 |
| **開発者技術ガイド目次 (`docs/README.md`)** | [README.md](../README.md) | `spec_*` / `guide_*` / `ref_*` 等の詳細目次・ディレクトリマップ・主要コマンド案内。 | 全開発者, PLC, SWD, EDU | SA, EDU | 主要仕様・ディレクトリ変更時 |
| **Issue 台帳 (`docs/issues/README.md`)** | [issues/README.md](../issues/README.md) | 進行中・完了済み全 Issue の中央追跡台帳（番号バケット別アーカイブ連携）。 | PM, SM, QA, 全 16 エージェント | PM | Issue 起票・進行・クローズ時 |
| **OSS コミュニティ文書 (`LICENSE` / `CONTRIBUTING.md` / `SECURITY.md`)** | [LICENSE](../../LICENSE) / [CONTRIBUTING.md](../../CONTRIBUTING.md) / [SECURITY.md](../../SECURITY.md) | MIT ライセンス、外部コントリビュータ開発ガイド、脆弱性報告および `bin/proteus-boot` 透明性方針。 | 全開発者, 外部利用者, SEC, PM | PM, SEC | ライセンス・貢献手順・セキュリティ方針改訂時 |

### 2.2 系統 A-2: 要求仕様書 (`docs/requirements/REQ-*`)

| 管理番号 / ドキュメント名 | 相対ファイルパス | 目的・概要 (WHAT / WHY) | 主な参照者 | 承認者 | 更新タイミング |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **[REQ-01] システム要求事項定義書** | [requirements/REQ-01-system_requirements.md](../requirements/REQ-01-system_requirements.md) | 戦略目的（WHY）、機能要求（`REQ-FR-01`〜`08`）、非機能要求（`REQ-NFR-01`〜`06`）、および RTM。 | STR, PM, SA, AUD, 全 16 エージェント | STR, PM | 主要目標・要求・品質ゲート基準改訂時 |
| **[REQ-02] 主要機能一覧** | [requirements/REQ-02-feature_list.md](../requirements/REQ-02-feature_list.md) | 10 大機能領域（`F-01`〜`F-10`）と要求・設計仕様・Phase 3 実装ディレクトリの対応マップ。 | PM, SA, PLC, SWD, 全エージェント | PM, SA | 主要機能・サブシステム追加・再編時 |

### 2.3 系統 A-3: アーキテクチャ設計仕様書 (`docs/designs/DSN-*`)

| 管理番号 / ドキュメント名 | 相対ファイルパス | 対象アーキテクチャ (HLD HOW) | 主な参照者 | 承認者 | 更新タイミング |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **[DSN-33]** Proteus ネイティブ AOT コンパイラ包括設計仕様書 | [designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md](../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md) | 多段 Nanopass・LIR・ELF 直接生成コンパイラの総則および全体地図。 | PLC, SA, SWD, 全エージェント | PLC, SA | コンパイラ全体設計・階層構造改訂時 |
| **[DSN-33-11]** 多言語フロントエンド（C99/Scheme）・CTFE 設計書 | [designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) | C99/Scheme フロントエンド、Source Span、Binding ID、CTFE、数値塔、PCH (`.sbi`)。 | PLC, SA, IR, SWD | PLC, SA | フロントエンド・C99 構文/意味解析改訂時 |
| **[DSN-33-12]** 4層パス階層 & 二次元 DAG 最適化設計書 | [designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) | Pipeline/Pass/Nanopass/Picopass 4層階層、単一走査融合、二次元 DAG 最適化。 | PLC, SA, SWD, QA | PLC, SA | パス・DAG 最適化基盤改訂時 |
| **[DSN-33-13]** 型付き機械語 LIR・2層 Dialect・ABI & バックエンド | [designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) | Core/Managed LIR 分離、値表現プラグイン、ABI、Braun SSA、x86-64/AArch64/C 出力。 | PLC, SA, SWD, EMB | PLC, SA | LIR・ABI・各バックエンド改訂時 |
| **[DSN-33-14]** 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場 | [designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) | `(define-export ...)` C ABI、`--target=c-lib` / `--target=shared`（`.c`+`.h`/`.so`）、ホスト非干渉 `proteus_ctx_t`、Python/Go/Rust FFI および 2 段階 Wasm32 輸出設計。 | SA, PLC, SWD, EMB, SEC, APS | SA, PLC | C ABI 輸出・共有ライブラリ・Wasm バックエンド改訂時 |
| **[DSN-33-21]** ステージ多相メタコンパイラ & 二村射影設計書 | [designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) | ステージ多相評価器、4値 BTA 束推論、Direct Cogen、ELF `.rodata` グラフ出力。 | PLC, SA, APS, SWD | PLC, SA | 二村射影・メタコンパイラ改訂時 |
| **[DSN-33-22]** 言語ワークベンチ・PEG・Direct Cogen 設計書 | [designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) | ゲスト言語モデル、Pure Scheme Packrat PEG、`bin/proteus-cogen`、Dual Span DWARF。 | APS, PLC, IR, SA | APS, SA | 言語ワークベンチ・PEG・DSL 生成改訂時 |
| **[DSN-33-23]** 内因的メタトレーシング JIT アーキテクチャ設計書 | [designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md) | ホットループ検知・トレース記録・PE/Virtuals 最適化・OSR・Tiered CNG 連携 JIT。 | PLC, SA, SWD, STR | PLC, SA | JIT・Tiered CNG エンジン改訂時 |
| **[DSN-33-25]** 検証付きメタコンパイラ＆言語ワークベンチ統合設計書 | [designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md) | PEG・Direct Cogen 実体化、Axiom × AI 自律修復閉ループ、Synapse 二層分離の本流統合、および 30 分 DSL チュートリアル／GTM ポジショニング統合設計。 | PM, SA, PLC, APS, AUD, STR, DES, EDU | PM, SA, PLC | 言語ワークベンチ・Axiom AI 連携・Synapse 統合・GTM 方針改訂時 |
| **[DSN-33-31]** Zero-libc / Freestanding ベアメタルランタイム | [designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) | libc 完全排除・Linux/POSIX 直接 syscall・静的単一バイナリ自立実行・低フットプリント GC。 | EMB, SA, SWD | EMB, SA | フリースタンディング・ベアメタル仕様改訂時 |
| **[DSN-33-41]** AOT/JIT 継続的性能評価・ベンチマーク基盤 | [designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md) | 実行系性能測定、Mytkowicz バイアス排除、`perf stat` 計測、CI 回帰検知パイプライン。 | STR, QA, DBA, SM | STR, QA | ベンチマーク基盤・回帰ゲート改訂時 |
| **[DSN-33-42]** LIR 実行可能形式意味論・参照 VM & 翻訳検証 | [designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) | `define-lir-op` 形式意味論、参照 VM (`lir_interpreter.scm`)、パス単位翻訳検証。 | AUD, PLC, QA, SA | AUD, PLC | LIR 意味論・参照 VM・翻訳検証改訂時 |
| **[DSN-33-43]** 3方式統合・二村射影 Scheme インタプリタ自動生成 | [designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md) | `proteus-vm`・`proteus-cng`・オフライン PE/Direct Cogen 統合と四重差分オラクル。 | PLC, APS, AUD, QA | PLC, SA | インタプリタ合成・3方式統合改訂時 |
| **[DSN-33-44]** Lua (C 言語実装) コンパイル & musl セルフホスト | [designs/DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md](../designs/DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md) | `bin/proteus-cc` による無改変 Lua 5.4.7 コンパイル、musl libc 自前ビルド、DDC 決定性。 | PLC, SWD, EMB, STR | PLC, SA | Lua/musl ビルド・DDC 検証改訂時 |
| **[DSN-33-45]** 内蔵 Self-SAST / DAST & 堅牢化 C99 コンパイル | [designs/DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md](../designs/DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md) | コンパイラ内蔵静的/動的検査、CWE 防御、境界チェック、ハードニング C99 出力。 | SEC, AUD, PLC, SWD | SEC, SA | SAST/DAST・セキュリティハードニング改訂時 |
| **[DSN-33-46]** 内蔵証明検証器 (Axiom) & 関係等価性検証 | [designs/DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md](../designs/DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md) | Axiom TCB カーネル、BV ソルバ / LRAT チェッカー分離、分離論理・等価性証明検証。 | AUD, SEC, PLC, QA | AUD, SA | Axiom 証明器・TCB 監査仕様改訂時 |
| **[DSN-33-47]** Gauche C コードベースコンパイル & クロスブートストラップ | [designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) | `proteus-cc` による Gauche 0.9.15 C コードベースコンパイル検証およびクロスブートストラップ。 | PLC, SWD, SM, STR | PLC, SA | Gauche C99 コンパイル統合改訂時 |
| **[DSN-33-48]** Zero-libc ELF 向け `seccomp-bpf` 自動サンドボックス設計書 | [designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md](../designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md) | 閉世界静的 syscall 集計、`_start` 直後 cBPF 注入、`AUDIT_ARCH` 検証、Fail-Closed 規約、`audit --sandbox` CLI 仕様、Phase 2 W^X 拡張。 | SEC, EMB, AUD, PLC, SA | SEC, SA | サンドボックス・syscall 監査設計改訂時 |
| **[DSN-33-49]** CPython 3.12 (C11) コンパイル & 段階的 C11 拡張 | [designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md](../designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md) | CPython 3.12.12 コア 155 C TU の Phase P0 実測ベースラインと `-std=c11`/`gnu11` 段階拡張ロードマップ（P1〜P4）。 | PLC, SWD, SM, STR, QA | PLC, SA | C11 フロントエンド・CPython 互換改訂時 |
| **[DSN-33-50]** C99 ↔ Scheme シームレス双方向連携アーキテクチャ | [designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md) | `(import-c ...)` ヘッダ自動解析、統一 `%lir-program`（Native / Wasm32 単一モジュール）、`proteus_rt_init`/`proteus_handle_t` 共有ランタイム、`exit-frame` GC 安全再入、例外/継続バリア、Phase F0〜F4 ロードマップ。 | SA, PLC, SWD, SEC, EMB, PM | SA, PLC | C99/Scheme FFI・統一 LIR 連携改訂時 |
| **[DSN-37]** Synapse 二面並行処理ランタイム & AOT パイプライン | [designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md) | R7RS 制御面とアフィン計算面の二面分離、M:N ワークスティーリング、`io_uring`/`kqueue` OSAL。 | NET, PLC, SWD, EMB | NET, SA | Synapse 並行ランタイム改訂時 |
| **[DSN-38]** TCP / HTTP サーバ ＆ Zero-libc ネットワーク基盤アーキテクチャ | [designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) | インタプリタ群 ＆ AOT コンパイラ共通（Single-Source Dual Execution）の L4 TCP / L7 HTTP 分離アーキテクチャ、3 段階ロードマップ（R7RS/SRFI → `epoll`/M:1 ファイバ/TCP・HTTP 層 → 実 `io_uring`/M:N GC・TLS/FFI）、および `examples/tcp/`・`examples/http/` 設計。 | NET, PLC, SWD, SEC, EMB | NET, SA, PM | ネットワーク・SRFI 106/170・TCP/HTTP 基盤改訂時 |

### 2.4 系統 B-1: 技術仕様・運用ガイド・規格リファレンス (`docs/*.md`)

| ファイル名 / 文書タイトル | 相対ファイルパス | 役割分類 | 生成方式 | 主な参照者 | 承認者 | 更新タイミング |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`spec_pipeline.md`** (パイプライン・Nanopass 詳細仕様) | [spec_pipeline.md](../spec_pipeline.md) | SPEC (形式仕様) | 手動管理 | PLC, SWD, SA | PLC | コンパイラパス順序・不変条件変更時 |
| **`spec_nanopass.md`** (Nanopass 言語仕様) | [spec_nanopass.md](../spec_nanopass.md) | SPEC (自動生成) | `make docs_nanopass` | PLC, SWD, QA | PLC | 中間言語定義変更時（自動再生成） |
| **`spec_lir.md`** (LIR 正典仕様) | [spec_lir.md](../spec_lir.md) | SPEC (一部自動生成) | `make generate_spec_lir` | PLC, SWD, AUD | PLC, AUD | LIR 命令セット・意味論変更時 |
| **`spec_continuations_and_unwind.md`** (`call/cc` & `dynamic-wind`) | [spec_continuations_and_unwind.md](../spec_continuations_and_unwind.md) | SPEC (ランタイム仕様) | 手動管理 | PLC, SWD, QA | PLC | 継続・コルーチンランタイム変更時 |
| **`spec_gc_and_memory.md`** (GC & メモリモデル仕様) | [spec_gc_and_memory.md](../spec_gc_and_memory.md) | SPEC (メモリ契約) | 手動管理 | SWD, EMB, PLC | SWD, EMB | タグ規約・GC アルゴリズム変更時 |
| **`spec_backend.md`** (バックエンド & コード生成仕様) | [spec_backend.md](../spec_backend.md) | SPEC (ABI・コード生成) | 手動管理 | SWD, EMB, PLC | SWD, PLC | ターゲットコード生成・ABI 変更時 |
| **`spec_diagnostic_protocol.md`** (構造化診断プロトコル v1.0 仕様) | [spec_diagnostic_protocol.md](../spec_diagnostic_protocol.md) | SPEC (診断プロトコル) | 手動管理 | AUD, SEC, APS, AI エージェント | AUD, SA | `(diagnostic ...)` スキーマ・`fix-hint`・`counterexample` 改訂時 |
| **`dev_cheatsheet.md`** (AI・開発者クイックリファレンス) | [dev_cheatsheet.md](../dev_cheatsheet.md) | GUIDE (開発チートシート) | 手動管理 | 全 16 エージェント, 開発者 | SM, EDU | ビルド/診断コマンド・制約変更時 |
| **`guide_dsl_workbench.md`** (言語ワークベンチ・DSL 構築ガイド) | [guide_dsl_workbench.md](../guide_dsl_workbench.md) | GUIDE (DSL チュートリアル & CLI) | 手動管理 | 外部利用者, APS, EDU, PLC | APS, EDU | `examples/dsl/`・統一 CLI・ワークベンチ手順改訂時 |
| **`AI_AGENT_GUIDE.md`** (AI エージェント開発ガイド) | [AI_AGENT_GUIDE.md](../AI_AGENT_GUIDE.md) | GUIDE (AI 修復プロトコル) | 手動管理 | 外部利用者, AI エージェント, AUD, SEC | AUD, APS | S 式診断スキーマ・終了コード規約・`--verify-oracle` 改訂時 |
| **`guide_bootstrap.md`** (3段階ブートストラップ手順) | [guide_bootstrap.md](../guide_bootstrap.md) | GUIDE (自己ホスト検証) | 手動管理 | SM, PLC, AUD | SM, PLC | ブートストラップ経路・固定点手順改訂時 |
| **`guide_portable_build.md`** (クロスプラットフォームビルド手順) | [guide_portable_build.md](../guide_portable_build.md) | GUIDE (Portable C) | 手動管理 | SWD, SM, EMB | SM, SWD | C99 バックエンド・対象環境拡張時 |
| **`guide_testing.md`** (テスト・差分検証ガイド) | [guide_testing.md](../guide_testing.md) | GUIDE (テスト運用) | 手動管理 | QA, SWD, SM | QA | テストスイート追加・実行手順改訂時 |
| **`ref_r7rs_compliance.md`** (R7RS 準拠状況リファレンス) | [ref_r7rs_compliance.md](../ref_r7rs_compliance.md) | REF (規格トレーサビリティ) | 手動 + `test_r7rs_traceability` 監査 | AUD, PLC, EDU, QA | AUD, PLC | R7RS/SRFI 機能追加・準拠率更新時 |
| **`ref_benchmarks.md`** (性能実測ベンチマークリファレンス) | [ref_benchmarks.md](../ref_benchmarks.md) | REF (性能サマリー) | 手動管理 | STR, DBA, PLC | STR | 主要性能マイルストーン更新時 |

### 2.5 系統 B-2: ベンチマーク評価・運用文書 (`docs/benchmarks/`, `benchmarks/`)

| ファイル名 / 文書タイトル | 相対ファイルパス | 役割分類 | 連動データ / スクリプト | 主な参照者 | 承認者 | 更新タイミング |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`concurrency_evaluation.md`** (Synapse 並行性評価) | [benchmarks/concurrency_evaluation.md](../benchmarks/concurrency_evaluation.md) | BENCH (並行性能レポート) | `baseline_comparisons/`, `baseline_concurrency.json` | NET, STR, QA | NET, STR | 並行ランタイム最適化・再計測時 |
| **`lua_547_build_phase_profile.md`** (Lua 5.4.7 ビルドプロファイル) | [benchmarks/lua_547_build_phase_profile.md](../benchmarks/lua_547_build_phase_profile.md) | BENCH (ビルド時間分析) | `lua_547_build_phase_profile.json`, `profile_lua_build.scm` | STR, PLC, DBA | STR | C99 ドライバ性能プロファイル更新時 |
| **`benchmarks/README.md`** (ベンチマーク・回帰検証手順) | [../../benchmarks/README.md](../../benchmarks/README.md) | BENCH (運用手引) | `benchmark_c_vs_x86.scm`, `verify_regression.scm` | STR, QA, SM | STR, QA | ベンチマークスクリプト・統計検証改訂時 |
| **`benchmarks/BASELINE.md`** (正典性能ベースライン) | [../../benchmarks/BASELINE.md](../../benchmarks/BASELINE.md) | BENCH (公式基準記録) | `benchmarks/baselines/canonical_baseline.json` | STR, QA, DBA | STR | ベースライン再確立（`make bench_baseline`）時 |
| **`benchmarks/VERIFIED_MANIFEST.md`** (再現可能検証マニフェスト) | [../../benchmarks/VERIFIED_MANIFEST.md](../../benchmarks/VERIFIED_MANIFEST.md) | BENCH (公開主張・ハッシュ照合) | `scripts/verify_public_claims.py` | AUD, SEC, STR, 外部利用者 | AUD, STR | シード更新・公開ベンチマーク同期時 |

---

## 3. ドキュメント階層分掌とトレーサビリティ規約 (Demarcation & Traceability)

```mermaid
flowchart LR
    subgraph TrackA_REQ ["系統 A: REQ 層 (WHAT / WHY)"]
        R1["REQ-01 (要求事項 & RTM)<br/>REQ-02 (F-01〜F-10 機能一覧)"]
    end

    subgraph TrackA_DSN ["系統 A: DSN 層 (High-Level HOW)"]
        D1["DSN-33 (包括総則) / DSN-37 / DSN-38"]
        D2["DSN-33-11〜48 (サブシステム設計)"]
    end

    subgraph TrackB ["系統 B: 技術仕様・運用・基準 (docs/*.md, benchmarks/)"]
        S1["spec_*.md (形式契約・自動生成仕様)"]
        S2["guide_*.md / ref_*.md / benchmarks/"]
        R0["docs/README.md (開発者向け詳細目次)"]
    end

    subgraph TrackA_EXEC ["系統 A: ISS / 実装 / 検証"]
        I1["docs/issues/README.md & closed/"]
        I2["src/, lib/, tests/ & 品質ゲート"]
    end

    TrackA_REQ -->|"要求追跡 (RTM)"| TrackA_DSN
    TrackA_DSN -->|"具体化・契約化"| S1
    TrackA_DSN -->|"運用・基準参照"| S2
    TrackA_DSN -->|"課題分解"| TrackA_EXEC
    S1 -->|"不変条件テスト"| TrackA_EXEC
```

### 3.1 各系統の責務境界
1. **系統 A（番号管理）**:
   - `REQ-01` / `REQ-02`: 達成すべき目的・機能/非機能要求と RTM（WHAT / WHY）。コード詳細は書かない。
   - `DSN-33*` / `DSN-37` / `DSN-38`: サブシステム分割・データフロー・アルゴリズム選定（High-Level HOW）。
   - `docs/issues/`: `.agents/AGENTS.md` §3 に基づく全変更の追跡記録と `closed/` バケットアーカイブ。
2. **系統 B（役割プレフィックス管理）**:
   - `docs/spec_*.md`: コード・テストが直接検証する形式契約（`spec_nanopass.md`, `spec_lir.md` はジェネレータ出力を正とする）。
   - `docs/guide_*.md` / `dev_cheatsheet.md` / `ref_*.md` / `benchmarks/`: 手順書・規格トレーサビリティ・統計回帰ベースライン。詳細な開発者向け導線は [docs/README.md](../README.md) に集約する。

### 3.2 優先順位と整合性維持ルール (Precedence & Consistency)
- **設計上の優先順位**: `REQ-*`（上位要求） > `DSN-*`（アーキテクチャ設計） > `spec_*.md`（形式契約） > `guide_*.md`（運用手順）。ただし自動検証ゲート（`test_r7rs_traceability`, `./bootstrap.sh`, `make test_*`）と矛盾する場合は、速やかにドキュメントとコードの不整合を Issue 化して是正します。
- **相互参照チェック**: 本台帳および `docs/` 配下でのリンク切れ・絶対パス混入は禁止します。
