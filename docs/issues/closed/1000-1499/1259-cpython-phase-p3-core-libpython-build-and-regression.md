---
ID: 1259
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] CPython 3.12 Phase P3: コア libpython ＆ python 実行ファイルビルド・Local-Exec ELF TLS・残余 5 FAIL/大型 TU 解消および基本回帰実証 (ID: 1259)

## 1. 概要 / Summary
Phase P2 完了時点の実測ベースラインを踏まえ、CPython 3.12.12 コア（`Objects/`, `Python/`, `Parser/`, 組み込み `Modules/`, および `Python/asm_trampoline.S`）を `--without-computed-gotos` 構成で `bin/proteus-cc` によりフルビルドし、`libpython3.12.a`（**155/155 オブジェクト・9.7 MB**）および `python` 実行ファイル（**6.2 MB**）のリンク・起動・GCC ビルド版との差動回帰一致を実証した。

### Phase P3 完了時点の実測結果（2026-12-26）
- **CPython 3.12.12 `./configure` & フルビルド**: `./configure CC=$PWD/bin/proteus-cc --without-computed-gotos --disable-test-modules --without-ensurepip` 完走後、`make -j2 libpython3.12.a python`（`systemd-run --scope -p MemoryMax=7500M -p MemorySwapMax=0` 下）で **`_freeze_module` / `_bootstrap_python` / `deepfreeze.py` / `libpython3.12.a`（155/155 `.o`・9.7 MB）/ `python`（6.2 MB）** を完遂。
- **リソース安全性・大型 TU 高速化**: `(!gc none)` + 32 GB `MAP_NORESERVE` 構成下での O(N²) メモリ／時間膨張（`pystate.c`, `pylifecycle.c`, `ceval.c`, `parser.c`, `unicodeobject.c`, `posixmodule.c`）を解消し、全 6 大型 TU が `-O`・`MemoryMax=4500M -p MemorySwapMax=0` 内で 3.3–9.2s・RSS 2.1–3.4 GB で完走（`build/cpython312_proteus` 全体ビルド約 3m30s）。
- **追加で特定・修正したコンパイラ不具合**:
  1. **CWE-400 `calc-line-col` O(N²) 停滞**: [runtime.scm](../../../../src/peg/runtime.scm) で `(string-length text)` をループ外へ移動し、[parser.scm](../../../../src/frontends/c99/parser.scm) で O(log N) 行開始検索を利用（`dynload_no_soabi.i` が >20s 停滞から **0.88s** `C99-PARSE-001` へ短縮）。
  2. **静的 Flexible Array Member (FAM) 初期化子ドロップ**: [sema.scm](../../../../src/frontends/c99/sema.scm) と [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm) を修正（`Objects/dictobject.c` `empty_keys_struct`）。
  3. **`lir-compact-stack-slots` / `lir-color-stack-slots` フレームシフト上書き**: [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) で呼び出し時の `shift` 拡張と `arg-ivs` ガードを修正（`symtable.c`）。
  4. **`x86-fold-copy-test-jcc-insts` フォールスルー誤変換**: [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) に `x86-fctj-no-fallthrough?` および `x86-jt-target?` ガードを追加（`Python/compile.c` `docstring ? docstring : Py_None`）。
  5. **`x86-rsp-slot-dead-dfs` / `x86-xmm-dead-next?` / `x86-rsp-win-stops?` 未処理 raw-asm 制御フロー落下**: [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) で未処理 `j*`/`call`/`ret`/`leave`/`syscall`/`int`/`ud2`/非インデント raw-asm を Fail-Closed 拒否（`compiler_unwind_fblock` 13-case switch jump-table で引数スピルが削除されていた不具合）。
  6. **`-Xlinker` ドライバ互換**: [c_driver.scm](../../../../src/driver/c_driver.scm) で `-Xlinker <arg>` を `%c-drv-validate-wl-arg!`（`c99-assert-safe-arg!` 検証済み）経由で `-Wl,<arg>` として転送。
