---
ID: 1322
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] CPython 3.12 公式 regrtest 検証 Tier 2: 動的 .so フルビルド（make build_all）および全 406 スイート GCC 差動オラクル (ID: 1322)

## 1. 概要 / Summary
[Issue #1260 (Phase P4)](./closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)（`-fPIC` ELF TLS・`--with-computed-gotos`・動的 `.so` 拡張）および [Issue #1321 (Tier 1)](./closed/1000-1499/1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md)（公式差動ハーネス＋オブジェクト二分探索）の完了後、CPython 3.12.12 の標準動的拡張 `.so` 全体（`make build_all`：`sharedmods` + `checksharedmods` + `Programs/_testembed`）を `bin/proteus-cc` でフルビルドし、公式 `Lib/test`（`libregrtest`）**全 406 スイート**を `python_gcc` との差動オラクルで網羅検証する（**Tier 2**）。

### セキュリティ・安定性・運用設計
- **リソース制限（CWE-400）**: 全 406 スイートの実行はメモリ・CPU 負荷が大きいため、`systemd-run --quiet --scope -p MemoryMax=7500M -p MemorySwapMax=0`・`-j2`・個別テスト `--timeout=60`・隔離 `--tempdir` で実行し、ハング／暴走テストによる全体停止を防止する。
- **決定論的隔離**: `-u none`（ネットワーク・外部リソース無効）に加え、決定論的なテスト順序・再試行 1 回（フレーキー環境依存テストの誤検知分離：`gcc` 側も同一条件で再実行）により、真のコンパイラ退行のみを高精度に抽出する。
- **0 `TEXTREL` 全数監査**: `make build_all` で生成された全 `build/lib.linux-x86_64-3.12/*.cpython-*.so` に対して `readelf -d` で `TEXTREL` 0 件と未解決シンボル 0 件（`checksharedmods` 通過）を機械検証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [CS-03 CPython 3.12 (C11) コンパイル実証](../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [DSN-33-41 継続的性能評価・ベンチマーク ＆ サイズ／RSS 回帰監視基盤設計書](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
- 前提 Issue:
  - [Issue #1260 (CPython 3.12 Phase P4: 動的拡張 .so・ELF TLS・Computed Goto)](./closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
  - [Issue #1321 (CPython 3.12 公式 Lib/test 検証 Tier 1: コア差動＆オブジェクト二分探索)](./closed/1000-1499/1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `tests/c99/test_cpython_official_full.sh`（新規：全 406 スイート差動オラクル・フレーキー再試行・自動二分探索連携・JSON/Markdown レポート生成）
- [ ] [test_c99.mk](../../mk/test_c99.mk)（`test_cpython_official_full` ターゲット追加）
- [ ] [Makefile](../../Makefile)（`.PHONY` 登録）
- [ ] [CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md)（全 406 スイート公式テスト結果・動的 `.so` 一覧・性能比較記録）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1322-cpython-official-regrtest-tier2`

### Step 1: `make build_all` フルビルド ＆ 全動的拡張 `.so` 監査
1. 独立ビルドディレクトリ `build/cpython312_gcc_tier2`・`build/cpython312_proteus_tier2` にて、`--with-computed-gotos --without-ensurepip`（`--disable-test-modules` 解除で `_testcapi` 等も検証可能とするか、外部ライブラリ有無に応じて明示記録）で `make -j2 build_all` を実行する。
2. 生成された全 `*.cpython-312-*.so` の一覧を GCC ビルドと突合し、以下を自動検査する：
   - ビルド成功した `.so` 本数が `python_gcc` と一致すること（ホストにヘッダ不在で GCC もスキップした拡張は除外）。
   - 全 `.so` で `readelf -d | grep TEXTREL` が **0 件** であること。
   - `make checksharedmods` および `Programs/_testembed` が両ビルドで一致通過すること。

### Step 2: 全 406 スイート GCC 差動オラクル（`tests/c99/test_cpython_official_full.sh`）
1. `python_gcc -m test --list-tests` から全公式スイート一覧（406 本）を取得し、分割バッチ（例：20〜40 本単位、進捗チェックポイント保存により途中再開可能 `--resume`）で `python_gcc` / `python_proteus` 双方を実行する。
2. 実行パラメータ：`-B -m test -u none --timeout=60 --tempdir=<isolated> -j2`（`systemd-run` メモリ上限 7500M 下）。
3. 結果分類マトリクス：
   - `MATCH_PASS`（両方 PASS）
   - `MATCH_SKIP`（両方 SKIP：環境依存・権限・外部リソース等）
   - `MATCH_FAIL`（両方同一失敗：コンテナ環境要因等）
   - `FLAKY_ENV`（再試行で両者の挙動が揺れるタイミング依存テスト）
   - `COMPILER_REGRESSION`（`gcc=PASS` かつ `proteus=FAIL|CRASH|TIMEOUT`、再試行でも再現）
4. `COMPILER_REGRESSION` が検出されたテストに対し、`--auto-bisect` オプション有効時は [Issue #1321](./closed/1000-1499/1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md) の `scripts/bisect_cpython_objects.sh`（および `.so` 拡張差し替え二分探索）を自動起動し、犯人 TU / `.so` をレポートへ記録する。

### Step 3: レポート生成・原因仕分け ＆ `CS-03` 反映
1. `build/cpython312_full_test_report.json` および `build/cpython312_full_test_summary.md` を生成する（総数・一致率・`MATCH_PASS`/`MATCH_SKIP`/`COMPILER_REGRESSION` 内訳・`.so` ビルド本数・総所要時間）。
2. `COMPILER_REGRESSION` は原因 TU を特定して本 Issue 内で修正、または最小再現付きで独立 Bug Issue 起票し、未追跡の黒箱失敗を 0 件にする。
3. 最終結果を [CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md) へ記録し、[test_c99.mk](../../mk/test_c99.mk) へ `make test_cpython_official_full` を登録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `python_proteus` の `make build_all`（`sharedmods`・`checksharedmods`・`Programs/_testembed` 含む）が完走し、全動的拡張 `.so` が 0 `TEXTREL` で GCC 版と同一モジュール集合をビルドできること
- [ ] `make test_cpython_official_full` が全 406 スイートを完走し、`build/cpython312_full_test_report.json` とサマリー Markdown を生成すること
- [ ] `COMPILER_REGRESSION`（`gcc=PASS` に対する `proteus` 退行）が **0 件** であること（または二分探索で全件原因特定＋修正／個別 Bug Issue 化が完了していること）
- [ ] 全 406 スイート検証結果・動的 `.so` 一覧・`--with-computed-gotos` 性能計測が [CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md) に記録されること
- [ ] `make verify_md_links`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh`（コード修正時）がすべて PASS すること
