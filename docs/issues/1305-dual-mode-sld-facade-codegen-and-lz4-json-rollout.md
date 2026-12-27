---
ID: 1305
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Dual-Mode .sld ファサード自動生成（--scheme-lib-ctx-name ＆ gen_c_derived_sld.sh 拡張）と lz4/json への横展開 (ID: 1305)

## 1. 概要 / Summary
`#1292` で確立した Dual-Mode `cond-expand` 外部 `.sld` 規約は現在 [sha256.sld](../../lib/proteus/contrib/sha256.sld)（＋[portable.sld](../../lib/proteus/contrib/sha256/portable.sld)）のみ手書きファサード（約 170 行）で適用されており、[lz4.sld](../../lib/proteus/contrib/lz4.sld)・[json.sld](../../lib/proteus/contrib/json.sld) は Portable 専用にとどまっている。

また [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm) がコンテキスト関数名をライブラリ名末尾セグメント（例: `make-portable-context`）で生成するため、ファサード側で手動リネームが必要になっている。`--scheme-lib-ctx-name=<name>` オプションおよび [gen_c_derived_sld.sh](../../scripts/gen_c_derived_sld.sh) での Dual-Mode ファサード自動生成（Guile 3.0.9 互換分割 `cond-expand` 構造準拠）を実装し、`lz4` / `json` へ横展開する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI と Wasm Export Factory 設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1290 (C 由来外部 .sld ライブラリ量産パイプラインパイロット)](./closed/1000-1499/1290-c-derived-sld-library-factory-pilot-and-governance-gates.md)
  - [Issue #1292 (Dual-Mode cond-expand 外部 .sld 規約と sha256 パイロット)](./closed/1000-1499/1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [180d_scheme_lib.scm](../../src/backends/scheme/180d_scheme_lib.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [gen_c_derived_sld.sh](../../scripts/gen_c_derived_sld.sh)
- [ ] [sha256.sld](../../lib/proteus/contrib/sha256.sld)
- [ ] [lz4.sld](../../lib/proteus/contrib/lz4.sld)
- [ ] [json.sld](../../lib/proteus/contrib/json.sld)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1305-dual-mode-sld-facade-codegen`

> （`polish-issue` フェーズで詳細化予定）

1. `--target=scheme-lib` に `--scheme-lib-ctx-name=<name>` オプションを `driver.scm` / `c_driver.scm` / `180d_scheme_lib.scm` へ追加し、コンテキスト関数名衝突と手動リネームを解消する。
2. `scripts/gen_c_derived_sld.sh` に Dual-Mode ファサード自動生成機能（Guile 3.0.9 互換の分割 `cond-expand` 構造および決定論的出力）を追加する。
3. `sha256` を自動生成ファサードへ切り替え、さらに `lz4` / `json` を `portable.sld` 付き Dual-Mode `.sld` へ横展開する。
4. `test_dual_mode_sld` と `test_c_derived_sld_factory` に `lz4` / `json` の全エンジン検証を追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `sha256` / `lz4` / `json` の 3 ライブラリすべてが自動生成 Dual-Mode `.sld` として全エンジン（Proteus Native / Portable / VM / CNG ＋ Guile / Gauche / Chibi）で一致すること
- [ ] 手書きの `sha256.sld` ボイラープレートが解消され、二重生成 SHA-256 決定論が維持されること
- [ ] `verify_kernel_boundary`（`nm zero-embed: 0`）、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
