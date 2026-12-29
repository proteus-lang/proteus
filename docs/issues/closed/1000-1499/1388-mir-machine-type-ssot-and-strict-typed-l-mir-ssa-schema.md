---
ID: 1388
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] 機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化 (ID: 1388)

## 1. 概要 / Summary
現在の Proteus 中間表現では、C99 フロントエンド（`L_c_ast` → `L_c_typed`）は型分離済みである一方、ミドルエンドの `L_mir_ssa` は [lir_lang.scm](../../../../src/lir/lir_lang.scm) 上で `L_lir_core` を無変更継承した空エイリアスとなっており、無型 `(%reg x)`・曖昧な `(%freg x)`・物理役割レジスタが混在していた。さらに機械型語彙は以下の 4 箇所＋最適化生成箇所でドリフトしていた：

1. [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)（`*canonical-lir-machine-types*`）: `bool`・`f80`・`v128` が欠落。また 3 要素 `(%reg bogus x)` や `%block` 仮引数 `(%reg mty x)` 検証に穴があった。
2. [typed_lir.scm](../../../../src/axiom/typed_lir.scm)（`*tl-valid-reg-types*`）: `bool`・`f80`・`v128`・`scheme-val` が欠落し、`%tl-mty-bytes` が独自分岐を持っていた。
3. [132a_braun_ssa_core.scm](../../../../src/lir/132a_braun_ssa_core.scm)（`braun-rep-*` / `braun-rep-lub`）: 表現型格子が Scheme 専用の 4 値（`bot` / `raw-i64` / `tagged-fixnum` / `top`）のみに閉塞していた。
4. [spec_lir.md](../../../spec_lir.md): `<mty>` 定義が `raw-bits` / `scheme-val` / `f80` / `v128` と乖離。
5. 無型レジスタ発行・再推論の分散:
   - [132c7_mir_slp_vec.scm](../../../../src/lir/132c7_mir_slp_vec.scm) が `(%freg slp_v_...)` を発行し、[132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm) の `mark-v128-opnd!` が全ベクトル命令を再走査して `'v128` を復元していた。
   - [132c0_mir_egraph.scm](../../../../src/lir/132c0_mir_egraph.scm)・[132c3_mir_licm.scm](../../../../src/lir/132c3_mir_licm.scm)・[132c5_mir_loop_unroll.scm](../../../../src/lir/132c5_mir_loop_unroll.scm)・[132c8_mir_inline.scm](../../../../src/lir/132c8_mir_inline.scm) が無型 `(%reg x)` を生成・型落ちさせていた。

