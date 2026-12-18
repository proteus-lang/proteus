---
ID: 1152
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 144 / (scheme flonum) 浮動小数点数専用演算ライブラリの実装 (ID: 1152)

## 1. 概要 / Summary

R7RS-large Tangerine Edition 必須ライブラリである **SRFI 144 / `(scheme flonum)`** を実装する。
Proteus ではすでに `<flonum>`・[`lib/core/ieee754.scm`](../../lib/core/ieee754.scm)・[`lib/core/math.scm`](../../lib/core/math.scm) が実装されているため、これらを基盤として数学定数・コンストラクタ・アクセサ・述語・四則演算・指数/対数/三角/双曲線/特殊関数群（`fl+`, `fl*`, `flfma`, `flsqrt`, `flsin`, `flgamma` 等）を提供する。また、[`ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の旧備考記述もあわせて最新化する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.2 Tangerine Edition / SRFI 144）
  - [SRFI 144 公式仕様](https://srfi.schemers.org/srfi-144/srfi-144.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/flonum.scm`（新規）
- [ ] `lib/srfi/144.sld`（新規）
- [ ] `lib/scheme/flonum.sld`（新規）
- [ ] [`lib/core/ieee754.scm`](../../lib/core/ieee754.scm)
- [ ] [`lib/core/math.scm`](../../lib/core/math.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 144 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1152-implement-srfi-144-flonums-and-scheme-flonum`

1. （`/polish-issue` フェーズで詳細な設計・関数一覧・AOT/VM/JIT/CNG 登録方針を策定）
   - 既存の `<flonum>` / IEEE 754 演算基盤を活用し、SRFI 144 の定数・述語・算術・特殊関数を実装する。
   - `(srfi 144)` および `(scheme flonum)` ライブラリ定義とトレーサビリティコメントを整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 144)` および `(scheme flonum)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 144 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 144 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
