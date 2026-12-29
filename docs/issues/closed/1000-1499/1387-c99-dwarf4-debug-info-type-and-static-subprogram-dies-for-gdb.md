---
ID: 1387
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] C99/C11 DWARF-4 `.debug_info` 構造体・型・静的関数 DIE 出力による GDB / CPython `python-gdb.py` (`test_gdb`) 完全対応 (ID: 1387)

## 1. 概要 / Summary
CPython 3.12 公式 `regrtest` Tier 2 全 492 スイート差動検証（[Issue #1322](./1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)）において、`test.test_gdb.test_misc`（2 failures）および `test.test_gdb.test_pretty_print`（22 errors）が失敗した。

### 根本原因（コード実測）
1. **`static` 関数シンボルの消失**:
   - [sema.scm](../../../../src/frontends/c99/sema.scm)（L305）が `static` 関数を `.L_c99_static_fn_<name>` へリネームする一方、元の C 関数名が `STB_LOCAL`/`STT_FUNC` として `.symtab` へ出力されず、GDB が `Function "builtin_id" not defined.` となっていた。
2. **DWARF `.debug_info` に子 DIE（型・構造体・関数・引数・グローバル）と `.debug_frame` CFI が存在しない**:
   - [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm) および [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) は DWARF v3 の 40 バイト固定 `DW_TAG_compile_unit`（`DW_CHILDREN_no`）と `.debug_line` のみを出力しており、`Tools/gdb/libpython.py`（`python-gdb.py`）が要求する型・構造体・ビットフィールド・typedef・関数・仮引数・グローバル変数 DIE および `.debug_frame` 巻き戻し情報を解決できなかった。

---

## 2. トレーサビリティ / Traceability
- 発見元 Issue: [Issue #1322 (CPython 3.12 公式 regrtest Tier 2 全 492 スイート差動検証)](./1322-cpython-312-official-regrtest-tier2-full-406-diff-suite.md)
- 関連資料:
  - [CS-03 CPython 3.12 (C11) コンパイル実証](../../../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [DSN-33-11 多言語フロントエンド ＆ CTFE 設計書](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - 既存 `-g` 最小 DWARF 実装（[test_c99_dwarf_debug.sh](../../../../tests/c99/test_c99_dwarf_debug.sh) / Issue #1281）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規モジュール
- [x] [dwarf4_builder.scm](../../../../src/backends/common/dwarf4_builder.scm)（DWARF-4 `.debug_abbrev`［33 エントリ固定表］/ `.debug_info` / `.debug_str` / `.debug_frame`［CIE + 実機械語プロローグ走査 FDE］/ `.rela.debug_{info,frame}` 2 パス直列化器：到達可能型グラフ解決・循環 struct 前方オフセット割当・ハッシュ重複排除 `.debug_str` プール・CWE-400 上限管理）

### 既存ファイル（更新済）
- [x] [helpers.scm](../../../../src/core/helpers.scm)（`*c99-dwarf-debug-meta*`, `*c99-dwarf-pinned-slots*`, `*c99-dwarf-opt-level*` の TU 間隔離フック）
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm)（`-g` 時のみ `dbg-typedefs`, `dbg-fn-info`［元 C 関数名・`static` 判定・宣言 span・戻り値/引数 typedef ヒント］, `dbg-var-td` を `typed-unit` の `ext-meta` へ記録）
- [x] [type_layout.scm](../../../../src/frontends/c99/type_layout.scm)（`c99-extract-dwarf-debug-meta`：`<c-layout-env>` から到達可能 struct/union/bitfield/enum/typedef を CWE-400 燃料上限付きで抽出し、`(dbg-td ...)` で `PyObject*` 等の typedef 名を保持してバックエンド独立 S 式へ直列化）
- [x] [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) / [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm) / [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)（`-g` 時の引数/ローカルのフレームスロット収集・全引数ホームスロットのピン留め・関数先頭 `.loc` 発行・`pp-line-map` + `-fdebug-prefix-map` 解決）
- [x] [132b_c99_mem2reg.scm](../../../../src/lir/132b_c99_mem2reg.scm) / [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) / [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm) / [134_lir_frame_finalize.scm](../../../../src/lir/134_lir_frame_finalize.scm)（`-g` 有効時のみピン留め済み引数ホームスロットを DSE / mem2reg / 線形スキャン / Chaitin-Briggs 彩色 / フレーム圧縮から保護）
- [x] [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)（`-g` 時に `static` 関数の元 C 名へ `.type <orig>, @function` + `.set <orig>, .L_c99_static_fn_<orig>`［`STB_LOCAL`, x86 レジスタ名衝突ガード付き］および関数先頭 `.loc` 巻き上げを実施）
- [x] [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) / [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)（`-g -c` 時の `dwarf4-build-sections` 統合・`.debug_frame` + `.rela.debug_frame` 出力・`DW_LNS_set_prologue_end`［`0x0a`］発行による 1 行関数含む正確な GDB プロローグスキップ）
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)（TU 単位のデバッグメタ／ピン状態リセットと最適化レベル伝播、`-g0`/非 `-g` 時の完全スキップ）
- [x] [sources.mk](../../../../mk/sources.mk) / [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) / [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) / [test_runtime.mk](../../../../mk/test_runtime.mk) / [test_144a_x86_assembler.scm](../../../../tests/passes/test_144a_x86_assembler.scm)
- [x] [test_c99_dwarf_debug.sh](../../../../tests/c99/test_c99_dwarf_debug.sh)（Groups 8–10 追加：全 51 項目）＆ [test_cpython_official_full.sh](../../../../tests/c99/test_cpython_official_full.sh)（`-g` 有効化＆`TRACKED_FEATURE_GAPS = {}` 空化）

---

## 4. セキュリティ・正確性・リソース制約対策 / Security & Threat Controls (CWE)
- **CWE-400**: 到達可能型プルーニング（`*c99-dbg-max-ast-fuel* = 250000`, `*c99-dbg-max-tags* = 4096`, `*c99-dbg-max-typedefs* = 2048`）および DWARF ビルダー上限（`*dwarf4-max-dies* = 65536`, `*dwarf4-max-type-depth* = 64`, `*dwarf4-max-strtab-bytes* = 4 MiB`）により、`Parser/parser.c` (`-g -O` 495 MB / 9.44s)・`Objects/unicodeobject.o` (`-g -O` 488 MB / 6.38s)・`Python/ceval.o` (`-g -O` 314 MB / 3.20s) を低 RSS・高速に処理。
- **CWE-20 / CWE-22**: 全ファイル名・`DW_AT_comp_dir` に `sanitize-source-path` ＆ `-fdebug-prefix-map` を適用し、`.debug_str` 格納前に NUL バイトを除去。
- **ELF 複数 TU `static` 隔離**: `STB_LOCAL`/`STT_FUNC` 出力により複数 TU の同名 `static` 関数が競合せずリンク・デバッグ可能（Group 8 検証済）。
- **非 `-g` / `-g0` ゼロ副作用**: `(debug-symbols-enabled?)` が `#f` の経路ではメタデータ収集・スロットピン・`STB_LOCAL` 別名・DWARF 生成を完全スキップ（Group 6 & Group 10 ビット完全一致・`check_scheme_no_diff = 0 diff`）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `-g` ビルド（`-g -c` および `-g -S`）で `static` 関数が元の C 関数名（`STB_LOCAL`, `STT_FUNC`）で `.symtab` と `DW_TAG_subprogram` に出力され、複数 TU に同名 `static` 関数があってもリンク競合せず GDB で `b <static_fn>` が解決すること
- [x] DWARF-4 `.debug_info` / `.debug_abbrev` / `.debug_str` / `.debug_frame` / `.rela.debug_{info,frame}` が全必須型・ビットフィールド・引数・ローカル・グローバル・CFI DIE を出力し、`readelf --debug-dump=info,frames,decodedline` が警告・破損エラー 0 件で解析できること
- [x] `make test_c99_dwarf_debug` が GDB `--batch` による `static` 関数ブレークポイント・引数／ローカル値表示・循環構造体 `ptype`/`p`・グローバル変数参照・1 行 `static` 関数プロローグスキップ・非 `-g` ビット完全一致を含めて 100% PASS すること（**51/51 PASS**）
- [x] CPython 3.12 公式 `test.test_gdb.test_misc` および `test.test_gdb.test_pretty_print`（`python-gdb.py`）が PASS すること（`-u none` 全 4/4 スイート PASS、`-u cpu` `PrettyPrintTests` **27/27 OK / 0 skip**、GCC 差動オラクル `--strict-gaps` **5/5 `MATCH_PASS`・`TRACKED_FEATURE_GAPS = 0`**）
- [x] Proteus 5 大品質ゲートおよび大型 TU / CPython TU 予算ゲートがすべて 100% PASS すること

---

## 6. 検証結果サマリー / Verification Results (2026-12-29)
- **CPython 3.12 公式 `test_gdb` ＆ `python-gdb.py` 実証**:
  - コア TU `-DNDEBUG -g -O` ビルド（全件 `readelf --debug-dump=info,frames,decodedline` **警告 0 件**）: `Python/bltinmodule.o` `2.02s / 238MB` (`388K`), `Python/ceval.o` `3.20s / 314MB` (`604K`), `Objects/unicodeobject.o` `6.38s / 488MB` (`1.2M`), `Parser/parser.o` `9.44s / 495MB` (`1.3M`)
  - `build/cpython312_proteus_tier2/python -B -m test -u none -v test.test_gdb.{test_misc,test_pretty_print,test_backtrace,test_cfunction}`: **4/4 PASS**（`Result: SUCCESS`）
  - `build/cpython312_proteus_tier2/python -B -m test -u cpu -v test.test_gdb.{test_misc,test_pretty_print}`: `PrettyPrintTests` **27/27 OK（0 failed, 0 skipped）**（`test_strings` Unicode ビットフィールド・`test_sets` `_PySet_Dummy` グローバル・`test_dicts`・`test_frames` 等全通過）
  - GDB `bt 5` + `py-bt` 実測: `builtin_id` → `cfunction_vectorcall_O` → `_PyObject_VectorcallTstate` → `PyObject_Vectorcall` → `_PyEval_EvalFrameDefault` の全 5 フレームの仮引数（`self`, `v`, `func`, `args`, `nargsf`, `kwnames`, `tstate`, `frame`, `throwflag`）が `-O1` 下でも完全復元され `py-bt` がネストした Python スタックトレースを正常出力
  - `tests/c99/test_cpython_official_full.sh --fresh --strict-gaps --filter '^test\.test_gdb\.'`（`TRACKED_FEATURE_GAPS = {}`）: **5/5 `MATCH_PASS`, `tracked_feature_gaps = 0`, `compiler_regressions = 0`, ratio = `0.97`**（`test_pretty_print`: Proteus `8164ms` vs GCC `8796ms`）
- **単体・統合テスト ＆ 5 大品質ゲート**:
  - `make test_c99_dwarf_debug`: **51/51 PASS**（Groups 1–10、`-O0`/`-O1`/`-O2`・multi-TU duplicate `static`・循環構造体・ビットフィールド・匿名 union・typedef・enum・`.debug_frame`・非 `-g`/`-g0` ビット完全一致）
  - Gate 1–3: `verify_zero_gauche` PASS, `lint_sexpr` (`750` files) PASS, `test_lint_sexpr` (`29/29`) PASS, `verify_module_headers` (`0 errors`), `test_verify_module_headers` (`17/17`), `verify_wasm_stubs_parity` PASS, `test_self_sast` (`169/169`) PASS, `self_sast` (`0 violation(s)`), `test_r7rs_traceability` (`100%`, 202 `.sld` / 86 `.scm`), `check_scheme_no_diff` (**`0 diff`**), `verify_md_links` PASS, `bash .githooks/pre-commit` PASS
  - TU 予算 ＆ ELF/Assembler/JIT: `test_c99_large_tu_budget` PASS (`310MB / 3692ms`), `test_cpython_tu_budget` **6/6 PASS**, `test_144a` PASS, `test_elf64` PASS, `test_jit_buffer` **27/27 PASS**
  - Gate 4: `./bootstrap.sh` **`stage2-modular == stage3-modular` ビット完全一致**（SHA-256: `1121a5d6e7b07fde361498d1857ada3583438def1d014c9a457cb80be629ade4`, 全 14 モジュール + `proteus_kernel_stdlib`, Stage 0a 0 違反, Stage 0c 83/83）
  - Gate 5: `make -j4 jit cng vm proteus-cc` PASS, `make test_fast` PASS, `make test_verify_regression` **73/73 PASS**
