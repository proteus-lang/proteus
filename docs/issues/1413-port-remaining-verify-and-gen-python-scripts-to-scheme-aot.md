---
ID: 1413
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] pre-commit・CI 検証スクリプト群（scripts/*.py 残り 7 本）の純粋 Scheme / AOT 化による scripts/ 脱 Python 化 (ID: 1413)

## 1. 概要 / Summary
`scripts/gen_stdlib_bundle.py`（[Issue #1412](./1412-port-gen-stdlib-bundle-to-pure-scheme-aot.md)）を除いた `scripts/` 内の残り Python スクリプト 7 本（合計約 2,140 行）を、既存の `lint_sexpr` / `verify_module_headers` / `verify_r7rs_traceability` と同じ純粋 Scheme / AOT バイナリ構成へ段階的に移行し、`pre-commit` および `scripts/` から Python 依存を完全撤廃する。

対象 7 本：
- **最優先（`pre-commit` 必須 3 本）**:
  - `scripts/verify_markdown_links.py`（276L）
  - `scripts/verify_public_claims.py`（328L）
  - `scripts/verify_pages_site.py`（442L）
- **次点（CI・開発検証 4 本）**:
  - `scripts/verify_wasm_stubs_parity.py`（95L）
  - `scripts/verify_backend_opcode_conformance.py`（353L）
  - `scripts/verify_symtab_collisions.py`（374L）
  - `scripts/gen_playground_r7rs_samples.py`（272L）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1412](./1412-port-gen-stdlib-bundle-to-pure-scheme-aot.md)（`gen_stdlib_bundle.py` の先行 Scheme 化）
  - [.githooks/pre-commit](../../.githooks/pre-commit)
  - [.github/workflows/ci.yml](../../.github/workflows/ci.yml)
  - [.github/workflows/pages.yml](../../.github/workflows/pages.yml)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [scripts/verify_markdown_links.py](../../scripts/verify_markdown_links.py)（276L）
- [ ] [scripts/verify_public_claims.py](../../scripts/verify_public_claims.py)（328L）
- [ ] [scripts/verify_pages_site.py](../../scripts/verify_pages_site.py)（442L）
- [ ] [scripts/verify_wasm_stubs_parity.py](../../scripts/verify_wasm_stubs_parity.py)（95L）
- [ ] [scripts/verify_backend_opcode_conformance.py](../../scripts/verify_backend_opcode_conformance.py)（353L）
- [ ] [scripts/verify_symtab_collisions.py](../../scripts/verify_symtab_collisions.py)（374L）
- [ ] [scripts/gen_playground_r7rs_samples.py](../../scripts/gen_playground_r7rs_samples.py)（272L）
- [ ] [tests/compiler/test_verify_markdown_links.py](../../tests/compiler/test_verify_markdown_links.py)
- [ ] [.githooks/pre-commit](../../.githooks/pre-commit)
- [ ] [.github/workflows/ci.yml](../../.github/workflows/ci.yml)
- [ ] [.github/workflows/pages.yml](../../.github/workflows/pages.yml)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [mk/test_suites.mk](../../mk/test_suites.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1413-port-remaining-verify-and-gen-python-scripts-to-scheme-aot`

1. （`/polish-issue` にて 7 本の移行単位・サブフェーズ分割要否・必要に応じた CWE 負例テスト移植範囲を確定する。）
2. **Phase 1**: `pre-commit` で毎回実行される 3 本（`verify_markdown_links`, `verify_public_claims`, `verify_pages_site`）を Scheme AOT 化し、`.githooks/pre-commit` と `.github/workflows/pages.yml` を切替える。
3. **Phase 2**: 残り 4 本（`verify_wasm_stubs_parity`, `verify_backend_opcode_conformance`, `verify_symtab_collisions`, `gen_playground_r7rs_samples`）を Scheme AOT 化し、`scripts/*.py` を全廃する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `scripts/` 配下に `.py` ファイルが残っていないこと（#1412 完了後と合わせて全廃）
- [ ] 既存負例テスト（`--self-test`、`test_verify_markdown_links`、`test_playground_site_e2e` の CSP/XSS/CWE-22 負例等）で 100% パリティを維持すること
- [ ] `bash .githooks/pre-commit` および `.github/workflows/pages.yml` 相当検証が `python3` 非依存で PASS すること
- [ ] `make lint_sexpr`、`make verify_zero_gauche`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）がすべて PASS すること
