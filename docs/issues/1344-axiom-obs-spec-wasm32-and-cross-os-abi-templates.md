---
ID: 1344
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom マルチターゲット保証拡張（obs_spec の Wasm32 / Windows x64 / macOS ARM64 対応 ＆ verify_text / analyze_diff の AArch64・Wasm32 対応） (ID: 1344)

## 1. 概要 / Summary
現状の Axiom 固定 ABI 観測等価性スペック（[obs_spec.scm](../../src/axiom/equiv/obs_spec.scm)）および Phase N3/N4 バイナリ突合・差分解析ツール（[verify_text.scm](../../src/core/verify/verify_text.scm), [analyze_diff.scm](../../src/core/verify/analyze_diff.scm)）には、マルチターゲット展開上の以下の欠落が存在する。

1. **`define-obs-spec` の対応 ABI 不足**: 組み込みテンプレートが `sysv-amd64-obs` と `aapcs64-obs` の 2 種のみで、Wasm32（リニアメモリ・値スタック・ホストインポートトレース）、Windows x64 ABI（`%rcx/%rdx/%r8/%r9`・シャドウ領域 32B・callee-saved `%rsi/%rdi/%xmm6..%xmm15`）、macOS ARM64 ABI（`x18` 予約レジスタ）が未定義。
2. **`verify_text.scm` / `analyze_diff.scm` の x86-64 ハードコード**: [verify_text.scm](../../src/core/verify/verify_text.scm)（L49）が `(= e-mach 62)`（`EM_X86_64`）を固定チェックしており、**AArch64 ELF64（`EM_AARCH64 = 183`）を無条件拒否**する。同様に [analyze_diff.scm](../../src/core/verify/analyze_diff.scm) の逆アセンブラ・CFG 復元も x86-64 専用であり、AArch64 および Wasm32 バイナリの 1:1 突合・差分診断が行えない。

本 Issue ではこれらをマルチターゲット対応へ拡張し、Proteus の主力ターゲット全体で機械語／バイトコードレベルまで保証の環を閉じる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1038 (TCB Kernel 分離 ＆ define-obs-spec)](./closed/1000-1499/1038-split-proof-verifier-tcb-kernel-and-add-define-obs-spec.md)
  - [obs_spec.scm](../../src/axiom/equiv/obs_spec.scm)
  - [verify_text.scm](../../src/core/verify/verify_text.scm)
  - [analyze_diff.scm](../../src/core/verify/analyze_diff.scm)
- 連携 Issue:
  - [Issue #1330 (AArch64 バックエンド機能・最適化パリティ強化)](./closed/1000-1499/1330-aarch64-backend-parity-fpic-tls-peephole-and-neon.md)
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化)](./closed/1000-1499/1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [obs_spec.scm](../../src/axiom/equiv/obs_spec.scm)
- [ ] [verify_text.scm](../../src/core/verify/verify_text.scm)
- [ ] [analyze_diff.scm](../../src/core/verify/analyze_diff.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/compiler/test_verify_text.scm`（拡充：AArch64 / Wasm32 対応）
- [ ] `tests/compiler/test_analyze_diff.scm`（拡充：AArch64 逆アセンブル / CFG 差分）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1344-axiom-multi-target-obs-and-verify-text`

> （`polish-issue` フェーズで詳細化予定）

1. [obs_spec.scm](../../src/axiom/equiv/obs_spec.scm) に `wasm32-obs`・`win64-amd64-obs`・`darwin-arm64-obs` の組み込み `define-obs-spec` テンプレートを追加する（TCB 境界不変）。
2. [verify_text.scm](../../src/core/verify/verify_text.scm) の ELF64 パーサで `EM_AARCH64 (183)` を正式受理し、AArch64 `.o` / ELF の 1:1 `.text` 突合と、Wasm32 Code セクション関数ボディの 1:1 バイト突合（`verify-wasm-code-bytes`）を実装する。
3. [analyze_diff.scm](../../src/core/verify/analyze_diff.scm) に固定長 32-bit AArch64 命令デコーダ＆分岐ターゲット CFG 復元を追加し、AArch64 の回帰・最適化差分を診断可能にする。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `wasm32-obs` / `win64-amd64-obs` / `darwin-arm64-obs` の各 `define-obs-spec` が TCB カーネル上で正常動作し、callee-saved / 予約レジスタ破壊を確実に拒否すること
- [ ] `--verify-text` および `--analyze-diff` が x86-64 に加え AArch64 ELF64（`EM_AARCH64=183`）および Wasm32 バイナリの 1 バイト改ざんを `AXIOM-VERIFY-TEXT-FAIL` で確実に検出すること
- [ ] `make test_verify_text`、`make test_analyze_diff`、`make test_axiom_kernel`、`make verify_kernel_boundary`、`./bootstrap.sh` がすべて PASS すること
