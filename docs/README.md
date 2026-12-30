# Proteus 開発者・アーキテクチャ技術ガイド

本ディレクトリは、**Proteus (Underlying LISP)** ネイティブ AOT コンパイラの実装者およびコントリビューター向けの詳細技術リファレンスである。

システム全体における位置付け、高位設計思想、Tagged Pointer、ABI 規約については、正典仕様書である [DSN-33 (Proteus 全体アーキテクチャ設計書)](designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)、DCE・出力ツリーシェイキングについては [DSN-33-15 (DCE・出力ツリーシェイキング ＆ ランタイム特化設計書)](designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)、言語ワークベンチ＆Direct Cogen 仕様については [DSN-33-22 (言語ワークベンチ ＆ Direct Cogen 設計書)](designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)、外部エコシステム輸出・Polyglot 双方向連携については [DSN-33-14 (外部 ABI 輸出工場 ＆ Polyglot 双方向連携設計書)](designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)、Self-SAST/DAST・ハードニング C99 については [DSN-33-45 (内蔵 Self-SAST / IR DAST 設計書)](designs/DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md)、Axiom 形式検証については [DSN-33-46 (Axiom 形式検証カーネル・宣言的証明 DSL ＆ 翻訳検証設計書)](designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)、分散モジュール管理については [DSN-39 (Proteus 分散モジュール管理 ＆ サプライチェーン基盤設計書)](designs/DSN-39-proteus_module_manager_and_supply_chain_architecture.md)、外部 OSS 実証ケーススタディについては `docs/case_studies/`（[CS-01 Lua](case_studies/CS-01-lua_547_and_musl_self_hosting.md) / [CS-02 Gauche](case_studies/CS-02-gauche_0915_and_boehm_gc.md) / [CS-03 CPython](case_studies/CS-03-cpython_312_c11_compilation.md)）を、上位の要求・機能一覧については [REQ-01 (システム要求事項定義書)](requirements/REQ-01-system_requirements.md)・[REQ-02 (主要機能一覧)](requirements/REQ-02-feature_list.md) を、全ドキュメント一覧・番号体系・分掌規範については [MNG-01 (文書管理・ドキュメント台帳)](processes/MNG-01-document_ledger.md) を参照すること。

---

## 体系目次 (Documentation Catalog)

Proteus のドキュメント群は、役割プレフィックス命名規約（`spec_` 仕様書、`guide_` 手順書、`ref_` 規格リファレンス）に基づいて体系化されています。

```text
docs/
├── processes/      # 文書管理・ガバナンス台帳 (MNG-01)
├── requirements/   # システム要求事項・機能一覧 (REQ-01, REQ-02)
├── designs/        # 高位アーキテクチャ設計仕様書 SSOT (DSN-33* 14本, DSN-37, DSN-38, DSN-39)
├── case_studies/   # 外部 OSS コンパイル・移植実証記録 (CS-01..03)
├── spec_*.md       # アーキテクチャ・中間言語・ランタイム仕様書
├── guide_*.md      # ビルド・テスト・セルフホスト検証手順書
└── ref_*.md        # Scheme 標準規格 (R7RS) 準拠状況・性能リファレンス
```

### 1. 設計・アーキテクチャ仕様書 (`spec_*.md`)

1. **[パイプライン・Nanopass 詳細仕様書](spec_pipeline.md)** (`spec_pipeline.md`)
   - 3層物理分離（Frontend / LIR / Backend）パイプラインデータフロー
   - Pass 010〜160 の入出力 S 式形式と不変条件（Invariants）
   - 最適化パス（CP0, LVN, ANF, Annotator, RTyper, Contification, TBAA/Escape）
2. **[Nanopass Framework 言語仕様書 (自動生成)](spec_nanopass.md)** (`spec_nanopass.md`)
   - 中間言語定義（`L_src`, `L_core` 等）の終端・非終端構文規則
   - 言語継承・構文遷移図（Mermaid Derivation Graph）
   - `scripts/generate_nanopass_docs.scm` による完全自動生成仕様
3. **[低レベル IR (LIR) 正典仕様書](spec_lir.md)** (`spec_lir.md`)
   - 機械抽象 3 番地 LIR の S 式正典構文（`%lir-program`）
   - 制御フロー、レジスタ/スタック転送、算術論理演算、ヒープアロケーション
   - Canonical LIR 境界契約と多層バリデータ（`lir_verifier.scm`）
