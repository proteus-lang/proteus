---
ID: 1352
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] DCE Phase 3d: 未使用 ABI 状態引数・レジスタスロット除去（fregs / flags 自動省略 ＆ ライブレジスタ圧縮） (ID: 1352)

## 1. 概要 / Summary
現行の Scheme バックエンド（[180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm) / [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm) / [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)）では、浮動小数点命令や比較命令を一切含まないプログラムであっても、すべての関数定義・直接呼出し・間接呼出し（`*scm-fn-table*`）・クロージャ呼出し・`%dispatch-consumer`・エントリポイントに対して固定で `(regs fregs flags)` の 3 引数を引き回し、実行時に `(scm-make-fregs)`（[180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) L376 の 32 要素ベクタ）・`(scm-make-flags)`（3 要素ベクタ）・16 スロット `regs` を毎回確保している。

また C バックエンド（[160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) L525–560）でも、16 個の GPR（`reg_ret`..`reg_sp`）および `cmp_s1`/`cmp_s2` がルート `#t` ユニットに束ねられ、`reg_f0`..`reg_f15` も単一の 16 変数ユニットに束ねられているため、未使用レジスタ・未使用フラグ変数を個別に Tree-Shaking できていない。

本 Issue では、モジュール全体の ABI 状態使用状況（`need-fregs?`, `need-flags?`, ライブ GPR スロット集合）に基づき、未使用の状態引数・ベクタ割付・レジスタスロット／C 変数宣言を自動省略する最適化を `--dce-output` に導入する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)
  - [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)
  - [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)
  - [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)
  - [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)
  - [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)
  - [test_backend_dce_abi_state_trim.sh](../../../../tests/backend/test_backend_dce_abi_state_trim.sh)
- 連携 Issue:
  - [Issue #1351 (メモリ非使用時の線形メモリ・ヒープ初期化省略)](./1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md)
  - [Issue #1353 (ランタイムヘルパーの分岐特化・インライン化)](../../1353-dce-phase3-runtime-helper-specialization-scm-cc-and-return-type-decode.md)
  - [Issue #1355 (全 5 バックエンド出力 DCE 効果ラチェット検証)](../../1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security, Threat Model & Constraints
- **CWE-686 / CWE-704（呼出し規約アリティ不一致・スロット誤参照）**:
  - モジュール全体で統一シグネチャ不変条件を厳守する。すべての関数定義・直接呼出し・間接呼出し（`*scm-fn-table*`）・クロージャ呼出し・エントリポイントが同一の `(scheme-fn-sig-params)` を使用する。
  - `qsort` / `bsearch` / `setjmp` / `longjmp` / `%capture-cc` または `scheme-lib` の浮動小数点ファサードが存在する場合は Fail-Closed に `(regs fregs flags)` を全保持する。
- **ライブレジスタ圧縮の Fail-Closed ガード**:
  - 固定スロット番号を前提とするランタイムシム（`%c-call` / `%call-foreign` / ランタイム `%direct-call`、`%alloc`、`%alloc-stack`、`%c-alloca`、`%push`/`%pop`、2 引数 `%idiv`/`%udiv`/`%urem`、`%syscall`、`%push-handler`、`%capture-cc`、`%dispatch-consumer`、`%call-closure`、`scheme-lib` ファサード／バッファヘルパー、2 引数以上の `%block` パラメータ）が参照されている場合は GPR 再マップを無効化し、正規スロット `0..15` を維持する。再マップ有効時も戻り値スロット `0` → `0` は常に固定する。
- **例外安全性と非 DCE 不変性**:
  - 新規状態ボックスは `emit-scheme` / `emit-scheme-lib` 内で `guard` により必ず復元する。`--dce-output` OFF 時の `make check_scheme_no_diff` は `0 diff`。
- **Proteus 自己ホスティング制約**:
  - 固定アリティ定義、2 引数 `+`/`*`、レキシカル `set!` 不使用、ファーストクラス `car`/`cdr` 不使用、ゼロ Gauche 依存。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)（状態ボックス・`(scheme-fn-sig-params)`・`(scheme-map-gpr-slot)` ヘルパー）
- [x] [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)（`scheme-reg-loc` 再マップ・全呼出サイト／関数定義の統一シグネチャ化・SP/env 調整の安全ガード）
- [x] [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)（`%scheme-analyze-abi-state`・エントリ・`setjmp`/`longjmp` スタブ・特化 `scm-make-regs`）
- [x] [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)（ファサード／生ラッパーの統一シグネチャ化）
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)（GPR 16 本・FPR 16 本・`cmp_s1`/`cmp_s2`/`cmp_f1`/`cmp_f2`/`cmp_pf` の個別ユニット分割）
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)（個別ユニット分割後の連携確認、変更不要）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_backend_dce_abi_state_trim` ターゲット登録）
- [x] [test_backend_dce_abi_state_trim.sh](../../../../tests/backend/test_backend_dce_abi_state_trim.sh)（新規）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1352-dce-phase3-unused-fregs-flags-trim`

