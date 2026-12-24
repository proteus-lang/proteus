---
ID: 1216
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-24
---

# [FEAT/ENH] 新規 SRFI 21 テスト・コア 10 モジュール・Wasm E2E 群およびスタブパリティチェッカーの CI / 品質ゲート編入 (ID: 1216)

## 1. 概要 / Summary

#1204〜#1215 の一連の作業で追加されたテスト・検証ツール・新規コア/SRFI モジュールが自動化ゲートから孤立しており、回帰を構造的に検知できていない。本 Issue では事前調査・実測結果に基づき、これらを `Makefile` / `mk/*.mk` / `.githooks/pre-commit` / `.github/workflows/ci.yml` へ漏れなく編入する。

### 事前調査で確認済みの孤立インベントリ（現 HEAD 実測）

1. **未参照の新規 SRFI テスト 21 本**（`tests/srfi/test_srfi_*.scm`）
   - 対象: `35`, `88`, `89`, `139`, `166`, `178`, `179`, `188`, `190`, `196`, `209`, `210`, `212`, `213`, `216`, `217`, `222`, `223`, `224`, `225`, `228`
   - 現状: `mk/test_runtime.mk`・`TEST_PARALLEL_TARGETS`・`.github/workflows/ci.yml` のいずれからも未参照（全 67 本中 46 本のみ登録済み）。
   - 実測済み互換性:
     - 6 インタプリタ経路（`./bin/proteus`・`./bin/proteus --no-jit`・`./bin/proteus --mode=eval`・`./bin/proteus-cng`・`./bin/proteus-cng -X frozen-modules=off`・`./bin/proteus-vm`）で **21/21 PASS**（合計 ~3.4 s）。
     - AOT ELF（`./build/proteus-modular --target=elf`）で **21/21 PASS**（合計 ~17 s）。
2. **`lint_sexpr` 監視外ファイル 61 本**
   - 新規 `lib/core/*.scm` **10 本**: `bisect`, `comparator_srfi228`, `compound`, `condition`, `dictionary`, `enum`, `fxmapping`, `iset`, `range`, `sicp`
   - 新規 `lib/srfi/**/*.sld` **27 本**: `35`, `88`, `89`, `139`, `166`, `166/{base,color,columnar,pretty,show,unicode}`, `178`, `179`, `188`, `190`, `196`, `209`, `210`, `212`, `213`, `216`, `217`, `222`, `223`, `224`, `225`, `228`
   - 新規 `tests/srfi/test_srfi_*.scm` **21 本**
   - Wasm ドライバ **3 本**: `src/driver/wasm_compiler_stubs.scm`, `src/driver/wasm_compiler_main.scm`, `src/driver/vm_wasm_main.scm`
   - 実測済み互換性: 全 61 本 `./build/lint_sexpr` rc=0（`PASS`）。編入後の監視対象合計は `552 -> 613` ファイルとなる。
   - Issue #1218 との役割分担: 本 Issue では既存リスト形式へ上記 61 本を明示追加して即時監視化し、`$(wildcard ...)` による自動収集リファクタリングおよびパッケージ配置ポリシー統一は [1218-unify-srfi-library-packaging-policy-and-lint-discovery.md](../../1218-unify-srfi-library-packaging-policy-and-lint-discovery.md) 側で実施する。
3. **Wasm E2E 5 ターゲット・Playground E2E・スタブパリティチェッカー**
   - `Makefile` の `.PHONY` 漏れ: `test_wasm_linker_gc_sections_e2e`, `test_wasm_pipeline_parity_e2e`, `wasm-stdlib`
   - `scripts/verify_wasm_stubs_parity.py`（実測 0.25 s、17 stubs + 10 slim passes 検証済み）: Make ターゲット未定義、`.githooks/pre-commit`・`make test_fast`・`TEST_PREBUILD_TARGETS`・`.github/workflows/ci.yml` のいずれにも未編入。
   - `.github/workflows/ci.yml` 未編入の E2E 群:
     - `test_wasm_via_c_runtime_e2e`（`bin/proteus`, `node`, `clang` を使用 — #1193 の negative case で `clang --target=wasm32-unknown-unknown` を呼び出す）
     - `test_proteus_vm_wasm_e2e`（`wasm-vm`, `node`）
     - `test_proteus_compiler_wasm_e2e`（`wasm-compiler`, `node`, `site/playground-assets`）
     - `test_wasm_linker_gc_sections_e2e`（`bin/proteus`, `wasm-stdlib`, `wasm-ld`, `node`）
     - `test_wasm_pipeline_parity_e2e`（`bin/proteus`, `wasm-stdlib`, `wasm-compiler`, `wasm-ld`, `node`, `python3`）
     - `test_playground_site_e2e`（`bin/proteus`, `node`, `python3`, `site/playground-assets`）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [1204-align-wasm-slim-compile-pipeline-and-feature-gate-stubs.md](1204-align-wasm-slim-compile-pipeline-and-feature-gate-stubs.md)
  - [1215-rebuild-wasm-artifacts-and-verify-playground-parity-after-srfi-updates.md](1215-rebuild-wasm-artifacts-and-verify-playground-parity-after-srfi-updates.md)
  - [1218-unify-srfi-library-packaging-policy-and-lint-discovery.md](../../1218-unify-srfi-library-packaging-policy-and-lint-discovery.md)
  - [ci.yml](../../../../.github/workflows/ci.yml)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [Makefile](../../../../Makefile)
