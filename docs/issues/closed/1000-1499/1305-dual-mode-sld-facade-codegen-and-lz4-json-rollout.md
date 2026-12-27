---
ID: 1305
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-27
---

# [FEAT/ENH] Dual-Mode .sld ファサード自動生成（--scheme-lib-ctx-name ＆ gen_c_derived_sld.sh 拡張）と lz4/json への横展開 (ID: 1305)

## 1. 概要 / Summary
`#1292` で確立した Dual-Mode `cond-expand` 外部 `.sld` 規約（`proteus-native-ffi` 時は `import-c` による Native LTO、非対応時は Portable Scheme へフォールバック）において、以下 3 つの課題を **SSOT（Single Source of Truth）** 方針で一括解決した。

1. **手書きファサードの保守負荷と横展開の未完了**: 手書きだった [sha256.sld](../../../../lib/proteus/contrib/sha256.sld) を自動生成 Dual-Mode へ移行し、[lz4.sld](../../../../lib/proteus/contrib/lz4.sld)・[json.sld](../../../../lib/proteus/contrib/json.sld) もそれぞれ `portable.sld` 付き Dual-Mode `.sld` へ横展開した。
2. **コンテキスト API 名の衝突・手動リネーム**: `driver.scm` / `c_driver.scm` / `180d_scheme_lib.scm` に `--scheme-lib-ctx-name=<name>` を追加し、コンテキスト関数名の衝突と手動リネームを解消した。
3. **Native FFI における構造体ポインタ（`struct JsonStats *out`）の `bytevector` 受け渡し未対応**: `(callback #f)` 限定で `011_polyglot_ffi.scm` と `124b_lir_foreign_call.scm` に `'tagged-ptr-or-bv` を追加し、CWE-416 保護と誤タグ `FFI-TAG-001` 拒絶を維持したまま `struct JsonStats *out` の `bytevector` 受け渡しに対応した。