- **差動回帰検証（`make test_cpython_p3`）**:
  - `b1_smoke`（`sys`, `os`, `json`, クロージャ・ジェネレータ・継承・例外・多倍長整数）: **exit=0・8 行完全一致**
  - `b2_stdlib`（`re`, `collections`, `itertools`, `io`, `functools`, `dataclasses`, `operator`, `codecs`, `ast`, `symtable`, `difflib`, `enum`, `heapq`, `bisect`, `copy`, `string`, `weakref`, 純 Python `async`/`await` コルーチンスケジューラ）: **exit=0・18 行完全一致**
  - `b3_threading_tls`（6 スレッド `threading.local()` TLS 隔離・`Barrier`・再帰・例外隔離・`gc.collect()`）: **exit=0・7 行完全一致**
  - `b4_unittest`（`unittest.TestCase`, `subTest`, `assertRaises`, `assertRaisesRegex`, `setUp`/`tearDown`, `assertAlmostEqual`, `TextTestRunner`）: **exit=0・1 行完全一致**
  - ※動的 C 拡張 `.so` モジュール（`math`, `_struct`, `binascii`, `_csv`, `_socket`/`asyncio`, `_sha2`）は静的コア `libpython3.12.a` には含まれず、Phase P4（[#1260](../../1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)）のスコープとして管理する。

### Phase P2 完了時点の実測ベースライン（事前プローブ確定値）
- **CPython `./configure` 完走済み**: `./configure CC=bin/proteus-cc --without-computed-gotos --disable-test-modules --without-ensurepip` が **21 秒・`RC=0`** で完走し、`Makefile`（`147,941 B`）・`pyconfig.h`（`56,291 B`）を生成済み。
- **コア 155 C TU Mode A プローブ**: **`146/155` PASS（94.2%）/ `5` FAIL / `4` TIMEOUT**（P0 `102/155` から **+44 TU**、`C99-SEMA-003`・`C99-SEMA-005` は **0 件**）。
- **`Python/dynload_shlib.c` 解明済み**: `Makefile` の `-DSOABI='"cpython-312-x86_64-linux-gnu"'` を付与すると **`1.28s`・`RC=0`・`4,032 B` ELF64 `.o`** で即座に通過（未定義 `SOABI` による PEG 初期化子バックトラックがタイムアウト原因）。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-49 Proteus CPython 3.12 (C11) コンパイル設計書（Phase P0 実測ベースライン）](../../../designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md)
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-47 Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証設計書](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
- 前提 Issue:
  - [Issue #1256 (Phase P0: ベースライン実測・ギャップ台帳化)](./1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)
  - [Issue #1257 (Phase P1: C11 中核構文・意味解析拡張)](./1257-cpython-phase-p1-c11-core-syntax-and-semantics.md)
  - [Issue #1258 (Phase P2: GNU ビルトイン・`_Atomic` 暗黙 RMW・ドライバ互換拡張)](./1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md)
- 後続 Issue:
  - [Issue #1260 (Phase P4: 動的拡張 `.so`・ELF TLS（PIC）・Computed Goto 実装と性能実証)](../../1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [c99.peg](../../../../src/peg/grammars/c99.peg) — `_Thread_local` / `__thread` 構文
- [x] [runtime.scm](../../../../src/peg/runtime.scm) — `calc-line-col` の `string-length` ループ外ホイスト（CWE-400 O(N²) 解消）
- [x] [parser.scm](../../../../src/frontends/c99/parser.scm) — `_Thread_local` / `__thread` 記憶クラスパース・O(log N) 行番号検索
- [x] [generated_c99_parser.scm](../../../../src/frontends/c99/generated_c99_parser.scm) — 文法変更時の決定論的再生成物
- [x] [preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm) — `__STDC_NO_THREADS__` / `__has_feature(c_thread_local)` 境界の監査・同期
- [x] [lexer.scm](../../../../src/frontends/c99/lexer.scm) — C11/TLS 字句対応
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm) — `thread-local` 記憶クラス検証、`void*` 演算（`c99-posix-compat`）、`__asm__("sym")` 関数ラベルリダイレクト、静的 FAM 初期化子許可
- [x] [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) — TLS 変数アドレス取得（`%c-tls-addr`）降下
- [x] [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm) — ABI / TLS 補助
- [x] [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm) — `.tbss` / `.tdata` TLS データ送出、静的 FAM 初期化サイズ拡張
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm) — `.S` アセンブリ通過経路、`-fPIC` + TLS Fail-Closed（`C99-TLS-001`）、`-Xlinker` 安全転送
- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm) — TLS 命令／データ句定義
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) — 新規 LIR 命令 SSOT 定義（SSOT 120 opcodes）
- [x] [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) — TLS 命令・データ句の Fail-Closed 検証
- [x] [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm) — `<lir-vm>` 互換セマンティクス
- [x] [128_lir_branch_fusion.scm](../../../../src/lir/128_lir_branch_fusion.scm) / [132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm) / [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) — LIR 最適化同期
- [x] [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) / [133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm) / [133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm) / [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm) / [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) — 大型 TU O(N²) 膨張解消＆`shift` フレームシフト修正
- [x] [data_and_stubs.scm](../../../../src/backends/common/data_and_stubs.scm) — `.tbss` / `.tdata` 分離出力ヘルパー
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm) / [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) — Local-Exec `fs:[sym@TPOFF]`・`SHF_TLS`/`STT_TLS`/`R_X86_64_TPOFF32` 生成
- [x] [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm) / [143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm) / [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) — ゼロ割当文字列走査・`x86-fold-copy-test-jcc-insts` フォールスルー修正・未処理 raw-asm CF Fail-Closed 化
- [x] [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm) / [150b_aarch64_emit.scm](../../../../src/backends/aarch64/150b_aarch64_emit.scm) — 4 バックエンド整合
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm) / [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) / [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm) — Portable C `_Thread_local` 出力
- [x] [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm) / [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm) — Wasm32 オペコード網羅契約同期
- [x] [test_c99.mk](../../../../mk/test_c99.mk) — `test_c99_tls_le` / `test_cpython_p3` ターゲット追加
- [x] [test_c99_c11_core.scm](../../../../tests/c99/test_c99_c11_core.scm) / [test_c99_c11_core.sh](../../../../tests/c99/test_c99_c11_core.sh) — `__STDC_NO_THREADS__` 契約更新
- [x] [test_c99_tls_le.scm](../../../../tests/c99/test_c99_tls_le.scm) / [test_c99_tls_le.sh](../../../../tests/c99/test_c99_tls_le.sh) — TLS LE 単体 15/15・E2E 10/10（Test 7: CWE-400, Test 8: FAM, Test 9: ternary `-O`, Test 10: switch jump-table param spill）
- [x] [test_cpython_p3_build.sh](../../../../tests/c99/test_cpython_p3_build.sh) — CPython 3.12.12 Phase P3 差動回帰ハーネス（SHA-256 固定・CWE-22 パス検査・`-j2` + cgroup メモリ上限）

