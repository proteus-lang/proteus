---
ID: 1469
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] `bin/proteus-boot` 最適化 Phase 1: `cons`/連続 `list`・ペア型検査 LIR 昇格除去・`gvar` 直接 RIP 相対化 (ID: 1469)

## 1. 概要 / Summary
`bin/proteus-boot`（現在 `17.06 MB`、`LOAD R E` 15.50 MB + `LOAD RW` 1.56 MB）のバイナリサイズ削減および実行・コンパイル速度改善の **Phase 1（低リスク・即効コード生成最適化 / 推定 -2.0〜2.5 MB）** を行う。

既存 ABI・CLI・全機能互換性を 100% 維持したまま、以下の 3 施策を実装する：
1. **`cons` / 連続 `(list ...)` コード生成最適化（推定 -1.1〜1.6 MB）**:
   - [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm) の `lir-emit-cons-field!` における冗長な `%arg2` (`rdx`) 経由ムーブ（65,333 箇所 ≒ 196 KB）を解消し、レジスタ直接ストア・即値直接ストアへ変更する。
   - 全 `cons` の 85.0%（62,143 箇所）を占める連続 `cons` チェーンに対し、`add r12, 24*N` の一括 bump 確保＋ペアヘッダ `4196356` レジスタ再利用（バッチ確保）を導入する。
   - [lir_semantics.scm](../../src/lir/lir_semantics.scm) の `%init-all-lir-op-specs!`（単独で 205 KB の `.text`）などの不変定数リストを `.rodata` (`.L_qpair_*`) へ巻き上げる。
2. **`proteus_pair_type_error` チェックの LIR 昇格と冗長除去（推定 -0.7〜0.9 MB）**:
   - [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm) における全最適化パス通過後の無条件 12 バイト検査注入（86,210 箇所 ≒ 1.03 MB）を撤去し、LIR 命令レベルへ昇格させる。
   - `(pair? x)` 支配分岐内・`cons` 直後・同一変数の連続 `car`/`cdr` における重複ペア型検査を除去する。
3. **グローバル変数アクセスの直接 RIP 相対化（推定 -55 KB）**:
   - [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm) の `%global-ref` / `%global-set!`（18,184 箇所）を `lea r11, [rip + gvar]; mov ...`（10B, 2 命令）から `mov reg, [rip + gvar]` / `mov [rip + gvar], reg`（7B, 1 命令）へ置換し、`r11` 破壊を解消する。

後続フェーズ: [ID 1470 (Phase 2)](1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md)、[ID 1471 (Phase 3)](1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md)。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [mk/bootstrap.mk](../../mk/bootstrap.mk)
  - [benchmarks/BASELINE.md](../../benchmarks/BASELINE.md)
  - 後続 Issue: [1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md](1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md), [1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md](1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)（`lir-emit-cons-field!`、連続 `cons` バッチ確保、ペア型検査 LIR 出力）
- [ ] [lir_semantics.scm](../../src/lir/lir_semantics.scm)（`%init-all-lir-op-specs!` 定数リスト `.rodata` 化）
- [ ] [080a_absint_types.scm](../../src/frontends/scheme/080a_absint_types.scm) / [090a_rtyper_unbox.scm](../../src/frontends/scheme/090a_rtyper_unbox.scm)（`pair?` 型情報の LIR 伝播）
- [ ] [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)（同一変数連続 `car`/`cdr` の冗長ペア検査除去）
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)（`%global-ref`/`%global-set!` 直接 RIP 相対化、バッチ `cons` 選択）
- [ ] [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)（無条件 `proteus_pair_type_error` 注入の撤去）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細アルゴリズム・検証手順を確定します。 -->
Target Branch: `feat/1469-proteus-boot-phase1-codegen-opt`

1. TBD（`polish-issue` にて策定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的な数値目標と品質ゲートを確定します。 -->
- [ ] TBD（`polish-issue` にて策定）
