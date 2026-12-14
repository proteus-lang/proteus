---
ID: 1122
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] DSN-38 Examples (TCP Echo / HTTP/1.1) 性能ベンチマーク比較（Proteus インタプリタ群 vs Erlang / Go / Rust / Python） (ID: 1122)

## 1. 概要 / Summary
[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) に基づいて実装された L4 TCP Echo サーバ（[examples/tcp/minimal_echo_server.scm](../../../../examples/tcp/minimal_echo_server.scm)）および L7 HTTP/1.1 Keep-Alive サーバ（[examples/http/minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm)）について、Proteus インタプリタ群（`bin/proteus --mode=tiered`, `--mode=trace`, `--mode=eval`, `bin/proteus-cng`, `bin/proteus-vm` および参考値としての AOT ELF）と他言語実装（Erlang, Go, Rust, Python）の性能ベンチマーク比較を実施する。

同一のループバック負荷生成条件のもと、スループット（req/s）、レイテンシ（p50 / p95 / p99）、起動時間・メモリ常駐量（RSS）を複数試行の中央値で測定・記録し、ボトルネックの可視化と今後の最適化ベースラインを確立する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 TCP / HTTP サーバ ＆ Zero-libc ネットワーク基盤アーキテクチャ設計書](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1116 (SRFI 106 / TCP Echo Example: クローズ済み)](1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md)
  - [Issue #1119 (SRFI 19/27 / HTTP/1.1 Example: クローズ済み)](1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)
  - [Issue #1120 (SRFI 18 M:1 グリーンスレッド: クローズ済み)](1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md)
  - [Issue #1121 (eval フォールバック解消 ＆ ASCII O(1) 高速化: クローズ済み)](1121-eliminate-interpreter-eval-fallbacks-and-optimize-ascii-strings.md)
  - [ベンチマークベースライン (benchmarks/BASELINE.md)](../../../../benchmarks/BASELINE.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [examples/tcp/minimal_echo_server.scm](../../../../examples/tcp/minimal_echo_server.scm) — 計測対象 L4 TCP Echo サーバ（[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) M1）
- [x] [examples/http/minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm) — 計測対象 L7 HTTP/1.1 Keep-Alive サーバ（[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) M1）
- [x] [benchmarks/network/loadgen.go](../../../../benchmarks/network/loadgen.go)（新規作成） — ループバック TCP Echo / HTTP/1.1 Keep-Alive 統一負荷生成クライアント（Go 製コンパイルバイナリ、req/s・p50/p95/p99 μs 測定）
- [x] `benchmarks/network/servers/echo_server.{erl,go,rs,py}`（新規作成） — 標準ライブラリのみで構成した対照 TCP Echo サーバ群（起動時 `LISTENING <port>` 出力）
- [x] `benchmarks/network/servers/http_server.{erl,go,rs,py}`（新規作成） — 標準ライブラリのみで構成した対照 HTTP/1.1 Keep-Alive サーバ群（`GET /`, `GET /health`, `Connection: keep-alive` 等価応答、起動時 `LISTENING <port>` 出力）
- [x] [benchmarks/network/run_network_bench.py](../../../../benchmarks/network/run_network_bench.py)（新規作成） — Go / Rust / Erlang / Proteus AOT ビルド、ウォームアップ＋5 回試行中央値計測、起動時間・Peak RSS 取得、`RESULTS.md` / JSON 出力を行う自動ドライバ
- [x] [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md)（新規作成） — 実測レポート（全 10 ターゲット比較表・分析・環境諸元）
- [x] [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) / [benchmarks/README.md](../../../../benchmarks/README.md) — DSN-38 ネットワークベンチマーク概要・リンク追記

---

## 4. セキュリティ・計測公正性要件 / Security & Benchmark Fairness

ベンチマーク比較の公平性およびローカルネットワーク安全性を担保するため、以下を必須要件とする：

| 要件 / CWE | 内容 | 対策 / Mitigation |
| :--- | :--- | :--- |
| **CWE-200 / CWE-400**<br>Loopback Only & Port Hygiene | 外部ネットワーク露出およびポート競合の防止 | すべての対照サーバおよび Proteus サーバは原則 `127.0.0.1` ループバック・エフェメラルポート (`0`) にバインドし、標準出力の `LISTENING <port>` で実ポートを通知する。 |
| **CWE-400**<br>Strict Subprocess Cleanup | 異常終了・タイムアウト時のゾンビ／孤立サーバプロセス残存防止 | `run_network_bench.py` は `try/finally`＋タイムアウト制御により必ず `SIGTERM`/`SIGKILL` + `wait()` を実行し、ビルド中間物・バイナリはすべて `build/bench_net/` 配下に隔離する。 |
| **Benchmark Fairness**<br>Identical Stdlib Protocol Semantics | 言語間の不要なライブラリ差やクライアントボトルネックの排除 | Erlang (OTP 25 `gen_tcp`), Go (1.22.2 `net`/`net/http` または等価ソケットループ), Rust (1.75.0 `std::net`), Python (3.12.3 `socket` + `http.server`/`email.utils`) のいずれも標準ライブラリのみを使用。負荷生成側はコンパイル済み `loadgen` を共通使用し、クライアント律速を防ぐ。 |
| **Statistical Rigor**<br>Warmup & Multi-Run Median | JIT / キャッシュ起動揺らぎの排除 | ウォームアップ後に 5 回試行（または計測窓固定の反復試行）を実施し、スループット（req/s）・p50/p95/p99 レイテンシ（μs）・起動時間（ms）・Peak RSS（KiB）の中央値を記録する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python`

### Phase 1: 統一負荷生成クライアント ＆ 4 言語対照サーバ実装
1. **`benchmarks/network/loadgen.go`**:
   - `--mode=tcp-echo`（64 バイトペイロード往復、持続接続および新規接続シナリオ）と `--mode=http`（`GET /` HTTP/1.1 Keep-Alive リクエスト・ステータス `200` / `Content-Length` 厳密検証）に対応。
   - 各リクエスト／エコー往復のマイクロ秒レイテンシを収集し、`req_per_sec`, `p50_us`, `p95_us`, `p99_us`, `errors` を JSON 出力する。
2. **対照サーバ群（`benchmarks/network/servers/`）**:
   - **TCP Echo** (`echo_server.{erl,go,rs,py}`): [minimal_echo_server.scm](../../../../examples/tcp/minimal_echo_server.scm) と同等に、ポート引数を listen して `LISTENING <port>` を標準出力へ flush し、受信チャンクをそのまま送り返す（`max_conns` または親プロセス終了まで待機）。
   - **HTTP/1.1 Keep-Alive** (`http_server.{erl,go,rs,py}`): [minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm) と同等に `GET /` へ `200 OK`, `Date`, `Server`, `Content-Type`, `Content-Length`, `Connection: keep-alive` 付き `"Hello from ..."` レスポンスを返し、1 接続上で複数リクエストを処理する。

### Phase 2: 自動ベンチマークオーケストレータ ＆ Make ターゲット
1. **`benchmarks/network/run_network_bench.py`**:
   - `build/bench_net/` 配下に対照バイナリ（Go `-O` / `rustc -O` / `erlc`）および Proteus AOT ELF（`build/proteus-modular --target=elf`）をビルド。
   - 全対象エンジンについて起動から `LISTENING <port>` までの起動時間（ms）、`loadgen` によるウォームアップ＋5 回計測（スループット中央値・p50/p95/p99）、`/proc/<pid>/status` (`VmHWM`) による Peak RSS を自動収集し、`benchmarks/network/RESULTS.md` および `build/bench_net/results.json` を生成する。
2. **対象ターゲット一覧（TCP Echo ＆ HTTP/1.1 両方）**:
   - **Proteus インタプリタ群**: `bin/proteus --mode=tiered --fuel unlimited`, `bin/proteus --mode=trace`, `bin/proteus --mode=eval`, `bin/proteus-cng`, `bin/proteus-vm --fuel unlimited`
   - **Proteus コンパイル参考値**: AOT ELF（`build/proteus-modular --target=elf`）
   - **他言語対照群**: Erlang (`OTP 25`), Go (`1.22.2`), Rust (`1.75.0`), Python (`3.12.3`)

### Phase 3: 実機ベンチマーク計測 ＆ レポート作成
1. `python3 benchmarks/network/run_network_bench.py` を実行し、全 10 ターゲット × 2 プロトコル（TCP Echo / HTTP/1.1 Keep-Alive）の 5 回計測中央値を取得する（`eval`/`trace` 等低速エンジンには測定時間が現実的な範囲に収まる接続・反復プロファイルを適用し、条件差がある場合は比較表へ明記する、または同一固定時間窓 `N` 秒あたりの完了数で公平比較する）。
2. 実測結果・起動時間・Peak RSS・ボトルネック分析を `benchmarks/network/RESULTS.md` および [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) / [benchmarks/README.md](../../../../benchmarks/README.md) にまとめる。

### Phase 4: 検証 ＆ 品質ゲート
1. 既存の `examples/tcp/minimal_echo_server.scm` や `examples/http/minimal_http_server.scm` に変更がない（または互換維持）ことを確認。
2. `bash .githooks/pre-commit`、相対リンク検証、孤立プロセス・ルート一時ファイル残留ゼロを確認する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] [benchmarks/network/loadgen.go](../../../../benchmarks/network/loadgen.go)、`benchmarks/network/servers/{echo,http}_server.{erl,go,rs,py}`、[benchmarks/network/run_network_bench.py](../../../../benchmarks/network/run_network_bench.py) が整備され、単一コマンドでビルド〜計測〜クリーンアップまで再現実行できること
- [x] TCP Echo および HTTP/1.1 Keep-Alive の双方について、Proteus インタプリタ群（`tiered`, `trace`, `eval`, `cng`, `vm` ＋ AOT ELF 参考値）および Erlang / Go / Rust / Python の実測結果（複数試行中央値・req/s・p50/p95/p99 μs・起動時間・RSS）が [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) および [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録されていること
- [x] すべての計測終了後に孤立プロセスや一時ファイルの残留（リポジトリルート汚染）がないこと
- [x] 関連テスト（`make test_srfi_106`, `make test_srfi_19_27_m1`）、全 `.md` 相対リンク検証、および `bash .githooks/pre-commit` が 100% PASS すること
