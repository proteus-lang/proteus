---
ID: 1309
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-27
---

# [FEAT/ENH] バックエンド出力デッドコード除去（--dce-output）Phase 2: C99 ランタイムヘッダ（160a）および x86-64 / AArch64 アセンブリスタブ（140e/150c）の細粒度 Tree-Shaking 横展開 (ID: 1309)

## 1. 概要 / Summary
[Issue #1308](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)（Phase 1）で導入した Layer A（共通 LIR 到達可能性 DCE パス [`135_lir_dce.scm`](../../../../src/lir/135_lir_dce.scm)）・Layer B（R7RS Scheme 細粒度ランタイム SSOT Tree-Shaking）・CLI オプション（`--dce-output` / `--no-dce-output`）・Playground トグル（`#!dce=<0|1>`）の後続として、細粒度ランタイム補助関数／スタブの依存グラフ Tree-Shaking を以下 3 バックエンドへ横展開した。

- **Portable C99 バックエンド**: [`160a_c_runtime_header.scm`](../../../../src/backends/c/160a_c_runtime_header.scm) / [`160_backend_c.scm`](../../../../src/backends/c/160_backend_c.scm)
- **x86-64 アセンブリバックエンド**: [`140e_x86_runtime_stubs.scm`](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) / [`140_backend_x86_64.scm`](../../../../src/backends/x86_64/140_backend_x86_64.scm)（[`141_backend_x86_gc.scm`](../../../../src/backends/x86_64/141_backend_x86_gc.scm)・[`142_backend_x86_freestanding.scm`](../../../../src/backends/x86_64/142_backend_x86_freestanding.scm) は既存 `.section .text.<sym>` 分割を無改変再利用）
- **AArch64 アセンブリバックエンド**: [`150c_aarch64_runtime_stubs.scm`](../../../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm) / [`150b_aarch64_emit.scm`](../../../../src/backends/aarch64/150b_aarch64_emit.scm) / [`150_backend_aarch64.scm`](../../../../src/backends/aarch64/150_backend_aarch64.scm)

共通エンジンを [`backend_driver.scm`](../../../../src/backends/common/backend_driver.scm) に集約し、[`proteus-codegen-preview.wasm`](../../../../site/playground-assets/proteus-codegen-preview.wasm)（`7,481,418 B` / `7.13 MiB < 7.50 MiB`, `imports=4`）を再同期したことで、CLI（`proteus`, `proteus-cc`）および Browser Playground 全 5 ターゲットで `--dce-output` / `#!dce=1` が有効化された。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1308 (Phase 1: 共通 LIR 到達可能性 DCE ＆ R7RS Scheme ランタイム Tree-Shaking)](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1273 (Backend Phase B1: 共通ドライバ・並列コピー・データ／スタブ SSOT 抽出)](./1273-backend-b1-extract-shared-common-driver-parallel-copy-and-data-stubs.md)
  - [Issue #1274 (Backend Phase B2: Portable C バックエンド 4 分割)](./1274-backend-b2-modularize-portable-c-backend-meta-clauses-and-ubsan-diff.md)
  - [Issue #1275 (Backend Phase B3: AArch64 L_asm 5 分割パイプライン化)](./1275-backend-b3-aarch64-structured-l-asm-pipeline-c99-opcodes-and-peephole.md)
  - [Issue #1303 (`proteus-codegen-preview.wasm` サイズダイエット＆同期)](./1303-wasm-codegen-preview-size-diet-and-site-resync.md)

---

## 3. セキュリティ・脅威モデル・制約 / Security, Threat Model & Constraints
- **CWE-94 (Fail-Closed)**: `top-asm` 句または関数内 `%inline-asm` が存在する場合、および x86-64 / AArch64 で `(module-mode?)`・`(cng-jit-slab-mode?)`・`(emit-host-exports?)` が有効な場合は Tree-Shaking をスキップし全ランタイムヘッダ／スタブを保持。
- **CWE-119 / CWE-190 / CWE-758**: UB 安全ヘルパー・Wasm-via-C / `c-lib` エクスポート・リンカ合成シンボル（`__start_*` / `__stop_*`）・`.note.GNU-stack`・`*strings*`・`*static-constants*`・switch ジャンプテーブル・`*top-level-vars*`・`*top-level-fns*` を厳密保持。
- **CWE-400 & 自己ホスティング制約**: 線形 `O(N)` C/GAS 識別子スキャナ、純粋関数型 LVN 安全 BFS（`(let bfs ((q init-q)) ...)`）、リスト蓄積＋`reverse`（`open-output-string` + `write-char` 不使用）、`(get-emit-line-sink)` / `(set-emit-line-sink! ...)` + `guard`（`with-emit-line-sink` 不使用）。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/backends/common/backend_driver.scm](../../../../src/backends/common/backend_driver.scm)
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm) & [src/core/c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [src/backends/c/160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) & [src/backends/c/160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)
- [x] [src/backends/x86_64/140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) & [src/backends/x86_64/140_backend_x86_64.scm](../../../../src/backends/x86_64/140_backend_x86_64.scm)
- [x] [src/backends/aarch64/150c_aarch64_runtime_stubs.scm](../../../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm), [src/backends/aarch64/150b_aarch64_emit.scm](../../../../src/backends/aarch64/150b_aarch64_emit.scm) & [src/backends/aarch64/150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)
- [x] [site/playground-assets/proteus-codegen-preview.wasm](../../../../site/playground-assets/proteus-codegen-preview.wasm) & [site/playground-assets/manifest.json](../../../../site/playground-assets/manifest.json)
- [x] [tests/backend/test_backend_dce_phase2.sh](../../../../tests/backend/test_backend_dce_phase2.sh)
- [x] [tests/backend/test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)

---

## 5. 実測結果・検証サマリー / Verification Summary
Target Branch: `feat/1309-backend-output-dce-phase2-c99-and-asm`

| 対象 | OFF サイズ | ON (`--dce-output` / `#!dce=1`) | 削減率 | 検証 |
| --- | ---: | ---: | ---: | --- |
| C99 Scheme `fib(10)` (CLI) | `45,500 B` | `23,150 B` | **`-49.1%`** | GCC & Clang `-Wall -Wextra -Werror -fsanitize=undefined` (`55`) |
| C99 `c-tu` `fib(10)` (`proteus-cc --target=c -S`) | `39,279 B` | `5,539 B` | **`-85.9%`** | GCC `-Wall -Wextra -Werror -fsanitize=undefined` (exit `55`) |
| x86-64 Scheme `fib(10)` (CLI) | `113,127 B` | `31,679 B` | **`-72.0%`** | ELF (`55`), `PROTEUS_GC_STATS=1`, alloc+GC & I/O parity |
| AArch64 Scheme `fib(10)` (CLI) | `21,784 B` | `7,724 B` | **`-64.5%`** | `qemu-aarch64` (exit `55`), I/O & alloc+GC parity |
| Playground Wasm `#!dce=1` `c` | `45,452 B` | `22,971 B` | **`-49.5%`** | `proteus-codegen-preview.wasm` |
| Playground Wasm `#!dce=1` `x86-64` | `110,485 B` | `30,105 B` | **`-72.8%`** | `proteus-codegen-preview.wasm` |
| Playground Wasm `#!dce=1` `aarch64` | `19,203 B` | `6,205 B` | **`-67.7%`** | `proteus-codegen-preview.wasm` |

- `make test_backend_dce_phase2`: **`59/59 PASS`**（Fail-Closed `--module-name` / `(!emit-host-exports #t)` / `__asm__`・`--no-dce-output` バイト一致・`c-lib` `-shared -fPIC -Werror` 含む）
- `make test_backend_dce_phase1`: **`62/62 PASS`**
- `make test_proteus_codegen_preview_wasm_e2e`: **全 7 グループ PASS**（`7,481,418 B` / `7.13 MiB < 7.50 MiB`, `imports=4`）
- `make test_playground_site_e2e`: **全 4 グループ PASS**（DOM `209/209`, HTTP 200 × `25`）
- `make test_c` & `UBSAN=1 make test_c`: **PASS**
- `make test_c_ubsan_diff`: **`28/28 + 6/6 PASS`**
- `make test_c_lib_ffi_e2e`: **`6/6 PASS`** / `make test_wasm_via_c_e2e`: **`5/5 PASS`** (`4,476 B`, `0 imports`)
- `make test_aarch64`: **`80/80 PASS`** / `make test_aarch64_b3`: **`38/38 PASS`** / `make test_aarch64_qemu`: **PASS**
- `make test_backend_5way_diff`: **PASS** / `make test_backend_common_shared`: **`51/51 PASS`** / `make test_backend_opcode_conformance`: **`9/9 + 3/3 PASS`**
- `make check_scheme_no_diff`: **`0 diff`** (`baseline=ce9110b`)
- `JOBS=2 ./bootstrap.sh`: **`stage2-modular == stage3-modular`**（SHA-256 `18eb97e953425b62535691f85f57f697b34976fd1a842c3890a6c963e8417b6e`、`bin/proteus-boot` `12,264,480 B`、新規 `SAST-SELFHOST-*` 警告 `0`）
- `make verify_wasm_stubs_parity` (`21/30/3 + 11`), `verify_zero_gauche`, `lint_sexpr` (`699`), `test_lint_sexpr` (`27`), `test_r7rs_traceability` (`200 .sld` / `86 .scm`), `test_verify_regression` (`73/73`), `verify_public_claims.py --sync`, `bash .githooks/pre-commit`: **全 PASS**

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make check_scheme_no_diff` が 0 diff であること（`--dce-output` OFF 不変保証）
- [x] `make test_backend_dce_phase2` および `make test_backend_dce_phase1` が全件 PASS すること（C99 `c-tu` `-70%+` / Scheme C99 `-45%+` / x86-64 `-65%+` / AArch64 `-50%+`、GCC `-Werror`・UBSan・x86-64 ELF 実行・`qemu-aarch64`・Fail-Closed 負例を含む）
- [x] 既存バックエンド回帰ゲートが全件 PASS すること（`test_c`, `UBSAN=1 make test_c`, `test_c_ubsan_diff`, `test_c_lib_ffi_e2e`, `test_wasm_via_c_e2e`, `test_aarch64`, `test_aarch64_b3`, `test_aarch64_qemu`, `test_backend_5way_diff`, `test_backend_common_shared`, `test_backend_opcode_conformance`）
- [x] Playground Wasm ゲートが PASS すること（`test_proteus_codegen_preview_wasm_e2e` `< 7.50 MiB` / `imports=4` / 全 5 ターゲット `#!dce=1`, `test_playground_site_e2e`, `verify_wasm_stubs_parity`）
- [x] 必須コア品質ゲートが全件 PASS すること（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `JOBS=2 ./bootstrap.sh` `stage2 == stage3`, `make -j2 jit cng vm proteus-cc`）
