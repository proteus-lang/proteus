---
ID: 1389
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] `verify-mir-ssa` 厳格型検査（`MIR-TYPE-001..004`）＆ ミューテーション DAST 連動 (ID: 1389)

## 1. 概要 / Summary
現行の [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) を精査した結果、MIR SSA 型検証には以下の明確な検証ギャップが存在する：

1. `verify-mir-ssa`（1931行目付近）は `validate-lir-general`・`lir-verify-lowered-core-purity`・`lir-verify-no-x86-physical-regs`・`nanopass-ast-valid? 'L_mir_ssa` のみを実行しており、SSA 型整合チェックを一切呼び出していない。
2. `verify-ssa-dominance-and-phis`（`ppc-verify-fn-ssa`, 3140–3340行目付近）は Issue #1294 で部分的な `ppc-ssa-norm-ty`・`ppc-ssa-types-compatible?` を持つものの、
   - `ppc-ssa-types-compatible?`（2882行目付近）が `(or (not aty) (not pty)) #t` で無型・不明型を **Fail-Open で無条件受理** し、さらに `'gpr` ワイルドカードにより `i8`/`i32`/`i64`/`ptr`/`scheme-val` 間の混用を見逃している。
   - `ppc-ssa-norm-ty`（2829行目付近）が `i8/u8`、`i32/u32`、`i64/u64/ptr` を潰して同一扱いしており、`v128`/`f80`/`scheme-val`/`raw-bits`/`bool` を未サポート（`#f`）。
   - 命令の**オペコード別入力・出力型整合**（例：`%fadd` に `i64` 入力、`%vadd-*` に非 `v128` 入力、明示的 `%trunc`/`%zext`/`%sext`/`%sitofp`/`%bitcast-*` なしの異幅・異種直接代入）および**同一仮想レジスタの定義型と全参照箇所の `(%reg mty x)` 明示型一致**が未検証。
3. [test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm) には Group 6 に MIR SSA デルタ縮約があるが、`MIR-TYPE-001..004` 違反ミューテーション（無型レジスタ注入・型混乱・ブロック引数幅不一致・オペコード型不一致）に対する系統的 Fail-Closed 検証と、型保存ミューテーションの健全性確認が未接続である。

