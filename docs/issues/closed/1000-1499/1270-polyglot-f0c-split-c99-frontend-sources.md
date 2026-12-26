---
ID: 1270
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Polyglot Interop Phase F0-c: `mk/sources.mk` の C99 フロントエンド 2 層分離（解析・型層 vs LIR 降格層） (ID: 1270)

## 1. 概要 / Summary
[DSN-33-50](../../../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)（§5.4・§7.1）および完了済み前提基盤 [Issue #1268](1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)（F0-a）・[Issue #1269](1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)（F0-b）に続き、`(import-c "foo.h")` ヘッダ直接インポートおよび混在ビルドに向けて、[sources.mk](../../../../mk/sources.mk) の `C99_FRONTEND_SOURCES` を以下の 2 層へ分離した。

- **`C99_PARSE_SEMA_SOURCES`**: `$(PEG_SOURCES)` + `c_lang.scm`, `float_ieee754.scm`, `type_layout.scm`, `parser.scm`, `generated_c99_parser.scm`, `lexer.scm`, `preprocessor.scm`, `sema.scm` — ヘッダ解析・型レイアウト・ABI 抽出・意味解析専用（LIR 降格・ランタイムビルトイン・LIR VM に非依存）
- **`C99_LOWER_SOURCES`**: `lib/core/c_runtime_builtins.scm`, `src/runtime/c99_fast_rt.scm`, `c99_lower_mir.scm`, `c99_lower_abi.scm`, `c99_lower_inline_asm.scm`, `lower_to_lir.scm` — `.c` 実装の LIR 降格・静的データ出力・組込みランタイム用
- **`C99_FRONTEND_SOURCES = $(C99_PARSE_SEMA_SOURCES) $(C99_LOWER_SOURCES)`** — `WASM_CC_SRCS` および全既存 C99 テストターゲットとの完全後方互換を維持

### 解消した 2 件の逆方向リーク
1. **`sema.scm` → `lib/core/c_runtime_builtins.scm`**: 純粋な C99 ABI 定数・述語 8 個（`*c99-jmp-buf-slots*`, `*c99-jmp-buf-size*`, `*c99-jmp-buf-align*`, `*c99-setjmp-fn-names*`, `*c99-longjmp-fn-names*`, `c99-setjmp-fn-sym?`, `c99-longjmp-fn-sym?`, `c99-setjmp-or-longjmp-sym?`）を [c_runtime_builtins.scm](../../../../lib/core/c_runtime_builtins.scm) から [c_lang.scm](../../../../src/frontends/c99/c_lang.scm) へ移設。
2. **`type_layout.scm` → `src/vm/lir_interpreter.scm`**: 静的データバイトエンコーダ 3 個（`c99-int->le-bytes`, `c99-f32->le-bytes`, `c99-f64->le-bytes`）を [type_layout.scm](../../../../src/frontends/c99/type_layout.scm) から [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm) へ移設。

あわせて [build.mk](../../../../mk/build.mk) の単一モジュール `build/c99_frontend.o` を `build/c99_parse_sema.o` と `build/c99_lower.o` に分割して `C_DRIVER_OBJS` へ順連結し、ELF リンク境界（`nm -u`）で片方向依存（重複 **0 シンボル**）を機械的に実証した。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../../../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)（§5.4, §7.1）
  - [DSN-33-11 多言語フロントエンド（C99/Scheme）共通基盤 ＆ CTFE アーキテクチャ設計書](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-14 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- 前提完了 Issue:
  - [Issue #1268 (F0-a: `%lir-program` 正規アクセサ・`FuncAttr`・`sbi-merge-lir-modules` 拡張)](1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)（Closed）
  - [Issue #1269 (F0-b: LIR・バックエンドの `c99?`/`c-tu` 関数単位ディスパッチ化)](1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)（Closed）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [sources.mk](../../../../mk/sources.mk) — `C99_PARSE_SEMA_SOURCES` / `C99_LOWER_SOURCES` を定義し、`C99_FRONTEND_SOURCES = $(C99_PARSE_SEMA_SOURCES) $(C99_LOWER_SOURCES)` として合成
- [x] [build.mk](../../../../mk/build.mk) — `build/c99_frontend{_in.scm,.s,.o}` を `build/c99_parse_sema{_in.scm,.s,.o}` + `build/c99_lower{_in.scm,.s,.o}` へ分割し、`C_DRIVER_OBJS` を更新
- [x] [test_c99.mk](../../../../mk/test_c99.mk) & [Makefile](../../../../Makefile) — `test_c99_int_lowering` を `$(C99_FRONTEND_SOURCES)` へ統一し、`test_c99_parse_sema_standalone` ターゲット（`.PHONY`）を追加
- [x] [c_lang.scm](../../../../src/frontends/c99/c_lang.scm) & [c_runtime_builtins.scm](../../../../lib/core/c_runtime_builtins.scm) — 純粋 C99 `jmp_buf` / `setjmp`/`longjmp` ABI 定数・述語 8 個を `c_runtime_builtins.scm` から `c_lang.scm` へ移設
- [x] [type_layout.scm](../../../../src/frontends/c99/type_layout.scm) & [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm) — 静的データバイトエンコーダ 3 個を `type_layout.scm` から `lower_to_lir.scm` へ移設
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) & [c_driver_entry.scm](../../../../src/driver/entries/c_driver_entry.scm) — モジュール連携ヘッダコメントを `c99_vm / c99_parse_sema / c99_lower / c99_driver` へ更新（[module_header.scm](../../../../src/core/module_header.scm) は無改変）
- [x] [test_c99_parse_sema_standalone.scm](../../../../tests/c99/test_c99_parse_sema_standalone.scm) & [test_c99_parse_sema_standalone.sh](../../../../tests/c99/test_c99_parse_sema_standalone.sh) — 単独ランタイム（16/16）＋ELF `nm -u` 境界検証＋Wasm サイズ予算検証を新設

---

## 4. セキュリティ・アーキテクチャ不変条件 / Security & Architectural Invariants

| 観点 / リスク | 想定シナリオ | 対策・不変条件 |
| :--- | :--- | :--- |
| **片方向レイヤ境界（CWE-1047 / 循環依存防止）** | 将来の変更で `sema.scm` や `type_layout.scm` が再び `c99_lower` / `lir_interpreter` / `c_driver` を参照し、単独リンクが破綻する | `test_c99_parse_sema_standalone.sh` で `U(build/c99_parse_sema.o) ∩ D(build/c99_lower.o ∪ build/c99_vm.o ∪ build/c99_driver.o) == ∅` を `nm` で機械検証（全 0 重複 PASS） |
| **Wasm 予算 ＆ 攻撃面最小化** | `C99_FRONTEND_SOURCES` 変更や不要リンクにより `proteus-compiler.wasm` が `10 MiB` 予算を超過する／import 面が肥大化する | `proteus-compiler.wasm` `9,593,192 B`（`9.15 MiB < 10 MiB`, 4 imports）、`proteus-cc.wasm` `5,840,738 B`（`5.57 MiB`, 4 imports）を維持 |
| **`.init_array` モジュール初期化順序** | `C_DRIVER_OBJS` のリンク順誤りにより、`c99_lower.o` が `c99_parse_sema.o` のトップレベル定義より先に初期化される | `C_DRIVER_OBJS` で `build/c99_parse_sema.o` を `build/c99_lower.o` の直前に配置（`c99_vm.o` → `c99_parse_sema.o` → `c99_lower.o` → `c99_driver.o` → `c_driver_entry.o`） |
| **ゼロ回帰・`proteus-boot` 不変性** | 移設や `Makefile` 変更が Scheme コンパイラ出力や自己ホスト不動点へ影響する | `src/core/module_header.scm` 無改変、`make check_scheme_no_diff` **0 差分**、`./bootstrap.sh` `stage2 == stage3`（SHA-256 不変）を達成 |
| **自己ホスト Scheme 規約** | 移設コードが `lint_sexpr` 違反や Gauche 依存を持ち込む | `make verify_zero_gauche`・`make lint_sexpr`（672 files）・`make test_lint_sexpr`（27 tests）全 PASS |

---

## 5. 検証結果サマリー / Verification Summary
- **ビルド & Wasm サイズ予算**:
  - `make -j4 proteus-cc jit cng vm`: **PASS**（`build/c99_parse_sema.o`・`build/c99_lower.o` 独立並列コンパイル、`build/c99_frontend.*` 削除確認）
  - `make wasm-cc wasm-compiler wasm-codegen-preview`: **PASS**
    - `build/proteus-compiler.wasm`: **`9,593,192 B`（`9.15 MiB < 10.00 MiB`, 4 imports）**
    - `build/proteus-cc.wasm`: **`5,840,738 B`（`5.57 MiB < 7.50 MiB`, 4 imports）**
- **単独動作 & ELF リンク境界**:
  - `make test_c99_parse_sema_standalone`: **`16/16` PASS** + `U(c99_parse_sema.o) ∩ D(c99_lower.o / c99_vm.o / c99_driver.o) == ∅`（**0 symbols** across 158 undef vs 8315 / 8029 / 2331 def）
- **C99 回帰スイート（全 10 本）**:
  - `test_c99_peg_grammar`: **`20/20`** / `test_c99_lexer`: **`75/75`** / `test_c99_preprocessor`: **`32/32`** / `test_c99_parser`: **`21/21`**
  - `test_c99_int_lowering`: **`72/72`** / `test_c99_struct_union_layout`: **`89/89 + 4/4` E2E** / `test_c99_setjmp_longjmp`: **`23/23`**
  - `test_c99_pch_opt`: **`28/28 + 18/18` E2E** / `test_c99_lir_vm_checked`: **`43/43`** / `test_c99_fpic_shared`: **`32/32 + 8/8` E2E**
- **Wasm E2E スイート（全 3 本）**:
  - `test_proteus_cc_wasm_e2e.sh`: **all 6 groups verified**
  - `test_proteus_compiler_wasm_e2e.sh`: **all 12 groups verified**
  - `test_wasm_pipeline_parity_e2e.sh`: **all 4 groups verified**（`hof 706.42 ms < 750 ms`）
- **不変性・自己ホスト・静的ゲート**:
  - `make check_scheme_no_diff`: **`0 diff lines`**（baseline=`e006677`）
  - `./bootstrap.sh`: **PASS**（全 14 モジュール・`proteus_kernel_stdlib.{s,o}`・ELF `stage2-modular == stage3-modular` ビット完全一致、`bin/proteus-boot` SHA-256: `4e485da5eb939dfa711f0ff5d953017c00b8058746dda63ad1268f01f687148a`, `11,113,512 B`、Stage 0c `49/49`）
  - `git diff src/core/module_header.scm`: 空（無改変）
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity`: **PASS**（672 files, 27 tests, 196 `.sld`, 86 `.scm`, 17/23/3 stubs + 11 passes）
  - `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check`: **PASS**

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `mk/sources.mk` が `C99_PARSE_SEMA_SOURCES` / `C99_LOWER_SOURCES` に分離され、`C99_FRONTEND_SOURCES = $(C99_PARSE_SEMA_SOURCES) $(C99_LOWER_SOURCES)` で後方互換を維持していること
- [x] `sema.scm` → `c_runtime_builtins.scm` および `type_layout.scm` → `lir_interpreter.scm` の 2 件の逆方向リークが解消されていること
- [x] `mk/build.mk` が `build/c99_parse_sema.o` と `build/c99_lower.o` を独立ビルドし、`C_DRIVER_OBJS` で順連結されていること
- [x] `src/core/module_header.scm` が無改変であること
- [x] 全品質ゲート（`proteus-cc`/`jit`/`cng`/`vm`, `wasm-cc`/`wasm-compiler`/`wasm-codegen-preview`, `test_c99_parse_sema_standalone`, C99 10 スイート, Wasm E2E 3 スイート, `check_scheme_no_diff` 0 差分, `./bootstrap.sh` `stage2 == stage3`, 静的/トレーサビリティ/サイト/公開主張検証）が PASS すること
