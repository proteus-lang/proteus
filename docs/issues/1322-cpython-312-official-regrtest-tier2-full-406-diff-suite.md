---
ID: 1322
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] CPython 3.12 公式 regrtest 検証 Tier 2: 動的 .so フルビルド（make build_all）および全 406 スイート GCC 差動オラクル (ID: 1322)

## 1. 概要 / Summary
[Issue #1260 (Phase P4)](./1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)（`-fPIC` ELF TLS・`--with-computed-gotos`・動的 `.so` 拡張）および [Issue #1321 (Tier 1)](./1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md) の完了後、CPython 3.12.12 の標準動的拡張 `.so` 全体（`make build_all`：`_socket`, `zlib`, `_sha2`/`_md5`, `_csv`, `_ctypes`, `_testcapi` 等）を `bin/proteus-cc` でビルドし、公式 `python -m test`（`libregrtest`）**全 406 スイート** を `python_gcc` との差動オラクルで検証する（**Tier 2**）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [CS-03 CPython 3.12 (C11) コンパイル設計・実証](../case_studies/CS-03-cpython_312_c11_compilation.md)
- 前提 Issue:
  - [Issue #1260 (CPython 3.12 Phase P4: 動的拡張 .so・ELF TLS・Computed Goto)](./1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
  - [Issue #1321 (CPython 3.12 公式 Lib/test 検証 Tier 1: コア差動＆オブジェクト二分探索)](./1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `tests/c99/test_cpython_official_full.sh`（新規：全 406 スイート差動実行＆集計ハーネス）
- [ ] [test_c99.mk](../../mk/test_c99.mk)（`test_cpython_official_full` ターゲット追加）
- [ ] [Makefile](../../Makefile)
- [ ] [CS-03 CPython 3.12 設計書](../case_studies/CS-03-cpython_312_c11_compilation.md)（公式テスト結果記録）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1322-cpython-official-regrtest-tier2`

> （`polish-issue` フェーズで詳細化予定）

1. Phase P4 成果物（`--with-computed-gotos`・動的 `.so` 全拡張・0 `TEXTREL`）を `make build_all` で構築する。
2. 公式 `python -m test -u none --timeout=60 --tempdir=... -j2` を `systemd-run --scope -p MemoryMax=7500M -p MemorySwapMax=0` 下で `python_gcc` / `python_proteus` 双方実行し、結果差分を `build/cpython312_full_test_report.json` および Markdown サマリーへ出力する。
3. 検出した差分は [Issue #1321](./1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md) の `scripts/bisect_cpython_objects.sh` で原因 TU を特定し、環境依存スキップとコンパイラ欠陥を分離して追跡する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `python_proteus` の `make build_all`（動的拡張 `.so` 含む）が完走すること
- [ ] `make test_cpython_official_full` で公式全 406 スイートの `python_gcc` vs `python_proteus` 差動レポート（PASS/FAIL/SKIP/CRASH）が生成・記録されること
- [ ] `python_gcc` で PASS したテストに対する未解決コンパイラ退行が 0 件（または原因特定済み追跡 Issue 化完了）であること
- [ ] 結果が [CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md) に記録されること
