---
ID: 1246
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-25
---

# [BUG/SEC] GitHub Actions CI エラー修正: `verify_public_claims.py --check` ハッシュ乖離・`test_r7rs_traceability` 失敗・`pre-commit` ガード強化 (ID: 1246)

## 1. 概要 / Summary
GitHub Actions の 2 つのワークフロージョブ（`pages.yml` および `ci.yml`）が以下の理由で失敗した。

1. **`pages.yml` (`runs/51782243911/job/160084130663`)**: `python3 scripts/verify_public_claims.py --check` が `bin/proteus-boot` の SHA-256 / バイトサイズの乖離を検出し exit 1。
   - `README.md:94`, `SECURITY.md:18`, `site/index.html:350`: 旧ハッシュ `7c7450a790e56ac46745a438fb15cf3a0b6c1ced4ec5efa02a855bdc65ff4f09` が残留。
   - `benchmarks/VERIFIED_MANIFEST.md`: 旧ハッシュおよび旧サイズ `10,872,224 B` が残留。
   - `develop` (`ed4d965`) 上の実ハッシュは `ae6a6f98ceee4459c46bf44576d3628b5f002cb3c01fa6988a114e5e456dc24d` (`10,886,344 B`)、本ブランチ基点 `69d677c` (`feat/1241-gauche-phase-g2-core-91-tu-and-gosh-boot`) 上の実ハッシュは `bff1da1f96b4a15e0daac77c12723e85e17c762ab7d91572020087374ab0e555` (`10,926,352 B`)。
2. **`ci.yml` (`runs/51782243973/job/160084130883`)**: `make test_r7rs_traceability` が `lib/core/wasm_stdlib_shims.scm` の R7RS セクションコメント（`;; §...`）欠落により exit 2。

### 再現手順 / Steps to Reproduce
1. `python3 scripts/verify_public_claims.py --check`
2. `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity test_verify_regression`

### 再現環境 / Environment
- OS / Env: Linux x86_64 / GitHub Actions (`ubuntu-latest`)
- Base commit: `ed4d965` (`origin/develop`) / `69d677c` (`feat/1241-gauche-phase-g2-core-91-tu-and-gosh-boot`)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [README.md](../../../../README.md)（`bin/proteus-boot` SHA-256 同期）
- [x] [SECURITY.md](../../../../SECURITY.md)（`bin/proteus-boot` SHA-256 同期）
- [x] [site/index.html](../../../../site/index.html)（`bin/proteus-boot` SHA-256 同期）
- [x] [benchmarks/VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md)（`bin/proteus-boot` SHA-256・サイズ・コミット同期）
- [x] [lib/core/wasm_stdlib_shims.scm](../../../../lib/core/wasm_stdlib_shims.scm)（`;; §6.2.6 Numerical operations` セクションコメント — `69d677c` で追加済み、維持確認）
- [x] [.githooks/pre-commit](../../../../.githooks/pre-commit)（`verify_public_claims.py --check` および `verify_pages_site.py` ゲート追加）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. `./bootstrap.sh` が `bin/proteus-boot` を再生成・更新した後、`python3 scripts/verify_public_claims.py --sync` を実行しないままコミットされたため、`README.md` / `SECURITY.md` / `site/index.html` / `benchmarks/VERIFIED_MANIFEST.md` のハッシュとバイトサイズがドリフトした。
2. [lib/core/wasm_stdlib_shims.scm](../../../../lib/core/wasm_stdlib_shims.scm)（Issue #1245 で追加）に `test_r7rs_traceability` が必須とする `;; §...` 形式の R7RS セクションコメントが欠落していた。
3. [.githooks/pre-commit](../../../../.githooks/pre-commit) が `verify_public_claims.py --check` と `verify_pages_site.py` を含んでいなかったため、プッシュ前にローカルでドリフトを検出できなかった。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 手動で `python3 scripts/verify_public_claims.py --sync` を実行し、不足コメントを追記する。
* **恒久対策 (Permanent Fix)**: `verify_public_claims.py --sync` による全 4 ファイルの同期に加え、[.githooks/pre-commit](../../../../.githooks/pre-commit) に `verify_public_claims.py --check` および `verify_pages_site.py` を組み込み、GitHub Actions（`ci.yml` / `pages.yml`）とローカル事前検証を一致させる。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1246-fix-ci-public-claims-and-r7rs-traceability`

1. `lib/core/wasm_stdlib_shims.scm` に `;; §6.2.6 Numerical operations` が含まれていることを確認する（`69d677c` で追加済み）。
2. `python3 scripts/verify_public_claims.py --sync` を実行して `README.md` / `SECURITY.md` / `site/index.html` / `benchmarks/VERIFIED_MANIFEST.md` を同期する。
3. `.githooks/pre-commit` に `python3 scripts/verify_public_claims.py --check` と `python3 scripts/verify_pages_site.py` を追加する。
4. GitHub Actions と同一の検証コマンドをすべて実行し、PASS を確認する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity test_verify_regression` が exit 0 で PASS すること
- [x] `python3 scripts/verify_public_claims.py --check` が exit 0 で PASS すること
- [x] `python3 scripts/verify_pages_site.py` が exit 0 で PASS すること
- [x] `bash .githooks/pre-commit`（`verify_public_claims.py --check`・`verify_pages_site.py` 組み込み後）が exit 0 で PASS すること

---

## 7. 検証結果サマリー / Verification Results
- `python3 scripts/verify_public_claims.py --sync`: `README.md`、`SECURITY.md`、`site/index.html`、`benchmarks/VERIFIED_MANIFEST.md` を `bin/proteus-boot` SHA-256 `bff1da1f96b4a15e0daac77c12723e85e17c762ab7d91572020087374ab0e555` / `10,926,352 B` に同期完了。
- `lib/core/wasm_stdlib_shims.scm:8`: `;; §6.2.6 Numerical operations` を確認（`69d677c` にて追加済み）。
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity test_verify_regression`: **100% PASS**（`lint_sexpr` 669 ファイル、`test_lint_sexpr` 27/27、`test_r7rs_traceability` 196 `.sld` + 86 `.scm`、`verify_wasm_stubs_parity` 17+23+3+10、`test_verify_regression` 73/73）。
- `python3 scripts/verify_public_claims.py --check`: **PASS**。
- `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML, 5 JS, 11 required assets）。
- `bash .githooks/pre-commit`（3 段階ゲート）: **PASS**。
