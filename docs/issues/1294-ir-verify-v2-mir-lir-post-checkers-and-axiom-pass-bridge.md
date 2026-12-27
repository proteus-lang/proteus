---
ID: 1294
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] IR 検証 Phase V2: MIR/LIR 最適化パス O(V+E) 事後チェッカー（SSA・mem2reg・Regalloc・Stackmap）および実パス→Axiom 自動検証ブリッジ (ID: 1294)

## 1. 概要 / Summary
直近の `#1259`・`#1279`・`#1280`・`#1282` でも実バグ密度が最も高かった **MIR / LIR 最適化・Peephole・レジスタ割付層** に対し、[DSN-33-42](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§4・§5・§7）の O(V+E) 事後チェッカーと実パス→Axiom 自動検証ブリッジを接続する（IR 検証 **Phase V2**）。

- **MIR O(V+E) 事後チェッカー**: `132a_braun_ssa_core.scm` / `132b_c99_mem2reg.scm` / `132c_mir_ssa_opts.scm`（SCCP / GVN / LICM / ADCE）直後で、SSA 単一定義性・Strict Dominance・ブロック引数の型/本数一致・`mem2reg` 昇格対象の非エスケープ（アドレス非取得・別名安全）を検証する。
- **LIR O(V+E) 事後チェッカー**: Rideau & Leroy 方式の記号的レジスタ割付等価性チェッカー（`133c_lir_regalloc.scm` / `133_lir_peephole.scm` 後の ABI ＆ GC ライトバリア clobber 非干渉確認）および GC スタックマップ生存ポインタ包含チェッカー（`131_lir_safepoint.scm`）を [lir_verifier.scm](../../src/lir/lir_verifier.scm) へ接続する。
- **実最適化パス → Axiom 自動検証ブリッジ**: [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm) / [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm) / [143_backend_x86_peephole.scm](../../src/backends/x86_64/143_backend_x86_peephole.scm) / [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) の実書換え前後断片を自動抽出し、[peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)（4/8-bit 全数）・[security_check.scm](../../src/axiom/equiv/security_check.scm)（`AXIOM-SEC-001..003`）・[bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)（64-bit 有界等価性）へ流す自動ゲートを構築する。あわせて `--verify-each-pass-vm` を代表 C99 / Scheme / 4-way コーパスで実行し、`%poison`/`%ub` や値乖離を生んだサブパスを即時特定可能にする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§4, §5, §7）
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1293 (Phase V1: 既存 SAST/DAST/Axiom の CI 統合・ゼロ Gauche 化・--verify-ir CLI)](./1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md)
- 後続 Issue:
  - [Issue #1295 (Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1296 (Phase V4: Axiom Proof-Carrying 最適化＆IR 直接ミューテーション DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lir_verifier.scm](../../src/lir/lir_verifier.scm)
- [ ] [131_lir_safepoint.scm](../../src/lir/131_lir_safepoint.scm)
- [ ] [132a_braun_ssa_core.scm](../../src/lir/132a_braun_ssa_core.scm)
- [ ] [132b_c99_mem2reg.scm](../../src/lir/132b_c99_mem2reg.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)
- [ ] [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)
- [ ] [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)
- [ ] [143_backend_x86_peephole.scm](../../src/backends/x86_64/143_backend_x86_peephole.scm)
- [ ] [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)
- [ ] [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)
- [ ] [security_check.scm](../../src/axiom/equiv/security_check.scm)
- [ ] [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)
- [ ] [tests/lir/](../../tests/lir/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1294-ir-verify-v2-mir-lir-axiom-bridge`

> （`polish-issue` フェーズで詳細化予定）

1. `lir_verifier.scm` に MIR O(V+E) 事後チェッカー（SSA 単一定義・Strict Dominance・ブロック引数整合・`mem2reg` 非エスケープ）を実装し、正常系および故意の破壊注入負例テストを追加する。
2. LIR O(V+E) 事後チェッカー（記号的レジスタ割付等価性・GC スタックマップ生存ポインタ包含）を実装し、ABI / ライトバリア破壊の検出負例を整備する。
3. `133*` / `133d` / `143*` の実書換え前後断片を自動抽出して `peephole_exhaustive_verifier.scm`・`security_check.scm`・`bv_solver.scm` へ投入する検証ブリッジを構築する。
4. 代表 C99 / Scheme / 4-way コーパス関数に対する `--verify-each-pass-vm` 回帰ゲートを整備し、`%poison`/`%ub` や値乖離ゼロを確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] MIR（SSA / dominance / `mem2reg`）および LIR（regalloc / stackmap）事後チェッカーが正常系・故障注入負例ともに PASS すること
- [ ] 実パス→Axiom 自動検証ブリッジで `133*` / `133d` / `143*` 書換え断片の不健全反例が 0 件であること
- [ ] 代表 C99 / Scheme コーパスで `--verify-each-pass-vm` が PASS すること
- [ ] `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
