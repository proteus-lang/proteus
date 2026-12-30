---
ID: 1418
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] --target=wasm の C 経由（clang / 外部 wasm-ld）経路をネイティブ Scheme Wasm バックエンド＋内蔵 --wasm-ld へ一本化 (ID: 1418)

## 1. 概要 / Summary
`mk/build.mk` の Playground Wasm 群は既に `PATH=/nonexistent ./bin/proteus --wasm-ld` とネイティブ Scheme Wasm バックエンド（`170_backend_wasm.scm`）により外部ツール完全ゼロで動作している。一方、`src/driver/driver.scm`（L3752–3776）の `--target=wasm` / `--target=wasm-js` 輸出経路は依然として C コード出力 → `clang --target=wasm32-unknown-unknown` → 外部 `wasm-ld`（未導入時のみ内蔵リンカへフォールバック）を経由している。

本 Issue では `--target=wasm` / `--target=wasm-js` をネイティブ Scheme Wasm バックエンド＋内蔵 `--wasm-ld` へ一本化し、Wasm 輸出からの `clang` および外部 `wasm-ld` 依存を完全撤廃する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [src/driver/driver.scm](../../src/driver/driver.scm)
  - [src/backends/wasm/170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
  - [src/backends/wasm/170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)
  - [src/backends/common/export_abi.scm](../../src/backends/common/export_abi.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)
- [ ] [src/backends/wasm/170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [src/backends/wasm/170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)
- [ ] [src/backends/common/export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1418-unify-target-wasm-to-native-scheme-backend-and-builtin-wasm-ld`

1. （`/polish-issue` にて現行 C 経由 `--target=wasm` / `--target=wasm-js` が提供する ABI・Fuel 制限・`--emit-wat`・`export_abi.scm` 仕様と、ネイティブ `170_backend_wasm.scm` 側のギャップを一覧化する。）
2. ネイティブ Scheme Wasm バックエンドに不足しているエクスポート ABI・メモリ／Fuel 初期化・`wasm-js` ラッパ対応を補完する。
3. `src/driver/driver.scm` の `--target=wasm` / `--target=wasm-js` 既定経路をネイティブ Wasm バックエンド＋内蔵 `--wasm-ld` へ切替え、`clang` / 外部 `wasm-ld` 依存を撤廃する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `PATH` から `clang` および外部 `wasm-ld` を除外した状態で、`--target=wasm` / `--target=wasm-js`（`define-export`・Fuel 制限・`--emit-wat` 含む）の全テストが PASS すること
- [ ] 既存の Wasm 輸出 ABI（エクスポート関数シグネチャ・メモリ／戻り値規約）と 100% 互換であること
- [ ] `./bootstrap.sh`（3 段階不動点 `stage2 == stage3`）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）がすべて PASS すること
