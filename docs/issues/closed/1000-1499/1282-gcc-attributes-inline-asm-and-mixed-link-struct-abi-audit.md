---
ID: 1282
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] GCC 拡張属性・拡張インラインアセンブリ拡充および GCC 混在リンク構造体 ABI 整合監査 (ID: 1282)

## 1. 概要 / Summary
`bin/proteus-cc` は glibc の GCC 専用インラインアセンブリを回避するため意図的に `__GNUC__` を定義していないが、その結果として実世界の C コードベースやシステムヘッダで以下の ABI / 互換性ギャップが顕在化した。
- **システムヘッダ分岐**: glibc `<sys/cdefs.h>:290-292` が非 `__GNUC__` 経路で `# define __attribute__(xyz) /* Ignore */` を定義し、`#include <stdio.h>` / `<stdint.h>` 以降の全 `__attribute__((...))` を無音消去していた。
- **構造体レイアウト乖離**: CPython `Include/internal/pycore_tracemalloc.h:43-50` の `#ifdef __GNUC__ __attribute__((packed))` が無視され、GCC ビルド `.o`（12 B）と Proteus ビルド `.o`（16 B）で構造体サイズが 4 B ずれ、`_PyRuntimeState` 内のオフセットが不一致となる（外部 `.so` 拡張や GCC 混在リンク時の重大な ABI リスク）。
- **GNU/C 拡張ロングテール**: 静的 Flexible Array Member 初期化子、`__attribute__((packed|aligned|visibility|constructor|destructor|cleanup))`、高度な拡張インライン asm サブセット（CPython 3.13+ `mimalloc` 等）の要求。

