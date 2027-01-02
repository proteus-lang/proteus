# [DSN-33-11] 多言語フロントエンド設計書（R7RS Scheme・C99/C11・CTFE・`.sbi` キャッシュ）
## 〜 第一級ソース位置情報・統一束縛解決・AST 定数式評価・純粋 Scheme 数値塔・C99/C11 構文/意味解析を統合し、`DSN-33-13` バックエンドへ繋ぐ多言語フロントエンド基盤 〜

> [!NOTE]
> **【設計書体系の責務分離（Issue #911）】**  
> 本設計書（`DSN-33-11`）は **多言語フロントエンド（Scheme ＆ C99）の共通基盤・構文解析・意味解析・CTFE・AST→LIR 降格境界** を規定する。  
> - 型付き機械語 LIR・2層 Dialect 分離・`define-value-repr`・SysV ABI・Braun SSA・ELF リンカ・C バックエンド・Reference VM については **[[DSN-33-13] Proteus 型付き機械語 LIR ＆ 多重バックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)** へ移管・整理した。  
> - 本設計書の C99 フロントエンドと `DSN-33-13` バックエンドを用いた Lua 5.x C コードベースおよび musl libc のコンパイル・セルフホスト実証（S0〜S9 ロードマップ）については **[[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証設計書](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)** へ移管・整理した。

- **文書番号**: `DSN-33-11` *(旧 `DSN-33-02`)*
- **上位文書**: [[DSN-33] PROTEUS 包括設計仕様書: S式メタコンパイラ基盤 ＆ 多重バックエンドトランスレーションアーキテクチャ](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連個別仕様書**: 
  - [[DSN-33-12] Proteus 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [[DSN-33-13] Proteus 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重バックエンド（x86-64 / Portable C / ELF リンカ / 参照 VM）アーキテクチャ設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-21] Proteus ステージ多相メタコンパイラ ＆ 二村射影フラクタル実行基盤設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-22] Proteus 言語ワークベンチ（Language Workbench）: ゲスト言語オブジェクトモデル・PEG構文解析フロントエンド・Direct Cogen コンパイラ自動生成 ＆ デバッグ透過性アーキテクチャ設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [[DSN-33-23] Proteus 内因的メタトレーシング JIT アーキテクチャ包括設計書](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
  - [[DSN-33-43] Proteus 3方式統合・二村射影 Scheme インタプリタ自動生成・双対導出 ＆ メタ循環統合アーキテクチャ設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-31] Proteus Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証アーキテクチャ設計書](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)
  - [[DSN-33-47] Proteus Gauche 0.9.15 (C言語実装) コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](../case_studies/CS-02-gauche_0915_and_boehm_gc.md)
  - [[DSN-33-41] ILisp・Proteus AOT・Proteus JIT 3種実行系 継続的性能評価・ベンチマーク基盤設計書](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
- **文書ステータス**: `APPROVED / ARCHITECTURE-BLUEPRINT`
- **対象サブシステム**:
  - `src/frontends/scheme/` (Scheme CST to HIR, 構文位置情報 Span 伝播, 統一識別子 Binding)
  - `src/frontends/c99/` (`preprocessor.scm`, `lexer.scm`, `parser.scm`, `generated_c99_parser.scm`, `c_lang.scm`, `sema.scm`, `type_layout.scm`, `lower_to_lir.scm`, `include/`)
  - `src/frontends/python/` (`py_lang.scm`, `tokenizer.scm`, `scope_legb.scm`, `frontend_prep.scm`, `vm/`, `runtime/`, `compiler/` — Python 3.12 専用バイトコード VM 含む)
  - `src/peg/` (`grammars/c99.peg`, `token_runtime.scm`)
  - `src/driver/` (`c_driver.scm`)
  - `src/core/` (`nanopass.scm`, `binding.scm`, `diagnostic.scm`, `sbi.scm`)
  - `lib/core/` (`bignum.scm`, `ieee754.scm` - 純粋 Scheme 数値塔標準ライブラリ)
- **関連設計書**:
  - [[DSN-31] ILisp R7RS Core Architecture Specification](DSN-31-ilisp_r7rs_intelligence_lisp_architecture_specification.md)
  - [[DSN-37] Synapse Dual-Plane Concurrent Runtime Architecture](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
- **【主査・報告】 IT Specialist (Programming Languages & Compilers / PLC), Systems Architect (SA), Software Development (SWD)**
- **【共同主査】 Project Manager (PM), Information Security Specialist (SEC), Software Quality Assurance Specialist (QA), Systems Auditor (AUD)**
- **【参画・協調】 16 大専門エージェント全員 (PM, SEC, SA, QA, DBA, NET, NLP, STR, SM, EMB, AUD, DES, EDU, SWD, APS, PLC)**

---

## 体系目次

- [1. エグゼクティブサマリー ＆ 設計哲学](#1-エグゼクティブサマリー--設計哲学)
  - [1.1 目的：Scheme と C99 を共通基盤で捌く多言語フロントエンド](#11-目的scheme-と-c99-を共通基盤で捌く多言語フロントエンド)
  - [1.2 「C 言語サポート」を Scheme コンパイラ／メタコンパイラの飛躍台とする思想](#12-c-言語サポートを-scheme-コンパイラメタコンパイラの飛躍台とする思想)
- [2. Clang フロントエンド対比 ＆ サブシステム責務マトリクス](#2-clang-フロントエンド対比--サブシステム責務マトリクス)
  - [2.1 フロントエンドパイプライン構成の完全マッピング](#21-フロントエンドパイプライン構成の完全マッピング)
  - [2.2 フロントエンドとバックエンド（DSN-33-13）のシステム境界](#22-フロントエンドとバックエンドdsn-33-08のシステム境界)
- [3. 多言語フロントエンド共通基盤アーキテクチャ](#3-多言語フロントエンド共通基盤アーキテクチャ)
  - [3.1 第一級ソース位置情報 (Source Span) と来歴追跡 (Issue #824)](#31-第一級ソース位置情報-source-span-と来歴追跡-issue-824)
  - [3.2 統一束縛解決 (Binding ID) とレキシカルスコープ基盤 (Issue #837)](#32-統一束縛解決-binding-id-とレキシカルスコープ基盤-issue-837)
  - [3.3 AST 定数式評価器 (`eval-in-language`) ＆ コンパイル時計算 (CTFE) (Issue #825)](#33-ast-定数式評価器-eval-in-language--コンパイル時計算-ctfe-issue-825)
  - [3.4 純粋 Scheme 数値塔ライブラリ (Bignum ＆ IEEE 754) (Issue #832)](#34-純粋-scheme-数値塔ライブラリ-bignum--ieee-754-issue-832)
  - [3.5 統合 Pretty Diagnostic Reporter (Issue #833)](#35-統合-pretty-diagnostic-reporter-issue-833)
- [4. C99 フロントエンド詳細構成 ＆ LIR Lowering 境界仕様](#4-c99-フロントエンド詳細構成--lir-lowering-境界仕様)
  - [4.1 Compiler Driver ＆ 純粋 Scheme C99 プリプロセッサ](#41-compiler-driver--純粋-scheme-c99-プリプロセッサ)
  - [4.2 C99 Lexer / Parser / Sema と構造体・関数ポインタ型検査](#42-c99-lexer--parser--sema-と構造体関数ポインタ型検査)
  - [4.3 `lower_to_lir.scm` と DSN-33-13 Core Machine LIR 接続契約](#43-lower_to_lirscm-と-dsn-33-08-core-machine-lir-接続契約)
  - [4.4 C99 → C11 段階的拡張アーキテクチャ（CPython 3.12 対応: Phase P0〜P4）](#44-c99--c11-段階的拡張アーキテクチャcpython-312-対応-phase-p0p4)
  - [4.5 Python 3.12 フロントエンド ＆ 専用バイトコード VM アーキテクチャ（Phase Py0・VM-0〜VM-5・Py1）](#45-python-312-フロントエンド--専用バイトコード-vm-アーキテクチャphase-py0vm-0vm-5py1)
- [5. プリコンパイル済みヘッダ (PCH / `.sbi` 拡張) による高速化 (Issue #839)](#5-プリコンパイル済みヘッダ-pch--sbi-拡張-による高速化-issue-839)
- [6. フロントエンド関連 Issue トレーサビリティ ＆ 関連仕様書への委譲マップ](#6-フロントエンド関連-issue-トレーサビリティ--関連仕様書への委譲マップ)

---

## 1. エグゼクティブサマリー ＆ 設計哲学

### 1.1 目的：Scheme と C99 を共通基盤で捌く多言語フロントエンド

本設計書（`DSN-33-11`）は、上位文書 [[DSN-33] PROTEUS 包括設計仕様書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md) および [[DSN-33-12] パス融合＆DAG設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) を継承し、**Proteus のフロントエンドにおいて Scheme（S式）と C99 言語を共通のコンパイラ基盤（Span・Binding ID・CTFE・数値塔・Diagnostic）上で統一的に処理し、[[DSN-33-13]](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) のバックエンドへ引き渡すフロントエンドアーキテクチャ**を規定する。

なお、本設計書の C99 フロントエンドを用いて実際に **C 言語版 Lua 5.x および musl libc をコンパイル・セルフホスト実証する全体計画と Lua 特有要件** は、[[DSN-33-44]](../case_studies/CS-01-lua_547_and_musl_self_hosting.md) に独立して規定する。

### 1.2 「C 言語サポート」を Scheme コンパイラ／メタコンパイラの飛躍台とする思想

従来の言語処理系において、異言語（C 言語）のサポートはしばしば「別個の独立サブシステム」として実装され、コードベースの肥大化と保守破綻を招いてきた。本設計書ではこれと対極のアプローチを採る。**「C 言語という厳密な型・プリプロセッサ・スコープ規則を持つ言語をコンパイルするために必要なフロントエンド基盤」を、Scheme コンパイラ自身、Scheme インタプリタ、およびメタコンパイラの共通資産として還元・昇華させる**。

```mermaid
flowchart TD
    subgraph CommonFE ["多言語フロントエンド共通基盤 (DSN-33-11)"]
        Span["(824) Source Span 第一級メタデータ"]
        Bind["(837) Binding ID ＆ 統一スコープ環境"]
        CTFE["(825) eval-in-language (CTFE 定数評価)"]
        Num["(832) 純粋 Scheme 数値塔 (Bignum/IEEE754)"]
        Diag["(833) 統合 Pretty Diagnostic Reporter"]
        PCH["(839) AST/HIR シリアライズ (.sbi / PCH)"]
    end

    subgraph Frontends ["言語別フロントエンド"]
        Scheme["Scheme フロントエンド<br/>(proteus/frontend/)"]
        C99["C99 フロントエンド<br/>(frontend_c/)"]
    end

    CommonFE --> Scheme
    CommonFE --> C99
    Scheme -->|"Managed Dialect (DSN-33-13)"| BE["DSN-33-13 バックエンド層"]
    C99 -->|"Core Machine LIR (DSN-33-13)"| BE
```

これにより以下の好循環を確立する：
1. **共通の誤り報告・来歴追跡**: `Source Span`（#824）と `Pretty Diagnostic Reporter`（#833）により、C マクロ展開エラーと Scheme 衛生的マクロ展開エラーを同一フォーマット・同一精度で報告できる。
2. **レキシカル解決の統一**: `Binding ID`（#837）により、C の複雑な名前空間（`typedef`・タグ名・ラベル）と Scheme の Scope Sets を同一の $\alpha$ 変換基盤へ統合する。
3. **クロスコンパイル決定論性**: 外部 libc/GMP に依存しない純粋 Scheme 数値塔（#832）と AST 定数評価器（#825）により、コンパイル時の定数式評価（C の `#if` や Scheme の `cp0` 畳み込み）がホスト環境に左右されず 100% 決定論的に動作する。

---

## 2. Clang フロントエンド対比 ＆ サブシステム責務マトリクス

### 2.1 フロントエンドパイプライン構成の完全マッピング

| Clang 構成要素 | Proteus フロントエンド担当サブシステム | ステータス | 対応 Issue |
| :--- | :--- | :---: | :---: |
| **Compiler Driver** (`clang`) | `proteus/driver/c_driver.scm` | 新設 | `-I`, `-D`, `-c`, `-o` 解釈、パイプライン統括 |
| **C Preprocessor** | `frontend_c/preprocessor.scm` | 新設 | `#include`, マクロ展開, `#if` 式評価（#825, #832） |
| **Parser & Sema** | `frontend_c/parser.scm` / `sema.scm` | 新設 | Lexer Hack 解消, 型検査, 構造体レイアウト, Binding ID（#837） |
| **PCH** (`.pch`) | `proteus/compiler/sbi.scm` | 拡張 | パース済みヘッダ AST の高速スナップショット保存（#839） |
| **CodeGen Frontend** | `frontend_c/lower_to_lir.scm` | 新設 | C AST $\to$ `DSN-33-13` Core Machine LIR 降格 |
| **Diagnostics** | `proteus/compiler/diagnostic.scm` | 統合 | Clang/Rustc 準拠エラー・警告レンダリング（#833） |

### 2.2 フロントエンドとバックエンド（DSN-33-13）のシステム境界

1. **言語フロントエンド層（本書 `DSN-33-11` の範囲）**:
   - Scheme CST/AST と C99 AST は構文レベルでは独立するが、いずれも **Source Span（#824）** と **Binding ID（#837）** を保持し、**Diagnostic（#833）** を通じて診断を出力する。
2. **LIR への出力契約（`DSN-33-13` への引き渡し境界）**:
   - Scheme フロントエンドは GC・タグ付き値を扱う `Managed Dialect`（[[DSN-33-13 §2.2]](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md#22-managed-runtime-dialect-と-pass-131-lowering-issue-835)）を出力する。
   - C99 フロントエンドは `Managed Dialect` を完全にバイパスし、最初から `Core Machine LIR`（[[DSN-33-13 §2.1]](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md#21-core-machine-lir-の厳格な命令セットと型体系-issue-826)）を直接出力する。

---

## 3. 多言語フロントエンド共通基盤アーキテクチャ

### 3.1 第一級ソース位置情報 (Source Span) と来歴追跡 (Issue #824)

すべての中間表現ノードに以下の不変メタデータを不可分に付与する。
```scheme
;; Source Span レコード定義
(define-record-type <source-span>
  (make-source-span file start-line start-col end-line end-col macro-origin node-id)
  source-span?
  (file         span-file)
  (start-line   span-start-line)
  (start-col    span-start-col)
  (end-line     span-end-line)
  (end-col      span-end-col)
  (macro-origin span-macro-origin) ;; マクロ展開元の Span
  (node-id      span-node-id))
```
- **透過伝播規約**: Nanopass の `define-pass` 出力生成マクロは、入力ノードが置換される際にデフォルトで親ノードの `source-span` を自動維持する。
- **恩恵**: C の `#define` マクロ展開エラー追跡、Scheme の構文エラー・スタックトレース、および [[DSN-33-22]](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) の DWARF デバッグシンボル生成精度が飛躍する。

### 3.2 統一束縛解決 (Binding ID) とレキシカルスコープ基盤 (Issue #837)

C 言語の複雑な識別子スコープ（通常識別子、タグ名 `struct`/`union`/`enum`、`typedef` 名、ラベル名）と Scheme の Scope Sets（衛生的マクロ）を統一的に扱うため、構文解析直後にすべての識別子をユニークな `<binding-id>` と属性メタデータへ $\alpha$ 変換する共通環境管理フレームワーク（`proteus/compiler/binding.scm`）を整備する。
- **Lexer Hack のクリーンな解消**: C パーサが識別子に遭遇した際、スコープマネージャへ `(scope-lookup-kind current-scope sym)` を問い合わせることで、文脈に応じた `TYPEDEF_NAME` / `IDENTIFIER` のトークン分岐を即座に確定する。
- **シャドウイングと名前衝突の完全根絶**: 後続の Lowering パスでは、同名異変数であっても異なる一意 ID（`id:402`, `id:405`）として扱われるため、変数名のプレフィックス付与や名前衝突回避のアドホックなハックが一切不要となる。

### 3.3 AST 定数式評価器 (`eval-in-language`) ＆ コンパイル時計算 (CTFE) (Issue #825)

Nanopass 言語定義に基づき、純粋式ノードを走査してコンパイル時に値を評価する Tree-walk 評価器を標準装備する（ステージ多相メタコンパイラ [[DSN-33-21]](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) の `eval-in-stage` と統合済み）。
- **C 言語側での用途**: `#if` / `#elif` プリプロセッサ定数式の評価、`enum` 列挙定数の値確定、静的配列長 `int a[sizeof(struct foo)];` や `offsetof` のコンパイル時計算。
- **Scheme 側での用途**: マクロ展開時計算、CP0 最適化パスにおける定数伝播・定数畳み込み。

### 3.4 純粋 Scheme 数値塔ライブラリ (Bignum ＆ IEEE 754) (Issue #832)

外部 libc や GMP に一切頼らない、純粋 Scheme 製の多倍長整数（任意精度演算・$2^{64}$ モジュロ演算）および IEEE 754 浮動小数点パーサ（Ryū / Clinger アルゴリズム）を `lib/bignum.scm` および `lib/ieee754.scm` として実装する。
- **フロントエンドでの用途**: C ソースコード内の巨大な 64bit 整数リテラル（`0xFFFFFFFFFFFFFFFFULL`）、16進浮動小数点リテラル（`0x1.8p+1`）、および `#if` 内の 64bit 符号付き／符号なし定数式を、ホスト処理系の数値表現の制約を受けずに正確かつ決定論的にパース・計算する。

### 3.5 統合 Pretty Diagnostic Reporter (Issue #833)

ソースコード行を遅延読み込みし、Clang / Rustc スタイルの美麗なエラー・警告メッセージをターミナルおよびログへ出力する。
```text
error[C0042]: incompatible types when assigning to type 'int' from type 'double'
  --> src/main.c:45:12
   |
45 |     int x = calculate_pi();
   |         -   ^^^^^^^^^^^^^^ expected 'int', found 'double'
   |         |
   |         expected due to this declaration
   = help: use an explicit cast: '(int)calculate_pi()'
```

---

## 4. C99 フロントエンド詳細構成 ＆ LIR Lowering 境界仕様

C99 フロントエンド（`frontend_c/`）は、C 言語で書かれた実用アプリケーション（[[DSN-33-44]](../case_studies/CS-01-lua_547_and_musl_self_hosting.md) で扱う Lua 5.x および musl libc）をコンパイルするための 4 段構成パイプラインを採る。

### 4.1 Compiler Driver ＆ 純粋 Scheme C99 プリプロセッサ

1. **`proteus/driver/c_driver.scm`**: `-I`（インクルードパス）、`-D`（マクロ定義）、`-U`、`-c`（オブジェクト出力）、`-o` 等の標準 C コンパイラフラグを解釈し、複数翻訳単位のビルドを統括する。
2. **`frontend_c/preprocessor.scm`**: 最初から純粋 Scheme で実装する（ホストの `cc -E` はテスト用オラクルとしてのみ使用）。オブジェクト／関数マクロ、可変長マクロ（`...`, `__VA_ARGS__`）、`#` 文字列化、`##` トークン連結、Blue-painted 再帰ガード、および `#if` 定数評価（#825）を処理し、トークン単位の `Source Span`（#824）を維持したまま Lexer/Parser へ渡す。

### 4.2 C99 Lexer / Parser / Sema と構造体・関数ポインタ型検査

1. **`parser.scm` ＆ `tools/grammars/c99.peg` (Issue #915, #931)**: [[DSN-33-22 §3]](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) の Pure Scheme Packrat PEG パーサージェネレータ（CPython PEG / PEP 617 準拠）および左再帰メモ化・順序付き選択を用い、`tools/grammars/c99.peg` から C89/C99 構文解析器を自動合成する。`Binding ID` スコープ表（#837）と連動するセマンティック述語で `typedef` 曖昧性を解消し、型付き準備 AST（`L_c_ast`）を構築する。
2. **`sema.scm`**:
   - **型検査・暗黙変換**: 整数昇格（Integer Promotion）、通常の算術変換、暗黙ポインタ変換、明示的キャスト検証。
   - **複合型レイアウト計算**: SysV AMD64 ABI 準拠の `struct` / `union` メンバオフセット、アライメント、パディング、ビットフィールド幅の確定。
   - **関数ポインタと可変長引数**: `int (*)(lua_State *)` 等の関数ポインタ型シグネチャと `<stdarg.h>` 組み込み型の解決。

### 4.3 `lower_to_lir.scm` と DSN-33-13 Core Machine LIR 接続契約

`frontend_c/lower_to_lir.scm` は、型検査済み C AST を `DSN-33-13` の **Core Machine LIR** へ変換するフロントエンド最終段である。
- ローカル変数は `%alloca` として宣言し、アドレス取得（`&var`）されない純粋スカラ変数を `DSN-33-13` の Pass 132 Braun SSA へ委ねる。
- 制御構造（`if`, `while`, `for`, `do-while`, `switch-case`, `goto`）はすべて基本ブロックと `%jump` / `%branch-if` / `%switch` に展開する。
- 外部関数および C 関数定義には `'sysv` 呼出規約（[[DSN-33-13 §3.2]](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md#32-呼出規約の多重化sysv-amd64-abi-vs-scheme-高速規約-issue-829)）を明示付与し、一切の GC ランタイム命令（Managed Dialect）を出力しない。

### 4.4 C99 → C11 段階的拡張アーキテクチャ（CPython 3.12 対応: Phase P0〜P4）

CPython 3.12 等の C11 コードベースに対応するため、`src/frontends/c99/` を別系統へ複製せず、`-std=c11` / `-std=gnu11` モード切替による **段階的インクリメンタル C11 拡張** として実装する（既定・`-std=c99` の後方互換性を完全維持）。

#### 実装済みの C11 / GNU 互換要素
- `_Atomic` 修飾子／指定子および `<stdatomic.h>`（`__atomic_*` の x86-64 実命令）
- `_Alignof`、無名 `struct` / `union`（`type_layout.scm`）、`__int128_t` / `__uint128_t`
- `-fPIC` / `-shared` 共有ライブラリ生成基盤（`GOTPCREL` / `PLT` / `.rodata` 相対ジャンプテーブル、[[Issue #1244]](../issues/closed/1000-1499/1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)）
- `typeof`、`__attribute__`、`alloca`、`sigsetjmp`、インラインアセンブリ、`-std=c11` / `-std=gnu11` フラグ受理（`c_driver.scm`）

#### CPython 3.12 Phase P0〜P4 ロードマップ
バックエンド／ELF／Portable C 側の詳細要件は [[DSN-33-13 §5.4]](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md#54-c11--cpython-向けバックエンド拡張-fpicelf-tls_alignascomputed-gotoatomic-rmw) および [[§6.2]](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md#62-pass-160-portable-c-バックエンドのセマンティクス同期--差分ファジング-issue-831) を参照のこと。

| Phase | Issue | 主なフロントエンド・統合スコープ | ステータス |
| :---: | :---: | :--- | :---: |
| **P0** | [#1256](../issues/closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md) | CPython 3.12.12 ベースライン実測および C11/GNU/ドライバ ギャップ台帳化（[[DSN-33-49]](../case_studies/CS-03-cpython_312_c11_compilation.md)：Mode A `102/155 PASS`、flag `12/12`） | Closed |
| **P1** | [#1257](../issues/closed/1000-1499/1257-cpython-phase-p1-c11-core-syntax-and-semantics.md) | 動的 `__STDC_VERSION__=201112L`・`__STDC_NO_THREADS__=1`・`__has_*`・`_Static_assert`・`_Alignas`/`<stdalign.h>`・`_Noreturn`/`<stdnoreturn.h>`・`_Generic`・同一型 `typedef`・`u8`/`u`/`U` リテラル | Open (New) |
| **P2** | [#1258](../issues/closed/1000-1499/1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md) | GNU ビルトイン（`clz`/`ctz`/`popcount`/`bswap`/`unreachable`/`constant_p`/`types_compatible_p`/`*_overflow`）・`_Atomic` 暗黙 load/store/RMW 降下・ドライバ互換フラグ | Open (New) |
| **P3** | [#1259](../issues/closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md) | CPython 3.12 コア `libpython` ＆ `python` 実行ファイルビルド（`--without-computed-gotos`）・基本回帰実証 | Open (New) |
| **P4** | [#1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md) | 動的拡張 `.so`・ELF TLS（`_Thread_local` / `__thread`）・Computed Goto（`&&label` / `goto *`）フロントエンド/LIR 配線と性能実証 | Closed |

### 4.5 Python 3.12 フロントエンド ＆ 専用バイトコード VM アーキテクチャ（Phase Py0・VM-0〜VM-5・Py1）

CPython 3.12 の C11 ソース自体を `proteus-cc` でコンパイルする実証（[[CS-03]](../case_studies/CS-03-cpython_312_c11_compilation.md)）とは別に、**Proteus のフロントエンドで Python 3.12（`.py` ソースおよび `.pyc` バイナリ）を第一級入力言語として直接実行する専用バイトコード VM 路線**（`src/frontends/python/`）を規定する。既存 Scheme / C99 フロントエンドおよびブラウザ Wasm バジェット（`+0 B` / `0 diff`）と完全に隔離されたモジュール群として段階的に構築する。

専用 VM を中核に据えることで、**(1) `.pyc` 直接実行・`dis`/`sys.monitoring`/`f_lasti` 互換**、**(2) ゼロ `call/cc` の第一級ヒープ `<py-frame>` による決定論的ジェネレータ／コルーチン**、**(3) Proteus Meta-Tracing JIT（`DSN-33-23`）および Direct Cogen（`DSN-33-22`）による自動ネイティブ化・コンパイラ導出** を同時に成立させる。

```mermaid
flowchart TD
    PySrc[".py ソース (Python 3.12)<br/>UTF-8 / BOM / PEP 263"] --> P0["Phase Py0 完了済 (#1461):<br/>tokenizer / L_py_ast / scope_legb / token_runtime"]
    P0 --> P1["Phase Py1 (#1467):<br/>python312.peg (PEP 617) + emit_scheme トークンモード"]
    P1 --> BCC["Phase VM-5 (#1468): Bytecode Compiler<br/>L_py_ast + LEGB -&gt; &lt;py-code&gt; / .pyc"]

    PycBin[".pyc バイナリ<br/>(Magic 0xcb0d0d0a / PEP 552)"] --> Mar["Phase VM-0 (#1462):<br/>marshal v4 デコーダ + 検証器"]

    BCC --> CodeObj["&lt;py-code&gt; オブジェクト<br/>(Wordcode / co_exceptiontable / co_linetable)"]
    Mar --> CodeObj

    CodeObj --> VM["Python 3.12 Bytecode VM (#1463-#1465)<br/>&lt;py-frame&gt; / 119 基本命令 + PEP 659 CACHE"]
    VM --> RT["Python 3.12 オブジェクトモデル &amp; builtins<br/>(Proteus GC / bignum / ieee754 / 挿入順 dict 再利用)"]

    VM -.->|"jit-merge-point (DSN-33-23)"| JIT["Phase VM-4 (#1466): Meta-Tracing JIT<br/>(仮想化縮退 -&gt; LIR -&gt; W^X + 無損失 Deopt)"]
    VM -.->|"code=Now, frame=Later (DSN-33-22)"| Cogen["Phase VM-4 (#1466): Direct Cogen<br/>(.pyc -&gt; ELF/Wasm / py312c 自動導出)"]
```

#### Phase Py0・VM-0〜VM-5・Py1 段階実装ロードマップ

`.pyc` 直接実行ルート（`VM-0`〜`VM-3`）をフルパーサ（`Py1`）より先行させることで、最初のマイルストーンからホスト Python 3.12.3 生成 `.pyc` に対する差分オラクル検証を回す。

| Phase | Issue | 主なスコープ | ステータス |
| :---: | :---: | :--- | :---: |
| **Py0** | [#1461](../issues/closed/1000-1499/1461-python-3-12-frontend-preparation-token-peg-tokenizer-ast-legb.md) | Token-Stream PEG ランタイム（`token_runtime.scm`）、Python 3.12 オフサイド＆PEP 701 トークナイザ（`tokenizer.scm`）、`L_py_ast`＆検証器（`py_lang.scm`）、LEGB/PEP 709/PEP 695 スコープ解析（`scope_legb.scm`）、垂直スライス・スモークパーサ（`frontend_prep.scm`）、CPython 3.12 `tokenize` 差分オラクル | Closed |
| **VM-0** | [#1462](../issues/1462-python-3-12-pyc-marshal-v4-loader-code-obj-and-bytecode-verifier.md) | 16B `.pyc` ヘッダ（`0xcb0d0d0a` / PEP 552）、`marshal` v4 デコーダ（`FLAG_REF`・`bignum`）、`<py-code>`（全 21 `CodeType` 属性）、Wordcode/`EXTENDED_ARG`/`CACHE`、PEP 626 `co_exceptiontable`・PEP 626/657 `co_linetable` デコーダ、ロード時検証器、`dis.dis()` 差分オラクル | Open (New) |
| **VM-1** | [#1463](../issues/1463-python-3-12-vm-core-frame-object-model-and-tier0-opcodes.md) | ヒープ `<py-frame>`、統一 `<py-obj>`（GC/`bignum`/`ieee754`/挿入順保持 `dict`/`set` 再利用）、最小 `builtins`、**Tier 0 約 40 基本命令**、CPython 3.12.3 `.pyc` 差分実行 | Open (New) |
| **VM-2** | [#1464](../issues/1464-python-3-12-vm-tier1-closures-oop-exceptions-with-import-and-intrinsics.md) | **Tier 1 約 45 命令**: クロージャ（`cell`/`free`）、クラス・C3 MRO・ディスクリプタ・ダンダー、例外階層／`except*`（`co_exceptiontable` 二分探索）、`with`、`import`、PEP 701 `FORMAT_VALUE`、PEP 695/654 `CALL_INTRINSIC_1/2` | Open (New) |
| **VM-3** | [#1465](../issues/1465-python-3-12-vm-tier2-generators-pattern-matching-async-and-monitoring.md) | **Tier 2 約 34 命令 ＋ `INSTRUMENTED_*`**: ゼロ `call/cc` ジェネレータ/`yield from`、PEP 634 `match`/`case`、`async`/`await`（Synapse 接続境界）、PEP 669 `sys.monitoring` / `sys._getframe` / `f_lasti` 互換 | Open (New) |
| **VM-4** | [#1466](../issues/1466-python-3-12-vm-meta-tracing-jit-inline-cache-and-direct-cogen.md) | PEP 659 `CACHE` インラインキャッシュ、Proteus Meta-Tracing JIT（`jit-merge-point`/Green-Red/仮想化/無損失 Deopt）、Direct Cogen ステージ多相 VM（`.pyc` → ELF/Wasm、`py312c` 導出）、三重差分オラクル＆ベンチマーク | Open (New) |
| **Py1** | [#1467](../issues/1467-python-3-12-full-peg-grammar-token-emitter-and-ast-diff-oracle.md) | 完全 `src/peg/grammars/python312.peg`（PEP 617）、`emit_scheme.scm` トークンモード、PEP 263 デコード＆Unicode NFKC 正規化（#1461 引継ぎ）、CPython 3.12.3 `ast.dump()` 差分オラクル | Open (New) |
| **VM-5** | [#1468](../issues/1468-python-3-12-bytecode-compiler-pyc-serializer-and-proteus-py-driver.md) | バイトコードコンパイラ（CFG/PEP 709 インライン化/ピープホール/`EXTENDED_ARG` 不動点/`co_stacksize`/`CACHE`/`co_exceptiontable`/`co_linetable`）、`marshal` v4 シリアライザ＆`.pyc` 出力、`compile()`/`eval()`/`exec()`、`proteus-py` / `--frontend=python` 統合、双方向 `.pyc` 相互運用 | Open (New) |

#### セキュリティ・リソース予算（Fail-Closed）

| 検査項目 | CWE | 上限値 / 挙動 |
| :--- | :---: | :--- |
| ソース内 NUL バイト / タブ・スペース混在 / 不正デデント / 括弧不整合 | CWE-20 | `SyntaxError` / `TabError` / `IndentationError` で即時 Fail-Closed |
| `.pyc` 不正 magic・切り詰め・未定義 `marshal` タグ・範囲外 `FLAG_REF`/定数/変数 | CWE-20 / CWE-502 | ロード時に Fail-Closed 拒否 |
| 不正 opcode・不正ジャンプ先・`CACHE` 語数不一致・`co_stacksize` 超過リスク | CWE-20 / CWE-502 | バイトコード静的検証器でロード時拒否 |
| `import` モジュールパス探索（パストラバーサル / NUL バイト） | CWE-22 | パス検証で Fail-Closed 拒否 |
| トークン数 / インデント深度 / 括弧深度 / f-string 深度 / PEG 再帰深度 | CWE-400 | `500,000` / `100` / `200` / `32` / `2,048` 超過を拒否 |
| AST 再帰深度（`verify-py-ast`） / VM フレーム再帰深度 | CWE-674 | `1,024` / `1,000`（`sys.getrecursionlimit()` 相当）超過を拒否 |
| `marshal` 再帰深度 / 要素数 / VM 実行 Fuel / JIT トレース長 | CWE-400 | 規定上限超過で Fail-Closed 停止 |
| 診断出力の制御文字 | CWE-117 | `peg-tok:format-error` でサニタイズ |

---

## 5. プリコンパイル済みヘッダ (PCH / `.sbi` 拡張) による高速化 (Issue #839)

C の巨大な標準ヘッダ群（musl libc ヘッダ等 約 2 万行）や Lua 共通ヘッダを翻訳単位ごとにゼロからプリプロセス・構文解析するオーバーヘッドを排除するため、既存の `.sbi`（Scheme Binary Interface）機構をフロントエンド AST スナップショットへ拡張する（`proteus/compiler/sbi.scm`）。
- よく参照される標準ヘッダ群を一度だけパース・意味解析（Binding ID・型テーブル確定）した結果を `musl_headers.sbi` 等として永続化。
- 2 回目以降の翻訳単位コンパイルでは 5ms 以内にメモリへ再ロードし、3 万行規模の C ソースを数秒以内で処理できるスループットを担保する。

---

## 6. フロントエンド関連 Issue トレーサビリティ ＆ 関連仕様書への委譲マップ

### 6.1 本設計書（DSN-33-11 フロントエンド基盤）担当 Issue 一覧

| Issue ID | 概要 | 対応章節 | ステータス |
| :---: | :--- | :---: | :---: |
| **#824** | Nanopass Source Span メタデータ第一級サポート | §3.1 | Closed |
| **#825** | `eval-in-language` (CTFE 定数式評価器) | §3.3 | Closed |
| **#832** | 純粋 Scheme 数値塔ライブラリ (Bignum ＆ IEEE 754) | §3.4 | Closed |
| **#833** | 統合 Pretty Diagnostic Reporter | §3.5 | Closed |
| **#837** | 統一束縛解決 (Binding ID) ＆ スコープ環境基盤 | §3.2 | Closed |
| **#839** | 中間表現シリアライズ (`.sbi` 拡張 / PCH) | §5 | Closed |
| **#1256** | [CPython 3.12 Phase P0: C11 ベースライン実測・ギャップ台帳化](../issues/closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md) | §4.4 | Closed |
| **#1257** | [CPython 3.12 Phase P1: C11 中核構文・意味解析拡張](../issues/closed/1000-1499/1257-cpython-phase-p1-c11-core-syntax-and-semantics.md) | §4.4 | Closed |
| **#1258** | [CPython 3.12 Phase P2: GNU ビルトイン・`_Atomic` 暗黙 RMW・ドライバ互換拡張](../issues/closed/1000-1499/1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md) | §4.4 | Closed |
| **#1259** | [CPython 3.12 Phase P3: コア `libpython` ＆ `python` 実行ファイルビルド・基本回帰実証](../issues/closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md) | §4.4 | Closed |
| **#1260** | [CPython 3.12 Phase P4: 動的拡張 `.so`・ELF TLS・Computed Goto 実装と性能実証](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md) | §4.4 | Closed |
| **#1262–#1264** | CPython 3.13–3.15 対応（[3.13](../issues/1262-cpython-3-13-compilation-mimalloc-and-free-threaded-build.md) / [3.14](../issues/1263-cpython-3-14-compilation-official-free-threaded-and-tail-call-interpreter.md) / [3.15](../issues/1264-cpython-3-15-compilation-abi3t-mimalloc-raw-and-jit-tracing.md)） | §4.4 | Open |
| **#1310** | [モジュールヘッダ二重管理解消 ＆ クロスモジュール export 静的整合性ゲート](../issues/closed/1000-1499/1310-static-module-header-export-checker-and-ssot-unification.md) | §3.2 | Closed |
| **#1315** | [C99 `sema` 後 Self-SAST 構造体メンバ配列・`memcpy`・ループ境界監査](../issues/closed/1000-1499/1315-c99-sema-sast-struct-array-memcpy-and-loop-bound-audit.md) | §4.4 | Closed |
| **#1321** | [CPython 3.12 公式 `Lib/test` 差動検証 Tier 1（101 スイート 0 退行）＆ `.o` 二分探索](../issues/closed/1000-1499/1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md) | §4.4 | Closed |
| **#1322** | [CPython 3.12 公式 `regrtest` 差動検証 Tier 2（73/73 `.so`・全 492 スイート 0 未追跡退行）](../issues/closed/1000-1499/1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md) | §4.4 | Closed |
| **#1386** | [x86-64 SysV ABI 80-bit x87 `long double` (`f80`, `sizeof=16`, `st(0)`) 対応（`test_ctypes` 524/524 PASS）](../issues/closed/1000-1499/1386-c99-x86-64-x87-80bit-long-double-abi-for-libffi-and-ctypes.md) | §4.4 | Closed |
| **#1387** | [DWARF-4 `.debug_info` 型・静的関数 DIE ＆ `.debug_frame` 出力（`test_gdb` 5/5 `MATCH_PASS`・`-u cpu` 27/27 OK）](../issues/closed/1000-1499/1387-c99-dwarf4-debug-info-type-and-static-subprogram-dies-for-gdb.md) | §4.4 | Closed |
| **#1375** | [コンパイル時 Peak RSS 削減（`cp0`/`0-CFA`/`cogen` 特殊化共通予算・メモ表一本化 ＆ ソースピン留め監査）](../issues/closed/1000-1499/1375-mem-compile-time-unified-spec-budget-and-source-pinning-audit.md) | §3.1, §3.3 | Closed |
| **#1461** | [Python 3.12 フロントエンド受け入れ基盤整備（Phase Py0: Token-Stream PEG・PEP 701 トークナイザ・`L_py_ast`・LEGB スコープ解析）](../issues/closed/1000-1499/1461-python-3-12-frontend-preparation-token-peg-tokenizer-ast-legb.md) | §4.5 | Closed |
| **#1462–#1468** | Python 3.12 専用バイトコード VM・パーサ・JIT/Cogen・コンパイラ（[VM-0 #1462](../issues/1462-python-3-12-pyc-marshal-v4-loader-code-obj-and-bytecode-verifier.md) / [VM-1 #1463](../issues/1463-python-3-12-vm-core-frame-object-model-and-tier0-opcodes.md) / [VM-2 #1464](../issues/1464-python-3-12-vm-tier1-closures-oop-exceptions-with-import-and-intrinsics.md) / [VM-3 #1465](../issues/1465-python-3-12-vm-tier2-generators-pattern-matching-async-and-monitoring.md) / [VM-4 #1466](../issues/1466-python-3-12-vm-meta-tracing-jit-inline-cache-and-direct-cogen.md) / [Py1 #1467](../issues/1467-python-3-12-full-peg-grammar-token-emitter-and-ast-diff-oracle.md) / [VM-5 #1468](../issues/1468-python-3-12-bytecode-compiler-pyc-serializer-and-proteus-py-driver.md)） | §4.5 | Open |

### 6.2 関連設計書への責務委譲マップ

- **バックエンド・LIR・ABI・ELF リンカ・参照 VM・C11 バックエンド拡張**: [[DSN-33-13] Proteus 型付き機械語 LIR ＆ 多重バックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（Issue #826, #827, #828, #829, #830, #831, #834, #835, #836, #838, #840, #889, #890, #1244, #1256–#1260）
- **C99 フロントエンド経由の Lua 5.x コンパイル ＆ musl libc セルフホスト実証（S0〜S9 ロードマップ・4大裁定規準・DDC）**: [[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証設計書](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)
- **Gauche 0.9.15 コンパイル・Boehm GC・`-fPIC` 共有ライブラリ・クロス・ブートストラップ実証（Phase G0〜G5）**: [[DSN-33-47] Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証設計書](../case_studies/CS-02-gauche_0915_and_boehm_gc.md)
- **CPython 3.12 (C11) コンパイル・Phase P0 実測ベースライン ＆ P1〜P4 ロードマップ**: [[DSN-33-49] Proteus CPython 3.12 (C11) コンパイル ＆ 段階的 C11 拡張アーキテクチャ設計書](../case_studies/CS-03-cpython_312_c11_compilation.md)
- **Python 3.12 専用 VM の Token-Stream PEG 合成（[#1467](../issues/1467-python-3-12-full-peg-grammar-token-emitter-and-ast-diff-oracle.md)）・ステージ多相 VM / Direct Cogen（[#1466](../issues/1466-python-3-12-vm-meta-tracing-jit-inline-cache-and-direct-cogen.md)）**: [[DSN-33-22] 言語ワークベンチ ＆ Direct Cogen 設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- **Python 3.12 専用 VM の Meta-Tracing JIT 統合（`jit-merge-point` / 仮想化 / 無損失 Deopt, [#1466](../issues/1466-python-3-12-vm-meta-tracing-jit-inline-cache-and-direct-cogen.md)）**: [[DSN-33-23] バイトコード VM・Tiered JIT ＆ メタトレーシング JIT 設計書](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
- **Python 3.12 `async`/`await` と M:N 並行ランタイム連携（[#1465](../issues/1465-python-3-12-vm-tier2-generators-pattern-matching-async-and-monitoring.md)）**: [[DSN-37] Synapse 二面並行ランタイム設計書](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
