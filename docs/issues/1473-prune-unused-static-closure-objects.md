---
ID: 1473
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 直接呼出専用トップレベル関数の未参照 `.L_static_closure_*` / `proteus_gvar_*` 生成抑制 (ID: 1473)

## 1. 概要 / Summary
Issue #1469（Phase 1）完了後の `bin/proteus-boot` 全 19 モジュール解析により、`.data` セクションに **9,657 個（約 309 KB）の静的クロージャオブジェクト `.L_static_closure_*`** および対応する `proteus_gvar_*` ポインタ・リロケーションエントリが無条件生成されていることが判明した。

大半のコンパイラ内部ヘルパー関数は直接呼出（`call proteus_fn_*`）のみで参照され、第一級値（クロージャ）として一度も参照されない。本 Issue では、モジュール内で値参照されず外部クロージャ参照も不要な関数（または内蔵 ELF リンカ `--gc-sections` 到達性解析）について未参照の `.L_static_closure_*` / `proteus_gvar_*` を省略・回収することで、バイナリサイズ削減（推定 **-200〜250 KB**）およびリンク時間短縮を図る。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 関連 Issue: [1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md](closed/1000-1499/1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md), [1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md](closed/1000-1499/1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [140c_x86_layout.scm](../../src/backends/x86_64/140c_x86_layout.scm)（`.L_static_closure_*` / `proteus_gvar_*` の出力条件および `.rodata` 配置検討）
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)（`elf64-gc-parsed-objects!` における `.data..L_static_closure_*` 到達性 GC）
- [ ] [sbi.scm](../../src/core/sbi.scm)（モジュール間での第一級値参照有無の整合確認）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで分割コンパイル・動的 eval/REPL との整合性および検証手順を確定します。 -->
Target Branch: `feat/1473-prune-unused-static-closures`

1. TBD（`polish-issue` にて策定）

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで具体的な数値目標と品質ゲートを確定します。 -->
- [ ] TBD（`polish-issue` にて策定）
