---
ID: 1157
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] SRFI 188 スプライシング局所マクロ構文（splicing-let-syntax / splicing-letrec-syntax）の実装 (ID: 1157)

## 1. 概要 / Summary

R7RS-large Yellow Docket 仕様である **SRFI 188（Splicing binding constructs for syntactic keywords）** を実装する。
定義文脈において内部定義（`define`, `define-syntax` 等）を局所スコープに閉じ込めず外側スコープへスプライシング展開できる `splicing-let-syntax` および `splicing-letrec-syntax` をマクロ展開器・脱糖パス・各実行エンジンへ実装する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.3 Yellow Docket / SRFI 188）
  - [SRFI 188 公式仕様](https://srfi.schemers.org/srfi-188/srfi-188.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`src/frontends/scheme/020_macro_expander.scm`](../../src/frontends/scheme/020_macro_expander.scm)
- [ ] [`src/frontends/scheme/028_desugar_bindings.scm`](../../src/frontends/scheme/028_desugar_bindings.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm)
- [ ] [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm)
- [ ] `lib/srfi/188.sld`（新規）
- [ ] `tests/srfi/test_srfi_188.scm`（新規）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1157-implement-srfi-188-splicing-let-syntax`

1. **AOT マクロ展開器 (`src/frontends/scheme/020_macro_expander.scm`)**:
   - コア構文・予約語リスト（L28, L519）、alpha-rename（L682）、ディスパッチ（L950-953）に `splicing-let-syntax` / `splicing-letrec-syntax` を追加し、`expand-let-syntax-lex` を再利用して `(begin ...)` 展開結果が外側定義文脈（`025_top_level.scm` / `028_desugar_bindings.scm`）へスプライスされるようにする。
2. **動的インタプリタ (`lib/core/eval.scm`)**:
   - `core-syntax`（L970付近）および `%hyg-*` マッピング（L2599, L3415付近）に `splicing-let-syntax` / `splicing-letrec-syntax` を登録する。
   - `%eval-body`（L2800-2860付近）の内部定義スキャンループにて、定義文脈での `splicing-let-syntax` / `splicing-letrec-syntax` が外側フレームの `insert-local!` へ内部定義（`define` / `define-values` / `define-syntax` 等）をスプライスしつつ、束縛マクロは本体のみに限定されるよう実装する。
   - `%eval-core`（L3308付近）ではトップレベル・式文脈の `splicing-let-syntax` / `splicing-letrec-syntax` を処理する。
3. **VM / CNG フォールバック登録 (`src/vm/bytecode_compiler.scm`, `src/driver/compile_and_go.scm`)**:
   - `bytecode_compiler.scm:2205` の動的マクロ判定リストと `compile_and_go.scm:89` の特殊構文リストに `splicing-let-syntax` / `splicing-letrec-syntax` を追加する。
4. **ライブラリ定義・テスト・準拠表更新**:
   - `lib/srfi/188.sld` を新設し、`splicing-let-syntax` / `splicing-letrec-syntax` をエクスポートする。
   - `tests/srfi/test_srfi_188.scm` を新設し、トップレベル定義スプライス・内部定義スプライス・相互再帰（`splicing-letrec-syntax`）・式文脈・局所マクロの非漏洩を検証する。
   - `docs/ref_r7rs_compliance.md` L375 の SRFI 188 ステータスを `◎` に更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `splicing-let-syntax` および `splicing-letrec-syntax`（`(srfi 188)`）が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` で正常動作すること
- [x] 定義文脈・式文脈両方を網羅した `tests/srfi/test_srfi_188.scm` が全 4 実行モードで 11/11 (100%) PASS すること
- [x] `docs/ref_r7rs_compliance.md` の SRFI 188 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`（546 ファイル）, `make test_lint_sexpr`（27/27）が PASS すること
