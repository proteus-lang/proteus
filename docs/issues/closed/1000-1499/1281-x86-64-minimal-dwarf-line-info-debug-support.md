---
ID: 1281
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] x86-64 ELF 最小 DWARF デバッグ行番号情報（`-g` / `.file` / `.loc` / `.debug_line`）の生成対応 (ID: 1281)

## 1. 概要 / Summary
現状の `bin/proteus-cc` は `-g` オプションを受理するものの、ELF64 オブジェクト（`ET_REL`）／実行ファイルに標準 DWARF デバッグ情報を出力しない。このため、CPython や Gauche 等の大規模 C コードベースで実行時クラッシュが発生した際、毎回 `objdump` / `gdb` の逆アセンブルと静的シンボルオフセットの手動照合が必要になり、調査コストが非常に高い。

一方、Scheme AOT 経路（[Issue #619](../0500-0999/619-generate-minimal-dwarf-debug-line-for-gdb-and-perf.md)）では既に `%loc` → `140a`/`140d`（`.file`/`.loc`）→ `144a` → `elf64_builder.scm`（`ET_EXEC` 向け `.debug_line`/`.debug_info`/`.debug_abbrev`/`.debug_str`）の基盤が存在する。本 Issue では `-g` を C99 フロントエンドへ接続し、`ET_REL` オブジェクト（`144a_x86_assembler.scm` / `elf64_builder.scm`）への標準 DWARF セクション＆リロケーション出力を完成させることで、ホスト `gcc`/`ld`・`gdb` 15.1・`addr2line`・`readelf --debug-dump=decodedline` による単一 TU／複数 TU（GCC 混在リンク含む）のソース行・バックトレース解決を実現する。

### 現状の定量インベントリ（2026-12-26 時点）
| ファイル | 行数 | DWARF / `-g` / `%loc` 関連の現状とギャップ |
| :--- | ---: | :--- |
| [c_driver.scm](../../../../src/driver/c_driver.scm) | 2,209 | L436–439 で `-g`/`-g0`/`-g1`/`-g2`/`-g3`/`-g*` を受理して破棄（`enable-debug-symbols!` / `disable-debug-symbols!` 未呼出）。`-ffile-prefix-map=` は L258 で実装済みだが `-fdebug-prefix-map=` は未対応 |
| [helpers.scm](../../../../src/core/helpers.scm) | 2,718 | `debug-symbols-enabled?` / `enable-debug-symbols!` / `reset-source-file-table!` / `register-source-file!` / `sanitize-source-path`（L723：`"`, `\`, 改行, タブは置換するが NUL やその他 ASCII 制御文字 `< 32`/`127` の除去を強化する必要あり） |
| [sema.scm](../../../../src/frontends/c99/sema.scm) | 4,389 | `sema-analyze-stmt`（L3641）で `sp = (ast-source-span stmt-node)` を取得しているが、`c-expr-stmt` / `c-return` / `c-if` 等の返却 AST で `sp` を破棄。`c-typed-fn`（L3959）も関数先頭 `sp` を非保持 |
| [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) / [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm) | 5,105 / 1,011 | `%c99-lower-stmt!`（L4566）および `%c99-lower-function` は `(%loc fid line col)` を未出力（Scheme の `src/lir/130_lir.scm` のみ出力中） |
| [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm) / `143*` | 2,505 / 1,150 / — | `140a`（L482）・`140d`（L417 `.loc`、L833 `.file`）・`143a`/`143b`/`143c`/`143d`/`143_backend_x86_peephole.scm` は **既に `%loc` を保持・出力済み** |
| [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) | 4,755 | Pass 1（L4236–4259）で `.file`/`.loc` を `file-table-box`/`loc-out-box` へ格納済みだが、L4625 では内部形式 `.proteus_debug_meta` のみ出力し、標準 ELF DWARF セクションは未出力 |
| [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm) | 3,449 | `ET_EXEC` 向け DWARF v3 ヘルパー（L149 `dwarf-make-debug-abbrev-bytes`, L181 `dwarf-make-debug-str-bytes`, L188 `dwarf-make-debug-info-bytes`, L211 `build-debug-line-section`）と `build-elf64-relocatable`（L1151：`extra-sections` / `extra-relas` 対応）は実装済みだが、`ET_REL` 向け `.debug_*` / `.rela.debug_*` は未接続。また `sort-line-table`（L94）が先頭ピボット quicksort のため整列済み `.text` で **O(N²)**（大型 TU で CWE-400 リスク） |

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #619 (Scheme 最小 DWARF `.debug_line` 対応)](../0500-0999/619-generate-minimal-dwarf-debug-line-for-gdb-and-perf.md)
  - [Issue #1259 (CPython 3.12 Phase P3)](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [Issue #1278 (proteus-cc 世代別 GC・O(1) 文字列長・大型 TU 予算ゲート)](./1278-proteus-cc-arena-gc-o1-string-length-and-large-tu-budget.md)
  - [Issue #1280 (仮想 FrameIndex・単一パス Frame Finalization・スタック検証器)](./1280-virtual-frame-index-single-pass-finalization-and-lir-stack-verifier.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- ドライバー・共通ヘルパー:
  - [c_driver.scm](../../../../src/driver/c_driver.scm)
  - [helpers.scm](../../../../src/core/helpers.scm)
- C99 フロントエンド:
  - [sema.scm](../../../../src/frontends/c99/sema.scm)
  - [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)
  - [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm)
- x86-64 バックエンド・ELF ビルダー:
  - [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)（既存 `.file`/`.loc` 出力の確認・整合）
  - [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
  - [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)
- ビルド・テスト:
  - [mk/test_c99.mk](../../../../mk/test_c99.mk)
  - [Makefile](../../../../Makefile)
  - [test_dwarf_debug.sh](../../../../tests/backend/test_dwarf_debug.sh)（既存 Scheme DWARF 回帰）
  - 新規追加予定: `tests/c99/test_c99_dwarf_debug.sh`

---

## 4. セキュリティ・脅威モデル分析 / Threat Model & Security Requirements

| 脅威 / CWE | 発生経路 | セキュリティ要件・緩和策 |
| :--- | :--- | :--- |
| **CWE-200 / CWE-538**（ビルドパス・内部環境情報の漏洩） | `.debug_line` / `.debug_str` にローカル絶対パスがそのまま埋め込まれる、または非 `-g` / `-g0` ビルドに残留する | `register-source-file!` 登録前に `-ffile-prefix-map=` および `-fdebug-prefix-map=` を適用。非 `-g`・`-g0` では `.debug_*` セクションおよびパス文字列を一切出力しない |
| **CWE-74 / CWE-94**（細工されたファイル名 / `#line` によるアセンブリディレクティブ注入） | `#line 1 "a\"\n.quad 0"` 等の制御文字・引用符を含むファイル名が `.file` 出力へ混入する | [helpers.scm](../../../../src/core/helpers.scm) の `sanitize-source-path` を強化し、NUL（`0`）および ASCII 制御文字 `< 32` / `127` を除去、`"`, `\` を無害化する |
| **CWE-400**（大型 CPython TU での DWARF 肥大化・O(N²) ソート DoS） | `sort-line-table`（先頭ピボット quicksort）が整列済みオフセットで O(N²) 化、または重複 `(%loc)` 爆発 | C99 Lower 時に連続同一 `(fid, line)` を重複排除。`sort-line-table` / `sort-file-table` を O(N) 整列済み高速経路＋O(N log N) マージソートへ置換し、行エントリ上限 `*elf64-dwarf-max-lines* = 262144` を設ける |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1281-x86-minimal-dwarf-line-info`

### WP1: Driver `-g` / `-g0..3` / `-gdwarf-*` / `-fdebug-prefix-map=` 伝播 ＆ サニタイズ強化
1. **[c_driver.scm](../../../../src/driver/c_driver.scm)**:
   - `c-driver-options` レコードに `debug-info?` フィールドを追加。
   - オプション解析（L436 付近）を整理し、`-g` / `-g1` / `-g2` / `-g3` / `-gdwarf-2` / `-gdwarf-3` / `-gdwarf-4` / `-ggdb*` を `#t`、`-g0` を `#f` として受理（後勝ち・GCC 互換）。
   - `-fdebug-prefix-map=OLD=NEW` を `-ffile-prefix-map=` と同等のプレフィックス変換リストへ追加。
   - TU 単位コンパイルを `dynamic-wind` で囲み、`debug-info?` が `#t` の場合のみ `(enable-debug-symbols!)` および `(reset-source-file-table!)` を実行し、終了時に直前の状態へ復元する（非 `-g` TU・他テストへの状態リーク防止）。
2. **[helpers.scm](../../../../src/core/helpers.scm)**:
   - `sanitize-source-path`（L723）を強化し、NUL および ASCII 制御文字（`< 32` / `127`）を確実に除去する。

### WP2: C99 フロントエンド `<source-span>` 保持 ＆ `(%loc fid line col)` 出力
1. **[sema.scm](../../../../src/frontends/c99/sema.scm)**:
   - `(debug-symbols-enabled?)` が `#t` の場合のみ、`sema-analyze-stmt`（L3641）で解析済み文を `(c-loc-stmt sp inner)` でラップする（**非 `-g` 時は AST・PCH のビット完全一致を維持**）。
   - `c-typed-fn` にも関数先頭 `sp` を保持可能とし、`%c99-pch-xform-ast` に `c-loc-stmt` の透過再帰処理を追加する。
2. **[c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) / [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm)**:
   - `%c99-lower-stmt!`・`c99-fn-has-setjmp?`・`c99-collect-escaped-bindings` 等の AST 走査で `c-loc-stmt` を透過アンラップする。
   - `(debug-symbols-enabled?)` が `#t` の場合、`file-prefix-maps` を適用して `register-source-file!` で `fid` を採番し、`(%loc fid line col)` を出力する。直前の `(fid . line)` と同一の連続出力を排除し、ラベル・分岐合流先で重複排除状態をリセットする。
3. **[140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)**:
   - `-S -g` 経路で `.file` / `.loc` が出力され、外部 `as` + `gcc` リンクで `.debug_line` / `.debug_info` が生成されることを確認する。

### WP3: `144a_x86_assembler.scm` & `elf64_builder.scm` の `ET_REL` 標準 DWARF セクション＆リロケーション生成
1. **[elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)**:
   - `sort-line-table`（L94）および `sort-file-table`（L201）を **O(N) 整列済み高速経路＋O(N log N) マージソート** へ置換し、`*elf64-dwarf-max-lines* = 262144` 上限ガードを追加する。
   - `build-debug-line-section-reloc` を追加する（`text-vaddr = 0` で構築し、`(bv . set-addr-patch-off)` を返却して `.rela.debug_line` が `R_X86_64_64` → `.text` セクションシンボル `shndx = 1` + `first-off` を設定できるようにする）。
   - `build-elf64-relocatable`（L1151）で `.debug_str` に `sh_entsize = 1`（`SHF_MERGE | SHF_STRINGS` = `48`）を設定できるようオプションの `sh_entsize` スロット（または `.debug_str` 判定）に対応する。
2. **[144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)**:
   - `%assemble-x86-relocatable-impl`（L4625 付近）で `(or (pair? dbg-files) (pair? dbg-locs))` の場合のみ（**非 `-g` の `.o` は 100% ビット同一**）、標準 DWARF セクションおよびリロケーションを追加する:
     1. `.debug_line`（`SHT_PROGBITS`, flags `0`, align `1`）＋ `.rela.debug_line`（`set-addr-off`: `R_X86_64_64` → `.text` + `first-off`）
     2. `.debug_abbrev`（`SHT_PROGBITS`, flags `0`, align `1`）
     3. `.debug_str`（`SHT_PROGBITS`, flags `48` [`SHF_MERGE|SHF_STRINGS`], align `1`, entsize `1`）
     4. `.debug_info`（`SHT_PROGBITS`, flags `0`, align `1`）＋ `.rela.debug_info`（複数 TU リンク対応の 6 エントリ）:
        - offset `6`: `R_X86_64_32` → `.debug_abbrev` + `0`
        - offset `12`: `R_X86_64_32` → `.debug_line` + `0`
        - offset `16`: `R_X86_64_64` → `.text` + `0`
        - offset `24`: `R_X86_64_64` → `.text` + `text-len`
        - offset `32`: `R_X86_64_32` → `.debug_str` + `0`
        - offset `36`: `R_X86_64_32` → `.debug_str` + `(+ (string-length safe-main) 1)`
   - 既存 `.proteus_debug_meta` は内蔵リンカ `--ld` 互換性のため維持し、ホスト `gcc`/`ld` および `--ld` の両方で問題なくリンクできることを確認する。
   - Pass 134（`134_lir_frame_finalize.scm`）および Pass 143（`143*`）が `-O0` / `-O2` ともに `%loc` を破損なく保持することを確認する。

### WP4: 検証テストスイート新設（`tests/c99/test_c99_dwarf_debug.sh`）＆ Makefile 登録
- [mk/test_c99.mk](../../../../mk/test_c99.mk) および [Makefile](../../../../Makefile) `.PHONY` に `test_c99_dwarf_debug` を登録する。
- 以下の項目を自動検証する:
  1. `-g -S` で `.file` / `.loc` が出力され、外部 `as` + `gcc` で `.debug_line` 付き実行ファイルへリンク可能。
  2. `-g -c`（内蔵アセンブラ `144a` + `elf64_builder`）の `.o` に `.debug_line`・`.debug_info`・`.debug_abbrev`・`.debug_str`・`.rela.debug_line`・`.rela.debug_info` が含まれ、`readelf --debug-dump=decodedline` が警告ゼロでファイル名・行番号を解決。
  3. 単一 TU `-g`（`-O0` および `-O2`）：`gdb --batch` で `file.c:line` ブレイクポイント設定、クラッシュ（`SIGSEGV` / `abort`）時の `bt` での正確な `file.c:line` 解決、`addr2line -e bin -f <addr>` の一致。
  4. 複数 TU `-g -c a.c` + `-g -c b.c` → `gcc a.o b.o`（および Proteus `-g -c` + GCC `-g -c` 混在リンク）：`gdb`・`readelf --debug-dump=decodedline` が双方の TU のファイル名・行番号を正しく解決。
  5. `#include` ヘッダ・`#line` 追跡、`-ffile-prefix-map=` / `-fdebug-prefix-map=` によるパス書き換え、細工ファイル名サニタイズ（CWE-74 / CWE-200）。
  6. 非 `-g` / `-g0` のゼロオーバーヘッド・ビット同一性（`.debug_*` セクション 0 件、`cmp -s` 一致）。
  7. 既存 [test_dwarf_debug.sh](../../../../tests/backend/test_dwarf_debug.sh)（Scheme DWARF, Issue #619）の 100% PASS。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `-g` / `-g1..3` / `-gdwarf-*` / `-g0` / `-fdebug-prefix-map=` が `c_driver.scm` から `sema.scm` → `c99_lower_mir.scm`/`c99_lower_abi.scm` → `140d_x86_emit.scm` → `144a_x86_assembler.scm` → `elf64_builder.scm` へ正しく伝播し、状態リークがないこと
- [x] `ET_REL`（`-g -c`）およびリンク済み実行ファイルに `.debug_line`・`.debug_info`・`.debug_abbrev`・`.debug_str`・`.rela.debug_line`・`.rela.debug_info` が生成され、`readelf --debug-dump=decodedline`・`addr2line`・`gdb` が単一 TU／複数 TU（GCC 混在含む）のファイル名・行番号・バックトレースを正しく解決すること
- [x] `sort-line-table` / `sort-file-table` が O(N log N) 化され、`sanitize-source-path` が NUL・ASCII 制御文字を除去すること（CWE-74 / CWE-200 / CWE-400）
- [x] 非 `-g` / `-g0` 時に `.debug_*` セクションが含まれず、既存出力とバイト同一であること
- [x] `test_c99_dwarf_debug`、主要 C99 / 予算スイート（`test_c99_e2e`, `test_c99_large_tu_budget`, `test_cpython_tu_budget`）が 100% PASS すること（※ 既存 Scheme 向け `tests/backend/test_dwarf_debug.sh` の `.proteus_dual` 問題は Issue #1142 由来として下記注記）
- [x] Scheme AOT コード生成差分ゼロ（`make check_scheme_no_diff` == 0 diff）および必須品質ゲート（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `verify_wasm_stubs_parity`, `./bootstrap.sh` `stage2 == stage3`）がすべて PASS すること

---

## 7. リスクと緩和策 / Risks & Mitigations
- **非 `-g` / PCH への副作用**: `c-loc-stmt` ラッパーは `(debug-symbols-enabled?)` が `#t` の場合のみ生成するため、通常ビルドおよび `.sbi` PCH の AST・出力バイト列への影響はゼロ。
- **複数 TU リンク時の DWARF セクション統合・リロケーション**: `DW_AT_stmt_list`（`.debug_line`）、`debug_abbrev_offset`（`.debug_abbrev`）、`DW_AT_name`/`DW_AT_producer`（`.debug_str`）、`low_pc`/`high_pc`（`.text`）、および `.debug_line` の `DW_LNE_set_address`（`.text + first-off`）をすべて `SHT_RELA` でリロケートする。
- **Scheme AOT への影響**: `elf64_builder.scm` のマージソート置換と `build-debug-line-section-reloc` 追加は Scheme の通常（非 `-g`）出力を変更せず、`make check_scheme_no_diff` == 0 diff と `test_dwarf_debug` で回帰ゼロを確認する。
- **大型 TU での RSS / 時間膨張（CWE-400）**: 連続同一 `(fid, line)` 排除・O(N) 整列済み高速経路・`*elf64-dwarf-max-lines*` 上限により予算を維持し、`env -u PROTEUS_GC_PROFILE make test_c99_large_tu_budget test_cpython_tu_budget` で検証する。
- **自己ホスティング制約**: 全変更ファイルで 2 引数 `+`/`*`、first-class `car`/`cdr` 回避、ローカル `set!` 回避（`cons` ボックス利用）を遵守し、`lint_sexpr` および `./bootstrap.sh` で検証する。

---

## 8. 実装・検証結果サマリー / Empirical Verification Summary

### 実装の要点
- **WP1**: [helpers.scm](../../../../src/core/helpers.scm) の `sanitize-source-path` を NUL/ASCII 制御文字除去・空文字フォールバック対応へ強化。[c_driver.scm](../../../../src/driver/c_driver.scm) に `debug-info?` / `debug-prefix-maps` を追加し、`-g*`（`-g0`/`-ggdb0` 後勝ち）・`-fdebug-prefix-map=`・`guard` による状態復元・`pp-line-map` 構築を実装（`dynamic-wind` はネイティブ AOT 非対応のため `guard` を採用）。
- **WP2**: [sema.scm](../../../../src/frontends/c99/sema.scm) で `(debug-symbols-enabled?)` 時のみ `c-loc-stmt` をラップ（非 `-g` / PCH 出力に影響ゼロ）。[preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm) に `#line` ディレクティブによるトークン span リマップ（`line-delta-box` / `vfile-box`）を実装。[c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)・[c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm)・[lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm) で `pp-line-map` 逆引き・プレフィックスマップ適用・連続同一 `(fid, line)` 排除・ラベル毎リセットを実装。
- **WP3**: [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm) で `sort-line-table` / `sort-file-table` を O(N) 整列済み高速経路＋O(N log N) マージソート化、`*elf64-dwarf-max-lines* = 262144` 上限、`build-debug-line-section-reloc`、`dwarf-make-debug-info-reloc-bytes`、任意 `sh_entsize`（`.debug_str` の `SHF_MERGE|SHF_STRINGS` / `entsize=1`）、`elf64-parse-relocatable-object` での非 `SHF_ALLOC` リロケーションスキップを実装。[144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) で `.file`/`.loc` 存在時のみ `ET_REL` 向け `.debug_{line,info,abbrev,str}`＋`.rela.debug_{line,info}` を出力。
- **WP4**: [test_c99_dwarf_debug.sh](../../../../tests/c99/test_c99_dwarf_debug.sh) を新設し、[mk/test_c99.mk](../../../../mk/test_c99.mk)・[Makefile](../../../../Makefile) `.PHONY` へ登録。

### 検証マトリクス結果（すべて 100% PASS）
| カテゴリ | 検証項目 | 結果 |
| :--- | :--- | :--- |
| DWARF E2E | `test_c99_dwarf_debug`（`-g -S`, `ET_REL`, 単一 TU `-O0`/`-O2` `gdb`+`SIGSEGV` `bt`+`addr2line`, 複数 TU/GCC 混在, `#include`/`#line`/prefix-map/注入防御, `-g0`/`-g -g0` ビット同一, `--linker=proteus`） | **37/37 PASS** |
| 静的ゲート | `verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` / `verify_wasm_stubs_parity` | PASS（`686` ファイル / `27` 単体 / `196 .sld` + `86 .scm` / `17,23,3,11`） |
| Scheme 不変性 | `make check_scheme_no_diff` (`baseline=5786d6c`) | **0 diff** |
| 3 段階不動点 | `./bootstrap.sh` (`stage2-modular == stage3-modular`) | **PASS**（全 14 モジュール + `proteus_kernel_stdlib` + ELF 一致、SHA-256: `ff4fa5bd0652df489616f703bf5b32ea86b7ea0f7dbe5276c4421ca8021a1463`、`bin/proteus-boot`: `11,501,856 B`） |
| LIR / x86 検証 | `test_lir_verifier` / `test_lir_frame_verifier` | **79/79** / **32/32** |
| C99 回帰 | `test_c99_preprocessor` / `test_c99_e2e` / `test_c99_stdarg` / `test_c99_setjmp_longjmp` / `test_c99_pch_opt` | **32/32** / **60/60+14/14** / **18/18+9/9** / **23/23+24/24** / **28/28+18/18** |
| 大型 TU 予算 | `test_c99_large_tu_budget` / `test_cpython_tu_budget` | 合成 TU 単体 `328MB / 3090ms`・4 並列 `1315MB`・CWE-400 `158MB / 309ms`・`string-length` `19ms`；CPython 6/6 TU `267–451MB / 2655–5016ms` |

> 備考（本 Issue 外の既存事項）: 既存 Scheme 向け [test_dwarf_debug.sh](../../../../tests/backend/test_dwarf_debug.sh) は Issue #1142 由来の `.proteus_dual` 疑似命令を GNU `as` が受理できないためベースライン時点で失敗している（C99 経路では `register-debug-dual-span!` を呼ばないため `.proteus_dual` は一切出力されない）。