1. **状態ボックスとシグネチャヘルパー追加（[180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)）**:
   - `*scheme-dce-need-fregs*`（既定 `#t`）、`*scheme-dce-need-flags*`（既定 `#t`）、`*scheme-dce-reg-remap*`（既定 `#f`）、`*scheme-dce-reg-count*`（既定 `16`）を追加。
   - `(scheme-fn-sig-params)` と `(scheme-map-gpr-slot)` を実装。
2. **モジュール全体 ABI 状態解析 `%scheme-analyze-abi-state`（[180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)）**:
   - `(backend-dce-output?)` 有効時に post-DCE LIR を走査し、`need-fregs?` / `need-flags?` / `reg-remap` / `reg-count` を算出。
   - `__proteus_slow_*`（Scheme バックエンド上では `(scm-unimpl-slow! ...)` のみで `regs` 非参照）と 1 パラメータ以下 `%block`（並列コピーサイクル不可能）は圧縮を許可し、`fib(10)` でも `16 → 6` スロットへ圧縮。
3. **Scheme エミッタ群の統一シグネチャ・圧縮反映**:
   - [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm): `scheme-reg-loc` で `*scheme-dce-reg-remap*` を適用。全関数定義・呼出サイトを `(scheme-fn-sig-params)` に統一し、非存在時の `regs 7`/`regs 10` 更新を安全省略。
   - [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm): `%scheme-emit-entry-opts!` で未使用束縛を削除、`scm-make-regs` を実スロット数に特化。`__proteus_setjmp` / `__proteus_longjmp` スタブも統一シグネチャ化。
   - [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm): `%slib-emit-c-facade-fn!` / `%slib-emit-raw-fn-wrapper!` を統一シグネチャ化。
4. **C バックエンドの個別レジスタ／フラグユニット分割（[160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)）**:
   - モノリシックな GPR・FPR・`cmp_*` ユニットをそれぞれ変数単位の非ルート `#f` ユニットへ分割（非 DCE 経路の出力順・バイト完全一致を維持）。
5. **テストと Makefile 登録**:
   - [test_backend_dce_abi_state_trim.sh](../../../../tests/backend/test_backend_dce_abi_state_trim.sh) を作成し、[test_compiler.mk](../../../../mk/test_compiler.mk) に `test_backend_dce_abi_state_trim` を追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 浮動小数点未使用プログラムの `--dce-output` 出力から `fregs` 引数・`scm-make-fregs`・C `reg_f*` 宣言が完全に消滅すること
- [x] 比較命令未使用プログラム（定数畳み込み後の `(+ 1 1)` 等）から `flags` 引数・`scm-make-flags`・`scm-cc?`・C `cmp_s1`/`cmp_s2` が完全に消滅すること
- [x] ライブ GPR 圧縮により純粋計算プログラムの `scm-make-regs` サイズおよび C `reg_*` 宣言数が削減されること
- [x] 関数ポインタ・クロージャ間接呼出し・FP 演算・`qsort`/`bsearch` 比較関数・`scheme-lib` を含むプログラムでもシグネチャ不整合が 0 件であること
- [x] `make test_backend_dce_abi_state_trim`、`make test_scheme_backend_s1`、`make test_scheme_backend_s15`、`make test_backend_dce_phase1`、`make test_backend_dce_phase2`、`make test_c`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること

---

