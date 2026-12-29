---
ID: 1388
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化 (ID: 1388)

## 1. 概要 / Summary
現在の Proteus 中間表現では、C99 フロントエンド（`L_c_ast` → `L_c_typed`）は型分離済みである一方、ミドルエンドの `L_mir_ssa` は [lir_lang.scm](../../src/lir/lir_lang.scm) 上で `L_lir_core` を無変更継承した空エイリアスとなっており、無型 `(%reg x)`・曖昧な `(%freg x)`・物理役割レジスタが混在している。さらに機械型語彙が以下の 4 箇所でドリフトしている：

- [lir_verifier.scm](../../src/lir/lir_verifier.scm)（`*canonical-lir-machine-types*`）に `v128`・`f80` が欠落
- [typed_lir.scm](../../src/axiom/typed_lir.scm)（`*tl-valid-reg-types*`）に `scheme-val`・`v128`・`f80` が欠落
- [132a_braun_ssa_core.scm](../../src/lir/132a_braun_ssa_core.scm) の表現型格子が Scheme 専用の 4 値（`bot` / `raw-i64` / `tagged-fixnum` / `top`）に閉塞
- [132c7_mir_slp_vec.scm](../../src/lir/132c7_mir_slp_vec.scm) が無型 `(%freg slp_v_...)` を発行し、[132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm) が毎回全ベクトル命令スキャン（`mark-v128-opnd!`）で `'v128` を再復元

本 Issue では、[lir_semantics.scm](../../src/lir/lir_semantics.scm) に単一の正規機械型テーブル（`i8..i64`, `u8..u64`, `f32`, `f64`, `f80`, `v128`, `ptr`, `raw-bits`, `scheme-val` ＋ビット幅・レジスタクラス・GC トレース属性）を SSOT として統合し、`L_mir_ssa` の仮想レジスタおよび `%block` 仮引数を `(%reg mty x)` 形式へ統一する（`L_lir_mach` 以降は意図的に Untyped を維持）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR ＆ 多重バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-12 パイプライン Pass ＆ Nanopass/Picopass DAG 設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [Issue #1300 (Phase O4: MIR ループ展開 ＆ SLP ベクトル化)](./closed/1000-1499/1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1386 (80-bit x87 `long double` `f80` 対応)](./closed/1000-1499/1386-c99-x86-64-x87-80bit-long-double-abi-for-libffi-and-ctypes.md)
- 後続依存 Issue: [#1389](./1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md), [#1390](./1390-mir-typed-scheme-val-gc-root-separation-and-stackmaps.md), [#1391](./1391-mir-to-mach-typed-frame-metadata-and-slot-rescan-elim.md), [#1392](./1392-typed-mir-direct-wasm32-locals-and-clean-portable-c.md), [#1393](./1393-typed-mir-axiom-contract-auto-synthesis-and-width-aware-bv.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lir_semantics.scm](../../src/lir/lir_semantics.scm)（正規機械型テーブル SSOT と型メタデータアクセサ新設）
- [ ] [lir_lang.scm](../../src/lir/lir_lang.scm)（`L_mir_ssa` の `(%reg mty x)` / 型付き `%block` 仮引数定義および無型 `(%reg x)` / `(%freg x)` 段階廃止）
- [ ] [lir_verifier.scm](../../src/lir/lir_verifier.scm)（`*canonical-lir-machine-types*` の SSOT 参照化・`v128`/`f80` 統合）
- [ ] [typed_lir.scm](../../src/axiom/typed_lir.scm)（`*tl-valid-reg-types*` の SSOT 参照化）
- [ ] [132a_braun_ssa_core.scm](../../src/lir/132a_braun_ssa_core.scm) / [132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm)（Braun SSA 型格子統合・`mark-v128-opnd!` 推論の撤廃）
- [ ] [132c7_mir_slp_vec.scm](../../src/lir/132c7_mir_slp_vec.scm) / [132c4_mir_loop_unswitch_bce.scm](../../src/lir/132c4_mir_loop_unswitch_bce.scm) / [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)（`(%reg v128 ...)`・型付き仮想レジスタ統一）
- [ ] [module_header.scm](../../src/core/module_header.scm) / [spec_lir.md](../spec_lir.md)

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細な設計・移行手順・CWE 制約を確定する -->
Target Branch: `feat/1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa`

1. （`polish-issue` で詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的なテストケース・数値基準を確定する -->
- [ ] 機械型語彙が `lir_semantics.scm` SSOT に一本化され、`lir_verifier.scm`・`typed_lir.scm`・`132a_braun_ssa_core.scm`・`132c7_mir_slp_vec.scm` 間のドリフトがゼロであること
- [ ] `L_mir_ssa` の SLP / Braun SSA 生成物が `(%reg mty x)`（`v128` 含む）で表現され、`check_scheme_no_diff`（`0 diff`）および Proteus 5 大品質ゲートを全通過すること
