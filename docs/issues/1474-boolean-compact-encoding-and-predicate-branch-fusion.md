---
ID: 1474
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Boolean 具体化 32-bit 短縮エンコード ＆ 型述語（`symbol?`/`char?`/`string?`/`vector?` 等）分岐融合拡張 (ID: 1474)

## 1. 概要 / Summary
Issue #1469（Phase 1）完了後の `bin/proteus-boot` 全 19 モジュール解析により、Boolean 具体化シーケンス（`sete al; movzx rax, al; shl rax, 6; add rax, 47`、1 箇所 4 命令 ≒ 17B）が **24,435 箇所（約 415 KB）**、`cmp rax, 47` が **73,640 箇所（約 295 KB）** 残存していることが判明した。

本 Issue では、以下の 2 施策によりバイナリサイズ削減（推定 **-150〜300 KB**）と分岐パス高速化を図る：
1. **`%set-boolean` の 32-bit 演算短縮（`140a_x86_isel.scm`）**: `movzx eax, al; shl eax, 6; add eax, 47` へ変更し、上位 32-bit ゼロ拡張を保ったまま REX プレフィックスを 2〜3 バイト/箇所削減する（ゼロリスクで約 -49 KB）。
2. **型述語の `if` 分岐融合拡張（`126_lir_control.scm`）**: 現在 `null?` / `zero?` / `pair?` に限定されている分岐融合を `symbol?` / `char?` / `string?` / `vector?` / `fixnum?` / `boolean?` / `eof-object?` へ拡張し、Boolean 具体化＋`cmp rax, 47; je` の冗長シーケンスを直接条件分岐へ置換する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 関連 Issue: [1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md](closed/1000-1499/1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)（`%set-boolean` の 32-bit 短縮エンコード）
- [ ] [126_lir_control.scm](../../src/lir/126_lir_control.scm)（`lir-compile-if` の型述語分岐融合拡張）
- [ ] [128a_branch_fusion.scm](../../src/lir/128a_branch_fusion.scm)（LIR レベル `%set-boolean` + `%jump-if-false` 融合との整合・補完）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで対象述語・タグマスク仕様・検証手順を確定します。 -->
Target Branch: `feat/1474-boolean-compact-and-predicate-branch-fusion`

1. TBD（`polish-issue` にて策定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的な数値目標と品質ゲートを確定します。 -->
- [ ] TBD（`polish-issue` にて策定）
