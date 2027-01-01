---
ID: 1336
種別: Feature
優先度: P1 (High)
カテゴリ: Backend / Wasm / Export
ステータス: Closed
完了日: 2027-01-01
---

# [FEAT/ENH] Wasm Component Model (WIT) 輸出サポート（--target=wasm-component・export_abi.scm からの .wit 自動生成） (ID: 1336)

## 1. 概要 / Summary
現在、Proteus は 0-import 決定論的 Wasm32 コアモジュール輸出（`--target=wasm` / `--target=wasm-via-c` / `--target=wasm-js-via-c`、Issue [#1325](./1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md) / [#1418](./1418-unify-target-wasm-to-native-scheme-backend-and-builtin-wasm-ld.md)）と C ABI / 多言語バインディング輸出（[export_abi.scm](../../../../src/backends/common/export_abi.scm)・[export_bindings.scm](../../../../src/backends/common/export_bindings.scm)）を備えていたが、Wasm エコシステムの標準相互運用規格である **Wasm Component Model（Preview 2 / WIT: WebAssembly Interface Types）** に未対応だった。

本 Issue では、`--target=wasm-component`（および `--wit-package=<ns>:<pkg>[@<ver>]`）を追加し、以下を外部ツール非依存（ホストに `wasm-tools` / `wasmtime` がない環境でも完結）で出力できるように実装した：

1. `.wit` インターフェース定義（[export_abi.scm](../../../../src/backends/common/export_abi.scm) / [export_bindings.scm](../../../../src/backends/common/export_bindings.scm) メタデータを SSOT として決定論的生成）
2. Canonical ABI 線形メモリブリッジ（`cabi_realloc`）
3. Component Model バイナリ（`.component.wasm`：マジックヘッダ `\x00asm\x0d\x00\x01\x00` で検証済み 0-import コア Wasm32 モジュールと `proteus-wit` カスタムセクションをラップ）

なお、ホストに `wasm-tools` / `wasmtime` が存在する場合はオプション検証として自動連携する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [export_abi.scm](../../../../src/backends/common/export_abi.scm)
  - [export_bindings.scm](../../../../src/backends/common/export_bindings.scm)
  - [export_attestation.scm](../../../../src/backends/common/export_attestation.scm)
  - [wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm)
  - [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
  - [192_backend_wasm_component.scm](../../../../src/backends/wasm/192_backend_wasm_component.scm)
  - [driver.scm](../../../../src/driver/driver.scm)
  - [test_wasm_component_export.sh](../../../../tests/backend/test_wasm_component_export.sh)
- 関連 Issue:
  - [Issue #1325 (Mode 2 共有ランタイム API ＆ ネイティブ --target=obj 輸出)](./1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)
  - [Issue #1327 (export_abi.scm SSOT からの多言語型付きバインディング自動生成)](./1327-export-abi-typed-bindings-generator-python-rust-go-cpp.md)
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1418 (`--target=wasm` のネイティブ Scheme Wasm バックエンド一本化)](./1418-unify-target-wasm-to-native-scheme-backend-and-builtin-wasm-ld.md)
  - [Issue #1337 (Export 層クロスバックエンド差分オラクル)](../../1337-export-layer-cross-backend-differential-oracle.md)

---

## 3. 実装内容 / Implementation Summary
- **Branch**: `feat/1336-wasm-component-model-wit-export`
- **[192_backend_wasm_component.scm](../../../../src/backends/wasm/192_backend_wasm_component.scm)**（新規・`BACKEND_MULTI_TOOLS_PASSES` 配置で Wasm ブラウザ予算 `+0 B`・自己完結 Pure-Scheme サブセット準拠）:
  - CWE-20/22/94 検証（`wasm-component-valid-package?`、`wasm-component-kebab-ident` 予約語エスケープ・正規化後衝突検出、`wasm-component-validate-specs!`）
  - 決定論的 WIT エミッタ（`emit-wasm-component-wit-string`：`i64 -> s64`, `i32 -> s32`, `f64 -> f64`, `bool -> bool`, `bytes`/`bytes-slice`/`bytes-out -> list<u8>`, `string -> string`, `status-i32 -> result<list<u8>, export-error>`）
  - 内蔵 WIT 構文・構造セルフ検証器（`wasm-component-verify-wit`：`->` アロー考慮括弧整合・重複宣言・制御文字検査）
  - `SAST-WASM-001-IMPORT-LEAK` 0-import 検証器（`wasm-component-verify-zero-imports`：`memory` / `cabi_realloc` エクスポート必須確認含む）
  - 内蔵 Pure-Scheme Component Model バイナリエンコーダ（`wasm-component-encode-binary`：`\x00asm\x0d\x00\x01\x00` + section `0x01` コアモジュール + `proteus-wit` カスタムセクション）および `wasm-component-extract-core-module`
- **[170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)**:
  - `%wasm-build-cabi-realloc-body` を追加し、`lib-mode?` 2 箇所で `cabi_realloc(old_ptr, old_size, align, new_size) -> ptr` をエクスポート（2 の冪・正数 align 検査、16 MiB CWE-400 上限、`new_size == 0` で `align` 返却、`_wasm_alloc` OOM 時 `unreachable` trap）
- **[driver.scm](../../../../src/driver/driver.scm)**:
  - `--wit-package <pkg>` / `--wit-package=<pkg>` オプションと `--target=wasm-component` ターゲットを配線し、早期 CWE-20/22/94 検証、`.component.wasm`・`.wit`・証跡出力を統合
- **[export_attestation.scm](../../../../src/backends/common/export_attestation.scm)**:
  - `%ea-is-wasm-component?`・`%ea-component-extract-core` を追加し、オフライン証跡検証 `wasm32-component`（0-import・全エクスポートシンボル一致）に対応
- **ビルド構成**:
  - [mk/sources.mk](../../../../mk/sources.mk)・[scripts/build_manifest.sexp](../../../../scripts/build_manifest.sexp)（ドリフト 0 件）・[module_header.scm](../../../../src/core/module_header.scm)・[mk/test_compiler.mk](../../../../mk/test_compiler.mk)（`test_wasm_component_export`）を更新
- **テスト**:
  - [test_wasm_component_export.sh](../../../../tests/backend/test_wasm_component_export.sh)（新規 5 グループ：`build/tests/test_wasm_component_export/` 隔離）

---

## 4. 検証結果 / Verification Results
- `make test_wasm_component_export`: **PASS**（5/5 グループ）
  - `.component.wasm` (`6,112 B`) + `.wit` + `discount.proteus-attestation.json` 生成・`wasm32-component` 検証 PASS（`exports=3, imports=0`, `sha256=9cc97237ff6ef4b677557992aff45c4951569ba416450c45b928d83f5248dea8`）
  - 2 回連続ビルドで `.component.wasm` / `.wit` バイト完全一致
  - Node.js コアモジュール抽出・0 imports・`cabi_realloc`（`new_size==0`、8/16B アライメント、非 2 の冪 trap、>16 MiB trap）・`discount_eval_discount` / `discount_checksum_bytes` / `discount_echo_bytes` / `FUEL_EXHAUSTED` と `bin/proteus-vm` 完全一致
  - `wasm-tools` 不在環境で安全スキップ確認
  - 負系 Fail-Closed テスト（CWE-20/94 不正 `--wit-package`、CWE-22 `../` 出力、合成非空 import に対する `SAST-WASM-001-IMPORT-LEAK`、予約語 `x-package` ＆ `foo_bar`/`foo-bar` 衝突検出）全 PASS
- フル 3 段階 `./bootstrap.sh` + `make -j4 jit cng vm`: **PASS**
  - Stage 0a Self-SAST: `0 violation(s)`
  - Stage 0b Proof Contracts / 0-Byte Erasure: PASS
  - Stage 0c Self-DAST & 4-Way Oracle: PASS
  - 全 18 モジュール + `proteus_kernel_stdlib` + 最終 ELF 不動点 `stage2-modular == stage3-modular`（`bin/proteus-boot` SHA-256: `73751720f8f0b91cd06ed14425cd7a951b05659688de351b5f5b25c988a8776f`, `15,729,616 B`）
- `make sync_public_claims` + `bash .githooks/pre-commit`: **PASS**（`lint_sexpr` 798 ファイル 29/29 単体 PASS、`verify_zero_gauche` PASS、`verify_module_headers` 17/17、R7RS トレーサビリティ 202 `.sld` + 86 `.scm`、`test_lint_dockerfile` 11/11、Wasm stub 署名一致、Public claims PASS、Markdown link audit 119 ファイル 0 エラー、Pages static 検証 PASS）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff lines across 2 Scheme suites）
- `make test_export_attestation`: **PASS**（6/6 グループ）
- `make test_wasm_via_c_e2e`: **PASS**（5/5 グループ、`5,680 B`, 0 imports）
- `make test_verify_regression`: **PASS**（73/73 assertions）
- `make verify_md_links`: **PASS**（0 errors）

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `--target=wasm-component`（および `--wit-package=<ns>:<pkg>[@<ver>]`）で決定論的な `.wit` と `.component.wasm`（マジック `\x00asm\x0d\x00\x01\x00`）が生成され、2 回連続ビルドでバイト完全一致する
- [x] `examples/export/discount_rules.scm` の内包コア Wasm32 モジュールを `/usr/bin/node` で実行し、全テストケースの結果が `<lir-vm>` 参照実行と完全一致する
- [x] `cabi_realloc` がアライメント・サイズ上限（CWE-400）を検査し、期待どおりメモリを返すことがテストで確認される
- [x] `SAST-WASM-001-IMPORT-LEAK` 準拠（内包コアモジュールの host import が 0 件であり、非空 import 注入時に Fail-Closed で拒否される）
- [x] CWE-20 / CWE-22 / CWE-94 負系テスト（パストラバーサル、不正 `--wit-package`、シェルメタ文字、予約語衝突）がすべて Fail-Closed で拒否される
- [x] `wasm-tools` / `wasmtime` が利用可能な環境では追加検証が自動実行され、不在環境ではエラーにならずスキップされる
- [x] `make test_wasm_component_export`、`bash .githooks/pre-commit`（`verify_zero_gauche`・`lint_sexpr` 含む）、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`./bootstrap.sh`（3 段階不動点 `stage2 == stage3`）、`make -j4 jit cng vm`、`make verify_md_links` がすべて PASS する
