---
ID: 1453
種別: Bug
優先度: High
ステータス: Closed
---

# [BUG/SEC] proteus-boot におけるグローバル box 連続 car 参照時の誤 CSE / スタックスロット取り違え修正 (ID: 1453)

## 1. 概要 / Summary
Issue #1367 の実装時に、[driver.scm](../../../../src/driver/driver.scm) の Direct Cogen `--emit-gpu` 処理（L3395–L3406 付近）において、`(car *cli-cogen-emit-gpu*)` を `cond` 条件および 6 引数呼出の第 5 引数（`(car *cli-cogen-grammar*)`・`(car *cli-cogen-input*)`・`(diagnostic-format-mode)` と混在）で 2 回評価すると、`bin/proteus-boot` が 2 回目のロード時に `emit-gpu` ではなく `grammar` の値を `%r8` へ渡すサイレント誤コンパイルが発生した。

### 再現手順 / Steps to Reproduce
1. `driver.scm` の該当箇所（または同構造の 25 行再現ケース）で `(let ((%t0 (car *emit-gpu*))) ...)` の内側に `(let ((%t0 (car *grammar*)) (%t1 (car *input*)) (%t2 (car *emit-gpu*)) (%t3 (diagnostic-format-mode))) ...)` が生成されるようにする。
2. 修正前の `bin/proteus-boot` でコンパイルすると、`%t2` が `grammar` 側スロット `[rsp - 200]` をロードして `%r8` へ渡す。

### 再現環境 / Environment
- OS / Env: Linux x86-64 (`bin/proteus-boot`)
- File: [driver.scm](../../../../src/driver/driver.scm)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [126_lir_control.scm](../../../../src/lir/126_lir_control.scm)（`lir-compile-let` 並列 `let` 環境分離＋`%let-gc-root` GC スタックマップ保持）
- [x] [120a_escape_analysis.scm](../../../../src/frontends/scheme/120a_escape_analysis.scm)（`tbaa-invalidate-expr-loads` / `tbaa-invalidate-expr-list-loads`）
- [x] [120b_stack_promotion.scm](../../../../src/frontends/scheme/120b_stack_promotion.scm)（`if`/`begin`/`let` における健全な TBAA 無効化およびシャドーイング防御）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（`tbaa-invalidate-expr-loads` 公開）
- [x] [test_regalloc_global_box_spill.scm](../../../../tests/compiler/test_regalloc_global_box_spill.scm)（新規 AOT 回帰テスト）
- [x] [test_alias_escape.scm](../../../../tests/passes/test_alias_escape.scm)（Group 10 追加）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)・[Makefile](../../../../Makefile)（`test_regalloc_global_box_spill` 登録）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
アセンブリおよび AST 二分探索により、**2 層の複合不具合**であることを確定した（スピルスロット誤彩色ではなかった）：

1. **`lir-compile-let`（[126_lir_control.scm](../../../../src/lir/126_lir_control.scm)）の並列 `let` スコープ破壊**:
   - 多変数 `(let ((v1 e1) (v2 e2) ...) body)` の評価ループが、先行束縛 `v1` を含んだ `new-env` を後続束縛 RHS `e2` のコンパイルへそのまま渡していたため、並列 `let` が実質 `let*` になっていた。
   - ANF 変換（`070_anf.scm`）が `%t0`, `%t1`, ... をネスト間で再利用する際、Pass 120b が binding 3（`%t2`）の `(car (%global-ref *cli-cogen-emit-gpu*))` を外側 `%t0` に置換した結果、`(%t2 %t0)` が binding 1 の `%t0`（`grammar`、`[rsp - 200]`）を参照してしまった。
2. **Pass 120b（[120b_stack_promotion.scm](../../../../src/frontends/scheme/120b_stack_promotion.scm)）の不健全な TBAA ロードキャッシュ無効化とシャドーイング漏れ**:
   - `let` 束縛 RHS 内のストア／関数呼出、`if` のテスト式内の副作用、`begin` 内の関数呼出／ネストストアで `avail-loads` が無効化されていなかった。
   - また、同一 `let` 内で先行束縛が `%t0` をシャドーイングした後も、外側 `%t0` のキャッシュエントリが後続束縛 RHS へ置換され得た。

