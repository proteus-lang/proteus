---
ID: 1351
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] DCE Phase 3c: メモリ非使用プログラムの線形メモリ・ヒープ初期化丸ごと省略（Scheme *scm-mem* 256KB / scm-init-memory!・Write-Only グローバル除去 ＆ C/Wasm ゼロヒープ出力） (ID: 1351)

## 1. 概要 / Summary
到達不能スローパス除去（[Issue #1349](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)）によりプログラム本体からすべてのメモリアクセス（`%load` / `%store` / ヒープ割付）が消えた後も、現行バックエンドでは以下の構造により**メモリ初期化コード・線形メモリ・ヒープ／GC 状態・参照されないグローバル変数群が強制生存**してしまう。

1. **Scheme バックエンド（[180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm) L275–297, L330–353 / [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) L368–375）**:
   - `%scheme-emit-module-body-core!` が `scm-init-memory!` 内に無条件で `(set-car! *scm-tls-base* ...)` と `(set-car! *scm-hp* ...)` を出力し、`%scheme-emit-entry!` が `(scm-init-memory!)` を無条件に呼び出す。
   - `scm-make-regs` が無条件に `*scm-sp-top*` と `*scm-hp*` を読むため、スタックもヒープも一切使わない純粋計算プログラムでも `*scm-mem-size*`・`*scm-sp-top*`・`*scm-hp*`・`*scm-tls-base*`（および任意のメモリ操作が 1 つでも残れば 256KB `*scm-mem*` `bytevector`・`scm-check-addr`・`*scm-freed-ranges*`・`*scm-null-guard*`）が引きずられて残る。
2. **Write-Only グローバル変数の未除去**: `*scm-tls-base*` や `*scm-hp*`、および `%global-set!` だけされて `%global-ref` されないユーザーグローバル `gb_<sym>` を Tree-Shaking が判定できていない。
3. **Portable C バックエンド（[160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm) L205–222 / [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) L556, L740–844）**:
   - `scheme_entry` が無条件に `semi_space_size`・`from_space`・`to_space`・`to_space_free`・`reg_hp`・`reg_sp`・`reg_fp` を初期化する。
   - `stack_mem`（`64 MiB`）がルート `#t` ユニットに固定されており、`%c-emit-standalone-main!` も無条件に `proteus_platform_alloc_heap(HEAP_SIZE)`・`proteus_gc_state[0..20]`・`g_gc_stress_mode`・`g_prog_start_time`・`proteus_platform_free_heap` を出力する。
4. **Native Wasm32 バックエンド（[170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm) `%wasm-build-runtime-shell-sections` L2824–3210）**:
   - メモリ非使用／ヒープ非使用プログラムでも `f-grow-pages`・`f-gc-init`・`f-copy-heap`・`f-gc-collect`・`f-recl`、`scheme_entry` での `f-gc-init` 呼出し、および `*wasm-initial-pages*` がそのまま出力される。

本 Issue では「メモリ／ヒープ／スタック／TLS 使用判定」と Write-Only グローバル除去を導入し、純粋計算プログラムで線形メモリ・ヒープ初期化・GC 状態を完全に 0 バイト化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)
  - [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)
  - [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)
  - [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)
  - [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)
  - [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)
  - [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
  - [driver.scm](../../../../src/driver/driver.scm)
  - [test_backend_dce_phase1.sh](../../../../tests/backend/test_backend_dce_phase1.sh)
  - [test_backend_dce_memory_free.sh](../../../../tests/backend/test_backend_dce_memory_free.sh)
- 前提・連携 Issue:
  - [Issue #1349 (到達不能スローパス除去)](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)
  - [Issue #1352 (未使用 fregs / flags ＆ ライブレジスタ圧縮)](../../1352-dce-phase3-unused-fregs-flags-and-live-register-compaction.md)
  - [Issue #1355 (全 5 バックエンド出力 DCE 効果ラチェット検証)](../../1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security, Threat Model & Constraints
- **CWE-476 / CWE-125 / CWE-787（誤省略による NULL 参照・OOB アクセス）**:
  - 使用判定は Fail-Closed に設計する。`%inline-asm`、`top-asm`、`%syscall`、`%c-call`、`%call-foreign`、`%call-indirect`、`%call-closure`、`%alloc`、`%alloc-stack`、`%c-alloca`、`%push`/`%pop`、`%load`/`%store`、`%str-ref`、`%global-addr`、`%c-tls-addr`、`c-lib` / `c-libfuzzer`、または `scheme-lib` のエクスポートされたアリーナ／コンテキスト API が存在する場合、該当資源を保守的に保持する。
- **既存テスト互換性の注意（重要）**:
  - [test_backend_dce_phase1.sh](../../../../tests/backend/test_backend_dce_phase1.sh)（L88–93）は現在 `on_s.find("(define (scm-init-memory!)")` でランタイムヘッダ終端位置を探して `assert on_rt > 0` を検査している。`min_add` から `scm-init-memory!` が除去される際、同スクリプトの境界検索に `(define (fn___scheme_entry` へのフォールバックを追加する。
- **非 DCE 経路の不変性（`check_scheme_no_diff` = `0 diff`）**:
  - すべての省略処理は `(backend-dce-output?)` 有効時のみ適用する。
- **Proteus 自己ホスティング制約**:
  - 固定アリティ定義、2 引数 `+`/`*`、レキシカル `set!` 不使用、ファーストクラス `car`/`cdr` 不使用、ゼロ Gauche 依存（`make lint_sexpr` / `make verify_zero_gauche`）。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)
- [x] [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)
- [x] [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)
- [x] [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)（ライブラリ文脈／バッファ API の Fail-Closed 保持確認）
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)
- [x] [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)（CLI `--target=wasm --dce-output` 経路で `%cli-with-dce-flag` / `%cli-maybe-dce-lir` を通していなかった既存不具合を修正）
- [x] [test_backend_dce_phase1.sh](../../../../tests/backend/test_backend_dce_phase1.sh)（`scm-init-memory!` 不在時の境界検索フォールバック）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_backend_dce_memory_free` ターゲット登録）
- [x] [test_backend_dce_memory_free.sh](../../../../tests/backend/test_backend_dce_memory_free.sh)（新規）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1351-dce-phase3-memory-free-zero-heap`

1. **保守的メモリ使用解析と Write-Only グローバル検出**:
   - LIR プログラムを走査し、`uses-mem?`、`uses-heap?`、`uses-sp?`、`uses-tls?` の 4 フラグを独立に算出するヘルパー（`%scheme-analyze-mem-usage` 等）を実装する。
   - 併せて、`preserve-all?` でなく `%global-ref` から一度も読まれず `%global-set!` だけされる Write-Only グローバル `gb_<sym>` を検出し、定義・書込みを省略可能にする（ただし書込み値の副作用は維持）。
2. **Scheme バックエンド省略（[180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm) / [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)、`--dce-output` 限定）**:
   - `scm-init-memory!` から `uses-tls?` が偽なら `(set-car! *scm-tls-base* ...)` を、`uses-heap?` が偽なら `(set-car! *scm-hp* ...)` を省略する。
   - `str-addrs`・`data-inits`・`relocs` がすべて空かつ `uses-tls?` / `uses-heap?` がともに偽なら、`(define (scm-init-memory!) ...)` 自体および `scm-run-main!` の `(scm-init-memory!)` 呼出しを出力しない。
   - `scheme-emit-treeshaken-runtime!` へ `extra-rt` で特化版 `scm-make-regs` を渡す:
     - `(and (not uses-sp?) (not uses-heap?))` の場合: `(define (scm-make-regs n-slots) (make-vector (if (> n-slots 16) n-slots 16) 0))`
     - `uses-sp?` かつ `(not uses-heap?)` の場合: スロット `6`/`7` のみ初期化し、`*scm-hp*` を参照しない。
   - これにより `scheme-emit-treeshaken-runtime!` の依存閉包から `*scm-mem*`（256KB）・`*scm-mem-size*`・`*scm-sp-top*`・`*scm-hp*`・`*scm-tls-base*`・`*scm-freed-ranges*`・`*scm-null-guard*`・`scm-check-addr`・`scm-init-bytes!`・`scm-load-*`・`scm-store-*` が自動消滅する。
   - [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm) ではエクスポートされたコンテキスト／バッファ API がこれらを参照するため Fail-Closed に保持されることを確認する。
3. **Portable C バックエンド省略（[160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm) / [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)、`(and (backend-dce-output?) (not (backend-program-has-asm? prog)))` 限定）**:
   - Post-DCE LIR と本体から `c-uses-heap?`・`c-uses-stack?` を算出する。
   - `scheme_entry`（[160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)）で `(not c-uses-heap?)` の場合は `semi_space_size`/`from_space`/`to_space`/`to_space_free`/`reg_hp` の初期化を省いて `(void)heap_base;` を出力し、`(not c-uses-stack?)` なら `reg_sp`/`reg_fp` の初期化を省く。`(not (emit-host-exports?))` 時は空の `proteus_init_hexp_tables();` も省略する。
   - [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) の `stack_mem` をルート `#t` ユニットから `'("stack_mem")` 定義の非ルート `#f` ユニットへ変更する。
   - `%c-emit-standalone-main!` において `(and (not c-uses-heap?) (not tu-c99?) (not (c-libfuzzer-mode?)))` の場合はゼロヒープ版 `main()`（`proteus_platform_alloc_heap`・`proteus_gc_state`・`g_gc_stress_mode`・`g_prog_start_time`・`proteus_platform_free_heap` 不在）を出力し、`c-wasm-js-mode?` の `proteus_main` でも `g_wasm_main_heap` を省略する。
4. **Native Wasm32 バックエンド省略（[170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)、`--dce-output` 限定）**:
   - `%wasm-build-runtime-shell-sections` / `build-wasm32-module-bv-opts` で `(and (not lib-mode?) (not wasm-uses-heap?))` の場合に `gc-enabled? = #f` として `f-grow-pages`・`f-gc-init`・`f-copy-heap`・`f-gc-collect`・`f-recl` および `scheme_entry` の `f-gc-init` 呼出しを省略し、エクスポートされた `memory` ABI を保ったまま `initial-pages` を最小安全ページ数へ縮小する。
5. **テスト更新・新規追加**:
   - [test_backend_dce_phase1.sh](../../../../tests/backend/test_backend_dce_phase1.sh) の `min_add` ヘッダ終端検索に `(define (fn___scheme_entry` フォールバックを追加する。
   - [test_backend_dce_memory_free.sh](../../../../tests/backend/test_backend_dce_memory_free.sh) を作成し、[test_compiler.mk](../../../../mk/test_compiler.mk) に `test_backend_dce_memory_free` を登録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `(+ 1 1)` や純粋再帰 `fib(10)` 等のメモリ非使用プログラムの `--dce-output` Scheme 出力から、`*scm-mem*`（256KB）・`*scm-mem-size*`・`scm-init-memory!`・`*scm-tls-base*`・`*scm-hp*`・`scm-store-*`・`scm-check-addr` が完全に消滅すること
- [x] Portable C / Wasm32 でもメモリ非使用プログラムの `proteus_platform_alloc_heap` / `from_space` / `proteus_gc_state` / GC コレクタ関数が省略され、GCC/Clang `-Wall -Wextra -Werror` および UBSan・Wasm 実行検証で PASS すること
- [x] 文字列・ペア・ベクタ・クロージャ・C99 配列・TLS・`PROTEUS_GC_STATS=1`・`scheme-lib` を使うプログラムでは必要なメモリ／GC 初期化が過不足なく保持されること
- [x] `make test_backend_dce_memory_free`、`make test_backend_dce_phase1`、`make test_backend_dce_phase2`、`make check_scheme_no_diff`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること

---

## 7. 完了報告 / 実測結果
- **3-Stage ブートストラップ**: `./bootstrap.sh` `stage2-modular == stage3-modular`、SHA-256 **`72c32229185b8bb20c9ba5bc5d03826cdffd809b37ee4345d8d23595430bd6db`**（`bin/proteus-boot` `14,155,912 B`、Stage 0a Self-SAST 0 violations / Stage 0b Proof Contracts PASS / Stage 0c Self-DAST 83/83）。
- **追加修正**: [driver.scm](../../../../src/driver/driver.scm) の `%driver-emit-wasm-and-wat!`（L1788）および `wasm-pipeline-emit-scheme-bv`（L3008）が `%cli-with-dce-flag` / `%cli-maybe-dce-lir` を迂回していたため CLI `--target=wasm --dce-output` で `(backend-dce-output?)` が `#f` のままになっていた既存バグを修正。
- **実測サイズ・ページ削減**:
  - Playground スリム `(+ 1 1)` / `scheme`: **`13,870 → 2,637 B`**（**-81.0%**、`*scm-mem*`・`*scm-mem-size*`・`scm-init-memory!`・`*scm-tls-base*`・`*scm-hp*`・`*scm-sp-top*`・`scm-store-`・`scm-check-addr` 全除去）
  - Playground スリム `(+ 1 1)` / `c`: **`45,299 → 6,620 B`**（**-85.4%**、`proteus_platform_alloc_heap`・`proteus_platform_free_heap`・`from_space`・`proteus_gc_state`・`g_gc_stress_mode`・`g_prog_start_time`・`stack_mem`・`proteus_init_hexp_tables` 全除去）
  - Native Wasm32 `(+ 1 1)`: **`3,294 → 1,875 B`**（**-43.1%**）、初期ページ **`32 → 5`**（**-84.4%**）、実行結果 `2`
  - Native Wasm32 `fib(10)`: **`4,025 → 2,593 B`**（**-35.6%**）、初期ページ **`32 → 5`**（**-84.4%**）、実行結果 `55`
  - Write-Only グローバル `wo_var` 除去（`gb_wo_var` 不在、戻り値 `3`）、Read+Write `rw_var` 保持（戻り値 `15`）
  - `fib(10)/scheme`: `scm-init-memory!`・`*scm-hp*`・`*scm-tls-base*` 除去、スタック用 `*scm-mem*` 保持（`55`）；`fib(10)/scheme-high`: 全 4 種除去（`55`）
  - `C fib(10)`: `proteus_platform_alloc_heap`・`from_space`・`proteus_gc_state` 除去、`stack_mem` 保持（`55`）
  - `test_backend_dce_phase1` の `min_add` ランタイムヘッダ: **`12,319 → 1,835 B`**（**-85.1%**）、`fib_io`: **`12,318 → 8,774 B`**（**-28.8%**、全体 `22,715 → 16,237 B` / -28.5%）
- **検証ゲート結果（全 PASS）**:
  - `make test_backend_dce_memory_free`: **83/83 PASS**（GCC/Clang `-Wall -Wextra -Werror` UBSan、Wasm Node 実行、Fail-Closed 保持含む）
  - `make test_backend_dce_phase1`: **62/62 PASS**
  - `make test_backend_dce_phase2`: **59/59 PASS**
  - `make test_backend_dce_phase3_slowpath`: **172/172 PASS**
  - `make test_backend_dce_cfg_simplify`: **78/78 PASS**
  - `make test_backend_5way_diff`: **27/27 + self-test 5/5 PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: **0 diff lines**）
  - `make test_verify_regression`: **73/73 PASS**
  - `bash .githooks/pre-commit`: PASS（`lint_sexpr`、`verify_zero_gauche`、`verify_wasm_stubs_parity`、`verify_module_headers` 17/17、`verify_r7rs_traceability`、`verify_public_claims`、`verify_md_links` 0 errors、`verify_pages_site`）
  - `make -j4 jit cng vm proteus-cc && make wasm-codegen-preview`: PASS
- **既知のスコープ外メモ**:
  - `heap_prog.scm` の `--target=scheme` で `string-length` が `--no-dce-output` / `--dce-output` 双方とも `18` を返す（`gosh -r7` 実行でも同一、C/Wasm は `22`）。既存の Scheme バックエンドオフセット不具合であり本 Issue スコープ外のため、テストでは `ON == OFF` の完全パリティを検証。
  - `build/proteus-codegen-preview.wasm` は `8,234,841 B`（既存 `7.5 MiB` バジェット超過は `#1349` 以前からの累積ドリフト、`site/playground-assets/` は未変更）。
