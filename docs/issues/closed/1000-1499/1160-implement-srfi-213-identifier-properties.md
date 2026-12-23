---
ID: 1160
種別: Feature
優先度: Low
ステータス: Closed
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
- [ ] `lib/core/id_props.scm`（新規・識別子プロパティレジストリ）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] `lib/srfi/213.sld`（新規）
- [ ] `tests/srfi/test_srfi_213.scm`（新規）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1160-implement-srfi-213-identifier-properties`

1. **識別子プロパティ基盤 (`lib/core/id_props.scm`) の実装**:
   - `(identifier, key) -> value` テーブルを保持する純粋 Scheme 実装（`%id-prop-set!`, `identifier-property`, `identifier-property?`, `identifier-properties`）を作成し、`mk/sources.mk`（`PROTEUS_LARGE_LIBS` / `INTERP_LARGE_LIBS`）へ登録する（Proteus 分割コンパイル制約準拠）。
2. **`lib/srfi/213.sld` の作成**:
   - `(srfi 213)` を定義し、`(include "../core/id_props.scm")` と衛生マクロ `define-property`（`(define-property <id> <key> <expr>)`）および参照手続き（`identifier-property`, `identifier-property?`, `identifier-properties`）をエクスポートする。
   - トップレベル・内部定義文脈の両方で動作するよう、`define-property` は定義位置でも安全に評価可能な形式とする。
   - 将来 Issue `#1066`（`syntax-case`）導入時には、このレジストリをコンパイル時 `lookup` へそのまま接続できる構成とする。
3. **テストと準拠表更新**:
   - `tests/srfi/test_srfi_213.scm` を新設し、単一・複数キー登録、上書き、未登録キーの既定値、`identifier-property?`、複数識別子間の独立性、内部定義およびマクロ展開経由の `define-property` を全 4 実行モード（`bin/proteus`, `--no-jit`, `bin/proteus-vm`, AOT）で検証する。
   - `docs/ref_r7rs_compliance.md` L378 の SRFI 213 ステータスを `◎` に更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 213)` の `define-property` およびプロパティ参照機構が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` で正常動作すること
- [x] 単一・複数キー登録・上書き・未登録キー・内部定義を検証する `tests/srfi/test_srfi_213.scm` が全 4 モードで 18/18 (100%) PASS すること
- [x] `docs/ref_r7rs_compliance.md` の SRFI 213 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`（548 ファイル）, `make test_lint_sexpr`（27/27）が PASS すること
