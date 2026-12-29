---
ID: 1355
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] DCE Phase 3g: 全 5 バックエンド出力 DCE 効果ラチェット検証 ＆ サイズ・基本ブロック数・ランタイム構成ベンチマーク基盤 (ID: 1355)

## 1. 概要 / Summary
DCE Phase 1（`#1308`）・Phase 2（`#1309`）および Phase 3（`#1349`〜`#1354`）による大幅な出力コード削減は、今後のフロントエンド・LIR・ランタイム機能追加によって意図せずリグレッション（不要ヘルパーの巻き込み再膨張や中継ブロック復活）を起こしやすい。

本 Issue では、代表的なベンチマーク題材（`(+ 1 1)` 最小式、`fib(10)`、`c99-hello`、`examples/export/discount_rules.scm`、`lz4`/`json` ライブラリ等）について、全 5 バックエンド（Scheme Tier 1 / Scheme High / Portable C / x86-64 / AArch64 / Wasm32）の以下メトリクスを自動計測・上限ラチェット監視する検証スイート `make test_backend_dce_ratchet` を整備する。
- 生成コードバイト数・行数
- 残存ランタイムヘルパー数・禁止シンボル不在（例：`(+ 1 1)` での `*scm-mem*` / `scm-make-fregs` / `scm-cc?` / `scm-u8` / `bin_imm_slow` 不在）
- 関数内基本ブロック数・中継ラムダ数

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1308 (バックエンド出力 DCE Phase 1)](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1309 (バックエンド出力 DCE Phase 2)](./closed/1000-1499/1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)
  - [examples/export/discount_rules.scm](../../examples/export/discount_rules.scm)
- 連携 Issue:
  - [Issue #1349 (到達不能スローパス除去)](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)
  - [Issue #1350 (LIR CFG 簡約)](./1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md)
  - [Issue #1351 (メモリ非使用時の線形メモリ・ヒープ初期化省略)](./1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md)
  - [Issue #1352 (未使用 fregs / flags 除去)](./1352-dce-phase3-unused-fregs-flags-and-live-register-compaction.md)
  - [Issue #1353 (ランタイムヘルパー分岐特化)](./1353-dce-phase3-runtime-helper-specialization-scm-cc-and-return-type-decode.md)
  - [Issue #1354 (Pass 135 不動点反復 DCE)](./1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `tests/backend/test_backend_dce_ratchet.sh`（新規：5 バックエンド出力サイズ・BB 数・禁止シンボルラチェット検証）
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [ci.yml](../../.github/workflows/ci.yml)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1355-dce-phase3-output-size-bb-ratchet`

> （`polish-issue` フェーズで詳細化予定）

1. 代表 5 題材 × 全バックエンドについて、`--dce-output` 有効時の出力バイト数・基本ブロック数・ランタイム関数数・禁止シンボル（例：`(+ 1 1)` における線形メモリ・`fregs`・スローパス等）を計測し、JSON レポート出力＋閾値チェックを行うハーネスを作成する。
2. `build/tests/$@/` 隔離規約（`#1314`）に準拠し、`make test_backend_dce_ratchet` を定義して CI へ常設化する。
3. Playground プレビュー Wasm（`proteus-codegen-preview.wasm`）側の `#!dce=1` 出力についてもサイズ・禁止シンボル回帰を連動検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `make test_backend_dce_ratchet` が全 5 題材 × 全バックエンドでサイズ・BB 数・禁止シンボル上限チェックを 100% PASS すること
- [ ] 意図的な不要ヘルパー参照や中継ブロック混入に対してラチェットが確実に FAIL すること
- [ ] CI に常設化され、`make verify_zero_gauche`、`make lint_sexpr`、`make verify_md_links` がすべて PASS すること
