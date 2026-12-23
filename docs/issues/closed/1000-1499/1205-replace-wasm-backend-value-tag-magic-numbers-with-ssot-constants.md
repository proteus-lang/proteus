---
ID: 1205
種別: Feature
優先度: Low
ステータス: Closed
---

# [FEAT/ENH] Replace Wasm Backend Value-Tag Magic Numbers with SSOT Constants (ID: 1205)

## 1. 概要 / Summary
`src/backends/wasm/170_backend_wasm.scm` および `src/backends/wasm/170b_wasm_isel.scm` 内の各コード生成関数に、Proteus Scheme の即値・ヒープタグ定数がマジックナンバーとして直接埋め込まれている。
調査で確認された主なマジックナンバー：
- `#t`: `111` (`170_backend_wasm.scm` L264/304/320/341/1044/1320, `170b_wasm_isel.scm` L1087)
- `#f`: `47` (`170_backend_wasm.scm` L1035/1041/1321/1422, `170b_wasm_isel.scm` L749/780/1088)
- `EOF`: `79` (`170_backend_wasm.scm` L374/405)
- `void`: `31` (`170_backend_wasm.scm` L2901/2902)
- `char` 即値タグ: `14` (`170_backend_wasm.scm` L360/382/418)
- `string` ヒープタグ: `3` (`170_backend_wasm.scm` L313, `170b_wasm_isel.scm` L1328)

これらを `src/backends/wasm/170a_wasm_stackifier.scm`（または既存の値表現 SSOT）の定数定義に集約し、両バックエンドから参照するように改善する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [closed/1000-1499/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md](closed/1000-1499/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md)
  - [closed/1000-1499/1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md](closed/1000-1499/1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [170a_wasm_stackifier.scm](../../src/backends/wasm/170a_wasm_stackifier.scm)（Wasm 共通定数定義）
- [ ] [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)（マジックナンバー置換）
- [ ] [170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm)（マジックナンバー置換）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1205-wasm-value-tag-ssot-constants`

1. `src/backends/wasm/170a_wasm_stackifier.scm` に以下の Wasm 値表現タグ定数を定義する（または既存の値表現 SSOT 定数から導出する）:
   - `*wasm-val-true*` (`111`)
   - `*wasm-val-false*` (`47`)
   - `*wasm-val-eof*` (`79`)
   - `*wasm-val-void*` (`31`)
   - `*wasm-tag-char*` (`14`)
   - `*wasm-tag-string*` (`3`)
2. `src/backends/wasm/170_backend_wasm.scm` 内の `%wasm-emit-i64-const!` のマジックナンバー（`111`, `47`, `79`, `31`, `14`, `3`）を上記定数参照へ置換する（ビットマスクや syscall 番号 `nr == 3` 等は対象外）。
3. `src/backends/wasm/170b_wasm_isel.scm` 内の `%wasm-emit-i64-const!` のマジックナンバー（`111`, `47`, `3`）を上記定数参照へ置換する。
4. 既存の `verify_zero_gauche`、`lint_sexpr`、`test_lint_sexpr`、`./bootstrap.sh`、`test_wasm_js_e2e`、`test_wasm_native_e2e`、`test_wasm_linker_gc_sections_e2e` を実行して出力互換性を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `170a_wasm_stackifier.scm` に `*wasm-val-true*`/`*wasm-val-false*`/`*wasm-val-eof*`/`*wasm-val-void*`/`*wasm-tag-char*`/`*wasm-tag-string*` を定義し、`170_backend_wasm.scm`（18 箇所）・`170b_wasm_isel.scm`（5 箇所）の計 23 箇所を置換済み
- [x] `grep` で対象ファイルの値タグ即値（`111`, `47`, `79`, `31`, `14`）の直書きが残っていないことを確認済み
- [x] `make verify_zero_gauche`、`make lint_sexpr`（545 ファイル）、`make test_lint_sexpr`（27/27）が PASS すること
