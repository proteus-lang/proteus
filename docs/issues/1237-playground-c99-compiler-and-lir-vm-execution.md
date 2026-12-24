---
ID: 1237
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Playground: C99 コンパイラ（proteus-cc.wasm）および LIR VM 実行環境の追加 (ID: 1237)

## 1. 概要 / Summary
Proteus の C99 コンパイラフロントエンド（`src/frontends/c99/`）と既存の LIR VM（`eval-lir-program-checked` / `--target=vm`）を遅延ロード型の独立 Wasm モジュール `proteus-cc.wasm` としてビルドし、ブラウザ Playground で C99 コードのコンパイル・Fuel/境界チェック付き安全実行・LIR およびマルチターゲットコード生成プレビューを体験できるようにする（Step 4）。`src/frontends/c99/include/` のインメモリ VFS バンドル化および標準出力シム（`putchar`/`puts`/`printf`）も対象とする。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue: [1236](1236-playground-multi-target-codegen-preview-x86-aarch64-c.md)（コード生成プレビュー連携）
- 関連資料: （`polish-issue` で詳細化）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [src/frontends/c99/preprocessor.scm](../../src/frontends/c99/preprocessor.scm)
- [ ] [src/frontends/c99/include/](../../src/frontends/c99/include/)
- [ ] [src/lir/lir_semantics.scm](../../src/lir/lir_semantics.scm)
- [ ] [src/driver/c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [scripts/build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [site/playground.html](../../site/playground.html)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1237-playground-c99-compiler-and-lir-vm-execution`

1. （`polish-issue` で詳細化）`src/frontends/c99/include/` のインメモリ VFS バンドル化と `preprocessor.scm` のホスト FS 非依存解決。
2. （`polish-issue` で詳細化）`proteus-cc.wasm` ビルドターゲット（`make wasm-cc`）および標準出力シム（`putchar` / `puts` / 簡易 `printf`）付き LIR VM エントリポイントの実装。
3. （`polish-issue` で詳細化）Playground の「C99」モード、サンプルギャラリー、および Issue 1236 のマルチターゲットコード生成プレビュー連携の実装。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] （`polish-issue` で詳細化）C99 モード選択時のみ `proteus-cc.wasm` が遅延ロードされ、ブラウザ上で Fuel・境界チェック付き安全実行と LIR プレビューが動作すること。
- [ ] （`polish-issue` で詳細化）関連テスト・E2E・品質ゲートが PASS すること。
