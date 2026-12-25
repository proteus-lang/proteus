---
ID: 1242
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Gauche 0.9.15 Phase G3: `make -C src check` 51 スイート完全通過およびクロス・ブートストラップ DDC 実証 (ID: 1242)

## 1. 概要 / Summary
[DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G3 として、`proteus-cc` でビルドした Gauche `src/gosh` により全 51 コアテストスイートを通過させ、さらにその `gosh` 上で `build/c_driver_runner.scm` を実行して Lua 5.4.7 ELF を生成する異種処理系間 Diverse Double-Compiling（DDC）を実証する。

## 2. トレーサビリティ / Traceability
- 関連設計書: [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
- 前提 Issue: [1241](1241-gauche-phase-g2-core-91-tu-and-gosh-boot.md)

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/c99/`（テスト失敗箇所の互換・誤コンパイル修正）
- [ ] `src/backends/x86_64/`（必要に応じて `computed goto` 間接ジャンプ LIR 等の最適化・修正）
- [ ] `tests/c99/`（Gauche コア回帰・クロス・ブートストラップ検証スクリプト）

## 4. 完了条件 / Success Criteria (DoD)
- *(To be finalized in `polish-issue`)*
- [ ] `proteus-cc` 製 `src/gosh` で `make -C src check` 全 51 テストスイート PASS
- [ ] `proteus-cc` 製 `gosh` で `build/c_driver_runner.scm` を実行し、GCC 製 `gosh` とビット完全一致する Lua 5.4.7 ELF を生成すること
