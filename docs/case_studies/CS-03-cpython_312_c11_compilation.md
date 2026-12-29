# [CS-03] Proteus CPython 3.12 (C11) コンパイル ＆ 段階的 C11 拡張アーキテクチャ設計書
## 〜 Lua 5.4.7・Gauche 0.9.15 完動基盤から C11 システム処理系への成熟：Phase P0 実測ベースラインと P1〜P4 ロードマップ 〜

> [!IMPORTANT]
> **【本設計書の明確なスコープ定義】**  
> 本設計書は、[[DSN-33-44]](CS-01-lua_547_and_musl_self_hosting.md)（Lua 5.4.7）および [[DSN-33-47]](CS-02-gauche_0915_and_boehm_gc.md)（Gauche 0.9.15）の完動基盤を受け、第 3 マイルストーンとして **CPython 3.12.12（C11 実装 / コア 155 C TU + 1 アセンブリ TU）** を Proteus の C フロントエンド（`proteus-cc`）でコンパイル・完動させるための設計仕様と **Phase P0 実測ベースライン** を定める。  
> 既存の `src/frontends/c99/` を破棄・全面置換せず、`-std=c11` / `-std=gnu11` モード切替による段階的拡張として実装し、後続の CPython 3.13 / 3.14 / 3.15（[#1262](../issues/1262-cpython-3-13-compilation-mimalloc-and-free-threaded-build.md)〜[#1264](../issues/1264-cpython-3-15-compilation-abi3t-mimalloc-raw-and-jit-tracing.md)）へ繋ぐ。

- **文書番号**: `CS-03` *(旧 `DSN-33-49` / Issue #1288 で `docs/case_studies/` へ分離)*
- **上位文書**: [[DSN-33] PROTEUS 包括設計仕様書: S式メタコンパイラ基盤 ＆ 多重バックエンドトランスレーションアーキテクチャ](../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連個別仕様書**:
  - [[DSN-33-11] Proteus 多言語フロントエンド（C99/Scheme）共通基盤 ＆ 構文・意味解析・CTFE アーキテクチャ設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [[DSN-33-13] Proteus 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証アーキテクチャ設計書](CS-01-lua_547_and_musl_self_hosting.md)
  - [[DSN-33-47] Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](CS-02-gauche_0915_and_boehm_gc.md)
- **文書ステータス**: `COMPLETED / PHASE-P0-P4-AND-TIER1-TIER2-VERIFIED`
- **検証ターゲット**: `CPython 3.12.12`（`Python-3.12.12.tar.xz`, SHA-256: `fb85a13414b028c49ba18bbd523c2d055a30b56b18b92ce454ea2c51edc656c4`）
- **対象サブシステム**:
  - `src/driver/c_driver.scm`（`configure` / Makefile 互換・`-std=c11` / `-std=gnu11` 言語規格状態・位置依存リンカ引数保存）
  - `src/frontends/c99/`（`preprocessor.scm`, `lexer.scm`, `parser.scm`, `sema.scm`, `type_layout.scm`, `c99_lower_mir.scm`, `c99_lower_abi.scm`, `lower_to_lir.scm`, `include/`）
  - `src/lir/`・`src/backends/x86_64/`・`src/backends/c/160_backend_c.scm`（`_Alignas` 整列・フレーム確定・ビルトイン命令選択・ELF TLS・Computed Goto）
  - 再現可能プローブ／回帰ハーネス: [tests/c99/test_cpython_p0_probe.sh](../../tests/c99/test_cpython_p0_probe.sh)（`make probe_cpython_p0`）、[tests/c99/test_cpython_p3_build.sh](../../tests/c99/test_cpython_p3_build.sh)（`make test_cpython_p3`）、[tests/c99/test_cpython_p4_ext_and_bench.sh](../../tests/c99/test_cpython_p4_ext_and_bench.sh)（`make test_cpython_p4`）、[tests/c99/test_cpython_official_core.sh](../../tests/c99/test_cpython_official_core.sh)（`make test_cpython_official_smoke` / `make test_cpython_official_core`）、[tests/c99/test_cpython_official_full.sh](../../tests/c99/test_cpython_official_full.sh)（`make test_cpython_official_full`）、[scripts/bisect_cpython_objects.sh](../../scripts/bisect_cpython_objects.sh)（`make test_bisect_cpython_self`）

---

## 体系目次

- [1. エグゼクティブサマリー ＆ アーキテクチャ全体像](#1-エグゼクティブサマリー--アーキテクチャ全体像)
- [2. Phase P0 実測ベースライン ＆ 定量ギャップ台帳](#2-phase-p0-実測ベースライン--定量ギャップ台帳)
  - [2.1 ピン留めソース ＆ GCC 最小リファレンス結果](#21-ピン留めソース--gcc-最小リファレンス結果)
  - [2.2 `CC=bin/proteus-cc ./configure` 直接プローブ結果](#22-ccbinproteus-cc-configure-直接プローブ結果)
  - [2.3 `PY_CORE_CFLAGS` フラグ互換マトリクス](#23-py_core_cflags-フラグ互換マトリクス)
  - [2.4 コア 155 C TU の 3 モード実測サマリー](#24-コア-155-c-tu-の-3-モード実測サマリー)
  - [2.5 Mode A / Mode A-c11-shim 詳細ギャップ台帳（全 53 非 PASS TU）](#25-mode-a--mode-a-c11-shim-詳細ギャップ台帳全-53-非-pass-tu)
- [3. Phase P1〜P4 技術設計方針](#3-phase-p1p4-技術設計方針)
- [4. 大型 TU メモリ・時間改善実績（Issue #1278）](#4-大型-tu-メモリ時間改善実績issue-1278)
- [5. Phase P4 完動実績（-fPIC ELF TLS・Computed Goto・62/62 動的拡張 `.so`・性能ベースライン）](#5-phase-p4-完動実績-fpic-elf-tlscomputed-goto6262-動的拡張-so性能ベースライン)
- [6. Tier 1 公式 `Lib/test` 差動検証 ＆ オブジェクト二分探索実績（Issue #1321）](#6-tier-1-公式-libtest-差動検証--オブジェクト二分探索実績issue-1321)
- [7. Tier 2 公式 `regrtest` 全 492 スイート差動検証 ＆ フル `build_all` 実績（Issue #1322）](#7-tier-2-公式-regrtest-全-492-スイート差動検証--フル-build_all-実績issue-1322)
- [8. ロードマップ ＆ CPython 3.13〜3.15 展望](#8-ロードマップ--cpython-313315-展望)
- [9. Issue トレーサビリティマトリクス](#9-issue-トレーサビリティマトリクス)

---

## 1. エグゼクティブサマリー ＆ アーキテクチャ全体像

Phase P0（[Issue #1256](../issues/closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)）では、**コンパイラ／バックエンド本体を一切変更せず**、現時点の `bin/proteus-cc`（Gauche 0.9.15 Phase G0〜G5 および自己ホスティング PEG 統合済み）を CPython 3.12.12 コア全 **155 C TU** に対して実測した。

結果、ホスト glibc ヘッダおよび `pyconfig.h` 併用時（Mode A）において、**初回試行から 102/155 TU（65.8%）が既に ELF64 `.o` 出力まで PASS** し、`-D__STDC_VERSION__=201112L` 付与時には **103/155 TU（66.5%）が PASS** した。残り 53 TU のブロッカーは極めて少数の明確な根本原因（関数ポインタ⇄`void*` 初期化・代入、`L"..."` ワイド文字列型、`Py_BUILD_ASSERT_EXPR` / `__builtin_types_compatible_p`、TLS、`TIMEOUT` 4 TU、およびプローブ側の `-I` 1 点）へ集中している。

```mermaid
flowchart LR
    subgraph Baseline ["外部マイルストーン推移"]
        Lua["Lua 5.4.7<br/>(DSN-33-44 / 完動)"]
        Gauche["Gauche 0.9.15<br/>(DSN-33-47 / 完動)"]
        Py312["CPython 3.12.12<br/>(DSN-33-49 / P0完了)"]
        PyNext["CPython 3.13 / 3.14 / 3.15<br/>(#1262-#1264)"]
    end

    subgraph P0Findings ["Phase P0 実測 (Mode A: 102/155 PASS)"]
        F1["C99-SEMA-003/PTR-004<br/>fn-ptr <-> void* (29 TU)"]
        F2["C99-SEMA-005<br/>Py_BUILD_ASSERT_EXPR (9 TU)"]
        F3["C99-PTR-004<br/>L\"...\" -> i8* (6 TU)"]
        F4["C99-CPP-002<br/>_Thread_local (1 TU)"]
        F5["TIMEOUT >20s<br/>(4 TU / dynload_shlib.c等)"]
    end

    subgraph Phases ["対応フェーズ"]
        P1["Phase P1 (#1257)<br/>C11中核 + L\"...\" ワイド文字列"]
        P2["Phase P2 (#1258)<br/>GNUビルトイン + fn-ptr<->void* + _Atomic"]
        P3["Phase P3 (#1259)<br/>libpython/python + 性能/TIMEOUT解消"]
        P4["Phase P4 (#1260)<br/>ext/*.so + ELF TLS + Computed Goto"]
    end

    Lua --> Gauche --> Py312 --> PyNext
    F1 --> P2
    F2 --> P2
    F3 --> P1
    F4 --> P4
    F5 --> P3
```

---

## 2. Phase P0 実測ベースライン ＆ 定量ギャップ台帳

### 2.1 ピン留めソース ＆ GCC 最小リファレンス結果

- **対象アーカイブ**: `Python-3.12.12.tar.xz`
  - **URL**: `https://www.python.org/ftp/python/3.12.12/Python-3.12.12.tar.xz`
  - **SHA-256**: `fb85a13414b028c49ba18bbd523c2d055a30b56b18b92ce454ea2c51edc656c4`（一致検証済み、CWE-494）
  - **アーカイブ安全性**: `tar -tJf` 検証通過・`--no-same-owner` で `build/third_party/Python-3.12.12` に展開（CWE-22）
- **ホスト環境**: Ubuntu 24.04（WSL2 x86_64）, GCC `13.3.0`, glibc `2.39`, 4 CPU / 11 GiB RAM
- **GCC リファレンスビルド（`build/cpython312_gcc_min`）**:
  - 構成: `configure CC=gcc --without-computed-gotos --disable-test-modules --without-ensurepip`
  - ターゲット: `make -j4 python`（コア実行ファイルビルド成功）
  - スモーク検証 1（`sys`/`json`）: `(3, 12, 12) 4950 {"ok": true}` — **PASS**
  - スモーク検証 2（`unittest`）: `Ran 2 tests in 0.000s / OK / UNITTEST_OK 2` — **PASS**
- **コア TU 棚卸し（`Makefile` の `LIBRARY_OBJS` + `OBJECT_OBJS` + `PYTHON_OBJS` + `PARSER_OBJS` + `MODULE_OBJS` + `Programs/python.o`）**:
  - **C 翻訳単位: 155 TU**（`Python/`: 68, `Objects/`: 44, `Modules/`: 33, `Parser/`: 9, `Programs/`: 1）
  - **非 C 翻訳単位（除外 1 件）**: `Python/asm_trampoline.o`（アセンブリ `.S` 由来）
  - **既定 `PY_CORE_CFLAGS`**: `-fno-strict-overflow -Wsign-compare -DNDEBUG -g -O3 -Wall -std=c11 -Wextra -Wno-unused-parameter -Wno-missing-field-initializers -Wstrict-prototypes -Werror=implicit-function-declaration -fvisibility=hidden ... -DPy_BUILD_CORE`

### 2.2 `CC=bin/proteus-cc ./configure` 直接プローブ結果

隔離ディレクトリ `build/cpython312_p0_probe/configure_probe/` で実行した `./configure CC=bin/proteus-cc --without-computed-gotos --disable-test-modules --without-ensurepip` の結果:

- **終了コード**: `124`（120 秒タイムアウト）
- **通過項目**: `host=x86_64-pc-linux-gnu`, `python3.12` 検出（`3.12.3`）, `MACHDEP="linux"`, `--version` / `-v` / `-V`（各 `rc=0`）
- **無害な拒否（Autoconf バージョンプローブ）**: `-qversion`（`C99-DRV-002`）, `-version`（`C99-DRV-002`）
- **停止箇所**: `config.log` L5137 `checking whether the C compiler works...` にて `bin/proteus-cc conftest.c >&5` が停止。
  - 中間オブジェクト `a.out.tmp_0.o`（1,672 B、3 バイト `.text` を持つ正常な ELF64）は生成完了していた。
  - 単体再現（`proteus-cc conftest.c` および `exec 5>fd5.log; proteus-cc conftest.c >&5 2>&5`）はいずれも `RC=0` で即座に終了し `a.out`（15,576 B）を生成した。
  - したがって **`configure` サブシェル環境下でのリンク段階ハング原因特定（Phase P1/P2）** が必要である。

### 2.3 `PY_CORE_CFLAGS` フラグ互換マトリクス

`PY_CORE_CFLAGS` + `PY_CPPFLAGS` から抽出した非パス／非定義フラグ **12 種** すべてが `bin/proteus-cc -c` で **12/12 受理（拒否 0 件）**:

- 受理済み（12）: `-fno-strict-overflow`, `-Wsign-compare`, `-g`, `-O3`, `-Wall`, `-std=c11`, `-Wextra`, `-Wno-unused-parameter`, `-Wno-missing-field-initializers`, `-Wstrict-prototypes`, `-Werror=implicit-function-declaration`, `-fvisibility=hidden`
- 拒否（0）: なし

> [!NOTE]
> Phase P0 で `-std=c11` が受理されたのは、`c_driver.scm` が `gnu-ext?` を `#f` に切り替えるだけの暫定対応であるためである。`__STDC_VERSION__` の `201112L` 化および C11 構文／意味解析の実体実装は Phase P1（[#1257](../issues/closed/1000-1499/1257-cpython-phase-p1-c11-core-syntax-and-semantics.md)）で実施する。

### 2.4 コア 155 C TU の 3 モード実測サマリー

実行条件: `CPYTHON_TU_TIMEOUT=20s`、`JOBS=4`（`bin/proteus-cc -c`、Phase P0 では `src/` 無改変）。

| モード | Total | PASS | FAIL | TIMEOUT | Wall (s) | 備考 |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **Mode B**（内蔵ヘッダ 24 本のみ） | 155 | **2** (1.3%) | 153 | 0 | 7.22 | 全 153 FAIL が `wchar.h` 欠如（`C99-CPP-001`）。PASS 2: `Python/dynamic_annotations.c`, `Python/pyfpe.c` |
| **Mode A**（ホスト glibc + `pyconfig.h`） | 155 | **102** (65.8%) | 49 | 4 | 169.40 | 主ベースライン（P1〜P3 基準） |
| **Mode A + `-D__STDC_VERSION__=201112L`** | 155 | **103** (66.5%) | 49 | 3 | 176.05 | `Python/deepfreeze/deepfreeze.c` が 20s 境界を通過し PASS |

**Mode A ディレクトリ別内訳**:

| ディレクトリ | Total | PASS | FAIL | TIMEOUT |
| :--- | :---: | :---: | :---: | :---: |
| `Objects/` | 44 | **39** | 5 | 0 |
| `Python/` | 68 | **49** | 17 | 2 |
| `Parser/` | 9 | **8** | 0 | 1 |
| `Programs/` | 1 | **1** | 0 | 0 |
| `Modules/` | 33 | **5** | 27 | 1 |
| **合計** | **155** | **102** | **49** | **4** |

### 2.5 Mode A / Mode A-c11-shim 詳細ギャップ台帳（全 53 非 PASS TU）

Mode A のカテゴリ別内訳: `Sema: 46`, `Timeout: 4`, `Header/Include: 2`, `Preprocessor: 1`（`Lexer: 0`, `Parser: 0`, `Lowering/LIR: 0`, `Backend/ELF: 0`, `Driver: 0`, `Crash/Other: 0`）。

| 根本原因クラスタ | 診断コード | TU 数 | 代表例・観測箇所 | 対応フェーズ |
| :--- | :---: | :---: | :--- | :---: |
| **構造体／スロット初期化子での fn-ptr → `void*` 暗黙変換拒否** | `C99-SEMA-003` | **27** | `Modules/_abc.c:101` (`{Py_tp_new, abc_data_new}`), `Modules/_io/_iomodule.c`, `Modules/_collectionsmodule.c`, `Objects/structseq.c`, `Objects/typevarobject.c`, `Python/marshal.c`, `Python/_warnings.c` 等 | **P2** (#1258) |
| **`Py_BUILD_ASSERT_EXPR` / `__builtin_types_compatible_p` 負サイズ配列** | `C99-SEMA-005` | **9** | `Include/pymacro.h:61-62,83` (`sizeof(char[1 - 2*!(cond)])`), `Modules/_io/fileio.c`, `Modules/_sre/sre.c`, `Python/bootstrap_hash.c`, `Python/fileutils.c`, `Python/import.c`, `Python/perf_trampoline.c`, `Python/pylifecycle.c`, `Python/sysmodule.c`, `Python/traceback.c` | **P2** (#1258) |
| **`L"..."` ワイド文字列リテラルの型が `i8*`（`wchar_t*`=`i32*` との不一致）** | `C99-PTR-004` | **6** | `Modules/main.c:10478`, `Objects/unicodeobject.c:15646` (`wcscmp(errors, L"strict")`), `Python/getopt.c:5658`, `Python/initconfig.c:11203`, `Python/pathconfig.c:5980`, `Python/preconfig.c:9991` | **P1** (#1257) |
| **`void*` → fn-ptr 代入／初期化・関数ポインタ比較・`struct rlimit` 不一致** | `C99-PTR-004` | **4** | `Objects/moduleobject.c:10328` (`create = cur_slot->value`), `Python/Python-ast.c:10704` (`freefunc free_func = PyType_GetSlot(...)`), `Objects/typeobject.c:18163` (`p->function == slot_tp_call`), `Modules/faulthandler.c:11036` (`getrlimit64(&rl)`) | **P2** (#1258) / **P3** (#1259) |
| **大規模 TU・ポストプリプロセス停滞（`>20s`）** | `TIMEOUT` | **4**（Mode A） / **3**（shim） | `Modules/posixmodule.c` (17,116 行), `Parser/parser.c` (41,930 行), `Python/deepfreeze/deepfreeze.c` (147,914 行; shim で PASS), **`Python/dynload_shlib.c`（111 行のみ・`-E` は即終了、後段停滞）** | **P3** (#1259) |
| **プローブハーネス側 `-I $GCC_DIR/Python` 未指定** | `C99-CPP-001` | **2** | `Modules/getpath.c` (`../Python/frozen_modules/getpath.h`), `Python/frozen.c` (`frozen_modules/importlib._bootstrap.h`) — 生成ヘッダは `build/cpython312_gcc_min/Python/frozen_modules/` に存在 | **P3** (#1259) |
| **TLS 記憶クラス指定子未対応（`HAVE_THREAD_LOCAL` 未定義）** | `C99-CPP-002` | **1** | `Python/pystate.c:75` (`#error "no supported thread-local variable storage classifier"`), `Include/pyport.h:668` | **P1/P4** (#1257, #1260) |

> [!TIP]
> **最大レバレッジ**: `C99-SEMA-003`（fn-ptr → `void*` 初期化子）＋ `C99-PTR-004`（`void*` ↔ fn-ptr・`L"..."` ワイド文字列型）＋ `C99-SEMA-005`（`__builtin_types_compatible_p` / `Py_BUILD_ASSERT_EXPR`）の **3 クラスタを解消するだけで、Mode A の 49 FAIL 中 44〜46 TU（約 90% 超）が一挙に解消見込み** である。

---

## 3. Phase P1〜P4 技術設計方針

- **Phase P1（[#1257](../issues/closed/1000-1499/1257-cpython-phase-p1-c11-core-syntax-and-semantics.md)）**: `-std=c11` / `-std=gnu11` 連動の動的 `__STDC_VERSION__=201112L`・`__STDC_NO_THREADS__=1`・`__has_builtin` / `__has_attribute` / `__has_feature`、`_Static_assert`、`_Alignas` / `<stdalign.h>`、`_Noreturn` / `<stdnoreturn.h>`、`_Generic`、同一型 `typedef`、`u8`/`u`/`U` リテラルに加え、**P0 実測で判明した `L"..."` ワイド文字列リテラルの `wchar_t*`（`i32*`）型付け（6 TU 解消）** を実装する。
- **Phase P2（[#1258](../issues/closed/1000-1499/1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md)）**: GNU ビルトイン群（`clz`/`ctz`/`popcount`/`bswap`/`unreachable`/`constant_p`/`types_compatible_p`/`*_overflow`）、`_Atomic` 暗黙 load/store/RMW 降下、および **P0 実測の最大ブロッカーである構造体初期化子／代入／比較での fn-ptr ↔ `void*` 変換（計 30 TU）・`Py_BUILD_ASSERT_EXPR` / `__builtin_types_compatible_p` 評価（9 TU）・`configure` サブシェルでのリンク停止原因調査** を完遂する。
- **Phase P3（[#1259](../issues/closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)）**: `-I $GCC_DIR/Python`（`frozen_modules/*.h`）を組み込んだ全 155 TU ビルド、`Modules/faulthandler.c`（`rlimit64`）等の残余互換修正、**4 TIMEOUT TU（特に 111 行の `Python/dynload_shlib.c` 後段停滞と `posixmodule.c` / `parser.c` / `deepfreeze.c`）** の解消、`libpython` / `python` 実行ファイルリンクと GCC 比較回帰を完遂する。
- **Phase P4（[#1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）**: ELF TLS（`-fPIC` Initial-Exec `R_X86_64_GOTTPOFF`）、Computed Goto（`&&label` / `goto *` / 静的ラベル配列）、動的拡張 `.so`（0 `TEXTREL`）ビルド・`import`、および `python_proteus` vs `python_gcc` 性能ベースライン記録を行う。

---

## 4. 大型 TU メモリ・時間改善実績（Issue #1278）

[Issue #1278](../issues/closed/1000-1499/1278-proteus-cc-arena-gc-o1-string-length-and-large-tu-budget.md) により、`bin/proteus-cc` へ世代別コピー GC（専用 `(!gc cc)` プロファイル: 128 MiB Nursery / 256 MiB 初期 Mature / 4 GiB 上限 + フェーズ境界フレーム分割）、`143a`/`143c` ゼロ割当スライス解析、および O(1) `string-length`（tag-3 GC ヘッダ bits `[17:10]` の `pad_delta` 格納）を導入した。CPython 3.12.12 代表 6 大型 TU（`-O`、`env -u PROTEUS_GC_PROFILE`、`/usr/bin/time -v`）の実測結果は以下の通り（`make test_c99_large_tu_budget` / `make test_cpython_tu_budget` で回帰防止）:

| TU | 改善前 (`!gc none`) | 改善後 (`!gc cc`, #1278) | RSS 削減率 | 備考 |
| :--- | :---: | :---: | :---: | :--- |
| `Parser/parser.c` | 3.36 GB / 9.24s | **451 MB / 7.32s** | **-86.9%** | `x86_peephole` 2.56s → 2.10s |
| `Objects/unicodeobject.c` | 3.30 GB / 7.60s | **424 MB / 6.41s** | **-87.5%** | 予算上限 1.5 GiB / 8.8s |
| `Modules/posixmodule.c` | 2.78 GB / 4.46s | **395 MB / 4.12s** | **-86.1%** | 予算上限 1.5 GiB / 5.2s |
| `Python/pylifecycle.c` | 2.33 GB / 3.33s | **315 MB / 3.06s** | **-86.8%** | 予算上限 1.5 GiB / 3.9s |
| `Python/pystate.c` | 2.20 GB / 3.63s | **349 MB / 3.02s** | **-84.5%** | 予算上限 1.5 GiB / 4.2s |
| `Python/ceval.c` | 2.07 GB / 3.42s | **274 MB / 3.37s** | **-87.1%** | 予算上限 1.5 GiB / 4.0s |

---

## 5. Phase P4 完動実績（-fPIC ELF TLS・Computed Goto・62/62 動的拡張 `.so`・性能ベースライン）

Phase P4（[Issue #1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）では、`-fPIC` ELF TLS Initial-Exec（`R_X86_64_GOTTPOFF`, Type 22）、GNU C Computed Goto（`&&label` / `goto *expr` / 関数内 `static void *opcode_targets[256]`）、および全利用可能動的拡張モジュール `*.cpython-312-x86_64-linux-gnu.so` のビルド・差動検証を完遂した（再現コマンド: `make test_c99_tls_pic`, `make test_c99_computed_goto`, `make test_cpython_p4`）。

### 5.1 実装・検証サマリー

| 項目 | 到達結果 | 検証ゲート |
| :--- | :--- | :--- |
| **`-fPIC` ELF TLS (`R_X86_64_GOTTPOFF`)** | `mov r64, fs:0; add r64, [rip + sym@GOTTPOFF]`、ローカル `static _Thread_local` を含む `STT_TLS` + `SHT_RELA(22)`、静的リンク時の `.got` IE→LE 解決を実装。4 スレッド並列・`dlopen()`・**0 `TEXTREL`** を実証 | `make test_c99_tls_le`<br/>`make test_c99_tls_pic` |
| **Computed Goto (`&&label` / `goto *`)** | PEG/Parser/Sema（`C99-SEMA-012` 負例検査）/Lowering/LIR（`%blockaddr`, `%indirect-br`）/全 5 バックエンド（x86-64, AArch64, Portable C `-std=c99 -pedantic`, Wasm32, Scheme）＋`<lir-vm>`（Fail-Closed トラップ）へ一貫統合。仮想ハブ＆`eq?` キャッシュにより 256-way CFG の二乗爆発を防止 | `make test_c99_computed_goto`<br/>`make test_backend_opcode_conformance` |
| **CPython `--with-computed-gotos`** | `CC=bin/proteus-cc ./configure --with-computed-gotos` で自動検出（`HAVE_COMPUTED_GOTOS 1`, `USE_COMPUTED_GOTOS 1`）。`Python/ceval.c`（`opcode_targets[256]` 有効）のコンパイルは **288 MiB / 3.80s**（予算上限 1.5 GiB / 4.0s 以内、P3 switch は 264 MiB / 2.82s） | `make test_cpython_tu_budget` |
| **動的 C 拡張 `*.cpython-312-x86_64-linux-gnu.so`** | `build_all` 完了：**62 / 62 共有拡張モジュールビルド成功**（`Checked 110 modules: 31 built-in, 62 shared, 0 failed on import`、`_decimal` は ANSI 64-bit `libmpdec` 構成）、全 62 `.so` で **`TEXTREL` = 0 件**。40+ 拡張＋4 スレッド TLS 並行＋バイトコード負荷テストで GCC P4 と 100% バイト完全一致 | `make test_cpython_p4` |

> [!NOTE]
> CPython 3.12 拡張モジュール一式のビルド過程で、追加の C11/GNU 互換性 3 点もあわせて修正した（C23/GNU `#warning` プリプロセッサ指令により `_md5`/`_sha1`/`_sha2`/`_sha3` の HACL\* 実装が完動、ISO C99 §6.4.4.4p10 の plain signed-`char` 文字リテラル符号拡張 `'\x80'..'\xff' → -128..-1` により `_pickle` プロトコル 0〜5 全一致、x86-64 ピープホールの `mov-sized`/`movzx-sized`/`movsx` 宛先オペランド解析修正により `Objects/obmalloc.c` のサウンドネスを確立）。

### 5.2 バイトコードディスパッチ性能ベースライン（`python_proteus` vs `python_gcc`）

実行環境: Ubuntu 24.04（WSL2 x86_64）, GCC `13.3.0`（`-O3`）, `proteus-cc`（`-O`）, `CPYTHON_P4_BENCH_RUNS=5`（5 回実行中央値・全 4 バイナリで計算チェックサム完全一致: `loop_arith=283620736, fib_26=121393, state_machine=1425418, comprehension=25547840`）。

| バイナリ構成 | 合計 (ms) | `loop_arith` (ms) | `fib_26` (ms) | `state_machine` (ms) | `comprehension` (ms) | vs `gcc_p4` 倍率 |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **`proteus_p4_cgoto`** (`USE_COMPUTED_GOTOS=1`) | **546.3** | 223.4 | 59.6 | 159.5 | 103.7 | 5.13x |
| **`proteus_p3_switch`** (`USE_COMPUTED_GOTOS=0`) | **501.8** | 226.6 | 60.8 | 127.2 | 87.2 | 4.72x |
| **`gcc_p4_cgoto`** (`gcc -O3`, computed-goto) | **106.4** | 39.2 | 16.4 | 30.1 | 20.8 | 1.00x |
| **`gcc_p3_switch`** (`gcc -O3`, switch) | **108.7** | 38.7 | 17.9 | 31.7 | 20.3 | 1.02x |

- **分析と今後の最適化余地**:
  - `proteus_p4_cgoto` は `loop_arith`（`223.4ms` vs `226.6ms`）および `fib_26`（`59.6ms` vs `60.8ms`）で `proteus_p3_switch` を上回った一方、分岐密度の高い `state_machine` / `comprehension` ではわずかに劣後した。
  - 主因は、256-way `%indirect-br` を含む `_PyEval_EvalFrameDefault` に対して CFG 爆発防止のため `132b` mem2reg と `133c` 線形スキャンレジスタ割付を安全バイパスしており、ホット変数（`next_instr`, `stack_pointer`, `opcode`）が Callee-saved レジスタではなくスタックスロット経由となっている点にある。
  - Phase O5（[#1301](../issues/closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)）で仮想ハブ縮約 CFG 上のグラフ彩色レジスタ割付を `%indirect-br` 関数へ開放することで、`proteus_p4_cgoto` の間接分岐予測利得をフルに引き出せる見込みである。

---

## 6. Tier 1 公式 `Lib/test` 差動検証 ＆ オブジェクト二分探索実績（Issue #1321）

[Issue #1321](../issues/closed/1000-1499/1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md) により、CPython 3.12.12 公式テストスイート（`python -B -m test -u none`）を `python_gcc` との差動オラクルで自動検証する Tier 1 ハーネス（[tests/c99/test_cpython_official_core.sh](../../tests/c99/test_cpython_official_core.sh)）および、192 個の `.o`（`Programs/python.o` + `libpython3.12.a` 全 191 オブジェクト）から $\lceil \log_2 192 \rceil = 8$ 回のハイブリッド再リンクで犯人 TU を自動特定する二分探索基盤（[scripts/bisect_cpython_objects.sh](../../scripts/bisect_cpython_objects.sh)）を構築・実証した。

### 6.1 Tier 1 構成 ＆ 公式差動検証サマリー

- **独立 Tier 1 ビルド構成**: `build/cpython312_{gcc,proteus}_tier1` へ `Modules/Setup.local` で 30 種の純標準 `*static*` C 拡張（`array`, `_bisect`, `_contextvars`, `_csv`, `_datetime`, `_heapq`, `_json`, `_opcode`, `_pickle`, `_queue`, `_random`, `_statistics`, `_struct`, `binascii`, `cmath`, `math`, `select`, `unicodedata`, `fcntl`, `grp`, `mmap`, `_posixsubprocess`, `resource`, `termios`, `zlib`, `_md5`, `_sha1`, `_sha2`, `_sha3`, `_blake2`）を組み込み、`make libpython3.12.a python pybuilddir.txt` を完走（**191/191 同一アーカイブメンバー構成**、61 組み込みモジュール、`-m test --list-tests` = 492 スイート認識）。
- **ハイブリッド再リンク ABI 整合**: `Include/internal/pycore_tracemalloc.h` が `#ifdef __GNUC__` 下でのみ `tracemalloc_frame` に `__attribute__((packed))` を付与するため、GCC 側 Tier 1 を `CFLAGS="-O2 -Dpacked="` でビルドして `sizeof(_PyRuntimeState) == 459,288 B` を完全一致させ、任意サブセットの GCC/Proteus `.o` 混在リンクを実現。

| 検証ゲート | 対象規模 | 結果内訳 | 退行件数 | 備考 |
| :--- | :---: | :--- | :---: | :--- |
| **`make test_cpython_official_smoke`** | 公式 25 スイート | `MATCH_PASS=21`, `MATCH_SKIP=1`, `BOTH_NONPASS=3` | **0** | `-u none --timeout=60` |
| **`make test_cpython_official_core`** | 公式 **101 スイート** | `MATCH_PASS=82`, `MATCH_SKIP=2`, `BOTH_NONPASS=17` | **0** | 累計 `proteus=121.87s` vs `gcc=66.54s`（**1.83x**）<br/>JSON 証跡: `build/cpython312_test_report.json` |
| **`make test_bisect_cpython_self`** | 192 `.o` 故障注入 | `getversion.o` (`Python/getversion.c`) を **8 ステップ** で特定 | **0** | `Single-TU repro: true`（$\le 8$ ステップ要件 PASS） |

> [!NOTE]
> `BOTH_NONPASS` の 17 スイート（`test_int`, `test_exceptions`, `test_gc`, `test_functools`, `test_ast`, `test_codecs`, `test_dataclasses`, `test_weakref`, `test_random`, `test_unicodedata`, `test_coroutines`, `test_types`, `test_super`, `test_format`, `test_call`, `test_reprlib`, `test_dis`）はいずれも Tier 1 の `--disable-test-modules` 静的構成で `_testcapi` / `_socket` 等が未搭載なことに起因し、`python_gcc` と `python_proteus` で同一の非 PASS 挙動（クラッシュ 0 件）を示した。全動的拡張 `.so` 込みの全 492 スイート検証は後続 Tier 2（[#1322](../issues/closed/1000-1499/1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)）で完遂した。

### 6.2 公式 `Lib/test` ＋ オブジェクト二分探索で発見・修正した実コンパイラ不具合

Tier 1 コア 101 スイートの初回実行で 2 件の実退行を検出し、`scripts/bisect_cpython_objects.sh` による実戦二分探索で即座に原因 TU を 1 ファイルへ絞り込んで根本修正・回帰テスト化した:

1. **`test_patma`（`sys.settrace` 6/312 FAIL）→ 8 ステップで `Python/instrumentation.c` を特定**:
   - **根本原因**: `src/frontends/c99/c99_lower_mir.scm` の `%c99-lower-load-chunk-gpr!` が 3/5/6/7 バイトの非 2 冪構造体チャンクを `%ret`（`%rax`）経由で組み立てていたため、15 バイト構造体 `_Py_LocalMonitors` を `(%rax, %rdx)` で値返しする際に後半 7 バイトのロードが `%rax` を破壊していた。
   - **修正 ＆ 回帰固定**: `%tmp0`/`%tmp1` スクラッチ経由で `dst-reg` へ直接組み立てるよう修正し、[test_c99_struct_union_layout.sh](../../tests/c99/test_c99_struct_union_layout.sh) に 11/13/14/15 バイト構造体値返しの GCC クロスリンク回帰テスト（`-O0`/`-O`）を追加。`test_patma` 全 312/312 ケース PASS。
2. **`test_ast`（`test_recursion_direct` SIGSEGV）→ 7 ステップで `Python/Python-ast.c` を特定**:
   - **根本原因**: `obj2ast_expr` の 30 種 AST ノード分岐内にある 133 個のアドレス取得ローカル変数が `%c99-prebind-local-aggregates!` で関数先頭にフラット配置され、1 フレーム **3,320 B（`0xcf8`）**（GCC は `152 B`）を消費していたため、既定 8 MiB スタック上で `C_RECURSION_LIMIT = 10000` に到達する前にスタックオーバーフローしていた。
   - **修正 ＆ 回帰固定**: ISO C99 §6.2.4 に従い、生存期間が互いに素な兄弟レキシカルブロックの Region A / Region B スタックスロットを重ね合わせる最適化を `src/frontends/c99/c99_lower_abi.scm`・`src/frontends/c99/c99_lower_mir.scm` へ実装（ラベルを含むブロックでの後方 `goto` エイリアシング防止のため直接宣言を先行束縛）。`obj2ast_expr` のフレームサイズは **3,320 B → 248 B（`0xf8`, -92.5% / 13.4× 縮小）** となり既定 8 MiB スタックで `RecursionError` を正常送出。[test_c99_pointers_and_escape.sh](../../tests/c99/test_c99_pointers_and_escape.sh) に深再帰（depth=8000）＋後方 `goto` 非エイリアシング回帰テストを追加。

---

## 7. Tier 2 公式 `regrtest` 全 492 スイート差動検証 ＆ フル `build_all` 実績（Issue #1322）

[Issue #1322](../issues/closed/1000-1499/1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md) により、`--with-computed-gotos --without-ensurepip`（全テスト拡張有効）のフル `make build_all`（`sharedmods` + `checksharedmods` + `Programs/_testembed`）および公式 `python -B -m test --list-tests` **全 492 スイート**（ドット区切り `test.test_asyncio.*`, `test.test_concurrent_futures.*`, `test.test_multiprocessing_*`, `test.test_gdb.*` 含む）の GCC 差動オラクル検証（[tests/c99/test_cpython_official_full.sh](../../tests/c99/test_cpython_official_full.sh) / `make test_cpython_official_full`）を完遂した。

### 7.1 `make build_all` ＆ 全 73 動的拡張 `.so` 監査結果

| 監査項目 | 結果 | 備考 |
| :--- | :---: | :--- |
| **動的拡張 `.so` 本数** | **73 / 73**（GCC と完全一致） | 31 built-in + 73 shared（`_sqlite3`, `_decimal`, `_ctypes`, `_ssl`, `_socket`, `_testcapi`, `_testinternalcapi`, `_testbuffer`, `_testclinic`, `_ctypes_test`, `xxlimited` 等すべて含む、0 disabled / 0 failed on import） |
| **`readelf -d` `TEXTREL` 検査** | **0 / 73** | 全 73 `.so` モジュールで `TEXTREL` ゼロ |
| **`make checksharedmods`** | **PASS（両者一致）** | `Checked 111 modules (31 built-in, 73 shared, 0 disabled, 0 failed on import)` |
| **`Programs/_testembed` ＆ `test_embed`** | **58 / 58 リスト一致・`test_embed` 71/71 PASS** | `build/cpython312_{gcc,proteus}_tier2/Programs/_testembed --list` 完全一致 |
| **Computed Goto 検出** | `HAVE_COMPUTED_GOTOS=1`, `USE_COMPUTED_GOTOS=1` | `Python/ceval.c` の `_PyEval_EvalFrameDefault` フレームサイズ **`5,480 B → 440 B`（-92.0%）** へ大幅縮小 |

### 7.2 公式 `regrtest` 全 492 スイート GCC 差動オラクル結果

実行条件: `-B -m test -u none --timeout=60`（隔離 `--tempdir`・プロセスグループタイムアウト制御・不一致時同一条件リトライ 1 回・`MemoryMax=7500M`、`build/cpython312_full_test_report.json` ＆ `build/cpython312_full_test_summary.md` 生成）。

| 判定カテゴリ | スイート数 | 内訳・備考 |
| :--- | :---: | :--- |
| **`MATCH_PASS`** | **456** | GCC・Proteus ともに全テスト PASS（`test_sqlite3` 474/474、`test_embed` 71/71、`test_call` 181/181、`test_isinstance` 23/23、`test_peg_generator` 92/92、`test_asyncio.*` / `test_multiprocessing_*` 全一致） |
| **`MATCH_SKIP`** | **24** | 両者同一 SKIP（Windows/macOS 固有・ホスト未導入 `_lzma`/`_dbm`/`_tkinter` 等） |
| **`MATCH_FAIL`** | **9** | 両者同一非 PASS（`-u none` 無効リソース依存 9 件: `test_curses`, `test_ossaudiodev`, `test_smtpnet`, `test_socketserver`, `test_urllib2net`, `test_urllibnet`, `test_winsound`, `test_xmlrpc_net`, `test_zipfile64`） |
| **`FLAKY_ENV`** | **0** | リトライ揺らぎゼロ |
| **`TRACKED_FEATURE_GAP`** | **3 → 0** | Tier 2 初回計測時の未実装機能ギャップ 3 件はすべて後続 Issue で完全解消（残ギャップ **0 件**）:<br/>• `test_ctypes`（Tier 2 時点 521/524 PASS → **[#1386](../issues/closed/1000-1499/1386-c99-x86-64-x87-80bit-long-double-abi-for-libffi-and-ctypes.md) 完了により 524/524 100% PASS 解消済**）<br/>• `test.test_gdb.test_misc`・`test.test_gdb.test_pretty_print`（DWARF-4 `.debug_info` 型・静的関数 DIE ＆ `.debug_frame` → **[#1387](../issues/closed/1000-1499/1387-c99-dwarf4-debug-info-type-and-static-subprogram-dies-for-gdb.md) 完了により 5/5 `MATCH_PASS`・`-u cpu` 27/27 OK 完全解消済**） |
| **`COMPILER_REGRESSION`** | **0** | **未追跡コンパイラ退行 0 件・クラッシュ 0 件（489/492 = 99.4% が GCC と完全一致）** |
| **累計実行時間** | `1134.73s` vs `818.69s` | 全 492 スイート累計で GCC `-O3` 比 **`1.39x`** |

### 7.3 Tier 2 フルスイート検証で発見・修正した実コンパイラ不具合 3 件 ＆ 性能改善

1. **`test_embed` / `test_ctypes` SIGSEGV → `src/lir/134_lir_frame_finalize.scm` の `alloca()` `%fp` フレーム過小割当修正**:
   - **根本原因**: `has-alloca?` 関数は `%sp` を `%fp`（`%rbp`）へ書き換えた後に Pass 134 へ渡されるため、`%sp` のみを走査する `lir-ff-scan-min-neg-and-calls` が `min-neg = 0` を返し、`-O` で `_ctypes_callproc` / `callbacks` のフレームを `sub $0x10, %rsp` へ誤縮小して全ローカル変数を `%rsp` 下位へ露出していた（ポインタ渡し専用エスケープバッファの `esc-top` 見落としも同時修正）。
   - **修正 ＆ 回帰固定**: `lir-ff-scan-min-fp-neg`・`esc-top` 下限反映・`safe-shrink?` Fail-Closed ガードを実装し、[test_c99_pointers_and_escape.sh](../../tests/c99/test_c99_pointers_and_escape.sh)（3.2/3.3）で回帰固定。`test_embed` 71/71 PASS、`test_ctypes` クラッシュ解消（521/524 PASS）。
2. **`test_call` / `test_isinstance` 深再帰スタック枯渇 → `_PyEval_EvalFrameDefault` フレーム 92.0% 縮小（`5,480 B → 440 B`）**:
   - **根本原因**: `c-computed-goto`（`DISPATCH()`）・ブロック先頭ラベル（`PREDICTED(OP):`）・ネスト `switch` 内の `case`/`default` がレキシカルブロックのスタックスロット重畳を阻害していた。
   - **修正 ＆ 回帰固定**: `c99_lower_abi.scm`・`c99_lower_mir.scm` で跳出専用 `c-computed-goto`、先頭限定ラベル（`%c99-strip-leading-block-labels`）、ネスト `switch` 内ラベルを安全に許容し、`_PyEval_EvalFrameDefault` フレームを **`0x1568 (5,480 B) → 0x1b8 (440 B)`（-92.0% / 12.5× 縮小、GCC `-O3` は `360 B`）** へ圧縮。[test_c99_computed_goto.sh](../../tests/c99/test_c99_computed_goto.sh)（8）で回帰固定。`test_call` 181/181 PASS、`test_isinstance` 23/23 PASS（既定 8 MiB スタック）。
   - **副次的性能向上（Tier 2 `--with-computed-gotos` 5 回中央値）**: 4 マイクロベンチマーク合計で **`proteus_t2_cgoto = 309.4 ms`**（`loop_arith=153.5, fib_26=41.0, state_machine=52.3, comprehension=62.6`）vs `gcc_t2_cgoto = 91.6 ms` = **`3.38x`**（Phase P4 時点の `5.13x` から **-34% 高速化**）。
3. **`test_peg_generator` 22 失敗 → `src/driver/c_driver.scm` 位置依存リンカフラグ順序保存（`-Wl,--whole-archive`）**:
   - **根本原因**: `c-link-objects` が全 `-Wl,*` フラグを全入力オブジェクトの手前へ一括配置していたため、`setuptools` の `parse.o -Wl,--whole-archive libparse.a -Wl,--no-whole-archive` が無効化され `PyInit_parse` が欠落していた（さらに `CFLAGS` にホスト `-isystem`・`LDFLAGS` に Ubuntu 標準の `-Wl,-Bsymbolic-functions` を設定して `_PyPegen_parse` の動的シンボル割り込みを防止）。
   - **修正 ＆ 回帰固定**: `*c99-driver-pos-link-items*` により入力 `.o`/`.a`/`.so` と `-Wl,*`/`-Xlinker`/`-L`/`-l` の CLI 出現順を厳密保持。[test_c99_fpic_shared.sh](../../tests/c99/test_c99_fpic_shared.sh)（5）で回帰固定。`test_peg_generator` 92/92 PASS。

---

## 8. ロードマップ ＆ CPython 3.13〜3.15 展望

- **CPython 3.12 完動（P0〜P4 ＆ Tier 1/Tier 2 全 492 スイート完了）**: 本設計書（`CS-03`）、[#1256](../issues/closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)〜[#1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)、[#1321](../issues/closed/1000-1499/1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md)（Tier 1 101 スイート 0 退行 + オブジェクト二分探索）、[#1322](../issues/closed/1000-1499/1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)（Tier 2 73/73 `.so` 0 `TEXTREL` + 全 492 スイート 0 未追跡退行）。
- **CPython 3.12 残余機能ギャップ（0 件 — 全件解消完了）**: [#1386](../issues/closed/1000-1499/1386-c99-x86-64-x87-80bit-long-double-abi-for-libffi-and-ctypes.md)（x87 80-bit `long double` / `test_ctypes` **524/524 PASS 完了**）、[#1387](../issues/closed/1000-1499/1387-c99-dwarf4-debug-info-type-and-static-subprogram-dies-for-gdb.md)（DWARF-4 `.debug_info` 型・静的関数 DIE ＆ `.debug_frame` / `test_gdb` **5/5 `MATCH_PASS`・`-u cpu` 27/27 OK 完了**）。
- **CPython 3.13（[#1262](../issues/1262-cpython-3-13-compilation-mimalloc-and-free-threaded-build.md)）**: 標準 GIL ビルド、内蔵 `Objects/mimalloc/`、`pycore_atomic.h`、実験的 Free-Threaded（`--disable-gil` / `python3.13t`）。
- **CPython 3.14（[#1263](../issues/1263-cpython-3-14-compilation-official-free-threaded-and-tail-call-interpreter.md)）**: 公開ヘッダ `Python.h` C11 要件、公式 Free-Threaded（PEP 779, `python3.14t`）、Tail-Calling インタプリタ（`musttail`）評価。
- **CPython 3.15（[#1264](../issues/1264-cpython-3-15-compilation-abi3t-mimalloc-raw-and-jit-tracing.md)）**: Free-Threaded `mimalloc` Raw 必須化、`abi3t` 安定 ABI、`PEP 782`/`PEP 788` C-API 更新、実験的トレース JIT 構成検証。

---

## 9. Issue トレーサビリティマトリクス

| Phase | Issue ID | 概要 | ステータス |
| :---: | :---: | :--- | :---: |
| **P0** | [#1256](../issues/closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md) | CPython 3.12.12 ベースライン実測・再現可能プローブハーネス・ギャップ台帳・`CS-03` 策定 | Closed |
| **P1** | [#1257](../issues/closed/1000-1499/1257-cpython-phase-p1-c11-core-syntax-and-semantics.md) | C11 中核構文・意味解析拡張（＋`L"..."` ワイド文字列 `i32*` 型付け） | Closed |
| **P2** | [#1258](../issues/closed/1000-1499/1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md) | GNU ビルトイン・`_Atomic` RMW・fn-ptr↔`void*` 変換・`configure` リンク停滞調査・ドライバ互換 | Closed |
| **P3** | [#1259](../issues/closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md) | コア `libpython` / `python` ビルド・`TIMEOUT` 4 TU 解消・基本回帰実証 | Closed |
| **P4** | [#1260](../issues/closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md) | 動的拡張 `.so`（62/62, 0 `TEXTREL`）・`-fPIC` ELF TLS（`GOTTPOFF`）・Computed Goto 実装と性能実証 | Closed |
| **Tier 1** | [#1321](../issues/closed/1000-1499/1321-cpython-312-official-lib-test-tier1-diff-and-object-bisect.md) | CPython 3.12 公式 `Lib/test` Tier 1 差動検証（101 スイート 0 退行）＆ オブジェクト二分探索基盤 | Closed |
| **Tier 2** | [#1322](../issues/closed/1000-1499/1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md) | CPython 3.12 公式 `regrtest` Tier 2（73/73 `.so` 0 `TEXTREL`・全 492 スイート 0 未追跡退行）差動検証・実不具合 3 件修正 | Closed |
| **Ext-f80** | [#1386](../issues/closed/1000-1499/1386-c99-x86-64-x87-80bit-long-double-abi-for-libffi-and-ctypes.md) | x86-64 SysV ABI 80-bit x87 `long double`（`f80`）対応（`test_ctypes` **524/524 PASS**） | Closed |
| **Ext-GDB** | [#1387](../issues/closed/1000-1499/1387-c99-dwarf4-debug-info-type-and-static-subprogram-dies-for-gdb.md) | DWARF-4 `.debug_info` 型・静的関数 DIE ＆ `.debug_frame` 出力（`test_gdb` **5/5 `MATCH_PASS`・`-u cpu` 27/27 OK**） | Closed |
| **3.13** | [#1262](../issues/1262-cpython-3-13-compilation-mimalloc-and-free-threaded-build.md) | CPython 3.13 コンパイル対応（`mimalloc` / 実験的 Free-Threaded） | Open (New) |
| **3.14** | [#1263](../issues/1263-cpython-3-14-compilation-official-free-threaded-and-tail-call-interpreter.md) | CPython 3.14 コンパイル対応（PEP 779 / `musttail` 評価） | Open (New) |
| **3.15** | [#1264](../issues/1264-cpython-3-15-compilation-abi3t-mimalloc-raw-and-jit-tracing.md) | CPython 3.15 コンパイル対応（`mimalloc` Raw / `abi3t` / JIT 構成検証） | Open (New) |
