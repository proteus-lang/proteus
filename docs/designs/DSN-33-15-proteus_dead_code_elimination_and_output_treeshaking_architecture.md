# [DSN-33-15] デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書

- **文書番号**: `DSN-33-15` *（[DSN-33-13](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) §5.7 の出力 DCE 仕様を独立正本として分離・体系化）*
- **上位文書**: [[DSN-33] Proteus 全体アーキテクチャ設計書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連正本設計書**:
  - [[DSN-33-11] 多言語フロントエンド設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [[DSN-33-12] 階層型最適化パイプライン設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [[DSN-33-13] 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-41] 継続的性能評価・ベンチマーク ＆ サイズ／RSS 回帰監視基盤設計書](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
  - [[DSN-33-42] LIR 実行可能意味論・参照 VM（`<lir-vm>`）＆ 翻訳検証（TV）設計書](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [[DSN-33-45] コンパイラ内蔵 Self-SAST / IR DAST・多層差分オラクル ＆ ハードニング C99 設計書](DSN-33-45-proteus_embedded_self_sast_dast_and_hardened_c99_architecture.md)
  - [[DSN-33-46] Axiom 形式検証カーネル・宣言的証明 DSL ＆ 翻訳検証（equiv / Superopt）設計書](DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
- **対象サブシステム**:
  - [src/core/stdlib_shaker.scm](../../src/core/stdlib_shaker.scm)
  - [src/lir/132c6_mir_adce.scm](../../src/lir/132c6_mir_adce.scm), [src/lir/133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm), [src/lir/135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
  - [src/backends/common/backend_driver.scm](../../src/backends/common/backend_driver.scm), [src/backends/common/data_and_stubs.scm](../../src/backends/common/data_and_stubs.scm)
  - [src/backends/x86_64/140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm), [src/backends/aarch64/150c_aarch64_runtime_stubs.scm](../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm)
  - [src/backends/c/160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm), [src/backends/c/160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
  - [src/backends/wasm/170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
  - [src/backends/scheme/180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm), [src/backends/scheme/180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm), [src/backends/scheme/180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)
  - [tests/backend/test_backend_dce_ratchet.sh](../../tests/backend/test_backend_dce_ratchet.sh)
- **文書ステータス**: `APPROVED / ACTIVE (Phase 1–3 Implemented: #1308, #1309, #1349–#1355; Next-Gen Unified Composite Architecture Defined)`

---

## 目次

- [1. 設計理念と 5 層 DCE 全体マップ](#1-設計理念と-5-層-dce-全体マップ)
- [2. Pass 135 有界不動点 LIR DCE アーキテクチャ（Phase 1 / Phase 3）](#2-pass-135-有界不動点-lir-dce-アーキテクチャphase-1--phase-3)
- [3. マルチバックエンド ランタイム・ツリーシェイキング ＆ 出力特化（Phase 1–3）](#3-マルチバックエンド-ランタイムツリーシェイキング--出力特化phase-13)
- [4. 不変条件・Fail-Closed セキュリティ境界（CWE 防御）](#4-不変条件fail-closed-セキュリティ境界cwe-防御)
- [5. マルチバックエンド出力サイズ・BB 数・禁止シンボル ラチェット（`#1355`）](#5-マルチバックエンド出力サイズbb-数禁止シンボル-ラチェット1355)
- [6. 次世代 DCE 統合アーキテクチャ（メタデータ SSOT × 3 層複合設計）](#6-次世代-dce-統合アーキテクチャメタデータ-ssot--3-層複合設計)
- [7. DCE 関連 Issue トレーサビリティマトリクス](#7-dce-関連-issue-トレーサビリティマトリクス)

---

## 1. 設計理念と 5 層 DCE 全体マップ

Proteus のデッドコード除去（DCE: Dead Code Elimination）および出力ツリーシェイキング基盤は、**「実行意味を 1 ビットも変えず、Fail-Closed な保守性の下で、全 5 バックエンド（Scheme / Portable C / x86-64 / AArch64 / Wasm32）の出力サイズ・基本ブロック数・ランタイムフットプリントを極小化する」** ことを目的とする。

### 1.1 コンパイルパイプライン上の 5 層 DCE 構成

```mermaid
flowchart LR
    L1["Layer 1: Frontend<br/>stdlib_shaker.scm<br/>(標準ライブラリ BFS 剪定)"] --> L2["Layer 2: MIR SSA<br/>132c6_mir_adce.scm<br/>(後方 Mark-and-Sweep ADCE)"]
    L2 --> L3["Layer 3: LIR 局所窓<br/>133a_lir_window_dse.scm<br/>(ブロック内死ストア除去)"]
    L3 --> L4["Layer 4: Pass 135 出力 LIR DCE<br/>135_lir_dce.scm (--dce-output)<br/>(A0→A1→A1b→A1c→A2 有界不動点)"]
    L4 --> L5["Layer 5: Backend 特化<br/>backend_driver / 140e / 150c<br/>160a / 170 / 180a・b<br/>(Tree-Shake & ランタイム特化)"]
    L5 --> Ratchet["#1355 ラチェットゲート<br/>test_backend_dce_ratchet.sh"]
```

| 層 | 実装ファイル | アルゴリズム・役割 | 適用条件 | 関連正本 |
| :---: | :--- | :--- | :--- | :---: |
| **1** | [stdlib_shaker.scm](../../src/core/stdlib_shaker.scm) | 組み込み標準ライブラリ定義の BFS 到達性ツリーシェイキング | Scheme フロントエンド通常時 | [DSN-33-11](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) |
| **2** | [132c6_mir_adce.scm](../../src/lir/132c6_mir_adce.scm) | MIR SSA 上の後方 Mark-and-Sweep 型 Aggressive DCE | 通常最適化パイプライン | [DSN-33-12](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) |
| **3** | [133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm) | 同一基本ブロック内のレジスタ上書き死ストア除去 | C99 ゲート保護下 | [DSN-33-12](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) |
| **4** | [135_lir_dce.scm](../../src/lir/135_lir_dce.scm) | **Pass 135 出力 LIR DCE**：定数/範囲スローパス除去・CFG 簡約・死命令/死ストア除去・大域到達性 BFS（有界不動点 `max=8`） | `--dce-output`（または Playground `#!dce=1`） | **本書** |
| **5** | [backend_driver.scm](../../src/backends/common/backend_driver.scm), `140e`/`150c`/`160a`/`170`/`180a`・`b` | ランタイムヘルパ依存閉包・ゼロヒープ初期化・未使用 `fregs`/`flags` 省略・`scm-cc?`/戻り値タグ特化 | `--dce-output` 連動 | **本書** |

### 1.2 隣接正本との SSOT 責務境界

| 正本番号 | 単一責務（SSOT） |
| :---: | :--- |
| **[DSN-33-12](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)** | 4 層パス構造・DAG 融合・汎用最適化基盤（Phase O1〜O5：`132c6` / `133a` を含む通常最適化） |
| **[DSN-33-13](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)** | 型付き機械語 LIR 命令セット、ABI、5 ターゲット＋GPU 命令選択・コード生成本体 |
| **`DSN-33-15`（本書）** | **5 層 DCE 全体マップ、Pass 135（`--dce-output`）有界不動点、5 バックエンド出力 Tree-Shaking ＆ ランタイム特化、次世代 3 層複合 DCE 設計** |
| **[DSN-33-41](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)** | 継続的ベンチマーク運用・CI 統計回帰・サイズ/RSS ラチェットガバナンス |
| **[DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)** | `define-lir-op` 実行可能意味論・参照 VM（`<lir-vm>`）・パス単体翻訳検証（TV） |

---

## 2. Pass 135 有界不動点 LIR DCE アーキテクチャ（Phase 1 / Phase 3）

Pass 135（[135_lir_dce.scm](../../src/lir/135_lir_dce.scm)）は、`--dce-output` 指定時のみ起動するオプトイン出力最適化パスであり、未指定時は通常コンパイル出力（および `check_scheme_no_diff` / `stage2 == stage3`）へ一切影響しない。

### 2.1 有界不動点ループ（`A0 → A1 → A1b → A1c → A2`, `#1354`）

```mermaid
flowchart TB
    In["%lir-program 入力"] --> Guard{"Fail-Closed ガード<br/>top-asm / %inline-asm あり?"}
    Guard -->|"Yes"| Pass["無変更で返却"]
    Guard -->|"No"| A0["Phase A0: 定数・区間・タグマスク伝播<br/>(#1349 到達不能スローパス分岐畳み込み)"]
    A0 --> A1["Phase A1: 関数内未到達 BB 除去<br/>(生存スローパス宛先は保持)"]
    A1 --> A1b["Phase A1b: 汎用 LIR CFG 簡約<br/>(#1350 B1〜B4 簡約)"]
    A1b --> A1c["Phase A1c: 関数内死ストア・死純粋命令除去<br/>(#1354 後ろ向き liveness + オーバーフロー降格)"]
    A1c --> A2["Phase A2: 大域 BFS 到達性剪定<br/>(#1308 関数/data/strings/stackmaps)"]
    A2 --> Conv{"変化あり ＆<br/>反復数 < 8 ?"}
    Conv -->|"Yes"| A0
    Conv -->|"No"| Out["縮約済み %lir-program"]
```

- **定数上限 `*lir-dce-max-fixpoint-iters* = 8`**: 変更検知フラグが `#f` になった時点で早期終了し、最悪でも 8 周以内で確実に停止する（CWE-400 防御）。
- **自己ホスト制約準拠**: 固定アリティ定義、二項 `+`/`*`、レキシカル `set!` ゼロ、LVN 安全な不変 BFS キュー、外部ハッシュ／`(scheme bitwise)` 依存ゼロ。

### 2.2 各フェーズの詳細仕様

| フェーズ | Issue | 変換内容 | 安全性ガード |
| :---: | :---: | :--- | :--- |
| **A0** | [#1349](../issues/closed/1000-1499/1349-dce-phase3-const-range-slowpath-pruning-in-lir.md) | 4 値格子（ホスト fixnum 安全区間 `±2^59`・乗算 `±2^29`）・タグマスク伝播により、`bin_imm_slow` や `__proteus_slow_proteus_fn_num_*` 等の到達不能オーバーフロー／型チェック分岐を無条件 `%jmp` へ畳み込む。 | CWE-190 Fail-Closed（境界オーバーフロー時の bignum 昇格経路を保持）、GPR エイリアス／サブ幅無効化、非 `preserve-all?` 非巡回関数間要約伝播。 |
| **A1** | [#1308](../issues/closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md) | エントリブロックから制御フロー到達不能な基本ブロックを剪定する。 | 到達中の全オーバーフロー／型チェック分岐ターゲットを保持。 |
| **A1b** | [#1350](../issues/closed/1000-1499/1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md) | B1 ジャンプスレッディング、B2 フォールスルー除去、B3 単一先行ブロック統合、B4 未参照ラベル除去（`<=16` ホップ cycle guard・`<=4` ラウンド）。 | `raw-smaps` / `raw-data` / `%blockaddr` / `%indirect-br` / `%push-handler` / `%capture-cc` / 非空 SSA `%block` をピン留め保護。 |
| **A1c** | [#1354](../issues/closed/1000-1499/1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md) | エスケープ解析付き死局所スタックストア除去、後ろ向きレジスタ＋`%flags` ライブネスに基づく死純粋命令除去、オーバーフロー不要命令の通常演算への降格。 | エスケープ可能性のあるアドレス・副作用あり命令・ライブフラグ定義は保守的保持。 |
| **A2** | [#1308](../issues/closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md) | ルート集合（エントリ・エクスポート・`%code-ref`・`aliases`・`weak-fns`/`weak-data`）起点の O(V+E) ワークリスト BFS で、未到達関数・静的 `(data ...)`（`(reloc lbl offset)` 辺含む）・文字列・スタックマップを除去。 | `preserve-all-fns?`（分割コンパイル／共有ライブラリ輸出）指定時は全定義を保持。 |

---

## 3. マルチバックエンド ランタイム・ツリーシェイキング ＆ 出力特化（Phase 1–3）

Pass 135 後の縮約済み `%lir-program` に対し、共通ドライバ（[backend_driver.scm](../../src/backends/common/backend_driver.scm)）および各バックエンド固有のエミッタがランタイム単位のツリーシェイキングと特化を実行する。

### 3.1 共通プログラム解析ファクト（`#1308`, `#1309`, `#1351`–`#1353`）

- **オペコード・ヘルパ需要収集（`#1308`, `#1309`）**: 残存 LIR プログラムが実際に使用する命令・ランタイムスタブから推移的依存閉包を算出し、未参照ヘルパを出力しない。
- **メモリ／ヒープ／グローバル非使用判定（`#1351`）**: `uses-mem?` / `uses-heap?` / `uses-sp?` / `uses-tls?` を Fail-Closed で判定し、メモリ非使用時の線形メモリ・ヒープ初期化・Write-Only グローバル変数（`gb_*`）を丸ごと省略する。
- **未使用 ABI 状態引数・レジスタ圧縮（`#1352`）**: `%scheme-analyze-abi-state` 等で浮動小数レジスタ（`fregs`）・フラグ（`flags`）・ライブ GPR の実使用集合を求め、未使用状態引数・スロットを除去してレジスタファイルを圧縮する。
- **ヘルパ分岐特化・戻り値タグマスク推論（`#1353`）**: 使用条件コードに限定した `scm-cc?` 展開（非 FP 時は `pf` 除去・2 スロット `flags`）、および post-DCE LIR 上の戻り値タグマスク推定（`scheme-infer-entry-ret-mask`）に基づく `scm-decode-value` / `scm-print-value` / `scm-u8` の分岐削減。

### 3.2 バックエンド別適用マトリクス

| バックエンド | 主要モジュール | 適用されるツリーシェイキング / 特化 |
| :--- | :--- | :--- |
| **R7RS Scheme** (`scheme`, `scheme-high`, `scheme-lib`) | [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm), [180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm), [180c_scheme_high.scm](../../src/backends/scheme/180c_scheme_high.scm), [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm), [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm) | ヘルパ依存グラフ BFS 剪定、`*scm-mem*` / `scm-init-memory!` / `*scm-tls-base*` / `*scm-hp*` 省略、`fregs`/`flags`/ライブ GPR 圧縮、`scm-cc?` 限定展開・小関数インライン化、単一非ループブロックの `letrec` 省略、戻り値タグ特化 `decode`/`print`。 |
| **Portable C** (`c`) | [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm), [160_backend_c.scm](../../src/backends/c/160_backend_c.scm) | ランタイムヘッダ節ごとの条件出力、GPR 16 / FPR 16 / `cmp_s1`・`cmp_s2`・`cmp_f1`・`cmp_f2`・`cmp_pf` 個別非ルート化、`stack_mem` 省略・ゼロヒープ `main()`/`proteus_main()`・空 `proteus_init_hexp_tables` 省略。 |
| **x86-64 ELF64** (`x86_64`) | [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm) | 到達 LIR オペコード・ヘルパ依存に基づく `__proteus_slow_*` 等のランタイムスタブ選択出力（Phase 2 `#1309`）。 |
| **AArch64 ELF64** (`aarch64`) | [150c_aarch64_runtime_stubs.scm](../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm) | 未参照ランタイムスタブ剪定・未使用データセクション抑制（Phase 2 `#1309`）。 |
| **Wasm32** (`wasm`) | [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm) | ゼロヒープ時の GC コレクタ関数省略・`initial-pages` 縮小（`32 → 5` ページ、`#1351`）。 |

---

## 4. 不変条件・Fail-Closed セキュリティ境界（CWE 防御）

1. **Scheme 無差分・セルフホスト不動点不変条件**:
   - `--dce-output` 未指定経路は `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）を絶対不変条件として維持する。
2. **Fail-Closed 保守性契約（CWE-704 / CWE-758 防御）**:
   - `top-asm` または `%inline-asm` が含まれるプログラムは Pass 135 全体を無変更でバイパスする。
   - `preserve-all-fns?`（共有ライブラリ輸出・分割コンパイル）・`qsort`/`bsearch`/`setjmp`/`%capture-cc`・`display`/`write`・IEEE-754 NaN `fcmp`・外部 ABI シンボルが存在する箇所は保守的に保持する。
3. **停止性・リソース上限保証（CWE-400 防御）**:
   - 不動点反復上限（`*lir-dce-max-fixpoint-iters* = 8`）、CFG 簡約ホップ上限（`<= 16`）およびラウンド上限（`<= 4`）、 visited 集合付き BFS により、任意入力に対して確実に停止する。
4. **副作用・破壊契約の厳守**:
   - [DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) の `define-lir-op` が規定するライトバリア暗黙破壊・トラップ・メモリ副作用に違反する削除を禁止する。

---

## 5. マルチバックエンド出力サイズ・BB 数・禁止シンボル ラチェット（`#1355`）

`make test_backend_dce_ratchet`（[test_backend_dce_ratchet.sh](../../tests/backend/test_backend_dce_ratchet.sh)）は、決定論的な構造メトリクスのみを用いて将来のリグレッションを CI 常設で阻止する（[DSN-33-41](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md) と連携）。

- **代表 5 題材**: `min_add`（`(+ 1 1)`）、`fib10`、`c99_hello`、`discount_rules`、`c99_lib_subset`。
- **監視対象**: 全バックエンド（`scheme`, `scheme-high`, `scheme-lib`, `c`, `x86_64`, `aarch64`, `wasm`）＋ Playground プレビュー Wasm（`#!dce=1`）。
- **検証項目**: バイトサイズ上限、基本ブロック数・中継ラムダ数上限、禁止シンボル不在（例：`min_add` の `*scm-mem*` / `scm-make-fregs` / `scm-cc?` / `scm-u8` / `bin_imm_slow` / `bb___scm_cont_` / `proteus_gc_collect` / `reg_f0` / `cmp_pf` 不在）、必須 export 存在、実行意味一致（13/13）、および `--self-test` 負例検証（5/5 Fail-Closed 検出）。

### Phase 3 完了時点の実測ベースライン（`#1355`、`--no-dce-output` → `--dce-output`）

| 題材 | `scheme` | `scheme-high` | `c` | `x86_64` | `aarch64` | `wasm` |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`min_add`** | `13,014→1,492 B` (`-88.5%`, `bb=0`) | `4,071→1,463 B` (`-64.1%`, `bb=0`) | `44,684→5,727 B` (`-87.2%`, `bb=0`) | `129,721→29,123 B` (`-77.5%`) | `19,603→1,814 B` (`-90.7%`, `bb=0`) | `3,294→1,875 B` (`-43.1%`, pages `32→5`) |
| **`fib10`** | `18,754→10,824 B` (`-42.3%`, `bb=19`) | `11,825→9,607 B` (`-18.8%`, `bb=19`) | `48,489→14,886 B` (`-69.3%`, `bb=10`) | `132,779→36,761 B` (`-72.3%`) | `23,593→7,647 B` (`-67.6%`, `bb=4`) | `4,025→2,593 B` (`-35.6%`, pages `32→5`) |
| **`c99_hello`** | `51,189→17,075 B` (`-66.6%`) | `51,280→17,166 B` (`-66.5%`) | `43,055→6,673 B` (`-84.5%`) | `1,425→1,144 B` (`-19.7%`) | — | — |
| **`discount_rules`** | `29,509→24,261 B` (`-17.8%`) | `29,603→24,355 B` (`-17.7%`) | `56,673→23,704 B` (`-58.2%`) | `108,178→106,932 B` (`-1.2%`) | `27,647→26,267 B` (`-5.0%`) | `5,710→5,627 B` (`-1.5%`) |
| **Playground Wasm (`#!dce=1`)** | `13,870→1,543 B` (`-88.9%`) | `5,734→1,485 B` (`-74.1%`) | `45,299→5,798 B` (`-87.2%`) | `126,912→29,140 B` (`-77.0%`) | `17,553→1,829 B` (`-89.6%`) | — |

---

## 6. 次世代 DCE 統合アーキテクチャ（メタデータ SSOT × 3 層複合設計）

### 6.1 現行実装の構造的課題

現行の 5 層 DCE は大幅な削減を達成している一方、命令ごとの「副作用の有無」「読み書きレジスタ」「メモリ／FP／フラグ利用」などの判定テーブルが手書き手続きとして `132c6_mir_adce.scm`・`133a_lir_window_dse.scm`・`135_lir_dce.scm`・`backend_driver.scm`・各バックエンドへ分散重複している。結果として、新 LIR 命令追加時の判定漏れリスクと、複数パス間での解析再計算コストが残っている。

### 6.2 SSOT 基盤：`define-lir-op` メタデータ拡張 × 3 層複合モデル

単一の手法だけで DCE 全体（到達性・値範囲・CFG 簡約・バックエンド特化）を無理に記述せず、**[lir_semantics.scm](../../src/lir/lir_semantics.scm) の `define-lir-op`（[DSN-33-42](DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)）を単一正本（SSOT）とした 3 層複合アーキテクチャ** へ段階移行する。

```mermaid
flowchart TB
    SSOT["SSOT: define-lir-op メタデータ (lir_semantics.scm)<br/>:reads / :writes / :side-effect (pure|read-mem|write-mem|trap|call|barrier)<br/>:abi-resources (mem|fregs|flags|heap|io|cc)"]
    SSOT --> M1["Layer 1: メタデータ駆動 Mark-and-Sweep<br/>(単一ジェネリック到達性・死命令・ランタイム依存閉包)"]
    SSOT --> M2["Layer 2: 抽象解釈 → 統一 ProgramFacts<br/>(区間/タグマスク・メモリ/ヒープ・fregs/flags/scm-cc?)"]
    SSOT --> M3["Layer 3: 宣言的パターン書換えルール<br/>(CFG 簡約・局所 DSE・スローパス剪定)"]
    M2 -->|"共有消費 (再走査ゼロ)"| M1
    M2 -->|"共有消費 (再走査ゼロ)"| BE["全 5 バックエンド出力エミッタ"]
    M3 -.->|"soundness 網羅検証"| TV["peephole_exhaustive_verifier (DSN-33-42)<br/>Axiom equiv (DSN-33-46)"]
```

| 層 | 採用手法 | 統合対象（現行） | 主な利点 |
| :---: | :--- | :--- | :--- |
| **Layer 1** | **メタデータ駆動 Mark-and-Sweep** | `132c6` MIR ADCE・Pass 135 A1c 死命令除去・A2 大域 BFS・ランタイム依存閉包 | 命令追加時に `define-lir-op` 1 箇所更新で全 DCE 層へ自動反映。 |
| **Layer 2** | **抽象解釈 → 統一 `ProgramFacts`** | Pass 135 A0（区間/タグ）・`#1351`（メモリ/ヒープ）・`#1352`（`fregs`/`flags`）・`#1353`（`scm-cc?`/戻り値マスク） | 1 回の単調データフロー解析結果を Pass 135 と全 5 バックエンドが不変レコードとして共有消費。 |
| **Layer 3** | **宣言的書換えルール表** | `133a` 窓 DSE・Pass 135 A1b CFG 簡約・定数分岐畳み込み | ルール追加・レビューが容易になり、`peephole_exhaustive_verifier.scm` / Axiom による健全性検証に直結。 |

### 6.3 段階的移行ロードマップ（Phase D1〜D3）

| Phase | Issue | 内容 | 完了条件（Exit Criteria） |
| :---: | :---: | :--- | :--- |
| **D1** | [#1402](../issues/closed/1000-1499/1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep.md) | `src/lir/lir_op_meta.scm`（軽量 SSOT）＆ `lir_semantics.scm` 15 スロット継承、Pass 135 / `132c` / `132c6` / `backend_driver` / `170` / `180` の重複判定を SSOT 照会＆ジェネリック Mark-and-Sweep へ置換 | **完了**（`test_backend_dce_ratchet` 維持・`check_scheme_no_diff` 0 diff・`stage2 == stage3`） |
| **D2** | [#1403](../issues/closed/1000-1499/1403-dce-d2-unified-program-facts-and-declarative-runtime-dep-graph.md) | 不変レコード `ProgramFacts` 抽出器を導入し、`#1349`–`#1353` の個別スキャンを 1 パス共有化＆各バックエンドのランタイム依存グラフをデータ駆動化 | **完了**（`bin/proteus-boot` `-7,976 B`・`test_backend_dce_ratchet` 維持・`check_scheme_no_diff` 0 diff・`stage2 == stage3`） |
| **D3** | [#1404](../issues/closed/1000-1499/1404-dce-d3-declarative-cfg-dse-rewrite-rules-and-soundness-verification.md) | Pass 135 A0/A1b/A1c / `133a` の局所・CFG 変換規則を宣言的ルール表へ抽出し、`DSN-33-42` / `DSN-33-46` 健全性検証へ接続 | **完了**（20/20 ルールバイジェクション・不健全反例 0 件・`test_backend_dce_ratchet` 100% PASS・`check_scheme_no_diff` 0 diff・`stage2 == stage3`） |

---

## 7. DCE 関連 Issue トレーサビリティマトリクス

| Issue ID | 概要 | 対応章節 | ステータス |
| :---: | :--- | :---: | :---: |
| **#1308** | [出力 DCE Phase 1: 共通 LIR BFS 到達性 ＆ R7RS Scheme ランタイム Tree-Shaking](../issues/closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md) | §2, §3 | Closed |
| **#1309** | [出力 DCE Phase 2: Portable C・x86-64・AArch64 ランタイムスタブ Tree-Shaking](../issues/closed/1000-1499/1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md) | §3 | Closed |
| **#1349** | [DCE Phase 3a: LIR 定数・範囲伝播による到達不能スローパス除去](../issues/closed/1000-1499/1349-dce-phase3-const-range-slowpath-pruning-in-lir.md) | §2.2 (A0) | Closed |
| **#1350** | [DCE Phase 3b: 汎用 LIR CFG 簡約（ジャンプスレッディング・ブロック統合）](../issues/closed/1000-1499/1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md) | §2.2 (A1b) | Closed |
| **#1351** | [DCE Phase 3c: メモリ非使用プログラムのゼロヒープ初期化・Write-Only グローバル除去](../issues/closed/1000-1499/1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md) | §3.1, §3.2 | Closed |
| **#1352** | [DCE Phase 3d: 未使用 `fregs`/`flags` 除去 ＆ ライブレジスタ圧縮](../issues/closed/1000-1499/1352-dce-phase3-unused-fregs-flags-and-live-register-compaction.md) | §3.1, §3.2 | Closed |
| **#1353** | [DCE Phase 3e: ランタイムヘルパー分岐特化（`scm-cc?` / `pf` 除去 / 戻り値タグマスク）](../issues/closed/1000-1499/1353-dce-phase3-runtime-helper-specialization-scm-cc-and-return-type-decode.md) | §3.1, §3.2 | Closed |
| **#1354** | [DCE Phase 3f: Pass 135 有界不動点反復 DCE ＆ 死命令・死ストア除去](../issues/closed/1000-1499/1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md) | §2.1, §2.2 (A1c) | Closed |
| **#1355** | [DCE Phase 3g: 全 5 バックエンド出力サイズ・BB 数・禁止シンボル ラチェットゲート](../issues/closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md) | §5 | Closed |
| **#1401** | [DCE 専任設計書（`DSN-33-15`）および Self-SAST / IR DAST 専任設計書（`DSN-33-45`）の SSOT 分離](../issues/closed/1000-1499/1401-split-dsn-33-15-dce-and-dsn-33-45-sast-dast.md) | 全体 | Closed |
| **#1402** | [DCE Phase D1: `define-lir-op` メタデータ SSOT 拡張（`lir_op_meta.scm`）＆ ジェネリック Mark-and-Sweep 統一](../issues/closed/1000-1499/1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep.md) | §6.2, §6.3 | Closed |
| **#1403** | [DCE Phase D2: 抽象解釈による統一 `ProgramFacts` ＆ ランタイム依存グラフデータ駆動化](../issues/closed/1000-1499/1403-dce-d2-unified-program-facts-and-declarative-runtime-dep-graph.md) | §6.2, §6.3 | Closed |
| **#1404** | [DCE Phase D3: CFG 簡約・局所 DSE・スローパス剪定の宣言的ルール化 ＆ 健全性検証接続](../issues/closed/1000-1499/1404-dce-d3-declarative-cfg-dse-rewrite-rules-and-soundness-verification.md) | §6.2, §6.3 | Closed |
