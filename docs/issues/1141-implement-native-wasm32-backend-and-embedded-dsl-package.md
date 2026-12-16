---
ID: 1141
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] LIR 直接出力ネイティブ Wasm32 バックエンド（src/backends/wasm/）＆ Zero-libc 組み込み向け Cogen DSL パッケージ基盤 (ID: 1141)

## 1. 概要 / Summary
[DSN-33-14 §4.2](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md#42-phase-2-ネイティブ-wasm32-バックエンドsrcbackendswasm) に基づき、`clang` / LLVM 等の外部 C コンパイラに一切依存せず Proteus の `%lir-program` から直接 `.wasm` バイナリモジュールを出力するネイティブ Wasm32 バックエンド（`src/backends/wasm/`）を実装する。LIR CFG からの構造化制御フロー復元（Stackifier）と純粋 Scheme LEB128/バイナリセクションエミッタを構築し、さらに [DSN-33-31](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) と連動した Zero-libc 組み込み・エッジ向け Cogen DSL パッケージ生成基盤を整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 §4.2 (Phase 2: ネイティブ Wasm32 バックエンド)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md#42-phase-2-ネイティブ-wasm32-バックエンドsrcbackendswasm)
  - [DSN-33-13 (型付き機械語 LIR ＆ 多重ターゲットバックエンド)](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-31 (Zero-libc / Freestanding Pure Scheme ベアメタルランタイム)](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-33-22 (言語ワークベンチ・Direct Cogen)](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/backends/wasm/`（新設：Stackifier, LEB128, Wasm セクションエミッタ）
- [ ] [driver.scm](../../src/driver/driver.scm), [sources.mk](../../mk/sources.mk)
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] `tests/backend/` ネイティブ Wasm32 差分検証テスト

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1141-implement-native-wasm32-backend-and-embedded-dsl-package`

1. （`polish-issue` にて LIR→Wasm 命令対応表・Stackifier 構造化アルゴリズム・Wasm バリデータ検証・DoD を確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `proteus build --target=wasm` が外部 C コンパイラ／ツールチェーンなしで有効な `.wasm` バイナリを生成し、`--target=wasm-via-c` およびネイティブ ELF と出力意味論が一致すること。
- [ ] Zero-libc 組み込み向け Cogen DSL パッケージの E2E テストが PASS すること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）を PASS すること。