本 Issue では、[lir_semantics.scm](../../../../src/lir/lir_semantics.scm) に単一の正規 16 型 SSOT テーブル（`*lir-machine-type-registry*`）を構築して全検証・Axiom・Braun SSA を一本化し、`L_mir_ssa_strict`（型付き `(%reg mty x)`＋型付き `%block` 仮引数）と MIR 最適化パス群の型保持・SLP `(%reg v128 ...)` 生成・`mark-v128-opnd!` 撤廃を実装・検証完了した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR ＆ 多重バックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-12 パイプライン Pass ＆ Nanopass/Picopass DAG 設計書](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [Issue #1300 (Phase O4: MIR ループ展開 ＆ SLP ベクトル化)](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1386 (80-bit x87 `long double` `f80` 対応)](./1386-c99-x86-64-x87-80bit-long-double-abi-for-libffi-and-ctypes.md)
- 後続依存 Issue: [#1389](../../1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md), [#1390](../../1390-mir-typed-scheme-val-gc-root-separation-and-stackmaps.md), [#1391](../../1391-mir-to-mach-typed-frame-metadata-and-slot-rescan-elim.md), [#1392](../../1392-typed-mir-direct-wasm32-locals-and-clean-portable-c.md), [#1393](../../1393-typed-mir-axiom-contract-auto-synthesis-and-width-aware-bv.md)

---

## 3. 脅威モデルと設計制約 / Security & Self-Hosting Invariants
| リスク / 観点 | CWE / 制約 | 防御設計 |
| :--- | :--- | :--- |
| **型語彙の非同期ドリフトによる検証漏れ** | CWE-843 / CWE-704 | `lir_semantics.scm` の `*lir-machine-type-registry*` を唯一の SSOT とし、`lir_verifier.scm`・`typed_lir.scm`・`132a` が全て同テーブルを直接参照。未知の `mty` は全 API で `#f`（Fail-Closed）、`lir-valid-register?` で 3 要素 `(%reg bogus x)` を拒否。 |
| **`%inline-asm` 物理レジスタ拘束の誤拒否** | 機能互換性 | [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) 等の `(%reg %ret)` は物理拘束ラッパとして `L_lir_core`/`L_lir_mach` で保持し、`L_mir_ssa_strict` と分離。 |
| **Scheme コード生成ゼロ差分不変条件** | Issue 共通必須要件 | `make check_scheme_no_diff`（`0 diff`）厳守。 |
| **Proteus セルフホスト制約** | Stage 2 == Stage 3 | `set!` ローカル変数禁止、2 引数 `+`/`*` のみ、高階 `car`/`cdr` 禁止、`make lint_sexpr` / `verify_zero_gauche` 100% 準拠。 |

---

## 4. 実装結果と変更ファイル / Scope and Applied Changes
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm): `*lir-machine-type-registry*`（全 16 型：`bool`, `i8..i64`, `u8..u64`, `f32`, `f64`, `f80`, `v128`, `ptr`, `raw-bits`, `scheme-val`）・`*canonical-lir-machine-types*`・メタデータアクセサ群（`lir-mty-bit-width`/`byte-size`/`align`/`reg-class`/`signed?`/`float?`/`gc-traced?`/`gpr?`/`fpr?`/`v128?`/`f80?`/`xmm-class?`/`braun-vreg-kind`）を新設
- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm): `L_mir_ssa_strict`（`(%reg x)`・`(%freg x)`・裸記号 `BlockParam` 禁止）を `L_mir_ssa` 拡張として新設し段階移行を明文化
- [x] [lir_verifier.scm](../../../../src/lir/lir_verifier.scm): `*canonical-lir-machine-types*` 重複定義を撤廃し `lir-canonical-machine-type?` / `lir-mty-byte-size` へ一本化。`lir-float-register?`（`v128` 対応）、`lir-valid-register?`（不正 3 要素 `(%reg bogus x)` 拒否）、`lir-valid-block-param?`（`(%reg mty x)` ブロック仮引数受理）、`validate-mir-ssa-strict` を実装
- [x] [typed_lir.scm](../../../../src/axiom/typed_lir.scm): `*tl-valid-reg-types*` を `*canonical-lir-machine-types*` に、`%tl-mty-bytes` を `lir-mty-byte-size` に統合
- [x] [132a_braun_ssa_core.scm](../../../../src/lir/132a_braun_ssa_core.scm) / [132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm): Braun SSA 型格子へ正規 `mty`（`braun-rep-mty?`/`braun-rep->mty`・`braun-get-raw-params` 等）を統合し、`%mir-vreg-kind-and-sym` を `lir-mty-braun-vreg-kind` 駆動へ変更して `mark-v128-opnd!` 全命令再スキャンを撤廃
- [x] [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) / [132c0_mir_egraph.scm](../../../../src/lir/132c0_mir_egraph.scm) / [132c3_mir_licm.scm](../../../../src/lir/132c3_mir_licm.scm) / [132c5_mir_loop_unroll.scm](../../../../src/lir/132c5_mir_loop_unroll.scm) / [132c7_mir_slp_vec.scm](../../../../src/lir/132c7_mir_slp_vec.scm) / [132c8_mir_inline.scm](../../../../src/lir/132c8_mir_inline.scm): `%mir-vreg-mty` / `%mir-make-vreg` / `%mir-vreg-with-sym` / `%mir-vreg-as-opnd` を導入し、SLP ベクトル仮想レジスタ `(%reg v128 ...)` 生成、e-graph / LICM / loop unroll（`i64`/`bool`） / inliner の型付き `(%reg mty x)` 保存を徹底
- [x] [helpers.scm](../../../../src/core/helpers.scm) / [module_header.scm](../../../../src/core/module_header.scm) / [spec_lir.md](../../../spec_lir.md): シンボルテーブル・S 式モジュールエクスポート・BNF `<mty>` 16 型同期
- [x] 単体・統合テスト追加：[test_lir_semantics.scm](../../../../tests/lir/test_lir_semantics.scm)（Group 8）、[test_typed_lir.scm](../../../../tests/lir/test_typed_lir.scm)（Group 1）、[test_lir_dialect_separation.scm](../../../../tests/lir/test_lir_dialect_separation.scm)（Group 8）、[test_axiom_typed_lir.scm](../../../../tests/axiom/test_axiom_typed_lir.scm)（4.8）、[test_opt_o2_egraph_sra_1cfa.scm](../../../../tests/lir/test_opt_o2_egraph_sra_1cfa.scm)（Group 7）、[test_opt_o4_unroll_slp.scm](../../../../tests/lir/test_opt_o4_unroll_slp.scm)（2.1e）

---

## 5. 実装方針 / Implementation Plan (Completed)
Target Branch: `feat/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa`

1. Step 1 (`lir_semantics.scm` 機械型語彙 SSOT テーブル構築): 完了
2. Step 2 (`lir_verifier.scm`・`typed_lir.scm`・`spec_lir.md` の SSOT 統合): 完了
3. Step 3 (`L_mir_ssa_strict` スキーマ定義と型付き `(%reg mty x)` アクセサ・ブロック仮引数検証整備): 完了
4. Step 4 (Braun SSA・MIR 最適化・SLP ベクトル化の型付き `(%reg mty x)` 一本化および `mark-v128-opnd!` 撤廃): 完了
5. Step 5 (単体テスト拡充 ＆ Proteus 5 大品質ゲート検証): 完了

---

## 6. 完了条件・検証実績 / Verification Results (DoD)
- [x] `lir_semantics.scm` が唯一の `*lir-machine-type-registry*` SSOT（16 型）を提供し、`lir_verifier.scm`・`typed_lir.scm`・`132a_braun_ssa_core.scm` 間の型一覧ドリフトが 0
- [x] `132c7_mir_slp_vec.scm` が `(%reg v128 ...)` を生成し、`132_lir_braun_ssa.scm` が `mark-v128-opnd!` 再走査なしで `'v128` 割当を実行
- [x] `132c0`/`132c3`/`132c5`/`132c8` で生成・複製される SSA 仮想レジスタの `mty` 保存（`test_opt_o2`・`test_opt_o4`・`test_lir_dialect_separation` Group 8 全通過）
- [x] 検証結果（全コマンド最終編集後に実行）：
  - `bash .githooks/pre-commit`: **PASS**（Zero Gauche、`lint_sexpr` 29/29＋750 file(s)、`verify_module_headers` 17/17・0 errors、`test_r7rs_traceability` 100%、Wasm stubs parity、`verify_public_claims`、`verify_markdown_links` 144 files 0 errors、`verify_pages_site`、残留 `ulisp` 0）
  - `./bootstrap.sh` + `make -j4 jit cng vm`: **PASS**（Stage 0a Self-SAST 0 violations・Stage 0b/0c 83/83 PASS、`stage2-modular == stage3-modular` SHA-256 `4e73dc96837d55e1864d098324d11480912fe5a51b4546564353e14b11c1c5de`）
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff` **`0 diff`** across 2 Scheme suites + 39 pass batch + Tier 2/3 並列全 PASS）
  - `make test_verify_regression`: **PASS**（`73 passed, 0 failed`）
  - `make -j4 test_lir_semantics test_axiom_typed_lir test_lir_dialect_separation test_braun_ssa_arbitrary_cfg test_opt_o2 test_opt_o4`: **PASS**（`test_lir_semantics` **166/166**, `test_axiom_typed_lir` **96/96**, `test_lir_dialect_separation` **ALL PASS**, `test_braun_ssa_arbitrary_cfg` **74/74**, `test_opt_o2` **41/41 + SRA E2E**, `test_opt_o4` **48/48 + O4 E2E & Bench (`1.98x`/`3.98x`/`1.66x`)**）
  - `test_backend_opcode_conformance`（158 opcodes 5 バックエンド＋3/3 negative）・`test_backend_4way_diff`（27/27＋5/5 negative）・`test_c99_int_lowering`（72/72）・`test_c99_floating_point`（134/134＋19/19）・`test_ir_mutation_dast_smoke`（179/179）・`test_post_pass_checkers`（32/32）: **PASS**（※注：`test_typed_lir` は本件関連 Group 1〜6 が全 PASS、既存の Group 7 は `lower-lir-instruction` 期待値が旧 `%raw-asm` 文字列のままという無関係な既知ドリフトを保持）
