---
ID: 1418
種別: Feature
優先度: Low
ステータス: Closed
---

# [FEAT/ENH] --target=wasm の C 経由（clang / 外部 wasm-ld）経路をネイティブ Scheme Wasm バックエンド＋内蔵 --wasm-ld へ一本化 (ID: 1418)

## 1. 概要 / Summary
ネイティブ Scheme Wasm バックエンド（`170_backend_wasm.scm` + `170d_wasm_pipeline.scm`）および内蔵リンカ（`wasm_linker.scm` / `--wasm-ld`）へ `-o <file>.wasm` および `--target=wasm-via-c` / `--target=wasm-js-via-c` を一本化し、既定 Wasm 輸出経路およびテストフィクスチャからの外部 `clang` / `wasm-ld` 依存を完全撤廃した。

解消した 4 箇所のギャップ＋パリティ補完:
1. **`.wasm` 拡張子推論の統一**（[`src/driver/driver.scm`](../../../../src/driver/driver.scm) + [`src/driver/jit.scm`](../../../../src/driver/jit.scm)）: `-o <file>.wasm`（`proteus build` / `proteus export` / `proteus`）をレガシー `'wasm-via-c` / ELF ではなくネイティブ `'wasm` へルーティング。
2. **レガシー `wasm-via-c` / `wasm-js-via-c` のネイティブ一本化 ＆ 外部 `wasm-ld` 撤廃**（[`src/driver/driver.scm`](../../../../src/driver/driver.scm)）: `--target=wasm-via-c` → `'wasm`、`--target=wasm-js-via-c` → `'wasm-js`（`gc-mode='hybrid` で `-ENOSYS (-38)` 維持、`--target=wasm-js` の bare trap 挙動も維持）、`%driver-find-wasm-ld` を削除し内蔵 `wasm_linker.scm` へ完全統一（差分調査用オプトイン `PROTEUS_WASM_BACKEND=c-legacy` のみ保持）。
3. **`--emit-bindings=...` 共通ヘルパ化 ＆ ネイティブ Wasm 分岐への配線**（[`src/driver/driver.scm`](../../../../src/driver/driver.scm)）: `%driver-maybe-emit-bindings!` を抽出し `(%driver-wasm-target? target)` 分岐へ配線（CWE-94 / CWE-22 検査含む）。
4. **ネイティブ Wasm での `(!emit-host-exports #t)` ＆ 埋込 VFS `fd=100`（`read`/`lseek`/`close`）パリティ補完**（[`src/backends/wasm/170_backend_wasm.scm`](../../../../src/backends/wasm/170_backend_wasm.scm)・[`src/backends/wasm/170b_wasm_isel.scm`](../../../../src/backends/wasm/170b_wasm_isel.scm)）。
5. **テストフィクスチャの `clang` 依存撤去 ＆ 統合ゼロ `clang` スイート新設**（[`tests/backend/test_wasm_via_c_runtime_e2e.sh`](../../../../tests/backend/test_wasm_via_c_runtime_e2e.sh)・[`tests/backend/test_wasm_unified_zero_clang.sh`](../../../../tests/backend/test_wasm_unified_zero_clang.sh)）。

---

