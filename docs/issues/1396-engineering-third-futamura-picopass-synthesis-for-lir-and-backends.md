---
ID: 1396
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 工学的第3二村射影（Picopass / 融合コンビネータ）の中下位 LIR・x86-64/AArch64 最適化パス全面展開 ＆ CFG/ウィンドウ走査器自動合成 (ID: 1396)

## 1. 概要 / Summary
[DSN-33-21](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) §2.3 および [DSN-33-12](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) §3 では、古典的な第3二村射影 $\mathrm{mix}(\mathrm{mix}, \mathrm{mix})$ の工学的具現化として「局所書き換え規則（Picopass）・属性計算規則（Femtopass）・検証規則（Atto）を宣言的に記述し、融合コンビネータから走査器・変換パスを自動合成する」設計を規定している。

これまでに Scheme フロントエンド（`026..030`, `050`, `100`, `121`, `122` 等）と x86-64 ピープホールの一部（[Issue #1297](./closed/1000-1499/1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)・[Issue #1301](./closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)）では Picopass 化が進んだが、中・下位パイプラインの主要パス（`128_lir_branch_fusion`, `132c_mir_ssa_opts` 群, `133a_lir_window_dse`, `133d_lir_c99_opt` 群, `143c_x86_peephole_reg_mem`, `153_backend_aarch64_peephole` 等）には依然として手書きの命令列走査ループが多数残存している。

本 Issue では、LIR 命令列・CFG 基本ブロック・スライディングウィンドウに特化した宣言的合成コンビネータ（`define-lir-picopass` / `fuse-cfg-rules` / `fuse-window-rules` 拡張）を [nanopass_meta.scm](../../src/core/nanopass_meta.scm) と [015_dsl_expander.scm](../../src/frontends/scheme/015_dsl_expander.scm) に整備し、残存する中・下位最適化パスを「工学的第3射影（規則合成による自動走査パス生成）」へ計画的に移行する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [Issue #1297 (Phase O1: 6 大モノリス Pass 分割)](./closed/1000-1499/1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1301 (Phase O5: 宣言的 Picopass Peephole ＆ Axiom 網羅検証)](./closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)
- 連携 Issue:
  - [Issue #1346 (Axiom PCO / Peephole 網羅 LRAT 検証接続)](./closed/1000-1499/1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)
  - [Issue #1398 (第3二村射影メタ生成エンジン ＆ ハイブリッド境界固定)](./1398-true-third-futamura-projection-cogen-meta-generator-and-hybrid-boundary.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [nanopass_meta.scm](../../src/core/nanopass_meta.scm) / [nanopass_meta_extra.scm](../../src/core/nanopass_meta_extra.scm) / [nanopass.scm](../../src/core/nanopass.scm)
- [ ] [015_dsl_expander.scm](../../src/frontends/scheme/015_dsl_expander.scm)
- [ ] [128_lir_branch_fusion.scm](../../src/lir/128_lir_branch_fusion.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm)
- [ ] [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)
- [ ] [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)
- [ ] [153_backend_aarch64_peephole.scm](../../src/backends/aarch64/153_backend_aarch64_peephole.scm)
- [ ] `tests/passes/test_lir_picopass_synthesis.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1396-engineering-third-futamura-lir-picopass-synthesis`

> （`polish-issue` フェーズで詳細化予定）

1. [nanopass_meta.scm](../../src/core/nanopass_meta.scm) および [015_dsl_expander.scm](../../src/frontends/scheme/015_dsl_expander.scm) に、命令列ウィンドウ・基本ブロック CFG 走査・フラグ／生存ガード付き書き換えを単一走査ループへ融合展開する `define-lir-picopass` / `fuse-cfg-rules` を追加する（生成コードはセルフホスト Scheme 制約・ゼロローカル `set!`・有界 Fuel を遵守）。
2. 中・下位の主要手書き変換規則群（`128` 分岐融合、`132c` 代数簡約、`133d` 局所アドレス畳み込み、`143c` レジスタ／メモリ正規化、`153` AArch64 ピープホール）を宣言的規則定義へ段階移行し、規則単位で Axiom `verify-lir-equiv` に直接投入可能にする。
3. 複数規則を単一走査へ融合したことによるコンパイル時間・生成コードの等価性（Scheme `check_scheme_no_diff = 0 diff`、C99 4-way 差分一致）を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `define-lir-picopass` / `fuse-cfg-rules` により複数の中・下位 LIR/アセンブリ書き換え規則から単一走査パスがコンパイル時に自動合成されること
- [ ] 対象中下位パス（`128`/`132c`/`133d`/`143c`/`153`）の宣言的規則移行後も Scheme コード生成が `check_scheme_no_diff = 0 diff`、C99 4-way / Lua / CPython 回帰テストが 100% PASS すること
- [ ] 合成された全規則が規則メタデータとして列挙可能であり、Axiom 等価性検証パイプラインへ接続できること
- [ ] コンパイル時間・Peak RSS の悪化がなく、Proteus 5 大品質ゲートを全通過すること
