---
ID: 1280
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 仮想フレームオブジェクト（FrameIndex）抽象化・単一パス Frame Finalization および LIR Verifier スタック不変条件検査 (ID: 1280)

## 1. 概要 / Summary
Gauche 0.9.15 Phase G4（`#1243`）では x86-64 レッドゾーン違反（`sub rsp` 前の負オフセット参照）が、CPython 3.12 Phase P3（`#1259`）では [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm) の `lir-compact-stack-slots` / `lir-color-stack-slots` による呼び出しフレームシフト（`shift`）とホットスロット配置の不整合（呼び出し先が `symtable_visit_stmt` のローカル変数を上書き）が発生した。

根本原因は、ローカル変数スロット・スピルスロット・呼び出し引数領域の物理 `[rsp + offset]` 計算が複数パスに分散している点にある。本 Issue では仮想フレームオブジェクト（`FrameIndex`）の抽象化、単一パスへの Frame Finalization 集約、および `lir_verifier.scm` でのスタックフレーム不変条件検査を導入する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1243 (Gauche Phase G4)](./closed/1000-1499/1243-gauche-phase-g4-boehm-gc-self-compilation.md)
  - [Issue #1259 (CPython 3.12 Phase P3)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lir_lang.scm](../../src/lir/lir_lang.scm)
- [ ] [lir_verifier.scm](../../src/lir/lir_verifier.scm)
- [ ] [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)
- [ ] [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)
- [ ] [140c_x86_layout.scm](../../src/backends/x86_64/140c_x86_layout.scm)
- [ ] [c99_lower_abi.scm](../../src/frontends/c99/c99_lower_abi.scm)
- [ ] [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)
- [ ] [tests/lir/](../../tests/lir/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1280-virtual-frame-index-and-stack-verifier`

> （`polish-issue` フェーズで詳細化予定）

1. ローカル変数スロット・スピルスロット・呼び出しスタック引数領域を抽象 `FrameIndex` ID で表現する設計を策定する。
2. 物理 `[rsp + offset]` 割り当て（Frame Finalization）をプロローグ／エピローグ生成直前の単一パスへ集約し、途中のスロット圧縮・彩色パスが呼び出し引数シフトを破壊できない構造にする。
3. [lir_verifier.scm](../../src/lir/lir_verifier.scm) に「呼び出し引数領域とライブスロットの非重複」「レッドゾーン非侵害」「16B スタックアライメント」の不変条件検査と負例テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] スロット配置・フレームサイズ確定が単一パスに集約され、分散した暗黙 `shift` 計算が解消されること
- [ ] `lir_verifier.scm` がスタック重複・レッドゾーン違反・アライメント違反を Fail-Closed で検出すること
- [ ] 全 C99 / LIR / バックエンド整合テストおよび必須品質ゲートが PASS すること
