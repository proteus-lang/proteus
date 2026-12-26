---
ID: 1257
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] CPython 3.12 Phase P1: C フロントエンド C11 中核構文・意味解析拡張（-std=c11 / _Static_assert / _Alignas / _Noreturn / _Generic / 同一型 typedef / UTF 文字列リテラル） (ID: 1257)

## 1. 概要 / Summary
既存の C99 フロントエンド（`src/frontends/c99/`）を破棄・全面置換することなく、`-std=c11` / `-std=gnu11` 言語規格モード切替による段階的拡張として C11 中核機能を実装する。既存のデフォルトモード（`gnu99` / `__STDC_VERSION__=199901L`）および `-std=c99` の後方互換性（既存 Lua / Gauche / C99 回帰テスト）を完全に維持したまま、CPython 3.12 ビルドで必須となるプリプロセッサ定義・C11 キーワード・型検査・レイアウト・過大アライメント・ワイド/UTF 文字列リテラルを追加する。

主な対象機能:
- **言語規格モード & プリプロセッサ**:
  - `-std=c89`/`c90`/`c99`/`c11`/`gnu89`/`gnu90`/`gnu99`/`gnu11`/`iso9899:1990`/`iso9899:1999`/`iso9899:2011` に連動した動的 `__STDC_VERSION__`（C11/GNU11: `201112L`、C99/GNU99 デフォルト: `199901L`、C89/C90: 未定義）
  - C11/GNU11 モードでの `__STDC_NO_THREADS__=1` 定義（Phase P4 `#1260` で ELF TLS を実装するまで CPython `Include/pyport.h:668` / `Python/pystate.c:75` が誤って `_Thread_local` 経路へ入るのを防ぐ; VLA・`_Complex`・`_Atomic` は実装済みのため `__STDC_NO_VLA__` / `__STDC_NO_COMPLEX__` / `__STDC_NO_ATOMICS__` は未定義を維持）
  - `#if` / `#elif` における `__has_builtin(id)` / `__has_attribute(id)` / `__has_feature(id)` / `__has_extension(id)` 評価および `defined(__has_*)` 対応
- **構文・意味解析・内蔵ヘッダ・Lowering・バックエンド整列**:
  - `_Static_assert(expr, msg)`（C11 2引数形式）および `_Static_assert(expr)`（C23/GNU 1引数形式）のファイル/ブロック/`struct`/`union` スコープ CTFE 評価、ならびに C11 `<assert.h>` の `static_assert` マクロ定義
  - `_Alignas(type-name)` / `_Alignas(constant-expr)` の型レイアウト・グローバル/スタック過大アライメント保証（ELF `.rodata`/`.data`/`.bss` の `sh_addralign` 伝播とスタック動的整列を含む）および内蔵 `<stdalign.h>`
  - `_Noreturn` 関数指定子および内蔵 `<stdnoreturn.h>`
  - `_Generic(controlling-expr, type: expr, ..., default: expr)` コンパイル時型選択（定数式コンテキスト含む、副作用なし）
  - C11 同一型 `typedef` 再定義許可（非互換再定義・異種識別子衝突は Fail-Closed）
  - `L"..."` ワイド文字列リテラルの `wchar_t*`（LP64 Linux SysV ABI: `i32*`）型付け（**Phase P0 実測で 6 TU の `C99-PTR-004` ブロッカーとして特定**）、および `u8"..."`, `u"..."`, `U"..."`, `L'...'`, `u'...'`, `U'...'`, `\uXXXX`/`\UXXXXXXXX` 文字列・文字リテラルと配列初期化・`sizeof`/`_Alignof`・隣接リテラル連結

