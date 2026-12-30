---
ID: 1353
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] DCE Phase 3e: ランタイムヘルパーの分岐特化・インライン化（scm-cc? 使用条件コード限定展開・pf 除去 ＆ 戻り値型マスクによる scm-decode-value / scm-print-value / scm-u8 削減） (ID: 1353)

## 1. 概要 / Summary
現行の `--dce-output` は「ランタイム関数単位」の Tree-Shaking を実現しているが、生き残ったランタイムヘルパー内部に大量の**未使用分岐と連鎖依存ヘルパー**が残存している。

1. **`scm-cc?` の肥大分岐と `pf`（NaN パリティ）分岐**:
   - [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)（L349–366）の `scm-cc?` は、`uses-fp? = #f` かつ `'jne` 等 1〜2 種しか使われていない場合でも、FP 専用の `pf != 0` 分岐および全 12 条件コードの `case` 節を丸ごと出力する。[180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm)（L774–789）も全 12 節を固定出力する。
2. **`scm-decode-value` / `scm-print-value` の未使用型タグ分岐**:
   - [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)・[180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)・[180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm) は `full` と `scalar-only?`（5 スカラ分岐）の 2 択しか持たないため、`(+ 1 1)` や `fib(10)` のように静的に fixnum しか返さない場合でも `#f` / `#t` / `'()` / 文字（`(modulo u 256) 14`）の分岐が残り、文字分岐のためだけに **`scm-u8`** が生存し続ける。

本 Issue では、ランタイムヘルパー内部の**使用条件コード特化・インライン展開・post-DCE LIR からの戻り値型タグマスク推定**を導入し、生成コードの最小化と可読性を一段引き上げる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)
  - [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)
  - [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm)
  - [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)
  - [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)
  - [test_backend_dce_helper_spec.sh](../../../../tests/backend/test_backend_dce_helper_spec.sh)
