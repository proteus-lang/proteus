---
ID: 1128
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] `epoll` 持続登録化による SRFI 18 + SRFI 106 毎リクエスト `EPOLL_CTL` 削減 (ID: 1128)

## 1. 概要 / Summary
[Issue #1127 ネットワークベンチマーク](../../benchmarks/network/RESULTS.md) の M2 並行 HTTP/1.1 Keep-Alive 計測において、[lib/core/green_thread.scm](../../lib/core/green_thread.scm) は `-EAGAIN` による待機のたびに `sys-epoll-ctl EPOLL_CTL_ADD`、起床のたびに `sys-epoll-ctl EPOLL_CTL_DEL` を毎回実行している。一方、Go (`netpoller`) や Python (`selectors`) の対照実装ではソケット接続時に一度だけ登録して使い回している。

本 Issue では、`EPOLLIN | EPOLLET`（エッジトリガ）または持続登録＋`socket-close` 時のみの明示解除へ移行することで、1 リクエストあたり 2 回の `epoll_ctl` システムコールを削減し、`c = 64 / 256 / 1,000` 全並列度におけるスループットと `p99` レイテンシを引き上げる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.6 / §5.2 ネットワークランタイム仕様](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1127 (M2 並行 HTTP サーバ & 多重接続ベンチマーク: クローズ済み)](closed/1000-1499/1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../benchmarks/network/RESULTS.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/green_thread.scm](../../lib/core/green_thread.scm) — `epoll` 持続登録・エッジトリガまたは `EPOLLONESHOT` / 解除フック、`socket-close` 時の登録解除サポート
- [ ] [lib/core/socket.scm](../../lib/core/socket.scm) — ソケットクローズ／非ブロッキング連携における FD 登録ライフサイクル統合
- [ ] [tests/srfi/test_srfi_18.scm](../../tests/srfi/test_srfi_18.scm) ＆ [tests/runtime/test_m2_concurrent_http.py](../../tests/runtime/test_m2_concurrent_http.py) — 持続登録・FD クローズ時リーク防止テスト拡充
- [ ] [benchmarks/network/RESULTS.md](../../benchmarks/network/RESULTS.md) ＆ [benchmarks/BASELINE.md](../../benchmarks/BASELINE.md) — 再計測結果記録

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1128-implement-persistent-epoll-registration-for-srfi18-sockets`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Keep-Alive 接続中の連続リクエスト処理で毎回の `EPOLL_CTL_ADD` / `EPOLL_CTL_DEL` が発生せず、`socket-close` 時に確実に FD が解除されること
- [ ] M2 並行 HTTP/1.1 ベンチマーク（`c = 64 / 256 / 1,000`）で `errors = 0` を維持しつつスループット向上または `p99` 改善が確認されること
- [ ] `test_srfi_18`, `test_m2_concurrent_http`, `test_srfi_106`, `923/923×4`, `./bootstrap.sh`, `make test_fast`, `bash .githooks/pre-commit` が 100% PASS すること
