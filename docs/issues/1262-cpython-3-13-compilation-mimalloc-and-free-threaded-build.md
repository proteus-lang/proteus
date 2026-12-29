---
ID: 1262
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] CPython 3.13 コンパイル対応（標準 GIL ビルド・mimalloc 内蔵アロケータ・実験的 Free-Threaded --disable-gil ビルド） (ID: 1262)

## 1. 概要 / Summary
CPython 3.12 コンパイル対応基盤（#1256〜#1260）の上に、CPython 3.13 を Proteus の C フロントエンド（`proteus-cc`）でコンパイル・実証する。
3.13 特有の変更点として、以下を対象とする:
- バンドルされた `Objects/mimalloc/` アロケータのコンパイルおよびリンク。
- 刷新された `pycore_atomic.h`（C11 アトミック／メモリオーダ）の互換対応。
- PEP 703 実験的 Free-Threaded（`--disable-gil`）ビルド（`python3.13t` / QSBR / Biased Refcount / `parking_lot.c` / `critical_section.c`）。
- 実験的 JIT（`--enable-experimental-jit`）の構成境界（対象外／フォールバック）の明確化。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1256 (CPython 3.12 Phase P0: ベースライン実測およびギャップ台帳化)](./closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)
  - [Issue #1257 (CPython 3.12 Phase P1: C11 中核構文・意味解析拡張)](./closed/1000-1499/1257-cpython-phase-p1-c11-core-syntax-and-semantics.md)
  - [Issue #1258 (CPython 3.12 Phase P2: GNU ビルトイン・`_Atomic` 暗黙 RMW 降下・ドライバ互換拡張)](./closed/1000-1499/1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md)
  - [Issue #1259 (CPython 3.12 Phase P3: コア `libpython` ＆ `python` 実行ファイルビルドと基本回帰実証)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [Issue #1260 (CPython 3.12 Phase P4: 動的拡張 `.so`・ELF TLS・Computed Goto 実装と性能実証)](./closed/1000-1499/1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
- 後続 Issue:
  - [Issue #1263 (CPython 3.14 コンパイル対応)](./1263-cpython-3-14-compilation-official-free-threaded-and-tail-call-interpreter.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [preprocessor.scm](../../src/frontends/c99/preprocessor.scm)
- [ ] [parser.scm](../../src/frontends/c99/parser.scm)
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)
- [ ] [src/backends/x86_64/](../../src/backends/x86_64/)
- [ ] [src/runtime/](../../src/runtime/)
- [ ] [tests/c99/](../../tests/c99/)
- [ ] [test_c99.mk](../../mk/test_c99.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1262-cpython-3-13-compilation`

> （`polish-issue` フェーズで詳細化予定）

1. CPython 3.13 ソースのピン留めと 3.12 からの C11/GNU/ドライバ差分ギャップ計測。
2. 標準 GIL ビルド（`python3.13`）および内蔵 `Objects/mimalloc/` の `proteus-cc` コンパイル・回帰実証。
3. 実験的 Free-Threaded ビルド（`--disable-gil` / `python3.13t`）のコンパイル・動的拡張 `.so` ビルド・マルチスレッド基本回帰実証。
4. GCC 版との動作・性能比較および回帰テスト統合。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] CPython 3.13 ベースライン差分ギャップレポートが作成されていること
- [ ] 標準 GIL ビルド（`python3.13`）および内蔵 `Objects/mimalloc/` のビルド・基本回帰テストが PASS すること
- [ ] 実験的 Free-Threaded ビルド（`--disable-gil` / `python3.13t`）のビルドおよびマルチスレッドスモークテストが PASS すること
- [ ] 全 Proteus 品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `check_scheme_no_diff` / `./bootstrap.sh`）が PASS すること
