---
ID: 1173
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 88 キーワードオブジェクト（Keyword Objects）の実装 (ID: 1173)

## 1. 概要 / Summary

実践的・基盤的 SRFI である **SRFI 88（Keyword objects）** を実装する。
自己評価型のキーワードオブジェクト（`foo:` 記法、`keyword?`, `keyword->string`, `string->keyword`）を S 式リーダー・プリンタ・フロントエンド脱糖・評価器および `(srfi 88)` ライブラリへ実装し、後続の SRFI 89（名前付き引数）の前提基盤を整備する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 88）
  - [SRFI 88 公式仕様](https://srfi.schemers.org/srfi-88/srfi-88.html)
  - 関連 Issue: [1174-implement-srfi-89-optional-positional-and-named-parameters.md](1174-implement-srfi-89-optional-positional-and-named-parameters.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`lib/core/reader.scm`](../../lib/core/reader.scm)
- [ ] [`lib/core/printer.scm`](../../lib/core/printer.scm)
- [ ] `lib/core/keyword.scm`（新規）
- [ ] `lib/srfi/88.sld`（新規）
- [ ] [`src/frontends/scheme/030_desugar.scm`](../../src/frontends/scheme/030_desugar.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] `tests/srfi/`（SRFI 88 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1173-implement-srfi-88-keyword-objects`

1. （`/polish-issue` フェーズで既存のシンボル表現・R7RS リーダー互換性・自己評価型扱いの詳細設計を策定）
   - `symbol?` と明確にディスジョイントなキーワードオブジェクト表現と、`foo:` 構文（非 R7RS-strict 互換と既存テスト無影響の検証）を実装する。
   - `keyword?`, `keyword->string`, `string->keyword` と `(srfi 88)` を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 88)` およびキーワードリテラル自己評価・`read`/`write` ラウンドトリップが AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で正常動作すること
- [ ] R7RS-small 既存 923 テストへの回帰がなく、SRFI 88 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 88 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
