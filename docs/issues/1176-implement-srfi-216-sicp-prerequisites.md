---
ID: 1176
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 216 SICP 演習前提機能（runtime / parallel-execute / stream 等）の完全実装 (ID: 1176)

## 1. 概要 / Summary

現状部分サポート（`△`）となっている **SRFI 216（SICP Prerequisites）** を完全サポートする。
SICP（Structure and Interpretation of Computer Programs）演習で前提とされる `runtime`, `parallel-execute`, `test-and-set!`, `cons-stream`, `the-empty-stream`, `stream-null?`, `true`, `false`, `nil`, `random`, `amb` 等を、既存の SRFI 18（グリーンスレッド）・SRFI 27（乱数）・`(scheme time)` と連携して `(srfi 216)` として整備する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)（Section 2.5 実践的・基盤的 SRFI / SRFI 216）
  - [SRFI 216 公式仕様](https://srfi.schemers.org/srfi-216/srfi-216.html)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/core/sicp.scm`（新規）
- [ ] `lib/srfi/216.sld`（新規）
- [ ] [`lib/core/green_thread.scm`](../../lib/core/green_thread.scm)
- [ ] [`lib/core/random.scm`](../../lib/core/random.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`lib/core/eval.scm`](../../lib/core/eval.scm)
- [ ] `tests/srfi/`（SRFI 216 テストスイート追加）
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1176-implement-srfi-216-sicp-prerequisites`

1. （`/polish-issue` フェーズで SRFI 216 エクスポート全識別子の網羅と `parallel-execute` / `amb` のグリーンスレッド・`call/cc` 連携仕様を策定）
   - マイクロ秒単位 `runtime`、SRFI 18 スレッドベースの `parallel-execute`/`test-and-set!`、および SICP ストリーム/定数群を実装する。
   - `(srfi 216)` ライブラリ定義を整備し、全実行モードへ登録する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(srfi 216)` が AOT / `bin/proteus` / `--no-jit` / `bin/proteus-vm` / `bin/proteus-cng` で利用可能であること
- [ ] SRFI 64 ベースの SRFI 216 テストスイートが全実行モードで 100% PASS すること
- [ ] `docs/ref_r7rs_compliance.md` の SRFI 216 ステータスが `◎` に更新され、`make verify_zero_gauche`, `make lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
