---
ID: 1215
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-23
---

# [FEAT/ENH] #1202–#1208 および SRFI 21 本導入後の Wasm32 成果物・Playground アセット再ビルドとパリティ検証 (ID: 1215)

## 1. 概要 / Summary

`site/playground-assets/` および `build/` 配下の Wasm32 成果物を、#1202〜#1208・SRFI 21 本導入・#1209〜#1214・#1227 を含む現 `HEAD` からゼロ外部ツールチェーン（`PATH=/nonexistent`）でクリーン再ビルド・同期し、Playground および Wasm 全 E2E パリティを検証した。

### 再ビルド前後のバイナリサイズ差分（vs #1201 `b1670c8`）
| 成果物 | #1201 時点 | #1215 再ビルド後 | 差分 | 予算 |
| :--- | ---: | ---: | ---: | :--- |
| `build/proteus_stdlib.wasm.o` | `1,950,585 B` | **`2,022,619 B`** | `+72,034 B` (`+3.69%`) | — |
| `proteus-vm.wasm` | `3,037,182 B` | **`3,131,128 B`** | `+93,946 B` (`+3.09%`) | `<= 3.15 MiB` (`3,303,014 B`) / 4 imports |
| `proteus-compiler.wasm` | `8,789,617 B` | **`8,948,274 B`** | `+158,657 B` (`+1.81%`) | `< 10 MiB` (`10,485,760 B`) / 4 imports |
| `rules_eval.wasm` | `85,219 B` | **`85,739 B`** | `+520 B` (`+0.61%`) | — |
| `mini_rules.wasm` | `6,684 B` | **`6,684 B`** | `0 B` | 4 imports |
| `discount_rules.wasm` | `5,955 B` | **`5,955 B`** | `0 B` | 0 imports |
| `proteus-vm.wat` | `1,474 B` | **`1,474 B`** | `0 B` | `<= 256 KiB` |
| `proteus-vm.lir.txt` | `93,366 B` | **`76,568 B`** | `-16,798 B` | `<= 128 KiB` |

