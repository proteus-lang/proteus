# [REQ-02] 主要機能一覧 (System Feature List) — Proteus

- **文書番号**: `REQ-02`
- **文書ステータス**: `APPROVED`
- **主査**: Project Manager (PM) / Systems Architect (SA)
- **関連文書**: [MNG-01 文書管理台帳](../processes/MNG-01-document_ledger.md) / [REQ-01 システム要求事項定義書](REQ-01-system_requirements.md) / [DSN-33 包括設計仕様書](../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md) / [DSN-33-14 外部輸出工場設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) / [DSN-33-25 検証付きワークベンチ統合設計書](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md) / [DSN-37 Synapse 並行設計書](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md) / [DSN-38 ネットワーク基盤設計書](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)

本ドキュメントは、`proteus` リポジトリに実装されている主要機能領域（`F-01`〜`F-10`）のマスター一覧と、要求仕様（`REQ-01`）・設計仕様（`DSN-*` / `spec_*`）・Phase 3 実装ディレクトリの対応関係を定義します。

---

## 1. 主要機能マスター一覧 (Master Feature List)

| 機能 ID | 主要機能名 | 概要 | 対応要求 (`REQ-01`) | 設計仕様 (`DSN-*` / `spec_*`) | 主な実装ディレクトリ・成果物 |
| :---: | --- | --- | :---: | :--- | --- |
| **F-01** | **Scheme R7RS フロントエンド ＆ Nanopass 最適化基盤** | リーダー、衛生的マクロ展開、`define-macro` ローダ、4 値束縛・CP0・ANF・型特化・クロージャ変換および DAG パス融合 | REQ-FR-01, REQ-FR-08 | [DSN-33](../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md), [DSN-33-11](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md), [DSN-33-12](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md), [spec_pipeline.md](../spec_pipeline.md) | `src/core/`, `src/frontends/scheme/`, `lib/core/`, `lib/scheme/`, `lib/srfi/` |
| **F-02** | **C99 フロントエンド ＆ ネイティブドライバ (`proteus-cc`)** | C99 字句/構文解析、プリプロセッサ、`.sbi` PCH 機構、型・ポインタ/構造体・SSE2 ABI 低減、無改変 Lua 5.4.7 / musl / Gauche コンパイル | REQ-FR-02, REQ-NFR-02 | [DSN-33-11](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md), [DSN-33-44](../designs/DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md), [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) | `src/frontends/c99/`, `src/driver/c_driver.scm`, `bin/proteus-cc` |
| **F-03** | **型付き LIR・多重ターゲットバックエンド・内蔵ツール ＆ 外部輸出工場** | 2 層 LIR dialect、Braun SSA、線形スキャンレジスタ割当、x86-64 / AArch64 / Portable C99 / Wasm32 出力、内蔵アセンブラ・静的 ELF リンカ、`define-export` C ABI・`.so`・Zero-dep C99 ライブラリ輸出 | REQ-FR-03, REQ-NFR-01, REQ-NFR-02, REQ-NFR-04 | [DSN-33-13](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md), [DSN-33-14](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md), [spec_lir.md](../spec_lir.md), [spec_backend.md](../spec_backend.md) | `src/lir/`, `src/backends/{common,x86_64,aarch64,c}/` |
| **F-04** | **Zero-libc フリースタンディングランタイム ＆ GC** | 直接システムコール発行、Tagged Pointer 表現、Cheney 2-Space GC、ハイブリッド GC、`call/cc` スタックコピー・`dynamic-wind` | REQ-FR-01, REQ-NFR-01 | [DSN-33-31](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md), [spec_gc_and_memory.md](../spec_gc_and_memory.md), [spec_continuations_and_unwind.md](../spec_continuations_and_unwind.md) | `src/runtime/`, `lib/core/{gc,continuation,posix}.scm`, `bin/proteus-boot` |
| **F-05** | **統合実行エンジン群 (`proteus` / `proteus-cng` / `proteus-vm`)** | 共通 CLI パーサ、Core ANF SSOT 評価、インメモリ W^X CNG 実行、Tiered/Meta-Tracing JIT、バイトコード VM、`.ubc`/`.ucng` キャッシュ | REQ-FR-04, REQ-FR-08, REQ-NFR-04 | [DSN-33-23](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md), [DSN-33-43](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md) | `src/jit/`, `src/vm/`, `src/driver/`, `bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm` |
| **F-06** | **ステージ多相メタコンパイラ ＆ 検証付き言語ワークベンチ (`proteus-cogen`)** | 4 値 BTA 束推論、オフライン部分評価、Zero-Gauche Direct Cogen（第 1〜第 3 二村射影）、`(proteus workbench)` ステージ標準ライブラリ、ゲストフレーム、Dual Span 診断・DWARF 出力 | REQ-FR-05 | [DSN-33-21](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md), [DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md), [DSN-33-25](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md) | `src/workbench/`, `bin/proteus-cogen`, `examples/` |
| **F-07** | **Packrat PEG パーサジェネレータ ＆ 文法スイート** | Pure Scheme コンパイル時 Packrat PEG 合成、CPython PEG (PEP 617) 互換、ダイレクトスタイル Scheme 出力、SQL/C99/Turtle/BibTeX 文法群 | REQ-FR-05 | [DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) | `src/peg/`, `src/peg/grammars/`, `tests/peg/` |
| **F-08** | **Synapse 二面並行処理ランタイム ＆ Zero-libc ネットワーク基盤** | R7RS 制御面・アフィン計算面分離（メインコンパイラ統合）、M:N ワークスティーリング、チャネル／アクター、`io_uring`/`kqueue`/`epoll` OSAL、SRFI 18/106/170/207、L4 TCP / L7 HTTP 標準ライブラリ・FBIP | REQ-FR-06, REQ-NFR-03 | [DSN-37](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md), [DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md), [DSN-33-25](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md), [concurrency_evaluation.md](../benchmarks/concurrency_evaluation.md) | `src/runtime/concurrency/`, `lib/proteus/{synapse,net}/`, `examples/{tcp,http}/`, `benchmarks/concurrency/` |
| **F-09** | **内蔵 Self-SAST / DAST ＆ Axiom 形式証明・AI 自律修復閉ループ** | 静的／動的セキュリティ解析、ハードニング C99、LIR 参照 VM 翻訳検証、BV/LRAT 分離検証カーネル、反例付き `(diagnostic ...)` S 式出力、`--verify-oracle` 自動差動検証 | REQ-FR-07, REQ-NFR-04 | [DSN-33-42](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md), [DSN-33-45](../designs/DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md), [DSN-33-46](../designs/DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md), [DSN-33-25](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md) | `src/core/sast*`, `src/axiom/`, `lib/proteus/axiom/`, `src/vm/lir_interpreter.scm` |
| **F-10** | **品質ゲート・差分テスト・継続的ベンチマーク ＆ 再現検証基盤** | 3 段階固定点検証、ゼロ Gauche / S 式 / R7RS 監査、Mytkowicz 差分テスト、`perf` 計測、Welch's t-test 統計回帰検証、公開成果物ハッシュ・ベンチ再現マニフェスト検証 | REQ-FR-08, REQ-NFR-01, REQ-NFR-03, REQ-NFR-05, REQ-NFR-06 | [DSN-33-41](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md), [DSN-33-25](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md), [guide_testing.md](../guide_testing.md), [guide_bootstrap.md](../guide_bootstrap.md) | `benchmarks/`, `scripts/`, `tools/differential_test_proteus.scm`, `tests/`, `bootstrap.sh`, `mk/` |

