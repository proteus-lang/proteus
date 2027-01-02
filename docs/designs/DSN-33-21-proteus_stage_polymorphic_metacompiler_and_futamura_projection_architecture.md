# [DSN-33-21] ステージ多相メタコンパイラ ＆ 二村射影設計書（`Now`/`Later`・PSDS・インタプリタ合成）
## 〜 二村射影の工学的具現化・Now/Later ステージ多相辞書・Nanopass 階層消去・フィールド粒度 PSDS BTA・異種混合 CPU/GPU 特化による自己相似コンパイラ基盤 〜

- **文書番号**: `DSN-33-21` *(旧 `DSN-33-03` / 旧 `DSN-33-43` Scheme インタプリタ自動生成統合)*
- **上位文書**: [[DSN-33] PROTEUS 包括設計仕様書: S式メタコンパイラ基盤 ＆ 多重バックエンドトランスレーションアーキテクチャ](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連個別仕様書**: 
  - [[DSN-33-11] Proteus 多言語フロントエンド（C99/Scheme）共通基盤 ＆ 構文・意味解析・CTFE アーキテクチャ設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [[DSN-33-12] Proteus 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [[DSN-33-13] Proteus 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重バックエンド（x86-64 / Portable C / ELF リンカ / 参照 VM）アーキテクチャ設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-22] Proteus 言語ワークベンチ（Language Workbench）: ゲスト言語オブジェクトモデル・PEG構文解析フロントエンド・Direct Cogen コンパイラ自動生成 ＆ デバッグ透過性アーキテクチャ設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [[DSN-33-23] Proteus 内因的メタトレーシング JIT アーキテクチャ包括設計書](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
  - [[DSN-33-43] Proteus 3方式統合・二村射影 Scheme インタプリタ自動生成・双対導出 ＆ メタ循環統合アーキテクチャ設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-31] Proteus Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証アーキテクチャ設計書](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)
  - [[DSN-33-41] ILisp・Proteus AOT・Proteus JIT 3種実行系 継続的性能評価・ベンチマーク基盤設計書](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
- **文書ステータス**: `APPROVED / ARCHITECTURE-SPECIFICATION`
- **対象サブシステム**:
  - `proteus/compiler/` (`eval_in_language.scm`, `nanopass.scm`, `nanopass_meta.scm`, `dataflow.scm`, `verifier.scm`, `diagnostic.scm`, `pass_manager.scm`, `binding.scm`)
  - `proteus/frontend/` (CST to HIR, マクロ展開, ステージ多相脱糖)
  - `proteus/lir/` (MIR to LIR lower, 型付き機械語)
  - `proteus/backend/` (ELF/C99 コード生成, `.rodata` 不変値配置)
  - `proteus/vm/` (`lir_interpreter.scm` 参照仮想マシン)
- **関連設計書**:
  - [[DSN-31] ILisp R7RS Core Architecture Specification](DSN-31-ilisp_r7rs_intelligence_lisp_architecture_specification.md)
  - [[DSN-33-31] Proteus Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [[DSN-37] Synapse Dual-Plane Concurrent Runtime Architecture](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
- **【主査・報告】 IT Specialist (Programming Languages & Compilers / PLC), Systems Architect (SA), Software Development (SWD)**
- **【共同主査】 Project Manager (PM), Information Security Specialist (SEC), Software Quality Assurance Specialist (QA), Systems Auditor (AUD)**
- **【参画・協調】 16 大専門エージェント全員 (PM, SEC, SA, QA, DBA, NET, NLP, STR, SM, EMB, AUD, DES, EDU, SWD, APS, PLC)**

---

## 体系目次

- [1. エグゼクティブサマリー ＆ 設計哲学](#1-エグゼクティブサマリー--設計哲学)
  - [1.1 背景と課題：部分評価の理想と実用コンパイラの断絶](#11-背景と課題部分評価の理想と実用コンパイラの断絶)
  - [1.2 フラクタル構造（メタ循環タワー）と実行時平坦化（Tower Collapse）](#12-フラクタル構造メタ循環タワーと実行時平坦化tower-collapse)
  - [1.3 DSN-33, DSN-33-12, DSN-33-11 との整合と責務境界マトリクス](#13-dsn-33-dsn-33-01-dsn-33-02-との整合と責務境界マトリクス)
- [2. 二村射影の現代的定式化と Direct Cogen アーキテクチャ](#2-二村射影の現代的定式化と-direct-cogen-アーキテクチャ)
  - [2.1 第1二村射影：ステージ多相辞書による残余化 (Residualization)](#21-第1二村射影ステージ多相辞書による残余化-residualization)
  - [2.2 第2二村射影：Nanopass による決定論的 Cogen 代替](#22-第2二村射影nanopass-による決定論的-cogen-代替)
  - [2.3 第3二村射影：Picopass 合成による走査自動導出](#23-第3二村射影picopass-合成による走査自動導出)
  - [2.4 不動点方程式とセルフホスティング固定点（Stage 1 → 2 → 3）](#24-不動点方程式とセルフホスティング固定点stage-1--2--3)
  - [2.5 ハイブリッド部分評価（Offline BTA × Online PSDS 簡約）の数理モデル](#25-ハイブリッド部分評価offline-bta--online-psds-簡約の数理モデル)
  - [2.6 多層タワー（$N$ ステージ）におけるレベル遷移規則（相対レベル方式 vs パイプライン連鎖方式）](#26-多層タワーn-ステージにおけるレベル遷移規則相対レベル方式-vs-パイプライン連鎖方式)
- [3. ステージ多相評価器（Stage-Polymorphic Evaluator）詳細設計](#3-ステージ多相評価器stage-polymorphic-evaluator詳細設計)
  - [3.1 `<stage-dict>` レコードと辞書渡しプロトコル](#31-stage-dict-レコードと辞書渡しプロトコル)
  - [3.2 `Now` 辞書（即時計算・CTFE・オラクル評価）](#32-now-辞書即時計算ctfeオラクル評価)
  - [3.3 `Later` 辞書（残余化・MIR-ANF 生成）](#33-later-辞書残余化mir-anf-生成)
  - [3.4 部分静的データ構造（PSDS）と二重ソース位置情報（Dual Source Span）](#34-部分静的データ構造psdsと二重ソース位置情報dual-source-span)
  - [3.5 `eval-in-stage` コアループ仕様と安全リソースバウンド (Fuel/Depth)](#35-eval-in-stage-コアループ仕様と安全リソースバウンド-fueldepth)
  - [3.6 単一ソース意味論オラクル（Single-Source Semantic Oracle）と多層差分検証](#36-単一ソース意味論オラクルsingle-source-semantic-oracleと多層差分検証)
  - [3.7 評価器自身のセルフホスト記述規約（No-set! / Fixed-Arity / Box化規準）](#37-評価器自身のセルフホスト記述規約no-set--fixed-arity--box化規準)
- [4. 束縛時間解析（BTA）と越境ガード（CSP 制御）](#4-束縛時間解析btaと越境ガードcsp-制御)
  - [4.1 4値束縛時間束（Lattice）モデル](#41-4値束縛時間束latticeモデル)
  - [4.2 越境規則（Cross-Stage Persistence）と動的分岐下の副作用・例外降格規約](#42-越境規則cross-stage-persistenceと動的分岐下の副作用例外降格規約)
  - [4.3 コンパイル時診断 S式仕様（Dual Span 伝播 Reporter #833 準拠）](#43-コンパイル時診断-s式仕様dual-span-伝播-reporter-833-準拠)
  - [4.4 メタモルフィック健全性定理（Metamorphic Soundness Theorem）と自動ファジング](#44-メタモルフィック健全性定理metamorphic-soundness-theoremと自動ファジング)
- [5. 特殊化エンジンと停止性保証（Hard Limits ＆ Generalization）](#5-特殊化エンジンと停止性保証hard-limits--generalization)
  - [5.1 メモ化テーブルと射影キー設計](#51-メモ化テーブルと射影キー設計)
  - [5.2 多重特殊化上限と入れ子深度制御](#52-多重特殊化上限と入れ子深度制御)
  - [5.3 一般化（Widening）と残余関数（Residual Lambda）の切り離し](#53-一般化wideningと残余関数residual-lambdaの切り離し)
  - [5.4 残余関数の Contification 保証条件（相互末尾再帰の単一ループ融合制約）](#54-残余関数の-contification-保証条件相互末尾再帰の単一ループ融合制約)
- [6. Nanopass 差分言語（`extends`）による階層消去証明](#6-nanopass-差分言語extendsによる階層消去証明)
  - [6.1 `L-StagePoly` 言語定義（メタ構文の導入）](#61-l-stagepoly-言語定義メタ構文の導入)
  - [6.2 `L-Residual-ANF` 言語定義（メタ構文の完全除外 `-`）](#62-l-residual-anf-言語定義メタ構文の完全除外--)
  - [6.3 Nanopass Verifier による文法消去アサーション](#63-nanopass-verifier-による文法消去アサーション)
- [7. 二層分離モデル（Control Plane vs Restricted Data Plane）ランタイム統合](#7-二層分離モデルcontrol-plane-vs-restricted-data-planeランタイム統合)
  - [7.1 Control Plane (R7RS full + `call/cc` + GC) の責務](#71-control-plane-r7rs-full--callcc--gc-の責務)
  - [7.2 Restricted Data Plane (Arena Bump + Perceus FBIP + Braun SSA) の責務](#72-restricted-data-plane-arena-bump--perceus-fbip--braun-ssa-の責務)
  - [7.3 境界データ変換（`freeze!`, 循環グラフ直列化, .rodata 上限チェック）](#73-境界データ変換freeze-循環グラフ直列化-rodata-上限チェック)
- [8. 実装ロードマップ ＆ 品質ゲート](#8-実装ロードマップ--品質ゲート)
  - [8.1 フェーズ別移行スケジュール（Phase P1 〜 P4）](#81-フェーズ別移行スケジュールphase-p1--p4)
  - [8.2 全 17 Issue（#870〜#886）トレーサビリティマップ](#82-全-17-issue870886トレーサビリティマップ)
  - [8.3 4大品質ゲート遵守規準](#83-4大品質ゲート遵守規準)

---

## 1. エグゼクティブサマリー ＆ 設計哲学

### 1.1 背景と課題：部分評価の理想と実用コンパイラの断絶
二村射影（Futamura Projections, 1971）は、プログラムの特殊化（部分評価器 $\mathrm{mix}$）によって「インタプリタから目的コード（第1射影）」「コンパイラ（第2射影）」「コンパイラ生成器（第3射影）」が自動導出されることを示した計算機科学の代表的理論である。しかし、従来の汎用部分評価系（Similix, J-Mix 等）や古典的 Lisp 処理系には以下の致命的な工学的課題が存在した。

1. **多重自己適用の停止性爆発**: $\mathrm{mix}(\mathrm{mix}, \mathrm{mix})$ の多重自己適用は、再帰関数の展開停止判定が決定不能であり、コードサイズ爆発（Code Bloat）または無限ループを誘発する。
2. **動的ディスパッチの残存**: ナイーブな部分評価では、インタプリタの環境探索や型タグ検査が残余コードに混入し、C言語手書きコンパイラに遠く及ばない実行速度に留まる。
3. **安全性の未検証な越境**: コンパイル時（メタ層）の可変状態（`set!`）やホスト継続（`call/cc`）がターゲット実行層に不当に漏洩（Cross-Stage Persistence の破綻）し、クラッシュや情報漏洩（CWE-400 / CWE-704）を招く。

本設計書（`DSN-33-21`）は、これらの課題を **「Nanopass Framework による決定論的 Direct Cogen」**、**「辞書渡しステージ多相評価器（`Value @ α` + `Now/Later`）」**、**「Partially Static Data Structures (PSDS) に対応した型ベース束縛時間解析（BTA）」**、および **「Control Plane / Data Plane 二層分離」** の融合により完全に解決・具現化する。

### 1.2 フラクタル構造（メタ循環タワー）と実行時平坦化（Tower Collapse）
Proteus のアーキテクチャは、言語定義とコンパイラ自身が自己相似をなすフラクタル構造を持つ。

```mermaid
flowchart TD
    subgraph Fractal_Tower ["記述時: メタ循環タワー (Fractal Meta-Circular Tower)"]
        L3["L3: 独自ドメイン DSL / マイクロ Python"]
        L2["L2: 拡張 Scheme (R7RS + マクロ + ステージ属性)"]
        L1["L1: Proteus Core S-Expr (純粋関数型サブセット)"]
        L0["L0: Typed Machine LIR / C99"]
        L3 -->|Int_3 in L2| L2
        L2 -->|Int_2 in L1| L1
        L1 -->|Int_1 in L0| L0
    end

    subgraph Collapse_Process ["コンパイル時: 部分評価 ＆ Nanopass 階層消去 (Collapse)"]
        StagePoly["ステージ多相評価器 (eval-in-stage)"]
        Dict["Now 辞書 (静的項蒸発) + Later 辞書 (MIR 生成)"]
        Verifier["Nanopass Extends (メタ構文の完全除外アサーション)"]
        StagePoly --> Dict
        Dict --> Verifier
    end

    subgraph Native_Flat ["実行時: 平坦化単層ネイティブバイナリ (Flat Native Binary)"]
        TargetELF["x86-64 ELF / AArch64 / C99"]
        DispatchZero["命令ディスパッチ・環境探索・型検査 = 0 コスト (直接分岐・即値)"]
        TargetELF --- DispatchZero
    end

    Fractal_Tower ==> Collapse_Process
    Collapse_Process ==> Native_Flat
```

* **記述時のフラクタル性**: ユーザーは任意の言語 $L_n$ のインタプリタを、下位言語 $L_{n-1}$ のステージ多相プリミティブを用いて簡潔に記述できる。
* **実行時の平坦化（Tower Collapse）**: 第1二村射影を適用することで、各層の構文解析ループ・命令フェッチ・環境走査がコンパイル時（`Now`）にすべて蒸発し、残余コード（`Later`）は入れ子コストがゼロの単層ネイティブ機械語（または C99）へ凝縮される。

### 1.3 DSN-33, DSN-33-12, DSN-33-11 との整合と責務境界マトリクス

本設計書は、既存の DSN-33 ファミリーと完全に整合し、相互補完関係を結ぶ。

| 設計書番号 | 表題・対象領域 | 本書（DSN-33-21）との責務境界と連携 |
| :--- | :--- | :--- |
| **[[DSN-33]](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)** | **PROTEUS 包括設計仕様書**<br>（最上位アーキテクチャ） | メモリモデル（Tagged Pointer）、ブートストラップ連鎖（Stage 1〜3）、および第 7 章の Pure Scheme 完結型メタコンパイラ思想に対する**具体的数理・実装モデルを DSN-33-21 が提供**。 |
| **[[DSN-33-12]](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)** | **4階層パス融合＆DAG設計書**<br>（コンパイラ内部変換基盤） | DSN-33-12 の Nanopass/Picopass 融合基盤上で、DSN-33-21 が**文法階層消去（`extends`）とステージ多相パスマネージャを駆動**。 |
| **[[DSN-33-11]](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)** | **多言語フロントエンド共通基盤**<br>（構文・意味解析・CTFE） | DSN-33-11 の `eval-in-language` (Issue #825) と Pretty Diagnostic (Issue #833) を**ステージ多相辞書 `<stage-dict>` および BTA 越境ガードとして昇華・具現化**。 |
| **[[DSN-33-13]](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)** | **型付き機械語 LIR ＆ バックエンド**<br>（LIR・ABI・ELF・参照 VM） | 残余 `L-Residual-ANF` の Core LIR 降格ブリッジ (Issue #889) および凍結データの `.rodata` 直接配置 (Issue #890) を担当。 |
| **`DSN-33-21`**<br>(本書) | **ステージ多相メタコンパイラ＆二村射影**<br>（メタ計算・部分評価・階層平坦化） | **二村射影、BTA、Partially Static Data Structures、停止性保証、および Control/Data Plane 二層境界の形式仕様を全統括**。 |

---

## 2. 二村射影の現代的定式化と Direct Cogen アーキテクチャ

### 2.1 第1二村射影：ステージ多相辞書による残余化 (Residualization)
プログラムの意味論を $\mathcal{E}$、部分評価器を $\mathrm{mix}$ とする。
インタプリタ $\mathrm{Int}$ にプログラム $P$ と静的入力 $S$ を与えて特殊化する第1射影は以下のように定式化される。

$$\mathrm{Target} = \mathrm{mix}(\mathrm{Int}, \langle P, S \rangle)$$

Proteus では、これを汎用部分評価器の探索的実行ではなく、**ステージ多相評価器 `(eval-in-stage later-dict static-env AST)` の決定論的直接実行**として実現する。静的項はホスト環境で計算・消去され、動的項のみが MIR-ANF ノードとして発行される。

### 2.2 第2二村射影：Nanopass による決定論的 Cogen 代替
第2二村射影は、インタプリタからコンパイラを生成する。

$$\mathrm{Compiler} = \mathrm{mix}(\mathrm{mix}, \mathrm{Int})$$

古典的には自己適用の停止性問題に直面するが、Proteus では **Nanopass Framework** が Direct Cogen（直接コンパイラ生成器）の役割を果たす。
言語定義の階層差分：

$$\Delta L_k = L_k \setminus L_{k+1}$$

を定義することで、文法規則から「どの静的抽象を剥ぎ取って下位言語へ降格するか」を決定論的に静的コンパイルする。

### 2.3 第3二村射影：二層統合（Picopass 合成 × 宣言的 Direct Cogen メタ生成）
第3二村射影は、部分評価器自身からコンパイラ生成器（Cogen）を導出する。

$$\mathrm{Cogen} = \mathrm{mix}(\mathrm{mix}, \mathrm{mix})$$

古典的な $\mathrm{mix}(\mathrm{mix}, \mathrm{mix})$ のナイーブな自己適用は停止性爆発とコード膨張を招くため、Proteus では以下の **2 層統合アプローチ** により工学的に具現化する。

1. **工学的第3射影（走査・最適化パス合成 / [Issue #1396](../issues/closed/1000-1499/1396-engineering-third-futamura-picopass-synthesis-for-lir-and-backends.md)）**:
   `DSN-33-12` §3 の **Picopass 合成コンビネータ（`fuse-tree-rules` / `fuse-window-rules` / `fuse-cfg-rules` / `define-lir-picopass`）** により、局所書き換え規則（Pico）・属性計算規則（Femto）・検証規則（Atto）から単一走査パスをコンパイル時に自動合成する。
2. **宣言的メタ生成第3射影（特化 Direct Cogen 合成 / [Issue #1398](../issues/closed/1000-1499/1398-true-third-futamura-projection-cogen-meta-generator-and-hybrid-boundary.md)）**:
   `src/workbench/cogen_meta_gen.scm` および `futamura-third-projection`（`eval_in_language.scm`）が、宣言的メタ仕様 `<cogen-meta-spec>`（`value-repr`: `'tagging | 'nan-boxing | 'raw-c`, `bta-lattice`: `'4-level | 'psds-field | 'strict-static`, `target-ir`: `'lir-tree | 'production-anf | 'production-mir-ssa | 'production-lir`, `picopass-rules`, CWE-400 上限）を入力とし、実行時 `runtime-model` 分岐を事前蒸発させた**特化済み Direct Cogen 手続きおよびスタンドアロン Scheme ソースコード（`futamura-third-projection-synthesize-source`）**を決定論的に生成する。

#### ハイブリッド境界契約マトリクス（Direct Cogen 層 vs 共通ネイティブ基盤層）

| 階層 | 責務範囲 | 境界 IR / 機械検証ゲート（常時 Fail-Closed） | 越境禁止事項（`COGEN-META-BOUNDARY-001`） |
| :--- | :--- | :--- | :--- |
| **Direct Cogen 層（上位）**<br>`cogen.scm` / `cogen_meta_gen.scm` / `eval_in_language.scm` | 構文・意味論降格、ステージ特殊化、値表現定数埋め込み、BTA、Picopass 融合 | `'lir-tree`: 許可 `LIR-*` タグ検証<br>`'production-anf`: `verify-residual-anf-conformance` + `verify-anf-ast`<br>`'production-mir-ssa`: `validate-lir-general` + `lir-verify-lowered-core-purity` + `lir-verify-no-x86-physical-regs` + `verify-mir-ssa-strict-types` | 物理レジスタ（`%rax`..`%r15`, `%x0`..`%x30`, `%sp_el0`）、x86-64/AArch64 マシン命令、ELF セクション／リロケーション／DWARF 構造の直接発行禁止 |
| **共通ネイティブ基盤層（下位）**<br>`src/lir/` / `src/backends/` | レジスタ割付、命令スケジューリング、ABI 規約、ネイティブアセンブリ、ELF/DWARF/Wasm バイナリ生成 | `'production-lir`: `validate-lir-general` 経由で無改修接続 | ゲスト言語固有のステージメタ構文（`stage-now` / `stage-later` 等）や動的モデルディスパッチを持ち込まないこと |

#### 3-Stage 不動点検証ルール
- 同一の `<cogen-meta-spec>` に対する `futamura-third-projection-synthesize-source` 出力は**バイト完全一致（決定論的）**でなければならない。
- `cogen_meta_gen.scm` は `COMPILER_BASE_EVAL` 末尾に配置し `WASM_COMPILER_BASE_SRCS` から除外することで、Slim Wasm（`build/proteus-codegen-preview.wasm`）への増分 `+0 B` を維持し、3-Stage `./bootstrap.sh`（`stage2-modular == stage3-modular`）ビット完全一致で固定点を検証する。

### 2.4 不動点方程式とセルフホスティング固定点（Stage 1 → 2 → 3）
Proteus 自身のセルフホスティング連鎖は、以下のフラクタルな不動点定理（Fixed-Point Theorem）に立脚する。

$$\mathrm{Compiler}_{\text{Stage 3}} = \mathrm{Compiler}_{\text{Stage 2}}(\mathrm{AST}(\mathrm{Compiler})) \quad \text{where} \quad \mathrm{Compiler}_{\text{Stage 3}} \equiv \mathrm{Compiler}_{\text{Stage 2}}$$

バイト単位で同一（$\mathrm{diff} = 0$）のバイナリが生成される不動点に到達することで、メタコンパイラ基盤の完全自己無撞着性が保証される。

### 2.5 ハイブリッド部分評価（Offline BTA × Online PSDS 簡約）の数理モデル
古典的部分評価系は「事前解析で静的・動的をすべて決定するオフライン方式」と「評価中に値を見て簡約するオンライン方式」の二項対立に陥っていた。Proteus は両者を統合した **ハイブリッド部分評価（Hybrid Partial Evaluation）** を採用する。

$$\begin{aligned}
\text{Offline Phase (Nanopass BTA):} & \quad \Gamma \vdash e : \tau @ \beta \quad (\beta \in \{\mathbf{Static}, \mathbf{PSDS}, \mathbf{Dynamic}\}) \\
\text{Online Phase (StagePoly Eval):} & \quad \mathrm{eval}_{\text{stage}}(\mathrm{dict}, \rho, e) \Downarrow \langle v_{\text{now}}, e_{\text{residual}} \rangle
\end{aligned}$$

1. **オフライン大域分離**: Nanopass の型推論パスが、制御フロー・変数束縛・型タグの大枠の束縛時間を決定論的に解析。
2. **オンライン投機的簡約**: 実行時まで要素が確定しないデータ構造（リスト骨格、環境ペア、クロージャ環境）について、PSDS タグを用いてインラインで限界まで静的簡約を押し進める。
3. **残余化の形式的健全性**:
   静的抽象（環境ルックアップ、アリティ検査、構文タグ一致検査）は `Now` 側で100%消去され、動的副作用およびターゲット機械語命令のみが `Later`（MIR-ANF）へと残余化される。
   $$\mathcal{E} \llbracket \mathrm{Residual}(P, S) \rrbracket (D) = \mathcal{E} \llbracket P \rrbracket (S, D)$$

### 2.6 多層タワー（$N$ ステージ）におけるレベル遷移規則（相対レベル方式 vs パイプライン連鎖方式）
1.2節で示した $L_3 \to L_2 \to L_1 \to L_0$ の多重メタ循環タワー（$k \ge 2$）を破綻なく平坦化するため、Proteus は以下の2つのレベル遷移方式を明確に区別・統合する。

```mermaid
flowchart LR
    subgraph RelativeLevel ["方式A: 相対レベル方式 (式・マクロ展開レベル)"]
        E3["Stage-Level = 2<br/>(L3 式)"] -->|Now 評価 (減算)| E2["Stage-Level = 1<br/>(L2 式)"]
        E2 -->|Now 評価 (減算)| E1["Stage-Level = 0<br/>(L1 / Later)"]
        E1 -->|MIR 発行| E0["L0 ネイティブ"]
    end

    subgraph PipelineChain ["方式B: パイプライン連鎖方式 (言語・モジュール単位)"]
        Int3["Int_3 in L2"] -->|Direct Cogen| Comp2["L2 Compiler for L3"]
        Comp2 -->|Direct Cogen| Comp1["L1 Compiler for L2"]
        Comp1 -->|Direct Cogen| Target["Flat L0 Binary"]
    end
```

1. **相対レベル方式（Relative Stage-Level Transition）**:
   - 個別の式評価において、環境は整数 `stage-level` を保持する。
   - 式が外側のメタ評価器を通過するたびに `stage-level` を 1 減算する。
   - `stage-level > 0` の間はすべて `Now` 辞書（即時計算・マクロ展開・静的環境探索）として評価を進行。
   - `stage-level == 0` に到達した瞬間のみ `Later` 辞書（残余 MIR-ANF 発行）へと自動切り替えを行う。
   - `stage-level < 0` への降格は未定義であり、コンパイル時 CSP 違反として遮断される。
2. **パイプライン連鎖方式（Pipelined Cogen Chain）**:
   - 言語全体・モジュール全体の変換においては、各層ごとに完全な残余 AST を排出し、次段の Nanopass パイプラインへとストリーム連結する。
   - 各層の抽象消去が Nanopass の `extends`（第6章）によって段階的に検証されるため、多重展開による中間 AST のデバッグ性と独立性が最大化される。
3. **ハイブリッド適用規律**:
   インライン評価および局所マクロには「相対レベル方式」を適用して展開オーバーヘッドをゼロにし、言語境界（DSL $\to$ Scheme $\to$ LIR）の変換には「パイプライン連鎖方式」を適用する。

---

## 3. ステージ多相評価器（Stage-Polymorphic Evaluator）詳細設計

### 3.1 `<stage-dict>` レコードと辞書渡しプロトコル
現行の `proteus/compiler/eval_in_language.scm` を拡張し、ステージ多相性を実現する第一級辞書構造を策定する。

```scheme
(define-record-type <stage-dict>
  (make-stage-dict
    name              ; シンボル: 'now | 'later
    stage-level       ; 整数: 0 (実行時), 1 (コンパイル時 CTFE), 2+ (メタ)
    apply-prim        ; (dict prim-op static-args dynamic-args) -> stage-val
    bind-let          ; (dict var rhs-thunk body-thunk) -> stage-val
    emit-if           ; (dict test-sv then-thunk else-thunk) -> stage-val
    emit-call         ; (dict callee-sv arg-svs) -> stage-val
    lift-val          ; (dict static-val) -> dynamic-expr
    signal-csp-error) ; (dict reason loc) -> diagnostic
  stage-dict?)
```

### 3.2 `Now` 辞書（即時計算・CTFE・オラクル評価）
* **役割**: コンパイル時計算（CTFE）、マクロ展開、定数畳み込み、型推論オラクル。
* **動作特性**:
  - `apply-prim`: Scheme ホストのプリミティブを即座に実行（例: `(+ 1 2) -> 3`）。
  - `emit-if`: テスト条件の真偽値を評価し、選ばれた節のみを評価（未実行節は無視）。
  - `emit-call`: クロージャをホスト環境でインライン適用。

### 3.3 `Later` 辞書（残余化・MIR-ANF 生成）
* **役割**: AOT ネイティブコード生成、残余プログラム（Residual Program）の構築。
* **動作特性**:
  - `apply-prim`: 新たなテンポラリ変数を割り当て、MIR の `let-anf` 命令ノードを発行。
  - `emit-if`: 両方の分岐を評価し、残余コードとして `(if-anf ...)` を生成。
  - `lift-val`: 静的定数を残余コードの即値リテラルへ変換。

### 3.4 部分静的データ構造（PSDS）と二重ソース位置情報（Dual Source Span）
ペアやクロージャが「部分的に既知」である状態を表現し、ディスパッチコストを完全に消去する。同時に、二村射影によってインタプリタが蒸発（Collapse）した後のデバッグ性を保証するため、**二重ソース位置情報（Dual Source Span / Provenance Stack）** を保持する。

```scheme
(define-record-type <stage-val>
  (make-stage-val tag kind payload host-span guest-span)
  stage-val?)

;; kind の 3 区分:
;; 'pure-static      : 完全にコンパイル時既知の値 (Now)
;; 'partially-static : 骨格は既知、葉は未知 (PSDS)
;; 'pure-dynamic     : 実行時まで値が未知の式 (Later)

;; host-span  : インタプリタ自身のソース位置 (例: interpreter.scm:142)
;; guest-span : 評価対象 DSL / ユーザーコードのソース位置 (例: user_query.dsl:15)

;; PSDS ペアの生成 (二重 Span を統合伝播)
(define (stage-cons car-sv cdr-sv host-sp guest-sp)
  (make-stage-val 'pair 'partially-static (cons car-sv cdr-sv) host-sp guest-sp))

;; PSDS ペアに対する car/cdr の簡約（残余コードに car/cdr は一切残らない）
(define (stage-car dict sv loc)
  (case (stage-val-kind sv)
    ((pure-static)
     (make-stage-val 'any 'pure-static (car (stage-val-payload sv))
                     loc (stage-val-guest-span sv)))
    ((partially-static)
     (car (stage-val-payload sv)))
    ((pure-dynamic)
     ((stage-dict-apply-prim dict) 'car '() (list (stage-val-payload sv))))))
```

* **出自追跡（Provenance Stack）の保証**:
  ディスパッチループが平坦化されて単一の残余式になっても、残余 MIR ノードは `(provenance ((guest . ,g-span) (host . ,h-span)))` を保持する。これにより、コンパイルエラーや実行時例外が発生した際、「DSLユーザーが書いたスクリプトのエラーなのか」「DSLインタプリタ実装側の欠陥なのか」を曖昧さなく即座に切り分ける。

### 3.5 `eval-in-stage` コアループ仕様と安全リソースバウンド (Fuel/Depth)
CWE-400（制御不能なリソース消費）を防ぐため、ステップ数（`fuel`）と再帰深度（`depth`）を厳格に制限する。

```scheme
(define (eval-in-stage dict env expr fuel depth)
  ;; 1. リソースバウンド検証
  (cond
    ((<= fuel 0)
     ((stage-dict-signal-csp-error dict) 'ctfe-fuel-exhausted expr))
    ((<= depth 0)
     ((stage-dict-signal-csp-error dict) 'ctfe-depth-overflow expr)))

  ;; 2. 構文ディスパッチ
  (cond
    ;; リテラル
    ((constant? expr)
     (make-stage-val (type-of expr) 'pure-static expr))

    ;; 変数参照
    ((symbol? expr)
     (let ((entry (env-lookup env expr)))
       (if entry
           entry
           (make-stage-val 'unknown 'pure-dynamic expr))))

    ;; 条件分岐 (二村射影の中核)
    ((tagged-list? expr 'if)
     (let ((c (eval-in-stage dict env (cadr expr) (- fuel 1) (- depth 1))))
       (if (eq? (stage-val-kind c) 'pure-static)
           ;; 静的分岐判定: 決定した節のみ評価
           (if (stage-val-payload c)
               (eval-in-stage dict env (caddr expr) (- fuel 1) depth)
               (eval-in-stage dict env (cadddr expr) (- fuel 1) depth))
           ;; 動的分岐: 両節を残余コードとして生成
           ((stage-dict-emit-if dict)
            c
            (lambda () (eval-in-stage dict env (caddr expr) (- fuel 1) (- depth 1)))
            (lambda () (eval-in-stage dict env (cadddr expr) (- fuel 1) (- depth 1)))))))

    ;; 関数適用
    ((pair? expr)
     (let ((callee (eval-in-stage dict env (car expr) (- fuel 1) depth))
           (args   (map (lambda (a) (eval-in-stage dict env a (- fuel 1) depth))
                        (cdr expr))))
       (stage-apply dict callee args (- fuel 1) (- depth 1))))

    (else
     ((stage-dict-signal-csp-error dict) 'invalid-syntax expr))))
```

### 3.6 単一ソース意味論オラクル（Single-Source Semantic Oracle）と多層差分検証
従来のコンパイラ検証における最大の障害は、外部リファレンス処理系（CPython, Gauche 等）を正解オラクルとした際に生じる **仕様乖離（Semantic Drift）** であった。Proteus のステージ多相アーキテクチャはこの問題を構造的に根絶する。

#### 3.6.1 単一ソース性による仕様乖離ゼロ保証
Proteus では、**「即時解釈評価（Now）」と「AOT コンパイル（Later）」が同一の AST 走査コード（`eval-in-stage`）として記述される**。
辞書ポインタの切り替えのみで実行形態が変わるため、`Now` 辞書によってメモリ上で計算された評価結果：

$$V_{\text{Oracle}} = \mathrm{eval}_{\text{stage}}(\mathrm{dict}_{\text{now}}, \emptyset, \mathrm{Expr})$$

は、人為的な仕様不一致が原理的に存在し得ない **完全な正解（Ground Truth）オラクル** として機能する。

#### 3.6.2 3重差分テストオラクル（Triple-Differential Oracle）
`DSN-33-13` §6.1（純粋 Scheme 製 LIR 参照仮想マシン）と連携し、コンパイラの健全性を多層的に自動検証する。

```mermaid
flowchart TD
    Expr["入力式 (Expression / AST)"]
    
    subgraph Layer1 ["高水準オラクル (High-Level Oracle)"]
        NowEval["eval-in-stage (Now 辞書)"]
        ValNow["結果値 V_now (正解オラクル)"]
        NowEval --> ValNow
    end

    subgraph Layer2 ["中間水準オラクル (Mid-Level Oracle)"]
        LaterEval["eval-in-stage (Later 辞書)"]
        MIR["MIR-ANF 生成"]
        LIR["LIR 変換"]
        RefVM["LIR Reference VM 実行 (DSN-33-13 §6.1)"]
        ValVM["結果値 V_vm"]
        LaterEval --> MIR --> LIR --> RefVM --> ValVM
    end

    subgraph Layer3 ["低水準ターゲット (Low-Level Target)"]
        CodeGen["x86-64 / C99 バックエンド"]
        NativeRun["ネイティブバイナリ実行"]
        ValNative["結果値 V_native"]
        LIR --> CodeGen --> NativeRun --> ValNative
    end

    Expr --> NowEval
    Expr --> LaterEval

    DiffCheck{"3重差分アサーション検証<br/>V_now ≡ V_vm ≡ V_native"}
    ValNow --> DiffCheck
    ValVM --> DiffCheck
    ValNative --> DiffCheck
    DiffCheck -->|一致| Pass["Soundness PASS (証明完了)"]
    DiffCheck -->|不一致| Fail["Compiler Bug Detected (局所特定)"]
```

1. **第1層（高水準）**: `Now` 辞書によるインメモリ即時評価。
2. **第2層（中間水準）**: `Later` 辞書が生成した LIR を `lir_interpreter.scm`（参照仮想マシン）で逐次実行。
3. **第3層（低水準）**: 生成された x86-64 ELF または C99 バイナリをターゲットハードウェアで実行。
4. **オラクル検証規準**: 任意の式について $V_{\text{now}} \equiv V_{\text{vm}} \equiv V_{\text{native}}$ が成り立たなければならない。不一致が生じた場合は、どの最適化パス（HIR $\to$ MIR または MIR $\to$ LIR）で意味論が破壊されたかを二分探索で自動特定できる。

### 3.7 評価器自身のセルフホスト記述規約（No-set! / Fixed-Arity / Box化規準）
Proteus コンパイラ自身がセルフホスト（Stage 1 $\to$ Stage 2 $\to$ Stage 3）を完遂するため、`eval-in-stage` および `<stage-dict>` 自身の実装コードは、`proteus/compiler/nanopass_meta.scm` が課す**セルフホスト制約サブセット**に厳格に準拠しなければならない。

1. **トップレベルおよび局所 `set!` の完全排除（No-set! 規律）**:
   - コンパイラ中間層および評価器内部で `(set! var val)` を直接使用することは禁止する。
   - 変更可能な状態（例: Fuel カウンタ、特殊化メモ化テーブル、キャッシュ辞書）は、**明示的な単一コンスセル `(cons val '())` による Box 化** を用い、`set-car!` / `set-cdr!` で更新する（`nanopass_meta.scm` の `*language-evaluators-cell*` 実装規約に準拠）。
   - または、状態をモナディックまたはアキュムレータ引数（純粋関数型辞書渡し）として受け渡す。
2. **固定長引数ディスパッチ（Fixed-Arity Dispatch）**:
   - セルフホスト低レベルバックエンド（LIR）におけるスタックフレーム展開の決定論性を保つため、可変長引数（`. rest`）構文および `apply` は評価器の内部ループで使用してはならない。
   - プリミティブ適用および辞書メソッドは、1引数〜4引数までの固定長シグネチャ（`apply-prim-1`, `apply-prim-2`, `apply-prim-3`）として静的に型付け・展開する。
3. **クロージャ・レコードの平坦化保証**:
   - `<stage-dict>` や `<stage-val>` のレコード型は、コンパイラ内部で直接 `vector` または固定長 `pair` 連鎖へ脱糖可能であることを保証し、第3射影でのリフレクション不要な AOT バイナリ化を担保する。

---

## 4. 束縛時間解析（BTA）と越境ガード（CSP 制御）

### 4.1 4値束縛時間束（Lattice）モデル
式がどのステージで計算されるかを型推論する束モデルを定義する。

$$\bot \sqsubset \mathbf{Static} \sqsubset \mathbf{PSDS} \sqsubset \mathbf{Dynamic} \sqsubset \top$$

* $\bot$: 到達不能または未解析コード。
* $\mathbf{Static}$: コンパイル時（Now）に完全評価可能。
* $\mathbf{PSDS}$: 骨格（環境やディスパッチタグ）は静的、引数やリーフは動的。
* $\mathbf{Dynamic}$: 実行時（Later）計算必須。
* $\top$: 矛盾または型エラー。

### 4.2 越境規則（Cross-Stage Persistence）と動的分岐下の副作用・例外降格規約
Control Plane から Data Plane への値の昇格（`lift`）に対し、以下の健全性条件を強制する。

1. **不可変性の保証**: 可変参照（`set!` された Box、可変ベクタ）は `lift` 禁止。
2. **第一級継続の隔離**: ホスト側の `call/cc` 継続フレームは、ターゲットネイティブのコールスタックへ持ち込み不可。
3. **クロージャの脱出検査**: 自由変数に動的値を含むクロージャは、静的コードポインタと動的環境タプルへ分解（平坦化）して渡すこと。
4. **動的分岐配下での Now 式副作用・例外の自動 Later 降格規約（Speculative Trap 防止）**:
   動的条件分岐（Later `if`）の内部節において、静的（Now）と判定された式が評価される際、**「実行時には通らないはずの分岐で、コンパイル時副作用や例外（例: ゼロ除算 `(/ 1 0)` や I/O、シンボルテーブル登録）が投機的に誤発火する問題（Speculative Trap / Effect Duplication）」** を防ぐため、以下の静的ガードを課す。
   - **純粋性判定（Purity Check）**: 副作用（I/O、可変状態更新）または例外発生の可能性があるプリミティブ演算が動的分岐の内部に含まれる場合、Now での投機実行を即時中止し、**自動的に Later（残余コード）へと降格** させる。
   - これにより、コンパイル時クラッシュを根絶し、実行時の遅延評価意味論と 100% 同一の副作用順序（Effect Ordering）を維持する。

### 4.3 コンパイル時診断 S式仕様（Dual Span 伝播 Reporter #833 準拠）
越境違反や投機的トラップ検知時、`DSN-33-11` §3.5 準拠の構造化 S式を返却する。二重ソースマップ（Dual Source Span）により、ホスト（インタプリタ実装）とゲスト（DSLスクリプト）の位置を同時に報告する。

```scheme
(compiler-diagnostic
  (version "1.0")
  (severity error)
  (phase "bta-csp-guard")
  (rule "CSP-001-ILLEGAL-MUTABLE-LIFT")
  (message "Prohibited cross-stage lift of mutable object to residual code.")
  (details
    ((variable . counter)
     (source-stage . 1)
     (target-stage . 0)
     (binding-time . dynamic)
     (inferred-type . mutable-cell)))
  (provenance
    ((guest-span
       ((file . "dsl_scripts/user_actor.dsl")
        (line . 42)
        (column . 15)))
     (host-span
       ((file . "proteus/compiler/stage_primitives.scm")
        (line . 108)
        (column . 8)))))
  (remediation "Use immutable values or explicit runtime bump-pointer allocation."))
```

### 4.4 メタモルフィック健全性定理（Metamorphic Soundness Theorem）と自動ファジング
部分評価器およびコンパイラの正当性を保証するため、以下のメタモルフィック関係（Metamorphic Relation）を公理として定義し、自動ファジングエンジンで常時検証する。

#### 4.4.1 メタモルフィック健全性定理
任意のプログラム $P$、静的入力 $S$、動的入力 $D$ に対し、部分評価器 $\mathrm{mix}$ とターゲットコード生成系は以下を満たさなければならない。

$$\forall P, S, D. \quad \mathcal{E}\llbracket P \rrbracket(S, D) \;\equiv\; \mathcal{E}\llbracket \mathrm{mix}(P, S) \rrbracket(D) \;\equiv\; \mathrm{eval}_{\text{native}}\big(\mathrm{compile}(\mathrm{mix}(P, S))\big)(D)$$

#### 4.4.2 束縛時間摂動（Binding-Time Perturbation）テスト
入力引数の分割 $\langle S, D \rangle$ において、静的と見なす境界を意図的に変化（摂動）させる：
1. **全静的評価**: $S = \langle x, y \rangle, D = \emptyset \implies \text{Now 辞書で完全計算}$
2. **PSDS 評価**: $S = \langle x \rangle, D = \langle y \rangle \implies \text{部分評価で残余化}$
3. **全動的評価**: $S = \emptyset, D = \langle x, y \rangle \implies \text{通常 AOT コンパイル}$

この3つの異なるコンパイル経路から得られた出力結果が **ビット単位で 100% 一致すること** を自動検証する。これにより、部分評価ロジックが計算結果を歪めていないか（健全性）、および不要な動的コードが残余化されていないか（完全性）を自動的に証明する。

---

## 5. 特殊化エンジンと停止性保証（Hard Limits ＆ Generalization）

### 5.1 メモ化テーブルと射影キー設計
再帰関数やインタプリタのメインループを特殊化する際、同一シグネチャの重複展開を排除する。

$$\mathrm{Key} = \big\langle \mathrm{FuncSymbol},\; \Pi_{\text{static}}(\mathrm{Arg}_1, \dots, \mathrm{Arg}_n) \big\rangle$$

$\Pi_{\text{static}}$ は PSDS から動的リーフをマスクし、静的骨格タグのみをハッシュ化する射影演算子である。

### 5.2 多重特殊化上限と入れ子深度制御
* `MAX_SPEC_INSTANCES = 8`: 1つの関数定義から派生する特殊化関数の最大数。
* `MAX_SPEC_DEPTH = 4`: 特殊化チェーンの呼び出し入れ子最大深度。

### 5.3 一般化（Widening）と残余関数（Residual Lambda）の切り離し
上限に達した場合、エンジンは探索的インライン展開を即時停止し、**一般化（Widening）** を実行する。
静的引数を動的引数へ格下げした単一の残余関数（`define-residual-fn`）を MIR 上に生成し、通常の末尾呼び出し（直接ジャンプ）へと変換する。これによりコード爆発を決定論的に防止する。

### 5.4 残余関数の Contification 保証条件（相互末尾再帰の単一ループ融合制約）
インタプリタのメインループ（`eval-loop`）を部分評価した際、相互再帰する残余関数群（`eval-expr`, `eval-call`, `eval-if` 等）が展開される。これらが C スタックやネイティブコールスタックを消費せず、単一の平坦なループ（GOTO）へ融合されるよう、Pass 100（`100_contify`）および LIR バックエンドとの間で以下の **Contification 保証条件** を課す。

1. **共通末尾継続の共有（Common Tail Continuation）**:
   - 生成されたすべての残余関数が、同一の呼び出し元（Caller）への末尾戻り値を共有していること。
2. **呼び出しサイトの閉包性（Closed Call Graph）**:
   - 残余関数のアドレスが第一級関数ポインタとして外部エスケープせず、相互呼び出しが既知の静的ラベルへの直接末尾ジャンプ（Tail Jump）のみで構成されていること。
3. **ループ不変引数の均一化（Loop Invariant Normalization）**:
   - 各残余関数の引数アリティを揃え、不変なコンテキストポインタをレジスタへ固定（Pin）することで、LIR 生成時にアロケーションフリーな基本ブロック間ローカルジャンプへと 100% 融合（Contify）させる。

---

## 6. Nanopass 差分言語（`extends`）による階層消去証明

### 6.1 `L-StagePoly` 言語定義（メタ構文の導入）
マクロ展開直後のフロントエンド中間言語。

```scheme
(define-language L-StagePoly
  (terminals
    (symbol (x var))
    (constant (c))
    (primitive (prim)))
  (Expr (e)
    x
    c
    (if e0 e1 e2)
    (let ((x e)) body)
    (lambda (x ...) body)
    (prim e ...)
    (call e0 e1 ...)
    ;; メタステージ構文
    (stage-now e)
    (stage-later e)
    (stage-lift e)
    (stage-quasiquote e)))
```

### 6.2 `L-Residual-ANF` 言語定義（メタ構文の完全除外 `-`）
ステージ多相評価および BTA 簡約を経た言語。

```scheme
(define-language L-Residual-ANF
  (extends L-StagePoly)
  (Expr (e)
    ;; メタ構文の完全抹消
    (- (stage-now e)
       (stage-later e)
       (stage-lift e)
       (stage-quasiquote e)
       (call e0 e1 ...)
       (let ((x e)) body))
    ;; 純粋 A-Normal Form の導入
    (+ (let-anf ((x (prim e-atom ...))) body)
       (let-call ((x (call-target e-atom ...))) body)
       (atom-value e-atom)))
  (Atom (e-atom)
    x
    c))
```

### 6.3 Nanopass Verifier による文法消去アサーション
`pass_manager.scm` は `L-Residual-ANF` への遷移直後に AST を完全検証する。
AST 内に `stage-now` や `stage-lift` が1個でも残存していれば、**文法適合性エラー（Grammar Conformance Violation）** としてコンパイルを中断する。これにより「未評価のメタ構文がランタイムに漏洩する」リスクが数学的に排除される。

---

## 7. 二層分離モデル（Control Plane vs Restricted Data Plane）ランタイム統合

### 7.1 Control Plane (R7RS full + `call/cc` + GC) の責務
* コンパイラ本体、Nanopass パイプライン、メタ循環タワーの評価。
* フル Scheme セマンティクス、自動メモリ管理（Cheney 2-space GC）、REPL 動的対話。

### 7.2 Restricted Data Plane (Arena Bump + Perceus FBIP + Braun SSA) の責務
* 部分評価によって平坦化されたネイティブバイナリの実行。
* GC レスまたは決定論的一意性参照カウント（Perceus FBIP: Functional But In-Place）。
* スレッドローカル・バンプアリーナによる超高速メモリ割り当て。

### 7.3 境界データ変換（`freeze!`, 循環グラフ直列化, .rodata 上限チェック）
Control Plane で生成された静的定数（ディスパッチテーブルや不変レコード、構文解析テーブル）は、以下の手順で Data Plane へ引き渡される。

1. **`freeze!` による不変凍結と循環参照対策**:
   - オブジェクトグラフ全体を深さ優先探索（DFS）する際、**訪問済みセット（Visited Identity Hash Table）** を必須とし、循環リストや自己参照ベクタが存在しても無限ループに陥らないことを保証する。
   - 既に訪問済みのポインタに遭遇した場合は、前方参照プレースホルダを配備し、第2パスでポインタアドレスを確定パッチングする（Graph Serialization with Cycle Resolution）。
2. **Tag Stripping（型タグの 64-bit 単一ワード正規化）**:
   - 内部ポインタ表現から 64-bit 単一ワード（上位ビットポインタ、下位 3-bit 型タグ）へパッキング。
3. **`.rodata` 直結とバイナリ肥大化ガード（`MAX_RODATA_SIZE`）**:
   - ターゲット ELF の読み取り専用データセクションへ直接直列化し、実行時初期化コストをゼロにする。
   - **サイズ上限チェック**: 直列化される `.rodata` の合計サイズが上限しきい値 `*max-rodata-size*`（デフォルト 64MB）を超過した場合、コンパイル時エラー `E-RODATA-OVERFLOW` を送出してバイナリの無秩序な肥大化を防止する。

---

## 8. 実装ロードマップ ＆ 品質ゲート

### 8.1 フェーズ別移行スケジュール（Phase P1 〜 P5）

```mermaid
flowchart LR
    P1["Phase P1: ステージ多相辞書基盤<br/>(eval_in_language.scm 拡張)"]
    P2["Phase P2: BTA & CSP ガード<br/>(PSDS, 越境遮断, 診断レポーター)"]
    P3["Phase P3: Nanopass 差分消去<br/>(L-StagePoly -> L-Residual-ANF)"]
    P4["Phase P4: ミニ言語 Collapse 実証<br/>(バイトコード -> フラット ELF)"]
    P5["Phase P5: プロダクション統合 & 一本化<br/>(PassManager 常設, LIR/ELF 結合)"]

    P1 --> P2 --> P3 --> P4 --> P5
```

* **Phase P1 (M1)**: `proteus/compiler/eval_in_language.scm` に `<stage-dict>`、`Now` 辞書、`Later` 辞書を配備。CTFE テスト 100% PASS、および単一ソース意味論オラクルによる自己検証（Issue #870〜#873）。
* **Phase P2 (M2)**: 4値 BTA、PSDS 抽象解釈器、および CSP 診断 S式レポーターを `dataflow.scm` に実装。メタモルフィック摂動テストによる健全性検証自動化（Issue #874〜#877）。
* **Phase P3 (M3)**: `nanopass.scm` に `L-StagePoly` および `L-Residual-ANF` を定義し、Pass Manager に消去アサーションおよび 3重差分テストオラクル（Now vs Ref VM vs Native）を組み込み（Issue #878〜#882）。
* **Phase P4 (M4)**: スタック型バイトコードインタプリタを記述し、第1二村射影によってディスパッチループのない直接機械語 ELF が生成されることを E2E テストで実証。セルフホスト不動点検証（Issue #883〜#886）。
* **Phase P5 (M5)**: 実パイプライン統合と二重化解消。Pass Manager への `pass-075-stage-poly-lower` 常設登録、旧 `ctfe_eval` の `eval-in-stage (Now dict)` への一本化、`L-Residual-ANF` から LIR へのアダプターブリッジ、および `freeze-serialize-to-rodata` の ELF リンカ結合（Issue #887〜#891）。

### 8.2 全 22 Issue（#870〜#891）トレーサビリティマップ

| Issue ID | タスク名 | フェーズ | 優先度 | 詳細リンク |
| :---: | :--- | :---: | :---: | :--- |
| **#870** | `<stage-dict>` レコードおよび Now/Later ステージ辞書の実装 | P1 | High | [870-implement-stage-dict-and-now-later-dictionaries.md](../issues/closed/0500-0999/870-implement-stage-dict-and-now-later-dictionaries.md) |
| **#871** | PSDS（部分静的データ構造）と二重 Source Span 出自追跡の実装 | P1 | High | [871-support-psds-and-dual-source-span-provenance.md](../issues/closed/0500-0999/871-support-psds-and-dual-source-span-provenance.md) |
| **#872** | eval-in-stage コアループと Fuel/Depth リソースバウンドガードの実装 | P1 | High | [872-implement-eval-in-stage-core-loop-with-fuel-depth-guards.md](../issues/closed/0500-0999/872-implement-eval-in-stage-core-loop-with-fuel-depth-guards.md) |
| **#873** | 単一ソース意味論オラクルによる CTFE 既存テスト回帰検証 | P1 | Medium | [873-verify-single-source-semantic-oracle-with-ctfe-tests.md](../issues/closed/0500-0999/873-verify-single-source-semantic-oracle-with-ctfe-tests.md) |
| **#874** | 4値束縛時間束（Lattice）モデルに基づく BTA 型推論パスの実装 | P2 | High | [874-implement-4-valued-bta-lattice-type-inference-pass.md](../issues/closed/0500-0999/874-implement-4-valued-bta-lattice-type-inference-pass.md) |
| **#875** | 動的分岐配下の純粋性解析と投機的副作用・例外の自動 Later 降格 | P2 | High | [875-implement-purity-analysis-and-speculative-trap-demotion.md](../issues/closed/0500-0999/875-implement-purity-analysis-and-speculative-trap-demotion.md) |
| **#876** | CSP 越境バリデータと Dual Span 診断レポーターの実装 | P2 | High | [876-implement-csp-boundary-validator-and-dual-span-diagnostics.md](../issues/closed/0500-0999/876-implement-csp-boundary-validator-and-dual-span-diagnostics.md) |
| **#877** | 特殊化メモ化エンジンとハードリミット・一般化（Widening）の実装 | P2 | High | [877-implement-specialization-memoization-and-widening-engine.md](../issues/closed/0500-0999/877-implement-specialization-memoization-and-widening-engine.md) |
| **#878** | Nanopass 中間言語 L-StagePoly および L-Residual-ANF の定義 | P3 | High | [878-define-nanopass-languages-l-stagepoly-and-l-residual-anf.md](../issues/closed/0500-0999/878-define-nanopass-languages-l-stagepoly-and-l-residual-anf.md) |
| **#879** | ステージ多相部分評価 Nanopass (stage-poly-lower) の実装 | P3 | High | [879-implement-stage-poly-lower-nanopass-partial-evaluator.md](../issues/closed/0500-0999/879-implement-stage-poly-lower-nanopass-partial-evaluator.md) |
| **#880** | Pass Manager への Nanopass 文法完全消去アサーションの組み込み | P3 | High | [880-integrate-grammar-conformance-assertion-in-pass-manager.md](../issues/closed/0500-0999/880-integrate-grammar-conformance-assertion-in-pass-manager.md) |
| **#881** | 3重差分テストオラクルとメタモルフィック摂動検証スイートの実装 | P3 | High | [881-implement-triple-differential-oracle-and-metamorphic-fuzzing.md](../issues/closed/0500-0999/881-implement-triple-differential-oracle-and-metamorphic-fuzzing.md) |
| **#882** | 部分評価後の残余関数における Contification 保証の検証 | P3 | Medium | [882-verify-residual-function-contification-guarantees.md](../issues/closed/0500-0999/882-verify-residual-function-contification-guarantees.md) |
| **#883** | freeze! 循環グラフ直列化と .rodata 肥大化ガードの実装 | P4 | High | [883-implement-freeze-graph-serialization-and-rodata-guard.md](../issues/closed/0500-0999/883-implement-freeze-graph-serialization-and-rodata-guard.md) |
| **#884** | Data Plane 境界の Tag Stripping と 64-bit 単一ワード正規化の実装 | P4 | High | [884-implement-data-plane-tag-stripping-and-single-word-repr.md](../issues/closed/0500-0999/884-implement-data-plane-tag-stripping-and-single-word-repr.md) |
| **#885** | マイクロ言語による第1二村射影平坦化（Tower Collapse）の E2E 実証 | P4 | High | [885-demonstrate-e2e-first-futamura-projection-on-micro-language.md](../issues/closed/0500-0999/885-demonstrate-e2e-first-futamura-projection-on-micro-language.md) |
| **#886** | セルフホスティング決定論性と不動点（Stage 2 -> Stage 3 diff 0）の検証 | P4 | High | [886-verify-self-hosting-fixed-point-and-zero-diff-bootstrap.md](../issues/closed/0500-0999/886-verify-self-hosting-fixed-point-and-zero-diff-bootstrap.md) |
| **#887** | Pass Manager への `pass-075-stage-poly-lower` 常設登録と最適化レベル連動 | P5 | High | [887-register-stage-poly-lower-in-pass-manager-pipeline.md](../issues/closed/0500-0999/887-register-stage-poly-lower-in-pass-manager-pipeline.md) |
| **#888** | 旧 ctfe_eval の eval-in-stage (Now dict) への一本化と二重実装解消 | P5 | High | [888-consolidate-legacy-ctfe-eval-into-stage-poly-evaluator.md](../issues/closed/0500-0999/888-consolidate-legacy-ctfe-eval-into-stage-poly-evaluator.md) |
| **#889** | L-Residual-ANF から Middle-End LIR へのローワリング・アダプターブリッジ実装 | P5 | High | [889-implement-residual-anf-to-lir-lowering-bridge.md](../issues/closed/0500-0999/889-implement-residual-anf-to-lir-lowering-bridge.md) |
| **#890** | freeze-serialize-to-rodata 直列化データと elf.scm (.rodata) の実リンカ配線 | P5 | High | [890-integrate-freeze-serialized-rodata-into-elf-emitter.md](../issues/closed/0500-0999/890-integrate-freeze-serialized-rodata-into-elf-emitter.md) |
| **#891** | オフライン BTA 4値束注釈とオンライン部分評価のハイブリッド推論フィードバック統合 | P5 | Medium | [891-integrate-offline-bta-lattice-with-stage-poly-lower.md](../issues/closed/0500-0999/891-integrate-offline-bta-lattice-with-stage-poly-lower.md) |

### 8.3 4大品質ゲート遵守規準

1. **Python / Scheme 構文エラー 0 件**: `make py_compile` および `make static_analysis` 100% PASS。
2. **絶対パスの完全排除**: すべての内部設計書リンク、ファイル参照は相対パス表記（`DSN-33-12.md`, `../issues/` 等）を厳格に順守。
3. **Google OKF v0.2 / Markdown 規準適合**: 不正な HTML タグや未定義リンクのない Markdown フォーマット。
4. **セルフホスティング決定論性**: Stage 2 と Stage 3 の生成コード差分ゼロ（$\mathrm{diff} = 0$）を維持。

---

## 9. 結論 ＆ 今後の展望

本設計書（`DSN-33-21`）により、Proteus は古典的な「Scheme から C/x86 へのトランスレータ」から、**「二村射影とフラクタル構造を数理的・工学的に完全具現化した自己相似メタコンパイラ」** へと飛躍する。
開発者は最小の言語インタプリタを記述するだけで、Nanopass とステージ多相評価器が多重の抽象ループを完全に蒸発させ、Clang/LLVM に比肩する単層の高速ネイティブバイナリを自動獲得できる。

---

## 10. 3方式統合・二村射影 Scheme インタプリタ自動生成（旧 `DSN-33-43` / `DSN-33-24` 統合）

> [!NOTE]
> 本節は旧 `DSN-33-43`（旧 `DSN-33-24`、Issue #1288 により本正本 `DSN-33-21` へ SSOT 統合）の固有仕様（Case-A/B/C・四重差分オラクル・Phase I4〜I6 `#1006`〜`#1011`, `#1025`〜`#1027`）を保持する。

### 2. 3方式統合（Triad）Scheme インタプリタ生成アーキテクチャの数理定式化

#### 2.1 古典的二村射影（第1〜第3射影）とメタ階層特殊化の代数系

部分評価器 $\mathrm{mix}$ と二村射影の一般理論は [[DSN-33-21]](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) を正本とし、本実証で用いる 5 写像の代数関係のみを以下に定義する（$\llbracket \llbracket \mathrm{mix} \rrbracket (f, s) \rrbracket (d) = \llbracket f \rrbracket (s, d)$）。

1. **第0射影（メタ仕様からのインタプリタ生成）**: $\mathrm{Interp}_{\text{Scheme}} = \llbracket \mathrm{mix} \rrbracket (\mathrm{MetaEval}, \mathcal{G}_{\text{Scheme}})$（構文規則・マクロ・フレーム記述子 $\mathcal{G}_{\text{Scheme}}$ を `Now` として特殊化）
2. **第1射影（Tower Collapse）**: $\mathrm{Target}_p = \llbracket \mathrm{mix} \rrbracket (\mathrm{Interp}_{\text{Scheme}}, p)$（オフライン `stage-poly-lower` またはオンライン JIT `pe.scm` でディスパッチループを消去）
3. **第2射影（Direct Cogen）**: $\mathrm{Comp}_{\text{Scheme}} = \llbracket \mathrm{cogen} \rrbracket (\mathrm{Interp}_{\text{Scheme}})$
4. **第3射影（Compiler Generator）**: $\mathrm{cogen} = \llbracket \mathrm{mix} \rrbracket (\mathrm{mix}, \mathrm{mix})$
5. **逆二村随伴導出（Compiler $\circ$ VM 合成）**: $\mathrm{Interp}_{\text{Scheme}}(p, d) = \llbracket \mathrm{VM}_{\text{IR}} \rrbracket (\llbracket \mathrm{Comp} \rrbracket (p), d)$

#### 2.2 3つの生成ケース（Paradigm A / B / C）の数学的対応関係

```mermaid
flowchart TB
    subgraph MetaLayer ["メタ定義層 (Single Source of Truth)"]
        Spec["Scheme 言語仕様 G_Scheme<br/>(構文・マクロ・FrameDescriptor・プリミティブ辞書)"]
        MetaEval["ステージ多相メタ評価器<br/>eval-in-stage (<stage-dict>: Now / Later)"]
    end

    subgraph CaseC ["【ケースC】オフライン部分評価 & Direct Cogen (Paradigm C)"]
        C_Zero["第0射影: メタ段階特殊化<br/>Interp_Fast = mix(MetaEval, G_Scheme)"]
        C_First["第1射影 (オフライン Tower Collapse):<br/>Target_ANF = stage-poly-lower(Interp_Fast, Prog)"]
        C_Second["第2射影 (Direct Cogen):<br/>Comp_CLI = derive-cogen-compiler(Interp_Fast)"]
        C_Zero --> C_First
        C_Zero --> C_Second
    end

    subgraph CaseB ["【ケースB】内因的メタトレーシング JIT (Paradigm B)"]
        B_Inst["自動ループ計装 (auto-instrument)<br/>jit-merge-point! & jit-guard-type! 注入"]
        B_Trace["限定継続 shift/reset トレース記録<br/>& オンライン第1射影 pe-optimize-trace"]
        B_Native["インメモリ W^X x86-64 JIT 機械語実行<br/>& ガード失敗時 無損失 Deopt 復帰"]
        B_Inst --> B_Trace --> B_Native
    end

    subgraph CaseA ["【ケースA】コンパイラ∘VM 随伴合成 & 残余評価器 (Paradigm A)"]
        A_Comp["Proteus Nanopass 変換関手<br/>L_src -> L_core -> L_anf -> L_lir"]
        A_VM["多層ターゲット仮想マシン<br/>eval-residual-anf-expr / <lir-vm> / lir-eval"]
        A_R7RS["R7RS (scheme eval) 第一級環境<br/><environment> & .sbi v2 DAG キャッシュ"]
        A_Comp --> A_VM --> A_R7RS
    end

    subgraph Oracle ["四重差分オラクル (Quadruple-Differential Oracle)"]
        Eq["意味論的完全一致検証:<br/>Val(Now) == Val(Case-A) == Val(Case-B) == Val(Case-C)"]
    end

    Spec --> MetaEval
    MetaEval ==>|"Static: G_Scheme<br/>Dynamic: (p, d)"| C_Zero
    MetaEval ==>|"Runtime Loop Hooks"| B_Inst
    MetaEval ==>|"Nanopass Lowering"| A_Comp
    C_Second -.->|"双対閉路 (Self-Regeneration)"| A_Comp
    A_R7RS ==> Eq
    B_Native ==> Eq
    C_First ==> Eq
```

#### 2.3 全体統合アーキテクチャ俯瞰図（Triad Synthesis Dataflow）

この3方式統合アーキテクチャにより、Proteus は単一のリポジトリ・単一のコードベースから、用途と制約に応じた **3種類の Scheme インタプリタ実行系** を自在に生成する：

1. **デバッグ・形式検証・R7RS 動的 `eval` 用途（ケースA）**:
   コンパイラの全フロントエンド／ミドルエンドパスを通過した正規化 IR（`L-Residual-ANF` または `Canonical LIR`）を、決定論的燃料ガード付きの参照 VM（`eval-residual-anf-expr` / `<lir-vm>`）でステップ実行する。Dual Source Span による正確なスタックトレースとメモリ安全性検査（NULL ページ保護・境界検査）を標準提供する。
2. **長時間稼働・動的ワークロード・対話型 REPL 高速実行用途（ケースB）**:
   事前に AOT コンパイルできない動的スクリプト入力に対し、最初は軽量な S式インタプリタとして即座に実行を開始し、ホットループ（閾値 `*tracer-hot-threshold*` 到達）を検知した瞬間にオンライン第1二村射影を発動してネイティブ機械語へと JIT コンパイルする。
3. **組み込み・超低遅延・ディスパッチ完全消去・コンパイラ自己生成用途（ケースC）**:
   オフライン BTA（4値束 `{Static-Bot, Now, Later, Dynamic}`）と `FrameDescriptor` により、連想リスト（`assq`）による変数探索をコンパイル時に $O(1)$ ベクタスロット参照（`LIR-SLOT-REF`）へと平坦化した高速 Scheme インタプリタを生成する。さらにそのインタプリタに第1射影（Tower Collapse）および第2射影（`proteus-cogen`）を適用することで、ディスパッチオーバーヘッド 0% の目的コードおよび専用 AOT コンパイラ CLI を自動導出する。

---

### 3. 【ケースA】コンパイラ関手合成 ＆ 残余評価器によるインタプリタ導出（Paradigm A）

#### 3.1 関数合成 $\mathrm{Interp}_{\text{Scheme}} = \mathrm{Interp}_{\text{LIR}} \circ \mathrm{Comp}_{\text{Proteus}}$ の構造

圏論的視点において、コンパイラ $\mathrm{Comp}_{\text{Proteus}}$ はソース言語圏 $\mathcal{C}_{\text{Scheme}}$ からターゲット中間表現圏 $\mathcal{C}_{\text{LIR}}$ への関手（Functor）である。このとき、ターゲット圏 $\mathcal{C}_{\text{LIR}}$ 上の評価射 $\mathrm{Interp}_{\text{LIR}}: \mathrm{Obj}(\mathcal{C}_{\text{LIR}}) \times \mathrm{Env} \to \mathrm{Val}$ が存在すれば、その引き戻し（Pullback / 関数合成）として $\mathcal{C}_{\text{Scheme}}$ 上のインタプリタが自動的に定義される。

Proteus には、抽象度の異なる3つのコンパイル段階それぞれに対応する評価器が実装されており、これらを直列または選択的に合成することで **多層合成 Scheme インタプリタ（Multi-Tier Compositional Scheme Interpreter）** を構成する。

```mermaid
flowchart LR
    Src["Scheme ソース式<br/>(S-expression CST)"]
    P1["Pass 010-030: マクロ展開・脱糖<br/>(L_src -> L_core)"]
    P2["Pass 050-075: CP0・ANF・Stage-Poly<br/>(L_core -> L_Residual_ANF)"]
    P3["Pass 110-133: クロージャ変換・LIR SSA<br/>(L_Residual_ANF -> Canonical LIR)"]

    E1["Tier-1 評価器:<br/>eval-in-stage (Now Dict)<br/>[proteus/compiler/eval_in_language.scm]"]
    E2["Tier-2 評価器:<br/>eval-residual-anf-expr<br/>[proteus/compiler/eval_in_language.scm]"]
    E3["Tier-3 評価器:<br/>lir-vm-run (<lir-vm>) / lir-eval<br/>[proteus/vm/lir_interpreter.scm]"]

    Src --> P1
    P1 -->|"直接 AST 評価"| E1
    P1 --> P2
    P2 -->|"残余 ANF 評価"| E2
    P2 --> P3
    P3 -->|"仮想レジスタ・線形メモリ VM 実行"| E3
```

#### 3.2 多層ステージ別インタプリタ階層（HIR `eval-in-stage` / MIR `eval-residual-anf` / LIR `<lir-vm>`）

ケースAにおける3つの導出インタプリタ層の厳密な仕様を以下に規定する。

##### (1) Tier-1: HIR ステージ多相 `Now` インタプリタ (`eval-in-stage` with `make-now-dict`)
- **実装モジュール**: `proteus/compiler/eval_in_language.scm`
- **動作原理**:
  マクロ展開・脱糖後の Canonical Core AST（$L_{\text{core}}$）に対し、`<stage-dict>` として **即時計算辞書（`make-now-dict`）** を注入して `eval-in-stage` を駆動する。
- **特徴**:
  コンパイラの定数畳み込み（CTFE）および部分評価器と **完全に同一の評価ルーチン** を共有する（Single-Source Semantic Oracle）。`*ctfe-default-step-limit*`（10,000 ステップ）および `*ctfe-default-depth-limit*`（深さ 256）のリソースバウンドを標準装備し、無限ループに対する絶対的停止性を保証する。

##### (2) Tier-2: MIR 残余 ANF インタプリタ (`eval-residual-anf-expr`)
- **実装モジュール**: `proteus/compiler/eval_in_language.scm` (§8)
- **動作原理**:
  `stage-poly-lower` パスが出力した `L-Residual-ANF`（`let-anf`, `let-call`, `atom-value`, `local-slot-ref`, `guest-pack-fixnum`, `nan-box-int32` 等を含む正規化中間表現）を直接解釈実行する。
- **特徴**:
  複雑な制御構造がすべて A-Normal Form（ANF）の直列束縛に平坦化された後の AST を評価するため、評価順序（Left-to-Right 評価）の曖昧性がゼロであり、部分評価前後の意味論的一致（$\llbracket p \rrbracket_{\text{Now}} = \llbracket \mathrm{stage\text{-}poly\text{-}lower}(p) \rrbracket_{\text{ANF}}$）を検証するオラクルとして機能する。

##### (3) Tier-3: Canonical LIR 参照仮想マシン (`<lir-vm>` ＆ `lir-eval`)
- **実装モジュール**: `proteus/vm/lir_interpreter.scm` および `workbench/cogen.scm`
- **動作原理**:
  - **フルスペック機械語 VM (`<lir-vm>`)**: 64ビット汎用レジスタ群、SSE2 XMM 浮動小数点レジスタ群、仮想レジスタテーブル（`vregs`）、フラグレジスタ（ZF/SF/CF/OF）、16MB 線形メモリ空間（`0..4095` NULL ページ保護、`64KB..8MB` ヒープ、`8MB..16MB` スタック）、および `10,000,000` 命令の Fuel カウンタを備えた 100% Pure Scheme 製の低水準仮想マシン。
  - **ワークベンチ高速スロット VM (`lir-eval`)**: `LIR-CONST`, `LIR-SLOT-REF`, `LIR-SLOT-SET!`, `LIR-BINOP`, `LIR-UNOP`, `LIR-IF`, `LIR-SEQ`, `LIR-CALL`, `LIR-RETURN` の9種の中核 LIR 命令を、フラットなベクタフレーム（`frame`）上で $O(1)$ インデックス参照によって高速実行する軽量 VM。
- **合成インタプリタ関数シグネチャ**:
  ```scheme
  ;; ケースA: コンパイラ Lowering 関手と LIR VM の合成による Scheme インタプリタ導出
  (define (case-a-compositional-scheme-eval expr env)
    (let* ((anf-ast (stage-poly-lower expr env))
           (anf-val (eval-residual-anf-expr anf-ast env)))
      anf-val))
  ```

#### 3.3 R7RS `(scheme eval)` 第一級環境指定子（`<environment>`）とコンパイラパイプラインの統合

`lib/eval.scm` で実装されている R7RS-small §6.12 準拠の第一級環境オブジェクト：
```scheme
;; Representation: #(proteus-env-tag <bindings-box> <macros-box> <parent> <mutable?> <name>)
```
は、ケースAの合成パイプラインと以下のように統合される：
1. **不変標準環境（`scheme-report-environment`, `null-environment`）と可変対話環境（`interaction-environment`）の分離**:
   `%r7rs-env-mutable?` フラグにより、`(environment '(scheme base))` 等で生成された不変環境に対する `define` や `set!` をコンパイル前・評価前に静的に遮断する。
2. **マクロ箱（`<macros-box>`）とフロントエンド Pass 020 の直結**:
   環境内に登録された `syntax-rules` マクロ変換器をフロントエンドの衛生マクロ展開パスに引き渡し、展開後のコア式を Tier-1〜Tier-3 評価器へシームレスに流し込む。

#### 3.4 `.sbi` v2（Scheme Binary Interface）DAG キャッシュを用いた 0ms ウォームスタート解釈実行

ケースAの「コンパイルしてから VM で解釈する」アプローチにおけるフロントエンド変換コストをゼロにするため、`proteus/compiler/sbi.scm`（`.sbi` v2 Topological Acyclic DAG シリアライザ）を連携させる：
- ソースファイルの SHA-256 ダイジェスト（FIPS 180-4 Pure Scheme 実装）をキーとして、変換済みの `HIR` / `MIR` / `LIR` DAG を `.sbi` v2 バイナリ形式でキャッシュする。
- 2回目以降のインタプリタ実行時は、構文解析・マクロ展開・型推論をすべてスキップし、`.sbi` から脱直列化した LIR DAG を直接 `<lir-vm>` にロードして **0ms で解釈実行を開始** する。

---

### 4. 【ケースB】内因的メタトレーシング JIT（オンライン第1二村射影）付き Scheme インタプリタ生成（Paradigm B）

#### 4.1 自動ループ計装（`auto_instrument.scm`）による Scheme 評価器への `jit-merge-point!` 注入

ケースBでは、**「Scheme で書かれた Scheme インタプリタ」に対し、実行時に第1二村射影（オンライン部分評価）を適用してネイティブ機械語を生成する JIT 付き Scheme インタプリタ**を構築する。

開発者が手作業で JIT フックを書き込む負担をなくすため、`proteus/jit/tracer/auto_instrument.scm` が Scheme インタプリタ（およびゲストプログラム）の AST を静的走査し、再帰ループ（名前付き `let`、`letrec` 末尾再帰、ディスパッチループ）の先頭に自動的に **`jit-merge-point!`** を注入する：

```scheme
;; 自動計装前: 純粋な Scheme 評価器 / ループ
(let loop ((n 1000) (acc 0))
  (if (= n 0)
      acc
      (loop (- n 1) (+ acc n))))

;; auto-instrument-ast 変換後: JIT マージポイントと状態キャプチャが自動注入される
(let loop ((n 1000) (acc 0))
  (begin
    (jit-merge-point! 'loop (list (cons 'n n) (cons 'acc acc)))
    (if (= n 0)
        acc
        (loop (- n 1) (+ acc n)))))
```

#### 4.2 限定継続（`shift`/`reset`）による内因的トレース捕捉とオンライン第1二村射影（`pe.scm`）

`jit-merge-point!`（`proteus/jit/core/annotations.scm` および `proteus/driver/jit.scm`）が呼び出されると、以下の3状態オートマトン（`IDLE` $\to$ `RECORDING` $\to$ `COMPILED`）に従って**オンライン第1二村射影**が遂行される：

```mermaid
stateDiagram-v2
    [*] --> IDLE: インタプリタ起動
    IDLE --> IDLE: ループ実行 (count < *tracer-hot-threshold*)
    IDLE --> RECORDING: ホットループ検知 (count >= 3)\nstart-recording!(pc)
    RECORDING --> RECORDING: 評価器ステップ実行\ntrace-record!(op, dst, a1, a2)\ntrace-guard!(type, var, expected, fail-k)
    RECORDING --> IDLE: トレース長 > 1000 または ガード数 > 256\n(CWE-400 安全中断: tracer-reset!)
    RECORDING --> COMPILED: 同一 pc へのバックエッジ到達\nfinish-recording!(pc)\n+ オンライン第1二村射影 (pe.scm)\n+ W^X ネイティブコード生成
    COMPILED --> COMPILED: コンパイル済みネイティブトレース直接実行
    COMPILED --> IDLE: 型ガード失敗 (Speculation Mismatch)\nDeopt Bailout トランポリン復帰
```

1. **ホットループ検知（`IDLE` $\to$ `RECORDING`）**:
   同一プログラムカウンタ `pc` の通過回数を `*loop-counters*` で計測し、`*tracer-hot-threshold*`（デフォルト 3 回）に達した時点で `*tracer-state*` を `RECORDING` に遷移させる。
2. **内因的トレース記録（Endogenous Trace Recording）**:
   `RECORDING` 中、インタプリタが実行するプリミティブ演算（`%add`, `%sub`, `%mul`, `%mov`）および型チェック（`%guard`）が線形トレースバッファ `*current-trace-buffer*` に S式命令列として記録される。
3. **オンライン第1二村射影（`pe.scm` によるトレース部分評価）**:
   バックエッジ（ループ先頭 `pc` への再到達）が検知されると、`finish-recording!` が `%trace-loop` S式を確定し、`proteus/jit/optimizer/pe.scm` の部分評価器へ投入する。
   - **インタプリタ・ディスパッチの完全蒸発**: インタプリタが構文タグ（`if`, `let`, `+`, `*`）を分岐判定していた制御フローはトレース記録時点で一直線の基本ブロックに平坦化されており、残余トレースには一切残らない。
   - **A-priori ガード除去 ＆ 支配ガード除去（Dominating Guard Elimination, Issue #900）**:
     型環境 `type-env` と支配条件環境 `guard-env` を追跡し、すでに同一変数の型や比較条件（`cmp-lt`, `fixnum` 等）が先行ガードで保証されている場合、後続の冗長な `%guard` 命令を 100% 消去する。
   - **定数伝播・畳み込み・恒等代入消去**:
     `fold-binary-op` と `fold-guard-cond` により静的定数演算を即値へ畳み込み、`(%mov x x)` のような冗長移動を除去する。

#### 4.3 投機的型ガード（`jit-guard-type!`）・エスケープ仮想化（`virtuals.scm`）・Deopt トランポリン

- **エスケープ解析と仮想オブジェクト縮退 (`proteus/jit/optimizer/virtuals.scm`)**:
  インタプリタがループ内で一時的に割り当てる環境フレームやボクシングされたペア（`cons`）のうち、トレース外部へエスケープしないものを **Virtual Object** として検出し、ヒープ割り当て（GC 負荷）を完全に消去してレジスタ間の直接受け渡しへと縮退させる。
- **安全な脱出（Deoptimization / Bailout, `proteus/jit/runtime/deopt.scm`）**:
  `%jit-guard-type-runtime` において動的型が投機的仮定（例：`fixnum`）に違反した場合、直ちに失敗継続 `fail-k`（Deopt スナップショットを保持したトランポリン）を起動し、インタプリタの抽象機械状態を1ビットの欠落もなく復元してベースライン解釈実行へとフォールバックする（CWE-617 防御）。

#### 4.4 Proteus AOT による JIT 内蔵スタンドアロン Scheme インタプリタ（`bin/proteus`）の生成

ケースBの最大の強みは、**「この内因的メタトレーシング JIT エンジンを内蔵した Scheme インタプリタ（`proteus/driver/jit.scm`）自体が 100% Pure Scheme で書かれており、Proteus AOT コンパイラによって単一のネイティブ ELF 実行バイナリ（`bin/proteus`）へとコンパイルされる」** 点にある。
これにより、RPython における `pypy-c` と全く同じ構造（インタプリタ＋メタトレーシング JIT を AOT コンパイルして得られる超高速動的言語 VM）が、外部 C コードや Python への依存ゼロで、Scheme 自身の自己完結パイプラインとして実現される。

---

### 5. 【ケースC】オフライン部分評価（4値 BTA + Stage-Poly）＆ Direct Cogen による Scheme インタプリタ／コンパイラ双対合成（Paradigm C）

#### 5.1 メタ段階部分評価：言語仕様（Static/`Now`）× 実行時プログラム（Dynamic/`Later`）からの高速インタプリタ生成

ケースCでは、`DSN-33-21` のステージ多相部分評価器（`eval-in-stage` / `stage-poly-lower`）と `DSN-33-22` の言語ワークベンチ（`FrameDescriptor`, `Direct Cogen`）を **Scheme 言語自身のメタ循環評価器（Meta-Circular Evaluator）** に適用する。

まず、4値束縛時間束（4-Valued Binding-Time Lattice, Issue #874）：
$$\mathcal{L}_{\text{BTA}} = \{ \bot_{\text{Static}} \sqsubset \mathsf{Now} \sqsubset \mathsf{Later} \sqsubset \top_{\text{Dynamic}} \}$$
を用いて、メタ評価器 $\mathrm{MetaEval}(\mathcal{G}_{\text{Scheme}}, \mathrm{ frame\text{-}desc}, \mathrm{expr}, \mathrm{runtime\text{-}frame})$ の各入力に以下の束縛時間属性を与える：

1. **Static (`Now`) に分類されるメタ層情報**:
   - Scheme のコア構文ディスパッチテーブル（`quote`, `if`, `begin`, `let`, `set!`, `lambda`, プリミティブ演算子集合）
   - コンパイル時マクロ展開規則および組み込み定数辞書
   - スコープ内の変数名リストと静的スロット割り当て記述子 `<guest-frame-descriptor>`（`gfd`）
2. **Dynamic (`Later`) に分類される実行時情報**:
   - 実行時のフレームベクタ `runtime-frame` 内の具体的な動的値（または動的入力式）

この束縛時間分割のもとで `bta-hybrid-stage-lower`（ハイブリッドオフライン BTA × オンライン PSDS 部分評価, Issue #891）を実行すると、メタ層の辞書検索・マクロ構文解析・変数名文字列比較がすべて `Now` ステージで蒸発し、**純粋なスロットインデックス参照とプリミティブ演算のみからなる高速 Scheme インタプリタ（および残余評価ルーチン）**が自動合成される。

#### 5.2 ゲストスタックフレーム記述子（`FrameDescriptor`）による連想リスト環境探索の $O(1)$ スロット平坦化

従来の素朴な Scheme メタ循環評価器が遅い最大の原因は、変数参照のたびに連想リスト `((x . 10) (y . 20) ...)` を `assq` で $O(N)$ 線形探索することにある。

ケースCでは、`workbench/frame.scm`（Issue #892）の `<guest-frame-descriptor>` と `workbench/value_tagging.scm` / `nan_boxing.scm`（Issue #893）を組み合わせ、部分評価時（`Now`）にすべての変数名を決定論的な 0 始まりの整数スロット番号 `slot-idx` に解決する：

```scheme
;; 部分評価前: 連想リスト env から変数 'total を探索する評価器コード
(let ((entry (assq 'total env)))
  (if entry (cdr entry) (error "unbound variable" 'total)))

;; Stage-Now における FrameDescriptor 解決 (gfd-lookup-slot / gfd-alloc-slot!)
;; 'total -> slot 0 が静的に確定し、Stage-Later には O(1) スロット参照命令のみが残余化される：
(LIR-SLOT-REF 0 total)   ; または (local-slot-ref 0) -> (vector-ref frame 0)
```

これにより、生成されたインタプリタおよび残余コードにおける環境探索コストは **完全に $O(1)$（単一の配列インデックス参照または CPU レジスタ参照）** へと平坦化される。

#### 5.3 第1二村射影（Tower Collapse）：生成された Scheme インタプリタからのディスパッチループ完全消去

続いて、この Scheme インタプリタ $\mathrm{Interp}_{\text{Scheme}}$ に具体的な Scheme プログラム $p$ を **Static (`Now`)** として与え、`stage-poly-lower` を適用する（**第1二村射影**）。

```mermaid
flowchart LR
    subgraph Input ["第1二村射影の入力"]
        Interp["Scheme インタプリタ定義<br/>(scheme-stage-poly-interp)"]
        Prog["対象 Scheme プログラム p<br/>例: (let ((a (+ x 3))) (* a 2))"]
    end

    subgraph PE ["stage-poly-lower (Now/Later 分離)"]
        NowStep["Now ステージ (コンパイル時蒸発):<br/>・car/cdr による AST 分解<br/>・eq? によるタグ分岐 ('let, '+, '*)<br/>・FrameDescriptor スロット番号解決"]
        LaterStep["Later ステージ (残余 ANF 生成):<br/>・動的変数 x のロード<br/>・プリミティブ算術演算 (+, *)"]
        NowStep --> LaterStep
    end

    subgraph Output ["第1二村射影の出力 (Tower Collapse 完了)"]
        Residual["平坦化された L-Residual-ANF:<br/>(let-anf ((t0 (+ x 3)))<br/>  (* t0 2))"]
    end

    Interp --> PE
    Prog --> PE
    PE --> Output
```

**Tower Collapse（インタプリタの塔の崩壊）の不変条件**:
- 出力された残余 AST（`L-Residual-ANF`）には、インタプリタが持っていた構文タグ検査（`eq?`, `cond`, `case`）、AST 分解操作（`car`, `cdr`, `cadr`）、環境探索（`assq`, `gfd-lookup-slot`）が **1つも残存しない（完全消去）**。
- 残余 AST は `proteus/lir/` ブリッジ（Issue #889）を経由してそのまま x86-64 ネイティブ機械語または C99 へと出力される。

#### 5.4 第2・第3二村射影（Direct Cogen `--cogen`）：Scheme インタプリタ定義からスタンドアロン Scheme コンパイラ CLI の再合成閉路

さらにケースCでは、`workbench/cogen.scm`（Issue #895, #909）の **Direct Cogen エンジン（第2・第3二村射影）** を Scheme インタプリタ自身に適用する：

$$\mathrm{Comp}_{\text{Scheme}} = \llbracket \mathrm{derive\text{-}cogen\text{-}compiler} \rrbracket (\mathrm{Interp}_{\text{Scheme}}, \text{'tagging})$$

1. **インメモリのコンパイラ自動導出 (`derive-cogen-compiler`)**:
   Scheme インタプリタの評価規則とオブジェクトモデル（`'tagging` または `'nanbox`）を `derive-cogen-compiler` に渡すだけで、Scheme の S式 AST を受け取って直接 `LIR-*` 命令木（`LIR-CONST`, `LIR-SLOT-REF`, `LIR-SLOT-SET!`, `LIR-BINOP`, `LIR-IF`, `LIR-SEQ`, `LIR-CALL`）を出力する **Scheme コンパイラ手続き `(compiler ast gfd)`** が即座に合成される。
2. **スタンドアロン CLI コンパイラソース＆バイナリ自動合成 (`synthesize-compiler-cli-source` / `proteus-cogen`)**:
   ```bash
   ./bin/proteus-boot compiler.scm --cogen \
       --interpreter=workbench/scheme_interp.scm \
       --grammar=tools/grammars/scheme_s_expr.peg \
       -o bin/proteus-scheme-cogen \
       --runtime-model=tagging
   ```
   これにより、**「Proteus コンパイラ $\to$（メタ特殊化 / ケースA・C）$\to$ Scheme インタプリタ $\to$（第2二村射影 Direct Cogen）$\to$ スタンドアロン Scheme コンパイラ」** という完全な双対サイクル（自己再生閉路）が閉じる。

---

### 6. 四重差分オラクル（Quadruple-Differential Oracle）と意味論的不変条件の機械的証明

#### 6.1 4系統実行エンジン（Now / Case-A / Case-B / Case-C）の等価性定理

`DSN-33-21` §3.6 で導入した三重差分オラクル（`run-triple-differential-oracle`）を拡張し、本設計書で規定した **3つのケースすべて＋直接オラクル** の計4系統が、任意の純粋 Scheme プログラム $p \in L_{\text{core}}$ と環境 $\rho$ に対して **ビット単位で完全に同一の評価結果を返す** ことを検証する **四重差分オラクル（Quadruple-Differential Oracle）** を定義する。

$$\forall p \in L_{\text{core}}, \forall \rho \in \mathrm{Env}: \quad V_{\text{Now}}(p, \rho) \equiv V_{\text{Case-A}}(p, \rho) \equiv V_{\text{Case-B}}(p, \rho) \equiv V_{\text{Case-C}}(p, \rho)$$

ここで：
1. **$V_{\text{Now}}(p, \rho)$**: `eval-in-stage` に `Now` 辞書を渡したコンパイル時直接評価結果。
2. **$V_{\text{Case-A}}(p, \rho)$**: コンパイラパイプラインで $p$ を残余 ANF / LIR に降格し、ターゲット VM（`eval-residual-anf-expr` ＆ `<lir-vm>`）で解釈実行した結果（**ケースA**）。
3. **$V_{\text{Case-B}}(p, \rho)$**: `auto-instrument-ast` でループ計装した Scheme インタプリタ上で実行し、ホットループをオンライン第1二村射影（`pe-optimize-trace`）でトレース特殊化して評価した結果（**ケースB**）。
4. **$V_{\text{Case-C}}(p, \rho)$**: ステージ多相インタプリタに対してオフライン第1二村射影（Tower Collapse）および第2二村射影（`derive-cogen-compiler` $\to$ `lir-eval`）を適用して評価した結果（**ケースC**）。

```scheme
;; 四重差分オラクルのリファレンス検証手続き
(define (run-quadruple-futamura-oracle expr env)
  (let* ((v-now    (eval-with-now-oracle-opt expr env *ctfe-default-step-limit* *ctfe-default-depth-limit*))
         (v-case-a (case-a-compositional-eval expr env))
         (v-case-b (case-b-meta-tracing-jit-eval expr env))
         (v-case-c (case-c-offline-futamura-cogen-eval expr env))
         (all-eq?  (and (equal? v-now v-case-a)
                        (equal? v-case-a v-case-b)
                        (equal? v-case-b v-case-c))))
    (list all-eq? v-now v-case-a v-case-b v-case-c)))
```

#### 6.2 メタモルフィック摂動ファジングと Tower Collapse 構文消去アサーション

四重差分オラクルに加え、以下の2つの構造的アサーションを CI テストスイートで常時強制する：

1. **Tower Collapse 構文完全消去アサーション**:
   ケースB（最適化後 JIT トレース）およびケースC（第1・第2二村射影後の残余 ANF / LIR）の生成コード木を `ast-contains-symbol?` で全走査し、インタプリタ内部のディスパッチ用シンボル（`'eval-dispatch`, `'assq`, `'gfd-lookup-slot`, `'PUSH-CONST`, `'LOAD-VAR` 等）およびステージ注釈メタ構文（`'stage-now`, `'stage-later`, `'stage-lift`）が **完全 0 件** であることを機械的にアサートする。
2. **メタモルフィック等価変形検証**:
   入力プログラム $p$ に対して意味保存変形（算術恒等変換 $e \mapsto (+ e\ 0)$、冗長 `let` 束縛挿入、死分岐 `(if #t e1 e2)` 挿入）を施した $p'$ について、ケースCの第1・第2射影が出力する正規化残余コードが正規形において同値となることを検証する。

---

### 7. セキュリティ脅威モデルと多層防御の統合適用（Security & Threat Attestation）

本実証アーキテクチャでは、基盤各層の正本文書（[[DSN-33-21]](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)・[[DSN-33-22]](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)・[[DSN-33-23]](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)・[[DSN-33-42]](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)）で規定された防御機構を 3 方式すべてに統合適用し、四重オラクルおよび E2E テストで検証する。

| 対象レイヤー / CWE | 適用する防御機構（正本仕様） | 実証上の不変条件・上限パラメータ |
| :--- | :--- | :--- |
| **特権分離・越境遮断**<br/>*(CWE-94 / 95 / 78 / 22)* | `lib/eval.scm` の不変 `<environment>`（`%r7rs-env-mutable? = #f` での `define`/`set!` 拒絶）、`stage-csp-valid?`（`DSN-33-21`）、Zero Shell Invocation ＆ パス検証（`DSN-33-22`: `cogen-validate-path` / `cogen-validate-output-path`） | 生クロージャや I/O ポートの `Later` 越境で `stage-csp-error` 送出。`..` パストラバーサル・外部シェル起動を完全遮断。 |
| **Stage-Poly / CTFE 層**<br/>*(CWE-400: ケースA/C)* | `DSN-33-21` 決定論的燃料・深度バウンド | `*ctfe-default-step-limit*` ($10,000$) / `*ctfe-default-depth-limit*` ($256$) 到達時に `%ctfe-failure` で安全停止・フォールバック。 |
| **Direct Cogen 層**<br/>*(CWE-400: ケースC)* | `DSN-33-22` 決定論的燃料・深度バウンド | `*cogen-default-fuel*` ($100,000$) / `*cogen-max-recursion-depth*` ($500$) 到達時に `'recursion-limit-exceeded` で停止。 |
| **Meta-Tracing JIT 層**<br/>*(CWE-400/119/787/617: ケースB)* | `DSN-33-23` トレース上限、W^X メモリ保護（`jit_buffer.scm`）、失敗継続 `fail-k` による無損失 Deopt | `*jit-max-trace-length*` ($1,000$) / `*jit-max-guard-count*` ($256$) 到達時は `tracer-reset!`。`PROT_WRITE \| PROT_EXEC` 同時許可を禁止。 |
| **Canonical LIR VM 層**<br/>*(CWE-400/119: ケースA Tier-3)* | `DSN-33-42` `<lir-vm>` 燃料・線形メモリ保護 | `*lir-vm-default-fuel*` ($10,000,000$) / $16\text{MB}$ 境界 + NULL ページ保護 ($0..4095$) 違反で `<vm-trap>` 生成。 |

---

### 8. 段階的実装・検証ロードマップ ＆ 4大品質ゲート

本設計書（`DSN-33-43`）で規定した3方式統合 Scheme インタプリタ生成アーキテクチャの実装・実証状況と今後の拡張ロードマップを以下に示す。

#### 8.1 フェーズ別構成とトレーサビリティ

| フェーズ | 対象ケース | 主要コンポーネント・検証テスト | 関連 Issue | ステータス |
| :--- | :--- | :--- | :--- | :---: |
| **Phase I1** | **ケースA基盤** | `eval-in-stage` (`Now` 辞書)、`eval-residual-anf-expr`、`<lir-vm>` (`vm/lir_interpreter.scm`)、R7RS `lib/eval.scm`、`.sbi` v2 DAG キャッシュ | #716, #834, #839, #872, #881 | **完了** |
| **Phase I2** | **ケースB基盤** | `jit-merge-point!` / `jit-guard-type!`、`auto_instrument.scm`、限定継続 `delimcc.scm`、トレース部分評価器 `pe.scm`、`driver/jit.scm` | #507, #511, #898, #899, #900, #901 | **完了** |
| **Phase I3** | **ケースC基盤** | 4値 BTA 束、`stage-poly-lower`、`<guest-frame-descriptor>`、`workbench/cogen.scm` (`derive-cogen-compiler`, `--cogen`)、`eval-in-stage-apply` × `specialize-or-widen` 接続 | #874, #877, #879, #885, #892, #895, #909, #942 | **完了** |
| **Phase I4** | **3方式統合実証** | ケースA・B・C の3方式すべてを単一の Scheme サブセット評価器に対して一気通貫で駆動し、**四重差分オラクル（Quadruple-Differential Oracle）** と Tower Collapse・Self-Cogen 閉路を E2E で一括検証する統合ハーネスの構築 | #937 (設計) ＆ #1006 〜 #1011 | **完了** |
| **Phase I5** | **実用高速インタプリタ二系統比較** | コンパイラ開発高速化のための「インメモリ AOT/JIT コンパイル＋即実行（Compile-and-Go: `bin/proteus-cng`）」および「AOT 化高速バイトコード VM 型（`bin/proteus-vm`）」の並行実装・Differential Testing・性能比較・R7RS 準拠整合 | [#1013](../issues/closed/1000-1499/1013-implement-in-memory-compile-and-go-scheme-interpreter.md), [#1014](../issues/closed/1000-1499/1014-implement-aot-compiled-fast-bytecode-vm-scheme-interpreter.md), [#1023](../issues/closed/1000-1499/1023-build-proteus-cng-binary-and-native-mmap-execution.md), [#1024](../issues/closed/1000-1499/1024-align-proteus-cng-jit-with-aot-stdlib-and-r7rs-conformance.md) | **完了 (I5-1/1b/I5-2 全完)** |
| **Phase I6** | **全実行系・二村射影 完全 SSOT 統合** | 共通 R7RS フロントエンドの環境引数化（AOT/CNG 100% 共通化）、Core ANF ステージ多相評価器（`eval-core-anf`）による意味論 1 本化と第 1〜第 3 二村射影接続、および `lib/eval.scm`・`bin/proteus`（`mini-eval` 廃止）の移植 | [#1025](../issues/closed/1000-1499/1025-unify-r7rs-frontend-with-explicit-env-for-aot-cng-ssot.md), [#1026](../issues/closed/1000-1499/1026-unify-core-anf-stage-poly-evaluator-and-futamura-projections.md), [#1027](../issues/closed/1000-1499/1027-migrate-eval-and-proteus-jit-to-shared-frontend-and-core-anf-ssot.md) | **計画中** |

#### 8.2 4大品質ゲート遵守規準

本設計書および関連実装の変更にあたっては、以下の4大品質ゲートを 100% 通過することを絶対条件（Definition of Done）とする：
1. **Python / Scheme 構文・静的解析ゲート**: `make py_compile && make static_analysis` および `make lint_sexpr verify_zero_gauche` がエラー 0 件で PASS すること。
2. **二村射影・Cogen・JIT E2E テストゲート**: `make test_futamura_projection test_workbench_cogen` を含む全テストスイートが 100% PASS すること。
3. **完全相対パス・ドキュメント台帳同期ゲート**: `docs/`, `benchmarks/`, `.agents/` 内の全 Markdown ファイルにおいて絶対パス参照が 0 件であり、`MNG-01` および `DSN-33` 系全設計書の相互参照リンクが完全に整合していること。
4. **セルフホスティング不動点ゲート**: 3段階ブートストラップ（`Stage 2 -> Stage 3 diff 0`）の決定論的不動点が維持されていること。

---

### 9. 実用高速 Scheme インタプリタ二系統（インメモリ AOT/JIT 即実行型 ＆ AOT 化高速バイトコード VM 型）の並行実装と比較評価

#### 9.1 二系統並行実装の目的
Proteus コンパイラ自身の開発・テスト・デバッグイテレーションを高速化するため、同一の Proteus フロントエンド（リーダー・マクロ展開・脱糖）を共有しつつ、実行エンジンのトレードオフが異なる **2 系統の実用高速 Scheme インタプリタ** を並行実装し、定量的な比較評価および Differential Testing（VM 結果 == Compile-and-Go 結果）を行う。

#### 9.2 系統 1: インメモリ AOT/JIT コンパイル＋即実行（Compile-and-Go）型（Issue #1013）
- **アーキテクチャ**: Proteus のインメモリコンパイルパイプラインと W^X 実行メモリ管理（`proteus/jit/runtime/jit_buffer.scm`）および内部アセンブラ（`proteus/backend/144a_x86_assembler.scm` 等）を直結し、外部プロセス起動や一時ファイル I/O を一切介さずにメモリ上で x86-64 機械語を直接生成・即実行する。
- **特徴**: Chez Scheme の REPL / `eval` に近い Compile-and-Go 実行モデルであり、ループやコンパイラパス本体のような計算負荷の高い処理においてネイティブ実行並みの高スループットを発揮する。

#### 9.3 系統 2: AOT 化された高速バイトコード VM 型（Issue #1014）
- **アーキテクチャ**: Proteus フロントエンド（リーダー・マクロ展開・脱糖）の出力からコンパクトなバイトコード列を生成し、Proteus AOT コンパイラ自身によってネイティブ ELF バイナリとしてコンパイルされた高速バイトコード VM（`proteus/vm/`）で解釈実行する。
- **特徴**: 1 式あたりのコンパイルおよび起動レイテンシが極めて小さく、ネイティブコード生成バックエンドのバグから独立した安定した動作と高いデバッグ性（スタックトレース・命令ステップ検査）を提供する。

#### 9.4 比較評価軸
二系統の実用性およびコンパイラ開発基盤としての適性を評価するため、以下の 5 軸で継続的に計測・検証する：
1. **起動＋小スクリプト実行レイテンシ**: REPL 応答性および単体テスト高速実行の指標。
2. **計算・S式処理・コンパイラパス実行スループット**: 重いマクロ展開・パス変換・数値演算の実行速度。
3. **R7RS・Proteus 自己構文カバレッジ**: `define-syntax` / `syntax-rules` / `include` / `call/cc` 等の対応範囲。
4. **メモリ使用量**: 実行時ヒープおよび生成コード／バイトコード領域の消費量。
5. **二系統間の Differential Testing 一致率**: 同一入力に対する VM 実行結果と Compile-and-Go 実行結果の 100% 一致検証（バックエンド／最適化パスの正しさの検証オラクルとして機能）。

#### 9.5 Phase I5-1b / #1023–#1024 実測比較評価（`bin/proteus-cng` W^X ネイティブ実行 vs `bin/proteus` vs ILisp vs AOT）

[Issue #1023](../issues/closed/1000-1499/1023-build-proteus-cng-binary-and-native-mmap-execution.md) で構築したスタンドアロン `bin/proteus-cng`（W^X `sys-mmap-32bit` → `sys-mprotect(RX)` ネイティブ機械語実行）に対し、[Issue #1024](../issues/closed/1000-1499/1024-align-proteus-cng-jit-with-aot-stdlib-and-r7rs-conformance.md) にてホスト `proteus_stdlib` 動的リンクテーブル（`proteus_host_export_table` / `%get-host-export-table`・`CWE-829` ホワイトリスト＋未解決外部シンボル fail-loud 検証）、`scope-resolve-all` フロントエンドパス整合、`stdlib_macros.scm` 展開規則シード、および共通コンパイラ／リーダーバグ修正（`'#( ... )` ベクタ、`>= 3` 引数比較、`bytevector?`/`procedure?` タグ分離、`make-string` 初期化）を統合し、合わせて `bin/proteus` のサイレント `0` フォールバック撤廃と `lib/eval.scm`（`letrec` 修正）接続を実施した。

1. **5 回中央値ベンチマーク比較（`arith_let`, `fact_12`, `fib_15`, `loop_10k`）**:
   - **ILisp (Python eval)**: `0.006 ms` / `0.099 ms` / `3.728 ms` / `18.808 ms`
   - **`bin/proteus` (Cold CLI)**: `4.967 ms` (`60`) / `4.233 ms` (`479001600`) / `6.394 ms` (`610`) / `16.706 ms` (`49995000`)
   - **`bin/proteus-cng` (Cold CLI)**: `29.195 ms` / `29.747 ms` / `31.701 ms` / `31.019 ms`
   - **`bin/proteus-cng` (Warm Native W^X, 500x キャッシュヒット差分)**: **`0.0095 ms`** / **`0.0175 ms`** / **`0.0226 ms`** / **`0.0343 ms`**（`#1023`: `0.0120` / `0.0211` / `0.0402` / `0.0186 ms`。`fib_15` で ILisp 比 **165x**、`loop_10k` でトラップ無し・ILisp 比 **548x** を達成）
2. **R7RS-small 923 件テストスイート (`ilisp/tests/r7rs_tests.scm`, `make test_r7rs_jit_cng`)**:
   - **`bin/proteus`**: `#1023` `168 PASS / 747 FAIL / 0 ERR / 8 TO (4.86 s)` → `#1024` **`566 PASS / 210 FAIL / 136 ERR / 11 TO (9.25 s)`**（18.2% → **61.3%**、+398 PASS）
   - **`bin/proteus-cng`**: `#1023` `232 PASS / 11 FAIL / 556 ERR / 124 TO (103.35 s)` → `#1024` **`608 PASS / 100 FAIL / 206 ERR / 9 TO (22.26 s)`**（25.1% → **65.9%**、+376 PASS、タイムアウト **124 → 9 (-92.7%)**、エラー **556 → 206 (-62.9%)**）
   - **両系統差分一致**: 両方 PASS = `455`、`proteus-cng` のみ PASS = `153`、`proteus` のみ PASS = `111`。
3. **AOT (`build/proteus-modular` + `stdlib_macros.scm` + `build/proteus_stdlib.o`) パリティ検証**:
   - ネスト `let` シャドウイング (`35`), `(real? +inf.0)` (`#t`), `(vector? '#(1 2 3))` (`#t`), `(< 1 2 3)` (`#t`), `(bytevector? '())` (`#f`) の全 5 件で **AOT == CNG (5/5 = 100%)** を実証（詳細数値・セクション別内訳は [ref_benchmarks.md](../../docs/ref_benchmarks.md) §3.1 および [ref_r7rs_compliance.md](../../docs/ref_r7rs_compliance.md) §4 を参照）。

#### 9.6 Phase I5-2 / #1014 実測評価（`bin/proteus-vm` 高速バイトコード VM vs `bin/proteus-cng` vs `bin/proteus`）

[Issue #1014](../issues/closed/1000-1499/1014-implement-aot-compiled-fast-bytecode-vm-scheme-interpreter.md) にて構築した AOT 化高速バイトコード VM `bin/proteus-vm`（静的バイトコード検証・ステップ Fuel 上限・`proteus_stdlib` ホワイトリスト・末尾呼び出し最適化・`define-record-type`/`syntax-rules` 統合）との 3 系統比較により、§9.1〜9.4 で設計した「軽量高速起動な VM 系統 vs 高スループットネイティブ CNG 系統」のトレードオフを定量的かつ完全に実証した：

1. **バイナリサイズ・起動レイテンシ・ピーク RSS（5 回中央値）**:
   - **`bin/proteus-vm`**: **`1.3 MB`**（`compiler_passes.scm` 非リンク）、Cold 起動 **`1.030 ms`**（`bin/proteus-cng` `29.735 ms` 比 **28.9x 高速**、`bin/proteus` `4.024 ms` 比 **3.9x 高速**）、ピーク RSS `13,732 KB`。
   - **Cold CLI ベンチ (`arith_let`, `fact_12`, `fib_15`, `loop_10k`)**: `bin/proteus-vm` が **`1.113 ms` / `1.176 ms` / `1.528 ms` / `2.608 ms`** と全 4 種で最速（`bin/proteus`: `4.075` / `4.093` / `6.147` / `15.251 ms`、`bin/proteus-cng`: `29.608` / `29.981` / `30.623` / `32.322 ms`）。
   - **Warm スループット**: `bin/proteus-vm`（`0.0001` / `0.0035` / `0.4675` / `1.5391 ms`）に対し、定常計算は `bin/proteus-cng` Warm W^X（`0.0095` / `0.0175` / **`0.0226`** / **`0.0343 ms`**）が `fib_15` **20.7x**・`loop_10k` **44.9x** 高速であり、両系統の役割分担が成立。
2. **R7RS-small 923 件 3 系統テスト（`make test_r7rs_vm_cng`）**:
   - **`bin/proteus-vm`**: **`695 PASS / 77 FAIL / 147 ERR / 4 TO`**（準拠率 **75.3%**, 全 923 件 **`3.96 s`** — `bin/proteus-cng` の `26.39 s` 比 **6.66x 高速**）。
   - **3 系統差分一致**: 全 3 系統 PASS = `452`、`proteus-vm + proteus-cng` PASS = `570`、`proteus-vm` 単独 PASS = `24`。

---

### 10. 全実行系・二村射影の完全 SSOT 統合アーキテクチャ（Phase I6: #1025〜#1027）

#### 10.1 現状の SSOT ギャップ（Phase I5 / #1024 時点）
[Issue #1024](../issues/closed/1000-1499/1024-align-proteus-cng-jit-with-aot-stdlib-and-r7rs-conformance.md) によって下位層（`proteus/lir/*`・`proteus/backend/*`・`proteus_stdlib`）の共有と `bin/proteus-cng` / `bin/proteus` の大幅な R7RS 適合率向上が達成された一方、上位層（構文展開・フロントエンド・動的意味論）は以下の 4 系統に分散したままとなっている：

1. **AOT / CNG 手書きフロントエンド**（[driver.scm](../../src/driver/driver.scm), [compile_and_go.scm](../../src/driver/compile_and_go.scm)）
2. **R7RS 実行時ツリーウォーク評価器**（[eval.scm](../../lib/core/eval.scm)）
3. **`bin/proteus` の独自トレース対象評価器 `mini-eval`**（[jit.scm](../../src/driver/jit.scm)）
4. **二村射影用ステージ多相サブセット評価器**（[eval_in_language.scm](../../src/core/eval_in_language.scm) の `stage-poly-lower` / `make-scheme-cogen-interp-spec`）

#### 10.2 二層 SSOT アーキテクチャ（共通 R7RS フロントエンド ＋ 単一 Core ANF ステージ多相評価器）
巨大な R7RS 表面構文すべてを直接部分評価・二村射影の対象とするのではなく、フロントエンド共通化と極小 Core ANF 意味論 SSOT の二層構造へ段階的に収束させることで、インタプリタ・JIT・Compile-and-Go・第 1/2/3 二村射影・AOT 間の挙動乖離を構造的に根絶する：

```mermaid
flowchart TD
    SRC["R7RS ソースコード"] --> FE["共通 R7RS フロントエンド SSOT<br/>(macro-expand / desugar / scope-resolve-all / Core ANF)"]
    FE -->|"Core ANF (約8〜12構文)"| CORE["単一 Core ANF ステージ多相評価器<br/>(eval-core-anf: 意味論 SSOT)"]
    CORE -->|"直接解釈"| INTERP["R7RS eval / REPL<br/>(lib/eval.scm 置換)"]
    CORE -->|"オンライン第1射影 (Meta-Tracing)"| JIT["bin/proteus<br/>(mini-eval 廃止 / Deopt ガード)"]
    CORE -->|"第2・第3二村射影 (Cogen / LIR 降格)"| AOT["bin/proteus-cng / AOT<br/>(LIR → x86-64 / ARM64 / C99)"]
```

#### 10.3 3 段階統合ロードマップと移植時の設計要件

1. **Phase I6-1 ([Issue #1025](../issues/closed/1000-1499/1025-unify-r7rs-frontend-with-explicit-env-for-aot-cng-ssot.md))**:
   - **共通 R7RS フロントエンドの環境引数化**: `macro-expand` / `desugar` / `scope-resolve-all` / Core ANF 変換を、コンパイラグローバル変数へ暗黙依存しない明示的 `<environment>`・マクロテーブル引数型 API として切り出し、一括 AOT とインクリメンタルな `bin/proteus-cng` / `eval` / REPL で 100% 同一フロントエンドを共有する。
2. **Phase I6-2 ([Issue #1026](../issues/closed/1000-1499/1026-unify-core-anf-stage-poly-evaluator-and-futamura-projections.md))**:
   - **Core ANF ステージ多相評価器（意味論 SSOT）の確立**: `#1025` が吐く約 8〜12 構文の Core ANF だけを対象とする `eval-core-anf` を定義し、[eval_in_language.scm](../../src/core/eval_in_language.scm) の `stage-poly-lower`（第 1 射影）および Direct Cogen（第 2・第 3 射影）と LIR 降格を同一の意味論 SSOT に接続する。
3. **Phase I6-3 ([Issue #1027](../issues/closed/1000-1499/1027-migrate-eval-and-proteus-jit-to-shared-frontend-and-core-anf-ssot.md))**:
   - **インタプリタ・JIT 側への移植要件**:
     - [eval.scm](../../lib/core/eval.scm) の重複ツリーウォーク評価器および [jit.scm](../../src/driver/jit.scm) の `mini-eval` を廃止し、`#1025` 共通フロントエンド＋`#1026` `eval-core-anf` へ置換する。
     - **`call/cc`・多値・例外の透過共有**: `eval-core-anf` 自身が Proteus ホストの継続・`values`・`raise` を透過利用し、JIT トレース中の捕捉・脱出に対して安全な deopt ガードを設ける。
     - **モジュール分離リンク**: 全 AOT バイナリ肥大化を防ぐため、`(scheme eval)` 利用バイナリおよび `bin/proteus` / `bin/proteus-cng` / REPL のみが共通フロントエンドをリンクする分離構成とする。

---

## 11. ステージ多相・二村射影の次期高度化ロードマップ（SSOT）

| 項目 | 概要 | 状態 / Issue |
| :--- | :--- | :--- |
| **フィールド粒度 PSDS BTA ＆ 2 段階プロファイル** | [stage_impl.scm](../../lib/proteus/workbench/stage_impl.scm) へ `psds`（フィールド単位 `now`/`later` 追跡＋オンデマンド具体化）を追加し、生成 `<dsl>c` へ `--cng-opt=fast\|opt` 2 段階プロファイルを統合 | **Closed** ([#1363](../issues/closed/1000-1499/1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)) |
| **異種混合（CPU ホスト＋GPU デバイス）同時特化** | 単一のテンソル／配列 DSL 評価器から `Now` で形状・型タグを蒸発させ、CPU ホスト起動コードと `L_gpu_kernel`（[DSN-33-13](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) / [#1335](../issues/closed/1000-1499/1335-gpu-kernel-dialect-ptx-cuda-and-wgsl-webgpu-backend.md)）を同一レイアウト SSOT から同時生成 | **Open** ([#1367](../issues/closed/1000-1499/1367-cogen-heterogeneous-cpu-gpu-dual-specialization-frontend.md)) |
| **多言語 Cogen 自己再生固定点 ＆ 四重オラクル CI ゲート** | `Now`/`Case-A`/`Case-B`/`Case-C` 四重オラクルと自己再生固定点を Scheme（15+ 実用ケース）＋第 2 言語（Mini-C/Mini-Python サブセット）へ拡張し、`make test_cogen_fixpoint` を CI 必須ゲート化 | **Closed** ([#1369](../issues/closed/1000-1499/1369-cogen-multilang-fixpoint-and-quadruple-oracle-ci-gate.md)) |
| **Direct Cogen R7RS 意味論拡張 ＆ 本番 MIR/LIR 直結** | Direct Cogen を本番 `L_anf` / `L_mir_ssa` / `L_lir` パイプラインへ直結 | **Closed** ([#1394](../issues/closed/1000-1499/1394-cogen-r7rs-full-semantics-and-production-mir-bridge.md)) |
| **Scheme フロントエンド第2二村射影導出 ＆ 3-Stage 不動点** | ステージ多相評価器 SSOT から `--frontend=cogen` 切替および `stage2 == stage3` を実証 | **Closed** ([#1395](../issues/closed/1000-1499/1395-scheme-frontend-second-futamura-projection-derivation-and-self-host.md)) |
| **工学的第3二村射影（Picopass 合成）の中下位展開** | `define-lir-picopass` / `fuse-cfg-rules` による LIR・x86-64・AArch64 走査器自動合成 | **Closed** ([#1396](../issues/closed/1000-1499/1396-engineering-third-futamura-picopass-synthesis-for-lir-and-backends.md)) |
| **C99 ステージ多相 CTFE 単一ソース化 ＆ サブセット Cogen** | C サブセットの `Now`/`Later` 統一・Stream/CPS・PSDS 統合と 4 者差分オラクル実証 | **Closed** ([#1397](../issues/closed/1000-1499/1397-c99-stage-polymorphic-evaluator-ctfe-ssot-and-subset-cogen.md)) |
| **宣言的第3二村射影メタ生成器 ＆ ハイブリッド境界固定** | `<cogen-meta-spec>` から実行時分岐蒸発済みスタンドアロン Direct Cogen を合成し、`COGEN-META-BOUNDARY-001` 契約を固定 | **Closed** ([#1398](../issues/closed/1000-1499/1398-true-third-futamura-projection-cogen-meta-generator-and-hybrid-boundary.md)) |