- [x] [test_runtime.mk](../../../../mk/test_runtime.mk)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [test_suites.mk](../../../../mk/test_suites.mk)
- [x] [pre-commit](../../../../.githooks/pre-commit)
- [x] [ci.yml](../../../../.github/workflows/ci.yml)
- [x] [verify_wasm_stubs_parity.py](../../../../scripts/verify_wasm_stubs_parity.py)（読取・動作検証のみ、無変更で PASS）

---

## 4. セキュリティ・リスク分析 / Security & Risk Analysis

1. **CI 依存パッケージのサプライチェーン衛生**
   - `test_wasm_via_c_runtime_e2e` / `test_wasm_linker_gc_sections_e2e` / `test_wasm_pipeline_parity_e2e` 実行に必要な `clang` および `lld`（`wasm-ld`）は Ubuntu 24.04 公式 `apt` リポジトリからのみ導入する。
   - `node` は `ubuntu-24.04` ランナー標準同梱の有無を `command -v node` で確認し、未導入時のみ公式 `apt`（`nodejs`）で補完する（サードパーティ PPA や `curl | sh` の新規追加は禁止）。
2. **Fail-Closed な Wasm セキュリティ回帰検査の CI 常時化**
   - 以下のセキュリティ不変条件が PR / push ごとに自動検証されるようになる:
     - 4-import ホワイトリスト（`proteus_host_{write,read,clock_ns,io}` のみ許可、未知 import 拒否）
     - VFS / `manifest.json` における CWE-22 パストラバーサル拒否
     - CWE-20 / CWE-400 境界・サイズ・fuel 制限ガード
     - GitHub Pages Playground の厳格 CSP（`verify_pages_site.py` + 負例 8 件）
     - `wasm_compiler_stubs.scm` のシグネチャ・アリティ一致（`verify_wasm_stubs_parity.py`）
