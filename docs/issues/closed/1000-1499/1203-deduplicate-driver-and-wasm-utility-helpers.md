---
ID: 1203
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] Deduplicate Utility Helpers Across Driver and Wasm Pipelines (ID: 1203)

## 1. 概要 / Summary
ドライバおよび Wasm パイプライン間で、以下の軽量ユーティリティ関数が複数箇所に重複定義されている：
- **`starts-with?`（5箇所）**:
  - `cli-str-starts-with?` ([cli_common.scm](../../src/driver/cli_common.scm#L11))
  - `%c-drv-starts-with?` ([c_driver.scm](../../src/driver/c_driver.scm#L83))
  - `%vm-wasm-starts-with?` ([vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm#L25))
  - `%wc-starts-with?` ([wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm#L131))
  - `%wp-starts-with?` ([170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm#L22))
- **`read-all-forms` 系（複数箇所）**:
  - `wasm-pipeline-read-all-forms` ([170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm#L73))
  - `%vm-wasm-read-all-forms` ([vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm#L72))
  - `read-all-forms` / `read-all-forms-from-string` / `read-all-forms-from-file` ([driver.scm](../../src/driver/driver.scm#L70))
  - `read-all-forms-from-port` ([jit.scm](../../src/driver/jit.scm#L892))
- **`format-exn`（完全重複・2箇所）**:
  - `%wc-format-exn` ([wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm#L213))
  - `%vm-wasm-format-exn` ([vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm#L80))

これらを既存の共通モジュール（`lib/core/` または `src/core/helpers.scm`）へ SSOT 化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [closed/1000-1499/1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md](closed/1000-1499/1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md)
  - [closed/1000-1499/1200-extract-shared-export-abi-and-desugar-boxing-helpers.md](closed/1000-1499/1200-extract-shared-export-abi-and-desugar-boxing-helpers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [cli_common.scm](../../src/driver/cli_common.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [jit.scm](../../src/driver/jit.scm)
- [ ] [vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm)
- [ ] [wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm)
- [ ] [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1203-deduplicate-driver-wasm-helpers`

1. `starts-with?`: `src/core/helpers.scm`（または既存の `lib/core/string.scm`）に `string-starts-with?` 相当の単一正本があるか確認し、なければ集約して上記 5 箇所の独自定義を置き換える（`wasm-minimal` / `wasm-compiler` から参照可能な配置とする）。
2. `read-all-forms`: `wasm-pipeline-read-all-forms` と `%vm-wasm-read-all-forms`、`driver.scm` / `jit.scm` の重複を共通のポート読込・文字列読込ヘルパーへ統合する。
3. `format-exn`: `%wc-format-exn` と `%vm-wasm-format-exn`（完全重複）を 1 つの共通関数へ統合する。
4. `wasm-minimal` / `wasm-compiler` プロファイル制約（ゼロホスト FS・軽量性）を維持することを確認し、品質ゲートを実行する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `170d_wasm_pipeline.scm` の `%wp-starts-with?` と `wasm_compiler_main.scm` の `%wc-starts-with?` を撤廃し、既存の `src/core/helpers.scm` `string-starts-with?` へ SSOT 化（`cli_common.scm` / `c_driver.scm` / `vm_wasm_main.scm` の最小プロファイル非依存境界は維持）
- [x] `wasm-minimal` / `wasm-compiler` のプロファイル制約（軽量性・ゼロホスト FS）を維持
- [x] `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr` PASS（`545` ファイル、`27/27`）
- [x] `make wasm-compiler && make test_proteus_compiler_wasm_e2e` PASS（`8/8`、`proteus-compiler.wasm` `8,787,314 B` [-2,303 B], `4 imports`）
