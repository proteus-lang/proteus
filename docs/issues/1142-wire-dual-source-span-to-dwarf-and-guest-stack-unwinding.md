---
ID: 1142
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] ゲスト言語 Dual Source Span の ELF/DWARF (.debug_line / .debug_info) 実結線 ＆ ゲストスタックトレース復元 (ID: 1142)

## 1. 概要 / Summary
現在 [`src/workbench/cogen.scm`](../../src/workbench/cogen.scm#L112-L119) の `make-dual-source-span` と [`src/backends/common/elf64_builder.scm`](../../src/backends/common/elf64_builder.scm#L9-L254) の DWARF（`.debug_line` / `.debug_info` / `.debug_abbrev` / `.debug_str`）エミッタが個別に実装されているものの未結線となっている。[DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) §5 に従い、Dual Source Span を LIR 命令・ELF64 DWARF セクションおよび実行時例外／クラッシュ時のスタックアンワインドまで実結線し、GDB (`readelf --debug-dump=decodedline`) や実行時バックトレースが評価器 Scheme 側ではなく**ゲスト言語ソースのファイル名・行・列**を指すようにする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-22 §5 (ゲスト言語レベルのデバッグ透過性 Dual Source Span → DWARF/GDB)](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md#5-ゲスト言語レベルのデバッグ透過性dual-source-span-to-dwarfgdb)
  - [DSN-33-25 §2 (Dual Source Span の診断・出力統合)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#23-dual-source-span-の診断s-式出力統合)
  - [REQ-01 (REQ-FR-05)](../requirements/REQ-01-system_requirements.md)
  - [Issue #1134](1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)
- [ ] [diagnostic.scm](../../src/core/diagnostic.scm)
- [ ] `src/backends/x86_64/` (`-g` / DWARF 行テーブル連携)
- [ ] `src/runtime/`（スタックトレース復元）
- [ ] `tests/workbench/` (`test_workbench_dwarf.scm` 等)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1142-wire-dual-source-span-to-dwarf-and-guest-stack-unwinding`

1. （`polish-issue` にて `DualSourceSpan` → LIR `.loc` → ELF `.debug_line` / 実行時バックトレースマッピングテーブル設計および検証コマンドを確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Cogen 生成バイナリの `-g` ビルド時に `readelf --debug-dump=decodedline` がゲスト DSL ファイル名・行番号を正確に出力すること。
- [ ] ゲストプログラム実行時エラー／未捕捉例外時にゲスト言語のファイル名・行番号ベースでスタックトレースが復元されること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）を PASS すること。
