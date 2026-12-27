---
ID: 1306
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Polyglot ドライバ統合（proteus/proteus-cc）・0-import Wasm32 Dual-Mode 対応・--keep-symtab 監査 ＆ Phase F3 双方向 C99→Scheme コールバック (ID: 1306)

## 1. 概要 / Summary
`#1291` / `#1292` で確立した Polyglot FFI には、運用・機能面で以下の 3 つのギャップが残存している。

1. `(import-c ...)` が現在 `bin/proteus-cc` 専用であり、`bin/proteus build` からはまだ利用できない。
2. 0-import スタンドアロン `--target=wasm` では [stdlib_shaker.scm](../../src/core/stdlib_shaker.scm) が `error` 経由でホスト I/O を引き込むのを避けるため `define-foreign` 先行展開をスキップしており、Dual-Mode `.sld` をそのままネイティブ実行できない。
3. `proteus-cc --target=elf` は `.symtab` を常にストリップするため、最終 ELF バイナリに対して `nm` ベースのシンボル監査が直接行えない。

これらを解消するとともに、Polyglot Phase F3 として **C99 → Scheme の双方向コールバック**（関数ポインタ渡し・共有ランタイム統合）を設計・実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI と Wasm Export Factory 設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1291 (Polyglot Phase F1+F2: define-foreign / import-c / 外部 .sld FFI)](./closed/1000-1499/1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md)
  - [Issue #1292 (Dual-Mode cond-expand 外部 .sld 規約と sha256 パイロット)](./closed/1000-1499/1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [stdlib_shaker.scm](../../src/core/stdlib_shaker.scm)
- [ ] [sbi.scm](../../src/core/sbi.scm)
- [ ] [011_polyglot_ffi.scm](../../src/frontends/scheme/011_polyglot_ffi.scm)
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)
- [ ] [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1306-polyglot-driver-unification-and-f3`

> （`polish-issue` フェーズで詳細化予定）

1. `stdlib_shaker.scm` において `error` / trap のホスト I/O 依存を分離し、0-import Wasm32 上でも Dual-Mode `.sld` をそのまま動作させる。
2. `elf64_builder.scm` と `c_driver.scm` に `--keep-symtab`（または `-g` 連動）を追加し、最終 ELF に対する `nm` 監査・デバッグ性を確保する。
3. `bin/proteus`（`driver.scm`）へ `(import-c ...)` ディスパッチを統合し、`proteus` / `proteus-cc` 間で利用体験を統一する。
4. Phase F3 として GC 安全なルート登録と `POLYGLOT-CB-001` ポリシーゲートを伴う C99 → Scheme トランポリンコールバックを設計・実装する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `bin/proteus` と `bin/proteus-cc` の双方で `(import-c ...)` および Dual-Mode `.sld` が動作すること
- [ ] 0-import Wasm32 で Dual-Mode `.sld` が `0 imports` のまま PASS すること
- [ ] `--keep-symtab` 指定時の最終 ELF で `nm` によるシンボル監査が可能であること
- [ ] C99 → Scheme コールバックの正例・負例テスト、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
