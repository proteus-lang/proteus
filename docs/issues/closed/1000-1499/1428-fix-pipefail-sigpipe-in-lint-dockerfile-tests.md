---
ID: 1428
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [BUG/SEC] CI `test_lint_dockerfile` で `set -euo pipefail` + `printf | grep -qE` が `Broken pipe`（SIGPIPE 141）を起こす問題の修正 (ID: 1428)

## 1. 概要 / Summary
GitHub Actions Run [`52896994742`](https://github.com/proteus-lang/proteus/actions/runs/52896994742) / Job [`163762420825`](https://github.com/proteus-lang/proteus/actions/runs/52896994742/job/163762420825)（`67d1a13`）で `USE_GOSH=0 bash .githooks/pre-commit` の `test_lint_dockerfile` が以下の競合で失敗した:

```
tests/compiler/test_lint_dockerfile.sh: line 47: printf: write error: Broken pipe
  [FAIL] rejects SC3045 (read -d) (missing pattern 'SC3045' in output):
```

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [test_lint_dockerfile.sh](../../../../tests/compiler/test_lint_dockerfile.sh)
- [x] [lint_dockerfile.sh](../../../../scripts/lint_dockerfile.sh)
- [x] [README.md](../../README.md)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- [`test_lint_dockerfile.sh`](../../../../tests/compiler/test_lint_dockerfile.sh) および [`lint_dockerfile.sh`](../../../../scripts/lint_dockerfile.sh) は `#!/usr/bin/env bash` かつ `set -euo pipefail` で動作する。
- `printf '%s\n' "${out}" | grep -qE "${pattern}"` では `grep -qE` が 1 行目で一致して即パイプを閉じるため、`printf` が SIGPIPE（終了コード 141、`Broken pipe`）を受けて `pipefail` により条件式全体が偽となるレース条件が発生していた。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: CI 手動再実行。
* **恒久対策 (Permanent Fix)**: Bash スクリプトである [`test_lint_dockerfile.sh`](../../../../tests/compiler/test_lint_dockerfile.sh):47 および [`lint_dockerfile.sh`](../../../../scripts/lint_dockerfile.sh):169/175/265 の `printf ... | grep -q` を Bash here-string（`grep -q <<< ...`）へ置換し、SIGPIPE レースを完全に排除する（[`Dockerfile`](../../../../Dockerfile) は POSIX `sh` 準拠のまま無変更）。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1428-fix-pipefail-sigpipe-in-lint-dockerfile-tests`

1. [`test_lint_dockerfile.sh`](../../../../tests/compiler/test_lint_dockerfile.sh):47 と [`lint_dockerfile.sh`](../../../../scripts/lint_dockerfile.sh):169/175/265 を `grep -q <<< ...` へ置換。
2. 5 回連続実行＋`pre-commit`＋`test_quality_gates_parallel` で検証し、コミット・マージ・プッシュ後に GitHub Actions 全ジョブ `success` を確認する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `test_lint_dockerfile.sh` 5 回連続実行および `scripts/lint_dockerfile.sh` が PASS すること
- [x] `bash .githooks/pre-commit` および `make test_quality_gates_parallel` が PASS すること
- [x] プッシュ後の GitHub Actions で全ワークフロー・全 4 ジョブが `success` になること

---

## 7. 実装結果・検証エビデンス
- `5x bash tests/compiler/test_lint_dockerfile.sh`: 全 PASS（SIGPIPE 0 件）
- `bash .githooks/pre-commit`・`make test_quality_gates_parallel`: 全 PASS
