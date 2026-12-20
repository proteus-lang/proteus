---
ID: 1142
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] ゲスト言語 Dual Source Span の ELF/DWARF (.debug_line / .debug_info) 実結線 ＆ ゲストスタックトレース復元 (ID: 1142)

## 1. 概要 / Summary
ゲスト言語ソース位置（`guest`）と評価器ソース位置（`interpreter`）の二重対応を表す `DualSourceSpan` 基盤（[`src/core/helpers.scm`](../../../../src/core/helpers.scm)・[`src/workbench/cogen.scm`](../../../../src/workbench/cogen.scm#L112-L119)）と、DWARF 3 セクション（`.debug_line` / `.debug_info` / `.debug_abbrev` / `.debug_str`）ビルダー（[`src/backends/common/elf64_builder.scm`](../../../../src/backends/common/elf64_builder.scm)）を一気通貫で実結線した。

- Cogen（`-g` 時）でトークン単位のゲスト行・列および評価器位置を `(%dual-source-span ...)` として保持し、分岐・除算単位のトップレベルヘルパ関数経由で既存の中間最適化パス（`026..120`）を変更せずに LIR `%loc` へ伝播させた。
- 内蔵アセンブラ（[`144a_x86_assembler.scm`](../../../../src/backends/x86_64/144a_x86_assembler.scm)）の ET_REL 経路で `.file` / `.loc` / `.proteus_dual` を `.proteus_debug_meta`（`"PDBG"` v1）として保持し、静的リンカ（`link-elf64-relocatable-objects`）で `.text` GC 再配置後に DWARF 3（`DW_LNS_set_column` 含む）および読み取り専用 `.rodata` の PC→DualSpan アンワインドテーブル（`"PGUT"` v1）を出力する。
- Zero-libc ランタイムの `proteus_unhandled_exception`（`-g` 時は強い `.globl` シンボルで stdlib 弱シンボルを上書き）に境界付きスタックアンワインド `proteus_print_guest_stack_trace` を追加し、未捕捉例外時にゲストファイル名・行・列・関数名・`[via <interp>]` を `stderr` へ復元出力する。
- 非 `-g` ビルドでは DWARF・アンワインドテーブルを一切出力せず、`make check_scheme_no_diff` で **0 diff** を維持する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-22 §5 (ゲスト言語レベルのデバッグ透過性 Dual Source Span → DWARF/GDB)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md#5-ゲスト言語レベルのデバッグ透過性dual-source-span-to-dwarfgdb)
  - [DSN-33-25 §2 (Dual Source Span の診断・出力統合)](../../../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#23-dual-source-span-の診断s-式出力統合)
  - [REQ-01 (REQ-FR-05)](../../../requirements/REQ-01-system_requirements.md)
  - [Issue #1134 (Zero-Gauche Direct Cogen & Workbench Library)](1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
  - [Issue #1135 (30分検証済み DSL チュートリアル ＆ 統一 CLI エントリ)](1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)
  - [Issue #1137 (Axiom AI 修復プロトコル ＆ Cogen 差分オラクル統一)](1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [cogen.scm](../../../../src/workbench/cogen.scm)
- [x] [helpers.scm](../../../../src/core/helpers.scm)
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [diagnostic.scm](../../../../src/core/diagnostic.scm)
- [x] [020_macro_expander.scm](../../../../src/frontends/scheme/020_macro_expander.scm)
- [x] [025_top_level.scm](../../../../src/frontends/scheme/025_top_level.scm)
- [x] [130_lir.scm](../../../../src/lir/130_lir.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)
- [x] [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)
- [x] [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
- [x] [142_backend_x86_freestanding.scm](../../../../src/backends/x86_64/142_backend_x86_freestanding.scm)
- [x] [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)
- [x] [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)
- [x] [test_workbench_dwarf.scm](../../../../tests/workbench/test_workbench_dwarf.scm)
- [x] [test_guest_dwarf_unwind_e2e.sh](../../../../tests/workbench/test_guest_dwarf_unwind_e2e.sh) (新規)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1142-wire-dual-source-span-to-dwarf-and-guest-stack-unwinding`

### 4.1 セキュリティ脅威モデル (Threat Model)

| 脅威 / CWE | 攻撃面・発生箇所 | 緩和策 |
| :--- | :--- | :--- |
| **CWE-22** (Path Traversal) | DWARF `.debug_line` / `.debug_str` や `.rodata` アンワインドテーブルへの悪意あるファイル名混入 | `make-dual-source-span`・`register-debug-dual-span!`・ELF/PGUT 出力前の全経路で `sanitize-source-path` を適用し、引用符・制御文字を除去。 |
| **CWE-400** (Uncontrolled Resource Consumption) | 巨大な行テーブル・座標値・循環スタック走査 | 行 `[1, 10000000]`・列 `[0, 10000]` クリップ、Dual Span / PGUT 上限 `65536` 件、実行時アンワインド上限 `64` フレーム。 |
| **CWE-125 / CWE-787** (Out-of-Bounds Read/Write) | 実行時スタック走査および PGUT 文字列オフセット参照 | `table_size` / `magic("PGUT")` / `16 + entry_count * 48 <= table_size` / `str_off < table_size` 検証、`min(proteus_stack_base, sp + 65536)` 境界検査、`call` 命令バイト参照前の `cand >= first_pc_start + 5` 検査、テーブルの `.rodata`（読取専用）配置。 |
| **CWE-190** (Integer Overflow) | `build-debug-line-section` の `pc-delta` / LEB128 計算 | 非負単調 `off >= cur-pc` および `text-len >= cur-pc` を検証してから出力。 |

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `proteus cogen -g` で生成した実バイナリ（stdlib リンク済み ELF64）に対し、`readelf --debug-dump=decodedline` および `readelf --debug-dump=info` がゲスト DSL ファイル名・行番号（評価器 Scheme や `stdin.scm` ではない）を正確に出力すること。
- [x] ゲストプログラム実行時の未捕捉例外／エラー時に、`.rodata` の PC→DualSpan テーブルと境界付きスタックアンワインドを用いて、ゲスト言語のファイル名・行・列ベースでスタックトレース（`Guest stack trace (most recent call first):`）および `[via <interp>]` が復元されること。
- [x] `diagnostic.scm` の `--diag-format=human` および `--diag-format=sexpr` 出力で Dual Source Span（`guest` + `interpreter`）が欠落なく出力されること。
- [x] セキュリティ脅威モデル（CWE-22 / CWE-400 / CWE-125・787 / CWE-190）が実装・テストされていること。
- [x] 非 `-g` ビルドで DWARF・アンワインドテーブルが出力されず、`make check_scheme_no_diff` が **0 diff** であること。
- [x] `make test_workbench_dwarf` および新規 `make test_guest_dwarf_unwind_e2e` が PASS すること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make test_fast`, `bash .githooks/pre-commit` が全て PASS すること。

---

## 6. 実装・検証結果サマリー / Verification Summary
- **単体テスト (`make test_workbench_dwarf`)**: PASS（全 7 グループ: `DW_LNS_set_column` エンコード、`PGUT` ソート・CWE-22/CWE-400 サニタイズ／クリップ、S-expr `guest-*`/`interp-*` Dual Source Span 出力、`readelf --debug-dump=decodedline` 検証）。
- **E2E テスト (`make test_guest_dwarf_unwind_e2e`)**: **3/3 PASS**
  - Case 1（複数行 `mini_rules` `-g`）: `ALLOW=0` / `DROP=1` / `ALERT=2` 一致、`readelf --debug-dump=decodedline` / `info` 警告 0 件、ゲスト行 6 distinct lines、`DW_AT_name` にゲストファイル名出力、`stdin.scm` 非混入。
  - Case 2（実行時ゼロ除算 `-g`）: `exit=1`（SIGSEGV なし）、`stderr` に以下を出力:
    ```text
    *** ERROR: unhandled exception: (error-object "bignum-div-rem: division by zero")
    Guest stack trace (most recent call first):
      #0 build/test_guest_dwarf_e2e_1294073/test_divzero_rule.rules:2:11 in proteus_fn_eval_rule_l2_c11_1 [via examples/dsl/mini_rules/rules_interp.scm:25:1]
      #1 build/test_guest_dwarf_e2e_1294073/test_divzero_rule.rules:1:17 in %main [via examples/dsl/mini_rules/rules_interp.scm:25:1]
    ```
  - Case 3（非 `-g`）: `.debug_line` セクション非出力を確認。
- **非退行・静的ゲート**:
  - `make check_scheme_no_diff`: **0 diff lines**（baseline `f8a3400`）
  - `make verify_zero_gauche`: PASS
  - `make lint_sexpr`: PASS（534 files all balanced）
  - `make test_lint_sexpr`: PASS（27 tests）
  - `make test_r7rs_traceability`: 100% PASS（168 `.sld` + 67 `.scm`）
- **3段階セルフホスティング不動点 (`./bootstrap.sh`)**: **BIT-EXACT MATCH** (`stage2-modular == stage3-modular`)
  - SHA-256: `5b7460d28db8434acdac7c11ffdbab329efeabc1932a30b43d2227b6acc21ca0`
- **ランタイム・高速回帰**: `make -j4 jit cng vm` PASS、`make test_fast` PASS、`bash .githooks/pre-commit` PASS。
