---
ID: 1257
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] CPython 3.12 Phase P1: C フロントエンド C11 中核構文・意味解析拡張（-std=c11 / _Static_assert / _Alignas / _Noreturn / _Generic / 同一型 typedef / UTF 文字列リテラル） (ID: 1257)

## 1. 概要 / Summary
既存の C99 フロントエンド（`src/frontends/c99/`）を破棄・全面置換することなく、`-std=c11` / `-std=gnu11` モード切替による段階的拡張として C11 中核機能を実装する。既存の `-std=c99` 互換性を維持したまま、CPython 3.12 ビルドで必須となるプリプロセッサ定義・キーワード・型検査・レイアウト・文字列リテラルを追加する。

主な対象機能:
- プリプロセッサ: `-std=c11` / `-std=gnu11` に連動した動的 `__STDC_VERSION__`（`201112L` vs `199901L`）、`__STDC_NO_THREADS__=1`（および `__STDC_NO_VLA__` 方針）、`#if` / `#elif` 内での `__has_builtin(...)` / `__has_attribute(...)` / `__has_feature(...)` 評価。
- 構文・意味解析・Lowering・バックエンド整列:
  - `_Static_assert(expr, msg)`（C11 形式）および単一引数形式（C23/GNU）の CTFE 評価
  - `_Alignas(type-or-expr)` および内蔵 `<stdalign.h>`
  - `_Noreturn` 関数指定子および内蔵 `<stdnoreturn.h>`
  - `_Generic(controlling-expr, type: expr, ..., default: expr)` コンパイル時型選択
  - 同一型 `typedef` 再定義許可（C11）
  - `L"..."` ワイド文字列リテラルの `wchar_t*`（`i32*`）型付け（**Phase P0 実測で 6 TU の `C99-PTR-004` ブロッカーとして特定**）、および `u8"..."`, `u"..."`, `U"..."`, `u'...'`, `U'...'` 文字列・文字リテラル（`lexer.scm` / `sema.scm`）
- **Phase P0 実測からのフィードバック（[#1256](./closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)）**:
  - `PY_CORE_CFLAGS` の `-std=c11` 等 12 フラグは既にドライバ受理済み（ただし `preprocessor.scm` L838 の `__STDC_VERSION__` が `"199901L"` 固定のため実体化が必要）。
  - `L"..."` が `i8*` 型付けされ `Modules/main.c`, `Objects/unicodeobject.c`, `Python/{getopt,initconfig,pathconfig,preconfig}.c`（計 6 TU）で `C99-PTR-004` 発生。
  - `Python/pystate.c:75`（`Include/pyport.h:668`）は `__STDC_VERSION__ >= 201112L && !defined(__STDC_NO_THREADS__)` で TLS を判定するため、`__STDC_NO_THREADS__` 定義方針を Phase P4（`#1260`）と整合させること。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-49 Proteus CPython 3.12 (C11) コンパイル設計書（Phase P0 実測ベースライン）](../designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md)
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue: [Issue #1256 (Phase P0: ベースライン実測・ギャップ台帳化)](./closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)
- 後続 Issue: [Issue #1258 (Phase P2: GNU ビルトイン・`_Atomic` 暗黙 RMW・ドライバ互換拡張)](./1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [preprocessor.scm](../../src/frontends/c99/preprocessor.scm)
- [ ] [lexer.scm](../../src/frontends/c99/lexer.scm)
- [ ] [c99.peg](../../src/peg/grammars/c99.peg)
- [ ] [parser.scm](../../src/frontends/c99/parser.scm)
- [ ] [generated_c99_parser.scm](../../src/frontends/c99/generated_c99_parser.scm)
- [ ] [c_lang.scm](../../src/frontends/c99/c_lang.scm)
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [type_layout.scm](../../src/frontends/c99/type_layout.scm)
- [ ] [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)
- [ ] [include/](../../src/frontends/c99/include/)（`stdalign.h`, `stdnoreturn.h` 追加）
- [ ] [140c_x86_layout.scm](../../src/backends/x86_64/140c_x86_layout.scm)
- [ ] [144_backend_x86_elf.scm](../../src/backends/x86_64/144_backend_x86_elf.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1257-cpython-phase-p1-c11-core-syntax`

> （`polish-issue` フェーズで詳細化予定）

1. `c_driver.scm` および `preprocessor.scm` で `-std=c11` / `-std=gnu11` による言語規格モード状態を管理し、`__STDC_VERSION__`・`__STDC_NO_THREADS__`・`__has_builtin`/`__has_attribute`/`__has_feature` を実装する。
2. `c99.peg` / `parser.scm` / `lexer.scm` を拡張して C11 構文・UTF リテラルを追加し、`generated_c99_parser.scm` を再生成する。
3. `sema.scm` / `type_layout.scm` / `lower_to_lir.scm` で `_Static_assert`・`_Alignas`・`_Noreturn`・`_Generic`・同一型 `typedef` 再定義を実装し、`<stdalign.h>` / `<stdnoreturn.h>` を内蔵ヘッダへ追加する。
4. `140c_x86_layout.scm` および `144_backend_x86_elf.scm` で `_Alignas` によるスタック・データセクション過大アライメントを保証する。
5. C11 中核機能の単体/E2E テスト（`test_c99_c11_core`）を追加し、既存 C99 / Lua / Gauche 回帰と `check_scheme_no_diff` を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] C11 中核機能テスト（`__STDC_VERSION__`, `__has_*`, `_Static_assert`, `_Alignas`, `<stdalign.h>`, `_Noreturn`, `<stdnoreturn.h>`, `_Generic`, 同一型 `typedef`, `u8`/`u`/`U` リテラル）が全件 PASS すること
- [ ] `-std=c99` モードの後方互換性（既存 Lua / Gauche / C99 回帰テスト）が維持されていること
- [ ] `make test_c99_generated_parser_freshness`、`make check_scheme_no_diff`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` が PASS すること
