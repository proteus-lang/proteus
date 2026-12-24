---
ID: 1234
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Playground: 未使用の旧ミニ評価器 playground_scheme_eval.scm 削除および proteus-vm.wasm への純粋計算系ライブラリ追加 (ID: 1234)

## 1. 概要 / Summary
`proteus-vm.wasm` 移行に伴い未使用となった旧ミニ評価器 `scripts/playground_scheme_eval.scm` を削除し（`mk/test_compiler.mk` の `lint_sexpr` 対象からも除外）、あわせて `WASM_VM_SRCS` に OS/POSIX 非依存の純粋計算系ライブラリ群（JSON・正規表現・文字集合・SRFI データ構造・書式化・乱数・PBT 等）を組み込んで Playground 上の R7RS VM の表現力を拡充する（Step 1）。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue: [1189](closed/1000-1499/1189-build-browser-playground-for-proteus-lang-org-site.md), [1192](closed/1000-1499/1192-expand-playground-content-tower-collapse-bench-tour-and-share.md), [1229](closed/1000-1499/1229-rebuild-wasm-artifacts-and-playground-assets-after-1217-1223.md)
- 関連資料: （`polish-issue` で詳細化）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [scripts/playground_scheme_eval.scm](../../scripts/playground_scheme_eval.scm)（削除対象）
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [src/driver/interpreter_large_libs.scm](../../src/driver/interpreter_large_libs.scm)
- [ ] [src/driver/vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm)
- [ ] [tests/backend/test_proteus_vm_wasm_e2e.sh](../../tests/backend/test_proteus_vm_wasm_e2e.sh)
- [ ] [site/playground.js](../../site/playground.js)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1234-playground-cleanup-legacy-eval-and-add-pure-vm-libs`

1. （`polish-issue` で詳細化）`scripts/playground_scheme_eval.scm` の削除および `mk/test_compiler.mk` の `lint_sexpr` 対象リストからの除外。
2. （`polish-issue` で詳細化）`WASM_VM_SRCS` へ追加する OS/POSIX 非依存サブセット（`socket.scm` / `posix_srfi170.scm` / `process.scm` / `time_srfi19.scm` / `green_thread.scm` を除外）の定義と登録コードの整理。
3. （`polish-issue` で詳細化）`proteus-vm.wasm` 再ビルド、E2E テストおよび Playground サンプルギャラリーへの追加。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] （`polish-issue` で詳細化）`scripts/playground_scheme_eval.scm` が削除され、全品質ゲートが PASS すること。
- [ ] （`polish-issue` で詳細化）`proteus-vm.wasm` 上で JSON / 正規表現 / 主要 SRFI 純粋計算系ライブラリが動作し、E2E テストおよび `site/playground-assets/` 検証が PASS すること。
