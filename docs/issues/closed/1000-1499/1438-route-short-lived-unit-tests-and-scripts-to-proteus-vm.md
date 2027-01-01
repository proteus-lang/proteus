---
ID: 1438
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] 短命・小規模スクリプト／単体テストの `bin/proteus-vm` 優先ルーティングによる起動高速化 (ID: 1438)

## 1. 概要 / Summary
現在の [Makefile](../../../../Makefile) では `bin/proteus` が存在すると `RUN_PROTEUS_SCRIPT = ./bin/proteus`（tiered モード）が選択されていた。しかし短命・小規模スクリプトや単体テストでは tiered / CNG の昇格コンパイル・準備コストが回収できず、起動が最速の `bin/proteus-vm` より遅くなるため、ワークロード特性に応じて `RUN_PROTEUS_VM` / `RUN_PROTEUS_CNG` を分離した。

### 実測ベースライン（中央値）

| ワークロード | `gosh` | `bin/proteus` (tiered) | `bin/proteus` (`--mode=cng`) | `bin/proteus-vm` | 改善倍率 |
|---|---:|---:|---:|---:|---|
| 最小スクリプト起動 `(display "ok\n")` | 84.4 ms | 11.5 ms | 24.7 ms | **7.7 ms** | `gosh` 比 **11.0x** / tiered 比 1.5x |
| `test_lint_sexpr` (29 件) | 106.8 ms | 169.1 ms | 334.3 ms | **42.6 ms** | `gosh` 比 **2.5x** / tiered 比 **4.0x** |

### 最終実測結果（Make ターゲット経由、`tests/compiler/test_vm_script_routing.sh` 検証後）

| ターゲット | 変更前 (`bin/proteus` tiered) | 変更後 | 高速化倍率 | 割り当てマクロ | 結果 |
|---|---:|---:|---:|---|---|
| `test_lint_sexpr` | 184.1 ms | **40.7 ms** | **4.52x** | `RUN_PROTEUS_VM` | PASS |
| `test_verify_module_headers` | 170.5 ms | **73.0 ms** | **2.34x** | `RUN_PROTEUS_VM` | PASS |
| `test_verify_md_links` | — | **57.6 ms** | — | `RUN_PROTEUS_VM` | PASS |
| `test_gen_stdlib_bundle` | 46.9 ms | **58.1 ms** (※lint 込) | — | `RUN_PROTEUS_VM` | PASS |
| `test_gen_lib_registry` | 95.1 ms | **108.1 ms** (※lint 込) | — | `RUN_PROTEUS_VM` | PASS |
| `test_verify_r7rs_traceability` | — | **249.1 ms** (※AOT CLI 込) | — | `RUN_PROTEUS_VM` | PASS |
| `test_verify_regression` | 219.2 ms | **431.0 ms** (※CLI レポート込) | — | `RUN_PROTEUS_VM` | PASS (73/73) |
| `test_verify_sha256_and_verifiers` | 499.5 ms | **74.1 ms** (`.ucng` warm) | **6.74x** | `RUN_PROTEUS_CNG` | PASS (36/36) |

※ 単体スクリプト実測では `test_gen_stdlib_bundle`: 46.9 → **11.6 ms (4.06x)**、`test_gen_lib_registry`: 95.1 → **69.7 ms (1.36x)**、`test_verify_regression`: 219.2 → **112.2 ms (1.95x)**。また `test_verify_sha256_and_verifiers` は不足していた `-l scripts/gen_playground_r7rs_samples_core.scm` プリロードを補完した上で `RUN_PROTEUS_CNG`（whole-module + `.ucng`）化し **499.5 ms → 74.1 ms (6.74x)** を達成した。

---

