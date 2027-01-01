---
ID: 1438
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 短命・小規模スクリプト／単体テストの `bin/proteus-vm` 優先ルーティングによる起動高速化 (ID: 1438)

## 1. 概要 / Summary
現在の [Makefile](../../Makefile)（128–133 行目）では `bin/proteus` が存在すると `RUN_PROTEUS_SCRIPT = ./bin/proteus`（tiered モード）が選択される。しかし短命・小規模スクリプトや単体テストでは tiered / CNG の昇格コンパイル・準備コストが回収できず、起動が最速の `bin/proteus-vm` より遅くなることが実測で判明した。

### 実測ベースライン（中央値）

| ワークロード | `gosh` | `bin/proteus` (tiered) | `bin/proteus` (`--mode=cng`) | `bin/proteus-vm` | 改善倍率 |
|---|---:|---:|---:|---:|---|
| 最小スクリプト起動 `(display "ok\n")` | 84.4 ms | 11.5 ms | 24.7 ms | **7.7 ms** | `gosh` 比 **11.0x** / tiered 比 1.5x |
| `test_lint_sexpr` (29 件) | 106.8 ms | 169.1 ms | 334.3 ms | **42.6 ms** | `gosh` 比 **2.5x** / tiered 比 **4.0x** |

ワークロード特性に応じてランナーマクロ（`RUN_PROTEUS_VM` / `RUN_PROTEUS_CNG`）を分離し、短命な単体テスト・小規模スクリプトは `bin/proteus-vm`、中〜大規模ツール・計算負荷の高いスクリプトは `bin/proteus --mode=cng`（Issue #1437）へルーティングする。あわせて非 JIT / WASM 環境との互換性も維持する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 関連 Issue: [closed/1000-1499/1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md](closed/1000-1499/1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md)
  - 関連 Issue: [closed/1000-1499/1437-consolidate-aot-verify-gen-tools-onto-proteus-cng-ucng-cache.md](closed/1000-1499/1437-consolidate-aot-verify-gen-tools-onto-proteus-cng-ucng-cache.md)
  - [Makefile](../../Makefile)
  - [mk/test_compiler.mk](../../mk/test_compiler.mk)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [Makefile](../../Makefile)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [mk/test_runtime.mk](../../mk/test_runtime.mk)
- [ ] [mk/test_c99.mk](../../mk/test_c99.mk)
- [ ] [scripts/proteus_build_core.scm](../../scripts/proteus_build_core.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1438-route-short-lived-scripts-to-proteus-vm`

1. `polish-issue` にて `RUN_PROTEUS_SCRIPT` 利用箇所を短命・小規模（`RUN_PROTEUS_VM`）と計算・I/O 重量級（`RUN_PROTEUS_CNG`）に分類し、燃料上限（`--fuel`）および組み込み環境パリティ（#1436）を確認する。
2. `Makefile`・`mk/test_*.mk`・`scripts/proteus_build_core.scm` のランナーマクロを分離し、非 x86-64 / 非 JIT 環境向けフォールバックを維持する。
3. 変更前後で対象テスト群の実行時間を実測比較する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `RUN_PROTEUS_VM` / `RUN_PROTEUS_CNG` の役割分離が `Makefile` および関連 `.mk` に導入されている。
- [ ] 短命単体テスト群が `bin/proteus-vm` 経由で PASS し、起動・合計時間の改善が実測記録されている。
- [ ] 品質ゲート（`pre-commit`, `test_fast`, `test_verify_regression`）が PASS する。
