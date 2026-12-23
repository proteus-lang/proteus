---
ID: 1159
種別: Feature
優先度: Low
ステータス: Closed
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
- [ ] [`src/vm/bytecode_compiler.scm`](../../src/vm/bytecode_compiler.scm)
- [ ] [`src/driver/compile_and_go.scm`](../../src/driver/compile_and_go.scm)
- [ ] `lib/srfi/212.sld`（新規）
- [ ] `tests/srfi/test_srfi_212.scm`（新規）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1159-implement-srfi-212-identifier-aliasing`

1. **AOT マクロ展開器 (`src/frontends/scheme/020_macro_expander.scm`)**:
   - `core-form-or-primitive?` および `%mac-hygiene-sensitive-sym?` に `alias` を追加する。
   - トップレベル（`expand-macros-in-forms-with-env`）および内部定義（`safe-macro-expand-body`）で `(alias <new-id> <old-id>)` を処理する：
     - 自己エイリアス（`<new-id> == <old-id>`）や不正構文をコンパイル時エラーとして検出する。
     - `<old-id>` が `macro-table` に登録された構文キーワードであれば、同じトランスフォーマを `<new-id>` で登録する。
     - それ以外（変数・コア構文）の場合は、同一スコープ内の後続フォームにおいて識別子 `<new-id>`（参照・呼び出し・`set!` 対象を含む）を `<old-id>` へ解決する（ミュータブル変数の `set!` 共有を実現）。
2. **動的評価系 (`lib/core/eval.scm`)**:
   - `core-syntax` および `%hyg-*` マッピングに `alias` を登録する。
   - `%eval-body`（内部定義）および `%eval-core`（トップレベル）にて `(alias <new-id> <old-id>)` を実装し、マクロは同一トランスフォーマを登録、変数は同一セル共有（`set!` 共有）を行う。自己エイリアスはエラーとする。
3. **VM / CNG フォールバック (`src/vm/bytecode_compiler.scm`, `src/driver/compile_and_go.scm`)**:
   - `%vm-uses-dynamic-macro?` および `*cng-ssot-fallback-syms*` に `alias` を追加する。
4. **ライブラリ定義・テスト・準拠表更新**:
   - `lib/srfi/212.sld` を新設して `alias` をエクスポートする。
   - `tests/srfi/test_srfi_212.scm` を新設し、変数エイリアス・関数エイリアス・マクロエイリアス・`set!` 共有・内部定義・自己エイリアスエラーを全 4 実行モードで検証する。
   - `docs/ref_r7rs_compliance.md` L377 の SRFI 212 ステータスを `◎` に更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(srfi 212)` の `alias` 構文が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` で正常動作すること
- [x] 変数・構文キーワード・`set!` 共有・内部定義を含む `tests/srfi/test_srfi_212.scm` が全 4 モードで 8/8 (100%) PASS すること
- [x] `docs/ref_r7rs_compliance.md` の SRFI 212 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`（547 ファイル）, `make test_lint_sexpr`（27/27）が PASS すること
