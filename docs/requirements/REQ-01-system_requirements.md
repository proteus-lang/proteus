# [REQ-01] システム要求事項定義書 (System Requirements Specification - WHAT / WHY) — Proteus

- **文書番号**: `REQ-01`
- **文書ステータス**: `APPROVED`
- **主査**: IT Strategist (STR) / Project Manager (PM)
- **参画**: 全 16 大専門エージェント (`.agents/AGENTS.md`)
- **関連文書**: [MNG-01 文書管理台帳](../processes/MNG-01-document_ledger.md) / [REQ-02 主要機能一覧](REQ-02-feature_list.md) / [DSN-33 包括設計仕様書](../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md) / [DSN-33-14 外部輸出工場設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) / [DSN-33-25 検証付きワークベンチ統合設計書](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md) / [DSN-37 Synapse 並行設計書](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md) / [DSN-38 ネットワーク基盤設計書](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)

本ドキュメントは、`proteus` プロジェクトにおける **事業・技術目的（WHY）** および **達成すべき機能・非機能要求事項（WHAT）** を規定します。具体的な実装方式・パス構造・データ形式・アルゴリズム（HOW）は、`DSN-33*`・`DSN-37` および `spec_*.md` に分離・委譲します。

---

## 1. 背景と戦略目的 (Background & Strategic Objectives — WHY)

### 1.1 背景 (Background)
1. **言語・DSL 量産時代の安全性欠如**: 人間や AI エージェントが専用言語やコード最適化を短時間で生成できる時代において、構文定義・最適化・正しさの証明を外部ツール（LLVM / Z3 / Lean）へ分断せず一体で保証できる自己完結型の共通母艦が求められています。
2. **外部依存・ブラックボックス性の排除**: ホスト処理系や外部アセンブラ／リンカへの不透明な依存を排し、コンパイラ自身の自己ホスト性（Self-Hosting）、ビルド決定性（DDC）、および主張メトリクスの第三者再現性を数学的・実験的に実証可能にする必要があります。
3. **確定性リアルタイム性能と既存環境への摩擦ゼロ導入**: 高スループット並行処理（Synapse 二層分離）で STW-GC 停止ゼロを両立しつつ、既存システム全体の書き換えを強いずに検証済み DSL や高速コアだけを `.so` / Zero-dep C99 / Wasm32 として即座に組み込める輸出経路が必要です。

### 1.2 戦略目的 (Strategic Objectives)
1. **検証付きメタコンパイラ＆言語ワークベンチ基盤の確立**: PEG パーサ、Nanopass 最適化、Direct Cogen（第 2 二村射影）、内蔵 Axiom 形式検証カーネル、およびマルチバックエンド（x86-64 / AArch64 / C99 / Wasm32・JIT・VM）を単一の純粋 S 式コアに統合し、人間と AI エージェントが数学的正しさの保証付きで DSL・最適化を安全に量産できる基盤を確立する。
2. **自己完結型 3 段階ブートストラップと客観的信頼性エビデンスの維持**: 外部依存ゼロの 3 段階セルフホスト完全一致（Stage 2 == Stage 3）、R7RS-small 100% 準拠、無改変 Lua 5.4.7 + musl 完全静的ビルドを、ワークベンチとバックエンドの堅牢性を証明する客観的実績として維持・継続検証する。
3. **二層分離リアルタイム性能と外部エコシステムへの摩擦ゼロ輸出**: Synapse Data Plane による STW-GC ゼロ並行・組込み実行と、Python / Go / Rust / Wasm へ即座に組み込める C ABI / Wasm 輸出工場を両立する。

---

## 2. 機能要求事項 (Functional Requirements — WHAT)

### REQ-FR-01: R7RS-small 完全準拠 ＆ R7RS-large / SRFI 互換性要求
- **要求**: システムは R7RS-small 仕様（構文、衛生的マクロ、`syntax-rules`/`define-macro`、`call/cc`、`dynamic-wind`、例外・パラメータ、多値、数値塔・IEEE 754、ポート／バイトベクタ）に 100% 準拠し、主要な R7RS-large および SRFI ライブラリ群を提供しなければならない。さらに AOT・CNG・JIT・VM の全実行モードで一貫した意味論を保たなければならない。
- **目的**: 言語仕様と実行エンジン間の乖離をなくし、高い移植性と標準準拠性を保証するため。

### REQ-FR-02: C99 フロントエンドおよび実世界 C コードベースコンパイル要求
- **要求**: システムは ISO/IEC 9899:1999 (C99) 準拠の字句解析・プリプロセッサ・構文解析（`typedef` 曖昧性解消・GNU 拡張一部含む）・意味解析および `.sbi` プリコンパイル済みヘッダを備え、無改変 Lua 5.4.7、musl-1.2.5、Gauche 等の大規模 C コードベースを `proteus-cc` 経由でコンパイル・リンクできなければならない。
- **目的**: 実在する汎用 C ソフトウェアを直接コンパイル対象とし、フロントエンドとバックエンドの実用堅牢性を証明するため。

