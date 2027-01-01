---
ID: 1344
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Axiom マルチターゲット保証拡張（obs_spec の Wasm32 / Windows x64 / macOS ARM64 対応 ＆ verify_text / analyze_diff の AArch64・Wasm32 対応） (ID: 1344)

## 1. 概要 / Summary
現状の Axiom 固定 ABI 観測等価性スペック（[obs_spec.scm](../../../../src/axiom/equiv/obs_spec.scm)）および Phase N3/N4 バイナリ突合・差分解析ツール（[verify_text.scm](../../../../src/core/verify/verify_text.scm), [analyze_diff.scm](../../../../src/core/verify/analyze_diff.scm)）をマルチターゲット対応へ拡張した。

1. `define-obs-spec` 組み込みテンプレートとして `wasm32-obs`・`win64-amd64-obs`（32B shadow space・`%rdi`/`%rsi`/`%xmm6..%xmm15` 保護）・`darwin-arm64-obs`（Apple 予約レジスタ `x18` 保護）を追加。
2. [verify_text.scm](../../../../src/core/verify/verify_text.scm) で `EM_AARCH64 (183)` を正式受理し、`elf64-object-machine` および純粋 Scheme Wasm32 Code セクション 1:1 突合（`wasm-parse-code-bodies` / `wasm-verify-code-bytes`）を実装。
3. [analyze_diff.scm](../../../../src/core/verify/analyze_diff.scm) に固定長 32-bit AArch64 命令デコーダ＆分岐 CFG 復元（`aarch64-decode-inst` / `aarch64-disasm-slice`）を追加し、`elf-analyze-diff` を `e_machine` 自動ディスパッチ化。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1038 (TCB Kernel 分離 ＆ define-obs-spec)](./1038-split-proof-verifier-tcb-kernel-and-add-define-obs-spec.md)
  - [obs_spec.scm](../../../../src/axiom/equiv/obs_spec.scm)
  - [verify_text.scm](../../../../src/core/verify/verify_text.scm)
  - [analyze_diff.scm](../../../../src/core/verify/analyze_diff.scm)
- 連携 Issue:
  - [Issue #1330 (AArch64 バックエンド機能・最適化パリティ強化)](./1330-aarch64-backend-parity-fpic-tls-peephole-and-neon.md)
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化)](./1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [obs_spec.scm](../../../../src/axiom/equiv/obs_spec.scm) — `wasm32-obs` / `win64-amd64-obs` / `darwin-arm64-obs` 追加
- [x] [verify_text.scm](../../../../src/core/verify/verify_text.scm) — `EM_AARCH64 (183)` 受理、`elf64-object-machine`、`wasm-parse-code-bodies`、`wasm-verify-code-bytes` 追加
- [x] [analyze_diff.scm](../../../../src/core/verify/analyze_diff.scm) — `aarch64-decode-inst`、`aarch64-disasm-slice`、CFG 分岐リーダー/遷移（`b`, `bl`, `b.<cc>`, `cbz`, `cbnz`）および `elf-analyze-diff` 自動切替
- [x] [module_header.scm](../../../../src/core/module_header.scm) — 新規公開シンボル 5 件エクスポート追加
- [x] [test_axiom_kernel.scm](../../../../tests/axiom/test_axiom_kernel.scm) — Group 5 追加（**53/53 PASS**）
- [x] [test_verify_text.scm](../../../../tests/compiler/test_verify_text.scm) — AArch64 ELF64 / Wasm32 突合＆1 バイト改ざん検証追加（**33/33 PASS**）
- [x] [test_analyze_diff.scm](../../../../tests/compiler/test_analyze_diff.scm) — Group 4 AArch64 デコード＆CFG 復元追加（**34/34 PASS**）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1344-axiom-multi-target-obs-and-verify-text`

1. `obs_spec.scm` に `wasm32-obs`・`win64-amd64-obs`・`darwin-arm64-obs` の組み込み `define-obs-spec` テンプレートを追加（TCB 境界不変）。
2. `verify_text.scm` で `EM_AARCH64 (183)` を受理し、Wasm32 Code セクション境界検査付きバイト突合（`AXIOM-VERIFY-TEXT-FAIL` Fail-Closed）を実装。
3. `analyze_diff.scm` に固定長 32-bit AArch64 デコーダ＆分岐ターゲット CFG 復元を追加し、`module_header.scm` とテスト群へ配線。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `wasm32-obs` / `win64-amd64-obs` / `darwin-arm64-obs` が TCB カーネル上で正常動作し、callee-saved / 予約レジスタ（Win64 `%rsi`、Darwin `x18`、Wasm `%wasm-sp`）破壊を確実に拒否（`make test_axiom_kernel` **53/53 PASS**）
- [x] `verify_text` / `analyze_diff` が x86-64 に加え AArch64 ELF64（`EM_AARCH64=183`）および Wasm32 バイナリの 1 バイト改ざんを `AXIOM-VERIFY-TEXT-FAIL` で検出（`make test_verify_text` **33/33 PASS**, `make test_analyze_diff` **34/34 PASS**）
- [x] `make verify_kernel_boundary`・3 段階 `./bootstrap.sh`（Stage 0a 0 violations, 0c **83/83**, `stage2-modular == stage3-modular` SHA-256: `4da15c0b4098ac806ff761c59d6991495e1f66b8453baf512f3c9eb4abcbf577`, `15,795,192 B`）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`・`make test_verify_regression`（**73/73 PASS**）がすべて PASS

---

## 6. 完了記録 / Verification Results (2027-01-01)
- `make test_axiom_kernel`: **53/53 PASS**
- `make test_verify_text`: **33/33 PASS**
- `make test_analyze_diff`: **34/34 PASS**
- `./bootstrap.sh && make -j4 jit cng vm && make sync_public_claims`: **PASS**（`bin/proteus-boot` SHA-256: `4da15c0b4098ac806ff761c59d6991495e1f66b8453baf512f3c9eb4abcbf577`）
- `make verify_kernel_boundary`: **PASS**
- `bash .githooks/pre-commit`: **PASS**（S 式 802 ファイル, R7RS 202 `.sld` / 86 `.scm`, markdown links 113 ファイル 0 errors）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff）
- `make test_verify_regression`: **73/73 PASS**
