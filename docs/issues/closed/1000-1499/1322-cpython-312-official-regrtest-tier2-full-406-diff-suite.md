---
ID: 1322
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] CPython 3.12 公式 regrtest 検証 Tier 2: 動的 .so フルビルド（make build_all）および全 492 スイート GCC 差動オラクル (ID: 1322)

## 1. 概要 / Summary
[Issue #1260 (Phase P4)](./1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)（`-fPIC` ELF TLS・`--with-computed-gotos`・動的 `.so` 拡張）および [Issue #1321 (Tier 1)](./1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md)（公式差動ハーネス＋オブジェクト二分探索）の完了後、CPython 3.12.12 の標準動的拡張 `.so` 全体（`make build_all`：`sharedmods` + `checksharedmods` + `Programs/_testembed`）を `bin/proteus-cc` でフルビルドし、公式 `Lib/test`（`libregrtest` `--list-tests`）**全 492 スイート**を `python_gcc` との差動オラクルで網羅検証する（**Tier 2**）。

### セキュリティ・安定性・運用設計
- **リソース制限（CWE-400）**: 全 492 スイートの実行はメモリ・CPU 負荷が大きいため、`systemd-run --quiet --scope -p MemoryMax=7500M -p MemorySwapMax=0`・`-j2`・個別テスト `--timeout=60`（プロセスグループ単位の強制終了付き）・隔離 `--tempdir` で実行し、ハング／暴走テストによる全体停止を防止する。
- **決定論的隔離**: `-u none`（ネットワーク・外部リソース無効）に加え、決定論的なテスト順序・再試行 1 回（フレーキー環境依存テストの誤検知分離：`gcc` 側も同一条件で再実行）により、真のコンパイラ退行のみを高精度に抽出する。
- **0 `TEXTREL` 全数監査**: `make build_all` で生成された全 `Modules/*.cpython-312-x86_64-linux-gnu.so`（73/73）に対して `readelf -d` で `TEXTREL` 0 件と未解決シンボル 0 件（`checksharedmods` 通過）を機械検証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [CS-03 CPython 3.12 (C11) コンパイル実証](../../../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [DSN-33-41 継続的性能評価・ベンチマーク ＆ サイズ／RSS 回帰監視基盤設計書](../../../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
- 前提 Issue:
  - [Issue #1260 (CPython 3.12 Phase P4: 動的拡張 .so・ELF TLS・Computed Goto)](./1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
  - [Issue #1321 (CPython 3.12 公式 Lib/test 検証 Tier 1: コア差動＆オブジェクト二分探索)](./1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md)
- 後続追跡 Issue（Tier 2 で確定した未実装機能ギャップ 2 件）:
  - [Issue #1386 (x86-64 SysV ABI 80-bit x87 `long double` (`f80`) 対応 / `test_ctypes` 残り 3/524 件 → 524/524 完了)](./1386-c99-x86-64-x87-80bit-long-double-abi-for-libffi-and-ctypes.md)
  - [Issue #1387 (DWARF-4 `.debug_info` 型・静的関数 DIE ＆ `.debug_frame` 出力 / `test_gdb` 5/5 `MATCH_PASS` 完了)](./1387-c99-dwarf4-debug-info-type-and-static-subprogram-dies-for-gdb.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [test_cpython_official_full.sh](../../../../tests/c99/test_cpython_official_full.sh)（新規：フル `build_all` 73/73 `.so`・0 `TEXTREL`・`checksharedmods`・`_testembed` 監査＆全 492 スイート差動オラクル・`--resume`・フレーキー再試行・`.so` 自動二分探索・JSON/Markdown レポート生成）
- [x] [134_lir_frame_finalize.scm](../../../../src/lir/134_lir_frame_finalize.scm)（`has-alloca?` `%fp` フレーム過小割当修正・`esc-top` 下限反映・`safe-shrink?` Fail-Closed ガード）
- [x] [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm) / [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)（跳出専用 `c-computed-goto`・先頭限定ラベル `PREDICTED(OP):`・ネスト `switch` のブロック重畳許可による `_PyEval_EvalFrameDefault` フレーム -92.0% 縮小）
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)（`*c99-driver-pos-link-items*` による `-Wl,--whole-archive` 等の位置依存リンカ引数順序保存）
- [x] [test_c99_pointers_and_escape.sh](../../../../tests/c99/test_c99_pointers_and_escape.sh) / [test_c99_computed_goto.sh](../../../../tests/c99/test_c99_computed_goto.sh) / [test_c99_fpic_shared.sh](../../../../tests/c99/test_c99_fpic_shared.sh)（上記実不具合 3 件の単体・E2E 回帰テスト追加）
- [x] [test_c99.mk](../../../../mk/test_c99.mk)（`test_cpython_official_full` ターゲット追加）
- [x] [Makefile](../../../../Makefile)（`.PHONY` 登録）
- [x] [CS-03](../../../case_studies/CS-03-cpython_312_c11_compilation.md)（§7 へ全 492 スイート公式テスト結果・73 `.so` 一覧・実不具合修正 3 件・`--with-computed-gotos` 性能向上記録）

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
4. `COMPILER_REGRESSION` が検出されたテストに対し、`--auto-bisect` オプション有効時は [Issue #1321](./1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md) の `scripts/bisect_cpython_objects.sh`（および `.so` 拡張差し替え二分探索）を自動起動し、犯人 TU / `.so` をレポートへ記録する。

### Step 3: レポート生成・原因仕分け ＆ `CS-03` 反映
1. `build/cpython312_full_test_report.json` および `build/cpython312_full_test_summary.md` を生成する（総数・一致率・`MATCH_PASS`/`MATCH_SKIP`/`COMPILER_REGRESSION` 内訳・`.so` ビルド本数・総所要時間）。
2. `COMPILER_REGRESSION` は原因 TU を特定して本 Issue 内で修正、または最小再現付きで独立 Bug Issue 起票し、未追跡の黒箱失敗を 0 件にする。
3. 最終結果を [CS-03](../../../case_studies/CS-03-cpython_312_c11_compilation.md) へ記録し、[test_c99.mk](../../../../mk/test_c99.mk) へ `make test_cpython_official_full` を登録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `python_proteus` の `make build_all`（`sharedmods`・`checksharedmods`・`Programs/_testembed` 含む）が完走し、全動的拡張 `.so`（**73 / 73**）が **0 `TEXTREL`** で GCC 版と同一モジュール集合をビルドできること
- [x] `make test_cpython_official_full` が全 **492 / 492** スイートを完走し、`build/cpython312_full_test_report.json` と `build/cpython312_full_test_summary.md` を生成すること
- [x] `COMPILER_REGRESSION`（未追跡退行・クラッシュ）が **0 件** であること（実不具合 3 件を本 Issue 内で修正・回帰固定し、残余未実装機能ギャップ 3 スイートを [#1386](./1386-c99-x86-64-x87-80bit-long-double-abi-for-libffi-and-ctypes.md) / [#1387](./1387-c99-dwarf4-debug-info-type-and-static-subprogram-dies-for-gdb.md) へ最小再現付きで起票・全件解消済み）
- [x] 全 492 スイート検証結果・動的 `.so` 一覧・`--with-computed-gotos` 性能計測が [CS-03](../../../case_studies/CS-03-cpython_312_c11_compilation.md) §7 に記録されること

---

## 6. 検証結果サマリー / Verification Results (2026-12-29)
- **クリーン `make build_all` ＆ 全 492 スイート差動検証（`test_cpython_official_full.sh --fresh --jobs 2 --auto-bisect`）**:
  - 動的 `.so` 監査: **73 / 73** GCC と完全一致（`_sqlite3`・全テスト拡張含む）、**0 `TEXTREL`**、`make checksharedmods` 両者 PASS（0 failed on import）、`Programs/_testembed` **58 / 58** リスト一致（`test_embed` 71/71 PASS）
  - 全 492 スイート結果: **`MATCH_PASS = 456`**, `MATCH_SKIP = 24`, `MATCH_FAIL = 9`（`-u none` 無効リソース依存で両者一致）, `FLAKY_ENV = 0`, `TRACKED_FEATURE_GAP = 3`（`test_ctypes` 3/524 `long double` → `#1386`, `test.test_gdb.{test_misc,test_pretty_print}` → `#1387`）, **`COMPILER_REGRESSION = 0`**（クラッシュ 0 件・489/492 = 99.4% 完全一致、累計 `1134.73s` vs GCC `818.69s` = **`1.39x`**）
  - `--with-computed-gotos` マイクロベンチマーク（5 回中央値）: `proteus_t2_cgoto = 309.4 ms` vs `gcc_t2_cgoto = 91.6 ms` = **`3.38x`**（P4 時点 `5.13x` から **-34% 高速化**）
- **本 Issue で発見・修正した実コンパイラ不具合 3 件**:
  1. `134_lir_frame_finalize.scm`: `has-alloca?` `%fp` フレーム過小割当＋`esc-top` 下限＋`safe-shrink?` ガード修正（`test_embed` 71/71 PASS、`test_ctypes` 521/524 PASS、`test_c99_pointers_and_escape` 3.2/3.3 PASS）
  2. `c99_lower_abi.scm` / `c99_lower_mir.scm`: `c-computed-goto`・先頭限定ラベル・ネスト `switch` のブロック重畳許可により `_PyEval_EvalFrameDefault` フレーム **`5,480 B → 440 B`（-92.0%, 12.5× 縮小）**（`test_call` 181/181 PASS、`test_isinstance` 23/23 PASS、`test_c99_computed_goto` 8 PASS）
  3. `c_driver.scm`: 位置依存リンカ引数順序保存（`-Wl,--whole-archive lib.a -Wl,--no-whole-archive`）＋ `LDFLAGS="-Wl,-Bsymbolic-functions"`（`test_peg_generator` 92/92 PASS、`test_c99_fpic_shared` 5 PASS）
- **Proteus 全品質ゲート**:
  - `verify_zero_gauche`, `lint_sexpr` (745 files), `test_lint_sexpr` (29/29), `verify_module_headers` (0 errors, 17/17), `test_r7rs_traceability` (100%), `check_scheme_no_diff` (0 diff), `test_backend_opcode_conformance` (PASS)
  - `./bootstrap.sh` (`stage2-modular == stage3-modular` SHA-256 `ec997067be6a908360366cb3f183b33b2c38af4452412edce2a39e1405c03fc4` ビット完全一致)
  - `make -j4 jit cng vm`, `make test_fast`, `make test_verify_regression` (73/73), `make test_cpython_tu_budget` (6/6, `ceval.c` 265MB/2.82s), `test_c99_e2e` (60+14), `test_c99_pointers_and_escape` (39+6), `test_c99_computed_goto` (8/8), `test_c99_fpic_shared` (9/9), `verify_md_links`, `bash .githooks/pre-commit` — **ALL PASS**
- [ ] `make verify_md_links`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh`（コード修正時）がすべて PASS すること
