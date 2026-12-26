---
ID: 1274
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Backend Phase B2: Portable C バックエンド 4 分割・C99 メタ句対応 ＆ UBSan 差動検証強化 (ID: 1274)

## 1. 概要 / Summary
3,705 行のモノリスとなっている [160_backend_c.scm](../../src/backends/c/160_backend_c.scm) を責務別 4 モジュールへ分割し、C99 メタ句（`weak-fns` / `weak-data` / `aliases` / `top-asm`）出力対応・Wasm-via-C 経路の分離・GCC/Clang `-fsanitize=undefined` 付き差動検証の拡充を行うことで、クロスプラットフォーム参照バックエンドとしての保守性と信頼性を引き上げる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5, §6.2, §7）
  - [DSN-33-14 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/backends/c/](../../src/backends/c/)（`160a_c_runtime_header.scm`, `160b_c_isel.scm`, `160c_c_export.scm`, `160_backend_c.scm`）
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm)
- [ ] [tests/backend/](../../tests/backend/)
- [ ] [test_c.sh](../../tests/runners/test_c.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1274-backend-b2-modularize-portable-c-backend`

1. （`polish-issue` で詳細化）`160_backend_c.scm` を `160a_c_runtime_header.scm`（ランタイム C コード群）、`160b_c_isel.scm`（LIR 命令 → C 文変換）、`160c_c_export.scm`（C ライブラリ輸出 `.h` 生成）、`160_backend_c.scm`（オーケストレータ）へ分割する。
2. （`polish-issue` で詳細化）`weak-fns` / `weak-data`（`__attribute__((weak))`）、`aliases`（`__attribute__((alias(...)))`）、`top-asm`（`__asm__(...)`）出力を対応させ、Wasm-via-C 専用の例外巻き戻しコードを隔離整理する。
3. （`polish-issue` で詳細化）GCC / Clang `-fsanitize=undefined` 付きでの R7RS / C99 差動検証を拡充する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で詳細な完了条件を確定し、全項目を検証・PASS させること
- [ ] Portable C バックエンドの 4 分割・C99 メタ句対応・UBSan 検証が PASS すること
