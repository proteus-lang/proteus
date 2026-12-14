---
ID: 1119
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DSN-38 Step 1-5: SRFI 19 (UTC 日時) ＆ SRFI 27 (getrandom 乱数) 実装 ＆ M1 最小 HTTP/1.1 Example サーバ E2E 検収 (ID: 1119)

## 1. 概要 / Summary
[DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 1（Step 1-5）として、HTTP レスポンスヘッダ（RFC 9110 `Date:` / `Last-Modified:`）向けの **SRFI 19 (`(srfi 19)`) UTC 日時サブセット** およびセッション/トークン生成向けの **SRFI 27 (`(srfi 27)`) `getrandom` 連携乱数**を実装する。あわせて Stage 1 の総仕上げ（マイルストーン **M1**）として、標準仕様のみで記述された `examples/http/minimal_http_server.scm` および `examples/README.md` を作成し、Single-Source Dual Execution E2E 検収を実施する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.5 / §7.2 / §7.5 / §7.6](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1116 (SRFI 106)](1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md)
  - [Issue #1117 (SRFI 170)](1117-implement-srfi-170-posix-api-essential-subset.md)
  - [Issue #1118 (SRFI 207 & scheme/bytevector)](1118-implement-srfi-207-bytestrings-and-scheme-bytevector.md)
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/posix.scm](../../lib/core/posix.scm)
- [ ] [lib/core/eval.scm](../../lib/core/eval.scm)
- [ ] [docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md)
- [ ] `lib/core/time_srfi19.scm`（新規予定）
- [ ] `lib/srfi/19.sld`（新規予定）
- [ ] `lib/core/random.scm`（新規予定）
- [ ] `lib/srfi/27.sld`（新規予定）
- [ ] `examples/README.md`（新規予定）
- [ ] `examples/http/minimal_http_server.scm`（新規予定）
- [ ] `tests/srfi/test_srfi_19.scm` / `tests/srfi/test_srfi_27.scm`（新規予定）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] SRFI 19 UTC サブセット（`current-time`, `time-utc`, `time-monotonic`, `time-utc->date`, `date->time-utc`, `date-*`, `date->string`, `string->date`：RFC 9110 IMF-fixdate / ISO-8601 対応）が動作すること
- [ ] SRFI 27 が Linux `getrandom` システムコール（x86-64: `318`, AArch64: `278`）経由でエントロピーを取得し、`default-random-source`, `random-integer`, `random-real`, `random-source-randomize!` が動作すること
- [ ] `examples/http/minimal_http_server.scm`（および `examples/tcp/minimal_echo_server.scm`）を無改変で 4 インタプリタモードと AOT (`--target=elf` + `build/proteus_stdlib_gc.o`) の双方で起動し、Keep-Alive 連続リクエストの E2E テストが 100% 一致＆GC 非肥大で PASS すること
- [ ] [docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md) 更新および `make test_r7rs_traceability` 含む全品質ゲートを通過すること
