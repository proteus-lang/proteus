---
ID: 1159
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 212 識別子エイリアス束縛構文（alias）の実装 (ID: 1159)

## 1. 概要 / Summary

R7RS-large Yellow Docket 仕様である **SRFI 212（Aliases）** を実装する。
変数束縛および構文キーワード束縛の双方に対して、元の束縛を直接別名へ結び付ける（ミュータブル変数に対する `set!` 共有やマクロキーワードの別名定義を含む）`(alias <identifier1> <identifier2>)` 構文をサポートする。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.3 Yellow Docket / SRFI 212）
  - [SRFI 212 公式仕様](https://srfi.schemers.org/srfi-212/srfi-212.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`src/frontends/scheme/020_macro_expander.scm`](../../src/frontends/scheme/020_macro_expander.scm)
- [ ] [`src/frontends/scheme/025_top_level.scm`](../../src/frontends/scheme/025_top_level.scm)
- [ ] [`src/frontends/scheme/028_desugar_bindings.scm`](../../src/frontends/scheme/028_desugar_bindings.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `lib/srfi/212.sld`（新規）
- [ ] `tests/srfi/`（SRFI 212 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1159-implement-srfi-212-identifier-aliasing`

1. （`/polish-issue` フェーズでマクロ・変数・ライブラリ `export` 間のエイリアス解決設計を策定）
   - 構文キーワードおよび変数束縛の識別子エイリアスをフロントエンド展開器・スコープ解決・インタプリタ評価器へ組み込む。
   - 自己エイリアスや循環エイリアスのエラー検出を含む `(srfi 212)` を整備する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 212)` の `alias` 構文が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で正常動作すること
- [ ] 変数・構文キーワード・`set!` 共有・内部定義を含む SRFI 64 テストが全モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 212 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
