---
ID: 1190
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-22
ブランチ: fix/1190-fix-pages-deploy-artifact-race-condition
---

# [FIX/CI] GitHub Pages デプロイ失敗（`No artifacts named "github-pages" were found`）の解消 (ID: 1190)

## 1. 概要 / Summary

`develop` ブランチ (`9845d9a`) に対する `Deploy GitHub Pages` ワークフロー実行（run `50914737295` / job `157168286075`）が、`actions/deploy-pages@v5` ステップで以下のエラーにより失敗した。

```text
Fetching artifact metadata for "github-pages" in this workflow run
Found 0 artifact(s)
Error: No artifacts named "github-pages" were found for this workflow run. Ensure artifacts are uploaded with actions/upload-artifact@v4 or later.
```

## 2. 根本原因 / Root Cause

1. `.github/workflows/pages.yml` の `jobs.deploy` 内で、`actions/upload-pages-artifact@v5`（`2026-12-21T22:29:29Z` 完了、artifact ID `17486878212`・`243,685 B` を正常作成済み）の直後に `actions/deploy-pages@v5`（`2026-12-21T22:29:29Z` 開始）を**同一ジョブ内**で連続実行していた。
2. `actions/deploy-pages@v5` の `src/internal/api-client.js` (`getArtifactMetadata`) はリトライなしで `artifactClient.listArtifacts()` を 1 回しか呼び出さないため、GitHub Actions Artifact API の結果整合性（eventual consistency）の遅延に当たると `Found 0 artifact(s)` で失敗する（上流既知問題: `actions/deploy-pages#451`, `#458`）。
3. また、`deploy` ジョブ内でアップロードまで行う構成は、ジョブ再実行時に同名の `github-pages` アーティファクトが重複するリスクも抱えている。

## 3. 修正内容 / Changes

- [.github/workflows/pages.yml](../../../../.github/workflows/pages.yml):
  - トップレベル `permissions:` に `actions: read` を追加し、`deploy` ジョブからアーティファクトメタデータの準備完了をポーリングできるようにした。
  - `jobs.verify`:
    - `Smoke test served site on 127.0.0.1` の確認対象を 5 パスから Playground を含む 10 パス（`/`, `/styles.css`, `/app.js`, `/favicon.svg`, `/404.html`, `/playground.html`, `/playground.js`, `/playground-worker.js`, `/proteus-wasm-host.js`, `/playground-assets/manifest.json`）へ拡張。
    - `Setup Pages`（`actions/configure-pages@v6`）および `Upload Pages artifact`（`actions/upload-pages-artifact@v5`, `path: site`）を `jobs.verify` 末尾へ移動し、検証完了後に 1 回だけアップロードする構成へ分離。
  - `jobs.deploy`（`needs: verify`）:
    - `Checkout repository` / `Setup Pages` / `Upload Pages artifact` を削除。
    - `Deploy to GitHub Pages` の直前に `Wait for github-pages artifact metadata` ステップを追加（`GH_TOKEN` を `env:` 経由で受け取り、`${{ ... }}` のスクリプト本文展開を避けた上で、最大 10 回・3 秒間隔で Artifact API を確認。タイムアウト時は警告出力のうえ `deploy-pages@v5` へフォールスルー）。
- [docs/issues/README.md](../../README.md): 本 Issue #1190 を完了済み一覧へ登録。

## 4. 検証結果 / Verification

- `PyYAML` による構文・権限・ジョブ分離・スクリプト内 `${{ ... }}` 非展開チェック: **PASS**
- 埋め込み Python ブロック 2 箇所の `ast.parse`: **PASS**
- `127.0.0.1` HTTP スモークテスト（`pages.yml` と同一の 10 パス）: **10/10 HTTP 200 PASS**
- `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML files, 4 JS files, 10 required assets, playground manifest verified）
- `python3 scripts/verify_public_claims.py --check`: **PASS**
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: **PASS**（540 file(s), 27 tests, 168 `.sld`, 67 `.scm`）
- `bash .githooks/pre-commit`: **PASS**
- 相対パスのみ使用チェック（絶対ファイルシステムパス不在）: **PASS**