4. **[ファーストクラス継続 (`call/cc`) & dynamic-wind 技術仕様書](spec_continuations_and_unwind.md)** (`spec_continuations_and_unwind.md`)
   - R7RS Section 6.10 準拠の完全なファーストクラス継続
   - スタックセグメントコピー（Stack-Segment Copying）方式と 8MB クランプガード
   - LCA (Lowest Common Ancestor) 探索による unwind/rewind アルゴリズム
   - 多値連携・協調型コルーチン（Coroutine Generator）
5. **[ガベージコレクション & メモリモデル仕様書](spec_gc_and_memory.md)** (`spec_gc_and_memory.md`)
   - 64-bit Tagged Pointer メモリモデル（Fixnum `00`, Heap `01`, Symbol `10`, 即値 `0x2F`〜`0x6F`）
   - Cheney 2-Space コピー GC アーキテクチャと完全ゼロアロケーション走査
   - GC Safepoint、スタックマップ生成（Pass 131）、およびエスケープ解析（Pass 120）
6. **[バックエンド & コード生成仕様書](spec_backend.md)** (`spec_backend.md`)
   - マルチターゲット（x86-64 Linux, AArch64 Linux, Portable C99）コード生成
   - Calling Convention（引数・戻り値・Callee-saved レジスタ）
   - 末尾呼出最適化（TCO: Tail-Call Optimization）と直接ジャンプ変換
   - ベアメタル・システムコール直発行（`%syscall`）と libc 依存ゼロ設計
7. **[構造化診断プロトコル仕様書 (Protocol v1.0)](spec_diagnostic_protocol.md)** (`spec_diagnostic_protocol.md`)
   - 統一 S 式診断 `(diagnostic ...)` の必須 7 フィールド・標準拡張フィールド・`schema-version "1.0"`
   - 型付き `fix-hint` パッチ語彙・再現可能 `counterexample` 形式・終了コード規約（`0..4`）
   - 段階的カバレッジ拡張ロードマップ（Phase 1〜4）

### 2. 開発・検証・ビルド手順書 (`guide_*.md` / クイックリファレンス)

1. **[言語ワークベンチ・DSL 構築ガイド (`guide_dsl_workbench.md`)](guide_dsl_workbench.md)** (`guide_dsl_workbench.md`)
   - 「30分で検証付き小言語を作る」`examples/dsl/mini_rules/` 最短チュートリアル＆60秒デモ
   - 統一 `proteus <run|build|cogen|verify|cc|export>` サブコマンド体系と後方互換ルール
   - `Now`/`Later` ステージ分離・Tower Collapse・セキュリティ防御（CWE-78/22/20/400）
2. **[AI エージェント開発ガイド (`AI_AGENT_GUIDE.md`)](AI_AGENT_GUIDE.md)** (`AI_AGENT_GUIDE.md`)
   - 統一 S 式診断プロトコル（`phase` / `counterexample` / `fix-hint`）と終了コード規約（`0..4`）
   - `proteus cogen --verify-oracle` および `proteus verify superopt` 自律修復閉ループ手順
3. **[AI・開発者クイックリファレンス](dev_cheatsheet.md)** (`dev_cheatsheet.md`)
   - `RUN_SCHEME` 実行コマンド・`MODULAR_MODULES` ビルド依存・`musl`/Lua 環境変数
   - C99 最適化ゲーティング・セルフホスト制約チェックリスト
   - `check_scheme_no_diff` / `test_fast` / `--dump-after` / `--fn` / `--disable-pass` 診断ゲート一覧
3. **[クロスプラットフォーム・コンパイル＆ビルド手順書 (macOS / Linux / BSD)](guide_portable_build.md)** (`guide_portable_build.md`)
   - Portable C バックエンド (`backend/160_backend_c.scm`) の利用方法
   - macOS (Apple Silicon / Intel Mac) および Linux/BSD でのビルド・実行手順
   - `(!target c)` ディレクティブによる C99 生成と Clang/GCC ネイティブバイナリ作成
4. **[テストおよび検証ガイド](guide_testing.md)** (`guide_testing.md`)
   - パス別単体テスト（`tests/compiler/test_passes.scm`, `tests/passes/`）
   - インクリメンタル E2E テスト（Phase 1〜7 / `tests/runners/test.sh`）
   - 3 段階ブートストラップ不動点検証（`diff stage2.s stage3.s == 0` / `bootstrap.sh`）
   - ファーストクラス継続 & dynamic-wind テスト（`tests/r7rs/test_call_cc.scm`）
   - Mytkowicz バイアス排除 差分テスト（`tools/differential_test_proteus.scm`）
   - 階層化 LIR 単体テスト（`tests/runners/test_lir.sh` & `tests/runners/test_backend.sh`）
