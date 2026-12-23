---
ID: 1206
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Eliminate Duplicate Definitions Shadowing `src/core/helpers.scm` (ID: 1206)

## 1. 概要 / Summary
`src/core/helpers.scm` に既に存在する関数が、他のコンパイラ・バックエンド・ドライバモジュール内で同名再定義（シャドウイング／完全コピペ）されている。確認済みの完全一致重複：
- `display-stderr` / `newline-stderr`: [helpers.scm](../../src/core/helpers.scm#L932-L936) と [pass_manager.scm](../../src/core/pass_manager.scm#L1215-L1219) が完全一致（`pass_manager.scm` は常に `helpers.scm` の後にロードされる）。
- `string-starts-with?`: [helpers.scm](../../src/core/helpers.scm#L26-L36) と [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm#L317-L327) が完全一致（単独テスト連結の有無を実装時に確認）。
- その他候補（実装時に境界確認）: `equal?` (`jit.scm:18`), `builtin-library-name?` (`010_library.scm:20`), `find-included-file` (`010_library.scm:223`)

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [closed/1000-1499/1203-deduplicate-driver-and-wasm-utility-helpers.md](closed/1000-1499/1203-deduplicate-driver-and-wasm-utility-helpers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [helpers.scm](../../src/core/helpers.scm)
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] [jit.scm](../../src/driver/jit.scm)
- [ ] [010_library.scm](../../src/frontends/scheme/010_library.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1206-deduplicate-helpers-shadowing`

1. `src/core/pass_manager.scm` から完全一致重複の `display-stderr` / `newline-stderr` を削除し、`src/core/helpers.scm` を SSOT として参照させる。
2. `src/backends/x86_64/144a_x86_assembler.scm` が単独ロード（`helpers.scm` なし）されるかを確認し、不要であれば `string-starts-with?` の重複定義を削除する。
3. `jit.scm` (`equal?`)・`010_library.scm` (`builtin-library-name?`, `find-included-file`) の差異・単独利用境界を確認し、安全なもののみ整理する。
4. `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr` を実行して PASS を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `pass_manager.scm` の `display-stderr` / `newline-stderr` 重複定義を削除済み（`src/core/helpers.scm` を SSOT 化）
- [x] 単独利用境界を確認済み（`144a_x86_assembler.scm` の `string-starts-with?` は `mk/test_runtime.mk:848` の単独連結テスト用として維持）
- [x] `make verify_zero_gauche`、`make lint_sexpr`（545 ファイル）、`make test_lint_sexpr`（27/27）が PASS すること