---

## 2. サブシステム間の関係性 (Subsystem Architecture Map)

```mermaid
flowchart TD
    subgraph Frontends ["多言語フロントエンド層 (src/frontends/, src/peg/)"]
        F1["F-01: Scheme R7RS & Nanopass<br/>(src/core/, src/frontends/scheme/)"]
        F2["F-02: C99 Frontend & proteus-cc<br/>(src/frontends/c99/)"]
        F7["F-07: Packrat PEG Generator<br/>(src/peg/)"]
        F7 --> F2
    end

    subgraph Workbench ["メタコンパイラ ＆ 形式検証層 (src/workbench/, src/axiom/)"]
        F6["F-06: Stage-Poly PE & Direct Cogen<br/>(proteus-cogen)"]
        F9["F-09: Self-SAST/DAST & Axiom TV<br/>(src/axiom/, lir_interpreter.scm)"]
        F7 --> F6
    end

    subgraph MiddleBack ["LIR ＆ バックエンド層 (src/lir/, src/backends/)"]
        F3["F-03: Typed LIR & x86-64 / AArch64 / C99<br/>(Builtin AS / LD)"]
        F1 --> F3
        F2 --> F3
        F6 --> F3
        F9 -.->|"検証・境界契約"| F3
    end

    subgraph Execution ["実行ランタイム ＆ 並行基盤 (src/runtime/, src/jit/, src/vm/)"]
        F4["F-04: Zero-libc Runtime & Cheney GC"]
        F5["F-05: proteus / proteus-cng / proteus-vm"]
        F8["F-08: Synapse &amp; Net Runtime<br/>(io_uring / epoll / TCP / HTTP)"]
        F3 --> F4
        F3 --> F5
        F1 --> F8
        F4 --> F8
    end

    subgraph Quality ["品質保証 ＆ 継続的検証 (tests/, benchmarks/, scripts/)"]
        F10["F-10: Bootstrap Fixed-Point / Diff Test /<br/>Welch's t-test Regression Gates"]
        F3 --> F10
        F5 --> F10
        F8 --> F10
        F9 --> F10
    end
```