## 2. 設計・アーキテクチャ / Runner Macro Separation & Fallbacks
- `RUN_PROTEUS_VM` / `RUN_PROTEUS_VM_DEP`:
  - `HOST_NATIVE_X86_64 = 1` かつ `FULL_BOOTSTRAP != 1` かつ `$(wildcard bin/proteus-vm)` 非空の場合に `./bin/proteus-vm` を選択する（循環依存回避のためハード依存なし）。
  - `bin/proteus-vm` 不在で `bin/proteus` が存在する場合は `./bin/proteus` へフォールバック。
  - 両方不在で `USE_NATIVE_BOOT = 1` なら `bin/proteus-vm` を依存指定、それ以外（非 x86-64 / `FULL_BOOTSTRAP=1`）は `$(RUN_SCHEME)` へフォールバック。
- `RUN_PROTEUS_CNG` / `RUN_PROTEUS_CNG_DEP`:
  - `USE_CNG_TOOLS = 1`（Issue #1437）の場合に `./bin/proteus --mode=cng --cng-whole-module --ucng-cache $(UCNG_TOOLS_CACHE)` を選択する。
  - それ以外は `$(RUN_PROTEUS_SCRIPT)` へフォールバック。
- `RUN_PROTEUS_SCRIPT` / `RUN_PROTEUS_SCRIPT_DEP`:
  - 後方互換性のため既存定義を維持。

---

## 3. トレーサビリティ / Traceability
- 関連資料:
  - 関連 Issue: [1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md](1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md)
  - 関連 Issue: [1437-consolidate-aot-verify-gen-tools-onto-proteus-cng-ucng-cache.md](1437-consolidate-aot-verify-gen-tools-onto-proteus-cng-ucng-cache.md)
  - [Makefile](../../../../Makefile)
  - [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
  - [mk/test_runtime.mk](../../../../mk/test_runtime.mk)
  - [mk/bench.mk](../../../../mk/bench.mk)
  - [scripts/proteus_build_core.scm](../../../../scripts/proteus_build_core.scm)

---

## 4. 変更ファイル / Changed Files
- [x] [Makefile](../../../../Makefile)（`RUN_PROTEUS_VM` / `RUN_PROTEUS_VM_DEP`、`RUN_PROTEUS_CNG` / `RUN_PROTEUS_CNG_DEP` 定義）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)（`test_lint_sexpr`, `test_verify_module_headers`, `test_verify_md_links`, `test_gen_stdlib_bundle`, `test_gen_lib_registry` → `RUN_PROTEUS_VM`、`test_verify_sha256_and_verifiers` → `RUN_PROTEUS_CNG` ＋ `-l scripts/gen_playground_r7rs_samples_core.scm` 補完）
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk)（`test_verify_r7rs_traceability` → `RUN_PROTEUS_VM`）
- [x] [mk/bench.mk](../../../../mk/bench.mk)（`test_verify_regression` → `RUN_PROTEUS_VM`）
- [x] [scripts/proteus_build_core.scm](../../../../scripts/proteus_build_core.scm)（`pb-cmd-pre-commit` 内の `test_lint_sexpr` / `test_verify_module_headers` で `./bin/proteus-vm` を優先）
- [x] [tests/compiler/test_vm_script_routing.sh](../../../../tests/compiler/test_vm_script_routing.sh)（新規 E2E テスト：ルーティング・`FULL_BOOTSTRAP=1` 安全性・7 ターゲット実行検証）

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `RUN_PROTEUS_VM` / `RUN_PROTEUS_CNG` の役割分離が `Makefile`、`mk/test_compiler.mk`、`mk/test_runtime.mk`、`mk/bench.mk`、`scripts/proteus_build_core.scm` に導入されている。
- [x] ルーティング対象の短命単体テスト群がすべて `bin/proteus-vm` 経由で PASS し、`test_verify_sha256_and_verifiers` も `RUN_PROTEUS_CNG` 経由で PASS した（実測記録済み）。
- [x] `FULL_BOOTSTRAP=1` および非 x86-64 環境向けフォールバック経路が維持されている。
- [x] `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression`、および `tests/compiler/test_vm_script_routing.sh` がすべて 100% PASS した。
