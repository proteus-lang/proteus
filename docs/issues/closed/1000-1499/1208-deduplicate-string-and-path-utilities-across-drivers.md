---
ID: 1208
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] Deduplicate String and Path Utilities Across Drivers and Frontends (ID: 1208)

## 1. 概要 / Summary
コンパイラドライバ・フロントエンド間で、別名で重複している以下の文字列・パス操作ユーティリティを整理・SSOT 化する：
- **`ends-with?` 系**: `cli-str-ends-with?` ([cli_common.scm](../../src/driver/cli_common.scm#L17)), `%c-drv-ends-with?` ([c_driver.scm](../../src/driver/c_driver.scm#L89))（`src/core/helpers.scm:38` に `string-ends-with?` あり）
- **`starts-with?` 系**: `cli-str-starts-with?` ([cli_common.scm](../../src/driver/cli_common.scm#L11)), `%c-drv-starts-with?` ([c_driver.scm](../../src/driver/c_driver.scm#L83))（`src/core/helpers.scm:26` に `string-starts-with?` あり）
- **`basename` / `dirname`**: `%driver-basename` ([driver.scm](../../src/driver/driver.scm#L1371)) vs `%c-drv-basename` ([c_driver.scm](../../src/driver/c_driver.scm#L105)), `extract-dirname` ([driver.scm](../../src/driver/driver.scm#L1272)) vs `%cpp-path-dirname` ([preprocessor.scm](../../src/frontends/c99/preprocessor.scm#L144))

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [closed/1000-1499/1203-deduplicate-driver-and-wasm-utility-helpers.md](closed/1000-1499/1203-deduplicate-driver-and-wasm-utility-helpers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [helpers.scm](../../src/core/helpers.scm)
- [ ] [cli_common.scm](../../src/driver/cli_common.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [preprocessor.scm](../../src/frontends/c99/preprocessor.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1208-deduplicate-string-path-utilities`

1. `cli_common.scm` / `c_driver.scm` / `preprocessor.scm` の単独利用境界（`helpers.scm` 非依存か）を確認する。
2. `helpers.scm` に依存できる箇所は `string-starts-with?` / `string-ends-with?` を直接再利用し、非依存の最小プロファイルは境界理由を明記する。
3. `basename` / `dirname` について、共通化可能なものを `src/core/helpers.scm` へ集約する。
4. `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr` を実行して PASS を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `c_driver.scm` の重複定義 `%c-drv-starts-with?`（26 箇所）と `%c-drv-ends-with?`（3 箇所）を削除し、`src/core/helpers.scm` の `string-starts-with?` / `string-ends-with?` へ SSOT 化済み
- [x] `cli_common.scm` は最小プロファイル（`helpers.scm` 非依存）境界のため維持
- [x] `make verify_zero_gauche`、`make lint_sexpr`（545 ファイル）、`make test_lint_sexpr`（27/27）が PASS すること
