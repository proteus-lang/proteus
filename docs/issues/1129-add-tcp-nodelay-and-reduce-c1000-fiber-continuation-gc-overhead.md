---
ID: 1129
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 106 `TCP_NODELAY` 対応 ＆ `c = 1,000` 待機ファイバ継続 GC 走査負荷削減 (ID: 1129)

## 1. 概要 / Summary
[Issue #1127 ネットワークベンチマーク](../../benchmarks/network/RESULTS.md) において、`Proteus AOT ELF` は `c = 64` で `51,440.2 req/s` (`24.5 MiB`) と Erlang (`46,460.1 req/s`) を上回る一方、`c = 1,000` では `21,702.2 req/s` (`55.8 MiB`, `p99 = 114.5 ms`) へ低下した（Python `selectors` は `13.9 MiB`・`33,544.1 req/s`）。

調査により以下の 2 要因が確認された：
1. [lib/core/socket.scm](../../lib/core/socket.scm) に `TCP_NODELAY` 設定手段がなく、M2 サーバが Nagle / Delayed ACK の影響を受けうる点（4 言語対照サーバはすべて設定済み）。
2. 1,000 本の待機ファイバが `%raw-call/cc` の保存スタックをヒープ上に常駐させるため、Minor GC ごとの走査対象が増加し `c = 1,000` の `p99` とスループットが劣化する点。

本 Issue では `socket-set-nodelay!` を追加するとともに、待機継続・保存スタックのコンパクト化または世代隔離により `c = 1,000` スケーリングを改善する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.2 / §4.6 / §5.2 ネットワークランタイム仕様](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1127 (M2 並行 HTTP サーバ & 多重接続ベンチマーク: クローズ済み)](closed/1000-1499/1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../benchmarks/network/RESULTS.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/socket.scm](../../lib/core/socket.scm) ＆ [lib/srfi/106.sld](../../lib/srfi/106.sld) ＆ [src/driver/interpreter_large_libs.scm](../../src/driver/interpreter_large_libs.scm) ＆ [src/driver/jit.scm](../../src/driver/jit.scm) — `*ipproto-tcp*` / `TCP_NODELAY` 定数 ＆ `socket-set-nodelay!` 追加・公開
- [ ] [lib/core/green_thread.scm](../../lib/core/green_thread.scm) ＆ [src/backends/x86_64/141_backend_x86_gc.scm](../../src/backends/x86_64/141_backend_x86_gc.scm) — 待機ファイバ継続のスタックサイズ縮小／GC 走査コスト削減検討・改善
- [ ] [examples/http/concurrent_http_server.scm](../../examples/http/concurrent_http_server.scm) — 接続受理時の `(socket-set-nodelay! peer #t)` 有効化
- [ ] [benchmarks/network/RESULTS.md](../../benchmarks/network/RESULTS.md) ＆ [benchmarks/BASELINE.md](../../benchmarks/BASELINE.md) — 再計測結果記録

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1129-add-tcp-nodelay-and-reduce-c1000-fiber-continuation-gc-overhead`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `socket-set-nodelay!` が SRFI 106 拡張として全実行モード（AOT ELF / インタプリタ群）で利用可能になり、`concurrent_http_server.scm` で有効化されていること
- [ ] `c = 1,000` 並行 HTTP/1.1 ベンチマークの `Proteus AOT ELF (M2)` スループットおよび `p99` レイテンシ・Peak RSS が改善すること（`errors = 0`）
- [ ] `test_m2_concurrent_http`, `test_srfi_18`, `test_srfi_106`, `923/923×4`, `./bootstrap.sh`, `make test_fast`, `bash .githooks/pre-commit` が 100% PASS すること