## 2. トレーサビリティ / Traceability
- 関連ソース・テスト:
  - [src/driver/driver.scm](../../../../src/driver/driver.scm)
  - [src/driver/jit.scm](../../../../src/driver/jit.scm)
  - [src/driver/c_driver.scm](../../../../src/driver/c_driver.scm)
  - [src/backends/wasm/170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
  - [src/backends/wasm/170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)
  - [src/backends/wasm/170d_wasm_pipeline.scm](../../../../src/backends/wasm/170d_wasm_pipeline.scm)
  - [src/backends/wasm/170e_wasm_cps.scm](../../../../src/backends/wasm/170e_wasm_cps.scm)
  - [src/backends/common/wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm)
  - [src/backends/common/export_abi.scm](../../../../src/backends/common/export_abi.scm)
  - [tests/backend/test_wasm_unified_zero_clang.sh](../../../../tests/backend/test_wasm_unified_zero_clang.sh)
  - [tests/backend/test_wasm_via_c_e2e.sh](../../../../tests/backend/test_wasm_via_c_e2e.sh)
  - [tests/backend/test_wasm_via_c_runtime_e2e.sh](../../../../tests/backend/test_wasm_via_c_runtime_e2e.sh)
  - [tests/backend/test_wasm_native_e2e.sh](../../../../tests/backend/test_wasm_native_e2e.sh)
  - [tests/backend/test_wasm_js_e2e.sh](../../../../tests/backend/test_wasm_js_e2e.sh)
  - [tests/backend/test_wasm_linker_gc_sections_e2e.sh](../../../../tests/backend/test_wasm_linker_gc_sections_e2e.sh)
  - [tests/backend/test_export_attestation.sh](../../../../tests/backend/test_export_attestation.sh)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 既存ファイル（変更済み）
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm)
- [x] [src/backends/wasm/170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
- [x] [src/backends/wasm/170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)
- [x] [tests/backend/test_wasm_via_c_runtime_e2e.sh](../../../../tests/backend/test_wasm_via_c_runtime_e2e.sh)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [Makefile](../../../../Makefile)
- [x] `bin/proteus-boot`（3 段階ブートストラップ更新）＆ `sync_public_claims`（[`VERIFIED_MANIFEST.md`](../../../../benchmarks/VERIFIED_MANIFEST.md), [`README.md`](../../../../README.md), [`SECURITY.md`](../../../../SECURITY.md), [`site/index.html`](../../../../site/index.html)）

### 新規作成ファイル
- [x] [`tests/backend/test_wasm_unified_zero_clang.sh`](../../../../tests/backend/test_wasm_unified_zero_clang.sh)

---

## 4. セキュリティ脅威モデル・制約 / Security Threat Model & Architectural Constraints
- **非許可ホストインポートの Fail-Closed 拒否（CWE-284 / CWE-829）**: `standalone` 0 件、`wasm-js` 4 件ホワイトリスト（`env.proteus_host_{write,read,clock_ns,io}`）。
- **埋込 VFS・出力パス検証（CWE-22 / CWE-78 / CWE-94）**: `openat` の `..` 拒否、`-o` / `--emit-wat` / `--bindings-dir` / `--module-name` の検証維持。
- **外部ツール起動ゼロ（CWE-78 / CWE-494）**: `clang` / `wasm-ld` / `ld.lld` / `gcc` / `cc` / `ld` を遮断した `PATH` で全 Wasm 輸出が完走。
- **Wasm バイナリ予算・品質制約**: `proteus-codegen-preview.wasm = 7,641,542 B`（7.29 MiB < 7.5 MiB、余白 `+222,778 B`）、`proteus-compiler.wasm = 9,333,896 B`（8.90 MiB）、`verify_wasm_stubs_parity` PASS、Self-SAST 0 violations。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `clang`・外部 `wasm-ld`・`ld.lld`・`gcc`・`cc`・`ld` を `PATH` から遮断した状態で、`-o out.wasm`・`--target=wasm`・`--target=wasm-js`・`--target=wasm-via-c`・`--target=wasm-js-via-c`（`define-export`・Fuel 制限・`--emit-wat`・`--emit-attestation`・`--emit-bindings` 含む）がすべて PASS すること
- [x] 既存の Wasm 輸出 ABI（エクスポート関数シグネチャ・`<mod>_wasm_alloc`/`_wasm_reset`/`_ctx_*`・メモリ／戻り値規約・インポートホワイトリスト）と 100% 互換であること
- [x] `make test_wasm_unified_zero_clang`、`make test_wasm_via_c_e2e`、`make test_wasm_via_c_runtime_e2e`、`make test_wasm_native_e2e`、`make test_wasm_js_e2e`、`make test_wasm_linker_gc_sections_e2e`、`make test_export_attestation`、`make test_wasm_pipeline_parity_e2e` がすべて PASS すること
- [x] `verify_wasm_stubs_parity` PASS、Playground Wasm バイナリ予算内維持、Self-SAST 0 violations
- [x] `./bootstrap.sh`（3 段階不動点 `stage2 == stage3`）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）・`make test_verify_regression` がすべて PASS すること

---

## 6. 完了検証結果 / Verification Results (2026-12-31)
- `make test_wasm_unified_zero_clang`: **5/5 グループ PASS**（6 ツール遮断 `PATH` 下）
  - `[1/5]` `plain.wasm`（3,295 B, 0 imports）・`libdiscount.wasm`（5,562 B, `test_wasm.mjs` PASS）
  - `[2/5]` `--target=wasm` == `--target=wasm-via-c`（`.wasm`/`.wat`/`.h` 完全一致）・`wasm-js` trap vs `wasm-js-via-c` `-38 (-ENOSYS)`・`(!emit-host-exports #t)`（`count=139`）
  - `[3/5]` `--emit-bindings=python,rust,go,cpp` ＆ `--emit-attestation` PASS
  - `[4/5]` 3 回独立ビルド完全決定論一致
  - `[5/5]` CWE-22 パス拒否・`env.evil_import` Fail-Closed 拒否
- `make test_wasm_via_c_e2e`: **5/5 グループ PASS**
- `make test_wasm_via_c_runtime_e2e`: **6/6 グループ PASS**（ゼロ `clang` 合成 `evil_imp.o`、`gc_stress.wasm` 435,545 B < 512 KiB、VFS `fd=100` `openat`/`read`/`lseek`/`close`、`hexp_test` count=139、`exn_test` `77,78,15`、`syscall_fail` `-38`、`discount_rules.wasm` 5,562 B）
- `make test_wasm_native_e2e`: **4/4 グループ PASS**
- `make test_wasm_js_e2e`: **4/4 グループ PASS**
- `make test_wasm_linker_gc_sections_e2e`: **7/7 グループ PASS**
- `make test_export_attestation`: **6/6 グループ PASS**（`wasm-via-c` / `wasm` 同一 SHA-256 `070370d10093...`）
- `make test_wasm_pipeline_parity_e2e`: **4/4 グループ PASS**（`hof = 463.35 ms < 750 ms`）
- `make test_proteus_compiler_wasm_e2e`: **13/13 グループ PASS**（`9,333,896 B`, 8.90 MiB, imports=4）
- `make test_proteus_codegen_preview_wasm_e2e`: **8/8 グループ PASS**（`7,641,542 B`, 7.29 MiB < 7.5 MiB, headroom `+222,778 B` / 217.6 KiB, imports=4）
- フル 3 段階 `./bootstrap.sh`: PASS（`bin/proteus-boot` SHA-256 `ab5f39456d78cdc3a3acf4c9b01993b22f3e0e113a24f6cc2ab47c2dc46c4ab8`, `15,410,224 B`）
- `make sync_public_claims && make verify_public_claims`: PASS
- Self-SAST（`src/driver/driver.scm`, `src/backends/wasm/170_backend_wasm.scm`, `src/backends/wasm/170b_wasm_isel.scm`）: **0 violation(s)**
- `bash .githooks/pre-commit`: PASS（`lint_sexpr` 792 ファイル・29/29、MD リンク 122 ファイル 0 エラー、`verify_module_headers` 17/17、`lint_dockerfile` 11/11、`verify_wasm_stubs_parity` PASS、R7RS トレーサビリティ 100%、public claims、pages site、残留チェック）
- `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: **0 diff lines**）
- `make test_verify_regression`: **73 passed, 0 failed**
