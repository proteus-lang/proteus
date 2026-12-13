---
ID: 1089
種別: Bug
優先度: High
ステータス: Closed
---

# [BUG] `make -C proteus test` 並列実行時の Shard 3/4 ディレクトリ・計時不具合および stdlib `map`/`for-each` 未定義シンボル参照の修正 (ID: 1089)

## 1. 概要 / Summary
`make -C proteus test`（`-j4` 並列テストスイート）実行時に発生するすべての失敗を解消する。初期報告の `test_scheme_shard_3`（Shard S3-LIR-C99）の 2 件に加え、全ターゲット通し実行およびシャード監査で顕在化した潜在バグ・リンクエラー計 4 件を対象とした。

### 再現手順 / Steps to Reproduce
1. `rm -rf build/test_c_ddc build/test_elf_static_linker build/tmp_sbi_*`
2. `make -C proteus test`

### 再現環境 / Environment
- OS / Env: Linux x86-64 (`make -C proteus test`, `-j4`, Gauche `gosh`)
- File: [proteus/Makefile](../../../proteus/Makefile), [proteus/tests/test_c_ddc_determinism.scm](../../../proteus/tests/test_c_ddc_determinism.scm), [proteus/tests/test_ir_serialization.scm](../../../proteus/tests/test_ir_serialization.scm), [proteus/tests/test_elf_static_linker.scm](../../../proteus/tests/test_elf_static_linker.scm), [lib/list.scm](../../../lib/list.scm)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [proteus/tests/test_c_ddc_determinism.scm](../../../proteus/tests/test_c_ddc_determinism.scm)
- [x] [proteus/tests/test_ir_serialization.scm](../../../proteus/tests/test_ir_serialization.scm)
- [x] [proteus/tests/test_elf_static_linker.scm](../../../proteus/tests/test_elf_static_linker.scm)
- [x] [proteus/Makefile](../../../proteus/Makefile)
- [x] [lib/list.scm](../../../lib/list.scm)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **`tests/test_c_ddc_determinism.scm`（Shard 3 失敗）**:
   `build/test_c_ddc/dir_a/out1`, `dir_a/out2`, `dir_b` へ直接書き込むが、ディレクトリ作成は単体ターゲット `test_c_ddc_unit` にしか存在せず、`test_scheme_shard_3` は `@mkdir -p build` のみ実行していたため、クリーンビルド直後の Shard 3 実行で失敗していた。
2. **`tests/test_ir_serialization.scm`（Shard 3 失敗）**:
   Group 5.2 が `iters = 3` かつ GC バリアなしのウォールクロック時間 (`sbi-test-now-seconds`) のみで `.sbi v2` PCH リロード高速化率 (`>= 2.0x`) を判定しており、`-j4` 高負荷時の OS スケジューリング遅延・GC 持ち越しによりフレークしていた。また `build/tmp_sbi_*` パスが PID 分離されていなかった。
3. **`tests/test_elf_static_linker.scm` ＋ `Makefile`（Shard 4 潜在クリーンビルド失敗）**:
   `build/test_elf_static_linker` へ直接出力するが、単体ターゲット `test_elf_static_linker` のみが `mkdir -p` しており、`test_scheme_shard_4` は `build/` しか作成していなかった。
4. **`lib/list.scm`（`test_base_procedures` / `test_srfi_135` リンク失敗）**:
   `(define map %r7rs-map)` と `(define for-each %r7rs-for-each)` が単純なグローバル変数エイリアスになっていたため、AOT stdlib (`build/proteus_stdlib.o`) に関数シンボル `proteus_fn_map` / `proteus_fn_for_each` が生成されず、`(!allow-extern #t)` + `build/proteus_stdlib.o` リンクの `test_base_procedures` と `test_srfi_135` が未定義参照で失敗していた。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 単体ターゲット `test_c_ddc_unit` 等を先に実行する、負荷の低い状態で再実行する等。
