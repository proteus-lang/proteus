---
ID: 1427
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [BUG/SEC] 共有 GitHub Actions ランナー負荷による `test_wasm_pipeline_parity_e2e` の `hof < 750 ms` Flake 対策 (ID: 1427)

## 1. 概要 / Summary
コミット `0b75d60`（[Issue #1426](./1426-resync-scheme-str-ref-tests-and-contrib-sld.md)）では Wasm・コンパイラコードへ一切変更を加えていないにもかかわらず、GitHub Actions Run [`52894239721`](https://github.com/proteus-lang/proteus/actions/runs/52894239721)（Job 1 Step #13: `Wasm32 & Browser Playground E2E Gates`）が 6m48s（前回 `a18be8a` 成功時 6m06s 比 +12%）で `exit code 2` 失敗した。ローカル再現では `test_wasm_pipeline_parity_e2e`・`test_playground_r7rs_wasm` ともに全 PASS したため、共有ランナー負荷時のタイトなウォールクロック予算（`hof < 750 ms`・2 サンプル最小値）が要因と判断した。

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [test_wasm_pipeline_parity_e2e.sh](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh)
- [x] [ci.yml](../../../../.github/workflows/ci.yml)
- [x] [README.md](../../README.md)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- [`test_wasm_pipeline_parity_e2e.sh`](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh) は `hof` コンパイル時間を 2 サンプル最小値のみで固定 `750 ms` 上限と比較しており、ローカルでも `508–580 ms` 程度であるため、共有 CI ランナーで一時的な V8 / CPU ジッタが発生するとワークフロー全体（下流 3 並列ジョブ含む）が中断される構造だった。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: CI 手動再実行。
* **恒久対策 (Permanent Fix)**:
  1. `hofMs` を 3 サンプル最小値化し、`PROTEUS_HOF_BUDGET_MS`（既定 `750`、正整数 `[100, 5000]` 検証）を導入する。
  2. [`ci.yml`](../../../../.github/workflows/ci.yml) Step #13 で `PROTEUS_HOF_BUDGET_MS=1500` を設定する（`#1198` 前 `2239.58 ms` より十分高速に保ちつつ共有ランナージッタを吸収）。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1427-ci-wasm-hof-budget-jitter-hardening`

1. [`test_wasm_pipeline_parity_e2e.sh`](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh) で 3 サンプル最小値＆`PROTEUS_HOF_BUDGET_MS`（CWE-20 検証付き）を実装。
2. [`ci.yml`](../../../../.github/workflows/ci.yml) Job 1 Step #13 を `PROTEUS_HOF_BUDGET_MS=1500 USE_GOSH=0 make test_wasm_e2e` へ更新。
3. ローカル検証・コミット・`develop` マージ・プッシュ後に全ワークフロー・全 4 ジョブ `success` を確認。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `bash tests/backend/test_wasm_pipeline_parity_e2e.sh`（既定 `750 ms`）および `PROTEUS_HOF_BUDGET_MS=1500` モードが PASS すること
- [x] `bash .githooks/pre-commit` および `make test_quality_gates_parallel` が PASS すること
- [x] プッシュ後の GitHub Actions で全ワークフロー・全 4 ジョブが `success` になること

---

## 7. 実装結果・検証エビデンス
- `test_wasm_pipeline_parity_e2e`（既定 `750 ms` / `PROTEUS_HOF_BUDGET_MS=1500`）: 全 PASS
- `pre-commit`・`test_quality_gates_parallel`: 全 PASS
