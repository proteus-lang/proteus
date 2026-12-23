---
ID: 1156
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 139 構文パラメータ（define-syntax-parameter / syntax-parameterize）の実装 (ID: 1156)

## 1. 概要 / Summary

R7RS-large Yellow Docket 仕様である **SRFI 139（Syntax Parameters）** を実装する。
衛生的マクロにおいてレキシカルかつ制御された形で再束縛可能な構文パラメータ構文 `define-syntax-parameter` および `syntax-parameterize` を、AOT フロントエンドと動的インタプリタ群（VM / Tiered / CNG / `eval`）へ統合する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.3 Yellow Docket / SRFI 139）
  - [SRFI 139 公式仕様](https://srfi.schemers.org/srfi-139/srfi-139.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`src/frontends/scheme/020_macro_expander.scm`](../../src/frontends/scheme/020_macro_expander.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm)
- [ ] [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm)
- [ ] `lib/srfi/139.sld`（新規）
- [ ] `tests/srfi/test_srfi_139.scm`（新規）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1156-implement-srfi-139-syntax-parameters`

1. **マクロ展開器 (`src/frontends/scheme/020_macro_expander.scm`) への統合**:
   - `define-syntax-parameter` を構文パラメータセル（mutable cell を保持したマクロエントリ）として登録する。
   - `syntax-parameterize` 展開時に、対象が構文パラメータであることを検証（非構文パラメータはコンパイルエラー）し、動的・レキシカルスコープで一時的にセルを差し替え、`body` 展開完了後に元へ復元する（ネスト再束縛対応）。
2. **動的評価系 (`lib/core/eval.scm`, `src/vm/bytecode_compiler.scm`, `src/driver/compile_and_go.scm`)**:
   - `eval` 側のマクロ環境でも同様に `define-syntax-parameter` / `syntax-parameterize` をサポートし、全モードパリティを確保する。
3. **`lib/srfi/139.sld` とテストスイートの作成**:
   - `define-syntax-parameter`, `syntax-parameterize` をエクスポートする `lib/srfi/139.sld` を作成する。
   - `tests/srfi/test_srfi_139.scm`（基本展開、ネスト再束縛、衛生マクロ内からの `abort`/`return` 相当パターン、負例）を作成し、検証する。
4. **`docs/ref_r7rs_compliance.md` 更新と品質ゲート実行**:
   - SRFI 139 のステータスを `◎` に更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `define-syntax-parameter` および `syntax-parameterize`（`(srfi 139)`）が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で正常動作すること
- [ ] 衛生マクロ内からのアナフォリック展開（`abort` / `return` 等）およびネスト再束縛を検証するテストが全モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 139 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
