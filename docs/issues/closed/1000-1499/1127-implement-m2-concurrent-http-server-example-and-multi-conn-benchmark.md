---
ID: 1127
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] DSN-38 M2 並行 HTTP/1.1 サーバ Example（SRFI 18 + `epoll` 自動パーク）＆ 多重接続ベンチマーク基盤拡充 (ID: 1127)

## 1. 概要 / Summary
[Issue #1122〜#1126 ネットワークベンチマーク](../../../../benchmarks/network/RESULTS.md) では M1（単一接続・逐次 `accept` ループ）の [minimal_echo_server.scm](../../../../examples/tcp/minimal_echo_server.scm) / [minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm) を計測し、`Proteus AOT ELF`（`14,037 req/s`）・`Proteus cng`（`14,098 req/s`）・`Proteus tiered`（`13,339 req/s`）の優位性を確認した。しかし単一接続ではループバック RTT（約 `65–70 us`）が上限となり、多重同時接続下でのスケジューラ・`epoll` パーク・GC 停止耐性・スループットスケーリングを比較できていない。

コードベース監査の結果、M2 並行 HTTP サーバと `c = 64 / 256 / 1,000` ベンチマーク実現に向けて以下を特定した：
1. **[lib/core/green_thread.scm](../../../../lib/core/green_thread.scm)**: `(srfi 18)` M:1 グリーンスレッド（`*srfi18-max-fibers* = 16384`）および Linux `epoll` 自動パークプリミティブ（`green-wait-fd-readable!`, `green-wait-fd-writable!`）が実装済み。
2. **[lib/core/socket.scm](../../../../lib/core/socket.scm)**: 現状 `sys-listen fd 128`（1,000 同時接続時の SYN キューに過小）であり、`socket-set-nonblocking!` および `-EAGAIN` 時に自動的に待機フックを呼んで協調スイッチする仕組み（`*socket-wait-readable-hook*` / `*socket-wait-writable-hook*` による `socket-accept` / `socket-recv` / `socket-send` 非ブロッキング対応）が未統合。
3. **[benchmarks/network/](../../../../benchmarks/network/)**: `loadgen.go` および 4 言語対照サーバ（`http_server.{erl,go,rs,py}`）は単一接続モデル（`accept_loop` / 逐次）のみであるため、`-concurrency <N>` 対応と 4 言語の標準ライブラリ並行 HTTP 対照サーバ（`http_server_concurrent.{erl,go,rs,py}`）の追加が必要。

本 Issue では、`O_NONBLOCK` ＋ `epoll` 自動パーク対応ソケット連携、SRFI 18 M2 並行 HTTP/1.1 Example サーバ `examples/http/concurrent_http_server.scm`（#1125 ゼロコピー解析・1 秒 Date キャッシュ継承）、および `c = 64 / 256 / 1000` 多重接続ベンチマークスイートを実装・計測する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.6 / §5.2 / §8 ロードマップ](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../../../benchmarks/network/RESULTS.md)
  - [Issue #1120 (SRFI 18 M:1 グリーンスレッド & epoll: クローズ済み)](1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md)
  - [Issue #1122 (M1 ネットワークベンチマーク: クローズ済み)](1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python.md)
  - [Issue #1123 (CNG 組込動的 import フォールバック解消: クローズ済み)](1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import.md)
  - [Issue #1124 (Tiered JIT Tier-1 昇格拡大: クローズ済み)](1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)
  - [Issue #1125 (HTTP 短期アロケーション削減: クローズ済み)](1125-reduce-http-per-request-allocations-and-p99-gc-spikes.md)
  - [Issue #1126 (Trace/Eval 起動時間・RSS 削減: クローズ済み)](1126-optimize-trace-eval-startup-latency-and-rss-on-import.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/socket.scm](../../../../lib/core/socket.scm) ＆ [lib/srfi/106.sld](../../../../lib/srfi/106.sld) ＆ [src/driver/jit.scm](../../../../src/driver/jit.scm) — `sys-listen` バックログ拡大（`128 -> 4096`）、`socket-set-nonblocking!` / `socket-set-wait-hooks!`、`socket-accept` / `socket-recv` / `socket-send` の `-EAGAIN` 時待機フック（`epoll` パーク）連携、および CNG `keep-list` 公開
- [x] [lib/core/green_thread.scm](../../../../lib/core/green_thread.scm) — 再利用 256 イベント `epoll` バッファ、O(1) FD ウェイタベクタ (`*srfi18-epoll-fd-vec*`)、および O(1) ルートスケジューラトランポリン (`*srfi18-sched-k*`) による 1,000 同時ソケット登録時の O(N²) スタック膨張解消
- [x] [examples/http/concurrent_http_server.scm](../../../../examples/http/concurrent_http_server.scm) ＆ [examples/README.md](../../../../examples/README.md) — SRFI 18 M:1 グリーンスレッド ＋ 非ブロッキング `epoll` 自動パーク ＋ ゼロコピー HTTP/1.1 Keep-Alive サーバ Example
- [x] [benchmarks/network/loadgen.go](../../../../benchmarks/network/loadgen.go) — `-concurrency <N>` 多重並列接続ロード生成（デフォルト `1` 維持で後方互換）
- [x] [benchmarks/network/servers/](../../../../benchmarks/network/servers/)（`http_server_concurrent.{erl,go,rs,py}`） — Erlang `spawn`・Go goroutine・Rust `std::thread`・Python `selectors` 標準ライブラリによる M2 並行 HTTP/1.1 対照サーバ
- [x] [benchmarks/network/run_network_bench.py](../../../../benchmarks/network/run_network_bench.py) / [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) / [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — `c = 64 / 256 / 1,000` 並行計測セクション追加
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk) ＆ [tests/runtime/test_m2_concurrent_http.py](../../../../tests/runtime/test_m2_concurrent_http.py) — `test_m2_concurrent_http` E2E テスト登録

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-400**<br>Connection, Fiber & Header Exhaustion | 大量の同時接続や肥大化ヘッダにより、ファイバテーブル・FD・ヒープが枯渇し DoS に陥るリスク。 | `concurrent_http_server.scm` で同時アクティブ接続上限（例: `*http-max-conns* = 4096` < `*srfi18-max-fibers* = 16384`）および 1 接続あたり `*http-max-header-bytes*`（8,192 B）を強制し、`guard` + 終了処理で `socket-close` を確実に呼んで FD リークを防ぐ。 |
| **CWE-416**<br>Scratch Buffer Aliasing Across M:1 Fibers | 複数ファイバが同一 `*socket-recv-scratch*` を競合してデータ破壊を起こすリスク。 | M:1 協調マルチタスキングでは `green-wait-fd-readable!` 呼び出し（`sys-recvfrom` が `-EAGAIN` を返した後の明示ポイント）でのみコンテキストスイッチし、`sys-recvfrom` 成功直後の `(bytevector-copy buf 0 n)` 完了まで一切スイッチしないため、他ファイバによる上書きは発生しない。 |
| **CWE-703 / Resource Cleanup**<br>`epoll` Stale FD & `RLIMIT_NOFILE` | 対向ソケットが閉じられた後に `epoll` に古い FD が残存、または `c = 1000` 時に OS デフォルト `RLIMIT_NOFILE`（1024）を超過して失敗するリスク。 | `green-wait-fd-*` はワンショットまたは `EPOLL_CTL_DEL` 解除を確実に行い（ソケットクローズ前のリーク防止）、`run_network_bench.py` ではソフト `RLIMIT_NOFILE` を適切に引き上げ（最低 4096 以上）、終了時に全子サーバプロセスを `finally` でクリーンアップする。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark`

### Phase 1: 非ブロッキングソケット ＋ `epoll` 自動パーク連携 (`lib/core/socket.scm`, `lib/srfi/106.sld`, `lib/core/green_thread.scm`, `src/driver/jit.scm`)
1. **[lib/core/socket.scm](../../../../lib/core/socket.scm)**:
   - `make-server-socket` の `sys-listen` バックログを `128` から `4096` へ引き上げ（`c = 1000` バースト時の `SYN` ドロップ防止）。
   - `socket-set-nonblocking!`（`sys-fcntl fd *f-getfl* 0` → `bitwise-ior *o-nonblock*` → `sys-fcntl fd *f-setfl*`）および `socket-set-wait-hooks!`（read-wait / write-wait コールバック登録用セル）を追加し、`lib/srfi/106.sld` および `src/driver/jit.scm` `keep-list` へ登録する。
   - `socket-accept` / `socket-recv` / `socket-send` で `-EAGAIN`（`*eagain*` / `*ewouldblock*`）かつ待機フック登録済みの場合は即 `*socket-empty-bv*` 返却／エラー送出するのではなく、`(wait-read-fn fd)`（または `(wait-write-fn fd)`）で現在のグリーンスレッドを `epoll` にパークして再試行する（未登録時・通常同期モードでは従来どおりの M1 挙動を維持し、`test_srfi_106` 後方互換を 100% 保つ）。
2. **[lib/core/green_thread.scm](../../../../lib/core/green_thread.scm)**:
   - `%gt-poll-epoll!` で 1,000+ 個の同時 `fd` イベント（`maxevents = 64` 等のバッチ処理・`EPOLL_CTL_DEL` 後始末・複数イベント一括起床）が漏れなく高速に起床することを確認・補強する。

### Phase 2: M2 並行 HTTP/1.1 Example サーバ実装 (`examples/http/concurrent_http_server.scm`, `examples/README.md`)
1. **`examples/http/concurrent_http_server.scm`（Single-Source Dual Execution）**:
   - `(import (scheme base) (scheme write) (scheme process-context) (srfi 18) (srfi 106) (srfi 207) (srfi 19) (srfi 27) (scheme json))` を使用。
   - 起動時に `(socket-set-wait-hooks! green-wait-fd-readable! green-wait-fd-writable!)` と `(socket-set-nonblocking! srv #t)` を設定し、`accept` ごとに接続ソケットを非ブロッキング化して `thread-start! (make-thread (lambda () ...))` で専用ファイバを起動する。
   - リクエスト処理には Issue #1125 で確立した RFC 9110 `Date:` 1 秒キャッシュ、ゼロコピー範囲スキャナ、単一バッファ `bytevector-copy!` レスポンス組立、および `(guard (ex (else ...)) ... (socket-close peer))` を適用する。
   - CLI 引数: `[port [max-conns [max-reqs-per-conn]]]` をサポートし、自動テストでの確実な終了とベンチマーク向け無制限稼働の両立を図る。
2. **[examples/README.md](../../../../examples/README.md)**:
   - `concurrent_http_server.scm` の概要および AOT ELF / インタプリタ実行手順を追記する。

### Phase 3: 多重接続ベンチマーク基盤整備 (`benchmarks/network/`)
1. **[benchmarks/network/loadgen.go](../../../../benchmarks/network/loadgen.go)**:
   - `-concurrency <N>` フラグ（デフォルト `1`）を追加し、`N` 本の並列 Keep-Alive クライアントゴルーチンを起動して総リクエスト数・合算 `Req/s`・統合レイテンシ分布（`p50`, `p95`, `p99`）・エラー数（`errors == 0` 必須）を JSON 出力する。
2. **`benchmarks/network/servers/http_server_concurrent.{erl,go,rs,py}`**:
   - M1 版と同等仕様（`GET /health` -> `200 OK`, RFC 9110 `Date:`, `Content-Length: 3`, Keep-Alive）の **標準ライブラリのみ** による並行接続対応サーバを 4 言語分追加する：
     - `http_server_concurrent.go`: `go serveHTTP(conn)`
     - `http_server_concurrent.erl`: `spawn(fun() -> serve_http(...) end)`
     - `http_server_concurrent.rs`: `std::thread::spawn`（`c=1000` までスレッド・またはノンブロックループ可能な標準実装）
     - `http_server_concurrent.py`: `selectors.DefaultSelector` 非同期イベントループ（または `threading`）
3. **[benchmarks/network/run_network_bench.py](../../../../benchmarks/network/run_network_bench.py)**:
   - 既存 M1 ベンチマーク（`tcp-echo` / `http` `c=1`）を維持しつつ、M2 並行 HTTP ベンチマークセクション（`c = 64`, `c = 256`, `c = 1000`：`Proteus AOT ELF (M2)`, `Proteus vm (M2)`, `Proteus cng (M2)`, `Proteus tiered (M2)` vs `Rust`, `Go`, `Erlang`, `Python`）を追加し、[benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) と [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) を更新する。

### Phase 4: E2E 回帰テスト ＆ 全品質ゲート実行
1. [mk/test_runtime.mk](../../../../mk/test_runtime.mk) に `test_m2_concurrent_http` を追加し、`concurrent_http_server.scm`（AOT ELF ＋ インタプリタ）に対して複数同時並行接続（例: 64 並列 Keep-Alive ＋ パイプライニング ＋ 遅延クライアントとの共存でブロッキングしないことの確認）を検証する。
2. 全品質ゲート実行：
   - `make verify_zero_gauche && make lint_sexpr && make test_lint_sexpr && make test_r7rs_traceability && make check_scheme_no_diff`
   - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
   - `rm -f build/proteus_stdlib_gc.o && make -j4 jit cng vm build/proteus_stdlib_gc.o`
   - `make test_m2_concurrent_http && make test_srfi_18 && make test_srfi_106 && make test_srfi_19_27_m1 && make test_http_alloc_and_date_cache && make test_r7rs_jit_cng && make test_fast && bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `examples/http/concurrent_http_server.scm` が `AOT ELF`・`proteus-vm`・`proteus-cng`・`proteus --mode=tiered` 等で単一ソース動作し、非ブロッキング `epoll` 自動パークにより `c = 64 / 256 / 1,000` 同時 Keep-Alive 接続（GC 共存含む）を `errors = 0` で処理できること
- [x] `benchmarks/network/loadgen.go`（`-concurrency 64 / 256 / 1000`）および 4 言語並行対照サーバによる計測結果が [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) および [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録されること（`c = 64` AOT `51,440 req/s`・CNG `47,980 req/s`、`c = 256` AOT `29,470 req/s`・CNG `21,993 req/s`、`c = 1,000` CNG `33,240 req/s`・AOT `21,702 req/s`、全ターゲット `errors = 0`）
- [x] 既存 M1 テスト群（`test_srfi_106`, `test_srfi_19_27_m1`, `test_http_alloc_and_date_cache`, `test_srfi_18`）、新規 `test_m2_concurrent_http`、923/923×4（`test_r7rs_jit_cng`）、`./bootstrap.sh`、`make test_fast`、相対リンク検査、および `bash .githooks/pre-commit` が 100% PASS すること
