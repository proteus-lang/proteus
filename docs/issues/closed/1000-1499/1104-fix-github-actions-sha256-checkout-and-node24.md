# Issue #1104: GitHub Actions の SHA-256 リポジトリ Checkout エラー修正および Node 24 アクション刷新

- **ID**: 1104
- **ステータス**: Closed
- **タイプ**: Fix / CI-CD
- **担当**: IT Service Manager / Project Manager
- **対象ファイル**:
  - `.github/workflows/ci.yml`
  - `.github/workflows/os_matrix.yml`
  - `.github/workflows/pages.yml`
- **ブランチ**: `develop`

## 1. 背景と原因

GitHub Actions 実行時（Run `49110852411`, `49110852245`, `49110852237`）に全ワークフローの Checkout ステップが `fatal: couldn't find remote ref edcbeb11...`（exit code 128）で失敗した。

`proteus-lang/proteus` リポジトリが **Git SHA-256 オブジェクト形式** (`object-format=sha256`) で運用されているのに対し、旧 `actions/checkout@v4` が既定の SHA-1 形式でローカル初期化してフェッチを行っていたため `mismatched algorithms: client sha1; server sha256` が発生していた。

## 2. 修正内容

1. [`.github/workflows/ci.yml`](../../../.github/workflows/ci.yml):
   - `actions/checkout@v4` → `actions/checkout@v7`（Node.js 24 対応、`GIT_DEFAULT_HASH: sha256` 設定）
   - `actions/upload-artifact@v4` → `actions/upload-artifact@v7`
2. [`.github/workflows/os_matrix.yml`](../../../.github/workflows/os_matrix.yml):
   - `actions/checkout@v4` → `actions/checkout@v7`（`GIT_DEFAULT_HASH: sha256` 設定）
3. [`.github/workflows/pages.yml`](../../../.github/workflows/pages.yml):
   - `verify` / `deploy` 両ジョブの `actions/checkout@v4` → `actions/checkout@v7`（`GIT_DEFAULT_HASH: sha256` 設定）
   - `actions/configure-pages@v5` → `@v6`、`actions/upload-pages-artifact@v3` → `@v5`、`actions/deploy-pages@v4` → `@v5`

## 3. 完了条件 (Definition of Done)

- [x] 3 本の `.github/workflows/*.yml` が `PyYAML` で検証済み（全チェックアウト `actions/checkout@v7` + `GIT_DEFAULT_HASH: sha256`）
- [x] `make verify_pages verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` PASS
- [x] `bash .githooks/pre-commit` PASS
- [x] `docs/issues/README.md` および `docs/issues/closed/1000-1499/` へのクローズ・コミット完了
