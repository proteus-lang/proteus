---
ID: 1285
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Scheme Backend Phase S1: LIR 全 120 オペコード網羅・C99 フル互換（構造体/FP/関数ポインタ/call/cc setjmp/TLS/libc シム）・Polyglot 混在対応 (ID: 1285)

## 1. 概要 / Summary
[DSN-33-51](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) の Phase S1 として、Phase S0（[Issue #1284](./closed/1000-1499/1284-scheme-backend-s0-prototype-letrec-cfg-and-linear-memory.md)）のプロトタイプを拡張し、SSOT LIR 全 120 オペコードの網羅と C99 / Polyglot 混在モジュールの完全互換を実現する。

`verify_backend_opcode_conformance.py` に第 5 バックエンド `"scheme"` を登録し、Fail-Closed 双方向ラチェット下で構造体・浮動小数点・関数ポインタ・`setjmp`/`longjmp`・TLS/Atomics・内蔵 libc シム・複数 TU マージを仕上げる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-51 Proteus R7RS Scheme バックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 実行可能形式意味論・参照 VM ＆ 翻訳検証設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- 前提 Issue:
  - [Issue #1284 (Phase S0 プロトタイプ実装)](./closed/1000-1499/1284-scheme-backend-s0-prototype-letrec-cfg-and-linear-memory.md)
- 後続 Issue:
  - [Issue #1289 (Phase S1.5: --target=scheme-lib 外部 .sld 出力・隔離アリーナ・イディオマティックファサード)](./1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
  - [Issue #1286 (Phase S2: 5-way 差動オラクル統合・ラウンドトリップ検証)](./1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/backends/scheme/180a_scheme_runtime.scm`
- [ ] `src/backends/scheme/180b_scheme_isel.scm`
- [ ] `src/backends/scheme/180_backend_scheme.scm`
- [ ] [verify_backend_opcode_conformance.py](../../scripts/verify_backend_opcode_conformance.py)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [lir_interpreter.scm](../../src/vm/lir_interpreter.scm)（libc シム設計参照）
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1285-scheme-backend-s1-full-opcodes-and-c99-compat`

> （`polish-issue` フェーズで詳細化予定）

1. `180b_scheme_isel.scm` に全 120 SSOT LIR オペコードの命令選択（`%inline-asm` は Fail-Closed 拒否 / allowlist 登録）を実装し、構造体・配列・`.rodata`/`.data`/`.bss`/`.tdata`/`.tbss` 配置・`switch`・`%c-alloca`・`%c-bitop`・`_Atomic` 逐次 RMW に対応する。
2. 8 バイト `bytevector` 経由の IEEE-754 bitcast、関数ポインタ整数 ID テーブル（`%code-ref` / `%call-indirect`）、`call/cc` による `setjmp`/`longjmp`、`printf`/`puts`/`putchar`/`malloc`/`free`/`memcpy`/`strlen`/`exit` 等の純 Scheme libc シムを `180a_scheme_runtime.scm` に実装する。
3. 複数 C99 TU マージおよび `FuncAttr` による Polyglot 混在モジュール（`(lang scheme)` / `(lang c99)`）ディスパッチに対応する。
4. `scripts/verify_backend_opcode_conformance.py` に `"scheme"` を登録し、双方向ラチェット（`unexpected_missing == 0`, `stale_allowlist == 0`）を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `make test_backend_opcode_conformance` が第 5 バックエンド `"scheme"` を含め全件 PASS すること
- [ ] 構造体・浮動小数点・関数ポインタ・`setjmp`/`longjmp`・TLS/Atomics・libc シム・Polyglot 混在の単体/E2E テストが `<lir-vm>` と 100% 一致すること
- [ ] `make check_scheme_no_diff`（0 diff）および全必須品質ゲート・`./bootstrap.sh` が PASS すること
