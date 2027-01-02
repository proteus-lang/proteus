---
ID: 1458
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Workbench / Futamura テスト群の共通 Zero-Gauche ランナー移行 ＆ 共有 .o 原子的生成による並列 make 競合解消 (ID: 1458)

## 1. 概要 / Summary
Issue #1369 の [test_cogen_fixpoint.sh](../../tests/workbench/test_cogen_fixpoint.sh) で「最小依存スライス＋`--expand-dsl`＋`bin/proteus-vm`」による完全 Zero-Gauche かつ高速（13.3 秒）な実行方式を確立したが、既存の `test_quadruple_futamura_oracle` / `test_case_c_offline_futamura_cogen` / `test_workbench_cogen` 等は依然 `$(RUN_SCHEME)`（Gauche 依存）＋ 3 MB `build/compiler_passes.scm` 結合のままとなっている。また、複数 `make` プロセスの並列実行時に `build/gc_c99_driver.o` 等の共有ビルド成果物で競合（レース）が観測された（#1368）。

本 Issue では、Zero-Gauche 最小スライス実行方式を共通ヘルパスクリプトへ抽出して Workbench / Futamura テスト群へ展開し、あわせて共有 `.o` 生成レシピを原子的リネーム（`tmp.$$ -> $@`）へ移行して並列ビルド安全性を確保する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1369 (Direct Cogen 多言語固定点 ＆ CI 必須ゲート化)](./closed/1000-1499/1369-cogen-multilang-fixpoint-and-quadruple-oracle-ci-gate.md)
  - [test_compiler.mk](../../mk/test_compiler.mk)
  - [build.mk](../../mk/build.mk)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [build.mk](../../mk/build.mk)
- [ ] [Makefile](../../Makefile)
- [ ] [test_cogen_fixpoint.sh](../../tests/workbench/test_cogen_fixpoint.sh)
- [ ] `scripts/`（共通 Zero-Gauche ランナー新規追加）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1458-zero-gauche-workbench-runner-and-atomic-obj`

1. <!-- polish-issue フェーズで具体化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで具体化 -->
