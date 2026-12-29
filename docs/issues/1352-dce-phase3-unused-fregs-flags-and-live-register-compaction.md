---
ID: 1352
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DCE Phase 3d: 未使用 ABI 状態引数・レジスタスロット除去（fregs / flags 自動省略 ＆ ライブレジスタ圧縮） (ID: 1352)

## 1. 概要 / Summary
現行の Scheme バックエンド（[180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm) / [180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm) / [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm)）では、浮動小数点命令や比較命令を一切含まないプログラムであっても、すべての関数定義・呼び出し・エントリポイントに対して固定で `(regs fregs flags)` の 3 引数を引き回し、実行時に `(scm-make-fregs)`（16 要素ベクタ）や `(scm-make-flags)` を毎回確保している。

また C バックエンド（[160_backend_c.scm](../../src/backends/c/160_backend_c.scm)）でも未使用の浮動小数点／汎用レジスタ宣言や退避スロットが残り得る。

本 Issue では、モジュール全体の ABI 状態使用状況（`uses-fp?`, `uses-flags?`, `used-reg-slots`）に基づき、未使用の状態引数・ベクタ割付・レジスタスロットを自動省略する最適化を `--dce-output` に導入する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)
  - [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm)
  - [180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm)
  - [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm)
  - [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- 連携 Issue:
  - [Issue #1351 (メモリ非使用時の線形メモリ・ヒープ初期化省略)](./1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md)
  - [Issue #1353 (ランタイムヘルパーの分岐特化・インライン化)](./1353-dce-phase3-runtime-helper-specialization-scm-cc-and-return-type-decode.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)
- [ ] [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm)
- [ ] [180b_scheme_isel.scm](../../src/backends/scheme/180b_scheme_isel.scm)
- [ ] [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm)
- [ ] [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] `tests/backend/test_backend_dce_abi_state_trim.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1352-dce-phase3-unused-fregs-flags-trim`

> （`polish-issue` フェーズで詳細化予定）

1. `--dce-output` 有効時、モジュール全体のポスト DCE LIR を走査し、`need-fregs?`（浮動小数点命令または間接呼出しテーブル＋FP 使用）・`need-flags?`（`%cmp`/`%fcmp`/`%jump-cond`/`%set-boolean` 等）・`max-used-reg-slot` を判定する（`*scm-fn-table*` 経由の間接呼出しがある場合は全関数で統一シグネチャを保つ Fail-Closed 制約を徹底）。
2. `need-fregs? = #f` なら全関数定義・呼出し・`scm-run-main!` から `fregs` 引数と `scm-make-fregs` を完全除去する。同様に `need-flags? = #f` なら `flags` 引数・`scm-make-flags`・`scm-set-cmp!`・`scm-cc?` を完全除去する。
3. 使用されるレジスタスロット番号を密に再マップ（ライブレジスタ圧縮）し、`scm-make-regs` のサイズ削減および C バックエンドでの未使用レジスタ変数宣言削減を行う。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 浮動小数点未使用プログラムの `--dce-output` 出力から `fregs` 引数および `scm-make-fregs` が完全に消滅すること
- [ ] 比較命令未使用プログラム（定数畳み込み後の `(+ 1 1)` 等）から `flags` 引数・`scm-make-flags`・`scm-cc?` が完全に消滅すること
- [ ] 関数ポインタ・クロージャ間接呼出し・FP 演算・`qsort` 比較関数を含むプログラムでもシグネチャ不整合が 0 件であること
- [ ] `make test_scheme_backend_s1`、`make test_scheme_backend_s15`、`make test_backend_dce_phase1`、`./bootstrap.sh` がすべて PASS すること
