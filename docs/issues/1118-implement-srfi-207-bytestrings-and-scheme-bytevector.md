---
ID: 1118
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DSN-38 Step 1-4: SRFI 207 (Bytestrings) ＆ R7RS-large (scheme bytevector) 実装 (ID: 1118)

## 1. 概要 / Summary
[DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 1（Step 1-4）として、UTF-8 文字列の `O(n)` `string-ref` 走査による HTTP パース劣化（`O(n^2)`）を回避し、かつネットワークバイトオーダー処理・Hex/Base64 変換を言語標準に則って提供するため、**SRFI 207 (`(srfi 207)`) Bytestrings** および **R7RS-large / R6RS `(scheme bytevector)`** を実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §2.2 / §4.4 / §7.2](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/bytevector.scm](../../lib/core/bytevector.scm)
- [ ] [lib/core/eval.scm](../../lib/core/eval.scm)
- [ ] [docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md)
- [ ] `lib/core/bytestring.scm`（新規予定）
- [ ] `lib/srfi/207.sld`（新規予定）
- [ ] `lib/scheme/bytevector.sld`（新規予定）
- [ ] `tests/srfi/test_srfi_207.scm`（新規予定）
- [ ] [mk/test_runtime.mk](../../mk/test_runtime.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1118-implement-srfi-207-bytestrings-and-scheme-bytevector`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] SRFI 207 主要 API（`bytestring`, `make-bytestring`, `bytestring->list`, `bytestring=?`, `bytestring<?`, `bytestring-index`, `bytestring-index-right`, `bytestring-break`, `bytestring-span`, `bytestring-split`, `bytestring-join`, `bytestring-starts-with?`, `bytestring-ends-with?`, `bytestring-replace`, `bytevector->hex-string`, `hex-string->bytevector`, `bytevector->base64`, `base64->bytevector`）が実装されること
- [ ] `(scheme bytevector)` の 16/32/64-bit エンディアン指定数値読み書き（`endianness`, `bytevector-u16-ref`/`set!`, `bytevector-u32-ref`/`set!`, `bytevector-u64-ref`/`set!` 等）が実装されること
- [ ] AOT ＆ 4 インタプリタモードでテスト PASS し、[docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md) 更新および `make test_r7rs_traceability` 含む全品質ゲートを通過すること
