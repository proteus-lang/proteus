---
ID: 1429
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [BUG/SEC] CI Job 4（`cross-backend-scheme-dce-export-5way`）の `timeout-minutes: 30` 到達によるキャンセル解消（2 並列ジョブ分割） (ID: 1429)

## 1. 概要 / Summary
GitHub Actions Run [`52898942512`](https://github.com/proteus-lang/proteus/actions/runs/52898942512)（`c9aa853`）において、Jobs 1 / 2 / 3 がすべて **`success`** となり、Job 4（`cross-backend-scheme-dce-export-5way`, Job [`163774177519`](https://github.com/proteus-lang/proteus/actions/runs/52898942512/job/163774177519)）も Step #7（Scheme S0/S1/S15/S2/S3＋Dual-Mode `.sld`）・Step #8（Polyglot F1/F2 & F4）・Step #9（DCE Phase 1/2 & Ratchet）・Step #10 Group 5/6 まで **全アサーション PASS** していたが、合計所要時間が `timeout-minutes: 30` に達して `Terminated` となった。

### ステップ実測時間（Job `163774177519`）
- Setup / Checkout / Seed / Gauche / Build（Steps #1–#6）: `128s`（~2.1m）
- Step #7 `Scheme Backend S0/S1/S15/S2/S3 & Dual-Mode .sld`: `150s`（2.5m）
- Step #8 `Polyglot F1/F2 & F4 Optimization + Shadow Memory`: `601s`（10.0m）
- Step #9 `Multi-Backend DCE Phase 1/2 & Output Ratchet`: `151s`（2.5m）
- Step #10 `Export Packaging, Typed Bindings & Proof-Carrying Attestation`: `~770s`（~12.8m、`Group 5/6` で `30m` 打ち切り）

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [ci.yml](../../../../.github/workflows/ci.yml)
- [x] [README.md](../../README.md)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- 重量スイートである `Polyglot F1/F2/F4`（`~10m`）と `Export Packaging / Typed Bindings (Python/Rust/Go/C++20) / Attestation`（`~13m`）が単一ジョブに同居しており、`timeout-minutes: 30` の枠を物理的に超過していた（テスト失敗ゼロ）。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: タイムアウト値のみの延長。
* **恒久対策 (Permanent Fix)**: [`ci.yml`](../../../../.github/workflows/ci.yml) の Job 4 を 2 つの均衡な並列下流ジョブへ分割する（テスト削除ゼロ、各 `timeout-minutes: 35`・推定 ~17 分、2 倍以上の余裕確保）:
  1. `cross-backend-scheme-polyglot-5way`（Scheme S0/S1/S15/S2/S3 + Dual-Mode `.sld` + Polyglot F1/F2/F4 + 5-Way、推定 ~17m）
  2. `cross-backend-dce-and-export`（DCE Phase 1/2/Ratchet + Packaging/Bindings/Attestation、AArch64/QEMU 非導入、推定 ~17m）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1429-split-ci-job4-prevent-30m-timeout`

1. [`ci.yml`](../../../../.github/workflows/ci.yml) の `cross-backend-scheme-dce-export-5way` を `cross-backend-scheme-polyglot-5way` と `cross-backend-dce-and-export` の 2 ジョブへ分割（両ジョブ `timeout-minutes: 35`・SHA-256 検証済み Gauche・`GIT_DEFAULT_HASH: sha256` 維持）。
2. `lint_dockerfile.sh`・`pre-commit`・`test_quality_gates_parallel` で検証し、コミット・マージ・プッシュ後に全 5 ジョブ `success` を確認。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] [`ci.yml`](../../../../.github/workflows/ci.yml) のテストカバレッジが一切削減されず 2 並列ジョブへ分割されていること
- [x] `bash scripts/lint_dockerfile.sh`・`bash .githooks/pre-commit`・`make test_quality_gates_parallel` がすべて PASS すること
- [x] プッシュ後の GitHub Actions で全ワークフロー・全 5 ジョブが `success` になること

---

## 7. 実装結果・検証エビデンス
- `lint_dockerfile.sh`: YAML 構文・全ジョブ `timeout-minutes` 検証 PASS
- `pre-commit`・`test_quality_gates_parallel`: 全 PASS