5. **[3-Stage Bootstrap & 不動点自動検証プロトコル仕様書](guide_bootstrap.md)** (`guide_bootstrap.md`)
   - META II および不動点理論に基づくコンパイラ自己ホスト性（Self-Hosting）の数学的証明
   - Stage 0（シード）→ Stage 1 → Stage 2 → Stage 3 パイプライン
   - `make bootstrap_verify` ワンコマンド自動検証と bit-for-bit 完全一致判定

### 3. 言語規格・リファレンス (`ref_*.md`)

1. **[R7RS 仕様準拠状況リファレンス (R7RS-small / R7RS-large)](ref_r7rs_compliance.md)** (`ref_r7rs_compliance.md`)
   - R7RS-small (Section 4〜6 / 全16標準ライブラリ) の完全対応・部分対応・未対応機能一覧
   - R7RS-large (Red Edition, Tangerine Edition, 主要SRFI) の対応状況
   - AOT コンパイラとしての設計トレードオフと未実装機能ロードマップ
2. **[ベンチマーク・性能実測リファレンス (Lua 5.4.7 `lua_gcc` vs `lua_proteus` & Scheme AOT)](ref_benchmarks.md)** (`ref_benchmarks.md`)
   - 無改変 Lua 5.4.7 全 33 TU ビルドにおける `lua_gcc` (GCC `-O2`) vs `lua_proteus` (Proteus `-O2`) のバイナリサイズ・命令数・`all.lua` / `big.lua`・VM マイクロベンチマーク比較と最適化推移 (#925〜#936)
   - Scheme ネイティブ AOT / Portable C / Pure C / Chez Scheme / Gauche の正典実行性能ベースライン要約

---

## クイックリファレンス

### ディレクトリ構成
```text
proteus/
├── Makefile                 # ルート Makefile（mk/*.mk を統合）
├── mk/                      # 役割別分割 Makefile 群 (sources, build, bootstrap, test_*, bench)
├── bootstrap.sh             # 3-Stage セルフホスト不動点検証スクリプト
├── build/compiler.scm       # $(PASSES) を結合して自動生成されるコンパイラ本体
├── lib/                     # Scheme 標準ライブラリ (.sld / core/*.scm)
│   ├── core/                # continuation.scm, values.scm, exception.scm, gc.scm, posix.scm 等
│   ├── scheme/              # R7RS 標準ライブラリ群 (.sld)
│   ├── srfi/                # SRFI ライブラリ群 (.sld)
│   └── proteus/
│       ├── axiom/           # Proof DSL ライブラリ (diff_logic.scm, tactics.scm, proof.sld)
│       └── synapse/         # Synapse 並列ランタイム・パス群
├── src/
│   ├── core/                # コンパイラ基盤 (helpers, primitives, nanopass, pass_manager, verifier, sast, verify/)
│   ├── driver/              # コンパイルドライバ・CLI・entries/ (entry_core, compiler_entry, stdlib_entry, c_driver_entry)
│   ├── frontends/
│   │   ├── scheme/          # Scheme Frontend メタコンパイラ層 (Pass 010〜120)
│   │   └── c99/             # C99 Frontend 層 (Lexer/CPP/Parser/Sema/Lowering)
│   ├── lir/                 # LIR / Middle-End 中間表現層 (Pass 123〜133)
│   ├── backends/            # コード生成層 (common/, x86_64/, aarch64/, c/)
│   ├── vm/                  # バイトコード VM ＆ LIR リファレンス VM (lir_interpreter.scm)
│   ├── jit/                 # メタトレーシング JIT・部分評価
│   ├── runtime/             # C99 高速ランタイム ＆ Synapse 並行性ランタイム
│   ├── axiom/               ; 内蔵形式検証カーネル (equiv/, proof_verifier.scm)
│   ├── workbench/           # Direct Cogen・言語ワークベンチ
│   └── peg/                 # PEG パーサジェネレータ ＆ grammars/
├── tests/                   # ドメイン別テストスイート (c99/, r7rs/, srfi/, lir/, backend/, passes/, concurrency/, jit/, runners/ 等)
└── docs/                    # 本技術リファレンス
```

### 主要コマンド
```bash
# 高速回帰スイート & 10秒 Scheme ゼロ差分ゲート
make -j4 test_fast
make check_scheme_no_diff

# 全テスト (並列実行)
make -j4 test

# 階層化テスト (Frontend LIR 単体テスト + Backend 単体テスト)
make test_lir
make test_backend

# 3段階モジュラー不動点検証
make -j4 bootstrap_verify_modular

# 仕様書 (Nanopass / LIR 意味論表) の自動再生成
make docs_nanopass
make generate_spec_lir
```
