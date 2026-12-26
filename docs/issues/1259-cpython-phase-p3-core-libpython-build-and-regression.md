---
ID: 1259
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] CPython 3.12 Phase P3: コア libpython ＆ python 実行ファイルビルドおよび基本回帰実証 (ID: 1259)

## 1. 概要 / Summary
Phase P1・P2 で拡張した `bin/proteus-cc` を用いて、CPython 3.12 のコアソース群（`Objects/`, `Python/`, `Parser/`, 組み込み `Modules/`）を `--without-computed-gotos` ベースラインでコンパイルし、`libpython` および `python` 実行ファイルをリンク・起動する。全 TU ビルドで顕在化した残余の C11 / glibc ヘッダ / コード生成エッジケースを修正し、GCC ビルド版 CPython との基本回帰出力一致を実証する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-49 Proteus CPython 3.12 (C11) コンパイル設計書（Phase P0 実測ベースライン）](../designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md)
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-47 Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証設計書](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
- 前提 Issue:
  - [Issue #1256 (Phase P0: ベースライン実測・ギャップ台帳化)](./closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)
  - [Issue #1257 (Phase P1: C11 中核構文・意味解析拡張)](./1257-cpython-phase-p1-c11-core-syntax-and-semantics.md)
  - [Issue #1258 (Phase P2: GNU ビルトイン・`_Atomic` 暗黙 RMW・ドライバ互換拡張)](./1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md)
- 後続 Issue: [Issue #1260 (Phase P4: 動的拡張 `.so`・ELF TLS・Computed Goto 実装と性能実証)](./1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/frontends/c99/](../../src/frontends/c99/)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [src/backends/x86_64/](../../src/backends/x86_64/)
- [ ] [tests/c99/](../../tests/c99/)
- [ ] [Makefile](../../Makefile)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1259-cpython-phase-p3-core-libpython-build`

> （`polish-issue` フェーズで詳細化予定）

1. **Phase P0 実測（`DSN-33-49`）基準**: CPython `3.12.12` コア **155 C TU**（＋アセンブリ 1 件 `Python/asm_trampoline.S`）。Mode A 初回時点で **102/155 PASS**（Mode A + `-D__STDC_VERSION__=201112L`: **103/155 PASS**）。
2. ハーネスへ `-I $GCC_DIR/Python` を追加し、生成ヘッダ欠如 2 TU（`Modules/getpath.c`, `Python/frozen.c`: `frozen_modules/*.h`）を解消する。
3. 残余 `C99-PTR-004`（`Modules/faulthandler.c:11036` `getrlimit64` `struct rlimit64*` vs `struct rlimit*`）および **`TIMEOUT >20s` 4 TU**（`Modules/posixmodule.c`, `Parser/parser.c`, `Python/deepfreeze/deepfreeze.c`、および **111 行ながら `-E` 後の後段で停滞する `Python/dynload_shlib.c`**）を解消する。
4. `./configure CC=bin/proteus-cc --without-computed-gotos` 経由で CPython 3.12 コア全 TU をコンパイルし、`libpython` 静的ライブラリおよび `python` 実行ファイルをリンク・起動する。
5. 標準 Python スクリプト群および基本 `unittest` サブセットを `python_proteus` と `python_gcc` で実行し、出力一致・回帰ゼロを検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] CPython 3.12 コア（`Objects/`, `Python/`, `Parser/`, 組み込み `Modules/`）の全 TU コンパイルが成功すること
- [ ] `python` 実行ファイルが起動し、標準スクリプトおよび基本 `unittest` サブセットが GCC ビルド版と出力一致で PASS すること
- [ ] 既存の全品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `check_scheme_no_diff` / `./bootstrap.sh` / 既存 C99 回帰）が PASS すること