### REQ-FR-03: マルチターゲットコード生成・内蔵ツール ＆ 外部輸出工場要求
- **要求**: システムは共通の型付き機械語 LIR（Core/Managed 2 層分離）から x86-64 ネイティブ ELF（Freestanding）、AArch64、および Portable C99 へ出力でき、内蔵アセンブラおよび静的 ELF リンカを提供しなければならない。さらに `(define-export ...)` 宣言に基づき、ホスト言語の GC・スレッドに干渉しない独立アリーナ付きの依存ゼロ C99 ライブラリ（`.c`+`.h`）・共有ライブラリ（`.so`/`.dylib`）・WebAssembly（`wasm32`）を輸出できなければならない。
- **目的**: ベアメタルのゼロ依存実行と、Python / Go / Rust / ブラウザ／エッジ既存システムへの摩擦ゼロ組み込みを両立するため。

### REQ-FR-04: 多階層実行エンジン ＆ 永続化キャッシュ要求
- **要求**: システムはバッチ AOT コンパイラに加え、インメモリ Compile-and-Go エンジン（`proteus-cng`）、Tiered / Meta-Tracing JIT エンジン（`proteus`）、およびバイトコード VM（`proteus-vm`）を提供しなければならない。さらに `.ubc` バイトコードキャッシュおよび `.ucng` リロケータブルスラブキャッシュによる高速再起動をサポートしなければならない。
- **目的**: コールドスタートの即時応答から長時間ループの最速ネイティブ実行まで、実行ワークロードに応じた最適レイテンシを実現するため。

### REQ-FR-05: ステージ多相メタコンパイラ・二村射影・言語ワークベンチ要求
- **要求**: システムは束縛時解析（BTA）・ステージ多相評価器（`(proteus workbench)`）・Direct Cogen（第 2 二村射影、`proteus-cogen`）を備え、任意のゲスト言語評価器および CPython PEG (PEP 617) 準拠 Packrat PEG 文法から Gauche 等への外部依存ゼロでスタンドアロンネイティブコンパイラ CLI および Dual Span 診断・DWARF デバッグ情報を自動合成できなければならない。また新規利用者が最短手順で検証付き小言語を構築できるオンボーディング導線を提供しなければならない。
- **目的**: 新規 DSL や言語フロントエンドの構築コストを最小化し、薄いインタプリタ記述のみからゼロコストコンパイラを自動導出するため。

### REQ-FR-06: Synapse 二面分離並行処理ランタイム ＆ ネットワーク基盤要求
- **要求**: システムは R7RS 制御面とアフィン純粋計算面を分離する二面並行処理モデルに基づき、M:N ワークスティーリングスケジューラ、タスク間メッセージパッシング・チャネル・リンク／モニタ、リダクション強制プリエンプション、`io_uring` / `kqueue` / `epoll` OSAL 非同期 I/O、および再利用ベース省メモリ（FBIP）をメインコンパイラ経路および標準ネットワークライブラリ（`(proteus net tcp)` / `(proteus net http)`）と統合して提供しなければならない。
- **目的**: STW-GC の停止時間をゼロ／極小化しつつ、高並行ネットワークサーバおよび組込みリアルタイムワークロードを低遅延・高スループットで実行するため。

### REQ-FR-07: 内蔵 Self-SAST / DAST ＆ Axiom 形式証明・AI 自律修復閉ループ要求
- **要求**: システムはコンパイラ内部に SAST/DAST 静的・動的セキュリティ検査（境界チェック・未定義動作検知・ハードニング C99 出力）および Axiom 形式検証カーネル（非信頼探索器と分離された極小 TCB 証明チェッカー、LIR 参照 VM 駆動翻訳検証・等価性検証、および Cogen 導出コンパイラに対する `--verify-oracle` 自動差動検証）を備えなければならない。さらに失敗時は反例・`fix-hint` を含む構造化 `(diagnostic ...)` S 式および標準終了コードを出力し、AI エージェントとの自律修復閉ループを構成できなければならない。
- **目的**: 最適化パス・導出 DSL・生成バイナリの正当性と安全性を外部ツール任せにせずコンパイラ自身で監査し、人間と AI の双方による安全な反復修復を可能にするため。

