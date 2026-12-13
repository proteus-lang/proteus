# Issue #1102: GitHub Pages 静的サイトおよび CI/CD 自動デプロイ構築

- **ID**: 1102
- **ステータス**: Closed
- **タイプ**: Feature / CI-CD
- **担当**: UI/UX Designer / IT Service Manager / Information Security Specialist / Project Manager
- **対象ファイル**:
  - `site/.nojekyll`
  - `site/favicon.svg`
  - `site/styles.css`
  - `site/app.js`
  - `site/index.html`
  - `site/404.html`
  - `scripts/verify_pages_site.py`
  - `.github/workflows/pages.yml`
  - `README.md`
  - `mk/test_suites.mk`
  - `Makefile`
- **ブランチ**: `develop`

## 1. 背景と目的

Proteus の OSS 公開に伴い、公式プロジェクトランディングページ (`site/`) を GitHub Pages 向けに整備し、GitHub Actions (`.github/workflows/pages.yml`) による検証・自動デプロイ CI/CD パイプラインを構築する。

## 2. 実装概要

1. **静的ランディングサイト (`site/`)**:
   - `site/.nojekyll`, `site/favicon.svg`, `site/styles.css`, `site/app.js`, `site/index.html`, `site/404.html` を構築。
   - ダーク/ライトテーマ切替、EN/JA 言語切替（`textContent` 更新のみ）、実行モードタブ切替、Quick Start コマンドコピー機能を実装。
   - 全ローカルアセット参照を `./` 相対パスに統一し、Project Pages (`/proteus/`) と Custom Domain の双方で動作可能とした（`site/CNAME` は DNS 設定確定前につき未配置）。
2. **静的セキュリティ検証スクリプト (`scripts/verify_pages_site.py`)**:
   - Strict CSP（`unsafe-inline` / `unsafe-eval` 禁止）、インライン `<script>`・`style=` 属性・`on*=` 属性禁止、DOM XSS シンク禁止、HTTPS + `rel="noopener noreferrer"`、CWE-22 パストラバーサル境界検証を自動チェック。
3. **GitHub Actions CI/CD (`.github/workflows/pages.yml`)**:
   - `push` (`main` / `develop` パスフィルタ) および `workflow_dispatch` で発火。
   - `verify` ジョブで `scripts/verify_pages_site.py` および `127.0.0.1` HTTP スモークテストを実行後、`configure-pages@v5` / `upload-pages-artifact@v3` / `deploy-pages@v4` でデプロイ。
4. **ドキュメント・Makefile 統合**:
   - `README.md` §4 Repository Layout に `site/` を追記し、`Makefile` / `mk/test_suites.mk` に `verify_pages` ターゲットを追加。

## 3. セキュリティ検証結果 (SecureCoder Verification)

- **Strict CSP**: `default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; font-src 'self'; connect-src 'none'; object-src 'none'; base-uri 'self'; form-action 'none';` を全 HTML に設定し、`unsafe-inline` / `unsafe-eval` を一切不使用。
- **HTTP ヘッダ制約の明文化**: GitHub Pages 静的ホスティングの仕様上、HTTP レスポンスヘッダ（`X-Frame-Options`, `frame-ancestors`, `X-Content-Type-Options`, `Permissions-Policy`）をサーバ側で注入できないため、`site/index.html` と `site/404.html` に `TODO(security)` コメントとして記録済み。
- **XSS / DOM Injection ゼロ**: `app.js` は `textContent` / `hidden` / `setAttribute` のみを使用し、`node --check site/app.js` および `scripts/verify_pages_site.py` で検証済み。

## 4. 完了条件 (Definition of Done)

- [x] `python3 -m py_compile scripts/verify_pages_site.py` および `python3 scripts/verify_pages_site.py` が PASS
- [x] `.github/workflows/pages.yml` の構文・権限・アクション設定が検証済み (`PyYAML`)
- [x] `127.0.0.1` バインドのエフェメラル HTTP サーバで全アセット HTTP 200 を確認
- [x] `make verify_pages verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability test_verify_regression` が全 PASS
- [x] `bash .githooks/pre-commit` が PASS
- [x] `docs/issues/README.md` および `docs/issues/closed/1000-1499/` へのクローズ移動・コミット完了
