# [DSN-33-13] 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書（CPU・C・Wasm・Scheme・GPU）
## 〜 Pure Scheme / C99・C11 / ステージ多相メタコンパイラを統一的に支える Core Machine LIR 最適化・実行バックエンド基盤 〜

- **文書番号**: `DSN-33-13` *(旧 `DSN-33-08` / 旧 `DSN-33-51` R7RS Scheme バックエンド統合)*
- **上位文書**: [[DSN-33] PROTEUS 包括設計仕様書: S式メタコンパイラ基盤 ＆ 多重バックエンドトランスレーションアーキテクチャ](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連個別仕様書**: 
  - [[DSN-33-11] Proteus 多言語フロントエンド（C99/Scheme）共通基盤 ＆ 構文・意味解析・CTFE アーキテクチャ設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [[DSN-33-12] Proteus 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [[DSN-33-15] デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [[DSN-33-21] Proteus ステージ多相メタコンパイラ ＆ 二村射影フラクタル実行基盤設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-22] Proteus 言語ワークベンチ（Language Workbench）: ゲスト言語オブジェクトモデル・PEG構文解析フロントエンド・Direct Cogen コンパイラ自動生成 ＆ デバッグ透過性アーキテクチャ設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [[DSN-33-23] Proteus 内因的メタトレーシング JIT アーキテクチャ包括設計書](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
  - [[DSN-33-43] Proteus 3方式統合・二村射影 Scheme インタプリタ自動生成・双対導出 ＆ メタ循環統合アーキテクチャ設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-31] Proteus Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証アーキテクチャ設計書](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)
  - [[DSN-33-47] Proteus Gauche 0.9.15 (C言語実装) コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](../case_studies/CS-02-gauche_0915_and_boehm_gc.md)
  - [[DSN-33-41] ILisp・Proteus AOT・Proteus JIT 3種実行系 継続的性能評価・ベンチマーク基盤設計書](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
  - [[DSN-33-42] Proteus LIR 実行可能形式意味論・参照 VM（<lir-vm>）＆ 翻訳検証・性質検証アーキテクチャ設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- **文書ステータス**: `APPROVED / ARCHITECTURE-BLUEPRINT`
- **対象サブシステム**:
  - `src/core/` (`pass_manager.scm`, `value_repr.scm`, `sbi.scm`)
  - `src/lir/` (`lir_lang.scm`, `lir_verifier.scm`, `131_lower_managed_dialect.scm`, `132_lir_braun_ssa.scm`, `133_lir_peephole.scm`)
  - `src/backends/common/` (`backend_lang.scm`, `export_abi.scm`, `elf64_builder.scm`, `wasm_linker.scm`; 計画: `backend_driver.scm`, `data_and_stubs.scm`)
  - `src/backends/x86_64/` (`140_backend_x86_64.scm`, `140a_x86_isel.scm`, `140c_x86_layout.scm`, `140d_x86_emit.scm`, `143_backend_x86_peephole.scm`, `144a_x86_assembler.scm`, `144_backend_x86_elf.scm`)
  - `src/backends/aarch64/` (`150_backend_aarch64.scm`, `154a_aarch64_assembler.scm`, `154_backend_aarch64_elf.scm`; 計画: `150a_aarch64_isel.scm`, `150b_aarch64_emit.scm`, `150c_aarch64_runtime_stubs.scm`, `153_backend_aarch64_peephole.scm`)
  - `src/backends/c/` (`160_backend_c.scm`; 計画: `160a_c_runtime_header.scm`, `160b_c_isel.scm`, `160c_c_export.scm`)
  *(注: LIR 参照仮想マシン `src/vm/lir_interpreter.scm` の仕様は `DSN-33-42` へ移管)*
- **関連設計書**:
  - [[DSN-31] ILisp R7RS Core Architecture Specification](DSN-31-ilisp_r7rs_intelligence_lisp_architecture_specification.md)
  - [[DSN-37] Synapse Dual-Plane Concurrent Runtime Architecture](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
- **【主査・報告】 IT Specialist (Programming Languages & Compilers / PLC), Systems Architect (SA), Software Development (SWD)**
- **【共同主査】 Project Manager (PM), Information Security Specialist (SEC), Software Quality Assurance Specialist (QA), Systems Auditor (AUD)**
- **【参画・協調】 16 大専門エージェント全員 (PM, SEC, SA, QA, DBA, NET, NLP, STR, SM, EMB, AUD, DES, EDU, SWD, APS, PLC)**

---

## 体系目次

- [1. エグゼクティブサマリー ＆ 設計哲学](#1-エグゼクティブサマリー--設計哲学)
  - [1.1 目的：多言語フロントエンドを単一の型付き機械語バックエンドへ収束させる](#11-目的多言語フロントエンドを単一の型付き機械語バックエンドへ収束させる)
  - [1.2 責務境界：DSN-33-11（フロントエンド）、DSN-33-42（参照 VM）および DSN-33-44（Lua C コンパイル）との分離](#12-責務境界dsn-33-11フロントエンドdsn-33-42参照-vmおよび-dsn-33-44lua-c-コンパイルとの分離)
  - [1.3 LLVM ミドルエンド・バックエンド対比マトリクス](#13-llvm-ミドルエンドバックエンド対比マトリクス)
- [2. 型付き機械語 LIR ＆ 2層方言（Dialect）分離仕様](#2-型付き機械語-lir--2層方言dialect分離仕様)
  - [2.1 Core Machine LIR の厳格な命令セットと型体系 (Issue #826)](#21-core-machine-lir-の厳格な命令セットと型体系-issue-826)
  - [2.2 Managed Runtime Dialect と Pass 131 Lowering (Issue #835)](#22-managed-runtime-dialect-と-pass-131-lowering-issue-835)
  - [2.3 オーバーフロー検知付き算術 ＆ 符号なし演算オペコード (Issue #828)](#23-オーバーフロー検知付き算術--符号なし演算オペコード-issue-828)
  - [2.4 レジスタ制約付きインライン・アセンブリ (`%inline-asm`) (Issue #838)](#24-レジスタ制約付きインラインアセンブリ-inline-asm-issue-838)
- [3. メモリモデル・値表現・ABI 統合設計](#3-メモリモデル値表現abi-統合設計)
  - [3.1 `define-value-repr` による値表現・ボクシングのプラグイン化 (Issue #836)](#31-define-value-repr-による値表現ボクシングのプラグイン化-issue-836)
  - [3.2 呼出規約の多重化（SysV AMD64 ABI vs Scheme 高速規約） (Issue #829)](#32-呼出規約の多重化sysv-amd64-abi-vs-scheme-高速規約-issue-829)
- [4. LIR 最適化ループ・解析キャッシュ・永続化（LTO）](#4-lir-最適化ループ解析キャッシュ永続化lto)
  - [4.1 Pass 132 Braun SSA の任意 CFG (goto/switch) 汎用対応 (Issue #827)](#41-pass-132-braun-ssa-の任意-cfg-gotoswitch-汎用対応-issue-827)
  - [4.2 パスマネージャの解析キャッシュ自動無効化・再計算 (Issue #840)](#42-パスマネージャの解析キャッシュ自動無効化再計算-issue-840)
  - [4.3 LIR モジュールのバイナリ・S式シリアライズ ＆ LTO (Issue #839)](#43-lir-モジュールのバイナリs式シリアライズ--lto-issue-839)
- [5. ターゲットコード生成・ELF リンカ・メタコンパイラ統合](#5-ターゲットコード生成elf-リンカメタコンパイラ統合)
  - [5.1 Pass 140 (x86-64 Backend): 命令選択・XMM SSE2・レジスタ割当](#51-pass-140-x86-64-backend-命令選択xmm-sse2レジスタ割当)
  - [5.2 複数 ELF セクション (.text/.rodata/.data/.bss) と再配置抽象化 (Issue #830)](#52-複数-elf-セクション-textrodatadatabss-と再配置抽象化-issue-830)
  - [5.3 DSN-33-21 ステージ多相メタコンパイラとの LIR/ELF 統合ブリッジ (Issue #889, #890)](#53-dsn-33-03-ステージ多相メタコンパイラとの-lirelf-統合ブリッジ-issue-889-890)
  - [5.4 C11 / CPython 向けバックエンド拡張（-fPIC・ELF TLS・_Alignas・Computed Goto・Atomic RMW）](#54-c11--cpython-向けバックエンド拡張-fpicelf-tls_alignascomputed-gotoatomic-rmw)
  - [5.5 共通バックエンド基盤 ＆ AArch64 / Portable C バックエンド成熟化アーキテクチャ（Phase B0〜B4）](#55-共通バックエンド基盤--aarch64--portable-c-バックエンド成熟化アーキテクチャphase-b0b4)
  - [5.6 R7RS Scheme バックエンド（`--target=scheme` / 旧 `DSN-33-51` 統合）](#56-r7rs-scheme-バックエンドtargetscheme--旧-dsn-33-51-統合)
- [6. バックエンド差分検証 ＆ 決定論性基盤](#6-バックエンド差分検証--決定論性基盤)
  - [6.1 参照 VM（DSN-33-42）との連携によるフロントエンド／バックエンド分離検証](#61-参照-vmdsn-33-42との連携によるフロントエンドバックエンド分離検証)
  - [6.2 Pass 160 Portable C バックエンドのセマンティクス同期 ＆ 差分ファジング (Issue #831)](#62-pass-160-portable-c-バックエンドのセマンティクス同期--差分ファジング-issue-831)
  - [6.3 出力の決定論性検証](#63-出力の決定論性検証)
  - [6.4 4 系統クロスバックエンド差動オラクル ＆ CI ゲート統合（Phase B4）](#64-4-系統クロスバックエンド差動オラクル--ci-ゲート統合phase-b4)
- [7. バックエンド関連 Issue トレーサビリティマトリクス](#7-バックエンド関連-issue-トレーサビリティマトリクス)

---

## 1. エグゼクティブサマリー ＆ 設計哲学

### 1.1 目的：多言語フロントエンドを単一の型付き機械語バックエンドへ収束させる

本設計書（`DSN-33-13`）は、上位文書 [[DSN-33] PROTEUS 包括設計仕様書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md) における **ミドルエンド後半（LIR 最適化層）からターゲットバックエンド（x86-64 ネイティブ機械語生成・ELF リンカ・Portable C 生成）** までの全体アーキテクチャを規定する（LIR の形式意味論と参照 VM `<lir-vm>` の詳細仕様は [[DSN-33-42]](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) が担う）。

Scheme、C99/C11（[[DSN-33-11]](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)）、およびステージ多相部分評価器（[[DSN-33-21]](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)）から出力される多様な中間表現を、**単一の型付き機械語 LIR（Core Machine LIR）** に収束させ、バックエンド側の重複実装やランタイム依存を排除する。

### 1.2 責務境界：DSN-33-11（フロントエンド）、DSN-33-42（参照 VM）および DSN-33-44（Lua C コンパイル）との分離

```mermaid
flowchart LR
    subgraph Frontend ["DSN-33-11 (フロントエンド層)"]
        SchemeFE["Scheme フロントエンド<br/>(CST → HIR → Managed Dialect)"]
        C99FE["C99/C11 フロントエンド<br/>(CPP → Parser/Sema → Core LIR)"]
    end

    subgraph StagePoly ["DSN-33-21 (メタコンパイラ)"]
        ResANF["L-Residual-ANF ＆ freeze!"]
    end

    subgraph Backend ["DSN-33-13 (本設計書: LIR ＆ ターゲットバックエンド層)"]
        P131["Pass 131: Managed Dialect Lowering (#835)"]
        CoreLIR["Core Machine LIR (#826, #828, #838)<br/>＆ define-value-repr (#836)"]
        Opt["Pass 132 Braun SSA (#827)<br/>＆ PassManager Cache (#840) ＆ LTO (#839)"]
        Targets["Pass 140 x86-64 / Pass 144a・144 ELF (#829, #830)<br/>Pass 160 Portable C (#831)"]
    end

    subgraph LuaApp ["DSN-33-44 (Lua C コンパイル実証)"]
        LuaC["Lua 5.x C ソース群 ＆ musl libc"]
    end

    LuaC --> C99FE
    SchemeFE --> P131
    P131 --> CoreLIR
    C99FE --> CoreLIR
    ResANF -->|"Issue #889/#890"| CoreLIR
    CoreLIR --> Opt --> Targets
```

1. **フロントエンド（`DSN-33-11`）**: ソースコードの字句・構文・意味解析（Span、Binding ID、CTFE、C99 プリプロセッサ/型検査）を担い、Scheme は `Managed Dialect` へ、C99 は `Core Machine LIR` へ降格する。
2. **バックエンド（`DSN-33-13`: 本書）**: 降格後の `Managed Dialect` / `Core Machine LIR` を受け取り、SSA 構築・レジスタ割り当て・SysV ABI 整合・ELF バイナリ生成または Portable C 出力を行う（LIR 参照 VM `<lir-vm>` による意味論検証は `DSN-33-42` が担当）。
3. **実 C コードベース実証（`DSN-33-44` / `DSN-33-47` / `DSN-33-49`）**: `DSN-33-11` と `DSN-33-13` の両基盤を組み合わせ、Lua 5.x + `musl libc`（`DSN-33-44`）、Gauche 0.9.15 + Boehm GC + `-fPIC` 共有ライブラリ（`DSN-33-47`）、および CPython 3.12.12（`DSN-33-49`・[Issue #1256](../issues/closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)〜[#1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）を段階的にビルド・検証する。

### 1.3 LLVM ミドルエンド・バックエンド対比マトリクス

| LLVM 構成要素 | Proteus バックエンド担当サブシステム | 責務概要 | 対応 Issue |
| :--- | :--- | :--- | :---: |
| **LLVM IR / MachineIR** | **Typed Core Machine LIR** (`proteus/lir/lir_lang.scm`) | `i8`〜`i64`, `f32`/`f64`, `ptr` と Dialect 分離 | #826, #835 |
| **mem2reg / SROA** | **Pass 132 (Braun SSA)** (`proteus/lir/132_braun_ssa.scm`) | 任意 CFG のスタック変数 $\to$ SSA 仮想レジスタ昇格 | #827 |
| **PassManager Analysis** | **PassManager Cache** (`proteus/compiler/pass_manager.scm`) | `:preserves`/`:invalidates`/`:requires` 宣言に基づく自動再計算 | #840 |
| **LLVM Bitcode (LTO)** | **LIR シリアライザ** (`proteus/compiler/sbi.scm`) | 複数モジュール（`.c`/`.scm`）の IR 結合とモジュール間最適化 | #839 |
| **ISel / RegAlloc / ABI** | **Pass 140 (x86-64 Backend)** (`proteus/backend/140_backend_x86.scm`) | 幅指定ロード/ストア、XMM SSE2、グラフ彩色 RA、SysV ABI、`%inline-asm` | #828, #829, #838 |
| **MC Assembler** | **Pass 144a (Assembler)** (`proteus/backend/144a_assembler.scm`) | SSE2 命令、符号拡張 `movsx`、複数セクションデータ出力 | #830 |
| **Linker (`lld`)** | **Pass 144 (ELF Linker)** (`proteus/backend/144_linker.scm`) | `.text`/`.rodata`/`.data`/`.bss` 解決、再配置 (`R_X86_64_64`, `PC32`) | #830 |
| **C Backend / Interpreter** | **Pass 160 (`160_backend_c.scm`) / Reference VM (`lir_interpreter.scm`)** | 差分ファジング用 C 生成 ＆ バックエンド非依存 LIR 実行 VM | #831, #834 |

---

## 2. 型付き機械語 LIR ＆ 2層方言（Dialect）分離仕様

### 2.1 Core Machine LIR の厳格な命令セットと型体系 (Issue #826)

Core Machine LIR は、動的型・GC・ボクシングの前提を一切持たず、CPU のレジスタおよびメモリの振る舞いを直接モデル化した純粋な低水準中間言語である。

#### (1) 機械型（Machine Types）
- **整数型**: `i8`, `i16`, `i32`, `i64`（ビット幅のみを規定し、符号の有無は各演算オペコード側が解釈する）。
- **浮動小数点型**: `f32`, `f64`（IEEE 754 単精度・倍精度。x86-64 では XMM レジスタへマッピング）。
- **ポインタ型**: `ptr`（ターゲットアーキテクチャ依存の生メモリアドレス。x86-64 では 64bit 幅）。

#### (2) 命令カテゴリ
1. **算術・論理演算**: `%add`, `%sub`, `%mul`, `%div`, `%udiv`, `%rem`, `%urem`, `%and`, `%or`, `%xor`, `%shl`, `%shr`, `%sar`（および浮動小数点演算 `%fadd`, `%fsub`, `%fmul`, `%fdiv`, `%fcmp`）
2. **型変換・拡張**: `%trunc`, `%zext`, `%sext`, `%fpext`, `%fptrunc`, `%fptosi`, `%sitofp`, `%uitofp`, `%fptoui`, `%bitcast`
3. **メモリアクセス・スタック割当**:
   - `(%alloca <type> <count>)`（スタックフレーム上の局所領域確保）
   - `(%load <type> <addr-vreg> (:offset <int>) (:align <int>))`
   - `(%store <type> <addr-vreg> <val-vreg> (:offset <int>) (:align <int>))`
4. **制御フロー**: `%label`, `%jump`, `%branch-if`, `%switch`, `%call`, `%tailcall`, `%return`

### 2.2 Managed Runtime Dialect と Pass 131 Lowering (Issue #835)

Scheme ランタイム固有のヒープ管理・GC セーフポイント・タグ操作を `Managed Runtime Dialect` として Core Machine LIR から直交分離する。

```mermaid
sequenceDiagram
    participant Scheme as Scheme フロントエンド
    participant C as C99 フロントエンド
    participant P131 as Pass 131 (Dialect Lowering)
    participant CoreLIR as Core Machine LIR (SSA/Opt)
    participant X86 as Pass 140 (x86-64 Backend)

    Scheme->>P131: Managed Dialect (%alloc, %safepoint, %box, %write-barrier)
    P131->>CoreLIR: バンプポインタ加算, 境界検査, 呼出命令へ展開
    C->>CoreLIR: 生ポインタ・スタック変数 (Managed を完全バイパス)
    CoreLIR->>X86: 統一された機械語命令選択
```

- **アーキテクチャ上の利点**:
  - C フロントエンドは `Managed Dialect` をそもそも経由せず `Core Machine LIR` へ直接降りるため、「C コードに GC 命令が混入していないか」といった事後禁止チェックが構造的に不要となる。
  - 将来、リージョン割り当て（Arena）やコピー GC プロトコルを差し替える場合も、変更は `Pass 131` に完全に局所化される。
- **Pass 131 での展開例 (`%alloc`)**:
  ```scheme
  ;; Lowering 前 (Managed Dialect)
  (%alloc dst size-vreg tag:pair)

  ;; Lowering 後 (Core Machine LIR)
  (%add new-free heap-free size-vreg)
  (%branch-if (%ugt new-free heap-limit) L_gc_overflow)
  (%store i64 heap-free tag:pair)
  (%move dst heap-free)
  (%move heap-free new-free)
  (%jump L_done)
  L_gc_overflow:
  (%call runtime_gc_collect size-vreg)
  ...
  ```

### 2.3 オーバーフロー検知付き算術 ＆ 符号なし演算オペコード (Issue #828)

ハードウェアのキャリー／オーバーフローフラグに直接対応するペア出力型算術命令と符号なし比較・除算命令を LIR に装備する。
- `(%add-overflow dst-val dst-flag src1 src2)`
- `(%sub-overflow dst-val dst-flag src1 src2)`
- `(%mul-overflow dst-val dst-flag src1 src2)`
- 符号なし演算・比較: `%udiv`, `%urem`, `%ult`, `%ule`, `%ugt`, `%uge`

x86-64 バックエンドでは `add`/`sub`/`imul` 直後の `OF`/`CF` フラグを `seto` または直接 `jo`（条件ジャンプ）に縮約し、Scheme の Fixnum $\to$ Bignum 昇格判定と C 言語の符号なし整数セマンティクスを高効率に両立する。

### 2.4 レジスタ制約付きインライン・アセンブリ (`%inline-asm`) (Issue #838)

Linux システムコール、`setjmp`/`longjmp`、アトミック命令（CAS）などの低水準記述を可能にするため、LIR レベルで入出力レジスタ制約付きの `%inline-asm` ノードをサポートする。

```scheme
(%inline-asm "syscall"
  (:outputs ((ret "={rax}")))
  (:inputs  ((sys_num "{rax}" 60)   ;; exit syscall
             (code    "{rdi}" 0)))
  (:clobbers ("rcx" "r11" "memory"))
  (:volatile? #t))
```

Pass 140 のグラフ彩色レジスタ割り当て器（RA）は、指定された固定レジスタ制約と `clobbers` リストを干渉グラフに組み込み、生存中の仮想レジスタを自動的に別レジスタ移動またはスタック退避（Spill）する。

---

## 3. メモリモデル・値表現・ABI 統合設計

### 3.1 `define-value-repr` による値表現・ボクシングのプラグイン化 (Issue #836)

値のビットレイアウト仕様（タグビット幅、即値エンコーディング、ポインタアライメント）を単一の宣言的スペックに集約し、ボクシング／アンボクシングの LIR 命令列を自動導出する。

```scheme
;; Proteus 標準 Scheme 表現 (1-bit Tagged Fixnum, 64-bit Align Heap Pointer)
(define-value-repr scheme-standard
  (:fixnum
    (:tag-bits #b1)
    (:tag-mask #b1)
    (:shift    1))
  (:immediates
    (:boolean-false #x0F)
    (:boolean-true  #x1F)
    (:null          #x2F)
    (:eof           #x3F))
  (:pointer
    (:align 8)
    (:tag-bits #b000)))

;; C 言語表現 (タグなし、生値そのまま)
(define-value-repr c-unboxed
  (:fixnum     (:shift 0) (:tag-mask 0))
  (:immediates none)
  (:pointer    (:align 1) (:tag-bits 0)))
```

これにより、Scheme インタプリタ・AOT コンパイラ・C FFI 境界・将来のゲスト言語（[[DSN-33-22]](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) の NaN-boxing 表現）を単一の値表現フレームワーク上で統一的に取り扱う。

### 3.2 呼出規約の多重化（SysV AMD64 ABI vs Scheme 高速規約） (Issue #829)

LIR 関数ノードに `calling-convention` メタデータを付与し、Pass 140 のプロローグ・エピローグおよびコールサイト展開を切り替える。

1. **`calling-convention: 'sysv` (C / 外部 ABI 準拠)**:
   - 整数・ポインタ引数: `rdi, rsi, rdx, rcx, r8, r9`（第7引数以降はスタック渡し）
   - 浮動小数点引数: `xmm0` 〜 `xmm7`
   - 戻り値: `rax`（および `rdx`）、浮動小数点は `xmm0`（および `xmm1`）
   - 可変長引数呼出規約: `%al` に使用した XMM レジスタ個数（0〜8）を格納
   - スタック整列: `call` 命令発行直前の `rsp` 16バイトアライメント保証
   - Callee-Saved レジスタ: `rbx, rsp, rbp, r12, r13, r14, r15`
   - 構造体値渡し・戻り値: SysV AMD64 ABI の 8 バイト境界クラス分類（MEMORY / INTEGER / SSE クラス、16 バイト超の Hidden `sret` ポインタ渡し）をサポート
2. **`calling-convention: 'scheme-fast` (Scheme 内部高速規約)**:
   - 汎用レジスタ優先の引数渡し、末尾呼出最適化（TCO）の完全保証、GC 用スタックマップ連携。

---

## 4. LIR 最適化ループ・解析キャッシュ・永続化（LTO）

### 4.1 Pass 132 Braun SSA の任意 CFG (goto/switch) 汎用対応 (Issue #827)

C 言語のローカルスタック変数（`%alloca`）や任意ジャンプ（`goto` / `switch` / ループ `break` / `continue`）を含む制御フローグラフを効率的にレジスタ昇格（`mem2reg`）するため、Braun らの SSA 構築アルゴリズムを拡張する。
- **未完了ブロック（Incomplete Blocks）の遅延解決**: 後方ジャンプや前方 `goto` により先行ブロック（Predecessor）がすべて判明していない段階でも、ブロックの仮生成と変数読み書きの記録を進行可能にする。
- **`seal-block` プロトコル**: ブロックへのすべての先行エッジが確定した時点で `seal-block` を呼び出し、未解決の Phi ノード（またはブロック引数）を確定させるとともに、単一または自己参照のみの冗長な Phi を再帰的に除去する。
- **アドレス取得変数の分離**: エスケープ解析によりアドレス（`&x`）が取得された変数は `%alloca` としてスタック上に残し、純粋なスカラ変数のみを SSA 仮想レジスタへ昇格させる。

### 4.2 パスマネージャの解析キャッシュ自動無効化・再計算 (Issue #840)

Pass 間で共有される解析情報（生存区間 Liveness、支配木 Dominance、エイリアス集合 Alias Sets、エスケープ情報）の整合性を自動維持するため、PassManager（[[DSN-33-12]](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)）へ宣言的依存管理を導入する。

```scheme
(define-pass lir-peephole-window
  (:requires    (cfg-dominance))
  (:preserves   (cfg-dominance-frontier))
  (:invalidates (variable-liveness alias-sets))
  ...)
```

後続のパスが `(:requires (variable-liveness))` を宣言した際、前段のパスによってキャッシュが無効化されていれば、パスマネージャが自動的に `analyze-liveness` をスケジュール・再計算する。これにより、`mem2reg` $\to$ `peephole` $\to$ `branch-fusion` などの反復最適化パイプラインを安全に構成できる。

### 4.3 LIR モジュールのバイナリ・S式シリアライズ ＆ LTO (Issue #839)

`proteus/compiler/sbi.scm` のバイナリシリアライズ機構を LIR モジュールレベルへ拡張し、フロントエンドの PCH（[[DSN-33-11]](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)）と連動したリンク時最適化（LTO: Link-Time Optimization）を実現する。
- 複数の `.c` および `.scm` 翻訳単位から生成された型付き LIR モジュールを中間形式で保存・結合し、翻訳単位の境界を越えた関数インライン展開、定数伝播、およびデッドコード除去（DCE）を実行可能とする。

---

## 5. ターゲットコード生成・ELF リンカ・メタコンパイラ統合

### 5.1 Pass 140 (x86-64 Backend): 命令選択・XMM SSE2・レジスタ割当

1. **データ幅対応メモリアクセス**: `i8`/`i16`/`i32`/`i64` に応じた `movzbl`/`movsbl`/`movzwl`/`movswl`/`movl`/`movq` 等の符号・ゼロ拡張ロード／幅指定ストア命令選択。
2. **SSE2 浮動小数点命令選択**: `f32`/`f64` 型に対する XMM レジスタ割り当てと `movss`/`movsd`/`addsd`/`subsd`/`mulsd`/`divsd`/`ucomisd`/`cvttsd2si`/`cvtsi2sd` 命令生成。
3. **グラフ彩色レジスタ割り当て**: `%inline-asm` の固定レジスタ制約や SysV ABI の Caller-Saved / Callee-Saved 規約を完全に遵守したスピルコード生成。

### 5.2 複数 ELF セクション (.text/.rodata/.data/.bss) と再配置抽象化 (Issue #830)

Pass 144a（統合アセンブラ）および Pass 144（ELF リンカ）において、単一コードセクションの制約を撤廃し、標準的な ELF64 オブジェクトファイル（`.o`）および実行バイナリ生成基盤を確立する。

- **サポートセクション**:
  - **`.text`**: 実行可能機械語命令（`SHF_ALLOC | SHF_EXECINSTR`）。
  - **`.rodata`**: C 文字列リテラル、IEEE 754 浮動小数点定数、`switch` ジャンプテーブル、Scheme/メタコンパイラの凍結データ（`SHF_ALLOC`）。
  - **`.data`**: 初期値付き大域・静的変数、関数ポインタテーブル（`SHF_ALLOC | SHF_WRITE`）。
  - **`.bss`**: 初期値なし大域・静的変数（仮想サイズのみ確保しゼロクリア保証、`SHT_NOBITS`）。
- **サポート再配置型（Relocation Types）**:
  - `R_X86_64_64`: 64bit 絶対アドレス解決（大域変数・関数ポインタ初期化子）。
  - `R_X86_64_PC32`: PC（RIP）相対 32bit 参照（`.rodata`/`.data`/`.bss` へのデータアクセス）。
  - `R_X86_64_PLT32`: 外部関数シンボルおよび動的ライブラリ呼び出し解決。
  - `R_X86_64_GOTPCREL` (9) / `R_X86_64_REX_GOTPCRELX` (42): `-fPIC` / `-shared` 共有ライブラリ向け GOT 相対アドレッシングおよびクロスセクション `.rodata` 相対ジャンプテーブル（0 `TEXTREL`、[[Issue #1244]](../issues/closed/1000-1499/1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md) 完了）。
- **計画中の C11 TLS セクション・再配置（[[Issue #1260]](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）**:
  - `.tdata` / `.tbss`（`SHF_TLS`）、`STT_TLS` シンボル。
  - `R_X86_64_TPOFF32`: Local-Exec モデル（`%fs:sym@TPOFF`）。
  - `R_X86_64_GOTTPOFF`: `-fPIC` Initial-Exec モデル（`sym@GOTTPOFF(%rip)`）。

### 5.3 DSN-33-21 ステージ多相メタコンパイラとの LIR/ELF 統合ブリッジ (Issue #889, #890)

[[DSN-33-21]](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) で定義された残余中間表現を本バックエンドへ直接接続する。

1. **`L-Residual-ANF` $\to$ `L_lir_raw` 降格ブリッジ (Issue #889)**:
   - `stage-poly-lower` が出力する `let-anf` / `let-call` 構文木を、Core Machine LIR（または Managed Dialect 経由）の仮想レジスタ形式へとダイレクトに降格するブリッジアダプター。
2. **`freeze-serialize-to-rodata` の `.rodata` 直接配置 (Issue #890)**:
   - 部分評価で凍結された定数グラフの直列化バイト列を、Pass 144a/144 の `.rodata` セクションへ直接注入し、`[rip + symbol_rodata]` によるゼロコスト参照を保証する。

### 5.4 C11 / CPython 向けバックエンド拡張（-fPIC・ELF TLS・_Alignas・Computed Goto・Atomic RMW）

`DSN-33-11` の C99 → C11 段階的フロントエンド拡張および [[DSN-33-49]](../case_studies/CS-03-cpython_312_c11_compilation.md) と連携し、CPython 3.12.12（[Issue #1256](../issues/closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)〜[#1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）をコンパイル・実行するためのバックエンド拡張要件を以下の 6 柱として整理する。

1. **PIC / 共有ライブラリ（`-fPIC` / `-shared`, [Issue #1244](../issues/closed/1000-1499/1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md) 完了）**:
   - `*x86-fpic*` / `*x86-no-pie*` 分離、`@GOTPCREL` / `@PLT`、`R_X86_64_REX_GOTPCRELX` (42) / `R_X86_64_GOTPCREL` (9)、クロスセクション `.rodata` 相対ジャンプテーブル、0 `TEXTREL` を実装済み。
   - Gauche の `libgauche-0.98.so` および `ext/*.so` で実証済みであり、CPython の `libpython` / 動的拡張 `.so`（[Issue #1259](../issues/closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md), [#1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）の直接の基盤となる。
2. **`_Atomic` 暗黙ロード・ストア・RMW ＆ GNU ビルトイン命令選択（[Issue #1258](../issues/closed/1000-1499/1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md)）**:
   - `_Atomic` 変数への暗黙 load/store/RMW を既存の x86-64 アトミック実命令（`lock cmpxchg`, `lock xadd`, `xchg`, `mfence`）へ接続する。
   - `__builtin_{clz,ctz,popcount,bswap}` の x86-64 命令選択を追加し、`__builtin_{add,sub,mul}_overflow` を §2.3 の既存 LIR オーバーフロー命令（`%add-overflow`, `%sub-overflow`, `%mul-overflow`）へ直結させる。
3. **`_Alignas` / 過大アライメント対応（[Issue #1257](../issues/closed/1000-1499/1257-cpython-phase-p1-c11-core-syntax-and-semantics.md)）**:
   - スタック `%alloca`（`src/backends/x86_64/140c_x86_layout.scm`）および ELF `.data` / `.bss` / `.rodata`（`src/backends/x86_64/144_backend_x86_elf.scm`）における任意の 2 冪アライメントを保証する。
4. **ELF Thread-Local Storage（TLS: `_Thread_local` / `__thread`, [Issue #1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）**:
   - `.tdata` / `.tbss`（`SHF_TLS`）および `STT_TLS` シンボルを Pass 144a/144 に追加し、Local-Exec（`%fs:sym@TPOFF`, `R_X86_64_TPOFF32`）と `-fPIC` Initial-Exec（`sym@GOTTPOFF(%rip)`, `R_X86_64_GOTTPOFF`）をサポートする。
5. **Computed Goto（`&&label` / `goto *expr`, [Issue #1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）**:
   - LIR に `%blockaddr` / `%indirect-br` を導入し、Pass 132 Braun SSA および Pass 133 Peephole での CFG エッジ保全を徹底する。
   - x86-64 バックエンドでは `lea [rip + .Llabel]` および `jmp *reg` へ展開し、CPython `--with-computed-gotos`（`Python/ceval.c`）の高速ディスパッチを可能にする。
6. **Scheme コード生成不変性ガード**:
   - すべての C11 / CPython 拡張は `c-tu` モードまたは C 専用の LIR オペコードへ厳格に隔離し、`make check_scheme_no_diff`（0 diff）および 3-Stage ブートストラップ不動点一致（`stage2 == stage3`）を必須ゲートとして強制する。

### 5.5 共通バックエンド基盤 ＆ AArch64 / Portable C バックエンド成熟化アーキテクチャ（Phase B0〜B4）

#### 5.5.1 現行バックエンド成熟度ギャップ（実測ベースライン）

| 観点 | x86-64 | AArch64 | Portable C |
| :--- | :---: | :---: | :---: |
| **ファイル構成** | 13 ファイルに責務分割（isel / layout / emit / stubs / gc / peephole 4 本 / asm） | ほぼ単一モノリス（[150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm): 2,249 行） | 単一モノリス（[160_backend_c.scm](../../src/backends/c/160_backend_c.scm): 3,705 行） |
| **LIR オペコード網羅**（`lir_lang.scm` 127 命令） | **121/127**（残り 6 件は上流降格済み抽象/managed） | **106/127**（実欠落 11 件: `%c-atomic-*` 5 種, `%c-alloca`, `%inline-asm`, `%bitcast-f64↔i64`, `%push`/`%pop`） | **117/127**（メタ句・テーブル系が未対応） |
| **構造化 IR + Peephole** | `L_asm_x86` + 4 パス peephole（`143*`） | `L_asm_aarch64` は [backend_lang.scm](../../src/backends/common/backend_lang.scm) に定義済みだが **未使用** | 文字列直出力（C 最適化はホスト CC 委譲） |
| **C99 メタ句（`weak-fns`/`weak-data`/`aliases`/`top-asm`）** | 完全対応（119 箇所） | **未対応（0 箇所）** | **未対応（0 箇所）** |
| **`-fPIC` / `switch` ジャンプテーブル** | 完全対応 | **未対応** | ホスト CC 任せ（`switch` 未最適化） |
| **CI 継続検証（`.github/workflows/ci.yml`）** | ブートストラップ・全 C99/R7RS | **未実行（0 件）** | `make test_c` のみ（`#1271` 由来 `remainder` 未定義で破損中） |

#### 5.5.2 共通化すべき基盤（`src/backends/common/`）と非対象境界

- **共通化対象（ROI 高）**:
  1. **共通プログラム走査・コンテキストドライバ（`src/backends/common/backend_driver.scm`）**: [lir_semantics.scm](../../src/lir/lir_semantics.scm) SSOT アクセサ上で `strings`/`data`/`stackmaps`/`weak-fns`/`weak-data`/`aliases`/`top-asm` 抽出、ブロックパラメータ事前スキャン、関数単位 `c-tu`/`gc-mode` 例外安全切替（`#1269` の `with-fn-*` 群）を統合する。
  2. **並列コピー（SSA ブロック引数 φ 解消）の統一**: `emit-arm-parallel-copy` / `emit-c-parallel-copy` の独自実装を撤廃し、[lir_parallel_move.scm](../../src/lir/lir_parallel_move.scm) へ 1 本化（各バックエンドは `(emit-move dst src)` コールバックのみ提供）。
  3. **静的データ直列化 ＆ スタブカタログ（`src/backends/common/data_and_stubs.scm`）**: `(data ...)` チャンク正規化および `__proteus_slow_*` トランポリン定義表を SSOT テーブル化する。
  4. **LIR オペコード網羅契約テスト（Backend Conformance Matrix）**: `lir_lang.scm` / `lir_semantics.scm` を SSOT として、明示的非対応リスト以外の未実装命令を Fail-Closed で検出する（[Issue #1272](../issues/closed/1000-1499/1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md)）。
- **非対象（ターゲット固有に保持する領域）**:
  - 命令選択本体・レジスタ/アドレッシング制約（x86 2 オペランド・SIB・RIP 相対 vs AArch64 3 オペランド・12bit 即値・ADRP/LO12・16B SP アライン vs C 仮想レジスタ構造体）。
  - ターゲット固有 Peephole 規則（x86 `lea`/32bit ゼロ拡張 vs AArch64 `ldp`/`stp` ペア化・`cbz`/`cbnz` 融合・`madd`/`msub`）。

#### 5.5.3 Portable C バックエンド構造化（Phase B2）

- [160_backend_c.scm](../../src/backends/c/160_backend_c.scm) を責務別に 4 分割する：`160a_c_runtime_header.scm`（型・マクロ・GC/IO ランタイム C コード群）、`160b_c_isel.scm`（LIR 命令 → C 文変換、`%inline-asm` 変換含む）、`160c_c_export.scm`（C ライブラリ輸出 `.h` 生成）、`160_backend_c.scm`（オーケストレータ）。
- C99 メタ句（`weak-fns`/`weak-data` → `__attribute__((weak))`、`aliases` → `__attribute__((alias(...)))`、`top-asm` → `__asm__`）出力を対応させ、Wasm-via-C 専用の例外巻き戻しコードを隔離整理する。
- 生成 C コードの未定義動作（符号付きオーバーフロー・厳密エイリアシング違反）を GCC/Clang `-fsanitize=undefined` 付き差動検証で継続監査する。

#### 5.5.4 AArch64 バックエンド構造化 ＆ C99 パリティ（Phase B3）

- [150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm) を既存の `L_asm_aarch64` IR を通す 3 段階構造へ分割する：`150a_aarch64_isel.scm`（LIR → `L_asm_aarch64`）、`150b_aarch64_emit.scm`（`L_asm_aarch64` → GAS テキスト）、`150c_aarch64_runtime_stubs.scm`、`153_backend_aarch64_peephole.scm`（冗長 `mov` 除去・`ldp`/`stp` ペア化・`cbz`/`cbnz` 融合）。
- 欠落 11 命令（`%bitcast-f64-to-i64`/`%bitcast-i64-to-f64` → `fmov`、`%c-atomic-*` → `ldar`/`stlr` + `ldaxr`/`stlxr` ループ、`%c-alloca` → 16B アライン `sub sp`、`%inline-asm`、`%push`/`%pop`）、C99 メタ句（`.weak`/`.set`）、PC 相対 `.rodata` `switch` ジャンプテーブルを補完し、[154a_aarch64_assembler.scm](../../src/backends/aarch64/154a_aarch64_assembler.scm) へ対応エンコーダを同期追加する。

#### 5.5.5 Phase B0〜B4 ロードマップ

| Phase | Issue | 主な内容 | 完了条件（Exit Criteria） |
| :---: | :---: | :--- | :--- |
| **B0** | [#1272](../issues/closed/1000-1499/1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md) | `make test_c` の `remainder` 破損修正 + Fail-Closed LIR オペコード網羅契約テスト | `make test_c` 100% PASS・網羅契約ゲート PASS |
| **B1** | [#1273](../issues/closed/1000-1499/1273-backend-b1-extract-shared-common-driver-parallel-copy-and-data-stubs.md) | `backend_driver.scm`・`lir_parallel_move.scm` 統一・`data_and_stubs.scm` 抽出 | `check_scheme_no_diff` 0 差分・`./bootstrap.sh` `stage2 == stage3`・Wasm 予算維持 |
| **B2** | [#1274](../issues/closed/1000-1499/1274-backend-b2-modularize-portable-c-backend-meta-clauses-and-ubsan-diff.md) | `160_backend_c.scm` 4 分割 + C99 メタ句 + Wasm-via-C 隔離 + UBSan 差動検証 | C99/R7RS 出力一致・UBSan 指摘 0 件 |
| **B3** | [#1275](../issues/closed/1000-1499/1275-backend-b3-aarch64-structured-l-asm-pipeline-c99-opcodes-and-peephole.md) | `L_asm_aarch64` 5 分割化・欠落 12 命令・メタ句・`switch` テーブル・Peephole・アセンブラ同期 | `L_asm_aarch64?` 検証・`test_aarch64` / `test_aarch64_elf_e2e` / `test_aarch64_qemu` PASS |
| **B4** | [#1276](../issues/closed/1000-1499/1276-backend-b4-cross-backend-4way-differential-oracle-and-ci-gate.md) | 4 系統差動オラクル（`<lir-vm>` / x86-64 / C+UBSan / `qemu-aarch64`）＆ CI 常設化 | 4 系統 100% 一致（24/24＋負例 3/3）・`.github/workflows/ci.yml` 常設 PASS |

---

### 5.6 R7RS Scheme バックエンド（`--target=scheme` / 旧 `DSN-33-51` 統合）

> [!NOTE]
> 本節は旧 `DSN-33-51`（Issue #1288 により本正本 `DSN-33-13` へ SSOT 統合）の仕様を保持する。

### 1. エグゼクティブサマリー・設計理念 ＆ 統一パイプライン全体像

本設計書は、Proteus の全フロントエンド（Scheme / C99・C11 / Direct Cogen ゲスト DSL / Polyglot 混在）が共通に生成する `%lir-program` を入力とし、**純 R7RS-small 準拠の実行可能な Scheme ソースコード** を出力する第 5 のバックエンド `src/backends/scheme/`（`--target=scheme`）を定義する。

本バックエンドは以下の 3 原則に基づく。

1. **完全意味保存（Semantic Preservation First）**:
   C99 のポインタ演算・`union`・バイト別名キャスト・任意 `goto`・`switch` フォールスルー・`alloca`・`setjmp`/`longjmp` を単一バックエンドで 100% 厳密に実行可能にするため、高水準 AST ではなく SSOT な `%lir-program` を入力に採用する。
2. **純 R7RS-small 準拠 ＆ 自己ホスティング再コンパイル可能**:
   出力コードは `(import (scheme base) (scheme write) ...)` のみ（処理系固有ビット演算は `cond-expand` シムで吸収）とし、**レキシカル `set!` ゼロ・二項 `+`/`*`・固定アリティ** で生成する。これにより Proteus VM / AOT / Wasm だけでなく、Chibi・Gauche・Chez 等の外部 R7RS 処理系でも無改変で実行できる。
3. **既存バックエンド資産・検証ラチェットの徹底共有**:
   `src/backends/common/` の共通ドライバ・データヘルパー・並列コピー解決を再利用し、`verify_backend_opcode_conformance.py` の Fail-Closed ラチェットおよび 5-way クロスバックエンド差動オラクルへ統合する。

```mermaid
flowchart LR
    subgraph Frontends ["フロントエンド層"]
        SCM["Scheme Frontend"]
        C99["C99/C11 Frontend"]
        DSL["Guest DSL (Direct Cogen)"]
    end

    LIR["%lir-program (LIR / MIR SSA)"]

    subgraph Backends ["多重ターゲットバックエンド"]
        X86["x86-64 (140)"]
        ARM["AArch64 (150)"]
        CC["Portable C (160)"]
        WASM["Wasm32 (170)"]
        OUT["R7RS Scheme (180) NEW"]
    end

    subgraph Targets ["出力 Scheme 実行先"]
        PRO["Proteus VM / AOT / Wasm"]
        EXT["Chibi / Gauche / R7RS-small"]
    end

    SCM --> LIR
    C99 --> LIR
    DSL --> LIR
    LIR --> X86
    LIR --> ARM
    LIR --> CC
    LIR --> WASM
    LIR --> OUT
    OUT --> PRO
    OUT --> EXT
```

---

### 2. 入力 IR 設計と 2 層出力アーキテクチャ

| 層 | CLI モード | 入力 IR | 特徴 | 対象フェーズ |
| :---: | :--- | :--- | :--- | :---: |
| **Tier 1（既定）** | `--target=scheme` / `--target=scheme-lib` | `%lir-program`（`FuncAttr` 付き） | C99 / Scheme / DSL / Polyglot 混在を **100% 意味保存** して R7RS-small へ出力。`bytevector` リニアメモリ＋`letrec` 末尾呼出 CFG。 | Phase S0〜S2（`#1284`〜`#1286`, `#1289`） |
| **Tier 2（将来オプトイン）** | `--target=scheme-high` | ANF / 非エスケープ LIR | `(lang scheme)` 関数・非エスケープ純粋関数をリニアメモリ不使用の **人間可読な高水準 R7RS** として出力。 | Phase S3（`#1287`） |

- Tier 1 は「実行可能・完全互換トランスパイラ」を保証する正典出力であり、出力を Proteus 自身へ戻す **ラウンドトリップ（`C99 → Scheme → Proteus AOT/VM/Wasm`）** をサポートする。
- Tier 2 は Tier 1 のフォールバック先として共存させ、ポインタ別名や任意 `goto` を含む関数は自動的に Tier 1 表現または Fail-Closed 診断へ倒す。

---

### 3. R7RS Scheme 実行モデル詳細

| 実行要素 | R7RS Scheme での表現 | 設計上の要点 |
| :--- | :--- | :--- |
| **制御フロー（CFG）** | 基本ブロック → `letrec` 末尾呼出 | R7RS §3.5 の Proper Tail Calls 保証により、Wasm32（`170a_wasm_stackifier.scm`）のようなディスパッチループが不要。非既約 CFG も O(1) スタックで直接実行し、SSA ブロック引数とも 1 対 1 対応する。 |
| **レジスタ / 局所状態** | 固定長 `vector` レジスタファイル（＋ブロック引数） | レキシカル `set!` を一切使わないことで、Proteus 自己ホスティングサブセットでの再コンパイル互換性を維持。 |
| **メモリ空間** | 単一 R7RS `bytevector` リニアメモリ | `.rodata`/`.data`/`.bss`/`.tdata`/`.tbss`・スタック（`%sp`）・ヒープを単一 `bytevector` に配置（`src/vm/lir_interpreter.scm` と同モデル）。ポインタ演算・構造体・`union`・バイト別名を完全再現。 |
| **64-bit 整数演算** | R7RS 正確整数＋`u64`/`s64` マスク関数 | 符号付きオーバーフロー UB が発生しない。ビット演算（`and`/`ior`/`xor`/`shift`）は `(cond-expand (proteus ...) (else ...))` の純 R7RS シムで提供。 |
| **浮動小数点** | R7RS 非正確数＋IEEE-754 変換補助 | 8 バイト `bytevector` 経由の bitcast で `%f64-to-i64-bits` / `%i64-bits-to-f64` 等を厳密再現。 |
| **関数ポインタ** | 整数 ID → 手続き `vector` テーブル | `%code-ref` で関数 ID を返し、`%call-indirect` で `(vector-ref *fn-table* id)` を呼び出す。 |
| **`setjmp` / `longjmp`** | `call/cc`（脱出継続）＋ `%sp` 復元 | C99 非局所脱出を R7RS 標準の `call/cc` で簡潔・安全に実装する。 |
| **`_Thread_local` / `_Atomic`** | リニアメモリ TLS 領域 / 逐次 RMW | 単一スレッド R7RS で完全動作（`make-parameter` 対応処理系での将来スレッド拡張を妨げない構造）。 |
| **外部 libc 関数** | 内蔵純 Scheme シム | `src/vm/lir_interpreter.scm` の設計にならい、`printf` / `puts` / `putchar` / `malloc` / `free` / `memcpy` / `strlen` / `exit` 等をランタイムヘッダへ同梱（必要最小限のツリーシェイク対応を視野に入れる）。 |
| **`%inline-asm`** | Fail-Closed 拒否 | Wasm32 バックエンドと同様に `verify_backend_opcode_conformance.py` の明示 allowlist へ登録し、サイレント誤変換を防止する。 |

#### 出力イメージ（Tier 1）

```scheme
;; R7RS-small 準拠・レキシカル set! ゼロ・二項 +/* のみ
(define (fn_fib regs)
  (letrec
    ((bb_entry (lambda ()
       (if (< (vector-ref regs 1) 2)
           (bb_base)
           (bb_rec))))
     (bb_base (lambda ()
       (vector-set! regs 0 (vector-ref regs 1))
       (vector-ref regs 0)))
     (bb_rec (lambda ()
       ...)))
    (bb_entry)))
```

---

### 4. モジュール構成・ドライバ接続・SSOT 共有

既存 4 バックエンド（特に `src/backends/c/`）に揃え、責務分離された 3 ファイル構成で追加する。

- **新規モジュール (`src/backends/scheme/`)**:
  - `180a_scheme_runtime.scm`: R7RS-small ランタイムヘッダ（64-bit 演算・`cond-expand` ビット演算・リニアメモリ・IEEE-754・`call/cc` `setjmp`・libc シム）
  - `180b_scheme_isel.scm`: LIR 全 120 オペコード命令選択、`letrec` CFG 生成、識別子/文字列サニタイズ、並列コピー解決
  - `180_backend_scheme.scm`: `emit-scheme` オーケストレータ（スクリプト出力 / R7RS `define-library` 出力）
- **SSOT 共有資産**:
  - `src/backends/common/backend_driver.scm`（ブロックパラメータ管理・例外安全 `FuncAttr` 切替）
  - `src/backends/common/data_and_stubs.scm`（静的データ・TLS 区分出力）
  - `src/lir/lir_parallel_move.scm`（並列コピー解消）
- **ドライバ・ビルド統合**:
  - `src/driver/driver.scm` / `src/driver/c_driver.scm`: `--target=scheme`（および Phase S1.5 `[#1289]` で `--target=scheme-lib`、Phase S3 `[#1287]` で `--target=scheme-high`）。複数 C99 TU マージは既存の `--target=c` / `--target=vm` 経路を再利用。
  - `mk/sources.mk` / `mk/build.mk`: `BACKEND_SCHEME_PASSES` を新設。`WASM_CC_SRCS` 等の既存 Wasm バンドルサイズへ影響させないよう分離する。

---

### 5. セキュリティ脅威モデル（CWE）＆ 必須品質ゲート

#### 5.1 脅威と対策マトリクス

| CWE | 脅威 | 対策方針 |
| :--- | :--- | :--- |
| **CWE-94**（Code Injection） | ゲスト言語の識別子・文字列リテラル・シンボル名が出力 Scheme の構文を破壊／任意 S 式注入 | 全識別子を厳格なホワイトリスト文字集合＋一意プレフィックス（`fn_` / `bb_` / `g_`）へマングリングし、文字列リテラルは制御文字・`\`・`"` を完全エスケープする。 |
| **CWE-119 / CWE-125**（Buffer OOB） | C99 ポインタ不正による `bytevector` 範囲外アクセス | ランタイムシムの load/store で境界チェック（および NULL ページ `0..4095` 保護オプション）を実装し、オプトインでトラップ可能にする。 |
| **CWE-190**（Integer Wraparound） | 64-bit / 32-bit 境界での R7RS 多倍長整数との乖離 | すべての整数演算を `u64`/`s64` マスク関数経由で明示的に正規化し、シフト量もマスクする。 |
| **CWE-400**（Resource Exhaustion） | 巨大リニアメモリ確保や無限ループによるハング | デフォルトヒープ/スタック上限を明示定義し、必要に応じて燃料（fuel）制限や最大サイズ検証を導入する。 |
| **CWE-704**（Type/ABI Mismatch） | Polyglot 混在時の `(lang scheme)` / `(lang c99)` 呼出規約不整合 | `backend-with-fn-c-tu` / `FuncAttr` に基づく関数単位ディスパッチと、5-way 差動オラクル検証で一致を保証する。 |

#### 5.2 必須品質ゲート

- `scripts/verify_backend_opcode_conformance.py`: 第 5 バックエンド `"scheme"` を登録し、Fail-Closed 双方向ラチェット（`unexpected_missing == 0`, `stale_allowlist == 0`）を常時維持。
- **5-way クロスバックエンド差動オラクル**: `<lir-vm>` / x86-64 ELF64 / Portable C（GCC+Clang UBSan） / AArch64（QEMU） / **R7RS Scheme** の 5 エンジン間で stdout・終了コード 100% 一致。
- **既存回帰不変**: `make check_scheme_no_diff`（0 diff）、`make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make test_r7rs_traceability`、`./bootstrap.sh`（`stage2 == stage3`）。

---

### 6. 段階的実装ロードマップ（Phase S0〜S3）＆ Issue トレーサビリティ

| Phase | Issue | 主な成果物 | 完了指標 |
| :---: | :---: | :--- | :--- |
| **S0** | [Issue #1284](../issues/closed/1000-1499/1284-scheme-backend-s0-prototype-letrec-cfg-and-linear-memory.md) | プロトタイプ実装: `src/backends/scheme/` 3 分割骨格、`letrec` 末尾呼出 CFG、`bytevector` リニアメモリ、`--target=scheme` CLI | Scheme/C99 最小 E2E が Proteus VM/AOT 上で一致動作 |
| **S1** | [Issue #1285](../issues/closed/1000-1499/1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md) | LIR 全 120 オペコード網羅、`verify_backend_opcode_conformance.py` 登録、構造体/FP/fn-ptr/`call/cc` `setjmp`/TLS/libc シム/Polyglot | コンフォーマンスラチェット PASS & C99 中核回帰一致 |
| **S1.5** | [Issue #1289](../issues/closed/1000-1499/1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md) | `--target=scheme-lib`（Phase S3 から前倒し）: 外部 `.sld` 出力・隔離アリーナ（`proteus_ctx_t` モデル）・C ヘッダ由来イディオマティック R7RS ファサード自動生成 | 多重 `.sld` 共存・`lint_sexpr`・`.ubc`/`.ucng` キャッシュ・カーネル境界 PASS |
| **S2** | [Issue #1286](../issues/closed/1000-1499/1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md) | 5-way 差動オラクル統合・CI ゲート化、`C99 → Scheme → Proteus AOT/VM/Wasm` ラウンドトリップ、外部 R7RS 互換実証 | 24+ コーパス 5-way 100% 一致 & 外部処理系実行 PASS |
| **S3** | [Issue #1287](../issues/closed/1000-1499/1287-scheme-backend-s3-high-level-mode-and-playground-preview.md) | 高水準可読 `--target=scheme-high`、Browser Playground プレビュー連携 | プレビュー E2E・純粋関数高水準出力検証 PASS |

- 関連エコシステム拡張 Issue（外部 `.sld` ライブラリ層）: [Issue #1290](../issues/closed/1000-1499/1290-c-derived-sld-library-factory-pilot-and-governance-gates.md)（Route 1 量産パイロット＆供給網・カーネル境界ガバナンス）および [Issue #1292](../issues/closed/1000-1499/1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)（Route 1+2 統合 Dual-Mode `cond-expand` `.sld` 規約: 機能識別子 `proteus-native-ffi` と `lib/proteus/contrib/<name>.sld` ＋ `<name>/portable.sld` 2 層構造）。

---

## 6. バックエンド差分検証 ＆ 決定論性基盤

### 6.1 参照 VM（DSN-33-42）との連携によるフロントエンド／バックエンド分離検証

LIR 命令セットを直接解釈実行する純粋 Scheme 製 LIR 参照仮想マシン（`<lir-vm>`, `proteus/vm/lir_interpreter.scm`, Issue #834）の本体仕様は **[[DSN-33-42] Proteus LIR 実行可能形式意味論・参照 VM ＆ 翻訳検証アーキテクチャ設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)** に規定されている。本バックエンド層では、`DSN-33-42` の参照 VM を独立オラクルとして利用し、x86-64 コード生成の不具合とフロントエンド Lowering の不具合を完全に切り分ける。

### 6.2 Pass 160 Portable C バックエンドのセマンティクス同期 ＆ 差分ファジング (Issue #831)

- **セマンティクス完全同期**: Typed Machine LIR の全命令（符号なし演算、ビット幅切り詰め、オーバーフロー検知、構造体ポインタ演算）を `src/backends/c/160_backend_c.scm` に厳密実装し、x86-64 ネイティブコードと意味論を一致させる（C の未定義動作である符号付きオーバーフロー等は `uint64_t` キャスト等で回避する）。
- **C99/C11 互換出力と新命令同期**: Pass 160 は `--target=c` / `--target=c-lib` / `--target=wasm-via-c` 向けの依存ゼロ Portable C99/C11 互換出力を維持しつつ、C11 由来 LIR 命令（オーバーフロー・アトミック・アライメント・TLS・間接分岐、[Issue #1258](../issues/closed/1000-1499/1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md)・[#1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）に対して C11 標準構文または安全なポータブル展開を同期し、3 者差分検証での意味論一致を保証する。
- **差分ファジングハーネス (K3)**: ランダム生成または実アプリケーション由来の型付き LIR プログラムを「Reference VM（Issue #834）」「Pass 140 x86-64 ネイティブ実行」「Pass 160 Portable C（GCC/Clang コンパイル実行）」の 3 者で実行し、終了コード・出力・最終状態をビット単位で突合する。

### 6.3 出力の決定論性検証

同一の LIR モジュールから Pass 140 / 144a / 144 が生成する ELF64 オブジェクトファイルおよびバイナリは、タイムスタンプやメモリ番地の非決定性に依存せず、SHA-256 ハッシュレベルで 100% 再現可能（Deterministic）であることを保証する。

### 6.4 4 系統クロスバックエンド差動オラクル ＆ CI ゲート統合（Phase B4）

Phase B4（[Issue #1276](../issues/closed/1000-1499/1276-backend-b4-cross-backend-4way-differential-oracle-and-ci-gate.md)）では、同一の Scheme・C99・混在 Polyglot LIR コーパスを **LIR 参照 VM（`<lir-vm>`, [[DSN-33-42]](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)）・x86-64 ELF64・Portable C（GCC/Clang + `-fsanitize=undefined`）・AArch64（`qemu-aarch64`）** の 4 系統で一括実行し、stdout と終了コードの一致を検証する。本ハーネスと AArch64 単体/ELF E2E スイートを `.github/workflows/ci.yml` の必須ジョブへ統合し、バックエンド間の継続的パリティを担保する。

---

## 7. バックエンド関連 Issue トレーサビリティマトリクス

| Issue ID | 概要 | 対応章節 | ステータス |
| :---: | :--- | :---: | :---: |
| **#826** | Typed Machine LIR (`i8..i64, f32, f64, ptr`) 導入 | §2.1 | Closed |
| **#827** | Pass 132 Braun SSA 任意 CFG (`goto`/`switch`) 対応 | §4.1 | Closed |
| **#828** | オーバーフロー検知算術 ＆ 符号なし LIR オペコード | §2.3 | Closed |
| **#829** | 呼出規約多重化（SysV AMD64 ABI vs Scheme Fast） | §3.2 | Closed |
| **#830** | 複数 ELF セクション (`.text/.rodata/.data/.bss`) ＆ 再配置 | §5.2 | Closed |
| **#831** | Pass 160 C バックエンド同期 ＆ 差分ファジング | §6.2 | Closed |
| **#834** | 純粋 Scheme 製 LIR 参照仮想マシン (Reference VM) | §6.1 | Closed |
| **#835** | Core Machine LIR と Managed Dialect の直交分離 | §2.2 | Closed |
| **#836** | `define-value-repr` 値表現・ボクシングのプラグイン化 | §3.1 | Closed |
| **#838** | レジスタ制約付き `%inline-asm` の LIR 統合 | §2.4 | Closed |
| **#839** | LIR シリアライズ (`.sbi` 拡張 / LTO) | §4.3 | Closed |
| **#840** | PassManager 解析キャッシュ自動無効化・再計算 | §4.2 | Closed |
| **#889** | `L-Residual-ANF` $\to$ LIR 降格ブリッジ | §5.3 | Closed |
| **#890** | `freeze-serialize-to-rodata` ＆ `.rodata` リンカ配線 | §5.3 | Closed |
| **#1244** | [Gauche Phase G5: `-fPIC`（`GOTPCREL`）・`-shared` ＆ `libgauche-0.98.so` / `ext/*.so`](../issues/closed/1000-1499/1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md) | §5.2, §5.4 | Closed |
| **#1256** | [CPython 3.12 Phase P0: C11 ベースライン実測・ギャップ台帳化（`DSN-33-49`）](../issues/closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md) | §5.4 | Closed |
| **#1257** | [CPython 3.12 Phase P1: C11 中核構文・意味解析拡張（`_Alignas` 過大整列含む）](../issues/closed/1000-1499/1257-cpython-phase-p1-c11-core-syntax-and-semantics.md) | §5.4 | Closed |
| **#1258** | [CPython 3.12 Phase P2: GNU ビルトイン・`_Atomic` 暗黙 RMW 降下・ドライバ互換拡張](../issues/closed/1000-1499/1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md) | §5.4, §6.2 | Closed |
| **#1259** | [CPython 3.12 Phase P3: コア `libpython` ＆ `python` 実行ファイルビルド・基本回帰実証](../issues/closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md) | §5.4 | Closed |
| **#1260** | [CPython 3.12 Phase P4: 動的拡張 `.so`・ELF TLS・Computed Goto 実装と性能実証](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md) | §5.2, §5.4, §6.2 | Closed |
| **#1269** | [Polyglot Interop Phase F0-b: LIR・バックエンドの `c99?`/`c-tu` 関数単位ディスパッチ化](../issues/closed/1000-1499/1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md) | §5.5 | Closed |
| **#1272** | [Backend Phase B0: `make test_c` `remainder` 破損修正 ＆ LIR オペコード網羅契約ゲート](../issues/closed/1000-1499/1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md) | §5.5, §6.2 | Closed |
| **#1273** | [Backend Phase B1: `src/backends/common/` 共通ドライバ・並列コピー・データ／スタブ SSOT 抽出](../issues/closed/1000-1499/1273-backend-b1-extract-shared-common-driver-parallel-copy-and-data-stubs.md) | §5.5 | Closed |
| **#1274** | [Backend Phase B2: Portable C バックエンド 4 分割・C99 メタ句対応 ＆ UBSan 差動検証強化](../issues/closed/1000-1499/1274-backend-b2-modularize-portable-c-backend-meta-clauses-and-ubsan-diff.md) | §5.5, §6.2 | Closed |
| **#1275** | [Backend Phase B3: AArch64 `L_asm_aarch64` 構造化・欠落 C99 命令補完 ＆ Peephole 導入](../issues/closed/1000-1499/1275-backend-b3-aarch64-structured-l-asm-pipeline-c99-opcodes-and-peephole.md) | §5.5 | Closed |
| **#1276** | [Backend Phase B4: 4 系統クロスバックエンド差動オラクル ＆ CI 常設化](../issues/closed/1000-1499/1276-backend-b4-cross-backend-4way-differential-oracle-and-ci-gate.md) | §5.5, §6.4 | Closed |
| **#1284** | [Scheme Backend Phase S0（プロトタイプ）: `src/backends/scheme/` 3 分割・`letrec` CFG・`bytevector` リニアメモリ](../issues/closed/1000-1499/1284-scheme-backend-s0-prototype-letrec-cfg-and-linear-memory.md) | §5.6 | Closed |
| **#1285** | [Scheme Backend Phase S1: 全 120 LIR オペコード網羅・C99 フル互換・Polyglot 混在](../issues/closed/1000-1499/1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md) | §5.6 | Closed |
| **#1289** | [Scheme Backend Phase S1.5: `--target=scheme-lib` 外部 `.sld` 出力・隔離アリーナ・イディオマティックファサード](../issues/closed/1000-1499/1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md) | §5.6 | Closed (2026-12-27) |
| **#1286** | [Scheme Backend Phase S2: 5-way 差動オラクル統合・ラウンドトリップ・外部 R7RS 実証](../issues/closed/1000-1499/1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md) | §5.6, §6.4 | Closed |
| **#1287** | [Scheme Backend Phase S3: 高水準 `--target=scheme-high` ＆ Playground プレビュー](../issues/closed/1000-1499/1287-scheme-backend-s3-high-level-mode-and-playground-preview.md) | §5.6 | Closed (2026-12-27) |
| **#1290** | [C 由来外部 `.sld` ライブラリ量産パイプライン（Route 1）パイロット＆ガバナンスゲート](../issues/closed/1000-1499/1290-c-derived-sld-library-factory-pilot-and-governance-gates.md) | §5.6 | Closed (2026-12-27) |
| **#1292** | [Dual-Mode `cond-expand` 外部 `.sld` 規約（`proteus-native-ffi` / ネイティブ LTO / `<name>/portable.sld` 透過切替）](../issues/closed/1000-1499/1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md) | §5.6 | Closed (2026-12-27) |
| **#1297** | [最適化基盤 Phase O1: 6 大モノリス Pass の Nanopass / Picopass / Femtopass 物理分割](../issues/closed/1000-1499/1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md) | §4.1, §5.5 | Closed |
| **#1298** | [最適化基盤 Phase O2: MIR 有界 e-graph・C99 ローカル SRA・MIR 共通インライン＆選択的 1-CFA](../issues/closed/1000-1499/1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md) | §4.1 | Closed |
| **#1299** | [最適化基盤 Phase O3: 静的一意性解析・GC 互換限定 FBIP ＆ スコープリージョン推論](../issues/closed/1000-1499/1299-opt-o3-static-uniqueness-fbip-and-region-inference.md) | §3.1, §4.1 | Closed |
| **#1300** | [最適化基盤 Phase O4: MIR 汎用ループ展開 ＆ 基本ブロック内 SLP 自動ベクトル化（SSE2/NEON）](../issues/closed/1000-1499/1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md) | §2.1, §4.1 | Closed |
| **#1301** | [最適化基盤 Phase O5: 選択的 Graph Coloring・DAG 命令スケジューリング＆宣言的 Peephole + Axiom](../issues/closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md) | §4.1, §5.5 | Closed |
| **#1308 / #1309** | 出力 DCE Phase 1–2（[共通 LIR BFS ＆ Scheme Tree-Shaking](../issues/closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md) / [C99・x86-64・AArch64 スタブ Tree-Shaking](../issues/closed/1000-1499/1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)） | §5.7 (→ [DSN-33-15](DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)) | Closed |
| **#1330** | [AArch64 バックエンド機能・最適化パリティ強化（`-fPIC` / `.so` / ELF TLS / 宣言的 Peephole / NEON）](../issues/closed/1000-1499/1330-aarch64-backend-parity-fpic-tls-peephole-and-neon.md) | §5.5 | Closed |
| **#1331** | [Portable C バックエンドのマルチ OS 対応（型付き `%osal-*` LIR・`kqueue`/`Winsock2`・3-OS CI）](../issues/closed/1000-1499/1331-portable-c-backend-multi-os-typed-osal-kqueue-winsock2.md) | §5.5 | Closed |
| **#1335** | [データ並列 GPU カーネル方言 `L_gpu_kernel` と PTX（CUDA）/ WGSL（WebGPU）二正面バックエンド](../issues/closed/1000-1499/1335-gpu-kernel-dialect-ptx-cuda-and-wgsl-webgpu-backend.md) | §5.7 | Open |
| **#1349–#1355** | 出力 DCE Phase 3（[定数/範囲スローパス除去 #1349](../issues/closed/1000-1499/1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)・[CFG 簡約 #1350](../issues/closed/1000-1499/1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md)・[メモリ非使用ゼロヒープ #1351](../issues/closed/1000-1499/1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md)・[`fregs`/`flags` 圧縮 #1352](../issues/closed/1000-1499/1352-dce-phase3-unused-fregs-flags-and-live-register-compaction.md)・[`scm-cc?`/戻り値特化 #1353](../issues/closed/1000-1499/1353-dce-phase3-runtime-helper-specialization-scm-cc-and-return-type-decode.md)・[Pass 135 不動点反復 #1354](../issues/closed/1000-1499/1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md)・[5 バックエンドサイズ/BB ラチェット #1355](../issues/closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)） | §5.7 (→ [DSN-33-15](DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)) | Closed |
| **#1370** | [`bitwise-arithmetic-shift` の LIR 直接シフト命令（`shl`/`shr`/`sar`）インライン化](../issues/closed/1000-1499/1370-perf-inline-bitwise-arithmetic-shift-for-vm-warm-startup.md) | §4.1 | Closed |
| **#1378** | [ネイティブバイナリ・コードサイズ圧縮（スローパス共有トランポリン・ループ限定 `.p2align`・32-bit 短縮即値・`strip`）](../issues/closed/1000-1499/1378-size-slowpath-trampoline-outlining-p2align-and-short-imm-encoding.md) | §5.2, §5.5 | Closed |

---

### 5.7 次世代バックエンド拡張（GPU `L_gpu_kernel`）＆ 出力 DCE（SSOT 委譲）

- **GPU アクセラレータバックエンド（[#1335](../issues/closed/1000-1499/1335-gpu-kernel-dialect-ptx-cuda-and-wgsl-webgpu-backend.md)）**: Phase O3（非エスケープ・静的領域証明）および Phase O4（ループ／ベクトル非エイリアス証明）を通過した純粋データ並列サブセットを **`L_gpu_kernel`**（`global`/`shared`/`local` メモリ空間・バリア明示）へ分離し、テキスト直接出力による **PTX（`nvcc` 非依存 CUDA）** と **WGSL（ベンダー中立・WebGPU Playground ライブ実行対応）** の二正面へ展開する。
- **デッドコード除去（DCE）・出力ツリーシェイキング（SSOT 委譲）**: Pass 135 有界不動点 LIR DCE、全 5 バックエンドのランタイム Tree-Shaking・特化（`#1308`, `#1309`, `#1349`–`#1355`）、および次世代 3 層複合 DCE 設計（`#1402`–`#1404`）の正本仕様は、独立設計書 **[[DSN-33-15] デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)** を参照すること。
