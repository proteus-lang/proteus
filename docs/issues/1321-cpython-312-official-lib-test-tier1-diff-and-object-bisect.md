---
ID: 1321
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] CPython 3.12 公式 Lib/test 検証 Tier 1: sysconfigdata＋最小静的拡張＋コア差動スイートおよび 155 .o オブジェクト二分探索基盤 (ID: 1321)

## 1. 概要 / Summary
Phase P3（[Issue #1259](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md) / [test_cpython_p3_build.sh](../../tests/c99/test_cpython_p3_build.sh)）で実行したのは自前作成の 4 本の差動スクリプトのみであり、CPython 3.12 公式 `Lib/test/test_*.py`（全 406 本）は未実行だった。

本 Issue（**Tier 1**）では Phase P4（動的 `.so` / [Issue #1260](./1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）を待たず、`_sysconfigdata` 生成（`make pybuilddir.txt`）および `Modules/Setup.local` の `*static*` 最小 C 拡張群組み込みにより公式 `python -m test` / `Lib/test` コア群（50〜80 本）を `python_gcc` と差動実行する基盤を構築し、差分発生時に `libpython3.12.a` の 155 個の `.o` を $\lceil \log_2 155 \rceil = 8$ 回の再リンクで犯人 TU 特定するオブジェクト二分探索スクリプトを整備する。

### 先行プローブ実測結果（2026-12-28）
- `make pybuilddir.txt` は `build/cpython312_gcc_p3`・`build/cpython312_proteus` 双方で即座に成功（`_sysconfigdata__linux_x86_64-linux-gnu.py` 生成）。
- 未拡張（31 組み込みモジュール）状態で公式 `Lib/test` 19 本を `-m unittest` 差動実行した結果、**全 19/19 本で `python_gcc` と `python_proteus` の終了コード・サマリーが完全一致**：
  - `test_scope`: 両者 **`OK`**
  - `test_threading_local`: 両者 **`OK (skipped=2)`**
  - 残るエラー要因はいずれも未ビルドの静的 C 拡張モジュール（`math` / `_struct` / `unicodedata` 等）のみ。
  - `test_bool`・`test_list` は `ModuleNotFoundError: No module named '_struct'`、`test_syntax` は `ModuleNotFoundError: No module named 'unicodedata'`、`python -m test` は `import random` → `No module named 'math'` で停止。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [CS-03 CPython 3.12 (C11) コンパイル設計・実証](../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [Issue #1259 (CPython 3.12 Phase P3: コア libpython ＆ python ビルドと基本回帰)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [Issue #1260 (CPython 3.12 Phase P4: 動的拡張 .so・ELF TLS・Computed Goto)](./1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
- 後続 Issue:
  - [Issue #1322 (CPython 3.12 公式 regrtest 検証 Tier 2: 全 406 スイート差動オラクル)](./1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `tests/c99/test_cpython_official_core.sh`（新規：Tier 1 スモーク＆コア差動ハーネス＋JSON/Markdown レポート出力）
- [ ] `scripts/bisect_cpython_objects.sh`（新規：155 `.o` 自動二分探索スクリプト）
- [ ] [test_cpython_p3_build.sh](../../tests/c99/test_cpython_p3_build.sh)
- [ ] [test_c99.mk](../../mk/test_c99.mk)
- [ ] [Makefile](../../Makefile)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1321-cpython-official-lib-test-tier1`

> （`polish-issue` フェーズで詳細化予定）

1. `Modules/Setup.local` の `*static*` 設定で最小 C 拡張群（`math`, `_struct`, `_random`, `binascii`, `_bisect`, `_heapq`, `_json`, `unicodedata`, `select`, `_datetime` 等）と `make pybuilddir.txt` を組み込み、`python_gcc` / `python_proteus` 双方で `python -m test` を起動可能にする。
2. コア公式スイート 50〜80 本（数値・コンテナ・制御フロー・例外・クラス/ディスクリプタ・GC・`threading`・`io`/`codecs`/`re`/`ast`/`collections`/`itertools`/`functools`）を対象に、`-u none --timeout=60 --tempdir=... -j2`＋`systemd-run --scope -p MemoryMax=7500M -p MemorySwapMax=0` 下で差動実行し、`build/cpython312_test_report.json` へ結果を集計する。
3. 日常回帰用 `make test_cpython_official_smoke`（20〜30 本・30〜60 秒）と `make test_cpython_official_core`（50〜80 本）を [test_c99.mk](../../mk/test_c99.mk) に追加する。
4. `gcc=PASS` / `proteus=FAIL`（またはクラッシュ）発生時に `libpython3.12.a` の `.o` を半分ずつ GCC 版へ置換・再リンクして原因 TU を自動特定する `scripts/bisect_cpython_objects.sh` を整備する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `python_proteus` で `make pybuilddir.txt` および最小 `*static*` 拡張群付きビルドが完走し、公式 `python -m test` が起動すること
- [ ] `make test_cpython_official_smoke` および `make test_cpython_official_core` で **`python_gcc` PASS テストに対する `python_proteus` 退行が 0 件** であること（または検出したコンパイラ不具合を修正／別 Issue 化してレポート化すること）
- [ ] `scripts/bisect_cpython_objects.sh` の故障注入自己テスト（意図的 `.o` 差し替えで対象 1 本を特定）が PASS すること
- [ ] `build/cpython312_test_report.json`（PASS/FAIL/SKIP/CRASH・差分一覧）が生成されること