---

## 4. セキュリティ / 脅威分析 (Threat Analysis)
- **CWE-400（Algorithmic Complexity / PEG Backtracking DoS）**:
  - `calc-line-col` の O(N²) 走査を解消し、`parser.scm` で O(log N) 行開始検索を使用。Test 7（~200 KB 不正 `SOABI` 初期化子）で 5s 以内（実測 0.88s）に `C99-PARSE-001` 終了を実証。
- **CWE-362 / CWE-820（Thread State Corruption / Broken TLS Isolation）**:
  - ELF `SHF_TLS` セクション（`.tbss` / `.tdata`）、`STT_TLS` シンボル、`R_X86_64_TPOFF32` `fs:` 相対アドレッシングを実装し、4 スレッド `pthread`（Test 2）および 6 スレッド Python `threading.local()` 隔離（`b3_threading_tls`）で実証。
- **CWE-704 / CWE-843（Type Confusion on LFS `rlimit`/`rlimit64`）**:
  - `__REDIRECT_NTH` / `__asm__("getrlimit64")` シンボルリダイレクトで解決（Test 5）。
- **CWE-78 / CWE-22 / CWE-494（Build/Link Harness Injection, Path Traversal & Tarball Integrity）**:
  - `test_cpython_p3_build.sh` で `Python-3.12.12.tar.xz` SHA-256（`fb85a13414b028c49ba18bbd523c2d055a30b56b18b92ce454ea2c51edc656c4`）固定検証および tar エントリ `..`/先頭 `/` 拒否を実施。`-Xlinker` も `%c-drv-validate-wl-arg!`（`c99-assert-safe-arg!`）で検証。

---

