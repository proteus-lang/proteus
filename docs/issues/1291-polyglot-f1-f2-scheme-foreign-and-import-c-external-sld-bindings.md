---
ID: 1291
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Polyglot Phase F1+F2: (define-foreign) / (import-c) 解放および薄い外部 .sld C バインディング基盤（静的 LTO 優先・オプトイン動的リンク分離） (ID: 1291)

## 1. 概要 / Summary
[DSN-33-14](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)（§3・§7.1 **Phase F1 + F2**）に基づき、完了済み Phase F0-a/b/c（[#1268](./closed/1000-1499/1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md) / [#1269](./closed/1000-1499/1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md) / [#1270](./closed/1000-1499/1270-polyglot-f0c-split-c99-frontend-sources.md)）の上へ **Route 2（実務 FFI ルート）** を実装する。

- **Scheme → C99 低レベル・ヘッダ駆動 FFI の解放**: `(define-foreign ...)` および C99 ヘッダ直接インポート `(import-c "foo.h" ...)` を Scheme フロントエンド各パス（`010_library`, `030_desugar`, `040_analysis`, `070_anf`, `110_closure_convert`）で透過させ、`124_lir_call_abi.scm` を拡張して `i8..u64` / `bignum` 範囲検査付き変換、`(callback #f)` 下での `bytevector` ゼロコピー `(ptr, len)` スライス、および `C99_PARSE_SEMA_SOURCES` 由来の SysV 構造体値渡し（16B 分割 / `sret`）・アクセサ自動生成に対応する。
- **Zero-libc 単一バイナリ保全方針（静的 LTO 優先・動的リンク分離）**: 既定の `-static` Zero-libc バイナリ（`bin/proteus` / `bin/proteus-vm` / `bin/proteus-cc`）を汚さないよう、主系は `(import-c "foo.h" (sources "foo.c"))` による統一 LIR LTO および静的 `.a` リンク（zlib / SQLite amalgamation / mbedTLS 等の組み込みに好適）とする。システムの OpenSSL / LibreSSL / libpq 等向けの動的共有ライブラリ連携（`--dynamic` / `dlopen`）は明示オプトインとして厳密に分離する。
- **参照外部 `.sld` ラッパーとセキュリティ負例**: カーネル外に配置する薄い外部 `.sld` C バインディングのリファレンス実装を用意し、CWE-22（ヘッダ／ソースパス脱出）・CWE-704（ポインタ型タグ不一致）・CWE-190（整数範囲外）・CWE-416（`(callback #f)` 静的コールグラフ違反）の Fail-Closed 負例テストを整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI ＆ Wasm 輸出ファクトリ設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)（§3, §5.1, §6, §7.1 Phase F1/F2）
- 前提 Issue:
  - [Issue #1268 (Polyglot F0-a: %lir-program アクセサ・%func 属性・マージャ拡張)](./closed/1000-1499/1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)
  - [Issue #1269 (Polyglot F0-b: LIR・バックエンド関数単位ディスパッチ)](./closed/1000-1499/1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)
  - [Issue #1270 (Polyglot F0-c: C99 フロントエンド 2 層分離)](./closed/1000-1499/1270-polyglot-f0c-split-c99-frontend-sources.md)
- 後続 Issue:
  - [Issue #1292 (Dual-Mode cond-expand 外部 .sld 規約)](./1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [010_library.scm](../../src/frontends/scheme/010_library.scm)
- [ ] [030_desugar.scm](../../src/frontends/scheme/030_desugar.scm)
- [ ] [040_analysis.scm](../../src/frontends/scheme/040_analysis.scm)
- [ ] [070_anf.scm](../../src/frontends/scheme/070_anf.scm)
- [ ] [110_closure_convert.scm](../../src/frontends/scheme/110_closure_convert.scm)
- [ ] [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1291-polyglot-f1-f2-import-c-external-sld`

> （`polish-issue` フェーズで詳細化予定）

1. Scheme フロントエンド各パスで `(define-foreign ...)` / `%call-foreign` を透過させ、`(sources ...)` 付き統合 LIR LTO ビルド経路（Native ELF64 + Wasm32）を `driver.scm` / `170_backend_wasm.scm` へ接続する（動的リンク `--dynamic` / `dlopen` は既定無効のオプトイン境界に隔離）。
2. `124_lir_call_abi.scm` を拡張し、`i8..u64` / `bignum` 範囲検査変換、`bytevector` ゼロコピー `(ptr, len)` スライス（`(callback #f)` 限定）、SysV 構造体値渡し（16B 分割 / `sret`）を実装する。
3. `010_library.scm` で `(import-c "foo.h" ...)` を `C99_PARSE_SEMA_SOURCES` と連携させ、関数プロトタイプ・`enum` 定数・構造体アクセサを自動生成する（`(include-dirs ...)` / `(sources ...)` に対する CWE-22 パス検証含む）。
4. 参照外部 `.sld` ラッパー E2E テストと、CWE-22 / CWE-704 / CWE-190 / CWE-416 負例テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(define-foreign ...)` および `(import-c ...)` が Native ELF64 と Wasm32 統一 LIR LTO で E2E 動作すること
- [ ] カーネル外の参照外部 `.sld` 薄い C バインディングが `import`・実行可能であること
- [ ] CWE-22 / CWE-704 / CWE-190 / CWE-416 の負例テストが Fail-Closed で PASS すること
- [ ] 既定の Zero-libc 静的バイナリ構成が無影響であり、`make verify_kernel_boundary`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh` 不動点が PASS すること