本 Issue では、[Issue #1388](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md) の機械型 SSOT 上に **Fail-Closed な厳格 MIR SSA 型検査規則 `MIR-TYPE-001..004`** を構築し、`verify-mir-ssa` および [pass_manager.scm](../../../../src/core/pass_manager.scm) の `pass-132*` 最適化パス境界と [test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm) で常時検証する。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue: [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1294 (IR-V2: MIR/LIR ポストチェッカー ＆ Axiom パスブリッジ)](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1312 (IR ミューテーション DAST MIR SSA 3 重オラクル化)](./1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md)
- 後続連携 Issue: [#1390](../../1390-mir-typed-scheme-val-gc-root-separation-and-stackmaps.md)（`MIR-TYPE-005` `scheme-val` GC 分離追加）

---

## 3. 検査規則と脅威モデル / Type Rules & Threat Model
| 規則 ID | 検査内容 | CWE / 脅威 | 違反時挙動 (Fail-Closed) |
| :--- | :--- | :--- | :--- |
| **`MIR-TYPE-001`** | Strict `L_mir_ssa` 命令・`%block` 仮引数内に無型仮想レジスタ `(%reg x)`・レガシー `(%freg x)`・無型記号仮引数の混入を禁止（`%inline-asm` 物理拘束除く） | CWE-20 / CWE-843 | エラーコード `mir-type-untyped-vreg` + `(fn block inst opnd)` を報告し即座に `#f` |
| **`MIR-TYPE-002`** | SSA 定義点（`%block` 仮引数または命令定義宛先）の正規型 `mty` と、支配下の全使用箇所に記された `(%reg mty_use x)` が完全一致すること | CWE-843 / CWE-704 | エラーコード `mir-type-def-use-mismatch` + `(fn block vreg def-ty use-ty)` を報告し `#f` |
| **`MIR-TYPE-003`** | 全ての制御フロー辺（`%jump` / `%jump-if` / `%jump-if-false` / `%switch` / `%br`）の実引数型（整数即値リテラルの許容範囲含む）が遷移先 `%block` 仮引数の `mty` と厳密一致すること（Fail-Open 撤廃） | CWE-843 / CWE-754 | エラーコード `mir-type-block-arg-mismatch` + `(fn from-blk to-blk idx arg-ty param-ty)` を報告し `#f` |
| **`MIR-TYPE-004`** | `define-lir-op`（[lir_semantics.scm](../../../../src/lir/lir_semantics.scm)）の期待レジスタクラス・幅（GPR 整数 / `f32` / `f64` / `f80` ptr / `v128` SIMD / 明示変換 `%trunc`/`%zext`/`%sext`/`%fpext`/`%fptrunc`/`%bitcast-*`）とオペランド・結果型の整合を検査 | CWE-681 / CWE-843 | エラーコード `mir-type-opcode-mismatch` + `(fn block inst expected got)` を報告し `#f` |

- **計算量境界 (CWE-400)**: 型環境 `type-tbl` はハッシュ表 (`make-symbol-hash-table`) を用いて $O(V + |insts|)$ で走査完了させ、リテラル定数プールや分岐数に対して非線形爆発しないこと。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)（`MIR-TYPE-001..004` 検査関数 `verify-mir-ssa-strict-types` の実装、`ppc-ssa-norm-ty` 16 型 SSOT 対応、`verify-mir-ssa` ＆ `verify-post-pass-invariants-impl` への統合、フラット `L_lir_core` `%block` 互換識別、構造化診断出力）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（`verify-mir-ssa-strict-types` エクスポート追加）
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm)（#1388 導入済み SSOT 型述語群 `lir-canonical-machine-type?` / `lir-mty-*` を共有利用）
- [x] [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) / [132c0_mir_egraph.scm](../../../../src/lir/132c0_mir_egraph.scm) / [132c1_mir_sccp.scm](../../../../src/lir/132c1_mir_sccp.scm) / [132c2_mir_gvn.scm](../../../../src/lir/132c2_mir_gvn.scm) / [132c3_mir_licm.scm](../../../../src/lir/132c3_mir_licm.scm) / [132c4_mir_loop_unswitch_bce.scm](../../../../src/lir/132c4_mir_loop_unswitch_bce.scm) / [132c5_mir_loop_unroll.scm](../../../../src/lir/132c5_mir_loop_unroll.scm) / [132c6_mir_adce.scm](../../../../src/lir/132c6_mir_adce.scm) / [132c7_mir_slp_vec.scm](../../../../src/lir/132c7_mir_slp_vec.scm) / [132c8_mir_inline.scm](../../../../src/lir/132c8_mir_inline.scm)（全 MIR 最適化パスが `MIR-TYPE-001..004` を厳守することを監査・テスト検証）
- [x] [pass_manager.scm](../../../../src/core/pass_manager.scm)（`'mir-ssa-strict-types` 解析プロパティ登録＆ `pass-132a*` 群に対する `:preserves` 型契約追加）
- [x] [test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm) / [test_post_pass_checkers.scm](../../../../tests/compiler/test_post_pass_checkers.scm)（Group 7 / Group 5 追加：型保存確認 ＋ `MIR-TYPE-001..004` 破壊的ミューテーション負例テスト ＋ `mir-delta-shrink` 縮約検証）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1389-verify-mir-ssa-strict-type-checker`

1. **Step 1 — `MIR-TYPE-001..004` 型検証エンジン実装 ([lir_verifier.scm](../../../../src/lir/lir_verifier.scm))**:
   - **厳密型比較関数** `mir-ssa-types-strict-match?`: 旧 `ppc-ssa-types-compatible?` のような Fail-Open（`#f` → `#t`）や粗い `gpr` 一括許容を排し、`mty` 単位（`i8`/`u8` の幅比較や整数リテラルの対象型範囲チェック含む）で厳密一致を検証。
   - **Pass 1 (`MIR-TYPE-001` & 定義収集)**: `%block` 仮引数および命令内全レジスタ位置を走査し、無型 `(%reg sym)` / `(%freg sym)` / 裸シンボルを拒否（物理抽象レジスタや `%inline-asm` 拘束は文脈別に適切に区別）。各 SSA 定義点（`%block` 仮引数・命令定義）の `mty` を `def-type-tbl` に $O(1)$ 登録。
   - **Pass 2 (`MIR-TYPE-002`, `MIR-TYPE-003`, `MIR-TYPE-004`)**:
     - `MIR-TYPE-002`: 各使用位置の `(%reg mty_use x)` が `def-type-tbl` の定義型と一致するか確認。
     - `MIR-TYPE-003`: `ppc-inst-jump-edge-args` を用いて全分岐先の `%block` 仮引数リスト長と実引数型を比較（無型時はエラー）。
     - `MIR-TYPE-004`: [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) の命令種別（整数 ALU・`f32`/`f64` 浮動小数・`f80` x87 ポインタ/FPU・`v128` SIMD・明示変換 `%trunc`/`%zext`/`%sext`/`%fpext`/`%fptrunc`/`%sitofp`/`%uitofp`/`%fptosi`/`%fptoui`/`%bitcast-*`）と定義・使用 `mty` クラスおよび `%load-typed`/`%store-typed` の明示 `<mty>` 一致を検証。
2. **Step 2 — `verify-mir-ssa` 統合 ＆ 構造化エラー出力**:
   - `verify-mir-ssa`（および Verifier Level 3+ モード／`verify-post-pass-invariants` の `pass-132*` フック）から `verify-mir-ssa-strict-types` を呼び出すよう接続。
   - 非 Strict 入力（`L_lir_core` 互換モード等）と Strict `L_mir_ssa` パス群の境界を明確に区分し、C99 MIR パイプライン全段で常時検査を実行可能にする。
3. **Step 3 — `132c0`〜`132c8` MIR 最適化パス群の自己監査**:
   - Strict `verify-mir-ssa` を有効化した状態で `test_opt_o2`・`test_opt_o4`・`test_braun_ssa_arbitrary_cfg`・`test_backend_4way_diff`・`test_emi_csmith_diff`・CPython/Lua TU を流し、発掘される最適化パスの型伝播漏れ（定数型・比較結果 `mty`・コピー伝播時のキャスト維持等）を全修正する。