本 Issue では GCC 拡張属性・拡張インライン asm サブセット・ELF 可視性／`.init_array`/`.fini_array` を一式実装し、さらに GCC 混在リンク時の 12 バイト `{INTEGER, INTEGER}` 値渡し戻り値バグ（CP0 `map`/`for-each` 融合による `%rdx` 早期破壊）を発見・修正した上で、GCC との ABI 整合自動監査スイートを新設した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1259 (CPython 3.12 Phase P3)](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [Issue #1260 (CPython 3.12 Phase P4)](../../1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
  - [Issue #1262 (CPython 3.13 コンパイル対応)](../../1262-cpython-3-13-compilation-mimalloc-and-free-threaded-build.md)
  - [Issue #1280 (仮想 FrameIndex・スタック検証器)](./1280-virtual-frame-index-single-pass-finalization-and-lir-stack-verifier.md)
  - [Issue #1281 (x86-64 最小 DWARF `.debug_line` 対応)](./1281-x86-64-minimal-dwarf-line-info-debug-support.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- PEG 文法・生成パーサ:
  - [c99.peg](../../../../src/peg/grammars/c99.peg)
  - [generated_c99_parser.scm](../../../../src/frontends/c99/generated_c99_parser.scm)
- C99 フロントエンド・型レイアウト・Lowering:
  - [preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm)
  - [parser.scm](../../../../src/frontends/c99/parser.scm)
  - [type_layout.scm](../../../../src/frontends/c99/type_layout.scm)
  - [sema.scm](../../../../src/frontends/c99/sema.scm)
  - [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)
  - [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm)
  - [c99_lower_inline_asm.scm](../../../../src/frontends/c99/c99_lower_inline_asm.scm)
  - [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)
- LIR・検証器・モジュールヘッダ:
  - [nanopass_meta.scm](../../../../src/core/nanopass_meta.scm)
  - [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)
  - [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- ELF ビルダー・内蔵アセンブラ:
  - [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)
  - [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
- ビルド・テスト:
  - [mk/test_c99.mk](../../../../mk/test_c99.mk)
  - [Makefile](../../../../Makefile)
  - [test_c99_gcc_abi_audit.sh](../../../../tests/c99/test_c99_gcc_abi_audit.sh)

---

## 4. セキュリティ・脅威モデル分析 / Threat Model & Security Requirements

| 脅威 / CWE | 発生経路 | セキュリティ要件・緩和策 |
| :--- | :--- | :--- |
| **CWE-704 / CWE-843**（型・ABI レイアウト不一致によるメモリ解釈破損） | `packed` / `aligned(N)` 構造体の `sizeof` / `offsetof` が GCC ビルド `.o` と乖離、または 12 B `{INTEGER, INTEGER}` 戻り値 `%rdx` 破壊 | `type_layout.scm` を GCC SysV ABI に完全一致させ、`%c99-lower-store-ret-pieces!` を明示 2 パス化。`test_c99_gcc_abi_audit` で自動照合 |
| **CWE-121 / CWE-125 / CWE-787**（境界外スタック／ヒープ読み書き） | 非整列 `packed` ビットフィールドによる構造体末尾超過読み書き、過大な `aligned(N)` によるオフセット溢れ | `u24`/`u40`/`u48`/`u56`/`u72` のバイト単位安全読み書き、`aligned(N)` 2 の冪かつ `<= 65536`（CWE-20）Fail-Closed 検証 |
| **CWE-400**（属性・インライン asm 制約展開の DoS） | 深いネストの `__attribute__` または巨大テンプレート／多数の制約オペランド | 固定アリティ・上限付き走査を維持し、`test_c99_large_tu_budget` / `test_cpython_tu_budget` 予算を遵守 |

---

## 5. 実装結果サマリ / Implementation Summary

### WP1: `packed` ＆ `aligned(N)` 構造体・共用体・メンバ・変数レイアウト
- **`c99.peg` / `parser.scm` / `generated_c99_parser.scm`**: `struct_or_union_specifier` にタグ前・`}` 後の `gnu_attribute*` を追加し、`struct_declarator` 末尾属性および `aligned(2 * 8)` 等の演算子を保持してパーサを再生成。
- **`type_layout.scm`**: `c99-compute-struct-layout!` に `struct-packed?` / `struct-req-align` / メンバ単位 `packed` を導入。GCC 互換の packed ビットフィールド詰めと `:0` 境界整列（`PBF=3,1`, `PBF0=5,1`, `PBF2=3,1`）を実装。
- **`c99_lower_abi.scm` / `lower_to_lir.scm`**: `u24`/`u40`/`u48`/`u56`/`u72` の非整列・末尾超過安全なバイト単位ビットフィールド読み書きおよび静的初期化子対応（`%c99-su-type-bytes`）を実装。
- **`sema.scm`**: `%sema-extract-attrs` を slots 4..9（`packed?`, `attr-align`, `visibility`, `constructor`, `destructor`, `cleanup`）へ拡張。`aligned(N)` の 2 の冪・`<= 65536` 検証、`packed`＋`aligned(2)` 許容を実装。

### WP2: `visibility` / `constructor`/`destructor` / `cleanup(fn)` ＆ 静的 FAM
- **`visibility("default"|"hidden"|"protected"|"internal")`**: `sema.scm` から `.hidden`/`.protected`/`.internal` を `top-asm` へ出力（LIR/ASM スキーマ不変）。`144a_x86_assembler.scm` が `vis-box` に収集し、`elf64_builder.scm`（`elf64-build-rel-symtab-with-sections-vis`）が `st_other`（`STV_*`）を書き出す。
- **`constructor` / `destructor`（優先度 `0..65535`）**: 前方宣言から定義への引き継ぎ、`.init_array.<05d>` / `.fini_array.<05d>` 出力、`144a_x86_assembler.scm` の `.init_array` 完全一致修正＋`asm-extra-sec-spec` へ `SHT_INIT_ARRAY=14` / `SHT_FINI_ARRAY=15` 追加。
- **`cleanup(fn)`**: 自動ローカル変数限定検査（グローバル／`static`/`extern`/`register` は `C99-SEMA-006`）、`c99_lower_mir.scm` のスコープスタックによる `c-block` / `c-break` / `c-continue` / `c-return`（戻り値退避後に LIFO 実行） lowering、`c99-collect-escaped-bindings` の `c-register-cleanup` 走査対応。
- **静的 FAM 初期化子**: 位置指定・指示付き・文字列初期化子の動作を確認し、非静的ローカル自動変数への FAM 初期化を `C99-LAY-002` で Fail-Closed 拒否。

### WP3: `__GNUC__` 互換方針評価 ＆ 拡張インライン asm 拡充
- **`__GNUC__` 評価結論**: デフォルト非 `__GNUC__` を維持する（glibc の GCC 専用インライン asm・ビルトイン露出を回避）。一方、glibc `<sys/cdefs.h>:290-292` が `# define __attribute__(xyz)` を空展開して全 `__attribute__` を無音消去していた根本原因を特定し、`preprocessor.scm` の `cpp-define-function!` で空ボディの `__attribute__` 再定義を無視する最小修正を適用した。結果として `<sys/resource.h>`（通常・`_FILE_OFFSET_BITS=64` 双方）・`<sys/stat.h>`・`<time.h>`・`<pthread.h>` が GCC と完全一致。
- **拡張インライン asm（`c99_lower_inline_asm.scm` / `nanopass_meta.scm` / `lir_verifier.scm`）**: `%c99-asm-has-intel-bracket?`（`%[name]` の Intel 誤判定修正）、`%c99-asm-is-pure-mem-cstr?`（`"rm"`/`"=rm"`/`"g"` 右辺値対応）、`%k[name]` 等幅修飾子＋`%[name]` 二重反転防止、`inline-asm-parse-input-constraint-ex` による名前付き tie 制約 `"[name]"`、`*inline-asm-uid-box*` による `%=` 一意ラベル展開を実装。

### WP4: 混在リンク ABI バグ修正 ＆ 自動監査スイート
- **12 B `{INTEGER, INTEGER}` 戻り値 `%rdx` 破壊修正（`c99_lower_abi.scm`）**: `%c99-lower-store-ret-pieces!` 内の `(let ((saved-pieces (map ...))) (for-each ... saved-pieces))` が CP0 `map`/`for-each` 融合で単一ループ化され、piece 1（`%rdx`）退避前に piece 0 ストアが `%arg2`（`%rdx`）を上書きしていたバグを発見し、明示 2 パス `let loop` へ修正。
- **`tests/c99/test_c99_gcc_abi_audit.sh` 新設**: Group 1〜6（計 14 項目）を `mk/test_c99.mk` および `Makefile` `.PHONY` に登録。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `packed`・`aligned(N)` を含む主要 GCC 拡張属性の構造体サイズ・アライメント・オフセットが GCC と一致し、`test_c99_gcc_abi_audit` で自動検証されること
- [x] GCC 混在リンク時の代表的な ABI 乖離（`tracemalloc_frame` 12 B のポインタ・値渡し双方）が解消・自動検証されること
- [x] `visibility` / `constructor` / `destructor` / `cleanup` / 静的 FAM 初期化子・`c99_lower_inline_asm.scm` 拡張サブセットのテストが 100% PASS すること
- [x] 既存 C99 回帰（`test_c99_e2e`, `test_c99_struct_union_layout`, `test_c99_stdarg`, `test_c99_setjmp_longjmp`, `test_c99_dwarf_debug`, `test_c99_large_tu_budget`, `test_cpython_tu_budget`, `test_cpython_p3`）および必須品質ゲート（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `verify_wasm_stubs_parity`, `check_scheme_no_diff == 0 diff`, `./bootstrap.sh` `stage2 == stage3`）がすべて PASS すること

---

## 7. 検証エビデンス / Verification Evidence
- **新設スイート**: `env -u PROTEUS_GC_PROFILE make test_c99_gcc_abi_audit` → **14/14 PASS**（Group 1 レイアウト一致・Group 2 `tracemalloc_frame` 混在リンク・Group 3 システムヘッダ通常/FOB=64 一致・Group 4a `visibility`・4b `constructor`/`destructor` 優先度順・4c `cleanup(fn)` LIFO・4d 静的 FAM・Group 5 拡張インライン asm・Group 6 CWE-20 負例 6 件）。
- **ブートストラップ不動点**: `./bootstrap.sh` → 14 モジュール・`proteus_kernel_stdlib`（`.s`/`.o`）・最終 ELF **ビット完全一致**（`stage2-modular == stage3-modular`, SHA-256: `a4f70e772a353396fcf287428089994128f39647ece6dc0dfd5dbe12283bc3ad`）、`SAST-SELFHOST-*` 新規警告 0。
- **Scheme コード生成不変性**: `make check_scheme_no_diff` → **0 diff**（baseline `f7d135f`）。
- **静的ゲート**: `test_c99_generated_parser_freshness` PASS、`verify_zero_gauche` PASS、`lint_sexpr` 686/686 PASS、`test_lint_sexpr` 27/27 PASS、`test_r7rs_traceability` 100% PASS、`verify_wasm_stubs_parity` PASS。
- **回帰スイート（全 PASS）**:
  - `test_c99_struct_union_layout`: `89/89` + host GCC oracle PASS
  - `test_c99_e2e`: `60/60` PASS
  - `test_c99_stdarg`: `18/18` PASS
  - `test_c99_setjmp_longjmp`: `23/23` PASS
  - `test_c99_dwarf_debug`: `37/37` PASS
  - `test_c99_large_tu_budget` / `test_cpython_tu_budget`: PASS
  - `test_cpython_p3`: PASS（`libpython3.12.a` 155/155, `b1_smoke`/`b2_stdlib`/`b3_threading_tls`/`b4_unittest`）
  - `test_lir_verifier`: `79/79` PASS
  - `test_lir_frame_verifier`: `32/32` PASS
