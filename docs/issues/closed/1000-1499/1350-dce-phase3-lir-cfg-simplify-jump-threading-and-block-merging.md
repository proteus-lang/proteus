---
ID: 1350
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] DCE Phase 3b: 汎用 LIR CFG 簡約パス（空ブロック・中継トランポリン除去、ジャンプスレッディング、単一先行ブロック統合） (ID: 1350)

## 1. 概要 / Summary
現行の出力では、実質的に直線コードである `fn___scheme_entry`（例：`(+ 1 1)`）であっても、以下の理由により中身が空または単一ジャンプだけの中継基本ブロック・中継ラムダが多数残存する。
- [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) の `bin_imm_done_*` や [128b_hot_cold_split.scm](../../../../src/lir/128b_hot_cold_split.scm) の `.L_hot_exit_*` が、スローパス消滅後や通常合流後に「単一先行・空ブロック」として残る。
- [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)（`scheme-flatten-body`, `scheme-split-mid-cond-blocks`, `scheme-emit-cfg-function!`）が `%label` 境界ごとに `letrec` の継続サンクを生成し、さらに**非ループの単一ブロック関数であっても常に `(letrec ((bb___scm_cont_0 (lambda () ...))) (bb___scm_cont_0))` でラップする**（`%sh-single-block-simple?` を持つ [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm) と非対称）。

本 Issue では、**全 5 バックエンド（Scheme / C / x86-64 / AArch64 / Wasm32）に共通して効く LIR CFG 簡約パス**を Pass 135（[135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)）に実装するとともに、[180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm) / [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm) の単一ブロック `letrec` ラッパー省略を導入し、冗長な中継ブロック・空ラベル・無駄なジャンプを根絶する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)
  - [128b_hot_cold_split.scm](../../../../src/lir/128b_hot_cold_split.scm)
  - [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)
  - [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm)
