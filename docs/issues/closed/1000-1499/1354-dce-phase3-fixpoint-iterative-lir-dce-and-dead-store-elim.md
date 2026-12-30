---
ID: 1354
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] DCE Phase 3f: Pass 135 不動点反復 DCE 化（定数畳み込み→CFG 簡約→関数内死命令・死ストア・未使用スタックスロット除去→関数間 BFS の反復収束） (ID: 1354)

## 1. 概要 / Summary
現行の Pass 135（[135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)）は「関数内 CFG 到達ブロック BFS → 関数間シンボル BFS」を **1 パス（単発）** で実行するのみであり、以下の連鎖的なデッドコード除去が取りこぼされている。

1. **関数内の死命令・死ストアの残存**: 到達不能スローパスや未使用分岐（[Issue #1349](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)）が消えた結果、その分岐のためだけに計算されていた `%mov` / `%bit-and` / `%cmp` / 局所スタック `%store %sp` が死命令として残る。
2. **連鎖的な未使用関数・データ・文字列・スタックマップの残存**: 関数内死命令を消去することで初めて参照が 0 になるヘルパー関数・静的データ・文字列・スタックマップが存在するが、1 パス実行では 2 段目以降の連鎖削除が起きない。

本 Issue では、Pass 135 を **有界不動点反復（上限 `*lir-dce-max-fixpoint-iters* = 8`・CWE-400 安全）** へ進化させ、`定数/範囲分岐畳み込み → CFG 到達性＆簡約 → 関数内死命令・死局所ストア除去 → 関数間コールグラフ/データ BFS` を収束まで反復することで、全 5 バックエンドの出力サイズと命令数を極限まで絞り込む。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 コンパイラ最適化・パス分割アーキテクチャ](../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)
  - [backend_driver.scm](../../../../src/backends/common/backend_driver.scm)
