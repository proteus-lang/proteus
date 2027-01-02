# [DSN-33-22] 言語ワークベンチ ＆ Direct Cogen 設計書（PEG・DSL コンパイラ自動生成・AI 修復ループ）
## 〜 単一の小さな評価器定義と PEG 文法から、構文解析器・検証付きネイティブ/Wasm/共有ライブラリ `<dsl>c` コンパイラ・DWARF デバッグマップ・AI 自律修復閉ループを自動合成するメタ言語工学基盤 〜

- **文書番号**: `DSN-33-22` *(旧 `DSN-33-04` / 旧 `DSN-33-25` 検証付きワークベンチ＆AI 閉ループ統合)*
- **上位文書**: [[DSN-33] PROTEUS 包括設計仕様書: S式メタコンパイラ基盤 ＆ 多重バックエンドトランスレーションアーキテクチャ](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連個別仕様書**: 
  - [[DSN-33-11] Proteus 多言語フロントエンド（C99/Scheme）共通基盤 ＆ 構文・意味解析・CTFE アーキテクチャ設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [[DSN-33-12] Proteus 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [[DSN-33-13] Proteus 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重バックエンド（x86-64 / Portable C / ELF リンカ / 参照 VM）アーキテクチャ設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-14] Proteus 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [[DSN-33-21] Proteus ステージ多相メタコンパイラ ＆ 二村射影フラクタル実行基盤設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-23] Proteus 内因的メタトレーシング JIT アーキテクチャ包括設計書](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
  - [[DSN-33-25] Proteus 検証付きメタコンパイラ＆言語ワークベンチ統合アーキテクチャ設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [[DSN-33-43] Proteus 3方式統合・二村射影 Scheme インタプリタ自動生成・双対導出 ＆ メタ循環統合アーキテクチャ設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-31] Proteus Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証アーキテクチャ設計書](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)
  - [[DSN-33-41] ILisp・Proteus AOT・Proteus JIT 3種実行系 継続的性能評価・ベンチマーク基盤設計書](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
- **文書ステータス**: `APPROVED / ARCHITECTURE-BLUEPRINT`
- **対象サブシステム**:
  - `workbench/` (Language Workbench コア基盤: オブジェクトモデル、パーサー合成、Direct Cogen)
  - `proteus/compiler/` (`eval_in_language.scm`, `bta_lattice.scm`, `stage_poly_lower.scm`, `cogen.scm`)
  - `proteus/frontend/` (PEG パーサーマクロ、EBNF 文法定義マクロ、CST to AST トランスレータ)
  - `proteus/runtime/` (ゲスト言語フレーム、NaN-boxing 値モデル、Dual Source Span DWARF エミッタ)
  - `proteus/jit/` (ゲスト言語 JIT ガード、ホットループプロファイラ、OSR トランポリン)
- **関連設計書**:
  - **[DSN-25]** Pure Python Packrat PEG Parser Engine *(前身リファレンス設計)*
  - [[DSN-31] ILisp R7RS Core Architecture Specification](DSN-31-ilisp_r7rs_intelligence_lisp_architecture_specification.md)
  - [[DSN-32] AILisp Agent Lisp Architecture Specification](DSN-32-ailisp_agent_lisp_architecture_specification.md)
  - [[DSN-37] Synapse Dual-Plane Concurrent Runtime Architecture](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
- **【主査・報告】 IT Specialist (Programming Languages & Compilers / PLC), Systems Architect (SA), Software Development (SWD)**
- **【共同主査】 Project Manager (PM), Information Security Specialist (SEC), Software Quality Assurance Specialist (QA), Systems Auditor (AUD)**
- **【参画・協調】 16 大専門エージェント全員 (PM, SEC, SA, QA, DBA, NET, NLP, STR, SM, EMB, AUD, DES, EDU, SWD, APS, PLC)**

---

## 体系目次

- [1. エグゼクティブサマリー ＆ 設計哲学](#1-エグゼクティブサマリー--設計哲学)
  - [1.1 背景：二村射影タワー崩壊の達成と「実用言語ワークベンチ」の未踏課題](#11-背景二村射影タワー崩壊の達成と実用言語ワークベンチの未踏課題)
  - [1.2 コアコンセプト：「Interpreter as the Single Source of Truth」の昇華](#12-コアコンセプトinterpreter-as-the-single-source-of-truthの昇華)
  - [1.3 DSN-33 サブ仕様書体系における責務境界マトリクス](#13-dsn-33-サブ仕様書体系における責務境界マトリクス)
- [2. ゲスト言語オブジェクトモデル ＆ ランタイムフレーム抽象](#2-ゲスト言語オブジェクトモデル--ランタイムフレーム抽象)
  - [2.1 課題：連想リスト環境と動的割付のオーバーヘッド](#21-課題連想リスト環境と動的割付のオーバーヘッド)
  - [2.2 ゲストスタックフレーム抽象（Frame Descriptor / Local Slots）](#22-ゲストスタックフレーム抽象frame-descriptor--local-slots)
  - [2.3 動的型タグ表現と NaN-boxing / Tagged Pointer 最適化](#23-動的型タグ表現と-nan-boxing--tagged-pointer-最適化)
  - [2.4 レコード・オブジェクト・ヒープ割り当てのメタ記述](#24-レコードオブジェクトヒープ割り当てのメタ記述)
  - [2.5 環境探索（Lookup）のコンパイル時静的オフセット平坦化](#25-環境探索lookupのコンパイル時静的オフセット平坦化)
- [3. 構文解析フロントエンド（PEG / Packrat）のゼロコスト自動合成](#3-構文解析フロントエンドpeg--packratのゼロコスト自動合成)
  - [3.1 DSN-25 PEG エンジンの Scheme/Proteus 移植と Stage-Now 融合](#31-dsn-25-peg-エンジンの-schemeproteus-移植と-stage-now-融合)
  - [3.2 文法規則 DSL（`define-grammar`）から直接走査コードへの部分評価](#32-文法規則-dsldefine-grammarから直接走査コードへの部分評価)
  - [3.3 中間 AST 割付の完全消去（Stream / CPS 構文解析とセマンティクスの直結）](#33-中間-ast-割付の完全消去stream--cps-構文解析とセマンティクスの直結)
- [4. 第2二村射影（Direct Cogen）によるスタンドアロン CLI コンパイラ自動生成](#4-第2二村射影direct-cogenによるスタンドアロン-cli-コンパイラ自動生成)
  - [4.1 Direct Cogen の数学的定式化と Picopass 形式化](#41-direct-cogen-の数学的定式化と-picopass-形式化)
  - [4.2 `proteus-cogen` ドライバ：インタプリタ定義から単一バイナリ CLI の出力](#42-proteus-cogen-ドライバインタプリタ定義から単一バイナリ-cli-の出力)
  - [4.3 ELF64 `.rodata` 埋め込みによる 0ms 起動・自己完結バイナリ（Self-Contained Executable）](#43-elf64-rodata-埋め込みによる-0ms-起動自己完結バイナリself-contained-executable)
- [5. ゲスト言語レベルのデバッグ透過性（Dual Source Span $\to$ DWARF/GDB）](#5-ゲスト言語レベルのデバッグ透過性dual-source-span-to-dwarfgdb)
  - [5.1 二重ソース位置情報（Dual Span: Interp Span vs Guest Span）の伝播規約](#51-二重ソース位置情報dual-span-interp-span-vs-guest-spanの伝播規約)
  - [5.2 ELF/DWARF `.debug_line` / `.debug_info` へのゲスト言語ファイル名・行番号バインディング](#52-elfdwarf-debug_line--debug_info-へのゲスト言語ファイル名行番号バインディング)
  - [5.3 クラッシュ・実行時例外時のゲスト言語スタックトレース自動復元（Stack Unwinding）](#53-クラッシュ実行時例外時のゲスト言語スタックトレース自動復元stack-unwinding)
- [6. メタトレーシング JIT（DSN-33-23）およびベアメタル（DSN-33-31）との協調](#6-メタトレーシング-jitdsn-33-05およびベアメタルdsn-33-07との協調)
  - [6.1 インタプリタへの `@loop-header` / `@guard` アノテーションによる JIT 自動有効化](#61-インタプリタへの-loop-header--guard-アノテーションによる-jit-自動有効化)
  - [6.2 Zero-libc ベアメタル環境（DSN-33-31）へのスタンドアロン DSL ランタイム配備](#62-zero-libc-ベアメタル環境dsn-33-07へのスタンドアロン-dsl-ランタイム配備)
- [7. リファレンス実装仕様（DSL 事例: セキュリティ CTI フィルタ言語 `cti-ql` の自動生成）](#7-リファレンス実装仕様dsl-事例-セキュリティ-cti-フィルタ言語-cti-ql-の自動生成)
  - [7.1 文法定義・オブジェクトモデル・評価器定義の完全なコード例](#71-文法定義オブジェクトモデル評価器定義の完全なコード例)
  - [7.2 第1二村射影（AOT コンパイル）、第2二村射影（`cti-qlc` コンパイラ生成）の実証フロー](#72-第1二村射影aot-コンパイル第2二村射影cti-qlc-コンパイラ生成の実証フロー)
- [8. 移行計画・品質ゲート・DoD（Definition of Done）](#8-移行計画品質ゲートdoddefinition-of-done)

---

## 1. エグゼクティブサマリー ＆ 設計哲学

### 1.1 背景：二村射影タワー崩壊の達成と「実用言語ワークベンチ」の未踏課題
[[DSN-33-21]](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) において、ステージ多相評価器（`eval-in-stage`）、オフライン BTA 4値束（Lattice）、Middle-End LIR ブリッジ、および ELF `.rodata` シリアライザが完成した。これにより、S式で記述されたインタプリタ（`eval-guest`）にソーススクリプト（AST）を与えることで、中間ディスパッチループを平坦化（Tower Collapse）し、ネイティブ x86-64 機械語バイナリを出力する第1二村射影が完全に動作可能となった。

しかし、実用的なドメイン特化言語（DSL）や新言語を開発・運用するエンジニアリング現場においては、単に「S式評価器を平坦化できる」だけでは不十分であり、以下の **5 つの構造的断絶** が存在していた：

```mermaid
graph TD
    subgraph "Current State (DSN-33-21)"
        Int["Interpreter in Scheme<br/>(S-expression AST only)"]
        Fut1["1st Futamura Projection<br/>(Stage-Poly Tower Collapse)"]
        ELF["Native ELF Binary"]
        Int --> Fut1 --> ELF
    end

    subgraph "Language Workbench Gaps (To be solved by DSN-33-22)"
        G1["Gap 1: Non-S-expression Syntax<br/>(Missing PEG Parser Generator)"]
        G2["Gap 2: Inefficient Runtime Env<br/>(Alists & Dynamic Allocations)"]
        G3["Gap 3: Missing Standalone Compiler CLI<br/>(Need 2nd Futamura / Direct Cogen)"]
        G4["Gap 4: Opaque Debugging<br/>(Lost Guest Source Line/File in DWARF)"]
        G5["Gap 5: No JIT Bridge<br/>(AOT or Pure Interpret Only)"]
    end

    Int -.-> G1
    Int -.-> G2
    Fut1 -.-> G3
    ELF -.-> G4
    Int -.-> G5
```

本設計書（DSN-33-22）は、これらの断絶を埋め、開発者が**「文法規則」「オブジェクトモデル」「評価器意味論」の 3 点を定義するだけで、完全な AOT コンパイラ CLI、DWARF ソースデバッガ、高速 JIT 実行系を自動的に獲得できる言語ワークベンチ（Language Workbench）**の包括的設計を規定する。

### 1.2 コアコンセプト：「Interpreter as the Single Source of Truth」の昇華
従来の言語開発では、以下の構成要素を個別に手動実装・二重保守する必要があった：
1. **言語仕様書**（ドキュメント）
2. **参照インタプリタ**（プロトタイプ用）
3. **AST 定義とパーサー**（Yacc / Lex / ANTLR）
4. **バイトコードコンパイラ / JIT コンパイラ**（高速実行用）
5. **デバッガ・プロファイラ連携コード**（DWARF / GDB 拡張）

Proteus 言語ワークベンチでは、二村射影の数理的性質を極限まで押し広げ、**「単一の小さな評価器（Interpreter）と文法規則こそが、全てのコンポーネントの唯一の真実（Single Source of Truth: SSOT）である」** という哲学を貫徹する。

$$\begin{aligned}
\mathrm{Parser}(\mathrm{SourceText}) &= \mathrm{mix}(\mathrm{PEG\_Engine}, \mathrm{GrammarRule})(\mathrm{SourceText}) \\
\mathrm{Compiler}(\mathrm{SourceText}) &= \mathrm{mix}(\mathrm{mix}, \mathrm{Interpreter})(\mathrm{GrammarRule})(\mathrm{SourceText}) \\
\mathrm{DebuggerMap} &= \mathrm{DualSpanExtract}(\mathrm{Interpreter}, \mathrm{SourceText}) \\
\mathrm{JIT\_Engine} &= \mathrm{AutoInstrument}(\mathrm{Interpreter})
\end{aligned}$$

### 1.3 DSN-33 サブ仕様書体系における責務境界マトリクス

| 仕様書番号 | 文書名 | 責務・提供レイヤー | DSN-33-22 との結合点 |
| :--- | :--- | :--- | :--- |
| **[[DSN-33]](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)** | 包括設計仕様書 | 全体アーキテクチャ統括・セルフホスト統御 | 最上位ガバナンスと共通 ABI |
| **[[DSN-33-11]](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)** | 多言語フロントエンド基盤 | Span・Binding ID・CTFE・Diagnostic | Dual Source Span や診断基盤を共通利用 |
| **[[DSN-33-12]](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)** | パス融合 ＆ DAG 最適化 | Nanopass / Picopass 変換基盤 | 構文解析器・Cogen 展開時の局所ルール適用 |
| **[[DSN-33-13]](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)** | 型付き機械語 LIR ＆ バックエンド | Core/Managed LIR・ABI・ELF 生成 | 生成された残余コードの LIR 注入 ＆ 値表現共有 |
| **[[DSN-33-21]](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)** | ステージ多相 ＆ 二村射影 | `eval-in-stage`・4値 BTA 束 | 部分評価・残余化コアエンジンとして利用 |
| **[[DSN-33-22]](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)** | **言語ワークベンチ (本書)** | **オブジェクトモデル・PEG合成・Cogen CLI・デバッグ透過性** | **本仕様（メタ言語開発環境）** |
| **[[DSN-33-23]](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)** | メタトレーシング JIT | ホットパス検出・OSR・トレース実行 | インタプリタ評価ループへの動的トレース自動注入 |
| **[[DSN-33-31]](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)** | Zero-libc ベアメタル | libc 完全排除・Linux Raw Syscall | 生成バイナリの極小・自立展開基盤 |
| **[[DSN-33-44]](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)** | Lua (C 言語実装) コンパイル実証 | C99 経由 Lua 5.x・musl ビルド | C 言語ターゲットでの実システムコンパイル検証 |
| **[[DSN-33-41]](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)** | 継続的性能ベンチマーク | 3種実行系の自動性能測定・回帰検出 | 生成された言語処理系のスループット評価 |

---

## 2. ゲスト言語オブジェクトモデル ＆ ランタイムフレーム抽象

### 2.1 課題：連想リスト環境と動的割付のオーバーヘッド
ナイーブなインタプリタは、変数束縛を連想リスト `((x . 10) (y . 20))` としてヒープ上に保持し、変数参照のたびに線形探索（`assq`）を行う。部分評価器にこれをそのまま通すと、静的に解決できない動的スコープや再帰呼び出しにおいて、残余コード内に大量のリスト操作・ペアアロケーションが残存し、ネイティブバイナリとしての性能が著しく低下する。

### 2.2 ゲストスタックフレーム抽象（Frame Descriptor / Local Slots）
Proteus 言語ワークベンチは、GraalVM/Truffle の `FrameDescriptor` に着想を得た**静的スタックフレーム記述子**を提供する。

```scheme
;;; ゲスト言語フレーム記述子
(define-record-type <guest-frame-descriptor>
  (make-guest-frame-descriptor num-slots slot-names slot-types escape-mask)
  guest-frame-descriptor?
  (num-slots   gfd-num-slots)    ; スロット総数 (Fixnum)
  (slot-names  gfd-slot-names)   ; 変数名リスト (List of Symbols)
  (slot-types  gfd-slot-types)   ; 静的型ヒント (Vector of Types)
  (escape-mask gfd-escape-mask)) ; エスケープフラグ (クロージャ捕獲されるスロット)
```

1. **静的インデックス解決（Static Slot Lowering）**:
   スコープ解析（Nanopass Pass 100 相当）により、ゲスト言語の変数参照は連想リストの `lookup(name, env)` から、ゼロコストな配列インデックス参照 `frame-ref(frame, slot_idx)` へと降格される。
2. **残余 LIR への直接マッピング**:
   エスケープしないローカル変数は、残余 LIR レベルで仮想レジスタ（Virtual Registers）に直接マッピングされ、x86-64 の汎用レジスタ（`rax`, `rcx`, `rdx`, `rbx`, `rsi`, `rdi` 等）に割り当てられる。

### 2.3 動的型タグ表現と NaN-boxing / Tagged Pointer 最適化
ゲスト言語が動的型付き言語（Python, Ruby, JavaScript 風）の場合、ワークベンチはターゲットアーキテクチャに最適化された 2 種類の型表現モジュールを提供する：

1. **ポインタタギング（Tagged Pointers / 3-bit Tagging）**:
   - `000`: Fixnum (61-bit 符号付き整数、1ビット右シフト)
   - `001`: Pair / Cons cell
   - `010`: Symbol / Interned string
   - `011`: Guest Closure
   - `100`: Vector / Array
   - `101`: Guest Object Instance
   - `110`: Flonum (ヒープ確保浮動小数点数)
   - `111`: 特殊値 (`#f`, `#t`, `nil`, `undefined`)
2. **NaN-boxing（IEEE-754 64-bit 浮動小数点数埋め込み）**:
   64ビットの非正規化 NaN 空間の上位 16 ビットをタグ領域とし、下位 48 ビットにポインタまたは 32 ビット整数を格納する。これにより、浮動小数点数演算をアンボックス化し、メモリフットプリントを半減させる。

### 2.4 レコード・オブジェクト・ヒープ割り当てのメタ記述
ユーザーはマクロ `define-guest-object` を用いて、ゲスト言語のオブジェクトレイアウトを宣言的に定義する：

```scheme
(define-guest-object <security-event>
  (timestamp  :uint64)
  (source-ip  :ipv4-addr)
  (threat-sig :symbol)
  (severity   :fixnum))
```

この定義から、BTA 束推論器は各フィールドのオフセット計算を完全にコンパイル時（`Now` 辞書）で畳み込み、実行時には単一のメモリロード命令 `mov rax, [rdi + 8]` を出力する。

---

## 3. 構文解析フロントエンド（PEG / Packrat）のゼロコスト自動合成

### 3.1 DSN-25 PEG エンジンの Scheme/Proteus 移植と Stage-Now 融合
**[DSN-25]** において確立された Pure Packrat PEG 構文解析アルゴリズムを、Pure Scheme / Proteus マクロ体系へ移植する。
構文解析処理は、部分評価器の視点からは**「静的な文法規則文字列」と「動的な入力ソーステキスト」を入力とするインタプリタ**に他ならない。

$$\mathrm{ParsedAST} = \mathrm{eval\_peg}(\mathrm{GrammarRules}, \mathrm{SourceText})$$

文法規則（`GrammarRules`）が静的（`Now`）である場合、第1二村射影によって PEG インタプリタのディスパッチとルール走査は完全にコンパイル時展開され、**手書きの再帰下降パーサーと等価な高速ネイティブ機械語**へと自動変換される。

> [!NOTE]
> **Token-Stream Packrat PEG ランタイム実装済み（Issue #1461）**: 文字ストリーム専用の `src/peg/runtime.scm` に並列して、`<peg-token>` ベクタ入力・Warth 直接／間接左再帰・Cut・Soft Keyword・CWE-400/117 ガードを備えた [`src/peg/token_runtime.scm`](../../src/peg/token_runtime.scm) を実装済み（[Issue #1461](../issues/closed/1000-1499/1461-python-3-12-frontend-preparation-token-peg-tokenizer-ast-legb.md)）。Python 3.12 のようなオフサイドルール／トークン化言語（[[DSN-33-11 §4.5]](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md#45-python-312-フロントエンド--専用バイトコード-vm-アーキテクチャphase-py0vm-0vm-5py1)）を受け入れる基盤として機能する。なお、`emit_scheme.scm` トークンモード出力は [Issue #1467](../issues/1467-python-3-12-full-peg-grammar-token-emitter-and-ast-diff-oracle.md)、ステージ多相 Python 3.12 VM / Direct Cogen（`py312c` 導出）は [Issue #1466](../issues/1466-python-3-12-vm-meta-tracing-jit-inline-cache-and-direct-cogen.md) で反映予定。

### 3.2 文法規則 DSL（`define-grammar`）から直接走査コードへの部分評価
開発者は以下の宣言的 DSL で文法を記述する：

```scheme
(define-grammar cti-query-grammar
  (start rule-expr)
  (rules
    (rule-expr     (seq rule-term (* (seq (alt "OR" "or") rule-term))))
    (rule-term     (seq rule-factor (* (seq (alt "AND" "and") rule-factor))))
    (rule-factor   (alt rule-predicate (seq "(" rule-expr ")")))
    (rule-predicate (seq ident op-cmp literal))
    (ident         (+ (range #\a #\z)))
    (op-cmp        (alt "==" "!=" ">=" "<=" ">" "<"))
    (literal       (alt string-lit num-lit))))
```

`stage-poly-lower` はこの文法定義を走査し、終端記号の先頭文字による $O(1)$ ディスパッチ表、および Packrat メモ化テーブルアクセスコードを自動インライン化する。

### 3.3 中間 AST 割付の完全消去（Stream / CPS 構文解析とセマンティクスの直結）
従来のパイプラインでは、「構文解析 $\to$ AST 木構築 $\to$ 評価器走査」という手順を踏むため、AST ノードのヒープ確保と GC 負荷がボトルネックとなる。
Proteus 言語ワークベンチでは、構文解析ルールに意味論アクション（Semantic Actions）を CPS（継続渡しスタイル）で直結する：

```mermaid
graph LR
    Source["ソース文字列<br/>(Stream)"] -->|ゼロコピー走査| Matcher["PEG 照合器<br/>(Stage-Now)"]
    Matcher -->|中間ASTを割付せず| Semantics["評価器意味論<br/>(Stage-Poly Lower)"]
    Semantics -->|直接機械語へ| LIR["残余 LIR / Native Code"]
```

構文解析時に AST オブジェクトを一切ヒープに確保せず、構文一致と同時に残余 LIR 命令を直接アペンドすることで、コンパイル速度とメモリ効率を極限まで高める。

---

## 4. 第2二村射影（Direct Cogen）によるスタンドアロン CLI コンパイラ自動生成

### 4.1 Direct Cogen の数学的定式化と Picopass 形式化
二村射影の理論において、第2二村射影は部分評価器自身を特殊化してコンパイラを得る：

$$\mathrm{Compiler} = \mathrm{mix}(\mathrm{mix}, \mathrm{Interpreter})$$

しかし、部分評価器 $\mathrm{mix}$ は巨大かつ複雑であり、自己特殊化は極めて繊細な BTA 注釈を必要とする。
Proteus ワークベンチでは、[[DSN-33-12]](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) の Picopass 合成技術と [[DSN-33-21]](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) の辞書渡しプロトコルを活用し、**決定論的 Direct Cogen 展開器** を構築する。

```scheme
;;; Direct Cogen: 評価器 AST からコンパイラ AST を導出する高階変換
(define (derive-cogen-compiler interp-ast)
  (let* ((bta-annotated (bta-hybrid-analyze interp-ast))
         (compiler-passes (picopass-synthesize-traversals bta-annotated)))
    (generate-compiler-driver interp-ast compiler-passes)))
```

### 4.2 `proteus-cogen` ドライバ：インタプリタ定義から単一バイナリ CLI の出力
開発者が自作言語のインタプリタ `my_interp.scm` を作成すると、ビルドツール `proteus-cogen` を実行するだけで、外部依存ゼロの専用コンパイラバイナリが得られる：

```bash
# 評価器からスタンドアロン AOT コンパイラ CLI を生成
$ ./bin/proteus-cogen --interpreter my_interp.scm --grammar my_grammar.scm --output bin/my-langc

# 生成されたコンパイラを用いてユーザープログラムをネイティブ ELF バイナリへコンパイル
$ ./bin/my-langc -O3 -o app app.src
$ ./app
```

### 4.3 ELF64 `.rodata` 埋め込みによる 0ms 起動・自己完結バイナリ（Self-Contained Executable）
生成されたコンパイラ CLI バイナリ（`bin/my-langc`）は、[[Issue #890]](https://github.com/...) で確立された `freeze-serialize-to-rodata` 技術により、言語の組み込み辞書、標準ライブラリ、文法オートマトンをすべて ELF の `.rodata` セクションにベイクして保持する。
- 実行時の構文解析木ロードやメタデータ初期化が不要（ポインタ再配置 0 件）。
- プロセス起動レイテンシは $1\mathrm{ms}$ 未満（0ms 起動）を達成する。

---

## 5. ゲスト言語レベルのデバッグ透過性（Dual Source Span $\to$ DWARF/GDB）

### 5.1 二重ソース位置情報（Dual Span: Interp Span vs Guest Span）の伝播規約
メタコンパイラにおいて最も深刻な運用課題は、**「クラッシュした際、GDB がインタプリタの Scheme コード位置を示してしまい、ユーザーが書いたスクリプトのどこで落ちたか分からない」** という問題である。

Proteus ワークベンチは、全ての AST ノードおよび残余 LIR 命令に **二重ソース位置記述子（`<dual-source-span>`）** を付与する：

```scheme
(define-record-type <dual-source-span>
  (make-dual-source-span guest-file guest-line guest-col
                         interp-file interp-line interp-col)
  dual-source-span?
  (guest-file   span-guest-file)   ; ユーザーが書いたスクリプトファイル名
  (guest-line   span-guest-line)   ; ユーザースクリプト行番号
  (guest-col    span-guest-col)    ; ユーザースクリプト列番号
  (interp-file  span-interp-file)  ; 評価器の Scheme 実装ファイル名
  (interp-line  span-interp-line)  ; 評価器の Scheme 行番号
  (interp-col   span-interp-col))  ; 評価器の Scheme 列番号
```

### 5.2 ELF/DWARF `.debug_line` / `.debug_info` へのゲスト言語ファイル名・行番号バインディング
バックエンドの DWARF エミッタ（`144_backend_x86_elf.scm`）は、残余 LIR 命令を機械語へアセンブルする際、`span-guest-file` と `span-guest-line` を優先して DWARF `.debug_line` ステートマシンへ出力する。

```mermaid
sequenceDiagram
    participant User as ユーザースクリプト (rule.cti)
    participant Cogen as 生成された AOT コンパイラ
    participant DWARF as ELF DWARF Line Table
    participant GDB as GDB / LLDB デバッガ

    User->>Cogen: rule.cti (Line 42: ip == 192.168.1.1)
    Cogen->>DWARF: Emit .debug_line (File: "rule.cti", Line: 42, Addr: 0x4010a0)
    Note over DWARF: 機械語アドレスとゲストスクリプト行を 1:1 バインド
    GDB->>User: Breakpoint hit at rule.cti:42
```

これにより、標準の GDB や LLDB でターゲットバイナリをデバッグする際、**ユーザーは Scheme や LIR の存在を意識することなく、自身が書いたゲスト言語スクリプトの行単位でステップ実行・ブレークポイント設定が可能**となる。

### 5.3 クラッシュ・実行時例外時のゲスト言語スタックトレース自動復元（Stack Unwinding）
例外送出やセグメンテーション違反が発生した場合、ランタイムのシグナルハンドラがスタックフレームを巻き戻し（Stack Unwinding）、ゲスト言語の関数名および行番号からなるスタックトレースを標準エラー出力へ表示する。

---

## 6. メタトレーシング JIT（DSN-33-23）およびベアメタル（DSN-33-31）との協調

### 6.1 インタプリタへの `@loop-header` / `@guard` アノテーションによる JIT 自動有効化
[[DSN-33-23]](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)（内因的メタトレーシング JIT）とのシームレスな統合のため、ワークベンチはインタプリタの評価ループに対する極小アノテーション仕様を規定する。

```scheme
(define (eval-loop ast env)
  (case (ast-tag ast)
    ;; ループ先頭アノテーション: JIT トレース記録のトリガー
    ((while-loop)
     (jit-merge-point! ast env)
     (if (eval-expr (ast-cond ast) env)
         (begin
           (eval-expr (ast-body ast) env)
           (eval-loop ast env))
         #t))
    ;; 型ガードアノテーション: ガード失敗時のデオプティマイズ
    ((add-op)
     (let ((lhs (eval-expr (ast-lhs ast) env))
           (rhs (eval-expr (ast-rhs ast) env)))
       (jit-guard-type! lhs 'fixnum)
       (jit-guard-type! rhs 'fixnum)
       (+ lhs rhs)))))
```

開発者は評価ループに `jit-merge-point!` と `jit-guard-type!` を配置するだけで、追加のコンパイラコードを一切記述することなく、**実行時プロファイル主導のメタトレーシング JIT（Trace Recorder / LIR Optimizer / JIT Buffer）**の恩恵を無償で享受できる。

### 6.2 Zero-libc ベアメタル環境（DSN-33-31）へのスタンドアロン DSL ランタイム配備
[[DSN-33-31]](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) との連携により、生成された DSL コンパイラは `-nostdlib -static` な完全自立型 ELF バイナリを出力できる。
- C ランタイム（libc）や動的リンカが存在しないセキュアコンテナや組み込みファームウェア環境へ、生成された DSL バイナリを直接配備可能。
- メモリフットプリント数十 KB、起動時間数ミリ秒のセキュアなエッジ推論・パケットフィルタエンジンを実現。

---

## 7. リファレンス実装仕様（DSL 事例: セキュリティ CTI フィルタ言語 `cti-ql` の自動生成）

### 7.1 文法定義・オブジェクトモデル・評価器定義の完全なコード例
本ワークベンチの有効性を実証するため、セキュリティ脅威ログのフィルタリング DSL である `cti-ql` の実装定義を示す。

```scheme
;;; cti_ql.scm - CTI Query Language Workbench 定義
(import (proteus workbench)
        (proteus bta))

;; 1. 文法定義 (PEG DSL)
(define-grammar cti-ql-grammar
  (start query)
  (rules
    (query      (seq expr end-of-input))
    (expr       (alt (seq term "OR" expr) term))
    (term       (alt (seq factor "AND" term) factor))
    (factor     (alt (seq "(" expr ")") predicate))
    (predicate  (seq field-name op-cmp literal-val))
    (field-name (alt "threat" "ip" "port" "cve"))
    (op-cmp     (alt "==" "!=" ">=" "<=" ">" "<"))
    (literal-val (alt string-lit num-lit))))

;; 2. ゲストオブジェクトモデル定義
(define-guest-object <cti-event>
  (threat    :symbol)
  (ip-addr   :uint32)
  (port      :uint16)
  (cve-score :fixnum))

;; 3. 評価器意味論 (Single-Source Interpreter)
(define (eval-cti-ql ast event)
  (case (car ast)
    ((query)     (eval-cti-ql (cadr ast) event))
    ((AND)       (and (eval-cti-ql (cadr ast) event)
                      (eval-cti-ql (caddr ast) event)))
    ((OR)        (or  (eval-cti-ql (cadr ast) event)
                      (eval-cti-ql (caddr ast) event)))
    ((==)        (equal? (get-field event (cadr ast)) (caddr ast)))
    ((>)         (> (get-field event (cadr ast)) (caddr ast)))
    (else        (error "Unknown CTI-QL AST node" ast))))
```

### 7.2 第1二村射影（AOT コンパイル）、第2二村射影（`cti-qlc` コンパイラ生成）の実証フロー
この 40 行足らずの定義ファイルから、ワークベンチは以下の処理を自動完遂する：

```bash
# 1. 第2二村射影による専用コンパイラ CLI の自動生成
$ proteus-cogen --definition cti_ql.scm --output bin/cti-qlc

# 2. 生成されたコンパイラを用いて脅威検知ルールを x86-64 ネイティブバイナリへ AOT コンパイル
$ cat > rule.cti << 'EOF'
threat == "ransomware" AND cve-score >= 8
EOF

$ bin/cti-qlc -O3 rule.cti -o detector_rule.elf

# 3. 実行結果: 評価器のループやディスパッチは消滅し、ダイレクトなアセンブリ命令列のみが実行される
$ ./detector_rule.elf < event_stream.bin
```

生成された `detector_rule.elf` のディスアセンブル結果：
```nasm
detector_main:
    ; event ポインタは rdi に格納
    cmp dword ptr [rdi + 12], 8    ; cve-score >= 8
    jl  .reject
    mov rax, [rdi + 0]             ; threat シンボルハッシュ取得
    cmp rax, 0x9f3a8b21            ; "ransomware" ハッシュ即値比較
    jne .reject
    mov eax, 1                     ; Match!
    ret
.reject:
    xor eax, eax                   ; Mismatch
    ret
```
文字列比較や AST 走査、連想リスト探索は完全に消滅し、わずか 7 命令の極限ネイティブコードが出力される。

---

## 8. 移行計画・品質ゲート・DoD（Definition of Done）

### 8.1 段階的実装ロードマップ

```mermaid
graph TD
    Phase1["Phase 1: ゲストフレーム & オブジェクトモデル<br/>(workbench/frame.scm)"] --> Phase2["Phase 2: PEG 構文解析器マクロ合成<br/>(workbench/peg.scm)"]
    Phase2 --> Phase3["Phase 3: Dual Source Span & DWARF<br/>(proteus/runtime/dual_span.scm)"]
    Phase3 --> Phase4["Phase 4: Direct Cogen & CLI ビルダ<br/>(bin/proteus-cogen)"]
    Phase4 --> Phase5["Phase 5: JIT ガード & ベアメタル統合<br/>(DSN-33-23 / DSN-33-31 連動)"]
```

### 8.2 品質ゲート（Quality Gates）と検証項目
1. **構文解析器合成の検証**:
   `test_workbench_peg.scm`: 宣言的 PEG 文法から生成されたパーサーが、手書き再帰下降パーサーと完全一致する AST / 残余コードを生成すること。
2. **オブジェクトモデル最適化の検証**:
   `test_workbench_frame.scm`: ゲスト変数の参照が LIR 上でレジスタ間転送およびスタック固定オフセット参照へ 100% 降格されること。
3. **Dual Span DWARF の検証**:
   `test_workbench_dwarf.scm`: `readelf --debug-dump=decodedline` で抽出したソースマッピングが、Scheme 側ではなくゲストスクリプトの行番号を指していることを検証。
4. **Cogen 再現性とセルフホスト固定点**:
   `make test_cogen_fixpoint`: 生成された専用コンパイラ CLI の出力バイナリが、手動インライン化したコードと bit-for-bit IDENTICAL であること。
5. **静的解析・全品質パス**:
   `make check && make verify_quality` を 100% PASS すること。

### 8.3 実装ギャップ是正 ＆ DSN-33-25 / DSN-33-14 統合（2026-12 改訂）

現行コードベース監査により、[`cogen.scm`](../../src/workbench/cogen.scm#L366-L458) の `synthesize-compiler-cli-source` / `run-cogen-cli` が入力評価器を解釈しないスタブおよび `#!/usr/bin/env gosh` シバン出力に留まっていることが確認された。これを解消し言語ワークベンチとしての実用性を確立するため、統合設計書 [[DSN-33-25]](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) §2 および [[DSN-33-14]](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) を新設し、以下の通り課題起票を行った：

- [Issue #1134](../issues/closed/1000-1499/1134-realize-zero-gauche-direct-cogen-and-workbench-library.md): Direct Cogen (`proteus-cogen`) のスタブ・Gauche 依存撤廃と `(proteus workbench)` 標準ライブラリ整備
- [Issue #1135](../issues/closed/1000-1499/1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md): 「30分で検証付き小言語を作る」トップレベル DSL チュートリアル (`examples/dsl/`) ＆ 統一 `proteus` サブコマンド導線整備
- [Issue #1138](../issues/closed/1000-1499/1138-implement-c-abi-shared-library-export-and-ffi-templates.md): Cgen/Scheme 成果物の C ABI 共有ライブラリ（`.so`）・C99 ライブラリ（`.c` + `.h`）輸出工場統合

---

## 9. 検証付き言語ワークベンチ統合・AI 自律修復閉ループ ＆ エコシステム（旧 `DSN-33-25` 統合）

> [!NOTE]
> 本節は旧 `DSN-33-25`（Issue #1288 により本正本 `DSN-33-22` へ SSOT 統合）の 3 本柱（Direct Cogen 実体化・Axiom×AI 閉ループ・Synapse 本流統合）・30 分 DSL チュートリアル／GTM 方針を保持する。

### 2. 柱 1: Direct Cogen × ステージ多相の実体化（DSN-33-22 ギャップ解消）

#### 2.1 `proteus-cogen` のスタブ・Gauche 依存撤廃と実 AOT 合成

[DSN-33-22](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) で設計された Direct Cogen パイプラインを、実際の実行可能アーキテクチャとして完成させる（[Issue #1134](../issues/closed/1000-1499/1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)）。

1. **スタブと `#!/usr/bin/env gosh` の完全撤廃**:
   - [cogen.scm](../../src/workbench/cogen.scm#L366-L458) の `synthesize-compiler-cli-source` および `run-cogen-cli` から、ハードコード出力と Gauche シバンを完全に削除する。
   - 出力成果物は、Proteus 自身の AOT パイプライン（`bin/proteus --target=elf` / `--target=c`）を通じてコンパイルされる **Zero-Gauche / Zero-libc スタンドアロン実行ファイル**（または自己完結 C99 / Scheme ソース）とする。
2. **真の 2 段階コンパイル（Cogen 生成コンパイラ）データフロー**:
   - **入力 1**: `.peg` 文法ファイル（[src/peg/compiler/](../../src/peg/compiler/) によりダイレクトスタイル Scheme パーサへコンパイルし、ゲスト AST 生成と `DualSourceSpan` 付与を担う）。
   - **入力 2**: ステージ多相評価器モジュール（`Now` 辞書では即時解釈、`Later` 辞書では `LIR` / Scheme 残余コード生成を行う単一正本）。
   - **生成物（コンパイラバイナリ `<dsl>c`）**: 入力されたゲストソースを読み込み、`(parse-guest src)` → `(stage-specialize ast later-dict)`（ディスパッチループおよび環境連想リスト探索をコンパイル時に蒸発＝Tower Collapse）→ `LIR` → `x86-64/AArch64 ELF` または C99 を出力する独立バイナリ。

#### 2.2 `(proteus workbench)` 標準ライブラリの整理

従来の試作例 [cti_ql.scm](../../src/workbench/examples/cti_ql.scm)（約 16 KB）はボイラープレートが多く、人間・AI エージェントの双方にとって初期参入障壁が高い。これを `lib/proteus/workbench/` 配下の標準ライブラリ群として構造化する。

- `(proteus workbench stage)`: `Now` / `Later` ステージ辞書プリミティブ（`make-stage-dict`, `now-val`, `later-code`, `lift-const`, `stage-if`, `stage-let`）。
- `(proteus workbench frame)`: 静的レキシカルスロット平坦化（`frame-alloc-slot`, `frame-get`, `frame-set!`）およびスタブ排除された LIR 降格ヘルパ。
- `(proteus workbench)` 統合ファサード: `define-staged-evaluator`, `compile-peg-grammar`, `cogen-build` を提供し、20 行程度の PEG 文法と数十行の評価器記述だけで完結する API を確立する。

#### 2.3 Dual Source Span の診断・S 式出力統合

[cogen.scm](../../src/workbench/cogen.scm#L112-L119) の `make-dual-source-span` を [diagnostic.scm](../../src/core/diagnostic.scm) へ接続する。ゲストプログラム実行時・コンパイル時エラー発生時に、**ゲスト言語ソースのファイル・行・列（主スパン）** と **評価器側の対応ルール位置（補足注記）** の双方を、人間向けカラー表示および `--diag-format=sexpr` の構造化出力に反映させる。

---

### 3. 柱 2: Axiom × AI スーパーオプティマイザ閉ループの製品化（DSN-33-46 拡張）

#### 3.1 構造化 S 式診断プロトコル ＆ 終了コード規約

AI エージェントが自律的に言語仕様変更・バグ修正・最適化パッチ修復を行えるよう、全コンポーネント（フロントエンド、SAST、Cogen、Synapse アフィン検査、Axiom 証明検証器）の診断出力を統一する（[Issue #1137](../issues/closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)）。

1. **統一 S 式診断スキーマ（`--diag-format=sexpr` / `sexpr-pretty`）**:
   ```scheme
   (diagnostic
     (severity error) ; error | warning | note
     (code AXIOM-EQUIV-COUNTEREXAMPLE)
     (phase axiom-bv-solver)
     (span (file "guest.rules") (start-line 12) (start-col 5) (end-line 12) (end-col 19))
     (dual-span (interp-file "rules_interp.scm") (line 34) (col 8))
     (ast-path (fn eval-rule -> cond-branch 2))
     (message "Equivalence proof rejected: counterexample violates postcondition")
     (counterexample
       (inputs ((x #x8000000000000000) (y 1)))
       (reference-result -9223372036854775807)
       (candidate-result -9223372036854775808))
     (fix-hint
       (patch (replace-op wrap-add checked-add))))
   ```
   [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) / [symexec.scm](../../src/axiom/equiv/symexec.scm) / [prefilter.scm](../../src/axiom/equiv/prefilter.scm) が発見した具体反例を [diagnostic.scm](../../src/core/diagnostic.scm) のメタテーブル経由で一貫出力する。
2. **終了コード標準規約**:
   AI エージェントや CI スクリプトがエラー出力を文字列解析せず即座に次工程を分岐できるよう、以下の終了コードを標準化する（後方互換が必要な旧スクリプトは段階移行）:
   - `0`: 成功（全検証パス）
   - `1`: 構文・マクロ展開・型・一般コンパイルエラー
   - `2`: Axiom 形式検証／差動オラクル失敗（反例 `counterexample` あり）
   - `3`: Self-SAST / 定数時間性 / CWE セキュリティポリシー違反
   - `4`: 検証モデルの境界外（`--model-boundary` 超過、またはタイムアウト／資源上限）

#### 3.2 Cogen 導出コンパイラの自動差動オラクル（`--verify-oracle`）

「薄いインタプリタ（Single Source of Truth）」と「Direct Cogen が生成したネイティブバイナリ」の意味的一致をコンパイラ自身が自動保証する機能を追加する。

- `proteus cogen ... --verify-oracle [--fuzz-cases 100]`:
  1. [fuzzer.scm](../../src/peg/fuzzer.scm) により `.peg` 文法から合法・境界テストケース（N 件）を自動生成する。
  2. 生成テストケースを **(A) 参照インタプリタ（`Now` 辞書評価）** と **(B) 導出コンパイラで AOT ビルドしたネイティブバイナリ** の双方で実行し、戻り値・観測状態・境界エラー挙動を比較する。
  3. さらに LIR レベルでの変換が単純パス範囲内であれば [DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) / [DSN-33-46](DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md) の証明束 (`equiv-bundle`) を生成して出力成果物に紐づける。

#### 3.3 `superopt-verify` 統合ワークフロー ＆ AI エージェント開発キット

1. **検証閉ループサブコマンド**:
   個別に散在していた `--verify-equiv` → `--audit-axioms --fresh` → `--apply-verified-patch` → `--benchmark-gate` を `proteus verify superopt`（または `proteus superopt-verify`）として単一コマンドでオーケストレーション可能にする。
2. **外部ユーザー／エージェント用ガイドの分離整備**:
   - リポジトリ内 [.agents/AGENTS.md](../../.agents/AGENTS.md) は「Proteus 処理系自体の開発コントリビュータ規約」として維持する。
   - これとは別に、**Proteus を使って外部ユーザーが AI エージェントに DSL や高速ライブラリを構築させるためのルート `CLAUDE.md` および `docs/AI_AGENT_GUIDE.md`** を新設し、構造化診断を使った自律修正ループ・`(proteus workbench)`・`(proteus net ...)`・`(proteus axiom proof)` の利用テンプレートを提供する。

---

### 4. 柱 3: Synapse 二層分離ランタイムの本流コンパイラ統合（DSN-37 / DSN-38 連携）

#### 4.1 Synapse Nanopass 群の本流パイプライン統合

[DSN-37](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md) で構築された二層分離（R7RS Control Plane vs GC レス Affine Data Plane）は現在 [mk/test_runtime.mk](../../mk/test_runtime.mk#L227-L250) の単体テスト経路に閉じている。これをメインコンパイラ（`build/compiler.scm` ＆ [driver.scm](../../src/driver/driver.scm)）へ統合する（[Issue #1139](../issues/closed/1000-1499/1139-integrate-synapse-dual-plane-passes-and-http-data-plane.md)）。

1. **フロントエンド境界構文とコンパイラフラグ**:
   - ユーザーコード側では `(define-data-plane (name arg ...) ...)` またはモジュール単位プラグマで Data Plane 領域を宣言可能とし、`--enable-synapse-planes` フラグ時に本流の Nanopass パイプラインへ [pass_split_planes.scm](../../lib/proteus/synapse/passes/pass_split_planes.scm) → [pass_check_affine.scm](../../lib/proteus/synapse/passes/pass_check_affine.scm) → [pass_fbip.scm](../../lib/proteus/synapse/passes/pass_fbip.scm) → [pass_inject_safepoints.scm](../../lib/proteus/synapse/passes/pass_inject_safepoints.scm) を組み込む（通常ビルド時は `make check_scheme_no_diff` 完全不変を維持）。
2. **コンパイル時アフィン所有権診断**:
   - Move 後変数の再参照や Data Plane から Control Plane への生ヒープ参照リークを検知した場合、実行時クラッシュではなく [diagnostic.scm](../../src/core/diagnostic.scm) 経由で構造化エラー（S 式 `fix-hint` 付き）を返して拒否する。

#### 4.2 実証ターゲット 1: `(proteus net http)` Data Plane 化による STW-GC 0 ms 達成

[DSN-38](DSN-38-proteus_http_server_and_network_runtime_architecture.md) および Issue #1133・#1129 で抽出した [http.sld](../../lib/proteus/net/http.sld) / [http_impl.scm](../../lib/proteus/net/http_impl.scm) のリクエスト処理ホットパス（ゼロコピーヘッダ走査〜単一バッファ応答組み立て）を Synapse Data Plane として実行する経路を確立する。

- 接続またはリクエストスコープごとに [arena.scm](../../src/runtime/concurrency/arena.scm) の独立バンプアリーナを割り当て、完了時に O(1) でポインタをリセットする。
- これにより、`c = 1,000` 以上の高並行 HTTP/1.1 Keep-Alive 負荷下で **Cheney コピー GC の発生回数および STW 停止時間 0 ms**（[Issue #1129](../issues/closed/1000-1499/1129-add-tcp-nodelay-and-reduce-c1000-fiber-continuation-gc-overhead.md) 達成時点の 124 ms からの完全ゼロ化）を定量目標として実証する。

#### 4.3 実証ターゲット 2: Zero-libc ELF × Synapse Data Plane 組み込み DSL

[DSN-33-31](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) の Zero-libc フリースタンディング ELF（11.4 KB 級基盤）と Cogen 導出 DSL・Synapse Data Plane を統合し、**「動的ヒープ GC ゼロ・固定バンプアリーナ上限・Fuel プリエンプション付き停止性保証」**で動作する組み込み／エッジ向けルールエンジンサンプルを構築する。

---

### 5. エコシステム・GTM・オンボーディング設計

#### 5.1 優先ターゲット層と価値提供

OSS（`proteus-lang/proteus` / `proteus-lang.org`）の初期普及において、訴求対象を以下の 3 層に明確化する。

1. **第一ターゲット（中核）: 言語・DSL 開発者 ＆ AI エージェント基盤開発者**
   - 社内 DSL を構築する基盤チーム、あるいは AI エージェントに安全なサンドボックス DSL・専用コンパイラを生成させたい開発者（Direct Cogen + Axiom 検証 + 構造化 S 式診断 + `.so`/Wasm 輸出）。
2. **第二ターゲット: コンパイラ・形式検証分野の教育・研究層**
   - PEG 構文解析、Nanopass 最適化、Braun SSA、レジスタ割付、3 段階セルフホスト不動点、形式等価性証明までを外部ツール（LLVM/Z3/Lean）依存ゼロで一気通貫に学べる生きた教材基盤。
3. **第三ターゲット: 組み込み・省フットプリント・エッジ実行開発者**
   - Zero-libc の極小スタンドアロン ELF（11 KB 級）や GC 停止ゼロ・Fuel 制限付きサンドボックスバイナリを求める層。

#### 5.2 「30分で検証付き小言語を作る」最短オンボーディング導線 ＆ 統一 CLI

1. **看板チュートリアル `examples/dsl/mini_rules/` の新設（[Issue #1135](../issues/closed/1000-1499/1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)）**:
   - リポジトリ最上位の `examples/` 直下に `examples/dsl/mini_rules/` とガイド文書（`docs/guide_dsl_workbench.md`）を配置し、以下 4 ステップ（合計約 30 分、60 秒クイックデモ付き）でワークベンチの価値を体験可能にする:
     1. *Step 1 (5分)*: 約 20 行の PEG 文法（アクセス判定・レート制限ルール DSL）を定義する。
     2. *Step 2 (10分)*: 約 40 行のステージ多相評価器を書き、`proteus run` で即時解釈する。
     3. *Step 3 (5分)*: `proteus cogen ... --verify-oracle` で専用 AOT コンパイラを導出し、参照評価器との自動差動等価性検証を通す。
     4. *Step 4 (10分)*: ゲストルールを「Zero-libc スタンドアロン ELF」および「Python から呼べる `.so`（`DSN-33-14` 連携）」として出力し実行する。
2. **統一 `proteus` サブコマンド体系（UX 整理）**:
   - 従来の複数バイナリ（`proteus`, `proteus-cng`, `proteus-vm`, `proteus-cc`, `proteus-cogen`）の並列露出を見直し、玄関口として **`proteus <subcommand>`**（`run` / `build` / `cogen` / `verify` / `cc` / `export`）を提供する。
   - 既存の個別バイナリ名および既存 CLI フラグは互換性のために 100% 維持する（破壊的変更なし）。

#### 5.3 ドキュメント／Web サイト刷新 ＆ 第三者再現可能検証マニフェスト

「何でも屋」に見える印象と主張と実測のズレを解消するため、以下を実施する（[Issue #1136](../issues/closed/1000-1499/1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes.md)）。

1. **[README.md](../../README.md) ＆ [site/index.html](../../site/index.html) のリフレーム**:
   - タイトル／Hero コピーを **「Verified Meta-Compiler & Language Workbench（人間と AI エージェントのための検証付き言語ワークベンチ）」** に統一する。
   - Hero のパイプライン図を「PEG + Staged Evaluator → Direct Cogen → Nanopass + Axiom → Native ELF / Export Factory / Synapse」の 4 段構成へ差し替える。
   - 「R7RS-small 923/923 PASS」「Stage 2 == Stage 3」「Lua 5.4.7 + musl 完全静的ビルド＆全テスト合格」は **「Proven Foundation（客観的信頼性エビデンス）」** セクションへ整理統合する。
2. **第三者再現可能検証マニフェスト（`benchmarks/VERIFIED_MANIFEST.md`）の自動生成**:
   - バイナリ SHA-256（現行 [README.md](../../README.md#L66) に残存する古い `bin/proteus-boot` ハッシュ問題を解消）、バイナリサイズ（11.4 KB ELF 等）、R7RS テスト件数、ネットワーク・並行ベンチマーク数値は、再現スクリプト（`scripts/verify_public_claims.py` 等）を実行して **コミットハッシュ・実行コマンド・CPU/OS 環境・SHA-256 とセットで自動生成・照合** する仕組みを CI に組み込む。

---

### 6. 脅威モデル・品質ゲート・フェーズ別ロードマップ

#### 6.1 セキュリティ脅威モデル（CWE 防御）

| 脅威・CWE | 攻撃面・発生箇所 | 緩和策・構造的防御 |
|---|---|---|
| **CWE-78 / CWE-22** (OS コマンド注入 / パストラバーサル) | `proteus cogen` の入力・出力パス指定、一時バイナリ生成 | [cogen.scm](../../src/workbench/cogen.scm#L22-L68) の文字種ホワイトリスト・`..` 拒否、`sys-fork` + `execve` 直接起動（シェル経由禁止）。 |
| **CWE-400** (無制御リソース消費 / 無限ループ) | AI 生成 DSL・ユーザー記述評価器・FFI 呼び出し | ステージ特殊化時の再帰深度上限、PEG メモ化サイズ上限、Synapse / Cogen 生成コードへの Fuel セーフポイント強制注入。 |
| **CWE-345** (データ真性性・偽証明) | Axiom 等価性証明・AI スーパーオプティマイザパッチ | 非信頼探索と LRAT/TCB 検証カーネル分離（`DSN-33-46`）、`--audit-axioms` / `--fresh` 再検証、空虚前提 SAT 検査。 |
| **CWE-416 / CWE-125** (メモリ解放後参照 / 境界外読取) | Synapse Data Plane・FFI/Wasm 輸出境界 | コンパイル時アフィン所有権チェック（`pass_check_affine.scm`）、スライス境界の静的・動的検査（`DSN-33-14` §5）。 |

#### 6.2 フェーズ別ロードマップ ＆ 既存 Issue 優先度再配分

既存 Open Issue（`#1022`〜`#1131`）を整理し、新設する戦略トラック（`#1134`〜`#1141`）を以下の 4 フェーズで推進する。

| フェーズ | Issue ID | 内容・成果物 | 連携 DSN |
| :--- | :---: | :--- | :--- |
| **Quick Wins**<br>*(最優先)* | **#1134** | `proteus-cogen` スタブ・`gosh` 依存撤廃 ＆ `(proteus workbench)` 整備 | `DSN-33-25` §2, `DSN-33-22` |
| **Quick Wins**<br>*(最優先)* | **#1135** | `examples/dsl/mini_rules/`「30分で小言語を作る」＆ 統一 `proteus` サブコマンド | `DSN-33-25` §5 |
| **Quick Wins**<br>*(最優先)* | **#1136** | `README.md` / `site/index.html` 刷新 ＆ `VERIFIED_MANIFEST.md` 自動同期 | `DSN-33-25` §5 |
| **Phase 1** | **#1137** | Axiom × AI 修復プロトコル（反例 S 式診断・`--verify-oracle`）＆ ルート `CLAUDE.md` | `DSN-33-25` §3, `DSN-33-46` |
| **Phase 1** | **#1138** | C ABI ライブラリ輸出（`--target=c-lib` / `shared`）＆ Python/Go/Rust FFI 実証 | `DSN-33-14` §2–3 |
| **Phase 2** | **#1139** | Synapse パス本流統合 ＆ `(proteus net http)`・組み込み DSL Data Plane 実証 | `DSN-33-25` §4, `DSN-37`, `DSN-38` |
| **Phase 2** | **#1140** | Zero-dep C99 経由の Wasm32 / WASI 輸出（`--target=wasm-via-c`）＆ エッジ実行実証 | `DSN-33-14` §4 (Phase 1) |
| **Phase 3** | **#1141** | ネイティブ Wasm32 バックエンド（`src/backends/wasm/`）＆ 組み込み Cogen DSL | `DSN-33-14` §4 (Phase 2), `DSN-33-31` |

*注記*: 既存 Open Issue である `#1083`–`#1092`（Tiered/VM 内部最適化）、`#1130`・`#1131`（HTTP VM/Tiered・`SO_REUSEPORT`）、`#1107`–`#1111`（スクリプト脱 Python）、`#1022`（Gauche C99 統合）、`#1066`（`syntax-case`）は、本ワークベンチ基盤の裏付け品質と保守性を高める補完トラックとして並行・順次進行する。

---

### 7. 全 16 大専門エージェント多角的設計レビュー総括（PM 主査）

本設計書（`DSN-33-25`）の策定にあたり、`.agents/AGENTS.md` §1 に基づく全 16 大専門エージェントの視点で設計整合性・実現可能性・セキュリティを評価し、ベースラインとして承認した。

| No. | 専門エージェント | 評価 | 設計反映事項・審査所見 |
| :---: | :--- | :---: | :--- |
| 1 | **Project Manager (PM)** | **APPROVED** | R7RS・3-Stage・Lua を裏付け実績へ再配置し、言語ワークベンチ主軸の Quick Wins (`#1134`–`#1136`) から Phase 1–3 への段階計画を統括承認。 |
| 2 | **Systems Architect (SA)** | **APPROVED** | PEG + ステージ多相 → Direct Cogen → Nanopass/Synapse → Axiom → DSN-33-14 輸出の単方向 DAG 依存境界を確認。 |
| 3 | **IT Specialist (PLC)** | **APPROVED** | `cogen.scm` のスタブ・Gauche 依存撤廃、Tower Collapse による真の LIR 降格、および `pass_split_planes` 統合の静的制約（S式サブセット準拠）を確認。 |
| 4 | **Application Specialist (APS)** | **APPROVED** | `(proteus workbench)` の簡潔な DSL API、`proteus` 統一サブコマンド設計、および `examples/dsl/mini_rules/` の体験導線を承認。 |
| 5 | **Systems Auditor (AUD)** | **APPROVED** | `--verify-oracle` 差動検証と `DSN-33-46` TCB 分離の維持、`VERIFIED_MANIFEST.md` によるベンチマーク・ハッシュの第三者再現性担保を承認。 |
| 6 | **Information Security Specialist (SEC)** | **APPROVED** | CWE-78/22 経路検証、AI 自律修復閉ループの終了コード `3`（SAST/定数時間性違反）隔離、Fuel 強制による CWE-400 緩和を承認。 |
| 7 | **Software Quality Assurance Specialist (QA)** | **APPROVED** | 全モード互換維持、既存の `make check_scheme_no_diff` / `./bootstrap.sh` ゲートへの非破壊統合と E2E 検証設計を確認。 |
| 8 | **Network Specialist (NET)** | **APPROVED** | [http.sld](../../lib/proteus/net/http.sld) ホットパスの Synapse Data Plane 移行による `c=1,000+` STW-GC 0 ms 目標を承認。 |
| 9 | **Embedded Systems Specialist (EMB)** | **APPROVED** | Zero-libc 11.4 KB ELF 基盤と Synapse Data Plane・Fuel プリエンプションの結合による組込みルールエンジン実証を承認。 |
| 10 | **IT Specialist (IR)** | **APPROVED** | `src/peg/compiler/` と `src/peg/fuzzer.scm` のワークベンチ直結（構文定義＝パーサ＝ファザーの単一正本化）を承認。 |
| 11 | **IT Strategist (STR)** | **APPROVED** | 「何でも屋」回避の GTM 再定位と、Python/Go/Rust/Wasm 輸出工場（`DSN-33-14`）による段階的導入戦略を承認。 |
| 12 | **IT Service Manager (SM)** | **APPROVED** | 既存バイナリ互換維持、CI での `scripts/verify_public_claims.py` 照合自動化、およびゼロ Gauche ビルド制約順守を確認。 |
| 13 | **Database / Data Infra Specialist (DB)** | **APPROVED** | `.ucng` / `.ubc` / `.sbi` キャッシュと Axiom 証明束・ベンチマーク履歴データのスキーマ整合性を確認。 |
| 14 | **Software Development (SWD)** | **APPROVED** | `src/core/diagnostic.scm` の反例出力拡張、Dual Span 統合、および Synapse アリーナ・FBIP 連携の実装妥当性を確認。 |
| 15 | **UI/UX Designer (DES)** | **APPROVED** | `README.md` / `site/index.html` の Hero 刷新、統一 CLI サブコマンド体験、および人間・AI 双方に読みやすい診断出力設計を承認。 |
| 16 | **Education Specialist (EDU)** | **APPROVED** | 「30分で小言語を作る」段階チュートリアル、用語体系統一、および内部開発規約（`.agents/`）と外部利用者向け（`CLAUDE.md`）の明確な役割分離を承認。 |

---

## 10. Direct Cogen 実戦拡張ロードマップ（SSOT）

基礎工事（`#1134`–`#1137`・`#1150`–`#1151`・`#1184`・`#1235`）完了後の、表現力・スループット・セキュリティ・外部輸出拡張を本節で管理する（ステージ多相 BTA・異種混合 CPU/GPU・固定点 CI は [DSN-33-21](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) §11 を参照）。

| 領域 | 概要 | 状態 / Issue |
| :--- | :--- | :--- |
| **Stream / CPS 直結パース＆降格** | PEG アクション（バックトラック安全トランザクション付き）へ Later 辞書を直結し、中間 AST ノード割付を完全消去 | **Open** ([#1362](../issues/closed/1000-1499/1362-cogen-stream-cps-zero-ast-peg-to-lir-lowering.md)) |
| **`--verify-oracle` × PEG 反転ファザー × Shrinking** | [fuzzer.scm](../../src/peg/fuzzer.scm) と [shrinker.sld](../../lib/proteus/property/shrinker.sld) を統合し、最小反例＋`DualSourceSpan` を `--diag-format=sexpr` で出力する AI 修復閉ループ | **Implemented** ([#1364](../issues/closed/1000-1499/1364-cogen-verify-oracle-peg-fuzzer-shrinking-and-dual-span-sexpr.md)) |
| **`.rodata` 辞書凍結（0ms 起動）＆ キャッシュ高速化** | 生成 `<dsl>c` の文法テーブルを `.rodata` 凍結配置し、`bitwise-arithmetic-shift` 展開（[#1370](../issues/closed/1000-1499/1370-perf-inline-bitwise-arithmetic-shift-for-vm-warm-startup.md)）＋ネイティブ SHA-256 フックでウォーム起動高速化 | **Implemented** ([#1365](../issues/closed/1000-1499/1365-cogen-rodata-frozen-tables-and-fast-sha256-cache-startup.md)) |
| **生成 `<dsl>c` のマルチバックエンド輸出標準装備** | `<dsl>c` 単体から `--target=shared\|c-lib\|wasm-via-c\|scheme-lib` を出力可能にし、`examples/dsl/` に実用 DSL（`cti_ql` 等）を横展開 | **Implemented** ([#1366](../issues/closed/1000-1499/1366-cogen-generated-dslc-multi-backend-export-and-dsl-examples.md)) |
| **DSL 特化セキュリティ検証パスの自動合成** | 評価器ポリシー（`:secret-fields` / `:require-const-time` / `:max-fuel`）を生成 `<dsl>c` へ Fail-Closed で焼き込み、任意のゲスト DSL で定数時間性（`AXIOM-SEC-003`）と停止性を自動強制 | **Closed** ([#1368](../issues/closed/1000-1499/1368-cogen-auto-synthesized-dsl-security-const-time-and-fuel-passes.md)) |
