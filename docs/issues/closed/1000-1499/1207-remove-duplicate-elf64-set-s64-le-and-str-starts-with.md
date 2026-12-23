---
ID: 1207
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] Remove Duplicate `elf64-set-s64-le!` and Reuse `string-starts-with?` in `elf64_builder.scm` (ID: 1207)

## 1. 概要 / Summary
`src/backends/common/elf64_builder.scm` 内で以下の重複が確認された：
- `elf64-set-s64-le!` が [L914-L921](../../src/backends/common/elf64_builder.scm#L914-L921) と [L1594-L1598](../../src/backends/common/elf64_builder.scm#L1594-L1598) に **同一ファイル内で二重定義** されており、L1594 の定義が L914 の定義を完全に上書きしている（L914 はデッドコード）。
- `elf64-str-starts-with?` ([L1580-L1589](../../src/backends/common/elf64_builder.scm#L1580-L1589)) が `src/core/helpers.scm:26` の `string-starts-with?` と重複している（単独ロード境界を実装時に確認）。

これらを整理し、重複定義を撤廃する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [closed/1000-1499/1203-deduplicate-driver-and-wasm-utility-helpers.md](closed/1000-1499/1203-deduplicate-driver-and-wasm-utility-helpers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1207-deduplicate-elf64-builder`

1. `src/backends/common/elf64_builder.scm` の L914-L921 にある上書きされた（デッドコードの）`elf64-set-s64-le!` を削除し、L1594 の定義（または両者の互換性確認の上で 1 つ）に統一する。
2. `elf64_builder.scm` の単独ロード境界を確認し、`elf64-str-starts-with?` を整理（SSOT 化または境界理由の明記）する。
3. `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr` を実行して PASS を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `elf64-set-s64-le!` の重複定義（L914-L921 のデッドコード）を削除し、L1594 の定義に統一済み
- [x] `elf64-str-starts-with?` は単独連結テスト境界（`mk/test_runtime.mk:848` の `test_jit_buffer_runner.scm` で `helpers.scm` 非依存）のため維持
- [x] `make verify_zero_gauche`、`make lint_sexpr`（545 ファイル）、`make test_lint_sexpr`（27/27）が PASS すること
