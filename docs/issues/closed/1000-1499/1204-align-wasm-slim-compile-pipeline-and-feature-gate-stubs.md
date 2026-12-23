---
ID: 1204
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] Align Wasm Slim Compile Pipeline and Feature-Gate Stubs with Core Compiler (ID: 1204)

## 1. 概要 / Summary
`src/backends/wasm/170d_wasm_pipeline.scm` の `wasm-pipeline-slim-compile-to-lir` はパス呼び出し列をハードコードしており、フルコンパイラ側のパス構成変更と乖離しやすい構造になっている。また、`src/driver/wasm_compiler_stubs.scm` の feature-gate スタブ群（`proof-*`, `ctfe-env-lookup`, `verifier-*`, `get-cfa-*`, `unboxed-*` 等 19 定義）も本体モジュール側とシグネチャを手動同期する必要がある。

これらについて、Slim パイプラインと本体シグネチャの整合性を自動検証できる仕組みを整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [closed/1000-1499/1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md](closed/1000-1499/1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md)
  - [closed/1000-1499/1200-extract-shared-export-abi-and-desugar-boxing-helpers.md](closed/1000-1499/1200-extract-shared-export-abi-and-desugar-boxing-helpers.md)
  - [closed/1000-1499/1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md](closed/1000-1499/1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)
- [ ] [wasm_compiler_stubs.scm](../../src/driver/wasm_compiler_stubs.scm)
- [ ] [wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm)
- [ ] [tests/](../../tests/)（静的整合性チェック追加先）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1204-align-wasm-slim-pipeline-and-stubs`

1. `src/driver/wasm_compiler_stubs.scm` の全関数スタブについて、対応する本体定義のシグネチャ（引数数・関数名）と一致しているかを検査する静的チェックスクリプトまたは既存テストへのアサーションを追加する。
2. `src/backends/wasm/170d_wasm_pipeline.scm` の `wasm-pipeline-slim-compile-to-lir` におけるパス列（11 パス）が本体コンパイラのパス定義と整合していることを検証可能にする。
3. `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、および追加した整合性チェックを実行して PASS を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `wasm_compiler_stubs.scm` の全 17 関数スタブが本体シグネチャ（arity）と一致していることを [verify_wasm_stubs_parity.py](../../scripts/verify_wasm_stubs_parity.py) で自動検証済み
- [x] `wasm-pipeline-slim-compile-to-lir` の 10 パスが本体定義に実在することを同スクリプトで自動検証済み
- [x] `make verify_zero_gauche`、`make lint_sexpr`（545 ファイル）、`make test_lint_sexpr`（27/27）が PASS すること