- 連携 Issue:
  - [Issue #1352 (未使用 fregs / flags 除去)](./1352-dce-phase3-unused-fregs-flags-and-live-register-compaction.md)
  - [Issue #1355 (全 5 バックエンド出力 DCE 効果ラチェット検証)](../../1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security, Threat Model & Constraints
- **CWE-704（誤った戻り値タグ特化によるデコード破損）**:
  - 戻り値型マスクは `TAG_FIXNUM=1`、`TAG_BOOL=2`、`TAG_NULL=4`、`TAG_CHAR=8`、`TAG_HEAP=16`、`TAG_UNKNOWN=31` の保守的ビットマスクとする。`%load` / `%global-ref` / `%alloc` / `%call-indirect` / `%call-closure` / 外部 `%direct-call` / 未知命令 / 異種タグ合流のいずれかに到達した場合は必ず `TAG_UNKNOWN` へフォールバックし、全タグ分岐を保持する（Fail-Closed）。
  - `scm-proteus-display` / `scm-proteus-write` 参照時は任意値デコードのため `scm-decode-value` を絶対に狭めない。
- **IEEE-754 NaN 比較意味論の保持**:
  - モジュール内に `%fcmp` が存在する（`uses-fp? = #t`）場合、`pf != 0` の unordered 分岐および `flags` スロット 2 を保持する。
- **CLI・Playground 両経路の一貫性**:
  - post-DCE LIR 上で直接推定することで CLI と Playground のスリムパイプラインの両方で同一効果を得る。
- **非 DCE 経路の不変性（`check_scheme_no_diff` = `0 diff`）＆ 自己ホスティング制約**:
  - すべての特化は `(backend-dce-output?)` 有効時のみ適用。2 引数 `+`/`*`、レキシカル `set!` 不使用、ファーストクラス `car`/`cdr` 不使用、ゼロ Gauche 依存。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)（`*scheme-dce-inline-cc?*`、`scheme-cc-normalize-sym` / `scheme-cc-inline-expr` / `scheme-emit-cc-test-expr` / `scheme-sh-emit-cc-test-expr`、`scheme-collect-cc-usage`、`scheme-make-specialized-cc-forms`、`scheme-make-specialized-decode-forms`）
- [x] [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)（全 6 箇所の `scm-cc?` 出力を `scheme-emit-cc-test-expr` 化）
- [x] [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm)（全 6 箇所を `scheme-sh-emit-cc-test-expr` 化、`emit-scheme-high-opts` に `%scheme-override-forms` 経由で特化反映）
- [x] [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)（`emit-scheme-lib` に CC 特化・インライン化反映）
- [x] [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)（`scheme-infer-entry-ret-mask` ＆ ステートレスブロックフラット化・格子ボトム `0` 伝播・フォールスルー保持、`emit-scheme` 統合）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_backend_dce_helper_spec` ターゲット登録）
- [x] [test_backend_dce_helper_spec.sh](../../../../tests/backend/test_backend_dce_helper_spec.sh)（新規）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1353-dce-phase3-runtime-helper-specialization`

1. **`scm-cc?` 特化・インライン展開**:
   - `(backend-dce-output?)` かつ `(not need-pf?)` 時に `scm-make-flags` を `(make-vector 2 0)`、`scm-set-cmp!` をスロット 0・1 のみへ縮小。
   - `cc-count` が `1..6` かつ `(not need-pf?)` 時は全呼出サイトを直接インライン展開して `scm-cc?` 定義自体を Tree-Shaking で消滅。閾値超過または `need-pf? = #t` 時は使用条件コード節のみを持つ特化 `scm-cc?` を生成（`need-pf? = #t` 時のみ `pf` チェック保持）。
2. **post-DCE LIR 戻り値タグマスク推定 `scheme-infer-entry-ret-mask`**:
   - ステートレスにブロックをフラット化し、アドレス取得関数を `31` で保守初期化した上で `<= 4` ラウンドの関数間／ブロック間不動点解析を実施。
   - フォールスルー時（`args = '()`）のレジスタ保持、格子ボトム `0` と未知 `31` の厳密分離、および `__proteus_slow_*`（非戻り）のデッド経路扱いを実装。
3. **特化版 `scm-decode-value` / `scm-print-value` 生成器 `scheme-make-specialized-decode-forms`**:
   - 単一タグ（`1` / `2` / `4` / `8`）は最小 1 行実装、複数スカラ部分集合は有効タグ節のみ、`TAG_HEAP` / `TAG_UNKNOWN` または `scm-proteus-display`/`scm-proteus-write` 参照時は完全版を保持。
4. **テストと Makefile 登録**:
   - [test_backend_dce_helper_spec.sh](../../../../tests/backend/test_backend_dce_helper_spec.sh) を作成し、[test_compiler.mk](../../../../mk/test_compiler.mk) に `test_backend_dce_helper_spec` を登録。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 整数のみ使用・単一条件コードのみのプログラムで `scm-cc?` の未使用条件コード節および `pf` チェック・`flags` スロット 2 が消滅すること
- [x] fixnum 返却確定プログラム（`(+ 1 1)`, `fib(10)` 等）で `scm-decode-value` / `scm-print-value` から `#f`/`#t`/`'()`/文字分岐および **`scm-u8`** が完全に消滅すること
- [x] 真偽値のみ／文字のみ／動的複数型（`pick` / `pick2` / `display`+fixnum）／IEEE-754 NaN `fcmp` 比較を含むプログラムで誤特化が 0 件であること
- [x] `make test_backend_dce_helper_spec`、`make test_backend_dce_phase1`、`make test_playground_site_e2e`、`test_proteus_codegen_preview_wasm_e2e`、`make check_scheme_no_diff`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること

---

## 7. 完了報告 / 実測結果
- **3-Stage ブートストラップ**: `./bootstrap.sh` `stage2-modular == stage3-modular`、SHA-256 **`2f17ee7862daa5d088fab3cdb957d20f8206b72da982e6fd222d79dcae25a169`**（`bin/proteus-boot` `14,228,872 B`、Stage 0a Self-SAST 0 violations / Stage 0b Proof Contracts PASS / Stage 0c Self-DAST 83/83）。
- **実測サイズ削減**:
  - CLI `(+ 1 1)` / `scheme`: **`13,014 → 1,492 B`**（**-88.5%**、`#1352` の `2,089 B` からさらに **-597 B**、`scm-u8`/`integer->char`/`#f`/`#t`/`()`/`scm-cc?`/`flags`/`fregs` 全除去）
  - CLI `(- 10 3)` / `scheme`: **`13,015 → 1,493 B`**（**-88.5%**）
  - Playground スリム `(+ 1 1)` / `scheme`: **`13,870 → 1,899 B`**（**-86.3%**、`#1352` の `2,522 B` からさらに **-623 B**、2-slot `flags`）
  - Playground スリム `(+ 1 1)` / `scheme-high`: **`5,734 → 1,588 B`**（**-72.3%**、`#1352` の `2,166 B` からさらに **-578 B**）
  - Playground スリム `(- 10 3)` / `scheme`: **`13,181 → 1,720 B`**（**-87.0%**）
  - Playground スリム `(* 3 4)` / `scheme`: **`13,959 → 4,589 B`**（**-67.1%**）
  - `min_add` ランタイムヘッダ: **`12,319 → 1,126 B`**（**-90.9%**、`#1352` の `1,723 B` からさらに削減）
  - `fib_io` ランタイムヘッダ: **`12,318 → 7,745 B`**（**-37.1%**、全体 `22,715 → 15,132 B` / -33.4%）
  - `fib(10)` / `scheme`: **`10,824 B`**（2-slot `flags`、ゼロ `pf`、ゼロ `scm-u8`、ゼロ `integer->char`、`proteus-vm`/`gosh` = `55`）
  - `fib(10)` / `scheme-high`: **`9,607 B`**（ゼロ `scm-u8`、ゼロ `integer->char`、`proteus-vm`/`gosh` = `55`）
  - `max2` / `scheme` & `scheme-high`: `scm-cc?` 完全インライン展開＆定義除去、`scm-u8` 除去（`7`）
- **検証ゲート結果（全 PASS）**:
  - `make test_backend_dce_helper_spec`: **87/87 PASS**（fixnum/bool/char/null/multi/heap/`display`/IEEE-754 NaN `fcmp` exit=4/非 DCE バイト完全一致）
  - `make test_backend_dce_abi_state_trim`: **103/103 PASS**
  - `make test_backend_dce_memory_free`: **83/83 PASS**
  - `make test_backend_dce_phase1`: **62/62 PASS**
  - `make test_backend_dce_phase2`: **59/59 PASS**
  - `make test_backend_dce_phase3_slowpath`: **172/172 PASS**
  - `make test_backend_dce_cfg_simplify`: **78/78 PASS**
  - `make test_scheme_backend_s1`: **PASS**（17/17 + 42/42 + 21/21）
  - `make test_scheme_backend_s15`: **43/43 PASS**
  - `make test_playground_site_e2e`: **PASS**
  - `test_proteus_codegen_preview_wasm_e2e.sh site/playground-assets/proteus-codegen-preview.wasm`: **PASS**（+ `build/proteus-codegen-preview.wasm` Groups 2–4 全 5 ターゲット＋cogen＋決定論 PASS）
  - `make test_backend_5way_diff`: **27/27 + self-test 5/5 PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff lines**）
  - `make test_verify_regression`: **73/73 PASS**
  - `bash .githooks/pre-commit`: **PASS**（`lint_sexpr` 750 files、`verify_zero_gauche`、`verify_wasm_stubs_parity`、`verify_module_headers` 17/17、`verify_r7rs_traceability`、`verify_public_claims`、`verify_md_links` 132 files / 0 errors、`verify_pages_site`）
- **既知のスコープ外メモ**:
  - `build/proteus-codegen-preview.wasm` は `8,367,080 B`（既存 `7.5 MiB` バジェット超過、`site/playground-assets/` は未変更）。