### REQ-FR-08: 統一 CLI UX・規格トレーサブル診断 ＆ 第三者再現可能検証要求
- **要求**: 全インタプリタ／コンパイラ CLI は統一 `proteus` サブコマンド入口および既存互換共通オプション体系（`-e` / `-l` / `-I` / `-A` / `-F` / `--mode` / `-p` / `--stats`）に従い、既定では純粋なデータ・結果を汚染しないサイレント出力（診断ログや統計は stderr 分離）を維持しなければならない。フロントエンドエラー診断には `[R7RS §...]` タグおよび類似シンボル推薦を含め、外部利用者・エージェント向け開発ガイドおよび公開ベンチマーク・成果物ハッシュの再現検証マニフェストを提供しなければならない。
- **目的**: シェル／エージェント連携の安全性・再現性を高め、第三者が公開された主張・性能指標を確実に再検証できるようにするため。

---

## 3. 非機能要求事項 (Non-Functional Requirements — WHAT)

### REQ-NFR-01: 3 段階セルフホスティング固定点 ＆ Zero-libc 自立性要求
- **要求**: コンパイラ本体は Proteus 自己ホスティング Scheme サブセットのみで記述され、3 段階ブートストラップにおいて Stage 2 と Stage 3 の生成アセンブリおよびバイナリがビット単位で完全一致（SHA-256 同一）しなければならない。生成バイナリは libc 非依存で Linux システムコールにより単体動作できなければならない。
- **目標**: 予期せぬホスト依存（Zero Gauche 違反）0 件、モジュラー／モノリシック不動点差分 0 バイト。

### REQ-NFR-02: 決定論的ビルド ＆ DDC 再現性要求
- **要求**: 異なるホスト Scheme 実装（`gosh` vs `proteus-cc`）および異なる C コンパイラ系統（`gcc` vs `clang`）、または単一／並列ビルド間で、同一ソース・フラグに対してビット同一の成果物（`.sbi`, `.o`, ELF64 バイナリ）を生成できなければならない。
- **目的**: トラストチェーン検証（Diverse Double-Compiling）および完全再現性ビルドを担保するため。

### REQ-NFR-03: 実行性能 ＆ 統計的回帰防止要求
- **要求**: 主要マイクロベンチマークおよび Lua 5.4.7 ビルド・Synapse 並行ベンチマークにおいて、正典ベースライン比の性能劣化・バイナリ肥大化を CI で自動検出しなければならない。統計的回帰判定には外部ライブラリ不要の Welch's t-test（片側上側検定）および閾値ゲートを用い、測定ノイズと真の性能回帰を判別できなければならない。
- **目標**: Synapse マイクロタスクスループット 1,000,000 tasks/sec 以上、正典ベースライン比回帰 0 件。

### REQ-NFR-04: セキュリティ・リソース境界防御要求
- **要求**: 実行時 JIT メモリは適切な W^X 権限遷移を守り、VM/CNG ローダやベンチマーク検証ツールはパストラバーサル（CWE-22）、ゼロ除算（CWE-369）、過大入力／無限ループ（CWE-400）に対する境界ガードを備え、異常入力に対してフェイルクローズで拒否しなければならない。
- **目的**: コンパイラ・ランタイムおよび検証基盤自体の脆弱性混入を防止するため。

### REQ-NFR-05: 保守性・Phase 3 モジュラー構造 ＆ ガバナンス要求
- **要求**: コード・ライブラリ・テスト・ビルド定義は Phase 3 階層規約（`src/`, `lib/`, `tests/`, `mk/`, `benchmarks/`, `docs/`）に従い、コンパイラ中間生成物はすべて `build/` に隔離されなければならない。すべての変更は 16 大専門エージェントガバナンスおよび Issue 駆動開発（起票 → 精緻化 → 実装＆品質ゲート → バケットアーカイブクローズ）に従い、`.md` 内リンクは完全相対パスのみとしなければならない。
- **目標**: リンク切れ 0 件、S 式リントおよび R7RS トレーサビリティ監査 100% PASS。

### REQ-NFR-06: テスト網羅性 ＆ 検証アジリティ要求
- **要求**: コンパイラ変更が Scheme コード生成へ意図しない差分を与えないこと（`check_scheme_no_diff`）を短時間で検証でき、並列シャード実行と参照処理系（Chez / Chibi / Gauche）との差分テストを継続実行できなければならない。
- **目的**: 高速な開発イテレーションと高い回帰耐性を両立するため。

---

## 4. 要求事項 ↔ 設計・検証トレーサビリティマトリクス (RTM)

