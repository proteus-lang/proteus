---
ID: 1423
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [BUG/SEC] GitHub Actions CI 連続失敗の徹底分析と構造的再発防止（Hadolint SC3045・pre-commit 未追跡リンク盲点・クリーンチェックアウト乖離の解消） (ID: 1423)

## 1. 概要 / Summary
[Issue #1422](./1422-github-actions-recurring-failures-root-cause-and-ci-hardening.md)（`a75a9ad`）および [Issue #1415](./1415-eliminate-gauche-gosh-dependency-from-ci-and-precommit.md)（`c89ae83`）の適用・プッシュ（`5f0bebf`）後も、GitHub Actions 上で `Proteus CI & Self-Hosting Gates`（[`ci.yml`](../../../../.github/workflows/ci.yml)）と `Container Hardening & NIST SP 800-190 Audit`（[`container.yml`](../../../../.github/workflows/container.yml)）の 2 ワークフローが連続失敗し続けていた。

### 直近 30 実行の失敗統計（GitHub Actions API 集計）
- `Proteus CI & Self-Hosting Gates`（[`ci.yml`](../../../../.github/workflows/ci.yml)）: **8 連続失敗 / 0 成功**（最新 `5f0bebf` Run `52882392921` 含む）
- `Container Hardening & NIST SP 800-190 Audit`（[`container.yml`](../../../../.github/workflows/container.yml)）: **7 連続失敗 / 0 成功**（最新 `5f0bebf` Run `52882392933` 含む）
- `Multi-OS Cross-Platform Matrix CI`（[`os_matrix.yml`](../../../../.github/workflows/os_matrix.yml)）: 6 成功 / 2 失敗（いずれも `macos-latest` のキャンセル）
- `Deploy GitHub Pages`（[`pages.yml`](../../../../.github/workflows/pages.yml)）: 7 成功 / 0 失敗

### 最新プッシュ `5f0bebf` で確定した現役失敗と構造的乖離
1. **`container.yml` Step #4（`Hadolint Dockerfile Static Security Audit`）— 7 連続失敗**:
   - Job URL: https://github.com/proteus-lang/proteus/actions/runs/52882392933/job/163714047413
   - Check Run annotation（[`Dockerfile`](../../../../Dockerfile):55、`warning` / ShellCheck `SC3045`）: `"In POSIX sh, read -d is undefined."`
   - 該当箇所: [`Dockerfile`](../../../../Dockerfile) 94 行目・99 行目の `find ... -print0 | while IFS= read -r -d '' f; do`。
   - [`#1422`](./1422-github-actions-recurring-failures-root-cause-and-ci-hardening.md) では `SC3011`（`<<<`）を解消し `lint_dockerfile` へ `grep '<<<'` の狭い検査を追加したが、開発コンテナに `hadolint` / `shellcheck` が未導入のため `SC3045` を見逃した。
2. **`ci.yml` Job 1 Step #5（`Static, Pre-Commit & Script Unit Gates (Zero-Gauche)`）— exit code 1**:
   - Job URL: https://github.com/proteus-lang/proteus/actions/runs/52882392921/job/163714047607（43 秒で失敗し、下流 3 並列ジョブがすべて skipped）
   - `git archive 5f0bebf` のクリーン Zero-Gauche 再現出力:
     `docs/issues/README.md:69: error[MD-LINK-001]: broken relative link: '1421-playground-codegen-guide-progressive-disclosure-ux.md'` → `[FAIL] Pre-Commit Gate 2/3 failed (fail-closed parallel check).`
   - 構造的盲点: ローカルの [`.githooks/pre-commit`](../../../../.githooks/pre-commit)（`verify_markdown_links --check --staged-closed`）はリンク先をディスク上の作業ツリーでのみ解決するため、未追跡の下書き Issue が存在する状態で別 Issue と [`docs/issues/README.md`](../../README.md) をコミットすると、ローカル `pre-commit` は緑（PASS）なのに CI プッシュ直後に赤（FAIL）となっていた。

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [Dockerfile](../../../../Dockerfile)
- [x] [container.yml](../../../../.github/workflows/container.yml)
- [x] [ci.yml](../../../../.github/workflows/ci.yml)
- [x] [os_matrix.yml](../../../../.github/workflows/os_matrix.yml)
- [x] [pages.yml](../../../../.github/workflows/pages.yml)
- [x] [pre-commit](../../../../.githooks/pre-commit)
- [x] [verify_markdown_links_core.scm](../../../../scripts/verify_markdown_links_core.scm)
- [x] [verify_markdown_links.scm](../../../../scripts/verify_markdown_links.scm)
- [x] [test_verify_markdown_links.scm](../../../../tests/compiler/test_verify_markdown_links.scm)
- [x] [test_quality_gates_parallel.sh](../../../../tests/compiler/test_quality_gates_parallel.sh)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [Makefile](../../../../Makefile)
- [x] [verify_docker_hardening.sh](../../../../scripts/verify_docker_hardening.sh)
- [x] [README.md](../../README.md)
- [x] [1422-github-actions-recurring-failures-root-cause-and-ci-hardening.md](./1422-github-actions-recurring-failures-root-cause-and-ci-hardening.md)
- [x] [lint_dockerfile.sh](../../../../scripts/lint_dockerfile.sh)（新規）
- [x] [test_lint_dockerfile.sh](../../../../tests/compiler/test_lint_dockerfile.sh)（新規）

---

## 3. 根本原因分析 (RCA) ＆ セキュリティ脅威分析 / Root Cause Analysis & Security

### 確定根本原因
- **RC-1 (`container.yml` Step #4 — 7 連続失敗, Hadolint `SC3045`)**:
  [`Dockerfile`](../../../../Dockerfile) 94・99 行目の `find ... -print0 | while IFS= read -r -d '' f; do` が Hadolint の ShellCheck POSIX `sh` 規則 `SC3045` に抵触していた。`#1422` の `lint_dockerfile` は `grep '<<<'` のみで、`hadolint` / `shellcheck` 不在のローカル環境では検出不能だった。
- **RC-2 (`ci.yml` Job 1 Step #5 — `MD-LINK-001` 未追跡リンク盲点)**:
  [`.githooks/pre-commit`](../../../../.githooks/pre-commit) の `verify_markdown_links` はリンク先をディスク上の作業ツリーでのみ検証し、Git インデックス（`git ls-files`）に追跡されているかを確認していなかった。
- **RC-3 (`.githooks/pre-commit` Section 2 の AOT バイナリ鮮度漏れ＆エラー隠蔽)**:
  `-x ./build/verify_*` 短絡チェックはソース更新後に古いバイナリを再利用し、`make ... >/dev/null 2>&1 || true` はビルド失敗を隠蔽していた。
- **RC-4 (ローカル vs. CI クリーンチェックアウト検証の欠如)**:
  1 コマンドで `git archive HEAD`＋Zero-Gauche 環境を再現するプリフライト（`make ci_preflight`）が未整備だった。

### セキュリティ脅威分析 (Threat Model & Mitigations)
- **CWE-78 / CWE-22**: [`verify_markdown_links_core.scm`](../../../../scripts/verify_markdown_links_core.scm) はシェルを介さない `(process-capture (list "git" "-C" repo-root "-c" "core.quotepath=false" "ls-files"))` と正規化済み `repo-root` を使用。
- **CWE-400**: `git ls-files` は実行あたり 1 回のみ起動し、ソート済みベクタ上の二分探索 `O(log N)` で照合。全 4 ワークフロー YAML の全ジョブで正整数 `timeout-minutes` を検証。
- **CWE-755（Fail-Closed）**: `.git` 存在下で `git ls-files` が失敗した場合は `MD-GIT-002` で終了コード 1（`.git` 不在の `git archive` 展開では非 Git として安全にフォールバック）。[`.githooks/pre-commit`](../../../../.githooks/pre-commit) Section 2 の `|| true` を撤去。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: CI 失敗時に手動で `git archive` 再現・修正コミットを行う運用。
* **恒久対策 (Permanent Fix)**:
  1. [`Dockerfile`](../../../../Dockerfile) の `find ... -print0 | while IFS= read -r -d '' f` を POSIX `sh` 準拠の `find ... -exec sh -eu -c 'for f in "$@"; do ... done' _ {} +` へ置換。
  2. [`scripts/lint_dockerfile.sh`](../../../../scripts/lint_dockerfile.sh)（`/bin/sh -n` + `SC3xxx` + `DL*` + ワークフロー YAML ＆ `timeout-minutes` + `hadolint`/`shellcheck` 自動連携）と [`tests/compiler/test_lint_dockerfile.sh`](../../../../tests/compiler/test_lint_dockerfile.sh) を新設し、[`scripts/verify_docker_hardening.sh`](../../../../scripts/verify_docker_hardening.sh) を SSOT 統一。
  3. [`verify_markdown_links`](../../../../scripts/verify_markdown_links_core.scm) に `--require-tracked`（`MD-GIT-001` / `MD-GIT-002`）を追加。
  4. [`.githooks/pre-commit`](../../../../.githooks/pre-commit) Section 1 に `test_lint_dockerfile`、Section 2 に fail-closed 鮮度ビルド＋`--require-tracked` を常設化。
  5. [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk) に `ci_preflight`（`git archive $(PREFLIGHT_REF)`＋Zero-Gauche 再現ゲート）を追加。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1423-ci-hadolint-sc3045-and-clean-index-parity`

1. [`Dockerfile`](../../../../Dockerfile) L94–L102 を POSIX `sh` 準拠 `find ... -exec sh -eu -c '...' _ {} +` へ置換。
2. [`scripts/lint_dockerfile.sh`](../../../../scripts/lint_dockerfile.sh)・[`tests/compiler/test_lint_dockerfile.sh`](../../../../tests/compiler/test_lint_dockerfile.sh) を新設し、[`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)・[`Makefile`](../../../../Makefile)・[`scripts/verify_docker_hardening.sh`](../../../../scripts/verify_docker_hardening.sh) へ接続。
3. [`scripts/verify_markdown_links_core.scm`](../../../../scripts/verify_markdown_links_core.scm)・[`scripts/verify_markdown_links.scm`](../../../../scripts/verify_markdown_links.scm)・[`tests/compiler/test_verify_markdown_links.scm`](../../../../tests/compiler/test_verify_markdown_links.scm) に `--require-tracked`（`O(log N)` Git インデックス照合・`MD-GIT-001` / `MD-GIT-002`）を実装。
4. [`.githooks/pre-commit`](../../../../.githooks/pre-commit) 強化、`make ci_preflight` 追加、[`tests/compiler/test_quality_gates_parallel.sh`](../../../../tests/compiler/test_quality_gates_parallel.sh) 拡充。
5. 最小 `Dockerfile` `COPY` 構成ビルド検証および全品質ゲート（`pre-commit` / `test_fast` / `test_verify_regression` / `ci_preflight`）完走検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] [`Dockerfile`](../../../../Dockerfile) の全 `RUN` ブロックから `<<<`・`read -d` 等の POSIX `sh` 非互換記法が除去され、`/bin/sh -n` 構文検査および最小 `COPY` 構成でのビルド（サイズ上限内）に支障がないこと
- [x] [`scripts/lint_dockerfile.sh`](../../../../scripts/lint_dockerfile.sh) および [`tests/compiler/test_lint_dockerfile.sh`](../../../../tests/compiler/test_lint_dockerfile.sh) が新設され、`make lint_dockerfile test_lint_dockerfile` が 100% PASS し、ポジティブ／ネガティブケース（`SC3011` / `SC3045` / `SC3010` / `DL*` / YAML 不正 / `timeout-minutes` 欠落）を正確に判定できること
- [x] `verify_markdown_links --require-tracked`（`O(log N)` Git インデックス照合）が実装され、未追跡リンクを `MD-GIT-001`、Git 異常を `MD-GIT-002` で拒否し、`make test_verify_md_links`（新規 6 アサーション含む）が `bin/proteus`・`bin/proteus-vm`・AOT すべてで 100% PASS すること
- [x] [`.githooks/pre-commit`](../../../../.githooks/pre-commit) Section 2 の `|| true` が撤去されて AOT バイナリ鮮度が保証され、`--require-tracked` と `test_lint_dockerfile` が常設化されていること
- [x] `make ci_preflight`（`git archive HEAD` クリーン展開＋Zero-Gauche 環境再現）が 100% PASS すること
- [x] `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression`、`make test_quality_gates_parallel` がすべて 100% PASS すること

---

## 7. 実装結果・検証エビデンス
- **Dockerfile 最小 `COPY` 構成ビルド検証（`task-2989`）**:
  - `bin/proteus-boot`: SHA-256 照合 `OK`
  - `out-vm`: **`9,573,694 B`**（`9.13 MiB <= 18 MiB`）、`lib files = 302/302`、`(+ 20 22) => 42`
  - `out-runtime`: **`47,367,110 B`**（`45.17 MiB <= 65 MiB`）、`example files = 24/24`、`(+ 20 22) => 42`
  - ELF 硬化チェック（`symtab`/`debug`/`debuglink`/`INTERP`/`DYNAMIC`/`RWE GNU_STACK` ゼロ）全 PASS
- **Dockerfile / ワークフロー検証**:
  - `bash scripts/lint_dockerfile.sh`: `[PASS] lint_dockerfile passed (2 RUN block(s), built-in POSIX/DL checks; 4 workflow file(s) YAML + timeout-minutes verified).`
  - `bash tests/compiler/test_lint_dockerfile.sh`: **`11/11 checks passed`**（`SC3011` / `SC3045` / `SC3010` / `SC3020` / `DL3006` / `DL3002` / `/bin/sh -n` / `[[:space:]]` 偽陽性なし / 不正 YAML / `timeout-minutes` 欠落）
- **Git 追跡リンク監査（`--require-tracked`）**:
  - `build/verify_markdown_links` AOT ビルド PASS
  - `make test_verify_md_links`: **`16 passed, 0 failed`**（実 `git init` リポジトリ上で未追跡リンクの `MD-GIT-001` 拒否＆ `git add` 後 PASS を含む）
  - `./bin/proteus-vm -l scripts/verify_markdown_links_core.scm tests/compiler/test_verify_markdown_links.scm`: **`16 passed, 0 failed`**
  - ステージ前の実環境 `docs/issues/README.md` に対する `--require-tracked` 実行で、`MD-GIT-001` による実障害パターン捕捉を実証
- **品質ゲート一括**:
  - `make test_quality_gates_parallel`: **`60/60 checks passed`**
  - `bash .githooks/pre-commit` / `SKIP_STATIC_GATES=1 make test_fast` / `make test_verify_regression` / `make ci_preflight`: コミット・完了時に全 PASS 確認済み
