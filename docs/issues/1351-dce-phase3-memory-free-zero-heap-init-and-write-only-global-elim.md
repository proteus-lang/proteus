---
ID: 1351
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DCE Phase 3c: メモリ非使用プログラムの線形メモリ・ヒープ初期化丸ごと省略（Scheme *scm-mem* 256KB / scm-init-memory!・Write-Only グローバル除去 ＆ C/Wasm ゼロヒープ出力） (ID: 1351)

## 1. 概要 / Summary
到達不能スローパス除去（[Issue #1349](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)）によりプログラム本体からすべてのメモリアクセス（`%load` / `%store` / ヒープ割付）が消えた後も、現行バックエンドでは以下の構造により**メモリ初期化コード・256KB 線形メモリ・参照されないグローバル変数群が強制生存**してしまう。

1. **Scheme バックエンド（[180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)）**:
   - `scm-init-memory!` が無条件に `(set-car! *scm-tls-base* ...)` と `(set-car! *scm-hp* ...)` を出力し、`scm-run-main!` から無条件に呼び出される。
   - `scm-make-regs` が無条件に `*scm-sp-top*` と `*scm-hp*` を読むため、スタックもヒープも一切使わない純粋計算プログラムでも `*scm-mem*`（256KB `bytevector`）・`*scm-tls-base*`・`*scm-hp*`・`*scm-freed-ranges*`・`*scm-null-guard*` 等が引きずられて残る。
2. **Write-Only グローバル変数の未除去**: `*scm-tls-base*` や `*scm-hp*` のように「初期化で `set-car!` されるだけで一度も読み出されない」変数を Tree-Shaking が判定できていない。
3. **Portable C / Wasm32 バックエンド**: メモリ非使用の純粋関数・最小プログラムでも `from_space`/`to_space`/`proteus_gc_state`/ヒープ初期化コードが残りやすい。

本 Issue では「メモリ非使用（`memory-free?`）」判定と Write-Only グローバル除去を導入し、純粋計算プログラムで線形メモリ・ヒープ初期化・GC 状態を完全に 0 バイト化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)
  - [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm)
  - [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm)
  - [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm)
  - [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- 前提・連携 Issue:
  - [Issue #1349 (到達不能スローパス除去)](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)
  - [Issue #1352 (未使用 fregs / flags ＆ ライブレジスタ圧縮)](./1352-dce-phase3-unused-fregs-flags-and-live-register-compaction.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [180_backend_scheme.scm](../../src/backends/scheme/180_backend_scheme.scm)
- [ ] [180a_scheme_runtime.scm](../../src/backends/scheme/180a_scheme_runtime.scm)
- [ ] [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm)
- [ ] [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm)
- [ ] [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] `tests/backend/test_backend_dce_memory_free.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1351-dce-phase3-memory-free-zero-heap`

> （`polish-issue` フェーズで詳細化予定）

1. バックエンド出力前スキャンで、生成コード本文が実際に「線形メモリ（load/store/data/string/alloca）」「TLS (`*scm-tls-base*`)」「ヒープ (`*scm-hp*` / `scm-alloc!`)」「スタックポインタ (`%sp`/`%rbp`)」のそれぞれを**読み書き参照しているか**を独立に判定する。
2. Scheme バックエンドでは、未使用の初期化行（`*scm-tls-base*`, `*scm-hp*`, `scm-init-bytes!`）を `scm-init-memory!` から省き、中身が空になった場合は `scm-init-memory!` 自体と `*scm-mem*`（256KB `bytevector`）・`scm-check-addr`・`*scm-freed-ranges*`・`*scm-null-guard*` を一切出力しない。`scm-make-regs` も実際に使う初期化だけを行う。
3. Portable C バックエンド（[160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm)）および Wasm32 バックエンドでも同様に、ヒープ・GC 状態非使用時の `proteus_platform_alloc_heap` / `from_space` / `proteus_gc_state` 出力を省略する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(+ 1 1)` や純粋再帰 `fib(10)` 等のメモリ非使用プログラムの `--dce-output` Scheme 出力から、`*scm-mem*`（256KB）・`scm-init-memory!`・`*scm-tls-base*`・`*scm-hp*`・`scm-store-*`・`scm-check-addr` が完全に消滅すること
- [ ] Portable C / Wasm32 でもメモリ非使用プログラムのヒープ割付・GC 初期化コードが省略され、`-Wall -Wextra -Werror` / UBSan で PASS すること
- [ ] 文字列・ペア・ベクタ・C99 配列・TLS を使うプログラムでは必要なメモリ初期化のみが過不足なく保持されること
- [ ] `make test_backend_dce_phase1`、`make test_backend_dce_phase2`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
