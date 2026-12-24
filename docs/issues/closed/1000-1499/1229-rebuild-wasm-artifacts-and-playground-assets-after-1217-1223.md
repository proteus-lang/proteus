---
ID: 1229
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-24
---

# [FEAT/ENH] #1217〜#1233 の変更を反映した Wasm32 成果物・Playground アセット再ビルドとパリティ検証 (ID: 1229)

## 1. 概要 / Summary
前回の Wasm32 成果物ビルド（[Issue #1215](1215-rebuild-wasm-artifacts-and-verify-playground-parity-after-srfi-updates.md)）以降に導入された `#1217`・`#1218`・`#1220`〜`#1223`・`#1228`・`#1230`〜`#1233`（`HEAD`: `2b75747`）の変更を、ゼロ外部ツールチェーン（`PATH=/nonexistent`）下での `build/proteus_stdlib.wasm.o` / `build/proteus-vm.wasm` / `build/proteus-compiler.wasm` および `site/playground-assets/` 全成果物へ反映し、Wasm32 実行系および Browser Playground の E2E パリティを検証した。

### 再ビルド検証中に発見・同時修正した 2 件の不具合／肥大化
1. **`src/backends/wasm/170b_wasm_isel.scm`（`%dispatch-consumer`、#1232 由来）**:
   - 重複残置されていた旧行 7 箇所（`*wasm-g-values-count*` 二重プッシュ、`i64.const 0`、`i32.sub`、呼出後リセット）を除去し `WebAssembly.validate` を回復。
   - 64 値クランプのオペコード誤記（`#x57` `i64.le_s` → `#x56` `i64.gt_u`）を修正し、`vc <= 64` が `64` へ誤クランプされて `proteus-vm.wasm` 起動時エラー（`arity exceeded: 64`）および Wasm32 多値 `unreachable` となる不具合を解消。
2. **`src/frontends/scheme/028_desugar_bindings.scm`（`build-cl-rest-expr`、#1231 由来）**:
   - 12 引数拡張で `O(N^2)`（`78 cons`）ネスト `if` チェーンになっていた可変長リスト構築を、`O(N)`（`<= 12 cons`）線形逆順 `let` チェーンへスリム化（意味・Fail-Closed `> 12` 完全維持）。
   - `proteus-vm.wasm` **`3,422,376 B` → `3,235,243 B`（`-187,133 B`, `3.09 MiB <= 3.15 MiB`）**、`proteus-compiler.wasm` **`9,295,574 B` → `9,082,096 B`（`-213,478 B`, `8.66 MiB < 10 MiB`）**、`build/proteus_stdlib.wasm.o` **`2,232,723 B` → `2,092,957 B`（`-139,766 B`）**、`bin/proteus-boot` **`10,868,128 B` → `10,847,648 B`（`-20,480 B`）** へ大幅削減。

### バイナリサイズ比較（vs #1215）
| 成果物 | #1215 時点 | #1229 再ビルド後 | 差分 | 予算 / 制約 |
| :--- | ---: | ---: | ---: | :--- |
| `build/proteus_stdlib.wasm.o` | `2,022,619 B` | **`2,092,957 B`** | `+70,338 B` (`+3.48%`) | — |
| `proteus-vm.wasm` | `3,131,128 B` | **`3,235,243 B`** | `+104,115 B` (`+3.33%`) | `<= 3.15 MiB` (`3,303,014 B`) / 4 imports |
| `proteus-compiler.wasm` | `8,948,274 B` | **`9,082,096 B`** | `+133,822 B` (`+1.50%`) | `< 10 MiB` (`10,485,760 B`) / 4 imports |
| `rules_eval.wasm` | `85,739 B` | **`86,387 B`** | `+648 B` (`+0.76%`) | — |
| `mini_rules.wasm` | `6,684 B` | **`6,684 B`** | `0 B` | 4 imports |
| `discount_rules.wasm` | `5,955 B` | **`5,955 B`** | `0 B` | 0 imports |
| `proteus-vm.wat` | `1,474 B` | **`1,474 B`** | `0 B` | `<= 256 KiB` |
| `proteus-vm.lir.txt` | `76,568 B` | **`78,883 B`** | `+2,315 B` | `<= 128 KiB` |
| Playground `hof` コンパイル遅延 | `488.99 ms` | **`534.34 ms`** | `+45.35 ms` | `< 750 ms` |

---

## 2. トレーサビリティ / Traceability
- 前回ビルド記録: [1215-rebuild-wasm-artifacts-and-verify-playground-parity-after-srfi-updates.md](1215-rebuild-wasm-artifacts-and-verify-playground-parity-after-srfi-updates.md)
- 反映対象 Issue:
  - [#1216](1216-wire-new-srfi-tests-wasm-e2e-and-parity-checks-into-ci-and-gates.md)
  - [#1217](1217-register-21-new-srfis-in-cond-expand-features.md)
  - [#1218](1218-unify-srfi-library-packaging-policy-and-lint-discovery.md)
  - [#1220](1220-integrate-srfi-35-conditions-with-r7rs-exception-objects.md)
  - [#1221](1221-extend-srfi-128-default-comparator-for-new-srfi-types.md)
  - [#1222](1222-add-srfi-146-mapping-dto-adapters-to-srfi-225-dictionaries.md)
  - [#1223](1223-fix-aot-nested-variadic-internal-define-cont-call-arity.md)
  - [#1228](1228-simplify-playground-plan-a-clean-collapsible-ide.md)
  - [#1230](1230-fix-scheme-file-open-input-file-export-mismatch-in-cng-aot.md)
  - [#1231](1231-fix-cng-aot-variadic-7plus-args-arg7-overwrite.md)
  - [#1232](1232-extend-runtime-values-out-of-line-abi-beyond-4-values.md)
  - [#1233](1233-fix-aot-cng-bytevector-literal-and-define-enum-toplevel.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm) — `%dispatch-consumer` 重複行 7 箇所削除＋`#x57` → `#x56` (`i64.gt_u`) 修正
- [x] [028_desugar_bindings.scm](../../../../src/frontends/scheme/028_desugar_bindings.scm) — `build-cl-rest-expr` を `O(N)` 線形逆順 `let` チェーンへスリム化
- [x] [manifest.json](../../../../site/playground-assets/manifest.json)
- [x] [proteus-vm.wasm](../../../../site/playground-assets/proteus-vm.wasm)
- [x] [proteus-compiler.wasm](../../../../site/playground-assets/proteus-compiler.wasm)
- [x] [proteus-vm.wat](../../../../site/playground-assets/proteus-vm.wat)
- [x] [proteus-vm.lir.txt](../../../../site/playground-assets/proteus-vm.lir.txt)
- [x] [rules_eval.wasm](../../../../site/playground-assets/rules_eval.wasm)
- [x] [rules_eval.wat](../../../../site/playground-assets/rules_eval.wat)
- [x] [test_proteus_vm_wasm_e2e.sh](../../../../tests/backend/test_proteus_vm_wasm_e2e.sh) — Group 9 追加（`#1217`/`#1230`/`#1231`/`#1232`/`#1233`）
- [x] [test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh) — Group `[9/9]` 追加（`#1223`/`#1231`/`#1232`/`#1233`）
- [x] `bin/proteus-boot` および公開ハッシュ台帳 4 ファイル（`README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`）
- [x] [sources.mk](../../../../mk/sources.mk)・[build.mk](../../../../mk/build.mk)・[build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)・[verify_wasm_stubs_parity.py](../../../../scripts/verify_wasm_stubs_parity.py)・[verify_pages_site.py](../../../../scripts/verify_pages_site.py)（確認・実行、無変更）

---

## 4. セキュリティ・品質・予算リスク評価 / Security, Quality & Budget Risk Analysis
- **ゼロ外部ツールチェーン & 決定論ビルド**: `PATH=/nonexistent` 下で全 Wasm32 成果物をクリーン再ビルドし、`--wasm-ld --gc-sections` の 2 回リンク SHA-256 完全一致（`e6a5adeb7620c9b4cb41ba7adfbdf6bbdfe8e622f85c34a19629f20691816400`）を確認。
- **サンドボックス・インポートホワイトリスト**: `proteus-vm.wasm` / `proteus-compiler.wasm` は 4 ホストインポート、`discount_rules.wasm` は 0 インポートを維持。Fuel 上限・128 MiB ヒープ上限・VFS パストラバーサル拒否（`#1230` `file-error?` 捕捉含む）を検証。
- **CWE-787 / Wasm32 多値ディスパッチ実実行検証**: `#1232` 修正および今回の `#x56` 修正後、`proteus-compiler.wasm` でコンパイルした 5/8 値＋ネスト 5 値 `call-with-values` を Node V8 で実実行検証し PASS。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1229-rebuild-wasm-artifacts-after-1217-1223`

1. `src/backends/wasm/170b_wasm_isel.scm`（重複行削除＋`#x56` 修正）と `src/frontends/scheme/028_desugar_bindings.scm`（`build-cl-rest-expr` 線形化）。
2. `./bootstrap.sh`・ネイティブ再ビルド・`sync_public_claims`・`verify_public_claims`。
3. `PATH=/nonexistent` クリーン Wasm32 再ビルド・`scripts/build_playground_assets.sh` 同期・サイズ予算確認。
4. `test_proteus_vm_wasm_e2e.sh` Group 9 および `test_proteus_compiler_wasm_e2e.sh` Group `[9/9]` 追加。
5. 全 Wasm / Playground / ネイティブ回帰 / 静的品質ゲート検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `python3 scripts/verify_wasm_stubs_parity.py` が PASS し、クリーン状態からの `make wasm-stdlib wasm-vm wasm-compiler` および `bash scripts/build_playground_assets.sh` が成功すること
- [x] `cmp -s build/proteus-vm.wasm site/playground-assets/proteus-vm.wasm` および `cmp -s build/proteus-compiler.wasm site/playground-assets/proteus-compiler.wasm` が一致し、`manifest.json` の全サイズ・imports 表記が同期されていること
- [x] サイズ・インポート・プレビュー予算（`proteus-vm.wasm <= 3.15 MiB` / 4 imports、`proteus-compiler.wasm < 10 MiB` / 4 imports、`discount_rules.wasm` / 0 imports、`wat <= 256 KiB`、`lir <= 128 KiB`、`hof < 750 ms`）をすべて満たし、`#1215` 比差分を記録すること
- [x] `test_proteus_vm_wasm_e2e` Group 9（`#1217`/`#1230`/`#1231`/`#1232`/`#1233`）および `test_proteus_compiler_wasm_e2e` Group `[9/9]`（`#1223`/`#1231`/`#1232`/`#1233`）がすべて PASS すること
- [x] `test_wasm_e2e`・`test_wasm_js_e2e`・`test_wasm_native_e2e`・`verify_pages`・`verify_public_claims`・`test_r7rs_aot`・`test_srfi_225`・`test_c`・`check_scheme_no_diff`（0 diff）・`test_fast`・`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results
- `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`、全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` + 最終 ELF ビット完全一致）
- `bin/proteus-boot`: SHA-256 `37a3b9a35f15e9781e6782335221eb56b89ace0880b623f8710b49f32d081fac` / `10,847,648 B`
- `make sync_public_claims && make verify_public_claims`: **PASS**
- `make wasm-stdlib wasm-vm wasm-compiler && bash scripts/build_playground_assets.sh`: **PASS**（`site/playground-assets/` `14M`、`cmp -s` VM/Compiler 完全一致）
- `make test_wasm_e2e`: **PASS**
  - `verify_wasm_stubs_parity`: 17/17 スタブ, 10/10 パス
  - `test_wasm_via_c_runtime_e2e`: **6/6 PASS**
  - `test_proteus_vm_wasm_e2e`: **9/9 PASS**（Group 9 `#1217`/`#1230`/`#1231`/`#1232`/`#1233` PASS）
  - `test_proteus_compiler_wasm_e2e`: **9/9 PASS**（全 10 スニペット 1:1 パリティ + Group `[9/9]` `#1223`/`#1231`/`#1232`/`#1233` PASS）
  - `test_wasm_linker_gc_sections_e2e`: **7/7 PASS**（CLI `hof` **`120.6 ms`** vs **`1,827.5 ms`** = **`15.15×`**、SHA-256 `e6a5adeb...`）
  - `test_wasm_pipeline_parity_e2e`: **4/4 PASS**（`hof` **`534.34 ms < 750 ms`**）
  - `test_playground_site_e2e`: **4/4 PASS**（DOM ID `170/170`, 22 tip keys, HTTP 200 × 17）
- `make test_wasm_js_e2e` / `make test_wasm_native_e2e`: 各 **4/4 PASS**
- `make verify_pages`: **PASS**（3 HTML, 4 JS, 10 assets, playground manifest）
- `make test_r7rs_aot`: **`923/923` PASS** + `test_r7rs_aot_regressions.scm` Sections 11–15 **PASS**
- `make test_srfi_225`: **PASS**（6 経路 + AOT ELF）
- `make test_c`: **`143/143` PASS**（`-Werror`）
- `make check_scheme_no_diff`: **0 diff lines**（`baseline=2b75747`）
- `make test_fast`: **PASS**（`test_all_passes` **`1091/1091`** [Pass 130 `55/55`]、`test_passes` **`159/159`**、`pure-scheme-runtime` `27/27`、in-memory pipeline `6/6`）
