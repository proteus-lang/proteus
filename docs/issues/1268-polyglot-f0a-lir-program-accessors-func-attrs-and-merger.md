---
ID: 1268
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Polyglot Interop Phase F0-a: %lir-program 正規アクセサ SSOT 化・%func 言語/ABI 属性導入および sbi-merge-lir-modules 拡張 (ID: 1268)

## 1. 概要 / Summary
[DSN-33-50](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)（C99 ↔ Scheme シームレス双方向連携）の前提基盤として、現在可変長・位置決め打ち（`(list-ref prog 3)` 等）になっている `%lir-program` スキーマへのアクセスを正規アクセサへ統一し、各 `%func` へオプションの `(lang scheme|c99)` / `(abi scheme-fast|sysv-abi)` 属性を追加する。併せて `sbi-merge-lir-modules` を C99 の `(data ...)` および末尾メタデータ（`weak-fns`, `weak-data`, `aliases`, `top-asm`）のマージに対応させる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)（§5.4, §7.1）
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect・ABI ＆ 多重バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lir_lang.scm](../../src/lir/lir_lang.scm)
- [ ] [sbi.scm](../../src/core/sbi.scm)
- [ ] [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)
- [ ] [130_lir.scm](../../src/lir/130_lir.scm)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [tests/lir/](../../tests/lir/)
- [ ] [tests/compiler/](../../tests/compiler/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1268-polyglot-f0a-lir-accessors-and-merger`

1. （`polish-issue` で詳細化）`%lir-program` 正規アクセサ群の定義と位置決め打ち `list-ref` 置換。
2. （`polish-issue` で詳細化）`%func` オプション属性（`lang`, `abi`）の導入と未指定時互換デフォルト維持。
3. （`polish-issue` で詳細化）`sbi-merge-lir-modules` の `(data ...)` / `weak-fns` / `weak-data` / `aliases` / `top-asm` マージ対応と単体・回帰テスト追加。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で詳細な完了条件を確定し、全項目を検証・PASS させること
- [ ] `make check_scheme_no_diff` が 0 差分かつ `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