4. **Step 4 — ミューテーション DAST 連動 ([test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm))**:
   - 既存 4 ミューテータおよび MIR グループに対し、「型保存ミューテーション前後で常に `verify-mir-ssa` が `#t` を返すこと」を不変条件アサーションに追加。
   - `MIR-TYPE-001`（無型 `(%reg x)` 注入）・`MIR-TYPE-002`（使用側 `(%reg f64 v)` 改竄）・`MIR-TYPE-003`（分岐先への異幅・異種引数渡し）・`MIR-TYPE-004`（`%fadd` への `(%reg i64 ...)` 注入／未キャスト `%trunc` 欠落）を意図的に注入する負例テストと、`mir-delta-shrink` 連動検証（最小 1〜数ブロックへ縮約しつつエラーコードが維持されること）を追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `verify-mir-ssa` が `MIR-TYPE-001..004` の全 4 種の違反を Fail-Closed で正確に分類・拒否すること（誤受理 0 件）
- [x] 全 `132c0`〜`132c8` MIR 最適化パスが全既存・新規テスト入力上で `verify-mir-ssa` を 100% 通過すること
- [x] `test_ir_mutation_dast_smoke`（195/195 ＋ 3 重オラクル）・`test_post_pass_checkers`（40/40）・`test_ir_verify_parallel`（全 22 IR/Axiom ゲート、`Self-SAST` 169/169・0 違反含む）が 100% PASS すること
- [x] 品質ゲート完走：
  - `bash .githooks/pre-commit`（`verify_zero_gauche`・`lint_sexpr` 750 ファイル・`test_lint_sexpr` 29/29・`verify_module_headers` 0 エラー・`test_verify_module_headers` 17/17・`test_r7rs_traceability` 202 `.sld` / 86 `.scm`・`verify_wasm_stubs_parity`・`verify_public_claims`・`verify_markdown_links` 143 ファイル 0 エラー・`verify_pages_site`・残留 `ulisp` 0 件）
  - `make -j4 test_post_pass_checkers test_ir_mutation_dast_smoke test_pass_manager test_pass_manager_cache_invalidation test_ir_verify_fast test_opt_o2 test_opt_o4 test_braun_ssa_arbitrary_cfg test_emi_csmith_diff test_backend_4way_diff`
  - `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff` `0 diff`）・`make test_verify_regression`（73/73）・`./bootstrap.sh`（Stage 0a/0b/0c + `stage2 == stage3` SHA-256 `03017cb1108179887a54b721ed84295e813afcd370e042293ba9bc148607f438`）・`make -j4 jit cng vm`

---

## 7. 実測検証サマリー / Verification Summary (2026-12-30)
- **3-Stage セルフホスティング不動点 (`./bootstrap.sh`)**: Stage 0a 0 違反、Stage 0b 6/4 証明消去、Stage 0c 83/83 PASS、全 14 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF (`stage2-modular == stage3-modular`) ビット完全一致（SHA-256: `03017cb1108179887a54b721ed84295e813afcd370e042293ba9bc148607f438`）。
- **Pre-Commit 統合静的ゲート (`bash .githooks/pre-commit`)**: 全 PASS（`lint_sexpr` 750 ファイル、`verify_module_headers` 0 エラー、`verify_markdown_links` 143 ファイル 0 エラー、`verify_public_claims --sync` 完了）。
- **コア回帰 ＆ MIR/DAST 検証スイート**:
  - `test_post_pass_checkers`: **40/40 PASS**（Group 5 `MIR-TYPE-001..004` + `verify-post-pass-invariants` Fail-Closed 含む）
  - `test_ir_mutation_dast_smoke`: **195/195 PASS**（Group 7 Strict Typed `S1`/`S2`/`v128` 4 ミューテータ＋`132c0..132c8`＋負例注入＋`mir-delta-shrink` 縮約検証＋3 重オラクル `vm=42 x86-64=42 c99=42`）
  - `test_pass_manager`: **214/214 PASS**、`test_pass_manager_cache_invalidation`: **85/85 PASS**、`test_ir_verify_fast`: **25/25 PASS**
  - `test_ir_verify_parallel`: **22/22 IR/Axiom ゲート PASS**（`Self-SAST` 169/169・`Boundary SAST` 36/36・`HIR Verify V3` 26/26・`IR Verify V2` 38/38）
  - `test_braun_ssa_arbitrary_cfg`: **74/74 PASS**、`test_opt_o2`: **41/41 + SRA E2E PASS**、`test_opt_o4`: **48/48 + E2E (`daxpy=1.86x add_i32=3.57x xor_u64=1.59x`) PASS**
  - `test_emi_csmith_diff`: **120/120 + 9 回帰 + 24 EMI + 60/60 EMI PASS**、`test_backend_4way_diff`: **27/27 5-Way + 5/5 負例オラクル PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **`0 diff`**）・`make test_verify_regression`（**73/73 PASS**）