## 5. 検証結果サマリー / Verification Summary (2026-12-26)
| ゲート / スイート | 結果 |
| :--- | :--- |
| `make verify_zero_gauche` | **PASS**（ゼロ Gauche 依存） |
| `make lint_sexpr` & `make test_lint_sexpr` | **PASS**（682 files / 27 unit tests） |
| `make test_r7rs_traceability` | **PASS**（196 `.sld` / 86 `.scm`） |
| `make check_scheme_no_diff` | **PASS**（**0 diff lines**, baseline=`db01aab`） |
| `make test_c99_tls_le`（ブートストラップ前後） | **PASS**（Unit **15/15**, E2E **10/10**） |
| `make test_cpython_p3`（ブートストラップ前後） | **PASS**（155/155 `.o`, `b1_smoke`/`b2_stdlib`/`b3_threading_tls`/`b4_unittest` 全一致） |
| `make test_c99_c11_core` | **PASS**（Unit **33/33**, E2E **14/14**） |
| `make test_c99_c11_p2` | **PASS**（Unit **21/21**, E2E **10/10**） |
| `make test_c99_bounds_sanitizer` | Unit **106/106 PASS**（※E2E はローカル `musl-1.2.5.tar.gz` 不在＆`musl.libc.org` SSL タイムアウトのため環境要因で未実行） |
| `make test_c99_pch_opt` | **PASS**（Unit **28/28**, E2E **18/18**） |
| `make test_c99_parse_sema_standalone` | **PASS** |
| `make test_c99_generated_parser_freshness` | **PASS** |
| `make test_c99_struct_union_layout` | **PASS**（Unit **89/89**, Oracle **4/4**） |
| `make test_backend_opcode_conformance` | **PASS**（8/8, SSOT 120: `115/111/103/111`, 負例 3/3） |
| `make test_backend_4way_diff` | **PASS**（24/24 × 4 バックエンド） |
| `make test_c_ubsan_diff` | **PASS** |
| `make test_lir_verifier` | **PASS**（**79/79**） |
| `JOBS=2 ./bootstrap.sh` | **PASS**（`stage2-modular == stage3-modular`, SHA-256 `00594bed09542ede6d79d4806585caf12e16bd727c92bcd5e82c0b86db92affd`） |
| `make -j2 jit cng vm proteus-cc` | **PASS** |
| リソース健全性（WSL2 12 GB RAM / 8 GB Swap） | 全工程で Swap 使用量 **76 KiB**・空き RAM **9–10 GiB** 維持 |

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_c99_tls_le` が 100% PASS（`SHF_TLS`/`STT_TLS`/`R_X86_64_TPOFF32` 検査、4 スレッド `pthread` TLS 隔離、Portable C UBSan、`-fPIC` + TLS `C99-TLS-001` 負例、PEG 不正初期化子バックトラック上限テスト、FAM・ternary・switch spill 回帰を含む）
- [x] CPython 3.12.12 `./configure CC=bin/proteus-cc --without-computed-gotos --disable-test-modules --without-ensurepip` および `make -j2 libpython3.12.a python`（メモリ保護上限下）が全 **155/155 オブジェクト** + `Python/asm_trampoline.S` + frozen/deepfreeze/getpath で完遂し、`python` 実行ファイルが起動すること
- [x] `python_proteus` と `python_gcc` の差動検証（スモーク `sys`/`os`/`json`、静的コア標準ライブラリ電池、`threading` 6 スレッド TLS 隔離、コア `unittest` サブセット）が **100% 出力一致・PASS** すること（動的 `.so` 拡張 `math`/`_struct`/`binascii`/`_socket` は Phase P4 `#1260` 対象）
- [x] バックエンド整合ゲート（`test_backend_opcode_conformance`, `test_backend_4way_diff`, `test_c_ubsan_diff`, `test_lir_verifier`）が全件 PASS すること
- [x] 既存 C99 回帰（`test_c99_c11_core`, `test_c99_c11_p2`, `test_c99_pch_opt`, `test_c99_parse_sema_standalone`, `test_c99_generated_parser_freshness`, `test_c99_struct_union_layout` 全件 PASS、`test_c99_bounds_sanitizer` Unit 106/106 PASS［E2E は `musl.libc.org` SSL タイムアウトのため未実行・既知環境制約］）
- [x] 必須品質ゲート（`make check_scheme_no_diff` 0 diff, `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `JOBS=2 ./bootstrap.sh` `stage2 == stage3`, `make -j2 jit cng vm proteus-cc`）が全件 PASS すること
