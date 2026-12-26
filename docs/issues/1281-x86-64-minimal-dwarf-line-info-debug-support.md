---
ID: 1281
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] x86-64 ELF 最小 DWARF デバッグ行番号情報（-g / .file / .loc / .debug_line）の生成対応 (ID: 1281)

## 1. 概要 / Summary
現状の `bin/proteus-cc` は `-g` オプションを受理するものの、ELF64 オブジェクト／実行ファイルに DWARF デバッグ情報を出力しない。このため、CPython や Gauche 等の大規模 C コードベースで実行時クラッシュが発生した際、毎回 `objdump` / `gdb` の逆アセンブルと静的シンボルオフセットの手動照合が必要になり、調査コストが非常に高い。

本 Issue では `-g` 指定時に最小限の DWARF 行番号情報（`.file` / `.loc` ディレクティブおよび `.debug_line` セクション）を出力し、`gdb` でのソース行対応・バックトレース調査を可能にする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1259 (CPython 3.12 Phase P3)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)
- [ ] [tests/c99/](../../tests/c99/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1281-x86-minimal-dwarf-line-info`

> （`polish-issue` フェーズで詳細化予定）

1. `c_driver.scm` の `-g` フラグをコード生成・アセンブリ出力・組み込みアセンブラへ伝播させる（非 `-g` 時は既存出力ビット同一を維持）。
2. `140d_x86_emit.scm` で既存 `%loc` IR から `.file` / `.loc` ディレクティブを出力し、外部 `as` 経路での `.debug_line` 生成を確認する。
3. 内蔵アセンブラ（`144a_x86_assembler.scm`）および `elf64_builder.scm` での `.debug_line` 出力・リロケーション対応を段階実装し、`gdb` での行番号ブレイクポイント・クラッシュ行特定テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `-g` でコンパイルした C プログラムの ELF に `.debug_line` が含まれ、`gdb` でソースファイル名・行番号が正しく解決されること
- [ ] 非 `-g` 時の出力バイト列に回帰・肥大化がないこと
- [ ] 既存 C99 回帰および必須品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `check_scheme_no_diff` / `./bootstrap.sh`）が PASS すること
