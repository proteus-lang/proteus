---
ID: 1125
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] HTTP リクエスト処理における短期アロケーション削減 ＆ `p99` GC レイテンシスパイク抑制 (ID: 1125)

## 1. 概要 / Summary
[Issue #1122 ネットワークベンチマーク](../../benchmarks/network/RESULTS.md) の HTTP/1.1 Keep-Alive 計測では、`eval` / `trace` / `cng` で `p50` 約 `300 us` に対し `p99` が `1,298–1,338 us`（約 4.3 倍）、`vm` / `tiered` でも `p99` が `163–167 us`（AOT ELF `127.5 us`）へ拡大している。

毎リクエスト実行される `date->string (current-date 0)`・`bytestring-split`・`string-append`・`bytevector-append` の短期オブジェクト大量生成を抑制するため、RFC 9110 `Date:` ヘッダの 1 秒粒度キャッシュ、および HTTP レスポンス組み立ての事前確保バッファ／ゼロコピー連結を導入し、`p99` スパイクを低減する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../benchmarks/network/RESULTS.md)
  - [Issue #1122 (DSN-38 Examples ベンチマーク比較: クローズ済み)](closed/1000-1499/1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python.md)
  - [Issue #1119 (SRFI 19 / HTTP Example: クローズ済み)](closed/1000-1499/1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)
  - [DSN-38 TCP / HTTP サーバ ＆ ネットワーク基盤設計書](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [examples/http/minimal_http_server.scm](../../examples/http/minimal_http_server.scm) — RFC 9110 `Date:` 1 秒キャッシュ・レスポンス組立の一括バッファリング
- [ ] [lib/core/time_srfi19.scm](../../lib/core/time_srfi19.scm) — `current-date` / `date->string` の不要な短期アロケーション削減
- [ ] [lib/core/bytestring.scm](../../lib/core/bytestring.scm) — HTTP ヘッダ分割・結合パスの低アロケーション化
- [ ] `tests/srfi/` — 正当性・回帰テスト追加予定

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1125-reduce-http-per-request-allocations-and-p99-gc-spikes`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] RFC 9110 `Date:` ヘッダの秒単位キャッシュおよびレスポンス組立のアロケーション削減により、既存の HTTP 意味論（Keep-Alive・RFC 9110 日時正確性）を維持したままヒープ割り当て量が削減されること
- [ ] `benchmarks/network/run_network_bench.py` の HTTP/1.1 Keep-Alive 計測において `p99` テールレイテンシが改善すること
- [ ] `make test_srfi_19_27_m1`, `make test_srfi_207`, `make test_r7rs_jit_cng` および全品質ゲートを通過すること
