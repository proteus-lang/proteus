---
ID: 1377
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Synapse M:N マルチ OS スレッド実行・マルチスレッド STW GC ＆ 実カーネル io_uring SQ/CQ 統合（DSN-38 Stage 3 Step 3-1） (ID: 1377)

## 1. 概要 / Summary
現行の HTTP サーバ並列構成は prefork（4 プロセス・Share-Nothing）＋ `epoll` であり、また [io_uring.scm](../../src/runtime/concurrency/io_uring.scm) はユーザー空間シミュレータに留まっている（[DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) §7.4 Stage 3 Step 3-1）。

このため、以下の 2 つの根本的ボトルネックが残っている。
1. **prefork 4 重メモリ常駐**: コード・ランタイム・静的テーブル・ヒープがワーカー数倍に重複し、同時接続スケール時の Peak RSS 圧縮に構造的限界がある。
2. **実カーネル `io_uring` 未投入**: `epoll`＋都度 `accept`/`recv`/`send` システムコールによるコンテキストスイッチ負荷が残り、ゼロ syscall バッチ I/O の性能を引き出せていない。

本 Issue では [DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 3 Step 3-1 に沿い、**Synapse M:N マルチ OS スレッド実行＋マルチスレッド STW セーフポイント GC＋実カーネル `io_uring` SQ/CQ リング投入** を統合し、単一アドレス空間での線形マルチコアスケールと低 Peak RSS を同時達成する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 Proteus HTTP サーバ ＆ ネットワークランタイムアーキテクチャ (Stage 3 Step 3-1)](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [io_uring.scm](../../src/runtime/concurrency/io_uring.scm)
  - [gc.scm](../../lib/core/gc.scm)
  - [scheduler.scm](../../src/runtime/concurrency/scheduler.scm)
- 連携 Issue:
  - [Issue #1331 (Portable C マルチ OS 型付き %osal-* 抽象)](./1331-portable-c-backend-multi-os-typed-osal-kqueue-winsock2.md)
  - [Issue #1373 (並行時 Safepoint コールドアウトライン化)](./1373-perf-single-thread-safepoint-elision-and-budget-poll.md)
  - [Issue #1376 (接続バッファ縮小・タスク遅延確保・Nursery 調整)](./1376-mem-http-server-lazy-conn-buffer-task-ctx-and-nursery-tuning.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [io_uring.scm](../../src/runtime/concurrency/io_uring.scm)
- [ ] [gc.scm](../../lib/core/gc.scm)
- [ ] [scheduler.scm](../../src/runtime/concurrency/scheduler.scm)
- [ ] [context.scm](../../src/runtime/concurrency/context.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/concurrency/test_mn_threads_mt_gc_io_uring.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1377-synapse-mn-threads-mt-gc-io-uring`

> （`polish-issue` フェーズで詳細化予定）

1. [gc.scm](../../lib/core/gc.scm) にマルチスレッド STW セーフポイント同期（全 OS ワーカーの一斉停止、各スレッドスタック＋ファイバスタックルート走査、動的状態 `parameter`/`port`/`continuation` の OS TLS 分離）を実装する。
2. [io_uring.scm](../../src/runtime/concurrency/io_uring.scm) に実カーネル `io_uring_setup` / SQ・CQ リング `mmap` / `io_uring_enter` バッチ投入（`ACCEPT` / `RECV` / `SEND` / `POLL_ADD` / `TIMEOUT`）を実装し、カーネル非対応環境（古い Linux / seccomp 制限コンテナ等）では `epoll` へ安全自動フォールバックする。
3. SRFI 18 互換 API ＆ HTTP サーバがユーザーコード無改変で M:N マルチ OS スレッド上で動作することを検証し、prefork 構成との Peak RSS・スループット比較を行う。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] M:N マルチ OS スレッド上で STW GC 競合ストレス（複数ワーカー同時割付＋チャネル通信）がデータ破壊・デッドロック 0 件で PASS すること
- [ ] Linux カーネル対応環境で実 `io_uring` SQ/CQ リングによる TCP / HTTP 送受信が完走し、非対応環境で自動的に `epoll` へフォールバックすること
- [ ] 単一アドレス空間 M:N 構成により `w=4, c=1000` の Peak RSS が prefork 4 プロセス構成比で大幅に削減され、マルチコアスループットがスケールすること
- [ ] `make test_concurrency`、`make test_http`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