* **恒久対策 (Permanent Fix)**:
  1. `test_c_ddc_determinism.scm` 内で PID 分離一時ディレクトリ `build/test_c_ddc_<pid>` を作成・利用・削除する。
  2. `test_ir_serialization.scm` 内で PID 分離一時ディレクトリ `build/tmp_sbi_<pid>` を作成・利用・削除し、Group 5.2 をウォームアップ＋`(gc)` バリア＋`iters = 15`＋プロセス CPU 時間 (`sys-times`) 優先計測へ改める。
  3. `test_elf_static_linker.scm` および `Makefile` (`test_scheme_shard_4`) で `build/test_elf_static_linker` を確実に作成する（後続 `test_sh_elf_static_linker` 用に出力先は維持）。
  4. `lib/list.scm` の `map` / `for-each` を `%r7rs-map` / `%r7rs-for-each` を保持したまま明示的な `case-lambda` 関数定義とし、`build/proteus_stdlib.o` に `proteus_fn_map` / `proteus_fn_for_each` をエクスポートさせる。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1089-fix-make-proteus-test-shard3-and-stdlib-link-errors`

1. `proteus/tests/test_c_ddc_determinism.scm`: `*ddc-tmp-root*` (`build/test_c_ddc_<pid>`) と `ddc-path` を導入し、生成・置換・終了時削除を行う。
2. `proteus/tests/test_ir_serialization.scm`: `*sbi-tmp-dir*` / `sbi-tmp-path`・`sbi-test-cpu-seconds`・`sbi-test-gc-barrier!` を導入し、Group 5.2 を安定化する。
3. `proteus/tests/test_elf_static_linker.scm` & `proteus/Makefile`: `build/test_elf_static_linker` の `mkdir -p` をテスト本体および `test_scheme_shard_4` に追加する。
4. `lib/list.scm`: `map` / `for-each` を `case-lambda` 関数定義へ変更する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make -C proteus lint_sexpr verify_zero_gauche` が PASS する。
- [x] `nm build/proteus_stdlib.o` に `proteus_fn_map` と `proteus_fn_for_each` が存在する。
- [x] 一時ディレクトリ削除後のクリーン状態で `test_base_procedures`, `test_srfi_135`, `test_scheme_shard_3`, `test_scheme_shard_4`, `test_c_ddc_unit`, `test_ir_serialization` がすべて PASS する。
- [x] クリーン状態から `make -C proteus test` 全体が終了コード 0・失敗 0 件で完走する。
- [x] `make py_compile check_format static_analysis` がエラー 0 件で PASS する。

---

## 7. 検証結果 / Verification Results
- **静的検査・フォーマットゲート**:
  - `make -C proteus lint_sexpr verify_zero_gauche`: PASS（388 ファイル S 式括弧整合・Gauche 依存ゼロ確認）
  - `make py_compile check_format static_analysis`: 終了コード 0（`mypy --strict src` 618 ファイルエラー 0 件を含む全チェック PASS）
- **シンボル出力検証 (`nm build/proteus_stdlib.o`)**:
  - `proteus_fn_for_each` (`000000000001b870 W`) および `proteus_fn_map` (`000000000001aee0 W`) のエクスポートを確認。
- **クリーン状態個別ターゲット検証 (`rm -rf build/test_c_ddc build/test_elf_static_linker build/tmp_sbi_*`)**:
  - `test_base_procedures`: **87/87 PASS**
  - `test_srfi_135`: **130/130 PASS**
  - `test_scheme_shard_3`: **16/16 PASS** (`test_ir_serialization` CPU 計測 speedup `3.615x`, `test_c_ddc_determinism` PASS)
  - `test_scheme_shard_4`: **12/12 PASS** (`test_elf_static_linker` PASS)
  - `test_c_ddc_unit` & `test_ir_serialization` (`70/70 PASS`, CPU 計測 speedup `3.636x`)
- **クリーン状態 `make -C proteus test` 全並列スイート通し検証**:
  - 終了コード **0**（25m23s、Phase 1 + Phase 2 `-j4` 全スイート失敗 0 件）
  - 全 5 Scheme シャード（計 51 スイート）PASS: S1 `7/7`, S2 `11/11`, S3 `16/16` (`test_ir_serialization` `-j4` 下 CPU speedup `3.000x`・`test_c_ddc_determinism` PASS), S4 `12/12` (`test_elf_static_linker` PASS), S5 `5/5`
  - 3 段階モジュラーブートストラップ固定点検証 (`test_aot`): 14 モジュール・`proteus_stdlib.o` (`f0a531ea7fd3c59ebd3a665d3dfdcb913ca0d7238a72727c30bd73c5b5d6ff14`)・`stage2-modular == stage3-modular` ELF (SHA-256: `896aadca33f0bb5263081aa4fe309447e79f5e261ec8c431b14721f86e47fa17`) がビット完全一致
