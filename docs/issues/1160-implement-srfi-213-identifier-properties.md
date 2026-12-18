---
ID: 1160
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 213 識別子プロパティ登録・参照メタ構文（Identifier Properties）の実装 (ID: 1160)

## 1. 概要 / Summary

R7RS-large Yellow Docket 仕様である **SRFI 213（Identifier Properties）** を実装する。
コンパイル時環境において識別子に対してキー付きメタデータ（プロパティ）を関連付ける `define-property` およびそれを手続き的マクロ展開時に参照する機構を提供し、拡張可能な型・パターン・構造体マクロ基盤を整備する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.3 Yellow Docket / SRFI 213）
  - [SRFI 213 公式仕様](https://srfi.schemers.org/srfi-213/srfi-213.html)
  - 前提候補 Issue: [1066-implement-r6rs-syntax-case-and-native-define-macro.md](1066-implement-r6rs-syntax-case-and-native-define-macro.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`src/frontends/scheme/020_macro_expander.scm`](../../src/frontends/scheme/020_macro_expander.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `lib/srfi/213.sld`（新規）
- [ ] `tests/srfi/`（SRFI 213 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1160-implement-srfi-213-identifier-properties`

1. （`/polish-issue` フェーズで Issue `#1066` 構文オブジェクト／コンパイル時環境との統合方式を策定）
   - コンパイル時識別子テーブルへ `(identifier, key) -> value` プロパティ登録（`define-property`）および参照（`lookup` / `syntax-case` ルックアップ連携）を実装する。
   - ライブラリ境界を跨ぐプロパティの保存・インポート解決と全実行モードでの一貫性を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 213)` の `define-property` およびプロパティ参照機構が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で正常動作すること
- [ ] レキシカルシャドウイングやライブラリ跨ぎ参照を検証する SRFI 64 テストが全モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 213 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
