---
ID: 1314
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] build/ 共有制約の解消によるテスト並列実行化および検証ゲート高速化 (ID: 1314)

## 1. 概要 / Summary
現状ほぼ全てのテストターゲットが共有ディレクトリ `build/` 直下へ中間ランナー・生成物を書き出すため `make` の並列実行ができず、IR 検証 V1〜V4 関連ゲート一式＋3 段階ブートストラップの直列実行に約 12〜15 分を要している。また、各テストが毎回巨大な `build/compiler_passes.scm` を連結・再読込する起動オーバーヘッドも大きい。

テストターゲットごとの出力先を `build/tests/<target>/` へ分離して安全な並列実行を可能にし、既存 `.ucng` キャッシュ（または [Issue #1297](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md) のモジュール分割）を活用したテスト高速化を図る。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1293 (IR 検証 Phase V1: CI 統合＆ゼロ Gauche DAST)](./closed/1000-1499/1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md)
  - [Issue #1297 (最適化基盤 Phase O1: 6 大モノリス Pass の物理分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [build.mk](../../mk/build.mk)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [test_c99.mk](../../mk/test_c99.mk)
- [ ] [Makefile](../../Makefile)
- [ ] [ucng_cache.scm](../../src/driver/ucng_cache.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1314-isolated-test-build-dirs`

> （`polish-issue` フェーズで詳細化予定）

1. 主要な検証ターゲット（`test_axiom_*`, `test_ir_verify_*`, `test_hir_verify_v3`, `test_c99_sema_sast_v3`, `test_ir_mutation_dast_smoke`, `test_fuzz_lir` 等）の一時生成物を `build/tests/<target>/` へ隔離する。
2. 読み取り専用成果物（`build/compiler_passes.scm`, `bin/proteus*`）の生成依存とテスト実行依存を分離し、`make -j4` でのレースコンディションを排除する。
3. `.ucng` キャッシュまたはネイティブモジュール再利用によるテスト起動時間短縮を計測・導入する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 主要検証ターゲットの出力先が `build/tests/<target>/` へ分離され、`make -j4` で並列実行しても相互干渉・失敗が 0 件であること
- [ ] 改善前後の直列／並列検証所要時間のベンチマーク比較が Issue に記録され、明確な短縮が確認されること
- [ ] `make test_fast`・`make lint_sexpr`・`make verify_zero_gauche`・`bash .githooks/pre-commit` が PASS すること
