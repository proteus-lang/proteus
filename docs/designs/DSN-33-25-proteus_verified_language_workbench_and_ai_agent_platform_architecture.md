# [DSN-33-25] 検証付きメタコンパイラ＆言語ワークベンチ統合アーキテクチャ設計書
## 〜 人間と AI エージェントが数学的正しさの保証付きで言語・DSL・最適化を安全に量産するための自己完結型基盤 〜

- **文書番号**: `DSN-33-25`
- **親文書**: [[DSN-33] PROTEUS 包括設計仕様書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **階層**: 第 2 層（特殊化・JIT・言語ワークベンチ 統括）
- **文書ステータス**: `PROPOSED (Strategic Architecture Baseline)`
- **上位・関連文書**:
  - [[REQ-01] システム要求事項定義書](../requirements/REQ-01-system_requirements.md)
  - [[REQ-02] 主要機能一覧](../requirements/REQ-02-feature_list.md)
  - [[MNG-01] 文書管理・ドキュメント台帳](../processes/MNG-01-document_ledger.md)
  - [[DSN-33] Proteus ネイティブ AOT コンパイラ包括設計仕様書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
  - [[DSN-33-21] ステージ多相メタコンパイラ ＆ 二村射影フラクタル実行基盤設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-22] Proteus 言語ワークベンチ・PEG 構文解析・Direct Cogen 設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [[DSN-33-31] Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [[DSN-33-42] LIR 実行可能形式意味論・参照 VM & 翻訳検証アーキテクチャ設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [[DSN-33-45] 内蔵 SAST / DAST ＆ ハードニング C99 アーキテクチャ設計書](DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md)
  - [[DSN-33-46] 内蔵証明検証器（Axiom）＆ 関係等価性検証アーキテクチャ設計書](DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md)
  - [[DSN-37] Synapse 二面並行処理ランタイム設計書](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [[DSN-38] TCP / HTTP サーバ ＆ Zero-libc ネットワーク基盤アーキテクチャ設計書](DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [[DSN-33-14] 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- **関連 Issue**:
  - [Issue #1134 (Direct Cogen スタブ・gosh 依存撤廃と `(proteus workbench)` 整備)](../issues/1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
  - [Issue #1135 (「30分で検証付き小言語を作る」DSL チュートリアル ＆ 統一 CLI 導線)](../issues/1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)
  - [Issue #1136 (README・GitHub Pages ポジショニング刷新 ＆ 検証ハッシュ自動同期)](../issues/1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes.md)
  - [Issue #1137 (Axiom × AI 自律修復プロトコル統一 ＆ Cogen `--verify-oracle`)](../issues/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [Issue #1139 (Synapse 二層分離パス本流統合 ＆ `(proteus net http)` Data Plane 実証)](../issues/1139-integrate-synapse-dual-plane-passes-and-http-data-plane.md)
- **【主査・報告】**: Project Manager (PM) / Systems Architect (SA) / IT Specialist (PLC)
- **【共同主査】**: Application Specialist (APS) / Systems Auditor (AUD) / Network Specialist (NET) / IT Strategist (STR) / UI/UX Designer (DES) / Education Specialist (EDU)
- **【参画・協調】**: 全 16 大専門エージェント参画（PM, SEC, SA, QA, DB, NET, IR, STR, SM, EMB, AUD, DES, EDU, SWD, APS, PLC）

---

## 体系目次

- [1. エグゼクティブサマリー ＆ コアポジショニングの再定義](#1-エグゼクティブサマリー--コアポジショニングの再定義)
  - [1.1 戦略的ポジショニング：「検証付きの言語ワークベンチ」への集中](#11-戦略的ポジショニング検証付きの言語ワークベンチへの集中)
  - [1.2 現行コードベース実測ギャップ分析（As-Is vs To-Be）](#12-現行コードベース実測ギャップ分析as-is-vs-to-be)
  - [1.3 統合プラットフォーム全体アーキテクチャ図](#13-統合プラットフォーム全体アーキテクチャ図)
- [2. 柱 1: Direct Cogen × ステージ多相の実体化（DSN-33-22 ギャップ解消）](#2-柱-1-direct-cogen--ステージ多相の実体化dsn-33-22-ギャップ解消)
  - [2.1 `proteus-cogen` のスタブ・Gauche 依存撤廃と実 AOT 合成](#21-proteus-cogen-のスタブgauche-依存撤廃と実-aot-合成)
  - [2.2 `(proteus workbench)` 標準ライブラリの整理](#22-proteus-workbench-標準ライブラリの整理)
  - [2.3 Dual Source Span の診断・S 式出力統合](#23-dual-source-span-の診断s-式出力統合)
- [3. 柱 2: Axiom × AI スーパーオプティマイザ閉ループの製品化（DSN-33-46 拡張）](#3-柱-2-axiom--ai-スーパーオプティマイザ閉ループの製品化dsn-33-46-拡張)
  - [3.1 構造化 S 式診断プロトコル ＆ 終了コード規約](#31-構造化-s-式診断プロトコル--終了コード規約)
  - [3.2 Cogen 導出コンパイラの自動差動オラクル（`--verify-oracle`）](#32-cogen-導出コンパイラの自動差動オラクルverify-oracle)
  - [3.3 `superopt-verify` 統合ワークフロー ＆ AI エージェント開発キット](#33-superopt-verify-統合ワークフロー--ai-エージェント開発キット)
- [4. 柱 3: Synapse 二層分離ランタイムの本流コンパイラ統合（DSN-37 / DSN-38 連携）](#4-柱-3-synapse-二層分離ランタイムの本流コンパイラ統合dsn-37--dsn-38-連携)
  - [4.1 Synapse Nanopass 群の本流パイプライン統合](#41-synapse-nanopass-群の本流パイプライン統合)
  - [4.2 実証ターゲット 1: `(proteus net http)` Data Plane 化による STW-GC 0 ms 達成](#42-実証ターゲット-1-proteus-net-http-data-plane-化による-stw-gc-0-ms-達成)
  - [4.3 実証ターゲット 2: Zero-libc ELF × Synapse Data Plane 組み込み DSL](#43-実証ターゲット-2-zero-libc-elf--synapse-data-plane-組み込み-dsl)
- [5. エコシステム・GTM・オンボーディング設計](#5-エコシステムgtmオンボーディング設計)
  - [5.1 優先ターゲット層と価値提供](#51-優先ターゲット層と価値提供)
  - [5.2 「30分で検証付き小言語を作る」最短オンボーディング導線 ＆ 統一 CLI](#52-30分で検証付き小言語を作る最短オンボーディング導線--統一-cli)
  - [5.3 ドキュメント／Web サイト刷新 ＆ 第三者再現可能検証マニフェスト](#53-ドキュメントweb-サイト刷新--第三者再現可能検証マニフェスト)
- [6. 脅威モデル・品質ゲート・フェーズ別ロードマップ](#6-脅威モデル品質ゲートフェーズ別ロードマップ)
  - [6.1 セキュリティ脅威モデル（CWE 防御）](#61-セキュリティ脅威モデルcwe-防御)
  - [6.2 フェーズ別ロードマップ ＆ 既存 Issue 優先度再配分](#62-フェーズ別ロードマップ--既存-issue-優先度再配分)
- [7. 全 16 大専門エージェント多角的設計レビュー総括（PM 主査）](#7-全-16-大専門エージェント多角的設計レビュー総括pm-主査)

---

## 1. エグゼクティブサマリー ＆ コアポジショニングの再定義

### 1.1 戦略的ポジショニング：「検証付きの言語ワークベンチ」への集中

AI エージェントが短時間で専用言語や最適化コードを生成する時代においては、個別の言語仕様を増やすことよりも、**「作られた言語や最適化が数学的に正しいことを保証できる共通の母艦」**になることが最大の価値となる。

よって本設計書（`DSN-33-25`）では、Proteus の中核ポジショニングを単なる「R7RS Scheme / C99 コンパイラ」や「HTTP サーバ実行環境」ではなく、以下に再定義・統合する。

- **主軸（メインの価値提案）**:
  **人間と AI エージェントが、数学的正しさの保証付きで言語・DSL・最適化を安全に量産するための、自己完結型メタコンパイラ＆言語ワークベンチ基盤**（PEG パーサ + Nanopass 最適化 + Direct Cogen [第2二村射影] + 内蔵形式検証カーネル Axiom + 3種バックエンド [x86-64 / AArch64 / C99]・JIT・VM が単一の S 式コアに統合）。
- **裏付けとして使う実績（Proven Foundation）**:
  これまで達成してきた **R7RS-small 923/923 全合格**、**3段階セルフホスティングのビット完全一致（`Stage 2 == Stage 3`）**、**C99 フロントエンドによる無改変 Lua 5.4.7 + musl 完全静的ビルド＆テスト全合格** は、それ自体を主役として並列展示するのではなく、**ワークベンチおよびバックエンドの実用堅牢性を証明する客観的エビデンス**として位置づける。
- **外部輸出との連携**:
  導出・検証された言語やボトルネック計算を Python / Go / Rust / Wasm へ摩擦ゼロで組み込む輸出基盤は、姉妹仕様書 [[DSN-33-14]](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) として分離・規定する。

### 1.2 現行コードベース実測ギャップ分析（As-Is vs To-Be）

既存リポジトリの精密監査により、「個々の構成要素は高水準で実装済みである一方、ワークベンチとして一気通貫で機能し、外部から検証・利用できる状態への接続が欠落している」以下の 5 大ギャップが特定された。

| 軸 | 現行コードベースの実態（As-Is） | 目標状態（To-Be） | 対応 Issue |
|---|---|---|---|
| **1. Direct Cogen** | [cogen.scm](../../src/workbench/cogen.scm#L366-L458) の `synthesize-compiler-cli-source` / `run-cogen-cli` が入力評価器 (`interp-text`) を解釈しないスタブであり、`#!/usr/bin/env gosh`（Gauche 依存）の固定メッセージ出力スクリプトを生成している。 | PEG パーサ＋ステージ多相評価器（`Now`/`Later`）から、Gauche 依存ゼロで実際にゲストコードを読み取り Tower Collapse 経由でネイティブ ELF/C99 を出力する AOT コンパイラを合成する。 | [Issue #1134](../issues/1134-realize-zero-gauche-direct-cogen-and-workbench-library.md) |
| **2. Axiom × AI 閉ループ** | [driver.scm](../../src/driver/driver.scm#L820-L895) と [diagnostic.scm](../../src/core/diagnostic.scm) に `--diag-format=sexpr`, `--verify-equiv`, `--audit-axioms`, `--fresh`, `--apply-verified-patch` 等が分散存在し、Axiom 反例の診断統合と Cogen 差動オラクルが未接続。 | `--diag-format=sexpr` への反例・`fix-hint` 統一、終了コード規約化、Cogen 導出物に対する `--verify-oracle` 自動等価性チェック、およびルート `CLAUDE.md` を整備する。 | [Issue #1137](../issues/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md) |
| **3. Synapse 二層分離** | [pass_split_planes.scm](../../lib/proteus/synapse/passes/pass_split_planes.scm), [pass_check_affine.scm](../../lib/proteus/synapse/passes/pass_check_affine.scm), [pass_fbip.scm](../../lib/proteus/synapse/passes/pass_fbip.scm), [pass_inject_safepoints.scm](../../lib/proteus/synapse/passes/pass_inject_safepoints.scm) が [test_runtime.mk](../../mk/test_runtime.mk#L227-L250) の単体テスト専用で本流コンパイラに未統合。 | `build/compiler.scm` と [driver.scm](../../src/driver/driver.scm) に統合し、`(proteus net http)` のホットパスや組み込み DSL を Data Plane（独立アリーナ＋FBIP＋Fuel プリエンプション）で実行して STW-GC 0 ms を実証する。 | [Issue #1139](../issues/1139-integrate-synapse-dual-plane-passes-and-http-data-plane.md) |
| **4. 外部輸出工場** | C99 バックエンド（[160_backend_c.scm](../../src/backends/c/160_backend_c.scm)）は単体実行バイナリ用であり、Scheme/DSL からの C ABI `.so` / `.h` 生成や Wasm32 出力経路を持たない（詳細: [DSN-33-14](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)）。 | `(define-export ...)` から依存ゼロ `.c`/`.h`、`--target=shared` `.so`、および Wasm32 バイナリを出力し Python/Go/Rust/JS から即座に呼び出せるようにする。 | [Issue #1138](../issues/1138-implement-c-abi-shared-library-export-and-ffi-templates.md), [#1140](../issues/1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md), [#1141](../issues/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md) |
| **5. GTM・オンボーディング** | [README.md](../../README.md)（旧 `proteus-boot` SHA-256 残存）と [site/index.html](../../site/index.html) が 7 バイナリを並列列挙し、「何でも屋」に見える構成。[examples/](../../examples/) 配下に DSL チュートリアルが存在しない。 | 「検証付き言語ワークベンチ」主軸のサイト・README 刷新、`examples/dsl/` 「30分で小言語を作る」最短導線、および自動検証マニフェスト `benchmarks/VERIFIED_MANIFEST.md` を導入する。 | [Issue #1135](../issues/1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md), [Issue #1136](../issues/1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes.md) |

### 1.3 統合プラットフォーム全体アーキテクチャ図

```mermaid
flowchart TB
    subgraph Authoring ["1. 言語・DSL・最適化 オーサリング (人間 / AI エージェント)"]
        PEG["PEG 文法 (src/peg/)<br/>約20行の宣言的文法"]
        STG["ステージ多相評価器<br/>(Now / Later 辞書)"]
        OPT["最適化・パッチ提案<br/>(LIR / Nanopass)"]
    end

    subgraph Workbench ["2. メタコンパイル ＆ 形式検証コア (Proteus S式コア)"]
        CG["Direct Cogen (bin/proteus cogen)<br/>第2二村射影・Tower Collapse"]
        NP["Nanopass 最適化 + SAST +<br/>Synapse プレーン分離パス"]
        AX["Axiom 形式検証カーネル + 参照 VM<br/>(Equiv / Termination / CT / Oracle)"]
        DIAG["統一構造化診断 (S 式 + JSON/SARIF)<br/>counterexample & fix-hint"]
    end

    subgraph RuntimeAndExport ["3. 確定性実行ランタイム ＆ 外部輸出工場 (DSN-37 / 38 / 40)"]
        ELF["Zero-libc ELF64<br/>(x86-64 / AArch64)"]
        SYN["Synapse Data Plane<br/>(Bump Arena / Move / FBIP / Fuel)"]
        EXP["DSN-33-14 輸出工場<br/>(.c + .h / .so / Wasm32)"]
    end

    PEG --> CG
    STG --> CG
    CG --> NP
    OPT --> AX
    CG -->|"--verify-oracle"| AX
    NP --> AX
    AX -->|"検証失敗: 反例 S式フィードバック"| DIAG
    DIAG -.->|"自律パッチ修復閉ループ"| Authoring
    AX -->|"検証・封緘完了"| ELF
    NP -->|"--enable-synapse-planes"| SYN
    AX -->|"--target=c-lib / shared / wasm"| EXP
```

---

## 2. 柱 1: Direct Cogen × ステージ多相の実体化（DSN-33-22 ギャップ解消）

### 2.1 `proteus-cogen` のスタブ・Gauche 依存撤廃と実 AOT 合成

[DSN-33-22](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) で設計された Direct Cogen パイプラインを、実際の実行可能アーキテクチャとして完成させる（[Issue #1134](../issues/1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)）。

1. **スタブと `#!/usr/bin/env gosh` の完全撤廃**:
   - [cogen.scm](../../src/workbench/cogen.scm#L366-L458) の `synthesize-compiler-cli-source` および `run-cogen-cli` から、ハードコード出力と Gauche シバンを完全に削除する。
   - 出力成果物は、Proteus 自身の AOT パイプライン（`bin/proteus --target=elf` / `--target=c`）を通じてコンパイルされる **Zero-Gauche / Zero-libc スタンドアロン実行ファイル**（または自己完結 C99 / Scheme ソース）とする。
2. **真の 2 段階コンパイル（Cogen 生成コンパイラ）データフロー**:
   - **入力 1**: `.peg` 文法ファイル（[src/peg/compiler/](../../src/peg/compiler/) によりダイレクトスタイル Scheme パーサへコンパイルし、ゲスト AST 生成と `DualSourceSpan` 付与を担う）。
   - **入力 2**: ステージ多相評価器モジュール（`Now` 辞書では即時解釈、`Later` 辞書では `LIR` / Scheme 残余コード生成を行う単一正本）。
   - **生成物（コンパイラバイナリ `<dsl>c`）**: 入力されたゲストソースを読み込み、`(parse-guest src)` → `(stage-specialize ast later-dict)`（ディスパッチループおよび環境連想リスト探索をコンパイル時に蒸発＝Tower Collapse）→ `LIR` → `x86-64/AArch64 ELF` または C99 を出力する独立バイナリ。

### 2.2 `(proteus workbench)` 標準ライブラリの整理

従来の試作例 [cti_ql.scm](../../src/workbench/examples/cti_ql.scm)（約 16 KB）はボイラープレートが多く、人間・AI エージェントの双方にとって初期参入障壁が高い。これを `lib/proteus/workbench/` 配下の標準ライブラリ群として構造化する。

- `(proteus workbench stage)`: `Now` / `Later` ステージ辞書プリミティブ（`make-stage-dict`, `now-val`, `later-code`, `lift-const`, `stage-if`, `stage-let`）。
- `(proteus workbench frame)`: 静的レキシカルスロット平坦化（`frame-alloc-slot`, `frame-get`, `frame-set!`）およびスタブ排除された LIR 降格ヘルパ。
- `(proteus workbench)` 統合ファサード: `define-staged-evaluator`, `compile-peg-grammar`, `cogen-build` を提供し、20 行程度の PEG 文法と数十行の評価器記述だけで完結する API を確立する。

### 2.3 Dual Source Span の診断・S 式出力統合

[cogen.scm](../../src/workbench/cogen.scm#L112-L119) の `make-dual-source-span` を [diagnostic.scm](../../src/core/diagnostic.scm) へ接続する。ゲストプログラム実行時・コンパイル時エラー発生時に、**ゲスト言語ソースのファイル・行・列（主スパン）** と **評価器側の対応ルール位置（補足注記）** の双方を、人間向けカラー表示および `--diag-format=sexpr` の構造化出力に反映させる。

---

## 3. 柱 2: Axiom × AI スーパーオプティマイザ閉ループの製品化（DSN-33-46 拡張）

### 3.1 構造化 S 式診断プロトコル ＆ 終了コード規約

AI エージェントが自律的に言語仕様変更・バグ修正・最適化パッチ修復を行えるよう、全コンポーネント（フロントエンド、SAST、Cogen、Synapse アフィン検査、Axiom 証明検証器）の診断出力を統一する（[Issue #1137](../issues/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)）。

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

### 3.2 Cogen 導出コンパイラの自動差動オラクル（`--verify-oracle`）

「薄いインタプリタ（Single Source of Truth）」と「Direct Cogen が生成したネイティブバイナリ」の意味的一致をコンパイラ自身が自動保証する機能を追加する。

- `proteus cogen ... --verify-oracle [--fuzz-cases 100]`:
  1. [fuzzer.scm](../../src/peg/fuzzer.scm) により `.peg` 文法から合法・境界テストケース（N 件）を自動生成する。
  2. 生成テストケースを **(A) 参照インタプリタ（`Now` 辞書評価）** と **(B) 導出コンパイラで AOT ビルドしたネイティブバイナリ** の双方で実行し、戻り値・観測状態・境界エラー挙動を比較する。
  3. さらに LIR レベルでの変換が単純パス範囲内であれば [DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) / [DSN-33-46](DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md) の証明束 (`equiv-bundle`) を生成して出力成果物に紐づける。

### 3.3 `superopt-verify` 統合ワークフロー ＆ AI エージェント開発キット

1. **検証閉ループサブコマンド**:
   個別に散在していた `--verify-equiv` → `--audit-axioms --fresh` → `--apply-verified-patch` → `--benchmark-gate` を `proteus verify superopt`（または `proteus superopt-verify`）として単一コマンドでオーケストレーション可能にする。
2. **外部ユーザー／エージェント用ガイドの分離整備**:
   - リポジトリ内 [.agents/AGENTS.md](../../.agents/AGENTS.md) は「Proteus 処理系自体の開発コントリビュータ規約」として維持する。
   - これとは別に、**Proteus を使って外部ユーザーが AI エージェントに DSL や高速ライブラリを構築させるためのルート `CLAUDE.md` および `docs/AI_AGENT_GUIDE.md`** を新設し、構造化診断を使った自律修正ループ・`(proteus workbench)`・`(proteus net ...)`・`(proteus axiom proof)` の利用テンプレートを提供する。

---

## 4. 柱 3: Synapse 二層分離ランタイムの本流コンパイラ統合（DSN-37 / DSN-38 連携）

### 4.1 Synapse Nanopass 群の本流パイプライン統合

[DSN-37](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md) で構築された二層分離（R7RS Control Plane vs GC レス Affine Data Plane）は現在 [mk/test_runtime.mk](../../mk/test_runtime.mk#L227-L250) の単体テスト経路に閉じている。これをメインコンパイラ（`build/compiler.scm` ＆ [driver.scm](../../src/driver/driver.scm)）へ統合する（[Issue #1139](../issues/1139-integrate-synapse-dual-plane-passes-and-http-data-plane.md)）。

1. **フロントエンド境界構文とコンパイラフラグ**:
   - ユーザーコード側では `(define-data-plane (name arg ...) ...)` またはモジュール単位プラグマで Data Plane 領域を宣言可能とし、`--enable-synapse-planes` フラグ時に本流の Nanopass パイプラインへ [pass_split_planes.scm](../../lib/proteus/synapse/passes/pass_split_planes.scm) → [pass_check_affine.scm](../../lib/proteus/synapse/passes/pass_check_affine.scm) → [pass_fbip.scm](../../lib/proteus/synapse/passes/pass_fbip.scm) → [pass_inject_safepoints.scm](../../lib/proteus/synapse/passes/pass_inject_safepoints.scm) を組み込む（通常ビルド時は `make check_scheme_no_diff` 完全不変を維持）。
2. **コンパイル時アフィン所有権診断**:
   - Move 後変数の再参照や Data Plane から Control Plane への生ヒープ参照リークを検知した場合、実行時クラッシュではなく [diagnostic.scm](../../src/core/diagnostic.scm) 経由で構造化エラー（S 式 `fix-hint` 付き）を返して拒否する。

### 4.2 実証ターゲット 1: `(proteus net http)` Data Plane 化による STW-GC 0 ms 達成

[DSN-38](DSN-38-proteus_http_server_and_network_runtime_architecture.md) および Issue #1133・#1129 で抽出した [http.sld](../../lib/proteus/net/http.sld) / [http_impl.scm](../../lib/proteus/net/http_impl.scm) のリクエスト処理ホットパス（ゼロコピーヘッダ走査〜単一バッファ応答組み立て）を Synapse Data Plane として実行する経路を確立する。

- 接続またはリクエストスコープごとに [arena.scm](../../src/runtime/concurrency/arena.scm) の独立バンプアリーナを割り当て、完了時に O(1) でポインタをリセットする。
- これにより、`c = 1,000` 以上の高並行 HTTP/1.1 Keep-Alive 負荷下で **Cheney コピー GC の発生回数および STW 停止時間 0 ms**（[Issue #1129](../issues/closed/1000-1499/1129-add-tcp-nodelay-and-reduce-c1000-fiber-continuation-gc-overhead.md) 達成時点の 124 ms からの完全ゼロ化）を定量目標として実証する。

### 4.3 実証ターゲット 2: Zero-libc ELF × Synapse Data Plane 組み込み DSL

[DSN-33-31](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) の Zero-libc フリースタンディング ELF（11.4 KB 級基盤）と Cogen 導出 DSL・Synapse Data Plane を統合し、**「動的ヒープ GC ゼロ・固定バンプアリーナ上限・Fuel プリエンプション付き停止性保証」**で動作する組み込み／エッジ向けルールエンジンサンプルを構築する。

---

## 5. エコシステム・GTM・オンボーディング設計

### 5.1 優先ターゲット層と価値提供

OSS（`proteus-lang/proteus` / `proteus-lang.org`）の初期普及において、訴求対象を以下の 3 層に明確化する。

1. **第一ターゲット（中核）: 言語・DSL 開発者 ＆ AI エージェント基盤開発者**
   - 社内 DSL を構築する基盤チーム、あるいは AI エージェントに安全なサンドボックス DSL・専用コンパイラを生成させたい開発者（Direct Cogen + Axiom 検証 + 構造化 S 式診断 + `.so`/Wasm 輸出）。
2. **第二ターゲット: コンパイラ・形式検証分野の教育・研究層**
   - PEG 構文解析、Nanopass 最適化、Braun SSA、レジスタ割付、3 段階セルフホスト不動点、形式等価性証明までを外部ツール（LLVM/Z3/Lean）依存ゼロで一気通貫に学べる生きた教材基盤。
3. **第三ターゲット: 組み込み・省フットプリント・エッジ実行開発者**
   - Zero-libc の極小スタンドアロン ELF（11 KB 級）や GC 停止ゼロ・Fuel 制限付きサンドボックスバイナリを求める層。

### 5.2 「30分で検証付き小言語を作る」最短オンボーディング導線 ＆ 統一 CLI

1. **看板チュートリアル `examples/dsl/mini_rules/` の新設（[Issue #1135](../issues/1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)）**:
   - リポジトリ最上位の `examples/` 直下に `examples/dsl/mini_rules/` とガイド文書（`docs/guide_dsl_workbench.md`）を配置し、以下 4 ステップ（合計約 30 分、60 秒クイックデモ付き）でワークベンチの価値を体験可能にする:
     1. *Step 1 (5分)*: 約 20 行の PEG 文法（アクセス判定・レート制限ルール DSL）を定義する。
     2. *Step 2 (10分)*: 約 40 行のステージ多相評価器を書き、`proteus run` で即時解釈する。
     3. *Step 3 (5分)*: `proteus cogen ... --verify-oracle` で専用 AOT コンパイラを導出し、参照評価器との自動差動等価性検証を通す。
     4. *Step 4 (10分)*: ゲストルールを「Zero-libc スタンドアロン ELF」および「Python から呼べる `.so`（`DSN-33-14` 連携）」として出力し実行する。
2. **統一 `proteus` サブコマンド体系（UX 整理）**:
   - 従来の複数バイナリ（`proteus`, `proteus-cng`, `proteus-vm`, `proteus-cc`, `proteus-cogen`）の並列露出を見直し、玄関口として **`proteus <subcommand>`**（`run` / `build` / `cogen` / `verify` / `cc` / `export`）を提供する。
   - 既存の個別バイナリ名および既存 CLI フラグは互換性のために 100% 維持する（破壊的変更なし）。

### 5.3 ドキュメント／Web サイト刷新 ＆ 第三者再現可能検証マニフェスト

「何でも屋」に見える印象と主張と実測のズレを解消するため、以下を実施する（[Issue #1136](../issues/1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes.md)）。

1. **[README.md](../../README.md) ＆ [site/index.html](../../site/index.html) のリフレーム**:
   - タイトル／Hero コピーを **「Verified Meta-Compiler & Language Workbench（人間と AI エージェントのための検証付き言語ワークベンチ）」** に統一する。
   - Hero のパイプライン図を「PEG + Staged Evaluator → Direct Cogen → Nanopass + Axiom → Native ELF / Export Factory / Synapse」の 4 段構成へ差し替える。
   - 「R7RS-small 923/923 PASS」「Stage 2 == Stage 3」「Lua 5.4.7 + musl 完全静的ビルド＆全テスト合格」は **「Proven Foundation（客観的信頼性エビデンス）」** セクションへ整理統合する。
2. **第三者再現可能検証マニフェスト（`benchmarks/VERIFIED_MANIFEST.md`）の自動生成**:
   - バイナリ SHA-256（現行 [README.md](../../README.md#L66) に残存する古い `bin/proteus-boot` ハッシュ問題を解消）、バイナリサイズ（11.4 KB ELF 等）、R7RS テスト件数、ネットワーク・並行ベンチマーク数値は、再現スクリプト（`scripts/verify_public_claims.py` 等）を実行して **コミットハッシュ・実行コマンド・CPU/OS 環境・SHA-256 とセットで自動生成・照合** する仕組みを CI に組み込む。

---

## 6. 脅威モデル・品質ゲート・フェーズ別ロードマップ

### 6.1 セキュリティ脅威モデル（CWE 防御）

| 脅威・CWE | 攻撃面・発生箇所 | 緩和策・構造的防御 |
|---|---|---|
| **CWE-78 / CWE-22** (OS コマンド注入 / パストラバーサル) | `proteus cogen` の入力・出力パス指定、一時バイナリ生成 | [cogen.scm](../../src/workbench/cogen.scm#L22-L68) の文字種ホワイトリスト・`..` 拒否、`sys-fork` + `execve` 直接起動（シェル経由禁止）。 |
| **CWE-400** (無制御リソース消費 / 無限ループ) | AI 生成 DSL・ユーザー記述評価器・FFI 呼び出し | ステージ特殊化時の再帰深度上限、PEG メモ化サイズ上限、Synapse / Cogen 生成コードへの Fuel セーフポイント強制注入。 |
| **CWE-345** (データ真性性・偽証明) | Axiom 等価性証明・AI スーパーオプティマイザパッチ | 非信頼探索と LRAT/TCB 検証カーネル分離（`DSN-33-46`）、`--audit-axioms` / `--fresh` 再検証、空虚前提 SAT 検査。 |
| **CWE-416 / CWE-125** (メモリ解放後参照 / 境界外読取) | Synapse Data Plane・FFI/Wasm 輸出境界 | コンパイル時アフィン所有権チェック（`pass_check_affine.scm`）、スライス境界の静的・動的検査（`DSN-33-14` §5）。 |

### 6.2 フェーズ別ロードマップ ＆ 既存 Issue 優先度再配分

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

## 7. 全 16 大専門エージェント多角的設計レビュー総括（PM 主査）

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
