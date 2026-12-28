---
ID: 1300
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 最適化基盤 Phase O4: MIR SSA 汎用ループ展開（予算制御）＆ 基本ブロック内 SLP 自動ベクトル化（SSE2/NEON） (ID: 1300)

## 1. 概要 / Summary
数値計算・配列処理・コーデック等のホットループ性能を引き上げるため、MIR SSA 層へ **汎用ループ展開** と **基本ブロック内 SLP（Superword-Level Parallelism）自動ベクトル化** を導入する（**最適化基盤 Phase O4**）。

- **MIR 汎用ループ展開（`src/lir/132c5_mir_loop_unroll.scm`）**: 既存 [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm) の自然ループ解析を再利用し、定数トリップカウント・小ボディの自然ループ（Scheme / C99 共通）を展開する。コード膨張および命令数に厳格な予算上限（CWE-400 防御）を設ける。
- **基本ブロック内 SLP 自動ベクトル化（`src/lir/132c7_mir_slp_vec.scm`）**: 展開後および直線基本ブロック内の同種独立スカラー演算（2×`f64` / 4×`i32` / 2×`i64`）を検出し、厳格な整列・非エイリアス保証のもとで型付き LIR ベクトル命令（例: `%vadd-f64x2`, `%vmul-f64x2`, `%vload-128`, `%vstore-128`）へパックする。
- **バックエンド降格 ＆ コンフォーマンス同期**: まず既存の SSE2（128-bit XMM ABI）を活用して `src/backends/x86_64/` でネイティブ化し、Portable C / `<lir-vm>` / Scheme / Wasm32 はクリーンなスカラー展開（将来 AArch64 NEON 拡張可）とする。[lir_semantics.scm](../../src/lir/lir_semantics.scm) と [verify_backend_opcode_conformance.py](../../scripts/verify_backend_opcode_conformance.py) の双方向ラチェットを同期更新する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] `src/lir/132c5_mir_loop_unroll.scm`（新規）
- [ ] `src/lir/132c7_mir_slp_vec.scm`（新規）
- [ ] [lir_semantics.scm](../../src/lir/lir_semantics.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] [verify_backend_opcode_conformance.py](../../scripts/verify_backend_opcode_conformance.py)
- [ ] [tests/lir/](../../tests/lir/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1300-opt-o4-loop-unroll-and-slp-vec`

> （`polish-issue` フェーズで詳細化予定）

1. 自然ループ解析（`femto`）を共用する予算制御付き汎用ループ展開 Nanopass `132c5_mir_loop_unroll.scm` を実装する。
2. `lir_semantics.scm` に最小 128-bit ベクトル LIR 命令群を追加し、`132c7_mir_slp_vec.scm` で整列・非エイリアス証明済みの同種独立演算をパックする。
3. x86-64 SSE2 ネイティブ命令選択・アセンブラエンコード、および `<lir-vm>` / Portable C スカラーフォールバックを実装し、`verify_backend_opcode_conformance.py` を同期更新する。
4. 数値・配列カーネルの性能計測、整列/エイリアス境界負例、4-way/5-way 差動テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 汎用ループ展開 ＋ SLP 自動ベクトル化により対象数値/配列カーネルの実行速度向上が実測されること
- [ ] `test_backend_opcode_conformance` および 4-way/5-way 差動オラクルが整列・エイリアス境界負例を含め PASS すること
- [ ] `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
