---
ID: 1321
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] CPython 3.12 公式 Lib/test 検証 Tier 1: sysconfigdata＋最小静的拡張＋コア差動スイートおよび 155 .o オブジェクト二分探索基盤 (ID: 1321)

## 1. 概要 / Summary
Phase P3（[Issue #1259](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md) / [test_cpython_p3_build.sh](../../tests/c99/test_cpython_p3_build.sh)）で実行したのは自前作成の 4 本の差動スクリプトのみであり、CPython 3.12 公式 `Lib/test/test_*.py`（全 406 本）は未実行だった。

本 Issue（**Tier 1**）では、`_sysconfigdata` 生成（`make pybuilddir.txt`）および `Modules/Setup.local` の `*static*` 最小 C 拡張群組み込みにより、公式 `python -m test` / `Lib/test` コア群（50〜80 本）を `python_gcc` と差動実行する再現可能ハーネスを構築し、さらに差分・クラッシュ発生時に `libpython3.12.a` の全 `.o`（約 155〜175 個）を $\lceil \log_2 N \rceil \le 8$ 回の再リンクで犯人 TU を自動特定するオブジェクト二分探索スクリプト `scripts/bisect_cpython_objects.sh` を整備する。

### 先行プローブ実測結果（2026-12-28）
- `make pybuilddir.txt` は `build/cpython312_gcc_p3`・`build/cpython312_proteus` 双方で即座に成功（`_sysconfigdata__linux_x86_64-linux-gnu.py` 生成）。
- 未拡張（31 組み込みモジュール）状態で公式 `Lib/test` 19 本を `-m unittest` 差動実行した結果、**全 19/19 本で `python_gcc` と `python_proteus` の終了コード・サマリーが完全一致**：
  - `test_scope`: 両者 **`OK`**
  - `test_threading_local`: 両者 **`OK (skipped=2)`**
  - 残るエラー要因はいずれも未ビルドの静的 C 拡張モジュール（`math` / `_struct` / `unicodedata` 等）のみ。

### セキュリティ・リソース安全設計
- **CWE-494 / CWE-22**: [test_cpython_p3_build.sh](../../tests/c99/test_cpython_p3_build.sh) と同一の `Python-3.12.12.tar.xz` SHA-256 固定（`fb85a134...`）と展開前タールエントリ検証を継承。
- **CWE-400 / OOM 防御**: 全ビルド・テスト実行を `systemd-run --quiet --scope -p MemoryMax=7500M -p MemorySwapMax=0`（利用可能時）・`-j2`・個別テスト `--timeout=60`・一時ディレクトリ隔離（`build/tests/cpython_official_tier1/`、`trap` 自動清掃）で実行し、ホスト環境汚染・OOM キルを防ぐ。
- **CWE-78 / 外部ネットワーク遮断**: 公式 `regrtest` は必ず `-u none`（ネットワーク・GUI・大容量ディスク等の外部リソース全無効）で実行し、二分探索スクリプトのテスト引数・オブジェクト名にはホワイトリスト検証を適用する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [CS-03 CPython 3.12 (C11) コンパイル実証](../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [Issue #1259 (CPython 3.12 Phase P3: コア libpython ＆ python ビルドと基本回帰)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [Issue #1260 (CPython 3.12 Phase P4: 動的拡張 .so・ELF TLS・Computed Goto)](./closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
- 後続 Issue:
  - [Issue #1322 (CPython 3.12 公式 regrtest 検証 Tier 2: 全 406 スイート差動オラクル)](./1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `tests/c99/test_cpython_official_core.sh`（新規：Tier 1 スモーク＆コア公式差動ハーネス＋JSON/Markdown レポート出力）
- [ ] `scripts/bisect_cpython_objects.sh`（新規：`libpython3.12.a` `.o` 自動二分探索スクリプト＋故障注入自己テスト `--self-test`）
- [ ] [test_cpython_p3_build.sh](../../tests/c99/test_cpython_p3_build.sh)（共通 SHA-256 検証・キャップ実行ヘルパーの整合確認）
- [ ] [test_c99.mk](../../mk/test_c99.mk)（`test_cpython_official_smoke` / `test_cpython_official_core` / `test_bisect_cpython_self` ターゲット追加）
- [ ] [Makefile](../../Makefile)（`.PHONY` 登録）
- [ ] [CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md)（Tier 1 公式テスト結果記録）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1321-cpython-official-lib-test-tier1`

### Step 1: 最小 `*static*` 拡張群付きビルド構成（`build/cpython312_{gcc,proteus}_tier1`）
1. 既存の `build/cpython312_{gcc_p3,proteus}` を汚さない独立ビルドディレクトリ `build/cpython312_gcc_tier1`・`build/cpython312_proteus_tier1` を使用し、`Modules/Setup.local` に以下 16 種の純標準 `*static*` 拡張を書き出す（外部ライブラリ非依存＋`-lm` のみ）：
   ```makefile
   *static*
   array arraymodule.c
   _bisect _bisectmodule.c
   _contextvars _contextvarsmodule.c
   _csv _csv.c
   _datetime _datetimemodule.c
   _heapq _heapqmodule.c
   _json _json.c
   _opcode _opcode.c
   _pickle _pickle.c
   _queue _queuemodule.c
   _random _randommodule.c
   _statistics _statisticsmodule.c
   _struct _struct.c
   binascii binascii.c
   cmath cmathmodule.c
   math mathmodule.c
   select selectmodule.c
   unicodedata unicodedata.c
   ```
   （※ 外部依存のない `fcntl` / `grp` / `pwd` / `termios` / `resource` / `_posixsubprocess` / `_sha2` / `_md5` もビルド通過確認の上で必要分を追加可能とし、`test_cpython_official_core.sh` 冒頭で明示リスト管理する。）
2. `configure` → `make -j2 libpython3.12.a python pybuilddir.txt` を `python_gcc` / `python_proteus` 双方で完走させ、`python -m test --list-tests` の起動を確認する。

### Step 2: コア公式 `Lib/test` 差動ハーネス（`tests/c99/test_cpython_official_core.sh`）
1. 2 つのプリセットモードを実装する（`--mode=smoke` / `--mode=core`）：
   - **Smoke（25 本・目標 < 60 秒）**: `test_bool`, `test_int`, `test_float`, `test_str`, `test_bytes`, `test_list`, `test_tuple`, `test_dict`, `test_set`, `test_scope`, `test_syntax`, `test_exceptions`, `test_generators`, `test_closures`（または `test_funcattrs`）, `test_class`, `test_descr`, `test_gc`, `test_threading_local`, `test_json`, `test_re`, `test_bisect`, `test_heapq`, `test_struct`, `test_math`, `test_collections`。
   - **Core（60〜80 本）**: 上記に加え `test_itertools`, `test_functools`, `test_operator`, `test_ast`, `test_codecs`, `test_io`, `test_dataclasses`, `test_enum`, `test_copy`, `test_weakref`, `test_difflib`, `test_csv`, `test_pickle`, `test_random`, `test_array`, `test_datetime`, `test_statistics`, `test_cmath`, `test_binascii`, `test_unicodedata`, `test_queue`, `test_contextvars`, `test_threading`, `test_coro` / `test_coroutines`, `test_asyncgen`, `test_contextlib`, `test_abc`, `test_types`, `test_super`, `test_metaclass`, `test_iter`, `test_slice`, `test_format`, `test_fstring`, `test_patma`, `test_unpack`, `test_unpack_ex`, `test_with`, `test_raise`, `test_try`, `test_finally`, `test_yield_from`, `test_numeric_tower`, `test_long`, `test_complex`, `test_compare`, `test_richcmp`, `test_hash`, `test_sort`, `test_deque`, `test_ordered_dict`, `test_defaultdict`, `test_counter`, `test_namedtuple`, `test_string`, `test_textwrap`, `test_base64`, `test_pprint`, `test_heapq`, `test_bisect` 等（存在確認して動的フィルタ）。
2. 各テストモジュールごとに `python_gcc` / `python_proteus` 双方を `-B -m test -u none --timeout=60 --tempdir=... <mod>` で実行し、結果を `PASS` / `FAIL` / `SKIP` / `TIMEOUT` / `CRASH` に分類して `build/cpython312_test_report.json`（および人間可読サマリー）へ出力する。
3. **退行判定ルール**:
   - `gcc=PASS` かつ `proteus!=PASS` → **REGRESSION（即座に差分ログ保存・終了コード 1）**。
   - `gcc=SKIP` かつ `proteus=SKIP`、または `gcc=PASS` かつ `proteus=PASS` → **MATCH（OK）**。

### Step 3: 155+ `.o` オブジェクト自動二分探索スクリプト（`scripts/bisect_cpython_objects.sh`）
1. 入力：`--gcc-dir <dir> --pcc-dir <dir> --test <test_name_or_script> [--self-test]`。
2. `ar t "$PCC_DIR/libpython3.12.a"` で全 `.o` リストを取得し、一時作業ディレクトリに全オブジェクトを抽出したうえで、インデックス範囲 `[lo, hi)` のみ Proteus 版 `.o`（残りは GCC 版 `.o`）をリンクして `python_hybrid` を生成（1 回あたり < 1 秒で再リンク）。
3. 境界条件検証（全 GCC = PASS、全 Proteus = FAIL）を確認後、標準二分探索（最大 $\lceil \log_2 N \rceil \approx 8$ 回）で単一の犯人 `.o`（例：`Objects/longobject.o`）を特定し、対応する C ソースパス・コンパイルコマンド・縮小再現手順を標準出力＆JSON で出力する。
4. `--self-test` モードでは、意図的に 1 つの既知 `.o` に対して失敗を誘発するテスト関数（故障注入）を走らせ、8 ステップ以内で正確にその 1 ファイルへ収束することを自動自己検証する。

### Step 4: Makefile 統合 ＆ 検出不具合の是正
1. [test_c99.mk](../../mk/test_c99.mk) に `test_cpython_official_smoke`、`test_cpython_official_core`、`test_bisect_cpython_self` を追加する。
2. 実際に `test_cpython_official_smoke` / `test_cpython_official_core` を実行し、もしコンパイラ退行が 1 件でも検出された場合は `bisect_cpython_objects.sh` で原因 TU を即座に特定し、本 Issue 内で修正（または根本原因と最小再現を明示した独立 Bug Issue 起票）を行う。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `python_proteus` で `make pybuilddir.txt` および最小 `*static*` 拡張群付きビルドが完走し、公式 `python -m test` が起動すること
- [ ] `make test_cpython_official_smoke`（25 本）および `make test_cpython_official_core`（60 本以上）で **`python_gcc` PASS テストに対する `python_proteus` 退行が 0 件** であること
- [ ] `make test_bisect_cpython_self`（`scripts/bisect_cpython_objects.sh --self-test` 故障注入自己テスト）が $\le 8$ ステップで対象 1 `.o` を特定して PASS すること
- [ ] `build/cpython312_test_report.json`（モジュール別 `gcc_status`/`proteus_status`/所要時間/差分集計）が生成され、結果サマリーが [CS-03](../case_studies/CS-03-cpython_312_c11_compilation.md) へ記録されること
- [ ] 変更したコンパイラコードがある場合、全品質ゲート（`verify_zero_gauche`・`lint_sexpr`・`check_scheme_no_diff`・`./bootstrap.sh`）が PASS すること
