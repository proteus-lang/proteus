---
ID: 1430
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Eliminate Redundant Full Rebuild Cascades in `mk/build.mk` (ID: 1430)

## 1. 概要 / Summary
`src/` 配下の単一ファイルを編集しただけで `make jit` や `pre-commit` が過大な再ビルド連鎖を起こし、開発・検証イテレーションの遅延要因となっている。

### 実測ベースライン
- **1 ファイル変更時の `make jit` 再ビルド連鎖**（`src/backends/wasm/170_backend_wasm.scm` を 1 ファイルのみ更新、`make -n` 確認）:
  - `mk/build.mk`（813, 825, 837, 851, 863, 878, 905 行付近）が全 199 個の `$(PASSES)` に依存する `build/compiler.scm` および `$(INTERP_COMPILER_DEP)` を通常前提条件として保持しているため、**19 ステップ**（`interp_*_gc` 17 モジュール + `gc_*`）が再ビルド対象となる。
  - 実測所要時間: **3m10s〜3m18s**。
- **`bin/proteus-boot` 更新時の `pre-commit` AOT ツール再ビルド連鎖**:
  - `$(COMPILER_DEP)` 経由で 7 つの検証用 AOT バイナリ（`lint_sexpr`, `verify_module_headers`, `verify_r7rs_traceability`, `verify_wasm_stubs_parity`, `verify_public_claims`, `verify_markdown_links`, `verify_pages_site`）が一斉に再ビルドされる。
- **`gen_lib_registry` の冗長再実行**:
  - `bin/proteus` 関連チェックのたびに重複呼び出しが発生している。

### 目標値
- 1 ファイル変更時の `make jit` 増分ビルド: **3m18s → <20s**
- `pre-commit` / `proteus-build` の不要な AOT ツール・レジストリ再ビルド連鎖の解消

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [mk/build.mk](../../mk/build.mk)
  - [mk/bootstrap.mk](../../mk/bootstrap.mk)
  - [Makefile](../../Makefile)
  - [scripts/proteus_build_core.scm](../../scripts/proteus_build_core.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/bootstrap.mk](../../mk/bootstrap.mk)
- [ ] [Makefile](../../Makefile)
- [ ] [scripts/proteus_build_core.scm](../../scripts/proteus_build_core.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1430-perf-eliminate-redundant-full-rebuild-cascades`

1. `polish-issue` フェーズにて、`mk/build.mk`（813, 825, 837, 851, 863, 878, 905 行付近）の `build/compiler.scm` / `$(INTERP_COMPILER_DEP)` / `$(COMPILER_DEP)` 依存グラフを精査し、モジュール単位の精密な依存関係または order-only 前提条件・内容ハッシュ判定への分離方針を確定する。
2. `gen_lib_registry` の重複起動条件を解消し、`scripts/proteus_build_core.scm` の増分キャッシュ判定との整合性を保つ。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 単一バックエンドファイル変更時の `make -n jit` / 実測ビルド時間で不要な 19 ステップ連鎖が発生せず、`<20s` で完了する。
- [ ] `bin/proteus-boot` 無変更時・関連外変更時の AOT 検証ツールおよび `gen_lib_registry` の冗長再ビルドが解消される。
- [ ] 品質ゲート（`pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression`）が 100% PASS する。