| 要求 ID | 要約 | 対応機能 (`REQ-02`) | 対応設計仕様 (`DSN-*`) | 詳細仕様・基準 (`spec_*` / `ref_*`) | 主な検証ゲート |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **REQ-FR-01** | R7RS-small/large 準拠 | F-01, F-05 | [DSN-33](../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md), [DSN-33-11](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) | [ref_r7rs_compliance.md](../ref_r7rs_compliance.md), [spec_continuations_and_unwind.md](../spec_continuations_and_unwind.md) | `make test_r7rs_traceability`, `make test_r7rs_aot`, `make test_r7rs_jit_cng` |
| **REQ-FR-02** | C99 フロントエンド・実コードコンパイル | F-02 | [DSN-33-11](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md), [DSN-33-44](../designs/DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md), [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) | [ref_benchmarks.md](../ref_benchmarks.md) | `make test_proteus_cc_native`, `make test_lua_e2e`, `make compile_musl` |
| **REQ-FR-03** | マルチターゲット生成・内蔵ツール・外部輸出工場 | F-03 | [DSN-33-13](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md), [DSN-33-14](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md), [DSN-33-31](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) | [spec_lir.md](../spec_lir.md), [spec_backend.md](../spec_backend.md) | `make test_lir`, `make test_backend`, `make test_builtin_as test_builtin_ld` |
| **REQ-FR-04** | 多階層実行系 ＆ キャッシュ | F-05 | [DSN-33-23](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md), [DSN-33-43](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md) | [spec_gc_and_memory.md](../spec_gc_and_memory.md) | `make -j4 jit cng vm`, `make test_r7rs_jit_cng` |
| **REQ-FR-05** | 二村射影・ワークベンチ・PEG | F-06, F-07 | [DSN-33-21](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md), [DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md), [DSN-33-25](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md) | [spec_pipeline.md](../spec_pipeline.md) | `make test_futamura_projection`, `make test_workbench_cogen`, `make test_peg` |
| **REQ-FR-06** | Synapse 二面並行ランタイム・Net 基盤 | F-08 | [DSN-37](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md), [DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md), [DSN-33-25](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md) | [concurrency_evaluation.md](../benchmarks/concurrency_evaluation.md) | `make test_concurrency_ci`, `make test_proteus_net_libs`, `make bench_concurrency_gate` |
| **REQ-FR-07** | Self-SAST/DAST ＆ Axiom・AI 修復閉ループ | F-09 | [DSN-33-42](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md), [DSN-33-45](../designs/DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md), [DSN-33-46](../designs/DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md), [DSN-33-25](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md) | [spec_lir.md](../spec_lir.md) | `make test_self_sast`, `make test_axiom_audit`, `make proof_check` |
| **REQ-FR-08** | 統一 CLI UX・規格タグ診断・再現検証 | F-01, F-05, F-10 | [DSN-33-11](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md), [DSN-33-25](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md), [DSN-33-43](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md) | [dev_cheatsheet.md](../dev_cheatsheet.md), [ref_r7rs_compliance.md](../ref_r7rs_compliance.md) | `make test_interpreter_cli_common`, `make test_r7rs_traceability` |
| **REQ-NFR-01** | 3段階自己ホスト固定点・Zero-libc | F-03, F-04 | [DSN-33](../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md), [DSN-33-31](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) | [guide_bootstrap.md](../guide_bootstrap.md), [spec_gc_and_memory.md](../spec_gc_and_memory.md) | `./bootstrap.sh`, `make verify_zero_gauche` |
| **REQ-NFR-02** | 決定論的ビルド ＆ DDC 再現性 | F-02, F-03 | [DSN-33-44](../designs/DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md) | [guide_bootstrap.md](../guide_bootstrap.md) | `make test_c_ddc`, `make test_elf_static_linker` |
| **REQ-NFR-03** | 性能 ＆ 統計的回帰防止 | F-10 | [DSN-33-41](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md) | [../../benchmarks/README.md](../../benchmarks/README.md), [../../benchmarks/BASELINE.md](../../benchmarks/BASELINE.md) | `make test_verify_regression`, `make bench_verify` |
| **REQ-NFR-04** | セキュリティ・リソース・FFI 境界防御 | F-03, F-05, F-09, F-10 | [DSN-33-14](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md), [DSN-33-45](../designs/DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md), [DSN-33-46](../designs/DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md) | [spec_pipeline.md](../spec_pipeline.md) | `make test_self_sast`, `make test_interpreter_resource_limits` |
| **REQ-NFR-05** | Phase 3 保守性 ＆ 相対パス管理 | F-01〜F-10 | [MNG-01](../processes/MNG-01-document_ledger.md) | [../README.md](../README.md) | `make lint_sexpr test_lint_sexpr`, `bash .githooks/pre-commit` |
| **REQ-NFR-06** | テスト網羅性 ＆ 検証アジリティ | F-10 | [DSN-33-12](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md), [DSN-33-41](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md) | [guide_testing.md](../guide_testing.md) | `make check_scheme_no_diff`, `make test_fast`, `make diff_test` |
