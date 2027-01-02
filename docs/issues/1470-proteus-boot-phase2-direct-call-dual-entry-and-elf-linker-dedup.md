---
ID: 1470
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] `bin/proteus-boot` 最適化 Phase 2: 直接呼出デュアルエントリ化 ＆ 内蔵 ELF64 リンカ重複排除・ICF (ID: 1470)

## 1. 概要 / Summary
`bin/proteus-boot` のバイナリサイズ削減および実行速度改善の **Phase 2（呼出規約＆内蔵リンカ最適化 / 推定 -1.0〜1.5 MB）** を行う。

1. **固定引数トップレベル関数のフォールスルー型デュアルエントリ化（推定 -0.6〜0.7 MB）**:
   - 全関数呼出の 90.1%（114,551 件）を占める静的直接呼出について、現状は毎回 `mov eax, argc*4`（78,906 箇所 ≒ 395 KB）および `xor r10, r10`（79,007 箇所 ≒ 237 KB）を出力し、呼出先で `cmp rax, N; jne proteus_arity_error`（11,074 箇所）を実行している。
   - 間接呼出用エントリ（`proteus_fn_foo:` — 引数個数検査後にそのままフォールスルー）と直接呼出用エントリ（`proteus_fn_foo$direct:` — 0 バイト追加）のデュアルエントリ規約を導入し、静的に引数個数が一致しクロージャ環境を参照しない直接呼出から `mov eax` / `xor r10` / `cmp+jne` の 3 命令を除去する。
2. **内蔵 ELF64 リンカ (`elf64_builder.scm`) の重複排除・ICF 強化（推定 -0.4〜0.8 MB）**:
   - **`proteus_symtab_sec` 重複排除**: 19 モジュール合計 28,158 エントリ中ユニークは 8,071 件のみであり、リンク時統合で約 160 KB 削減＋起動時シンボル登録高速化を図る。
   - **`.rodata` 文字列マージ**: モジュール間重複文字列（8,151 件 ≒ 137 KB）の重複排除を行う。
   - **ICF（Identical Code Folding）**: 同一機械語バイト列・同一リロケーション先の `.text.*` セクションを安全に統合する（上限 ~295 KB 候補）。
   - **静的クロージャ `.data..L_static_closure_*`（308 KB）の `.rodata` 昇格および到達性 GC 徹底**。

前提／関連フェーズ: [ID 1469 (Phase 1, Closed)](closed/1000-1499/1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md)、[ID 1471 (Phase 3)](1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md)。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [mk/bootstrap.mk](../../mk/bootstrap.mk)
  - 関連 Issue: [1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md](closed/1000-1499/1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md), [1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md](1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm)（固定引数直接呼出の arity 検証済マーク・デュアルエントリ選択）
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)（`%direct-call` での `mov eax` / `xor r10, r10` 省略、`$direct` ラベル出力）
- [ ] [140c_x86_layout.scm](../../src/backends/x86_64/140c_x86_layout.scm)（静的クロージャの `.rodata` 配置・関数エントリレイアウト）
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)（デュアルエントリシンボル解決・必要に応じたマージフラグ対応）
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)（`elf64-gc-parsed-objects!` への `proteus_symtab_sec` 重複排除・`.rodata` 文字列マージ・ICF 追加）
- [ ] [sbi.scm](../../src/core/sbi.scm)（分割コンパイルモジュール間の固定引数 arity / 非クロージャ属性メタデータ伝播）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細アルゴリズム・ABI 安全性・検証手順を確定します。 -->
Target Branch: `feat/1470-proteus-boot-phase2-dual-entry-and-linker-dedup`

1. TBD（`polish-issue` にて策定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的な数値目標と品質ゲートを確定します。 -->
- [ ] TBD（`polish-issue` にて策定）
