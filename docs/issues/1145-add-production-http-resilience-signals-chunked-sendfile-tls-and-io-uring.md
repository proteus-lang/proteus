---
ID: 1145
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] DSN-38 Stage 2後半〜3: (proteus net tcp/http) 本番耐性機能（SIGINT グレースフルドレイン・chunked・sendfile・L4.5 TLS 抽象・io_uring 統合） (ID: 1145)

## 1. 概要 / Summary
Issue `#1133`・`#1128`・`#1129` により [`(proteus net tcp)`](../../lib/proteus/net/tcp.sld) / [`(proteus net http)`](../../lib/proteus/net/http.sld) の M1/M2 コア基盤が完成した一方、[DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) §5.1–§5.6 および §7.6 で設計されている本番耐性・Stage 3 機能（`sigaction` による `SIGINT`/`SIGTERM` グレースフルドレイン、`Transfer-Encoding: chunked` 対応、`sys-sendfile` ゼロコピー静的ファイル配信、L4.5 ストリーム抽象による TLS (HTTPS) 終端フック、および実 `io_uring` の SRFI 18/106 イベントループ統合）が未実装となっている。本 Issue でこれらを段階的に実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §5.1–§5.6 / §7.6 (本番耐性機能 ＆ M2/M3 シナリオ)](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [DSN-37 (Synapse 二面並行処理ランタイム設計書)](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [REQ-01 (REQ-FR-06)](../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [posix.scm](../../lib/core/posix.scm) (`sys-sigaction`, `sys-sendfile`)
- [ ] [tcp.sld](../../lib/proteus/net/tcp.sld), [tcp_impl.scm](../../lib/proteus/net/tcp_impl.scm)
- [ ] [http.sld](../../lib/proteus/net/http.sld), [http_impl.scm](../../lib/proteus/net/http_impl.scm)
- [ ] [io_uring.scm](../../src/runtime/concurrency/io_uring.scm)
- [ ] `examples/http/`, `tests/runtime/` (`test_proteus_net_libs.scm` 等)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1145-add-production-http-resilience-signals-chunked-sendfile-tls-and-io-uring`

1. （`polish-issue` にて `sigaction`/`sendfile` syscall 番号 [x86-64/AArch64]・`chunked` 解析の状態機械・L4.5 TLS 抽象・`io_uring` 切替契約を詳細化する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `SIGINT`/`SIGTERM` 受信時に新規 accept を停止し、処理中リクエストを完了させてグレースフル終了できること。
- [ ] `Transfer-Encoding: chunked`（リクエスト/レスポンス）および `sys-sendfile` 静的ファイル配信が全 5 実行モード（JIT / VM / CNG / Tiered / AOT ELF）で動作し、CWE-444（Smuggling）検査をパスすること。
- [ ] L4.5 ストリーム抽象（TLS 接続差し替え可能境界）および `io_uring` バックエンド切替テストが PASS すること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `./bootstrap.sh`（`stage2 == stage3`）, `make check_scheme_no_diff` を PASS すること。
