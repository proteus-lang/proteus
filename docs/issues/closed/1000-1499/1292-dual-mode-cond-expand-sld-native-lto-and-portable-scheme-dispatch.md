---
ID: 1292
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-27
---

# [FEAT/ENH] Dual-Mode cond-expand 外部 .sld 規約: ネイティブ C99→LIR LTO と --target=scheme-lib ポータブル R7RS の透過切替 (ID: 1292)

## 1. 概要 / Summary
Route 1（[Issue #1289](./1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md) / [Issue #1290](./1290-c-derived-sld-library-factory-pilot-and-governance-gates.md) の `--target=scheme-lib` 純 R7RS 変換）と Route 2（[Issue #1291](./1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md) の `(import-c ...)` 薄いネイティブ C バインディング）を、R7RS 標準の `cond-expand` による **単一の外部 `.sld` パッケージング規約（Dual-Mode `.sld`）** として統合した。

### 1.1 `cond-expand` 機能識別子 `proteus-native-ffi`
| 実行エンジン / ターゲット | `proteus-native-ffi` | 選択アーム |
| :--- | :---: | :--- |
| `bin/proteus-cc --target=elf` / `--target=wasm` / `--target=wasm-js` | **`#t`** | ネイティブ C99→LIR LTO（`import-c`） |
| `bin/proteus-cc -F -proteus-native-ffi`（明示無効化） | `#f` | ポータブル R7RS（`else`） |
| `bin/proteus-cc --target=scheme` / `--target=scheme-high` / `--target=scheme-lib` | `#f` | ポータブル R7RS（`else`） |
| `bin/proteus-boot` / `bin/proteus` / `bin/proteus-vm` | `#f` | ポータブル R7RS（`else`） |
| `proteus-compiler.wasm` / `proteus-codegen-preview.wasm` | `#f` | ポータブル R7RS（`else`） |
| 外部 R7RS-small 処理系（`gosh -r7` / `guile --r7rs` / `chibi-scheme`） | `#f` | ポータブル R7RS（`else`） |

### 1.2 Dual-Mode `.sld` 2 層パッケージング規約
1. **公開ファサード層 `lib/proteus/contrib/<name>.sld`**:
   - GNU Guile 3.0.9 の R7RS `define-library` + `cond-expand` 互換性を保つため、`(cond-expand (proteus-native-ffi (import-c ...)) (else))` と `(cond-expand ((not proteus-native-ffi) (import (prefix ...))) (else))` を分離し、定義群は `(begin (cond-expand (proteus-native-ffi ...) (else ...)))` 内に配置する。
2. **ポータブル実装層 `lib/proteus/contrib/<name>/portable.sld`**:
   - [gen_c_derived_sld.sh](../../../../scripts/gen_c_derived_sld.sh) が [manifest.tsv](../../../../third_party/c_libs/manifest.tsv) に従い決定論的に自動生成する（ピン留め SHA-256 検証・`--sanitize-bounds` ゲート・二重生成ハッシュ一致・ゼロ `eval` を継承）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出ファクトリ設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- 前提 Issue（完了済み）:
  - [Issue #1289 (Phase S1.5: --target=scheme-lib 外部 .sld 出力・隔離アリーナ・イディオマティックファサード)](./1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
  - [Issue #1290 (Route 1: C 由来外部 .sld ライブラリ量産パイロット)](./1290-c-derived-sld-library-factory-pilot-and-governance-gates.md)
  - [Issue #1291 (Route 2: Polyglot Phase F1+F2 / (import-c) 解放)](./1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [helpers.scm](../../../../src/core/helpers.scm)（`*proteus-native-ffi-enabled*`, `*proteus-feature-overrides*`, `proteus-validate-feature-ident?`, `proteus-apply-feature-spec!`, `proteus-reset-feature-overrides!`, `proteus-feature-override-lookup`, `proteus-supported-feature?`）
- [x] [stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm)（`%shaker-skip-sym?` からインライン未実装の `bitwise-xor` / `arithmetic-shift` を除外し、`proteus-cc` ポータブルアームで `build/stdlib_bundle.scm` から確実にリンク）
- [x] [010_library.scm](../../../../src/frontends/scheme/010_library.scm)（ライブラリ `(begin ...)` 内の `cond-expand` を `expand-cond-expands-in-forms` で展開）
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（feature 制御シンボル群エクスポート）
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)（`-F <feat>` / `-F -<feat>` 検証付きオーバーライド、`%c-drv-make-lib-path-hook` の `lib/` 接頭辞除去、`%c-drv-compile-polyglot-unified` 例外安全リストア）
- [x] [eval.scm](../../../../lib/core/eval.scm) / [ucng_cache.scm](../../../../src/driver/ucng_cache.scm)（非ポリグロットドライバでの `import-c` を `POLYGLOT-001` で Fail-Closed 拒否）
- [x] [sha256_crc32.h](../../../../third_party/c_libs/sha256/sha256_crc32.h)（`sha256_crc32.c` 無改変のまま公開プロトタイプ追加）
- [x] [manifest.tsv](../../../../third_party/c_libs/manifest.tsv) / [gen_c_derived_sld.sh](../../../../scripts/gen_c_derived_sld.sh)（1 段サブライブラリ `lib/proteus/contrib/<name>/<subname>.sld` 許可、`sha256` 行を `proteus.contrib.sha256.portable` へ更新）
- [x] [portable.sld](../../../../lib/proteus/contrib/sha256/portable.sld)（`gen_c_derived_sld.sh --build --lib=sha256 --offline` で自動生成、`76,346 B`）
- [x] [sha256.sld](../../../../lib/proteus/contrib/sha256.sld)（Dual-Mode `(proteus contrib sha256)` へ昇格）
- [x] [test_c_derived_sld_factory.sh](../../../../tests/backend/test_c_derived_sld_factory.sh)（`sha256/` サブディレクトリ再帰コピー＋Group 4 `portable.sld` 検査）
- [x] [test_dual_mode_sld.scm](../../../../tests/backend/test_dual_mode_sld.scm) / [test_dual_mode_sld.sh](../../../../tests/backend/test_dual_mode_sld.sh)（単体＋全 8 エンジン/モード等価性 E2E＋エラーパリティ＋CWE-20/Feature Spoofing 負例）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile) / [ci.yml](../../../../.github/workflows/ci.yml)（`test_dual_mode_sld` 追加）
- [x] [DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) / [DSN-33-14](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)（`proteus-native-ffi` と 2 層規約を同期）

---

## 4. セキュリティ脅威モデル ＆ 品質制約 / Security Threat Model & Constraints

| CWE / 制約 | 対策内容 |
| :--- | :--- |
| **CWE-20 / CWE-400** | `-F` 識別子を `^[A-Za-z0-9_][A-Za-z0-9_-]{0,63}$` で厳格検証し、操作数上限 `64` ops 超過時は `C99-DRV-002` で Fail-Closed 拒否。 |
| **CWE-22** | `import-c` / `sources` の相対パス制約と `gen_c_derived_sld.sh` の `output_sld` 正規表現（最大 1 段サブディレクトリ）でパス脱出を拒否。 |
| **CWE-125 / CWE-787** | ネイティブアーム・ポータブルアーム双方で同一の `bytevector-length` およびアリーナ境界検査を実施し E2E で一致確認。 |
| **CWE-416** | `(import-c ... (callback #f))` により統一 LIR マージ時に `POLYGLOT-CB-001` 静的検査を通過。 |
| **CWE-704** | 型検査エラー契約を両アームで完全一致させ、6 種の負例で全アーム `#t` パリティを確認。 |
| **Feature Spoofing** | `proteus-cng` / `proteus-vm` に `-F proteus-native-ffi` を渡しても `import-c` 到達時に `POLYGLOT-001` で Fail-Closed 拒否。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1292-dual-mode-cond-expand-sld-dispatch`

- Step 5.1: `helpers.scm` / `module_header.scm` / `c_driver_module_header.scm` に `proteus-native-ffi` と `-F` オーバーライド基盤を実装。
- Step 5.2: `c_driver.scm` に `-F` 検証・自動有効化・例外安全リストアを実装。`eval.scm` / `ucng_cache.scm` に Fail-Closed `import-c` 拒否を追加。
- Step 5.3: `sha256_crc32.h` 作成・`manifest.tsv` / `gen_c_derived_sld.sh` 更新・`sha256/portable.sld` 生成・`sha256.sld` Dual-Mode 化。
- Step 5.4: `010_library.scm` でライブラリ `(begin ...)` 内 `cond-expand` 展開を修正し、`stdlib_shaker.scm` から `bitwise-xor` / `arithmetic-shift` を除外。
- Step 5.5: `test_dual_mode_sld.{scm,sh}`・`test_c_derived_sld_factory.sh`・CI 配線を整備。
- Step 5.6: `DSN-33-13` / `DSN-33-14` を同期。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `proteus-native-ffi` 機能識別子と Dual-Mode `.sld` 2 層規約が実装され、[DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) / [DSN-33-14](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md) に文書化されていること
- [x] `make test_dual_mode_sld`（単体＋全エンジン/モード等価性 E2E＋ネイティブ/ポータブル実行バイナリ分岐検証＋CWE-20/704/125/Feature Spoofing 負例）が 100% PASS すること
- [x] `make test_c_derived_sld_factory`、`make test_polyglot_f1_f2`、`make test_scheme_backend_s15` が全件 PASS すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity check_scheme_no_diff`（0 diff）が全件 PASS すること
- [x] `make verify_compiler_kernel_boundary verify_kernel_boundary`（`nm zero-embed: 0`）が PASS すること
- [x] `make test_proteus_codegen_preview_wasm_e2e`（`< 7.50 MiB`）および `make test_proteus_compiler_wasm_e2e`（`< 10 MiB`, `4 imports`）が PASS すること
- [x] `JOBS=2 ./bootstrap.sh`（`stage2 == stage3` ビット完全一致・対象変更ファイルの `SAST-SELFHOST-*` 新規警告 0 件）および `make -j2 jit cng vm proteus-cc` が PASS すること
- [x] [ci.yml](../../../../.github/workflows/ci.yml) に `test_dual_mode_sld` が組み込まれ YAML 構文検証が PASS すること

---

## 7. 検証結果（2026-12-27）

- **3-Stage セルフホスティング不動点 (`JOBS=2 ./bootstrap.sh && make -j2 jit cng vm proteus-cc`)**:
  - `stage2-modular == stage3-modular`（全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` ビット完全一致）
  - SHA-256: `4aaf2cbba557506504fefb6a5632bb3fe0356ba871b1e928222bc11e8ffae2bb`
  - バイナリサイズ: `bin/proteus-boot` `11,838,864 B` / `bin/proteus` `25,718,464 B` / `bin/proteus-cc` `19,665,368 B` / `bin/proteus-vm` `9,910,832 B`
  - 変更対象ファイルの `SAST-SELFHOST-*` 新規警告: `0` 件
- **Dual-Mode `cond-expand` `.sld` (`make test_dual_mode_sld`)**:
  - Unit: **`18 passed, 0 failed`**
  - E2E: **`PASS=17 FAIL=0`**（GCC oracle = `proteus-cc` Native LTO = `proteus-cc -F -proteus-native-ffi` = `proteus-vm` = `proteus-cng` cold/warm = `proteus-boot` AOT = `gosh -r7` = `guile --r7rs` = `chibi-scheme` 全一致、ランタイム文字列によるネイティブ/ポータブル分岐検証 PASS、6 種エラー契約パリティ `#t #t #t #t #t #t`、CWE-20 `-F` 不正識別子 `C99-DRV-002`、Feature Spoofing `proteus-cng`/`proteus-vm` `POLYGLOT-001` 全件 Fail-Closed 拒否）
  - 生成物: `lib/proteus/contrib/sha256/portable.sld`（`76,346 B`, SHA-256: `ab74a34a39d41a1c6652e24ae3457d5be1c73e6bee777321f700521cc6acf40d`, 二重生成本文 SHA-256: `6512ec2c9125d875...`）
- **Wasm E2E ＆ サイズバジェット**:
  - `test_proteus_codegen_preview_wasm_e2e`: **`5/5` PASS**（`7,832,042 B` / **`7.47 MiB < 7.50 MiB`**, `imports=4`）
  - `test_proteus_compiler_wasm_e2e`: **`12/12` PASS**（`9,852,586 B` / **`9.40 MiB < 10.00 MiB`**, `imports=4`）
- **静的・境界・回帰品質ゲート**:
  - `test_c_derived_sld_factory`: **`PASS=40 FAIL=0`**
  - `test_polyglot_f1_f2`: **`16/16 + PASS=8 FAIL=0`**
  - `test_scheme_backend_s15`: **`21/21 + 39/39`**
  - `verify_zero_gauche`: PASS / `lint_sexpr`: **`695`** file(s) balanced / `test_lint_sexpr`: **`27`** PASS
  - `test_r7rs_traceability`: **`200`** `.sld` / **`86`** `.scm` 100% PASS
  - `verify_wasm_stubs_parity`: `19` / `27` / `3` stubs + `11` slim passes PASS
  - `check_scheme_no_diff`: **`0 diff`**（baseline=`3ea6b61`）
  - `verify_compiler_kernel_boundary` / `verify_kernel_boundary`: **`nm zero-embed: 0`** PASS
  - `python3 scripts/verify_public_claims.py --sync` & `.github/workflows/ci.yml` YAML 構文検証: PASS
