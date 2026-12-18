---
ID: 1172
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 35 構造化例外コンディション型階層（Conditions）の実装 (ID: 1172)

## 1. 概要 / Summary

実践的・基盤的 SRFI である **SRFI 35（Conditions）** を実装する。
階層型および複合型の構造化コンディションオブジェクト（`make-condition-type`, `make-condition`, `make-compound-condition`, `extract-condition`, `define-condition-type`, `condition`, `&condition`, `&message`, `&serious`, `&error` 等）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 35）
  - [SRFI 35 公式仕様](https://srfi.schemers.org/srfi-35/srfi-35.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/condition.scm`（新規）
- [ ] [`lib/core/exception.scm`](../../lib/core/exception.scm)
- [ ] `lib/srfi/35.sld`（新規）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 35 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1172-implement-srfi-35-exception-conditions`

1. （`/polish-issue` フェーズでコンディション型レコード設計・複合コンディション抽出・既存 `guard`/`raise` 連携を策定）
   - 単一継承コンディション型・複合コンディション・標準コンディション型群（`&condition`, `&message`, `&serious`, `&error`）および構文マクロ群を実装する。
   - `(srfi 35)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 35)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 35 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 35 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
