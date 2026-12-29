---
ID: 1349
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DCE Phase 3a: LIR 定数・範囲伝播による到達不能スローパス除去（bin_imm_slow 等のオーバーフロー・型チェック分岐畳み込み） (ID: 1349)

## 1. 概要 / Summary
現行の `--dce-output`（[Issue #1308](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md) / [Issue #1309](./closed/1000-1499/1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)）により、トップレベル関数およびランタイムヘルパーの到達可能性 DCE は極めて高い水準に到達した。

しかし `(+ 1 1)` のような純粋な定数 fixnum 演算でも、以下の理由により**到達不能なスローパスがそのまま出力に残り、そこからメモリ操作一式が連鎖生存**している。
1. [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm) が即値算術に対して `%add-overflow` / `%sub-overflow` / `%cmp` / `%jump-cond "jne" bin_imm_slow` とスローパス（`%store %sp si %ret` → `%direct-call proteus_fn_num_plus`）を出力する。
2. [135_lir_dce.scm](../../src/lir/135_lir_dce.scm) の Phase A1 は構造的な CFG BFS のみを行い、**定数・既知範囲に基づく `%add-overflow` / `%sub-overflow` / `%mul-overflow` / `%bit-and` / `%cmp` / `%jump-cond` の分岐確定（定数畳み込み）**を行わないため、`bb__x2e_bin_imm_slow_0` が到達可能とみなされる。

本 Issue では、定数・fixnum 型・安全範囲（オーバーフローしない区間）の伝播による LIR 条件分岐畳み込みと到達不能スローパス除去を実装し、スローパス経由の偽メモリ依存・偽ランタイム呼出し（`proteus_fn_num_*` 等）を根元から断つ。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1308 (バックエンド出力 DCE Phase 1)](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1309 (バックエンド出力 DCE Phase 2)](./closed/1000-1499/1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)
- 連携・後続 Issue:
  - [Issue #1350 (LIR CFG 簡約：空ブロック除去・ジャンプスレッディング・単一先行統合)](./1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md)
  - [Issue #1351 (メモリ非使用時の線形メモリ・ヒープ初期化丸ごと省略)](./1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md)
  - [Issue #1354 (Pass 135 不動点反復 DCE ＆ 死命令・死ストア除去)](./1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)
- [ ] [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)
- [ ] [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)
- [ ] [090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)
- [ ] `tests/backend/test_backend_dce_phase3_slowpath.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1349-dce-phase3-const-range-slowpath-pruning`

> （`polish-issue` フェーズで詳細化予定）

1. [135_lir_dce.scm](../../src/lir/135_lir_dce.scm)（`--dce-output` 経路）または MIR/LIR 最適化に、基本ブロック内の定数・区間・タグ既知情報（`%mov r imm`, `%bit-and`, `%add-overflow`/`%sub-overflow`/`%mul-overflow`, `%cmp`, `%jump-cond`）を追跡する安全なフォールディングサブパスを追加する（Scheme 既定ビルドの `check_scheme_no_diff` は厳守しつつ、`--dce-output` や既知定数パスで有効化）。
2. 定数・区間証明によりオーバーフローフラグ `= 0` および fixnum タグ `= 0` が確定した `%jump-cond` を無条件フォールスルーへ書き換え、直後の Phase A1 BFS で `bin_imm_slow_*` ブロックごと削除する。
3. オーバーフロー境界値（fixnum 上下限での bignum 昇格ケース）ではスローパスが厳密に保持されることを 5 バックエンド差分オラクルで検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(+ 1 1)` や定数・既知小範囲 fixnum 演算で `--dce-output` 出力から `bin_imm_slow` および `proteus_fn_num_plus`・スローパス由来 `%store` が完全に消滅すること
- [ ] fixnum 上下限境界でオーバーフローするプログラム（bignum 昇格）ではスローパスが正確に保持され、全バックエンドで正しい計算結果を返すこと
- [ ] `make test_backend_dce_phase1`、`make test_backend_dce_phase2`、`make test_backend_5way_diff`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