**Phase P0 実測からのフィードバック（[#1256](./1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)）**:
- `PY_CORE_CFLAGS` の `-std=c11` 等 12 フラグは `c_driver.scm` で受理済みだが、`gnu-ext?` のみを切替え、言語規格バージョンを保持していなかった（`preprocessor.scm` L838 で `__STDC_VERSION__` が `"199901L"` 固定）。
- `sema.scm` L1551–1556 が全 `c-str` を `(make-c-ptr-type 'i8)` としており、`L"..."` を使う `Modules/main.c`, `Objects/unicodeobject.c`, `Python/{getopt,initconfig,pathconfig,preconfig}.c`（計 6 TU）で `C99-PTR-004` が発生していた。
- 既存テスト [test_c99_preprocessor.scm](../../../../tests/c99/test_c99_preprocessor.scm) L36 はフラグ無指定時に `__STDC_VERSION__` が `199901` へ展開されることを検証しているため、デフォルト規格は `gnu99` を維持し、`-std=c11` / `-std=gnu11` 指定時に `201112L` へ切り替える設計とする。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-49 Proteus CPython 3.12 (C11) コンパイル設計書（Phase P0 実測ベースライン）](../../../designs/DSN-33-49-proteus_cpython_c11_compilation_architecture.md)
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue: [Issue #1256 (Phase P0: ベースライン実測・ギャップ台帳化)](./1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)
- 後続 Issue: [Issue #1258 (Phase P2: GNU ビルトイン・`_Atomic` 暗黙 RMW・ドライバ互換拡張)](../../1258-cpython-phase-p2-gnu-builtins-atomic-rmw-and-driver-compat.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm) — `<c-driver-options>` への `c-std` フィールド追加、`-std=*` 判定、PCH オプション署名更新、`c-driver-build-cpp-context` 連携
- [x] [preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm) — 動的 `__STDC_VERSION__` / `__STDC_NO_THREADS__`、`__has_builtin`/`__has_attribute`/`__has_feature`/`__has_extension` 評価、仮想内蔵ヘッダ（`stdalign.h`, `stdnoreturn.h`, `assert.h`）登録
- [x] [include/](../../../../src/frontends/c99/include/) — `stdalign.h`・`stdnoreturn.h` 新規作成、[assert.h](../../../../src/frontends/c99/include/assert.h) へ C11 `static_assert` 追加
- [x] [lexer.scm](../../../../src/frontends/c99/lexer.scm) — `u8`/`u`/`U`/`L` リテラルスキャン・`\uXXXX`/`\UXXXXXXXX` UCN 復号・隣接リテラル接頭辞マージおよび非互換接頭辞拒否
- [x] [c99.peg](../../../../src/peg/grammars/c99.peg) — `_Static_assert` / `_Alignas` / `_Noreturn` / `_Generic` 構文規則およびキーワード追加
- [x] [parser.scm](../../../../src/frontends/c99/parser.scm) — 上記 4 構文のハンド書換えパーサ対応・AST ノード生成
- [x] [generated_c99_parser.scm](../../../../src/frontends/c99/generated_c99_parser.scm) — `scripts/generate_c99_parser.scm` による再生成
- [x] [c_lang.scm](../../../../src/frontends/c99/c_lang.scm) — `L_c_ast` 定義および `verify-c99-ast` への新 AST ノード登録
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm) — `_Static_assert` / `_Alignas` / `_Noreturn` / `_Generic` / 同一型 `typedef` / ワイド・UTF リテラル型付け・`sizeof`/`_Alignof`・配列初期化
- [x] [type_layout.scm](../../../../src/frontends/c99/type_layout.scm) — `struct`/`union` メンバ `_Alignas` 反映とアライメント検証
- [x] [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) — ワイド/UTF 文字列の `.L_c99_ro_wstr_*` 整列 `.rodata` インターン、`_Alignas` 過大スタック変数（`eff-al >= 16`）の動的整列（`L_lir_core` スキーマ無改変）
- [x] [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm) — 高整列ローカル事前確保（`>= 16B`）
- [x] [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm) — グローバル/静的変数への宣言単位 `_Alignas` 整列値伝播
- [x] [data_and_stubs.scm](../../../../src/backends/common/data_and_stubs.scm) — `backend-c99-ro-label?` による `.L_c99_ro_*` の `.rodata` ルーティング
- [x] [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) — セクション別最大 `.align`/`.p2align` 追跡および standalone 実行ファイル `.bss` 整列反映
- [x] [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm) — `build-elf64-relocatable` での `.rodata`/`.data`/`.bss` オフセットおよびセクションヘッダ `sh_addralign` への最大アライメント伝播
- [x] [test_c99.mk](../../../../mk/test_c99.mk) — `test_c99_c11_core` ターゲット追加（テストファイル `tests/c99/test_c99_c11_core.scm` / `tests/c99/test_c99_c11_core.sh` 新規作成）

---

## 4. 脅威分析とセキュリティ要件 / Threat Analysis & Security Requirements
新規に C11 プリプロセッサ演算子・コンパイル時評価・過大アライメント・Unicode リテラル復号を追加するため、以下の CWE 脅威ベクタに対して Fail-Closed 検証を必須とする。

1. **CWE-190 / CWE-128（`_Alignas` 整数オーバーフロー・無効整列値）**:
   - `_Alignas(expr)` の評価値が負数、非定数、2 の冪以外（`0` は C11 §6.7.5/6 に従い無効化／no-op）、または上限 `65536`（`1 << 16`、スタック自動変数は `4096` 上限も許容可能だが全領域で最大 `65536` 以下に制限）を超える場合はエラーコード `C99-SEMA-006` で Fail-Closed 拒否する。
   - 0 以外の指定アライメントが対象型の自然アライメントより小さい場合（例: `_Alignas(1) int x;`）および禁止対象（`typedef`・関数・仮引数・`register`・ビットフィールド）への適用は `C99-SEMA-006` で拒否する。
2. **CWE-20 / CWE-172（不正 Unicode スカラ値・サロゲート・非互換リテラル連結）**:
   - `\uXXXX` / `\UXXXXXXXX` でサロゲート領域（`0xD800..0xDFFF`）または `> 0x10FFFF` のコードポイントを `C99-LEX-003` で拒否する。
   - `u'...'` で BMP 外（`> 0xFFFF`）の文字定数、および異なる接頭辞の隣接文字列連結（例: `L"a" u"b"`, `u"a" U"b"`, `u8"a" L"b"`）を C11 §6.4.5/5 に従い `C99-LEX-003` で拒否する（無接頭辞 `"..."` と任意接頭辞の連結のみ許可し、接頭辞を継承する）。
3. **CWE-400（再帰爆発・DoS 防御）**:
   - `_Generic` の入れ子深度上限を `64`、1 式あたり分岐数上限を `256` とし、超過時は `C99-SEMA-008` で拒否する。
   - `__has_builtin` / `__has_attribute` / `__has_feature` / `__has_extension` は不変ホワイトリストに対する O(1)/定数時間照合とし、任意の再帰展開ループを禁止する。
4. **CWE-704（型混同 / `_Generic`・`typedef` 整合性）**:
   - `_Generic` は制御式に左辺値変換（配列→ポインタ減衰、関数→ポインタ減衰、最上位型修飾子除去）を適用し、厳密な C11 型互換性で照合する。重複互換型、重複 `default`、不完全型/関数型/VLA の関連付け、および `default` なし無一致はいずれも `C99-SEMA-008` で Fail-Closed 拒否する。
   - 制御式および非選択分岐は LIR へ一切降格せず、未評価副作用の混入をゼロにする。
   - 同一スコープの `typedef` 再定義は厳密に同一型（暗黙の算術変換互換ではなく構造一致、または不完全配列の完了）のみ許可し、非互換再定義および `var`/`fn`/`enum-const` との衝突は `C99-SEMA-001` で拒否する。
5. **CWE-22 / CWE-78（ヘッダパス・CLI 引数インジェクション）**:
   - `<stdalign.h>` / `<stdnoreturn.h>` は既存の正規化済み探索経路および `/__proteus_builtin__/` 仮想テーブルのみから解決する。
   - `-std=*` は `c_driver.scm` 内の厳密な完全一致ホワイトリストのみで受理する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1257-cpython-phase-p1-c11-core-syntax`

> **Proteus セルフホスティング制約**: 変更する全 `.scm` ファイルは `make lint_sexpr`（二項 `+`/`*`、一級 `car`/`cdr` 禁止等）および `make verify_zero_gauche` を遵守し、バックエンド変更は `c-tu?` ガード下で Scheme コード生成不変（`make check_scheme_no_diff` 0 diff）を保証すること。

### Step 1: 言語規格モード管理とプリプロセッサ C11 機能（`c_driver.scm`, `preprocessor.scm`, `include/`）
1. **`src/driver/c_driver.scm`**:
   - `<c-driver-options>` レコード（L14–56）に `c-std` フィールド（アクセサ `c-drv-c-std` / `c-drv-c-std-set!`）を追加し、`make-default-c-driver-options`（L58）のデフォルトを `'gnu99` に設定する。
   - CLI パーサ（L488–496）を拡張し、以下のように `c-std` と `gnu-ext?` を両方設定する:
     - `-std=c89` / `-std=c90` / `-std=iso9899:1990` / `-ansi` → `c-std = 'c89`, `gnu-ext? = #f`
     - `-std=gnu89` / `-std=gnu90` → `c-std = 'gnu89`, `gnu-ext? = #t`
     - `-std=c99` / `-std=iso9899:1999` → `c-std = 'c99`, `gnu-ext? = #f`
     - `-std=gnu99` → `c-std = 'gnu99`, `gnu-ext? = #t`
     - `-std=c11` / `-std=iso9899:2011` → `c-std = 'c11`, `gnu-ext? = #f`
     - `-std=gnu11` → `c-std = 'gnu11`, `gnu-ext? = #t`
   - `%c-drv-pch-options-signature`（L970）に `(c-drv-c-std opts)` と `(c-drv-gnu-ext? opts)` を含め、`-std=c99` と `-std=c11` 間での誤った PCH 再利用を防止する。
   - `c-driver-build-cpp-context`（L797）で `make-default-cpp-context` 後に `(cpp-set-c-std! ctx (c-drv-c-std opts))` を呼び出し、ユーザー指定の `-D`/`-U` より先に規格マクロを適用する（ユーザー `-U__STDC_VERSION__` / `-D__STDC_VERSION__=...` の上書きを従来通り許容する）。
2. **`src/frontends/c99/preprocessor.scm`**:
   - `(cpp-set-c-std! ctx std-sym)` を実装:
     - `'c11` / `'gnu11`: `__STDC_VERSION__` = `"201112L"`、`__STDC_NO_THREADS__` = `"1"` を定義。
     - `'c99` / `'gnu99`: `__STDC_VERSION__` = `"199901L"`、`__STDC_NO_THREADS__` は未定義。
     - `'c89` / `'gnu89`: `__STDC_VERSION__` を `cpp-undef!`、`__STDC_NO_THREADS__` は未定義。
     - `make-default-cpp-context`（L762）の初期状態は従来通り `__STDC_VERSION__="199901L"` を維持する。
   - `__has_builtin`, `__has_attribute`, `__has_feature`, `__has_extension` のサポート:
     - 不変ホワイトリスト `*cpp-supported-builtins*`（`sema.scm` が実際に受理・処理する `__builtin_*` のみ列挙し、未実装ビルトインには必ず `0` を返す）、`*cpp-supported-attributes*`（前後 `__` を正規化除去して照合）、`*cpp-supported-features*`（`c_static_assert`, `c_alignas`, `c_alignof`, `c_generic_selections`, `c_atomic` のみ `1`、`c_thread_local` やサニタイザ系は `0`）を定義する。
     - `defined(__has_builtin)` 等が `1` となるよう `make-default-cpp-context` でこれら 4 識別子をビルトインとして登録し、かつ `%cpp-eval-const-expr`（L1494）内で `%cpp-resolve-defined` と同タイミングで `%cpp-resolve-feature-queries` を実行し、`__has_*(ident)` を `int-lit` トークン `1` / `0` へ解決する（不正構文は `C99-CPP-004`）。
3. **内蔵ヘッダ（`src/frontends/c99/include/` および `preprocessor.scm` 仮想ファイル）**:
   - `src/frontends/c99/include/stdalign.h` を新規作成（`#define alignas _Alignas`, `#define alignof _Alignof`, `#define __alignas_is_defined 1`, `#define __alignof_is_defined 1`）。
   - `src/frontends/c99/include/stdnoreturn.h` を新規作成（`#define noreturn _Noreturn`）。
   - [assert.h](../../../../src/frontends/c99/include/assert.h) に `#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L` / `#define static_assert _Static_assert` / `#endif` を追加。
   - `preprocessor.scm` に `*c99-builtin-stdalign-h*`, `*c99-builtin-stdnoreturn-h*` を追加して `make-default-cpp-context` の `/__proteus_builtin__/` へ登録し、`*c99-builtin-assert-h*` も同期更新する。

### Step 2: 字句解析・PEG 文法・AST・パーサ拡張（`lexer.scm`, `c99.peg`, `c_lang.scm`, `parser.scm`, `generated_c99_parser.scm`）
1. **`src/frontends/c99/lexer.scm`**:
   - `%c-scan-raw-token-into!` および未閉鎖リテラル検出（L510 付近）を拡張し、`u8"..."`, `u"..."`, `U"..."`, `L"..."`, `u'...'`, `U'...'`, `L'...'` を認識する（直後が `"` / `'` でない `u8`/`u`/`U`/`L` は通常識別子のまま）。
   - `%c-decode-escape` に `\uXXXX`（4 桁 16 進）および `\UXXXXXXXX`（8 桁 16 進）を追加し、サロゲート（`0xD800..0xDFFF`）および `> 0x10FFFF` を `C99-LEX-003` で拒否する。
   - 接頭辞抽出ヘルパ `%c-string-lit-prefix`（`'narrow` / `'u8` / `'wide` / `'utf16` / `'utf32`）と `%c-char-lit-prefix` を追加する。
   - `c-concat-adjacent-string-tokens`（L648–700）を修正し、隣接リテラルの接頭辞互換性を検証（`narrow` + 任意接頭辞 → その接頭辞、同一接頭辞同士 → 維持、異種接頭辞同士 → `C99-LEX-003`）したうえで、`merged-lex` 先頭に正しい接頭辞（`""` / `"u8"` / `"L"` / `"u"` / `"U"`）を付与し、UTF-8/Unicode コードポイントを破壊せず保持する。
   - キーワード表に `_Static_assert`, `_Alignas`, `_Noreturn`, `_Generic` を追加する。
2. **`src/peg/grammars/c99.peg` & `src/frontends/c99/parser.scm` & `src/frontends/c99/c_lang.scm`**:
   - `c99.peg`: `Keyword`（L452）に `_Static_assert` / `_Alignas` / `_Noreturn` / `_Generic` を追加し、`static_assert_decl`, `alignment_specifier`, `function_specifier`, `generic_selection`, `generic_assoc_list`, `generic_association`, `StringLiteral`/`CharLiteral` 接頭辞を規則追加する。
   - `parser.scm`:
     - ファイルスコープ（`parse-external-decl`）、ブロックスコープ（`parse-block-item`）、`struct`/`union` メンバ宣言リスト（`parse-struct-declaration`）で `_Static_assert ( const-expr [, string-lit+] ) ;` をパースし `(c-static-assert expr msg-or-false)` を生成する。
     - `declaration_specifiers` および `specifier_qualifier_list` で `_Alignas ( type-name | const-expr )` をパースし `(c-alignas-type type-name)` / `(c-alignas-expr expr)` を生成する（カッコ内先頭が型名開始かどうかは既存の `sizeof`/`_Alignof` と同一判定ロジックを使用）。
     - `declaration_specifiers` で `_Noreturn` をシンボル `'_Noreturn` として受理する。
     - `parse-primary-expr` で `_Generic ( assignment-expr , generic-assoc-list )` をパースし `(c-generic ctrl-expr ((type-name-or-default . expr) ...))` を生成する。
   - `c_lang.scm`: `L_c_ast` および `verify-c99-ast` に `c-static-assert`, `c-alignas-type`, `c-alignas-expr`, `c-generic` を登録する。
   - `scripts/generate_c99_parser.scm` を実行して `src/frontends/c99/generated_c99_parser.scm` を再生成し、`make test_c99_generated_parser_freshness` の通過を確認する。

### Step 3: 意味解析・型レイアウト・リテラル型付け（`sema.scm`, `type_layout.scm`）
1. **`_Static_assert`（`sema.scm`）**:
   - 共通検証関数 `%sema-check-static-assert! env expr msg-or-false node` を実装し、`c99-eval-const-int-expr` で定数整数評価する。非定数または `0` の場合は `C99-SEMA-007` で失敗させる（`msg-or-false` があればメッセージに含める）。
   - トップレベル宣言、ブロックスコープ宣言/文、`%sema-resolve-struct-or-union!` のメンバ宣言リストの 3 箇所から呼び出し、成功時は空宣言リストとして消去する。
2. **`_Noreturn`（`sema.scm`）**:
   - `sema-resolve-decl-specs`（L1077）で `'_Noreturn` を認識し、`%sema-extract-attrs` の noreturn フラグ（`list-ref attr-info 3`）へ合流させ、関数宣言・関数定義で既存の `%sema-record-noreturn-fn!` を呼ぶ。非関数変数/`typedef` 宣言への付与は `C99-SEMA-006` で拒否する。
3. **同一型 `typedef` 再定義（`sema.scm`）**:
   - `sema-analyze-decl` の `(eq? tag 'c-typedef)` 分岐（L2710–2718）で `sema-lookup-ordinary-local` を検査し:
     - 未定義 → 従来通り `(sema-bind-ordinary! env sym (list 'typedef ty))`。
     - 既存の同一スコープ束縛が `(typedef prev-ty)` → 厳密互換判定 `%c99-typedef-redecl-compatible? prev-ty ty`（構造一致、および `array(elem, #f)` + `array(elem, N)` 完了）を満たす場合のみ許可（配列長が確定した側で更新）。不一致時は `C99-SEMA-001` で拒否。
     - 既存束縛が `var`/`fn`/`enum-const` → `C99-SEMA-001` で拒否。
4. **`_Alignas`（`sema.scm`, `type_layout.scm`）**:
   - `sema-resolve-decl-specs` 補助 `%sema-extract-alignas env specs node` で `(c-alignas-type ...)` / `(c-alignas-expr ...)` を評価し、CWE-190 / C11 §6.7.5 検証（`0` は無視、2 の冪、上限 `65536`、複数指定は最大値）を行う。
   - `typedef`・関数・仮引数・`register`・ビットフィールドへの `_Alignas` は `C99-SEMA-006` で拒否する。
   - `type_layout.scm` の `c99-compute-struct-layout!`（L273–410）でメンバタプルに任意 `req-align` を受け取れるようにし、非ゼロ指定時に `req-align < natural-fa` なら `C99-SEMA-006`、それ以外は `fa = (max natural-fa req-align)` としてメンバオフセットと `max-align` を更新する。
   - グローバル/ローカル変数宣言（`c-typed-decl`）に有効アライメント情報（自然整列より大きい場合）を保持し、オブジェクトの自然アライメント未満の `_Alignas` を `C99-SEMA-006` で拒否する。
5. **`_Generic`（`sema.scm`）**:
   - `c99-analyze-generic env raw sp depth` を実装し、`c99-analyze-expr` と `c99-eval-const-int-expr` の両方から呼び出す（入れ子深度 `> 64` または分岐数 `> 256` は `C99-SEMA-008`）。
   - 制御式を型推論して左辺値変換（`c99-array-decay`, 関数→ポインタ減衰; `c-str` 配列型は各接頭辞ポインタ型 `i8*`/`u16*`/`u32*`/`i32*` へ減衰）した `ctrl-ty` を得る。制御式の評価コードは出力しない。
   - 全関連付け型名を検証（不完全型・関数型・VLA・重複互換型・重複 `default` を `C99-SEMA-008` で拒否）。厳密な C11 型互換関数 `%c99-generic-type-match?` で照合し、一致分岐（なければ `default`）のみを解析・返却する（無一致は `C99-SEMA-008`）。
6. **ワイド・UTF 文字列/文字リテラル（`sema.scm`）**:
   - ヘルパ `c99-string-literal-info lex` を追加し、`(list kind elem-ty elem-sz align code-units-le-bytes)` を返す:
     - `narrow` / `u8`: `elem-ty = 'i8`, `elem-sz = 1`, `align = 1`（UTF-8 バイト列 + NUL 1B）
     - `utf16` (`u"..."`): `elem-ty = 'u16`, `elem-sz = 2`, `align = 2`（UTF-16LE サロゲートペア対応 + NUL 2B）
     - `utf32` (`U"..."`): `elem-ty = 'u32`, `elem-sz = 4`, `align = 4`（UTF-32LE + NUL 4B）
     - `wide` (`L"..."`): `elem-ty = 'i32`, `elem-sz = 4`, `align = 4`（LP64 Linux `wchar_t` = `i32` LE + NUL 4B）
   - `c99-analyze-expr` の `(c-str)` 分岐（L1551）で `(make-c-ptr-type elem-ty)` を付与し、ワイド/UTF 文字列は `(c-str-val (aligned-bytes align le-bytes-with-nul))`、狭文字列は従来の `(c-str-val ...)` を生成する。
   - `c99-parse-constant-info` で文字定数型を `'a'`/`L'a'` → `'i32`, `u'a'` → `'u16`（`> 0xFFFF` は `C99-LEX-003`）, `U'a'` → `'u32` とする。
   - `c99-eval-const-int-expr`（L731/L741）と `c99-analyze-expr`（L1895/L1910）の `sizeof` / `_Alignof` で接頭辞別の要素数 × `elem-sz`（終端 NUL 含む）および `align` を返す。
   - `%c99-init-char-array-str?`（L2204）と `sema-normalize-initializer`（L2554）を拡張し、`i8`/`u8` ← `narrow`/`u8`、`u16` ← `u"..."`、`u32` ← `U"..."`、`i32` ← `L"..."` の配列初期化（境界検査 `C99-LAY-002`、要素サイズ刻みオフセット書き込み）をサポートする。

### Step 4: LIR Lowering・x86-64 スタック整列・ELF セクションアライメント（`c99_lower_mir.scm`, `lower_to_lir.scm`, `140c_x86_layout.scm`, `144a_x86_assembler.scm`, `elf64_builder.scm`）
1. **ワイド/UTF 文字列 `.rodata` 整列（`c99_lower_mir.scm`）**:
   - `%c99-lower-intern-str!`（L404）で `(aligned-bytes al byte-list)` 形式を受け取った場合、重複排除しつつ `data-entries` へ `(ro-bytes lbl al bytes...)` として登録する（既存の `140d_x86_emit.scm` L863–874 および `backend-partition-data-entries` が `.section .rodata` + `.align <al>` をそのまま出力する）。
2. **グローバル/静的変数 `_Alignas`（`lower_to_lir.scm`）**:
   - `%c99-lower-emit-static-data-object!`（L605）に宣言単位の要求アライメント `decl-al` を渡し、`al = (max 1 (c-type-align-in lenv ty) decl-al)` で `(bss lbl al sz)` / `(bytes lbl al chunks...)` を出力する。
3. **自動変数（スタック）`_Alignas`（`c99_lower_mir.scm`, `140c_x86_layout.scm`）**:
   - 関数内の最大ローカル整列値 `max-local-align` を `lower-ctx` で追跡する。
   - `eff-align <= 16`: `%c99-lower-bind-local!`（L445）で `eff-align` を `%c99-lower-alloc-bytes!` へ渡す。関数に `max-local-align >= 16` がある場合は `%lir-function` 属性へ `(stack-align 16)` を付与し、`140c_x86_layout.scm`（L1089）で `c-tu?` かつ `(stack-align >= 16)` の関数では RSP ホイスト最適化（`hoist-f ≡ 8 (mod 16)` により `(%stack si)` が 8B ずれるケース）を抑止して `%rbp` 基準の厳密な 16B 整列を保証する。
   - `eff-align > 16`（例: `_Alignas(32)`, `_Alignas(64)` 〜 `4096`）: `%c99-lower-bind-local!` で生バッファ `(+ sz (- eff-align 1))` バイトをスタック確保し、ランタイム整列アドレス `((&raw_buf + (eff-align - 1)) & ~(eff-align - 1))` をポインタスロットへ格納して VLA と同様の間接ローカル変数として束縛する（x86-64 / AArch64 / Portable C / `<lir-vm>` 全ターゲットで同一セマンティクス・Scheme 出力無影響）。
4. **ELF セクション `sh_addralign` 伝播（`144a_x86_assembler.scm`, `src/backends/common/elf64_builder.scm`）**:
   - `144a_x86_assembler.scm` の Pass 1（L2420 / L2620 付近の `.align` / `.p2align` 処理）でセクション別の最大アライメント `#(text-al rodata-al data-al bss-al)` を記録し、standalone 実行ファイルの `%asm-finalize-slab-relocs`（L2137）で `bss-off` を `(max 16 bss-al)` へ整列し、relocatable 戻り値にも最大整列情報を付加する。
   - `src/backends/common/elf64_builder.scm` の `build-elf64-relocatable`（L1228–1320 付近）で `.text`/`.rodata`/`.data`/`.bss` のファイルオフセットおよび ELF セクションヘッダ `sh_addralign` に `(max default-align tracked-sec-align)` を設定し、`ld` リンク後の実行時アドレスが 32B/64B/4096B 境界を確実に満たすようにする。

### Step 5: テスト追加および回帰・品質ゲート検証（`tests/c99/`, `mk/test_c99.mk`）
- `tests/c99/test_c99_c11_core.scm` および `tests/c99/test_c99_c11_core.sh` を新規作成し、`mk/test_c99.mk` に `test_c99_c11_core` ターゲットを登録（`test_c99` / `test_c99_fast` へ組み込み）。
- 正常系 E2E（コンパイル・実行）テスト項目:
  1. `-std=c99`（`199901L`）、`-std=c11` / `-std=gnu11`（`201112L`, `__STDC_NO_THREADS__=1`, `!defined(__STDC_NO_VLA__)`）、`-std=c89`（未定義）
  2. `defined(__has_builtin)` / `__has_builtin(...)` / `__has_attribute(...)` / `__has_feature(...)` / `__has_extension(...)` の真偽評価
  3. `_Static_assert`（2引数・1引数）をファイル・ブロック・`struct`/`union` 内で検証 + `-std=c11` 下の `<assert.h>` `static_assert`
  4. `_Alignas(32)` / `_Alignas(64)` / `_Alignas(double)` をグローバル（`.data`/`.bss`）・`static` ローカル・自動スタック変数・`struct` メンバで検証（コンパイル時 `_Alignof`/`sizeof` + 実行時 `((uintptr_t)&x % N) == 0` + `readelf -S` で `.o` の `sh_addralign >= 64` 確認）+ `<stdalign.h>`
  5. `_Noreturn` および `<stdnoreturn.h>`（`noreturn`）宣言・定義
  6. `_Generic`（数値型・ポインタ・配列減衰・`default`・入れ子・定数式内・制御式副作用未評価検証）
  7. 同一型 `typedef` 再定義（スカラー・ポインタ・構造体・関数ポインタ・不完全配列完了）
  8. `L"..."`（`wchar_t*` = `i32*`）・`u8"..."`・`u"..."`（サロゲートペア含む `\U0001F600`）・`U"..."`・`L'...'`/`u'...'`/`U'...'`・隣接リテラル連結（`L"ab" "cd"` 等）・`sizeof`/`_Alignof`・配列初期化
- 異常系（Fail-Closed）テスト項目:
  - `_Static_assert(0, "msg")`、無効 `_Alignas`（非2冪・負数・自然整列未満・`>65536`・`typedef`/ビットフィールド/関数への適用）、不正 `_Generic`（重複型・重複 `default`・無一致・関数型/不完全型）、非互換 `typedef` 再定義、非互換接頭辞連結（`L"a" u"b"`）、不正サロゲート `\uD800`・範囲外 `\U00110000`・BMP 外 `u'\U0001F600'` がすべてゼロ以外の終了コードかつ診断エラーで失敗すること。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_c99_c11_core` の全正常系（E2E 実行 + ELF `sh_addralign` 検証）および全異常系（Fail-Closed）テストが 100% PASS すること
- [x] `-std=c99` / デフォルト `gnu99` モードの後方互換性（`make test_c99`、`tests/c99/test_c99_preprocessor.scm`、既存 Lua / Gauche 回帰テスト）が全件 PASS すること
- [x] Phase P0 ブロッカー検証: `L"..."` の `wchar_t*`（`i32*`）型付けにより、`Modules/main.c`, `Objects/unicodeobject.c`, `Python/{getopt,initconfig,pathconfig,preconfig}.c` の 6 TU（または同等最小再現テストケース）で `C99-PTR-004` が解消されていること
- [x] `make test_c99_generated_parser_freshness` が PASS すること
- [x] `make check_scheme_no_diff` が差分 0 バイトで PASS すること
- [x] `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr` が PASS すること
- [x] `./bootstrap.sh` による 3 段階セルフホスティング不動点一致（`stage2 == stage3`）が PASS すること

---

## 7. リスクと緩和策 / Risks & Mitigations
- **既存テストの `__STDC_VERSION__` 期待値破壊**: デフォルト規格を `gnu99`（`199901L`）のまま維持し、`-std=c11`/`-std=gnu11` 指定時のみ `201112L` へ切り替えることで回避する。
- **`c-concat-adjacent-string-tokens` の接頭辞消失**: 連結後リテラルに接頭辞を再付与し、UTF-8 以外のバイト化を `sema.scm` 側へ一元化することで `L"a" "b"` 等の文字化けを防止する。
- **Scheme コンパイラ出力への意図しない差分**: `144a_x86_assembler.scm`・`elf64_builder.scm` のアライメント変更は C11 過大整列が存在する場合のみデフォルト値（8/16）を上書きするようにし、`make check_scheme_no_diff` を必達ゲートとする。

---

## 8. 検証結果 / Verification Summary
- **`make test_c99_c11_core`**: ユニット **`33/33`** PASS + E2E / Fail-Closed **`14/14`** PASS（`-std=c11` / `-std=gnu11 -O2` / `-std=c99` / `-std=c89`、ELF `sh_addralign`: `.rodata=8, .data=64, .bss=64`、グローバル・`static`・自動スタック・`struct AlignedS` の実行時整列確認、`_Generic` 副作用未評価、`L`/`u8`/`u`/`U` 文字列・文字リテラル・サロゲートペア、異常系 5 件 Fail-Closed 拒否）。
- **実 CPython 3.12 P0 ブロッカー再検証（`./bin/proteus-cc -std=c11 -c` Mode A）**:
  - `Modules/main.c`, `Objects/unicodeobject.c`, `Python/getopt.c`, `Python/initconfig.c`, `Python/pathconfig.c`, `Python/preconfig.c` の **6/6 TU が `rc=0` PASS**（`C99-PTR-004` 完全解消）。
  - `Python/pystate.c` は Phase P4（`#1260`）へ委譲した `__STDC_NO_THREADS__=1` 設計通り `#error "no supported thread-local variable storage classifier"` を維持。
- **C99 回帰テスト 15 スイート全件 PASS**:
  - `test_c99_generated_parser_freshness`, `test_c99_peg_grammar` (`20/20`), `test_c99_lexer` (`75/75`), `test_c99_preprocessor` (`32/32`), `test_c99_parser` (`21/21`), `test_c99_int_lowering`, `test_c99_struct_union_layout`, `test_c99_pointers_and_escape`, `test_c99_funcptr_and_switch_cfg`, `test_c99_stdarg`, `test_c99_setjmp_longjmp`, `test_c99_bounds_sanitizer`（Lua 5.4.7 全 33 TU `--sanitize-bounds` + `all.lua`）, `test_c99_pch_opt` (`28/28` + `18/18` ビット一致), `test_c99_stdlib_headers`（GCC 完全一致）, `test_c99_gnu_ext` (`22/22` + ネイティブ ELF)。
- **必須品質ゲート**:
  - `make verify_zero_gauche`: PASS
  - `make lint_sexpr`: `682` ファイル PASS
  - `make test_lint_sexpr`: `27` 件 PASS
  - `make check_scheme_no_diff`: **0 diff lines**（baseline `2e529ac`）
  - `./bootstrap.sh`: `stage2-modular == stage3-modular` ビット完全一致（全 14 モジュール + 最終 ELF SHA-256: `a6c90e408dcf626c2a915b852b966f5b080d64b9b61838e30a956d5a5e969024`）
  - `make -j4 jit cng vm proteus-cc`: 全バイナリ再ビルド PASS
- **実装上の整理**: `L_lir_core` / `lir_verifier.scm` の既存スキーマを一切変更しない方針とし、ワイド/UTF 文字列は `.L_c99_ro_wstr_*` ラベルの `(bytes ...)` エントリとして `backend-c99-ro-label?` で `.rodata` へ配置、`_Alignas`（`eff-al >= 16`）はランタイム整列アドレスで処理した（`140c_x86_layout.scm` / `160b_c_isel.scm` は無改変）。
