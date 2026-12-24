---
ID: 1235
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Playground: Direct Cogen による事前特化 DSL バイナリのライブ生成体験強化 (ID: 1235)

## 1. 概要 / Summary
Playground の Rule DSL モードにおいて、事前ビルド済み静的アセットへの依存を減らし、ブラウザ内の `proteus-compiler.wasm`（`#!mode=cogen`）による Direct Cogen（第 1 二村射影）での特化 Wasm32 バイナリ生成・残余 Scheme コード確認・`.wasm` ダウンロード・汎用評価器との速度比較を一貫した体験として前面化する。あわせて将来的な任意 PEG 文法＋インタプリタ特化への拡張余地を整理する（Step 2）。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue: [1189](closed/1000-1499/1189-build-browser-playground-for-proteus-lang-org-site.md), [1192](closed/1000-1499/1192-expand-playground-content-tower-collapse-bench-tour-and-share.md), [1199](closed/1000-1499/1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md), [1228](closed/1000-1499/1228-simplify-playground-plan-a-clean-collapsible-ide.md)
- 関連資料: （`polish-issue` で詳細化）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [site/playground.html](../../site/playground.html)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [scripts/build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [src/driver/wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm)
- [ ] [src/workbench/cogen.scm](../../src/workbench/cogen.scm)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1235-playground-live-direct-cogen-dsl-specialization`

1. （`polish-issue` で詳細化）Rule DSL モードでブラウザ内 Direct Cogen（`#!mode=cogen`）による特化 Wasm32 バイナリ生成・残余コード確認・ダウンロード・速度比較を一貫導線として整理。
2. （`polish-issue` で詳細化）静的 `mini_rules.wasm` プリセット依存の扱いおよび将来的な任意 `.peg` 文法＋インタプリタ特化（フェーズ B）の拡張方針の設計整理。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] （`polish-issue` で詳細化）Playground 上でルール編集から特化 Wasm32 生成・WAT/残余コード表示・`.wasm` ダウンロード・速度比較まで一貫して動作すること。
- [ ] （`polish-issue` で詳細化）`test_playground_site_e2e` を含む関連品質ゲートが PASS すること。
