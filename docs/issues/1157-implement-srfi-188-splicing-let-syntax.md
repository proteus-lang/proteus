---
ID: 1157
種別: Feature
優先度: Medium
ステータス: Open (New)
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
- [ ] `lib/srfi/188.sld`（新規）
- [ ] `tests/srfi/`（SRFI 188 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1157-implement-srfi-188-splicing-let-syntax`

1. （`/polish-issue` フェーズで定義文脈 vs 式文脈での `begin` スプライシング展開規則を策定）
   - 既存 `let-syntax` / `letrec-syntax` 展開器を拡張し、展開結果が `(begin ...)` として外側の定義文脈へスプライスされるよう実装する。
   - 相互再帰・トップレベル・内部定義・式コンテキストの全ケースについて全実行モードでの一貫性を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `splicing-let-syntax` および `splicing-letrec-syntax`（`(srfi 188)`）が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で正常動作すること
- [ ] 定義文脈・式文脈両方を網羅した SRFI 64 テストが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 188 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