- 連携 Issue:
  - [Issue #1349 (到達不能スローパス除去)](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)
  - [Issue #1354 (Pass 135 不動点反復 DCE)](../../1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md)
  - [Issue #1355 (全 5 バックエンド出力 DCE 効果ラチェット検証)](../../1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security, Threat Model & Constraints
- **CWE-400（ジャンプスレッディングでの無限ループ）**:
  - `L1: (%jump L2); L2: (%jump L1)` のような空の無限ループに対して非停止にならないよう、解決時に訪問済み集合（cycle guard）とホップ上限（`<= 16`）を適用。
- **Fail-Closed ピン留めラベル保護**:
  - `%blockaddr`、`%indirect-br`、`%push-handler`、`%capture-cc`、`%code-ref`、`%str-ref`、`%call-closure`/`%direct-call` スピルマップ、`stackmaps`、`data` の `(reloc ...)`、`weak-fns`/`extra-roots`/`aliases`、非空 SSA パラメータまたはネスト本体を持つ `%block` ヘッダ、非空 SSA エッジ引数付き分岐ターゲットを厳格に保護。
- **非 DCE 経路の不変性（`check_scheme_no_diff` = `0 diff`）**:
  - [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm) 内および [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm) / [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm) の `(backend-dce-output?)` ガード内に限定し、既定ビルドの出力を変更しない。
- **Proteus 自己ホスティング制約**:
  - 固定アリティ定義、2 引数 `+`/`*`、レキシカル `set!` 不使用、ファーストクラス `car`/`cdr` 不使用、LVN 安全な関数型ループ、ゼロ Gauche 依存（`make lint_sexpr` / `make verify_zero_gauche`）。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)（ピン留めラベル収集＋Phase A1b CFG 簡約 4 サブパス B1–B4＋有界 4 ラウンド反復）
- [x] [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)（`%scheme-single-block-simple?` ＋ `scheme-emit-cfg-function!` 単一非ループブロックの `letrec` ラッパー省略）
- [x] [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm)（`%sh-single-block-simple?` の `(backend-dce-output?)` 時空本体・直線コード整合）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_backend_dce_cfg_simplify` ターゲット登録）
- [x] [test_backend_dce_cfg_simplify.sh](../../../../tests/backend/test_backend_dce_cfg_simplify.sh)（新規：78 アサーション）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1350-dce-phase3-lir-cfg-simplify`

1. **ピン留めラベル収集 `%lir-dce-collect-global-pinned-labels` / `%lir-dce-collect-fn-pinned-labels!`（[135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)）**:
   - `raw-smaps`、`raw-data`（`(reloc ...)`）、`weak-fns` / `extra-roots` / `aliases`、および関数本体内の `%blockaddr`・`%indirect-br`・`%push-handler`・`%capture-cc`・`%code-ref`・`%str-ref`・非空 `(params...)`/ネスト `%block`・非空 SSA エッジ引数付き分岐ターゲットをシンボルマップへ収集。
2. **CFG 簡約 4 サブパス `%lir-dce-simplify-cfg-body`（有界 `<= 4` ラウンド）**:
   - **B1 ジャンプスレッディング（`%lir-dce-thread-jumps`）**: 空または単一のローカル・引数なし `(%jump L2)` / `(%direct-jump L2)` トランポリンを訪問済み集合・ホップ上限 `<= 16` で解決（外部末尾呼出しは絶対にスレッディングしない）。直後に `%lir-dce-prune-body` を呼んで迂回済み死ブロックを除去。
   - **B2 フォールスルージャンプ除去（`%lir-dce-elim-fallthrough-jumps`）**: 直後ブロック先頭のフラットラベルへ一致する無条件／条件ジャンプ（引数なし）を削除。
   - **B3 単一先行ブロック統合（`%lir-dce-merge-single-pred`）**: Pass 3a 隣接フォールスルー融合＋Pass 3b 非隣接単一先行（無条件ターミネータ終端限定）インライン置換。
   - **B4 未参照ラベル除去（`%lir-dce-drop-unused-labels`）**: 非ピン留め・未参照のフラット `(%label L)` / `(%block L ())` を除去。
3. **`lir-dce-program` への統合**:
   - Phase A1 `%lir-dce-prune-body` の直後に `%lir-dce-simplify-cfg-fn-decl` を呼び出す。
4. **Scheme Tier 1 / Scheme High 単一ブロック直接出力**:
   - [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm): `(backend-dce-output?)` かつ単一非ループ・非分岐・非ハンドラブロック時に `letrec` を省略して直接出力。
   - [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm): `(backend-dce-output?)` 時の空本体・直線コード認識を整合。
5. **テストと Makefile 登録**:
   - [test_backend_dce_cfg_simplify.sh](../../../../tests/backend/test_backend_dce_cfg_simplify.sh) を作成し、[test_compiler.mk](../../../../mk/test_compiler.mk) に `test_backend_dce_cfg_simplify` を追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `(+ 1 1)` および `(- 10 3)` の `--dce-output` 出力において、`bb___scm_cont_*` / `bb__x2e_bin_imm_done_*` / `bb__x2e_L_hot_exit_*` 等の空の中継ブロック・中継ラムダおよび `(letrec` ラッパーが 0 個になること（CLI および Playground スリム `#!dce=1`）
- [x] `%switch`・computed-goto（`%blockaddr`/`%indirect-br`）・例外ハンドラ（`%push-handler`）・`%raw-call/cc`（`%capture-cc`）・スタックマップラベル・SSA パラメータ付き `%block`・空無限ループ・外部末尾呼出しを含む複雑な CFG でも誤統合・非停止が発生しないこと
- [x] 全 5 バックエンド（Scheme / C / x86-64 / AArch64 / Wasm32）でブロック数・ラベル数削減と実行結果 100% 一致が確認できること
- [x] `make test_backend_dce_cfg_simplify`、`make test_backend_dce_phase3_slowpath`、`make test_backend_dce_phase1`、`make test_backend_dce_phase2`、`make test_backend_5way_diff`、`make check_scheme_no_diff`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること

---

## 7. 完了報告 / 実測結果
- **3-Stage セルフホスト不動点 (`./bootstrap.sh`)**: `stage2-modular == stage3-modular` ビット完全一致
  - SHA-256: `9d37de141bf96c3e96dc268ce7a2f78a88ebff4cc463477df0c62aa32cd229be`（全 14 モジュール・`proteus_kernel_stdlib.{s,o}`・ELF 一致）
  - Stage 0a Self-SAST (`0 violation(s)`) / Stage 0b Proof Contracts / Stage 0c Self-DAST (83/83) PASS
  - `bin/proteus-boot`: `14,125,232 B`
- **テスト・品質ゲート結果**:
  - `make test_backend_dce_cfg_simplify`: **`PASS=78 FAIL=0`**（CLI・スリム `#!dce=1`、5 バックエンド削減＆パリティ、C99 `%switch`/computed-goto、Scheme `guard`/`raise`・`%raw-call/cc`、直接 `lir-dce-program` ユニット 7/7、Fail-Closed `%inline-asm`）
  - `make test_backend_dce_phase3_slowpath`: **`PASS=172 FAIL=0`**
  - `make test_backend_dce_phase1`: **`PASS=62 FAIL=0`**
  - `make test_backend_dce_phase2`: **`59 passed, 0 failed`**
  - `make test_backend_5way_diff`: **`27/27`** + 負例自己テスト **`5/5`** PASS
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: **`0 diff lines across 2 Scheme suites (baseline=dea22e5)`**）
  - `make test_verify_regression`: **`73 passed, 0 failed`**
  - `bash .githooks/pre-commit`: PASS（`lint_sexpr` 750 ファイル、`verify_zero_gauche`、`verify_wasm_stubs_parity` 29/39/7/11、`verify_module_headers` 17/17、`verify_r7rs_traceability` 202 `.sld` + 86 `.scm`、`verify_public_claims`、`verify_md_links` 135 ファイル 0 エラー、`verify_pages_site`）
- **実測サイズ・ブロック／ラベル削減効果**:
  - **Playground スリムパイプライン (`build/proteus-codegen-preview.wasm`, `(+ 1 1)` `#!dce=0` → `#!dce=1`)**:
    - `scheme`: `13,870 → 3,102 B` (**-77.6%**, `bb___scm_cont_` / `bin_imm_done` / `L_hot_exit` / `(letrec` 全 0)
    - `scheme-high`: `5,734 → 2,166 B` (**-62.2%**, 同全 0)
    - `c`: `45,299 → 15,699 B` (**-65.3%**, 同全 0)
    - `x86-64`: `126,912 → 29,202 B` (**-77.0%**, 同全 0)
    - `aarch64`: `17,553 → 1,889 B` (**-89.2%**, 同全 0)
  - **`fib(10)` ブロック・ラベル数削減（`--no-dce-output` → `--dce-output`）**:
    - Scheme `bb_`: `22 → 20` / C ラベル: `11 → 10` / x86-64 ローカルラベル: `496 → 136` / AArch64 ローカルラベル: `21 → 12`（全 5 バックエンド `55` 一致）
  - **`range_neg_bit` ブロック・ラベル数削減（`--no-dce-output` → `--dce-output`）**:
    - Scheme `bb_`: `11 → 5` / C ラベル: `5 → 2` / x86-64 ローカルラベル: `490 → 128` / AArch64 ローカルラベル: `15 → 4`（全 5 バックエンド `47` 一致）
- **補足（本 Issue 範囲外）**:
  - Scheme `guard`/`raise` の `--target=c` 単独実行は既存の `--no-dce-output` 経路でも `*** ERROR: unhandled exception: 40` となるため、本テストでは `L_handler_catch__` ピン留めラベル保持と `--dce-output == --no-dce-output` の不変性を検証（`scheme`/`x86-64`/`aarch64` は `42` 一致）。
  - `build/proteus-codegen-preview.wasm` は `8,199,480 B`（`site/playground-assets/proteus-codegen-preview.wasm` は未変更）。
