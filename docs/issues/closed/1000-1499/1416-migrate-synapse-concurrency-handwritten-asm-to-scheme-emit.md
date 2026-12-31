---
ID: 1416
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] Synapse 並行ランタイム手書きアセンブリ（src/runtime/concurrency/*.s 5 本）の Scheme アセンブリ生成／LIR 統合移行 (ID: 1416)

## 1. 概要 / Summary
`src/` 配下で唯一残っていた非 Scheme 実行コードである Synapse 並行ランタイムの手書きアセンブリ `.s` 5 ファイル（合計 4,235 行：`futex.s` 396L / `thread.s` 708L / `io_uring.s` 1,032L / `context.s` 973L / `context_aarch64.s` 1,126L）を、**Pure-Scheme 構造化アセンブリエミッタ DSL**（Self-SAST 0 violations・ゼロ `set!`・ゼロ `(raw ...)`・Python/Gauche 依存ゼロ）へ移行し、`src/` 配下の `.s/.S` ファイルを **0 件**にした。

---

## 2. アーキテクチャ / Architecture
- **構造化アセンブリエミッタ DSL**: [asm_emit_common.scm](../../../../src/runtime/concurrency/asm_emit_common.scm)（`mem`, `mem-sz`, `mem-fs`, `mem-fs-sz`, `imm`, `amem`, `amem-pre`, `amem-post`, `lo12`, `lock-*`, `rep-*`, `globl`, `weak`, `type`, `equ`, `p2align`, `quad`, `zero`, `label` 等）
- **5 モジュール Pure-Scheme エミッタ**（計 3,337 構造化 DSL フォーム）:
  - [futex_asm.scm](../../../../src/runtime/concurrency/futex_asm.scm)（268 forms）
  - [thread_asm.scm](../../../../src/runtime/concurrency/thread_asm.scm)（528 forms）
  - [io_uring_asm.scm](../../../../src/runtime/concurrency/io_uring_asm.scm)（783 forms）
  - [context_asm.scm](../../../../src/runtime/concurrency/context_asm.scm)（836 forms）
  - [context_aarch64_asm.scm](../../../../src/runtime/concurrency/context_aarch64_asm.scm)（922 forms）
- **スタンドアロン AOT ジェネレータ**: [emit_concurrency_asm.scm](../../../../scripts/emit_concurrency_asm.scm)（CWE-20 モジュール allowlist・CWE-22 パストラバーサル拒否・CWE-755 Fail-Closed、`build/emit_concurrency_asm` としてビルド）
- **ビルド・テスト統合**: [mk/build.mk](../../../../mk/build.mk)（`build/{futex,thread,io_uring,context,context_aarch64}.s` → `.o` 生成経路、`--ld` 純粋ビルド対応）、[test_aarch64_qemu_regression.sh](../../../../scripts/test_aarch64_qemu_regression.sh)、[test_pure_bootstrap.sh](../../../../tests/compiler/test_pure_bootstrap.sh)、新規 [test_asm_emit_parity.sh](../../../../tests/concurrency/test_asm_emit_parity.sh)

---

## 3. 完了条件 / Success Criteria (DoD)
- [x] `src/` 配下に手書き `.s` / `.S` ファイルが 0 件となり（`find src -name '*.s' -o -name '*.S'` が空）、全 5 モジュールが Pure-Scheme エミッタから決定論的に生成されること（Python / Gauche 依存ゼロ）
- [x] x86-64 / AArch64 双方ですべての `.globl`・`.weak` シンボル、callee-saved レジスタレイアウト、16B スタックアラインメント、および syscall ABI が完全維持され、`objdump -d` / `readelf -sW` / `.text`・`.data`・`.bss`・セクションヘッダ差分 0 確認済であること
- [x] 全並行・MT-GC・`io_uring`・AArch64 QEMU テストが PASS すること
- [x] `./bootstrap.sh`（3 段階不動点 `stage2 == stage3`）・`make test_pure_bootstrap`・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）・`make test_verify_regression` がすべて PASS すること

---

## 4. 検証結果サマリー / Verification Summary
- **バイナリ等価性パリティ（撤去前検証）**: 全 5 モジュール（`futex`, `thread`, `io_uring`, `context`, `context_aarch64`）で GNU `as`・内蔵 `--as --64`・`aarch64-linux-gnu-as` すべて **`objdump -d` 差分 0 行・`readelf -sW` 差分 0 行・`.text`/`.data`/`.bss`/セクションヘッダ 0 バイト差分**。
- **`make test_asm_emit_parity`**: PASS（`src/` 配下 `.s/.S` 0 件・5 モジュール決定論的バイト一致・Pass 144a/AAPCS64 シンボル確認・CWE-20/22 負テスト）。
- **Self-SAST / S 式リント**: 全 7 新規 `.scm` で `Self-SAST compiler audit complete: 0 violation(s).`・`lint_sexpr` 784 ファイル 0 エラー。
- **並行・MT-GC・AArch64 QEMU 検証**:
  - `gc-stress` **23/23** / `context_switch` **89/89** / `futex` **47/47** / `scheduler` **397/397** / `io_uring` **149/149**
  - `task_mailbox` **83/83** / `links_monitors` **100/100** / `osal` **92/92** / `preemption` **102/102** / `registry` **61/61** / `supervisor` **203/203** / `let_it_crash` **113/113** / `synapse-state-pbt` **5/5**
  - `multithread_scheduler` **80/80**（orig/new 双方 5/5 PASS；並列高負荷時に既存 Group 8 `Issue #747` の非決定的 segfault を観測したが `.text`/`.data`/`.bss` 0 バイト差分のため移行起因ではない）
  - `test_context_switch_aarch64` **71/71** / **AArch64 QEMU 回帰全 206/206 PASS**
- **ブートストラップ・品質ゲート**:
  - `make test_pure_bootstrap`: **17/17 PASS**（9 ツール exit-99 遮断下で Pure-Scheme エミッタ + Pass 144a + 3 段階純粋ブートストラップ完走）
  - `./bootstrap.sh`: Stage 0a/0b/0c PASS、`stage2 == stage3` ビット完全一致（SHA-256: `4a83f5023b702b028c0ca74a24281758b10d94d397fab01f512a10aaf456cc64`）
  - `bash .githooks/pre-commit` / `SKIP_STATIC_GATES=1 make test_fast` / `make test_verify_regression`: 全 PASS
