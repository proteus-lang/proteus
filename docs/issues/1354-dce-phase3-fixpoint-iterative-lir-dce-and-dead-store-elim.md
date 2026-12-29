---
ID: 1354
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DCE Phase 3f: Pass 135 不動点反復 DCE 化（定数畳み込み→CFG 簡約→関数内死命令・死ストア・未使用スタックスロット除去→関数間 BFS の反復収束） (ID: 1354)

## 1. 概要 / Summary
現行の Pass 135（[135_lir_dce.scm](../../src/lir/135_lir_dce.scm)）は「関数内 CFG 到達ブロック BFS → 関数間シンボル BFS」を **1 パス（単発）** で実行するのみであり、以下の連鎖的なデッドコード除去が取りこぼされている。

1. **関数内の死命令・死ストアの残存**: 到達不能スローパスや未使用分岐が消えた結果、その分岐のためだけに計算されていた `%mov` / `%bit-and` / `%cmp` / 局所スタック `%store` が死命令として残る。
2. **純粋関数（副作用なし）への未使用呼び出し・未使用データ参照の連鎖残存**: 関数内死命令を消去することで初めて参照が 0 になる関数・文字列・静的データ・スタックマップが存在するが、1 パス実行では 2 段目以降の連鎖削除が起きない。

本 Issue では、Pass 135 を **有界不動点反復（最大反復数上限付き・CWE-400 安全）** へ進化させ、`定数/範囲分岐畳み込み → CFG 到達性＆簡約 → 関数内死命令・死局所ストア除去 → 関数間コールグラフ/データ BFS` を収束まで反復することで、全 5 バックエンドの出力サイズと命令数を極限まで絞り込む。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 コンパイラ最適化・パス分割アーキテクチャ](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
  - [backend_driver.scm](../../src/backends/common/backend_driver.scm)
- 前提・連携 Issue:
  - [Issue #1349 (到達不能スローパス除去)](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)
  - [Issue #1350 (LIR CFG 簡約)](./1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md)
  - [Issue #1355 (全 5 バックエンド出力 DCE 効果ラチェット検証)](./1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
- [ ] [backend_driver.scm](../../src/backends/common/backend_driver.scm)
- [ ] `tests/backend/test_backend_dce_fixpoint.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1354-dce-phase3-fixpoint-iterative-lir-dce`

> （`polish-issue` フェーズで詳細化予定）

1. 関数内の後ろ向きライブネス解析に基づく**純粋死命令除去**（`%mov`, `%add`, `%sub`, `%bit-and`, `%cmp` 等で定義先が以降読まれず副作用を持たない命令を削除）および、エスケープしない局所スタックスロットへの死ストア除去を [135_lir_dce.scm](../../src/lir/135_lir_dce.scm) に追加する（`%call` / `%syscall` / `%memory-fence` / volatile / 引数・戻り値 ABI レジスタは厳格保護）。
2. `const/range-fold` → `cfg-prune & simplify` → `intra-fn dead-inst/store elim` → `inter-proc BFS` を変更ゼロになるまで反復（最大反復上限 `<= 8`、CWE-400 安全）する不動点ドライバを構築する。
3. 既存 Fail-Closed 条件（`top-asm` / `%inline-asm` / `preserve-all-fns?` / `extra-roots`）を厳守し、全 5 バックエンドおよび IR ミューテーション DAST で健全性を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] スローパス除去後に残る死命令（タグマスク・未使用比較・死局所ストア）が不動点反復で完全消去され、連鎖的に不要になった関数・データ・文字列も同一ビルド内で削減されること
- [ ] 反復上限（`<= 8`）とコンパイル時間・RSS 予算（`test_c99_large_tu_budget`）を満たし、非停止や指数爆発がないこと
- [ ] `make test_backend_dce_phase1`、`make test_backend_dce_phase2`、`make test_backend_5way_diff`、`make test_ir_mutation_dast_smoke`、`./bootstrap.sh` がすべて PASS すること
