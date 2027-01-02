---
ID: 1472
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] スタックスロット彩色におけるホット変数の `disp8` 窓（`-8..-128`）優先配置による命令長短縮 (ID: 1472)

## 1. 概要 / Summary
Issue #1469（Phase 1）完了後の `bin/proteus-boot` 全 19 モジュール（338 万命令）のアセンブリ解析により、全 602,003 回のスタック参照 `[rsp - off]` のうち **42.9%（258,543 回）が `off > 128` の `disp32` エンコード（+3 バイト/命令 = 約 775 KB の余分なコードサイズ）** になっていることが判明した。

本 Issue では、既存 ABI・GC スタックマップ仕様を維持したまま、`133c2_regalloc_coloring.scm`（および `134_lir_frame_finalize.scm`）のスタックスロット割当を参照頻度降順ソート化し、ホット変数を `disp8` 範囲（`-8..-128`、16 スロット）へ優先配置することで、バイナリサイズ削減（推定 **-300〜500 KB**）と I-cache 密度・実行速度の向上を図る。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 関連 Issue: [1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md](closed/1000-1499/1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md), [1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md](1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [133c2_regalloc_coloring.scm](../../src/lir/133c2_regalloc_coloring.scm)（スロット参照頻度集計と `disp8` 窓優先カラー割当）
- [ ] [134_lir_frame_finalize.scm](../../src/lir/134_lir_frame_finalize.scm)（Region B ローカル/スピル領域の配置順最適化とフレーム整合）
- [ ] [133c1_regalloc_liveness.scm](../../src/lir/133c1_regalloc_liveness.scm)（生存区間・参照回数集計の連携）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細アルゴリズム・GC スタックマップ整合・検証手順を確定します。 -->
Target Branch: `feat/1472-hot-stack-slot-disp8-coloring`

1. TBD（`polish-issue` にて策定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的な数値目標と品質ゲートを確定します。 -->
- [ ] TBD（`polish-issue` にて策定）
