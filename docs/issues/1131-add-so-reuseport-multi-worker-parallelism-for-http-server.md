---
ID: 1131
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] `SO_REUSEPORT` マルチワーカープロセス並列化による HTTP サーバのスケーリング拡張 (ID: 1131)

## 1. 概要 / Summary
[Issue #1127 ネットワークベンチマーク](../../benchmarks/network/RESULTS.md) では、Proteus M2 は 1 コア（M:1）実行ながら単一コアの Python `selectors` とは `c = 64 / 256 / 1,000` 全般で互角の性能（`c = 64`: AOT `51.4k`, `c = 1,000`: CNG `33.2k req/s`）を示した一方、4 コア並列で稼働する Go (`84k–97k req/s`)・Rust (`81k–116k req/s`) とはマルチコア活用の有無による差が存在する。

本 Issue では、強いランタイム制約を伴い慎重な設計検討が必要な Synapse M:N ワークスティーリング統合は見送り、**共有状態なし（Share-Nothing）で安全性・シンプルさの高い `SO_REUSEPORT` マルチワーカープロセスモデル** を SRFI 106 拡張および Example / 起動オプションとして整備し、マルチコア環境での HTTP/1.1 スループットをスケーリングさせる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.2 / §5 ネットワークランタイム仕様](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1127 (M2 並行 HTTP サーバ & 多重接続ベンチマーク: クローズ済み)](closed/1000-1499/1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../benchmarks/network/RESULTS.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/socket.scm](../../lib/core/socket.scm) ＆ [lib/srfi/106.sld](../../lib/srfi/106.sld) ＆ [src/driver/interpreter_large_libs.scm](../../src/driver/interpreter_large_libs.scm) ＆ [src/driver/jit.scm](../../src/driver/jit.scm) — Linux `*so-reuseport*` (`15`) 定数 ＆ `make-server-socket` オプション / `socket-set-reuseport!` 追加
- [ ] [lib/core/posix_srfi170.scm](../../lib/core/posix_srfi170.scm) / [lib/core/posix.scm](../../lib/core/posix.scm) — 必要に応じた `fork` / `waitpid` マルチワーカー協調支援の整備
- [ ] [examples/http/concurrent_http_server.scm](../../examples/http/concurrent_http_server.scm) ＆ [examples/README.md](../../examples/README.md) — `--workers <N>`（`SO_REUSEPORT` 並列リスン）対応
- [ ] [benchmarks/network/run_network_bench.py](../../benchmarks/network/run_network_bench.py) ＆ [benchmarks/network/RESULTS.md](../../benchmarks/network/RESULTS.md) — マルチコア比較セクション（任意）追加

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1131-add-so-reuseport-multi-worker-parallelism-for-http-server`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `SO_REUSEPORT` により複数 Proteus ワーカープロセスが同一ホスト・ポートへ独立バインドし、カーネル負荷分散で並列接続（`errors = 0`）を捌けること
- [ ] シグナル（`SIGTERM` / `SIGINT`）やワーカー終了時に孤立プロセスや FD リークを残さずクリーン終了できること
- [ ] 回帰テスト・`923/923×4`・`./bootstrap.sh`・`make test_fast`・`bash .githooks/pre-commit` が 100% PASS すること
