---
ID: 1127
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] DSN-38 M2 並行 HTTP/1.1 サーバ Example（SRFI 18 + `epoll` 自動パーク）＆ 多重接続ベンチマーク基盤拡充 (ID: 1127)

## 1. 概要 / Summary
[Issue #1122 ネットワークベンチマーク](../../benchmarks/network/RESULTS.md) では M1（単一接続・逐次 `accept` ループ）の [minimal_echo_server.scm](../../examples/tcp/minimal_echo_server.scm) / [minimal_http_server.scm](../../examples/http/minimal_http_server.scm) を計測したが、単一接続ではループバック RTT（約 `65 us`）が上限となり、並行接続下のスケジューラ・GC 停止耐性・非同期 I/O 効率の比較ができていない。

[Issue #1120](closed/1000-1499/1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md) で整備した `(srfi 18)` M:1 グリーンスレッド（`make-thread`, `thread-start!`, `green-wait-fd-readable!` / Linux `epoll` 自動パーク）を用いた **M2 並行 TCP / HTTP/1.1 サーバ Example** を新規実装し、[benchmarks/network/](../../benchmarks/network/) の `loadgen.go` と 4 言語対照サーバ（Erlang / Go / Rust / Python）へ `-concurrency 64 / 256 / 1000` 多重接続ベンチマークを追加する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.6 / §5.2 / §8 ロードマップ](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../benchmarks/network/RESULTS.md)
  - [Issue #1120 (SRFI 18 M:1 グリーンスレッド & epoll: クローズ済み)](closed/1000-1499/1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md)
  - [Issue #1122 (M1 ネットワークベンチマーク: クローズ済み)](closed/1000-1499/1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `examples/http/concurrent_http_server.scm`（新規作成予定） — SRFI 18 M:1 グリーンスレッド＋非ブロック `accept`／`O_NONBLOCK`＋`epoll` 自動パークによる M2 並行 HTTP/1.1 サーバ Example
- [ ] [examples/README.md](../../examples/README.md) — M2 並行サーバ実行方法追記
- [ ] [benchmarks/network/loadgen.go](../../benchmarks/network/loadgen.go) — `-concurrency <N>` 多重並列クライアントゴルーチン対応
- [ ] `benchmarks/network/servers/http_server_concurrent.{erl,go,rs,py}`（または既存サーバ群の並行接続対応）
- [ ] [benchmarks/network/run_network_bench.py](../../benchmarks/network/run_network_bench.py) / [benchmarks/network/RESULTS.md](../../benchmarks/network/RESULTS.md) — `c=64 / 256 / 1000` 並行計測モード追加
- [ ] [mk/test_runtime.mk](../../mk/test_runtime.mk) — M2 並行 HTTP サーバ E2E 回帰テスト追加予定

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `examples/http/concurrent_http_server.scm` が全 4 インタプリタモード＋`proteus-vm`＋AOT ELF で動作し、1,000 同時 Keep-Alive 接続（`-EAGAIN` 時 `epoll` パーク＋GC 共存）を 0 エラーで処理できること
- [ ] `benchmarks/network/loadgen.go` および対照サーバ（Erlang / Go / Rust / Python）での同時接続 64 / 256 / 1,000 ベンチマーク結果が `benchmarks/network/RESULTS.md` に記録されること
- [ ] 全リンク検証・`test_srfi_18`・`bash .githooks/pre-commit` を通過すること