### セキュリティ／正当性影響
- **CWE-843 / CWE-704（値／型の取り違え）**: セルフホストコンパイラ・ドライバの引数に別グローバル値がサイレントに渡る誤コンパイル。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: [driver.scm](../../../../src/driver/driver.scm) L3397 の `gpu-targets` `let` 束縛（可読性も高いため維持）。
* **恒久対策 (Permanent Fix)**:
  1. `lir-compile-let` で `eval-env`（RHS 評価用）と `body-env`（本体用）を分離し、先行束縛スロットは `'%let-gc-root` として GC スタックマップ追跡のみ維持しながらレキシカル可視化を遮断。
  2. `120a_escape_analysis.scm` に `tbaa-invalidate-expr-loads` を追加し、`120b_stack_promotion.scm` の `if` / `begin` / `let` で副作用・呼出・シャドーイング時に健全に無効化（`disjoint` TBAA クラスは引き続き保持）。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1453-global-box-car-cse-spill-slot`

1. [x] 25 行再現ケース（`driver_bug.scm`）で原因パス（`pass-120-alias-escape` + `lir-compile-let`）を特定。
2. [x] `126_lir_control.scm`、`120a_escape_analysis.scm`、`120b_stack_promotion.scm`、`module_header.scm` を修正。
3. [x] `test_regalloc_global_box_spill.scm` 新設・`test_alias_escape.scm` Group 10 追加・`mk/test_compiler.mk` / `Makefile` 登録。
4. [x] 3 段階 `./bootstrap.sh`、`make -j4 jit cng vm`、`make sync_public_claims`、全品質ゲートを検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `driver_bug.scm`（暫定 `gpu-targets` 束縛なし）で `proteus_gvar__starcli_cogen_emit_gpu_star` が `[rsp - 216]` → `%r8` へ正しくロードされることを確認
- [x] `make test_regalloc_global_box_spill`（**8/8 PASS**）および `test_alias_escape` Group 10（**8/8 PASS**）が PASS
- [x] 3 段階 `./bootstrap.sh`（Stage 0a **0 violations**, Stage 0b **PASS**, Stage 0c **83/83**, 全 18 モジュール＋`proteus_kernel_stdlib`＋最終 ELF `stage2 == stage3` SHA-256 `c61c4776463388cd6b156f4787adcbdef25dca77c313cc9e3057803ceac2b1b1`, `16,324,976 B`）＋ `make -j4 jit cng vm` PASS
- [x] `make test_lir_frame_verifier`（**42/42**）・`make test_cogen_heterogeneous_gpu`（**45/45 + 5/5 E2E**）・`USE_GOSH=0 make test_cogen_fixpoint`（**15,596 ms**）・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **0 diff**）・`make test_verify_regression`（**73/73**）・`make verify_public_claims`・`bash .githooks/pre-commit` 全 PASS
- ※ 備考：無関係な既存ファイルにおける既知の失敗（`test_lvn` Group 4 `(fixnum? (+ a b))`、`test_alias_escape` Group 9 `c99_struct_sum`、`test_lir_verifier` Group 7 `L_lir_core? %shl`）は本修正の差分外・修正前から同一に発生することを確認済み。

---

## 7. 実装結果 / Verification Summary
- **`bin/proteus-boot` SHA-256**: `c61c4776463388cd6b156f4787adcbdef25dca77c313cc9e3057803ceac2b1b1` (`16,324,976 B`)
- **`driver_bug.scm` 修正確認**: `%r8` ロード元が `proteus_gvar__starcli_cogen_grammar_star`（誤）から `proteus_gvar__starcli_cogen_emit_gpu_star`（正）に是正されたことをアセンブリで確認。
- **`test_regalloc_global_box_spill`**: `8/8 PASS`（高レジスタ圧力 24 変数、並列 `let` シャドーイング、`let` RHS / `if` test / `begin` 無効化、GC ルート安全性）
- **`test_alias_escape` Group 10**: `8/8 PASS`（`tbaa-invalidate-expr-loads` disjoint 保持＆call/store 無効化、並列 `let` シャドーイング防御）
- **`check_scheme_no_diff`**: `0 diff lines` (`baseline=d3b6dd3`)