- 前提・連携 Issue:
  - [Issue #1349 (到達不能スローパス除去)](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)
  - [Issue #1350 (LIR CFG 簡約)](./1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md)
  - [Issue #1355 (全 5 バックエンド出力 DCE 効果ラチェット検証)](../../1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security, Threat Model & Constraints
- **CWE-400（非停止・コンパイル時間爆発）**:
  - 外側不動点ループは `*lir-dce-max-fixpoint-iters* = 8`、関数内後ろ向きライブネス不動点は `<= 16` 反復を上限とし、各パスは線形走査を基本とする。`make test_c99_large_tu_budget` で時間・RSS 予算逸脱がないことを検証する。
- **CWE-682 / Fail-Closed 副作用・エスケープ保護**:
  - 未知オペコード、トラップ可能性命令（`%idiv` / `%udiv` / `%urem` / `%bounds-check`）、非ローカル `%load` / `%store`、全呼出し命令、アトミック、`%memory-fence`、`%safepoint-poll`、ABI 戻り値／引数レジスタは厳格保護する。
  - スタックフレームがエスケープする関数（`%alloc-stack`, `%c-alloca`, `%sp` の他レジスタへのコピー／算術, `%push-handler`, `%capture-cc`, `%store-values-buf`, `%dispatch-consumer`, `%syscall`, スロースタブ `%direct-call`, 可変長／スタック引数 `%c-call`, 非定数 `%sp` オフセット, または `%sp` スロット参照を持つ `stackmaps` 存在時）では死ストア除去を完全にスキップする。
- **既存 Fail-Closed ガード継承**:
  - `top-asm` / `%inline-asm` / `preserve-all-fns?` / `extra-roots` / `weak-fns` / `weak-data` / `aliases` / `(reloc ...)` を厳守。
- **Proteus 自己ホスティング制約 ＆ 非 DCE 不変性**:
  - LVN 安全な関数型ワークリスト、2 引数 `+`/`*`、レキシカル `set!` 不使用、ファーストクラス `car`/`cdr` 不使用、ゼロ Gauche 依存、`make check_scheme_no_diff` = `0 diff`。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)（死命令除去、死局所ストア除去、有界不動点ドライバ）
- [ ] [backend_driver.scm](../../../../src/backends/common/backend_driver.scm)（変更不要: `135_lir_dce.scm` 単独完結）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_backend_dce_fixpoint` ターゲット登録）
- [x] [test_backend_dce_fixpoint.sh](../../../../tests/backend/test_backend_dce_fixpoint.sh)（新規）
- [x] [test_backend_dce_helper_spec.sh](../../../../tests/backend/test_backend_dce_helper_spec.sh)（Playground スリム `(+ 1 1)/scheme` の `flags` / `scm-set-cmp!` 完全消去へ更新）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1354-dce-phase3-fixpoint-iterative-lir-dce`

1. **後ろ向きライブネス解析と純粋死命令除去 `%lir-dce-elim-dead-insts`（[135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)）**:
   - `%lir-dce-split-blocks-safe` のブロック列上で、レジスタ集合＋`'%flags` の後ろ向きライブネス不動点（上限 `<= 16` 反復）を計算する。
   - `%return` では ABI ライブアウト（`%ret`, `%f0`, callee-saved レジスタ, `%sp`）を保持し、呼出し／システムコール／`%raise` 命令では ABI ライブイン（`%arg0..%arg5`, `%ret`, `%env`, `%tmp0`, `%sp`, `%hp`, `%f0..%f7`）を保守的に保持する。
   - 削除許可ホワイトリスト（純粋命令のみ）: `%mov`, `%fmov`, `%add`/`%raw-add`, `%sub`/`%raw-sub`, `%imul`/`%raw-mul`, `%neg`, `%not`, `%inc`, `%shl`/`%shr`/`%sar`, `%bit-and`/`%bit-or`/`%bit-xor`, `%c-bitop`, `%box-fixnum`/`%unbox-fixnum`, `%trunc`/`%zext`/`%sext`, 純粋 FP 演算／キャスト, `%str-ref`/`%code-ref`/`%global-addr`/`%c-tls-addr`/`%blockaddr`, `%set-boolean`/`%setb..%setae`、および `'%flags` が死んでいる時の `%cmp`/`%raw-cmp`/`%fcmp`。
   - `%add-overflow` / `%sub-overflow` / `%mul-overflow` は `dv` と `df` がともに死んでいる場合に命令ごと削除し、`df` のみ死んでいて `dv` が生きている場合（オペランドエイリアス安全な場合）は通常の `%add`/`%sub`/`%imul` へ降格して C/Wasm/Scheme のオーバーフロー補助呼出しを削減する。
2. **エスケープ解析付き死局所ストア除去 `%lir-dce-elim-dead-local-stores`（[135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)）**:
   - `%lir-dce-frame-escapes?` で前述のエスケープ条件を Fail-Closed 検査する。
   - 非エスケープ時のみ、定数負オフセットの `%sp` スロットに対する関数全体の読取り集合および基本ブロック内の後ろ向き上書き／リターンライブネスを追跡し、未読または上書き前の `%store %sp off val` / `%store-typed mty %sp off val` を削除する。
3. **有界不動点ドライバ（`lir-dce-program`）**:
   - `*lir-dce-max-fixpoint-iters* = 8` のループ内で以下を収束（変更ゼロ）まで反復する:
     1. `#1349` 定数・範囲スローパス畳み込み（`%lir-dce-fold-body-const-range`）
     2. Phase A1 到達不能ブロック除去（`%lir-dce-prune-body`）＋ `#1350` CFG 簡約（`%lir-dce-simplify-cfg-body`）
     3. `#1354` 関数内死命令・死局所ストア除去（`%lir-dce-elim-dead-insts`, `%lir-dce-elim-dead-local-stores`）
     4. Phase A2 関数間 BFS（関数・静的データ・文字列・スタックマップ）
   - 各ラウンド前後で構造・命令数変化を比較し、不変なら即時終了する。
4. **テストと Makefile 登録**:
   - `tests/backend/test_backend_dce_fixpoint.sh` を作成し、[test_compiler.mk](../../../../mk/test_compiler.mk) に `test_backend_dce_fixpoint` を登録する。
   - 検証ケース: (a) スローパス除去 → 死 `%store %sp`・死タグマスク `%bit-and`/`%cmp` 除去 → 連鎖不要関数・文字列・データ除去の多段収束、(b) エスケープしたスタックフレームとトラップ命令 `%idiv` の厳格保持、(c) `<= 8` 反復収束および `test_c99_large_tu_budget` 予算内、(d) `test_ir_mutation_dast_smoke`・`test_backend_5way_diff`。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] スローパス除去後に残る死命令（タグマスク・未使用比較・死局所ストア）が不動点反復で完全消去され、連鎖的に不要になった関数・データ・文字列・スタックマップも同一コンパイル内で削減されること
- [x] エスケープするスタックフレーム・トラップ命令（`%idiv` 等）・`top-asm`/`%inline-asm` で誤削除が 0 件であること
- [x] 反復上限（`<= 8`）とコンパイル時間・RSS 予算（`make test_c99_large_tu_budget`）を満たし、非停止や指数爆発がないこと
- [x] `make test_backend_dce_fixpoint`、`make test_backend_dce_phase1`、`make test_backend_dce_phase2`、`make test_backend_5way_diff`、`make test_ir_mutation_dast_smoke`、`make check_scheme_no_diff`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること

---

## 7. 検証結果サマリー / Verification Summary (2026-12-30)
- **実測サイズ効果**:
  - Playground スリム `(+ 1 1)/scheme`: **`13,870 B → 1,543 B (-88.9%)`**（#1353 時点 `1,899 B` からさらに `-356 B` / `-18.7%` 削減、`flags` / `scm-make-flags` / `scm-set-cmp!` / `fregs` / `scm-make-fregs` / `scm-cc?` 完全消去、`scm-make-regs` `3 → 2`）
  - CLI `cascade/scheme`: **`16,714 B → 8,337 B`**（不要文字列・死関数・死データ・死スタックマップを連鎖除去）
- **自己ホスティング不動点**:
  - `./bootstrap.sh`（3-stage modular）: `stage2-modular == stage3-modular` ビット完全一致（`SHA-256: 39b75f271395713866255e5ddf55ae5579f57e897eb107a1ff02782235fb99eb`）
  - `make -j4 jit cng vm proteus-cc && make wasm-codegen-preview`: PASS
- **検証スイート結果**:
  - `make test_backend_dce_fixpoint`: **41/41 PASS**（直接単体 `a1..f1` 20/20、Playground スリム、cascade 3 バックエンド、C99 `%idiv`/エスケープ/2 ワード構造体戻り値、`--no-dce-output` バイト一致）
  - `make test_backend_dce_helper_spec`: **88/88 PASS**
  - `make test_backend_dce_abi_state_trim`: **103/103 PASS**
  - `make test_backend_dce_cfg_simplify`: **78/78 PASS**
  - `make test_backend_dce_phase3_slowpath`: **172/172 PASS**
  - `make test_backend_dce_memory_free`: **83/83 PASS**
  - `make test_backend_dce_phase1` / `make test_backend_dce_phase2`: **PASS**
  - `make test_c99_large_tu_budget`: **PASS**（単体 `rss=301MB`, `time=3903ms` / 4 並列 `sum_rss=1206MB` / CWE-400 `191ms`）
  - `make test_ir_mutation_dast_smoke`: **195/195 PASS**（LIR + MIR 3 重オラクル一致）
  - `make test_backend_5way_diff`: **27/27 + 負例 5/5 PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **0 diff**）: **PASS**
  - `make test_verify_regression`: **73/73 PASS**
  - `make lint_sexpr`: **750 files PASS**
- **既知のスコープ外メモ**:
  - `build/proteus-codegen-preview.wasm` は `8,503,986 B`（既存 `7.5 MiB` バジェット超過、`site/playground-assets/` は未変更）。