さらに E2E 検証中に発覚した **ポリグロット統合 ELF の `.L_cstr_*` 未出力** および **複数 C99 TU マージ時の関数ローカル `.L_c99_*` ラベル重複（19 件）** も修正し、`sha256` / `lz4` / `json` 全 3 ライブラリ同時リンク＋全 9 エンジン一致を達成した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI と Wasm Export Factory 設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1289 (Scheme バックエンド Phase S1.5: --target=scheme-lib とイディオマティックファサード)](./1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
  - [Issue #1290 (C 由来外部 .sld ライブラリ量産パイプラインパイロット)](./1290-c-derived-sld-library-factory-pilot-and-governance-gates.md)
  - [Issue #1291 (Polyglot F1/F2: define-foreign ＆ import-c 外部 .sld バインディング)](./1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md)
  - [Issue #1292 (Dual-Mode cond-expand 外部 .sld 規約と sha256 パイロット)](./1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)

---

## 3. セキュリティ・脅威モデル・制約 / Security, Threat Model & Constraints

| 脅威ベクトル / CWE | 対象 | 実装した防御策 / Fail-Closed 規約 |
| :--- | :--- | :--- |
| **CWE-20 / CWE-94**（S式インジェクション / CLI 入力検証） | `--scheme-lib-ctx-name`、`--scheme-lib-portable-lib`、`--scheme-lib-dual-header`、`--scheme-lib-dual-source` | `(%slib-validate-ctx-name! raw stem)` で `(%slib-valid-seg-str? raw)` を強制（違反時 `SCHEME-LIB-004`）。`--scheme-lib-portable-lib` は `(%slib-parse-lib-name! raw)`（`SCHEME-LIB-001` allowlist）で検証。 |
| **CWE-22**（パストラバーサル） | `--scheme-lib-dual-header` / `--scheme-lib-dual-source` / `gen_c_derived_sld.sh` | 非空・256 文字以下・先頭 `/` 禁止・`..` 要素禁止・`[A-Za-z0-9._/-]` 限定を強制（違反時 `SCHEME-LIB-005`）。シェル側でも兄弟ヘッダを `proteus_verify_safe_relpath` で検証し、`third_party/c_libs/<id>/` 配下であることを確認。 |
| **CWE-416**（GC Use-After-Free） | `011_polyglot_ffi.scm` / `124b_lir_foreign_call.scm` の `(ptr <Tag>)` マーシャリング | `bytevector` の受け入れは `(callback #f)` 時のみ限定。`(callback #t)` 時には生 `bytevector` を引き続き拒絶。誤タグ `#(%foreign-ptr TagB ...)` は引き続き `FFI-TAG-001` で Fail-Closed。 |
| **CWE-704 / CWE-125 / CWE-787**（型・境界エラー契約の一致） | 自動生成 Native ラッパー vs Portable 本体 | Native ラッパーは Portable と同一の引数型検査・`(buf, len)` 範囲検査・アリーナ境界検査を実施。`test_dual_mode_sld` にて Native/Portable/VM で 14/14 一致を実証。 |
| **CWE-400**（リソース枯渇 / 出力肥大化） | 生成 `.sld`・Native C 文字列読取 | Dual-Mode `<id>.sld` と `portable.sld` の双方を 4 MiB 上限ゲートで検査。アリーナ整数ポインタからの C 文字列読取は `min(avail, 65536)` で有界化。 |
| **CWE-494**（サプライチェーン完全性・Provenance） | `lz4_block.h` / `json_scan.h`、`manifest.tsv` | 既存 `.c` の SHA-256 ピン不変。`;;; Provenance:` と `;;; Header-Provenance:` に Source/Header 両 SHA-256 を記録。`manifest.tsv` は厳密に **14 列スキーマ**を維持。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [011_polyglot_ffi.scm](../../../../src/frontends/scheme/011_polyglot_ffi.scm)
- [x] [124b_lir_foreign_call.scm](../../../../src/lir/124b_lir_foreign_call.scm)
- [x] [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)（ポリグロット統合 ELF の `.L_cstr_*` 出力修正）
- [x] [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（`strings` 句トリガー追加）
- [x] [gen_c_derived_sld.sh](../../../../scripts/gen_c_derived_sld.sh)
- [x] [manifest.tsv](../../../../third_party/c_libs/manifest.tsv)
- [x] [lz4_block.h](../../../../third_party/c_libs/lz4/lz4_block.h)（新規：公開 C ヘッダ）
- [x] [json_scan.h](../../../../third_party/c_libs/json/json_scan.h)（新規：公開 C ヘッダ）
- [x] [sha256.sld](../../../../lib/proteus/contrib/sha256.sld)（手書き → 自動生成 Dual-Mode 置換）
- [x] [portable.sld](../../../../lib/proteus/contrib/sha256/portable.sld)（`--scheme-lib-ctx-name=sha256` 再生成）
- [x] [lz4.sld](../../../../lib/proteus/contrib/lz4.sld)（自動生成 Dual-Mode 化）
- [x] [portable.sld](../../../../lib/proteus/contrib/lz4/portable.sld)（新規：自動生成 Portable 本体）
- [x] [json.sld](../../../../lib/proteus/contrib/json.sld)（自動生成 Dual-Mode 化）
- [x] [portable.sld](../../../../lib/proteus/contrib/json/portable.sld)（新規：自動生成 Portable 本体）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_dual_mode_sld` の `lint_sexpr` 対象を 6 ファイルへ拡張）
- [x] [test_scheme_backend_s15.sh](../../../../tests/backend/test_scheme_backend_s15.sh)
- [x] [test_dual_mode_sld.sh](../../../../tests/backend/test_dual_mode_sld.sh)
- [x] [test_c_derived_sld_factory.sh](../../../../tests/backend/test_c_derived_sld_factory.sh)
- [x] [test_polyglot_f1_f2.sh](../../../../tests/backend/test_polyglot_f1_f2.sh)

---

## 5. 実装内容 / Implementation Summary
Target Branch: `feat/1305-dual-mode-sld-facade-codegen`

1. **`--scheme-lib-ctx-name=<name>` オプション追加**: [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm) / [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm) に追加し、`SCHEME-LIB-004` 検証および `ctx-stem` によるコンテキスト API 生成に対応。
2. **`(ptr <Tag>)` への `bytevector` マーシャリング対応（`(callback #f)` 限定）**: [011_polyglot_ffi.scm](../../../../src/frontends/scheme/011_polyglot_ffi.scm) と [124b_lir_foreign_call.scm](../../../../src/lir/124b_lir_foreign_call.scm) に `'tagged-ptr-or-bv` lowering を追加（`(callback #t)` の CWE-416 保護・誤タグ `FFI-TAG-001` 拒絶を保持）。
3. **SSOT Dual-Mode ファサード生成モード**: [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm) に `--scheme-lib-dual-header` / `--scheme-lib-dual-source` / `--scheme-lib-portable-lib`（`SCHEME-LIB-005` 検証）および Guile 3.0.9 互換分割 `cond-expand` 出力・LE 構造体 pack/unpack・有界 C 文字列読取・1:1 Portable 再エクスポートを追加。
4. **公開 C ヘッダ＆量産スクリプト拡張**: [lz4_block.h](../../../../third_party/c_libs/lz4/lz4_block.h)（`compress_bound`, `compress_block`, `decompress_block`）・[json_scan.h](../../../../third_party/c_libs/json/json_scan.h)（`struct JsonStats`: `valid`/`max-depth`/`object-keys`/`array-items`/`string-count`/`number-count`, `validate`, `inspect`, `find_int`, `find_string`）を追加。14 列 [manifest.tsv](../../../../third_party/c_libs/manifest.tsv) を更新し、[gen_c_derived_sld.sh](../../../../scripts/gen_c_derived_sld.sh) を Dual-Mode 自動生成＋5 ゲート検証＋`Header-Provenance`＋`--check-fresh` へ拡張。
5. **発見・修正したポリグロット複数 TU バグ**:
   - `emit-x86-polyglot-data-and-meta!`（[140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm)）および呼び出しガード（[140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)）が C99 `.L_cstr_*` 文字列リテラルを `.rodata` に出力していなかった問題を修正（純 Scheme 出力への差分ゼロ）。
   - `%c-drv-compile-polyglot-unified-inner`（[c_driver.scm](../../../../src/driver/c_driver.scm)）で複数 C TU を `c99-merge-lir-programs` 経由で統合し、`c99-rename-tu-local-labels` を追加して `lz4_block.c` と `json_scan.c` 間で衝突していた 19 個の `.L_c99_*` 関数ローカルラベルを解消。
6. **回帰テスト拡充**: 全 4 スイート（`test_dual_mode_sld`, `test_c_derived_sld_factory`, `test_scheme_backend_s15`, `test_polyglot_f1_f2`）に 3 ライブラリ・全エンジン一致・ELF 証跡・エラー契約一致・セキュリティ負例（`SCHEME-LIB-004/005`, `FFI-TAG-001`, CWE-416, `neg7`）を追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `scripts/gen_c_derived_sld.sh --offline --check-fresh` が `sha256` / `lz4` / `json` 全 3 ライブラリ（計 6 `.sld` ファイル、二重生成 SHA-256 決定論含む）で 100% PASS
- [x] `make test_dual_mode_sld` が全 3 ライブラリについて全 9 エンジン（GCC oracle / Native LTO / Portable `-F` / VM / CNG cold & warm / AOT / Gauche / Guile 3.0.9 / Chibi）で出力完全一致・14/14 エラー契約一致・ELF 証跡含め 100% PASS
- [x] `make test_c_derived_sld_factory`、`make test_scheme_backend_s15`、`make test_polyglot_f1_f2` が正例・負例含め 100% PASS
- [x] `make verify_kernel_boundary` および `make verify_compiler_kernel_boundary` が PASS（`nm zero-embed: 0`）
- [x] `make verify_wasm_stubs_parity`、`make test_proteus_codegen_preview_wasm_e2e`（`< 7.50 MiB`）、`make test_proteus_compiler_wasm_e2e`（`< 10.00 MiB`）が PASS
- [x] 必須品質ゲート一式：`make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff`（0 diff）、`make test_r7rs_traceability`、`JOBS=2 ./bootstrap.sh`（`stage2 == stage3`）、`make -j2 jit cng vm proteus-cc` がすべて PASS

---

## 7. 検証結果サマリ / Verification Results

| 検証項目 | 結果 |
| :--- | :--- |
| `scripts/gen_c_derived_sld.sh --offline --check-fresh` | **3/3 ライブラリ PASS**（`sha256`: `78,968 B` + `10,758 B`, `lz4`: `83,962 B` + `10,173 B`, `json`: `221,144 B` + `17,034 B`） |
| `make test_dual_mode_sld` | **Unit 18/18 + E2E 18/18 PASS**（全 3 ライブラリ × 全 9 エンジン一致、Native/Portable/VM 14/14 エラー一致） |
| `make test_c_derived_sld_factory` | **52/52 PASS**（`neg1..neg7`、6 ファイル Provenance/Header-Provenance 検証） |
| `make test_scheme_backend_s15` | **Unit 21/21 + E2E 43/43 PASS**（`--scheme-lib-ctx-name`, `SCHEME-LIB-004`, `SCHEME-LIB-005`） |
| `make test_polyglot_f1_f2` | **Unit 16/16 + E2E 10/10 PASS**（`(ptr <Tag>)` bv under `(callback #f)` + CWE-416 `(callback #t)` 拒絶） |
| `verify_kernel_boundary` / `verify_compiler_kernel_boundary` | **PASS**（`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`） |
| `verify_wasm_stubs_parity` | **PASS**（`21` / `30` / `3` + `11`） |
| `test_proteus_codegen_preview_wasm_e2e` | **7/7 PASS**（`7,484,636 B` / `7.14 MiB < 7.50 MiB`, `imports=4`） |
| `test_proteus_compiler_wasm_e2e` | **12/12 PASS**（`9,308,585 B` / `8.88 MiB < 10.00 MiB`, `imports=4`） |
| `check_scheme_no_diff` | **PASS**（`0 diff lines`） |
| `verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` | **PASS**（`699` ファイル、`27` ユニット、`202 .sld` / `86 .scm`） |
| `JOBS=2 ./bootstrap.sh` | **PASS**（`stage2-modular == stage3-modular`, SHA-256 `6487581801e902819dda9bf1d47e63cb54096752d664cbf3001a5c248b454baa`, `bin/proteus-boot` `12,325,024 B`） |
