---
ID: 1256
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] CPython 3.12 Phase P0: C11 ベースライン実測および proteus-cc ギャップ台帳化 (ID: 1256)

## 1. 概要 / Summary
CPython 3.12（C11 実装）を Proteus の C フロントエンド（`proteus-cc`）で段階的にコンパイル可能にするためのベースライン実測フェーズ。
既存の外部 C コードベース実証（Lua 5.4.7 / Gauche 0.9.15: [#1022](./1022-gauche-0915-phase-g0-baseline-and-proteus-cc-gap-measurement.md)）の運用パターンに合わせ、**Phase P0 のスコープは純粋なベースライン確立・再現可能なプローブハーネス・定量ギャップ台帳・設計書策定（`DSN-33-49`）・後続 Issue フィードバックに限定**し、`src/`（コンパイラ／バックエンド本体）は無改変のまま完了した。

### 1.1 ピン留め対象ソース
- **CPython バージョン**: `3.12.12`
- **公式 URL**: `https://www.python.org/ftp/python/3.12.12/Python-3.12.12.tar.xz`
- **SHA-256**: `fb85a13414b028c49ba18bbd523c2d055a30b56b18b92ce454ea2c51edc656c4`（検証済み）
- **配置先**: `build/third_party/` 配下のみ（Git 管理外）

### 1.2 着手前（pre-P0）`proteus-cc` 現状ベースライン
- [c_driver.scm](../../../../src/driver/c_driver.scm): `-std=c11` / `-std=gnu11`（`gnu-ext?` 切替のみ）、`-rdynamic`、`-fwrapv`、`-fvisibility=*`、`-fno-*`、`-fPIC`、`-shared`、`-pthread`、`-M*`、`-include`、`-iquote`、`-Wl,*` を受理済み。
- [preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm)（L838）: `__STDC_VERSION__` は `"199901L"` 固定、`__has_builtin` / `__has_attribute` / `__has_feature` 未実装。
- [src/frontends/c99/include/](../../../../src/frontends/c99/include/): 内蔵ヘッダ **24 本**（トップレベル 21 本＋`sys/` 3 本）。`stdalign.h` / `stdnoreturn.h` は未収録。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-49 Proteus CPython 3.12 (C11) コンパイル ＆ 段階的 C11 拡張アーキテクチャ設計書](../../../designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md)（新規作成）
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-47 Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証設計書](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
- 関連・後続 Issue:
  - [Issue #1022 (Gauche 0.9.15 Phase G0/G1 ベースライン)](./1022-gauche-0915-phase-g0-baseline-and-proteus-cc-gap-measurement.md)
  - [Issue #1257 (Phase P1: C11 中核構文・意味解析拡張)](../../1257-cpython-phase-p1-c11-core-syntax-and-semantics.md)
  - [Issue #1258 (Phase P2: GNU ビルトイン・`_Atomic` 暗黙 RMW 降下・ドライバ互換拡張)](../../1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md)
  - [Issue #1259 (Phase P3: コア `libpython` ＆ `python` 実行ファイルビルドと基本回帰実証)](../../1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [Issue #1260 (Phase P4: 動的拡張 `.so`・ELF TLS・Computed Goto 実装と性能実証)](../../1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
  - [Issue #1262 (CPython 3.13)](../../1262-cpython-3-13-compilation-mimalloc-and-free-threaded-build.md) / [Issue #1263 (CPython 3.14)](../../1263-cpython-3-14-compilation-official-free-threaded-and-tail-call-interpreter.md) / [Issue #1264 (CPython 3.15)](../../1264-cpython-3-15-compilation-abi3t-mimalloc-raw-and-jit-tracing.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 作成・更新対象（Phase P0 成果物）
- [x] [test_cpython_p0_probe.sh](../../../../tests/c99/test_cpython_p0_probe.sh)（新規: 取得・検証・GCC 基準ビルド・`configure` プローブ・全コア TU ギャップ集計ハーネス）
- [x] [mk/test_c99.mk](../../../../mk/test_c99.mk) ＆ [Makefile](../../../../Makefile)（`probe_cpython_p0` ターゲット追加）
- [x] [DSN-33-49](../../../designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md)（新規: CPython 3.12.12 ベースライン・ギャップ台帳・P1〜P4 対応表）
- [x] [DSN-33-11](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) ＆ [DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（`DSN-33-49` 相互参照・`#1256` Closed 同期）
- [x] [1257](../../1257-cpython-phase-p1-c11-core-syntax-and-semantics.md)〜[1260](../../1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)・[1262](../../1262-cpython-3-13-compilation-mimalloc-and-free-threaded-build.md)（実測ギャップ件数・新規発見事項・アーカイブリンク反映）

### 観測・調査対象（Phase P0 無改変、P1〜P4 へ引き継ぎ）
- [c_driver.scm](../../../../src/driver/c_driver.scm), [preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm), [lexer.scm](../../../../src/frontends/c99/lexer.scm), [parser.scm](../../../../src/frontends/c99/parser.scm), [sema.scm](../../../../src/frontends/c99/sema.scm), [src/frontends/c99/include/](../../../../src/frontends/c99/include/)

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-494**（完全性検証なしのダウンロード） | `Python-3.12.12.tar.xz` の改ざん・破損 | 固定 SHA-256（`fb85a13414b028c49ba18bbd523c2d055a30b56b18b92ce454ea2c51edc656c4`）一致検証・不一致時 Fail-Closed。`--self-test-security` 負例 PASS |
| **CWE-22**（アーカイブパストラバーサル / Zip Slip） | tar エントリの絶対パス・`..` 混入 | `tar -tJf` 事前検査で拒否＋`tar --no-same-owner` 展開。`../escape.txt`・`/tmp/abs.txt` 負例 PASS |
| **CWE-400**（リソース枯渇 / OOM・無限待機） | 大規模 TU の暴走・過剰並列 OOM | `CPYTHON_TU_TIMEOUT=20s`・`nproc` / `/proc/meminfo` に基づく `JOBS=4`（上限 `6`） |
| **CWE-78**（OS コマンドインジェクション） | `Makefile` 由来フラグのシェル解釈 | 配列渡し（`subprocess.run([...], shell=False)` / クォート済み Bash 配列）、`eval` ゼロ |
| **成果物衛生（Artifact Hygiene）** | 外部ソース・ビルド出力・ログの混入 | tarball・展開ソース・GCC ビルド・プローブ出力を全て `build/` 配下に隔離 |

---

## 5. Phase P0 実測サマリー / Empirical Results
Target Branch: `feat/1256-cpython-phase-p0-baseline-and-gap`

1. **GCC 最小ベースライン（`build/cpython312_gcc_min`）**:
   - `configure CC=gcc --without-computed-gotos --disable-test-modules --without-ensurepip && make -j4 python` 成功。
   - スモーク: `(3, 12, 12) 4950 {"ok": true}` / `unittest`: `UNITTEST_OK 2` PASS。
   - コア TU 棚卸し: **155 C TU**（`Python`: 68, `Objects`: 44, `Modules`: 33, `Parser`: 9, `Programs`: 1）＋アセンブリ 1 件（`Python/asm_trampoline.S`）。
2. **`CC=bin/proteus-cc ./configure` 直接プローブ**:
   - 終了コード `124`（120s タイムアウト）。`--version`/`-v`/`-V` は PASS、`-qversion`/`-version` は `C99-DRV-002`（無害な Autoconf プローブ）。
   - `config.log` L5137 `checking whether the C compiler works`（`proteus-cc conftest.c >&5`）が `a.out.tmp_0.o`（3B `.text` ELF64）生成後に停止（単体再現・`fd5` リダイレクトでは `RC=0` 即終了）→ Phase P2（`#1258`）でサブシェル環境下停滞を調査。
3. **フラグ互換（`PY_CORE_CFLAGS` + `PY_CPPFLAGS`）**:
   - 非パス／非定義 **12/12 受理、拒否 0 件**。
4. **全 155 C TU 3 モード定量プローブ（`JOBS=4`, `CPYTHON_TU_TIMEOUT=20s`）**:
   - **Mode B（内蔵ヘッダ 24 本のみ）**: **2 PASS / 153 FAIL / 0 TIMEOUT**（`7.22s`、全 153 FAIL が `wchar.h` 欠如 `C99-CPP-001`）。
   - **Mode A（ホスト glibc + `pyconfig.h`）**: **102 PASS (65.8%) / 49 FAIL / 4 TIMEOUT**（`169.40s`）。
   - **Mode A + `-D__STDC_VERSION__=201112L`**: **103 PASS (66.5%) / 49 FAIL / 3 TIMEOUT**（`176.05s`、`deepfreeze.c` が通過）。
   - 主なギャップ内訳（Mode A）:
     - `C99-SEMA-003`（27 TU）: 構造体初期化子での fn-ptr → `void*` 暗黙変換拒否 → **P2**
     - `C99-SEMA-005`（9 TU）: `Py_BUILD_ASSERT_EXPR` / `__builtin_types_compatible_p` 負サイズ配列 → **P2**
     - `C99-PTR-004`（6 TU）: `L"..."` ワイド文字列が `i8*` 型付け → **P1**
     - `C99-PTR-004`（4 TU）: `void*` → fn-ptr 代入/初期化・fn-ptr 比較・`getrlimit64` → **P2/P3**
     - `TIMEOUT`（4 TU）: `posixmodule.c`, `parser.c`, `deepfreeze.c`, **`dynload_shlib.c`（111 行・`-E` 即終了）** → **P3**
     - `C99-CPP-001`（2 TU）: プローブ `-I $GCC_DIR/Python` 未指定（`frozen_modules/*.h`）→ **P3**
     - `C99-CPP-002`（1 TU）: `Python/pystate.c:75` `HAVE_THREAD_LOCAL` 未定義 → **P1/P4**

詳細は [DSN-33-49](../../../designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md) を参照。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `Python-3.12.12.tar.xz` の SHA-256 検証・CWE-22 パス検証・`build/third_party/` 展開が `tests/c99/test_cpython_p0_probe.sh` で再現可能であること（SHA-256 不一致・危険パスでの Fail-Closed 負例確認を含む）
- [x] GCC 最小ベースライン（`build/cpython312_gcc_min/python`）がビルド・起動・基本スモーク PASS し、コア TU 総数とコンパイルフラグ一覧が確定していること
- [x] `./configure CC=bin/proteus-cc --without-computed-gotos --disable-test-modules --without-ensurepip` の通過可否・失敗プローブ・未対応フラグ一覧が `config.log` 根拠付きで記録されていること
- [x] コア全 TU（`Objects/`, `Python/`, `Parser/`, `Programs/python.c`, 組み込み `Modules/`）に対する `bin/proteus-cc -c` プローブが完了し、PASS / FAIL / TIMEOUT 件数および 7 カテゴリ＋`Timeout`・エラーコード別ギャップ台帳が確定していること
- [x] `docs/designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md` が作成され、`DSN-33-11` / `DSN-33-13` 相互参照および Phase P1〜P4 Issue（`#1257`〜`#1260`）へ実測差分が反映されていること
- [x] ドキュメント内の全リンクが相対パスのみ（絶対パス 0 件・リンク切れ 0 件）であり、新規追加スクリプト・Makefile 含め `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make test_r7rs_traceability` が PASS し、不要なビルド成果物がリポジトリ管理下に混入していないこと