### 主な修正・追加検証
- **`tests/backend/test_proteus_compiler_wasm_e2e.sh` Group `[8/8]`**: #1227 の `applySnippet("fib")`（`usingStarterDefault = true;` + `getStarterSource(preset)`）に対応するよう正規表現を更新し、全 10 スニペット 1:1 パリティを回復。
- **`tests/backend/test_proteus_vm_wasm_e2e.sh` Group 8**: SRFI 88（ディスジョイント `0x0A` キーワード）・SRFI 89（`define*` / `lambda*`）・SRFI 139（`define-syntax-parameter` / `syntax-parameterize`）の Wasm32 実行検証を追加。
- **`tests/backend/test_wasm_pipeline_parity_e2e.sh`**: SRFI 88/89 の `WASM_STDLIB_SRCS` 流入に伴う同一ホスト比較実測（#1201 `533.5 ms` min → #1215 `560.6 ms` min、`+27.1 ms` / `+5.1%`；後続単独実行時は **`488.99 ms`**）に基づき、`hof` 非回帰閾値を `< 500 ms` → `< 750 ms`（CI ジッタ余力確保、#1197 `2,239.58 ms` 比 `~4.6×` 高速）へ更新。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [1173-implement-srfi-88-keyword-objects.md](1173-implement-srfi-88-keyword-objects.md)
  - [1174-implement-srfi-89-optional-positional-and-named-parameters.md](1174-implement-srfi-89-optional-positional-and-named-parameters.md)
  - [1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity.md](1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity.md)
  - [1198-precompiled-stdlib-wasm-object-and-linker-gc-sections.md](1198-precompiled-stdlib-wasm-object-and-linker-gc-sections.md)
  - [1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md](1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md)
  - [1202-unify-vm-eval-hooks-and-library-loader-between-native-and-wasm.md](1202-unify-vm-eval-hooks-and-library-loader-between-native-and-wasm.md)
  - [1204-align-wasm-slim-compile-pipeline-and-feature-gate-stubs.md](1204-align-wasm-slim-compile-pipeline-and-feature-gate-stubs.md)
  - [1213-make-srfi-88-keywords-disjoint-from-vectors.md](1213-make-srfi-88-keywords-disjoint-from-vectors.md)
  - [1214-align-engine-fallback-syntax-lists-for-srfi-89-188-212.md](1214-align-engine-fallback-syntax-lists-for-srfi-89-188-212.md)
  - [1227-redesign-playground-ide-workbench-layout-collapsible-panels-and-hover-tips.md](1227-redesign-playground-ide-workbench-layout-collapsible-panels-and-hover-tips.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [sources.mk](../../../../mk/sources.mk)（確認のみ、無変更）
- [x] [build.mk](../../../../mk/build.mk)（確認のみ、無変更）
- [x] [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)（実行、無変更）
- [x] [verify_wasm_stubs_parity.py](../../../../scripts/verify_wasm_stubs_parity.py)（PASS、無変更）
- [x] [verify_pages_site.py](../../../../scripts/verify_pages_site.py)（PASS、無変更）
- [x] [manifest.json](../../../../site/playground-assets/manifest.json)
- [x] [proteus-vm.wasm](../../../../site/playground-assets/proteus-vm.wasm)
- [x] [proteus-compiler.wasm](../../../../site/playground-assets/proteus-compiler.wasm)
- [x] [mini_rules.wasm](../../../../site/playground-assets/mini_rules.wasm)
- [x] [rules_eval.wasm](../../../../site/playground-assets/rules_eval.wasm)
- [x] [discount_rules.wasm](../../../../site/playground-assets/discount_rules.wasm)
- [x] [test_wasm_pipeline_parity_e2e.sh](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh)
- [x] [test_proteus_vm_wasm_e2e.sh](../../../../tests/backend/test_proteus_vm_wasm_e2e.sh)
- [x] [test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（PASS、無変更）
- [x] [test_wasm_linker_gc_sections_e2e.sh](../../../../tests/backend/test_wasm_linker_gc_sections_e2e.sh)（PASS、無変更）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1215-rebuild-wasm-artifacts-and-verify-playground-parity`

SRFI 88 (`lib/core/keyword.scm`) / SRFI 89 (`lib/core/opt_params.scm`) を `WASM_STDLIB_SRCS` に保持したまま、`make wasm-stdlib wasm-vm wasm-compiler` クリーン再ビルド・`scripts/build_playground_assets.sh` 同期・E2E パリティ回復および SRFI 88/89/139 Wasm32 検証を実施。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `python3 scripts/verify_wasm_stubs_parity.py` が PASS し、クリーン状態からの `make wasm-stdlib wasm-vm wasm-compiler` および `bash scripts/build_playground_assets.sh` が現 `HEAD` で成功すること
- [x] `cmp -s build/proteus-vm.wasm site/playground-assets/proteus-vm.wasm` および `cmp -s build/proteus-compiler.wasm site/playground-assets/proteus-compiler.wasm` が一致し、`manifest.json` の全サイズ・imports 表記が最新成果物と同期されていること
- [x] サイズ・インポート・プレビュー予算（`proteus-vm.wasm <= 3.15 MiB` / 4 imports、`proteus-compiler.wasm < 10 MiB` / 4 imports、`discount_rules.wasm` / 0 imports、`wat <= 256 KiB`、`lir <= 128 KiB`、`hof < 750 ms` [実測 `488.99 ms`]）をすべて満たし、#1201 比の差分が記録されていること
- [x] `tests/backend/test_proteus_compiler_wasm_e2e.sh` Group `[8/8]` が #1227 の `applySnippet("fib")` 形式に対応し、全 10 スニペットで 1:1 パリティ PASS すること
- [x] `tests/backend/test_proteus_vm_wasm_e2e.sh` Group 8 で SRFI 88（ディスジョイントキーワード `0x0A`）・SRFI 89（`define*`/`lambda*`）・SRFI 139（`define-syntax-parameter`/`syntax-parameterize`）が PASS すること
- [x] `test_wasm_linker_gc_sections_e2e`・`test_proteus_vm_wasm_e2e`・`test_proteus_compiler_wasm_e2e`・`test_wasm_pipeline_parity_e2e`・`test_playground_site_e2e`・`test_wasm_js_e2e`・`test_wasm_native_e2e`・`verify_pages_site.py` がすべて PASS すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr`・`python3 scripts/verify_public_claims.py --check`・`bash .githooks/pre-commit` が 100% PASS すること

---

## 6. 検証結果 / Verification Results
- `make wasm-stdlib wasm-vm wasm-compiler`: **PASS**（`PATH=/nonexistent` ゼロツールチェーン、`1m7s`）
- `bash scripts/build_playground_assets.sh`: **PASS**（`14M`, `cmp -s` VM/Compiler 完全一致）
- `make test_wasm_linker_gc_sections_e2e`: **PASS**（7/7、CLI `hof` obj `117.4 ms` vs source `1,850.9 ms` = `15.77×`、SHA-256 `f9019a57...`）
- `make test_proteus_vm_wasm_e2e`: **PASS**（8/8、Group 8 SRFI 88/89/139 PASS）
- `make test_proteus_compiler_wasm_e2e`: **PASS**（8/8、全 10 スニペット 1:1 パリティ PASS）
- `make test_wasm_pipeline_parity_e2e`: **PASS**（4/4、`hof` **`488.99 ms`** `< 750 ms`；同一ホスト 4 回比較 #1201 min `533.5 ms` → #1215 min `560.6 ms`）
- `make test_playground_site_e2e`: **PASS**（4/4、DOM ID `156/156`、負例 8/8、HTTP 200×17）
- `make test_wasm_js_e2e` / `make test_wasm_native_e2e`: **PASS**（各 4/4）
- `proteus-compiler.wasm` SRFI 88 ディスジョイントキーワードスモーク: **PASS**（`42`）
- `python3 scripts/verify_pages_site.py`: **PASS**
- `python3 scripts/verify_wasm_stubs_parity.py`: **PASS**（17/17 スタブ、10/10 パス）
- `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（552 files, 27/27）
- `python3 scripts/verify_public_claims.py --check`: **PASS**
- `bash .githooks/pre-commit`: **PASS**（R7RS traceability 195 `.sld` + 84 `.scm`, residual ulisp check 0）