3. **実行時間・リソース枯渇リスク**
   - AOT ELF 化した 21 SRFI テストバイナリには `timeout 15` を付与し、ハングによる CI タイムアウトを防止する。
   - CI では `make -j4 test_srfi_extended` で並列実行し、既存テスト時間を最小限に抑える。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1216-wire-srfi-tests-wasm-e2e-and-parity-checks-into-ci`

1. **`mk/test_runtime.mk`**:
   - 再利用可能なマクロ `RUN_SRFI_IMPORT_TEST` を追加する（引数: `$(1)` ターゲット名, `$(2)` テストファイルパス）。
   - 前提 `$(COMPILER_DEP) bin/proteus bin/proteus-cng bin/proteus-vm build/proteus-modular` を持つ 21 ターゲットと集約ターゲット `test_srfi_extended` を定義する。
2. **`mk/test_compiler.mk`**:
   - `lint_sexpr` の検査対象に未監視 61 ファイルを追加する（`lib/core/*.scm` 10 本・`lib/srfi/**/*.sld` 27 本・`tests/srfi/test_srfi_*.scm` 21 本・Wasm ドライバ 3 本）。
   - `verify_wasm_stubs_parity` および集約ターゲット `test_wasm_e2e` を追加する。
3. **`mk/test_suites.mk`**:
   - `test_fast` Tier 1/3 と `TEST_PREBUILD_TARGETS` に `verify_wasm_stubs_parity` を追加し、`TEST_PARALLEL_TARGETS` に `$(SRFI_EXTENDED_TESTS)`（21 ターゲット）を追加する。
4. **`Makefile`**:
   - `.PHONY` に 21 個の `test_srfi_*`・`test_srfi_extended`・`verify_wasm_stubs_parity`・`wasm-stdlib`・`test_wasm_linker_gc_sections_e2e`・`test_wasm_pipeline_parity_e2e`・`test_wasm_e2e` を追記する。
5. **`.githooks/pre-commit`**:
   - Gate 1/2 の `make` 呼び出しに `verify_wasm_stubs_parity` を追記する。
6. **`.github/workflows/ci.yml`**:
   - 依存導入に `clang lld` と `node` フォールバックを追加、静的ゲートに `verify_wasm_stubs_parity` を追加、`make -j4 test_srfi_extended` および `make test_wasm_e2e` ステップを追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 新規 SRFI 21 本のテストターゲット（6 インタプリタ経路 + AOT ELF、`timeout 15`）および `test_srfi_extended` が `mk/test_runtime.mk` に定義され、`TEST_PARALLEL_TARGETS` に全 21 件が編入されていること
- [x] 新規 `lib/core/*.scm` 10 本・`lib/srfi/**/*.sld` 27 本・`tests/srfi/test_srfi_*.scm` 21 本・Wasm ドライバ 3 本（計 61 本）が `mk/test_compiler.mk` の `lint_sexpr` 検査対象に追加され、合計 **613 ファイル以上** が `PASS` すること
- [x] `verify_wasm_stubs_parity` ターゲットが `mk/test_compiler.mk` / `Makefile` `.PHONY` / `mk/test_suites.mk`（`test_fast` & `TEST_PREBUILD_TARGETS`） / `.githooks/pre-commit` / `.github/workflows/ci.yml` に編入されていること
- [x] `test_wasm_linker_gc_sections_e2e`・`test_wasm_pipeline_parity_e2e`・`wasm-stdlib`・`test_wasm_e2e` が `Makefile` `.PHONY` に登録され、`test_wasm_e2e` および `test_srfi_extended` が `.github/workflows/ci.yml` に組み込まれていること
- [x] `.github/workflows/ci.yml` の YAML 構文が妥当であり（`python3 -c 'import yaml; yaml.safe_load(open(".github/workflows/ci.yml"))'`）、公式 `apt` 以外の未検証インストール源が追加されていないこと
- [x] 以下がすべて PASS すること:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity`
  - `make -j4 test_srfi_extended`
  - `make test_wasm_e2e`
  - `make test_fast`
  - `bash .githooks/pre-commit`

---

## 7. 検証結果 / Verification Results
- `.github/workflows/ci.yml` YAML 構文検証: `YAML OK: 12 steps`
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity`:
  - Zero Gauche dependency check: **PASS**
  - `lint_sexpr`: **613 file(s) (all balanced)**（+61 ファイル: `552 -> 613`）
  - `test_lint_sexpr`: **27/27 PASS**
  - `test_r7rs_traceability`: **100% PASS**（195 `.sld`・84 `lib/core/*.scm`）
  - `verify_wasm_stubs_parity`: **17 stubs + 10 slim pipeline passes PASS**
- `make -j4 test_srfi_extended`: **21/21 PASS**（6 インタプリタ経路 + AOT ELF、所要 **10 s**、並列レースなし）
- `make test_wasm_e2e`: **PASS**（所要 **1m29s**: `verify_wasm_stubs_parity` + `test_wasm_via_c_runtime_e2e` 6/6 + `test_proteus_vm_wasm_e2e` 8/8 + `test_proteus_compiler_wasm_e2e` 8/8 + `test_wasm_linker_gc_sections_e2e` 7/7 + `test_wasm_pipeline_parity_e2e` 4/4 [`hof=539.75 ms < 750 ms`] + `test_playground_site_e2e` 4/4 [HTTP 200×17]）
- `make test_fast`: **PASS**（所要 **1m34s**: `check_scheme_no_diff` 0 diff lines [baseline=`2f34104`]、C99 PCH 18/18、runtime 27/27、in-memory 6/6）
- `python3 scripts/verify_public_claims.py --check`: **PASS**
- `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML / 4 JS / 10 required assets）
- `bash .githooks/pre-commit`: **PASS**（`613` files + `verify_wasm_stubs_parity` 17/17 + 10/10）
