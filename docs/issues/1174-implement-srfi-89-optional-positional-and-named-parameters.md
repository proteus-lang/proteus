---
ID: 1174
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 89 省略可能位置引数・名前付き引数構文（define* / lambda*）の実装 (ID: 1174)

## 1. 概要 / Summary

実践的・基盤的 SRFI である **SRFI 89（Optional positional and named parameters）** を実装する。
デフォルト値付き省略可能位置引数、キーワードによる名前付き引数、およびレスト引数を柔軟に組み合わせられる `define*` と `lambda*` 構文を、SRFI 88 キーワードオブジェクト（[Issue #1173](1173-implement-srfi-88-keyword-objects.md)）と連携して提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 89）
  - [SRFI 89 公式仕様](https://srfi.schemers.org/srfi-89/srfi-89.html)
  - 前提 Issue: [1173-implement-srfi-88-keyword-objects.md](1173-implement-srfi-88-keyword-objects.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/opt_params.scm`（新規）
- [ ] `lib/srfi/89.sld`（新規）
- [ ] [`src/frontends/scheme/020_macro_expander.scm`](../../src/frontends/scheme/020_macro_expander.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] `tests/srfi/`（SRFI 89 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1174-implement-srfi-89-optional-positional-and-named-parameters`

1. （`/polish-issue` フェーズで `lambda*` パラメータリスト構文解析と実行時キーワードディスパッチ設計を策定）
   - SRFI 88 キーワードオブジェクトを用いて `lambda*` / `define*` を衛生マクロまたはコンパイラ拡張として実装する。
   - 重複キーワード・未知キーワード・必須引数不足時のエラー検証を含め、`(srfi 89)` を全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 89)` の `lambda*` / `define*` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で正常動作すること
- [ ] SRFI 64 ベースの SRFI 89 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 89 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