## 7. 完了報告 / 実測結果
- **3-Stage ブートストラップ**: `./bootstrap.sh` `stage2-modular == stage3-modular`、SHA-256 **`fc2fa695fdb6e824fd89322fcfbe6fc875696f2352bc73d25e6f58a4858078be`**（`bin/proteus-boot` `14,172,040 B`、Stage 0a Self-SAST 0 violations / Stage 0b Proof Contracts PASS / Stage 0c Self-DAST 83/83）。
- **実測サイズ・スロット削減**:
  - CLI `(+ 1 1)` / `scheme`: **`13,014 → 2,089 B`**（**-83.9%**、`scm-make-regs` **`16 → 1`**、`fregs`/`flags`/`scm-make-fregs`/`scm-make-flags`/`scm-cc?`/`scm-set-cmp!` 全除去）
  - CLI `(- 10 3)` / `scheme`: **`13,015 → 2,090 B`**（**-83.9%**、`scm-make-regs` **`16 → 1`**）
  - `fib(10)` / `scheme`: `fregs`/`scm-make-fregs` 除去、`flags`/`scm-cc?` 保持、`scm-make-regs` **`16 → 6`**（**-62.5%** スロット）
  - Playground スリム `(+ 1 1)` / `scheme`: **`13,870 → 2,522 B`**（**-81.8%**、`#1351` の `2,637 B` からさらに削減、`scm-make-regs` **`16 → 3`**、`fregs`/`scm-make-fregs`/`scm-cc?` 全除去）
  - Playground スリム `(+ 1 1)` / `c`: **`45,299 → 6,032 B`**（**-86.7%**、`#1351` の `6,620 B` からさらに削減）
  - C99 Scheme `fib(10)`: **`48,491 → 14,900 B`**（**-69.3%**、`#1351` の `24,149 B` からさらに **-9,249 B / -38.3%**）
  - C99 `c-tu` `fib(10)`: **`41,231 → 5,048 B`**（**-87.8%**）
  - `test_backend_dce_phase1` `min_add` ヘッダ: **`12,319 → 1,723 B`**（**-86.0%**）、`fib_io`: **`12,318 → 8,729 B`**（**-29.1%**、全体 `22,715 → 16,116 B` / -29.1%）、`scheme-lib`: **`22,945 → 9,317 B`**（**-59.4%**）
- **検証ゲート結果（全 PASS）**:
  - `make test_backend_dce_abi_state_trim`: **103/103 PASS**（Scheme/C/`scheme-lib`/`qsort`/FP/GCC・Clang `-Werror` UBSan/`gc_collect.lir` 全 13 GPR 保持）
  - `make test_backend_dce_memory_free`: **83/83 PASS**
  - `make test_backend_dce_phase1`: **62/62 PASS**
  - `make test_backend_dce_phase2`: **59/59 PASS**
  - `make test_backend_dce_phase3_slowpath`: **172/172 PASS**
  - `make test_backend_dce_cfg_simplify`: **78/78 PASS**
  - `make test_scheme_backend_s1`: **PASS**（17/17 + 42/42 + 21/21）
  - `make test_scheme_backend_s15`: **43/43 PASS**
  - `make test_c`: **PASS**
  - `make test_backend_5way_diff`: **27/27 + self-test 5/5 PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: **0 diff lines**）
  - `make test_verify_regression`: **73/73 PASS**
  - `bash .githooks/pre-commit`: PASS（`lint_sexpr` 750 files、`verify_zero_gauche`、`verify_wasm_stubs_parity`、`verify_module_headers` 17/17、`verify_r7rs_traceability`、`verify_public_claims`、`verify_md_links` 133 files / 0 errors、`verify_pages_site`）
  - `make -j4 jit cng vm proteus-cc && make wasm-codegen-preview`: PASS
- **既知のスコープ外メモ**:
  - Playground スリム `(+ 1 1)/scheme` には未読の `%cmp` 由来 `(scm-set-cmp! flags ...)` が残存する（死命令 `%cmp` 除去は [Issue #1354](../../1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md) の不動点反復 DCE で対応）。
  - `build/proteus-codegen-preview.wasm` は `8,264,402 B`（既存 `7.5 MiB` バジェット超過、`site/playground-assets/` は未変更）。
