---
ID: 1167
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 222 複合オブジェクト（Compound Objects）ライブラリの実装 (ID: 1167)

## 1. 概要 / Summary

R7RS-large Orange / Hypnos Docket 仕様である **SRFI 222（Compound Objects）** を実装する。
複数のサブオブジェクトを集約・合成する複合オブジェクト型（`make-compound`, `compound?`, `compound-subobjects`, `compound-length`, `compound-ref`, `compound-map`, `compound-filter`, `compound-predicate`, `compound-access` 等）を提供する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.4 Orange / Hypnos Docket / SRFI 222）
  - [SRFI 222 公式仕様](https://srfi.schemers.org/srfi-222/srfi-222.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/compound.scm`（新規）
- [ ] `lib/srfi/222.sld`（新規）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 222 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1167-implement-srfi-222-compound-objects`

1. （`/polish-issue` フェーズでネスト平坦化・ディスジョイントレコード設計を策定）
   - `<compound>` レコード型、フラット化コンストラクタ、述語・アクセサ・写像/フィルタ手続きを実装する。
   - `(srfi 222)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 222)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 222 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 222 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
