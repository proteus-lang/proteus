---
ID: 1275
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Backend Phase B3: AArch64 バックエンドの `L_asm_aarch64` 構造化・欠落 C99 命令補完 ＆ Peephole 導入 (ID: 1275)

## 1. 概要 / Summary
2,249 行のモノリスかつ文字列直出力となっている [150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm) を、既に [backend_lang.scm](../../src/backends/common/backend_lang.scm) に定義済みの `L_asm_aarch64` IR を通す 3 段階構造（isel / emit / runtime stubs + peephole）へリファクタリングする。

あわせて、x86-64 比で欠落している 11 個の C99 LIR 命令（`%bitcast-f64-to-i64`, `%bitcast-i64-to-f64`, `%c-atomic-{load,store,xchg,cmpxchg,fetch-op}`, `%c-alloca`, `%inline-asm`, `%push`, `%pop`）、C99 メタ句（`.weak` / `.set`）、`.rodata` PC 相対 `switch` ジャンプテーブル、および対応する [154a_aarch64_assembler.scm](../../src/backends/aarch64/154a_aarch64_assembler.scm) エンコーダを補完し、最小限の AArch64 Peephole 規則を導入する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5, §7）
  - [DSN-33-31 Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計書](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [backend_lang.scm](../../src/backends/common/backend_lang.scm)
- [ ] [src/backends/aarch64/](../../src/backends/aarch64/)（`150a_aarch64_isel.scm`, `150b_aarch64_emit.scm`, `150c_aarch64_runtime_stubs.scm`, `153_backend_aarch64_peephole.scm`, `154a_aarch64_assembler.scm`）
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm)
- [ ] [test_backend_aarch64.scm](../../tests/backend/test_backend_aarch64.scm)
- [ ] [test_aarch64_elf_e2e.sh](../../tests/backend/test_aarch64_elf_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1275-backend-b3-aarch64-l-asm-and-c99-parity`

1. （`polish-issue` で詳細化）`150_backend_aarch64.scm` を `150a_aarch64_isel.scm`（LIR → `L_asm_aarch64`）、`150b_aarch64_emit.scm`（`L_asm_aarch64` → GAS テキスト）、`150c_aarch64_runtime_stubs.scm`、`153_backend_aarch64_peephole.scm`（冗長 `mov` 除去・`ldp`/`stp` ペア化・`cbz`/`cbnz` 融合）へ分割する。
2. （`polish-issue` で詳細化）欠落 C99 命令 11 種、メタ句（`.weak` / `.set`）、PC 相対 `.rodata` ジャンプテーブルを実装し、`154a_aarch64_assembler.scm` に `fmov` / `ldar` / `stlr` / `ldaxr` / `stlxr` 等のエンコーダを同期追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で詳細な完了条件を確定し、全項目を検証・PASS させること
- [ ] `L_asm_aarch64?` スキーマ検証・欠落 C99 命令テスト・AArch64 Peephole テスト・`make test_aarch64` / `test_aarch64_elf_e2e` が PASS すること
