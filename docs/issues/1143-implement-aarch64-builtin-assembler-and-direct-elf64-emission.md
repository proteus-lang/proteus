---
ID: 1143
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] AArch64 (ARM64) 内蔵アセンブラ ＆ Zero-toolchain 直接 ELF64 バイナリ出力の実装 (ID: 1143)

## 1. 概要 / Summary
現在 x86-64 バックエンドは [`144a_x86_assembler.scm`](../../src/backends/x86_64/144a_x86_assembler.scm) と [`elf64_builder.scm`](../../src/backends/common/elf64_builder.scm) により外部 `as` / `ld` 非依存の直接 ELF64 バイナリ出力を達成しているが、AArch64 バックエンド（[`150_backend_aarch64.scm`](../../src/backends/aarch64/150_backend_aarch64.scm)）はテキスト `.s` 出力に留まり `aarch64-linux-gnu-as` / `ld` に依存している。本 Issue では AArch64 命令エンコーダ（内蔵アセンブラ）を Pure Scheme で実装し、`elf64_builder.scm`（`e_machine = EM_AARCH64` / `R_AARCH64_*` 再配置）と接続して Zero-toolchain の AArch64 直接 ELF64 生成を実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 (型付き機械語 LIR・2層 Dialect 分離・ABI ＆ 多重ターゲットバックエンド)](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-31 (Zero-libc / Freestanding Pure Scheme ベアメタルランタイム)](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [REQ-01 (REQ-FR-03, REQ-NFR-01)](../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm)
- [ ] `src/backends/aarch64/` (`154a_aarch64_assembler.scm` 等 新設)
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)
- [ ] [driver.scm](../../src/driver/driver.scm), [sources.mk](../../mk/sources.mk)
- [ ] `tests/backend/` (`test_backend_aarch64.scm`, QEMU 実機検証テスト)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1143-implement-aarch64-builtin-assembler-and-direct-elf64-emission`

1. （`polish-issue` にて `L_asm_aarch64` 固定長 32-bit エンコード表・分岐リロケーション・`--target=aarch64 --target-elf` CLI・QEMU E2E 手順を確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `bin/proteus --target=aarch64 --target-elf` が外部 `as`/`ld` なしで有効な AArch64 Linux 静的 ELF64 バイナリを出力できること。
- [ ] 出力 ELF64 バイナリが `qemu-aarch64`（または実機 ARM64 環境）で既存 `--target=aarch64`＋外部リンカ版と同一結果で動作すること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）を PASS すること。
