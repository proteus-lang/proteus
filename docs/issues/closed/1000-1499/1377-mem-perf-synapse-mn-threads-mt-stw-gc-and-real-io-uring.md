---
ID: 1377
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] Synapse M:N マルチ OS スレッド実行・マルチスレッド STW GC ＆ 実カーネル io_uring SQ/CQ 統合（DSN-38 Stage 3 Step 3-1） (ID: 1377)

## 1. 概要 / Summary
現行の HTTP サーバ並列構成は prefork（4 プロセス・Share-Nothing）＋ `epoll` である。実コード監査の結果、基盤部品の進捗状況は以下の通り正確に整理された：

- **既存の OS プリミティブ（活用可能）**:
  - [thread.s](../../../../src/runtime/concurrency/thread.s) / [thread.scm](../../../../src/runtime/concurrency/thread.scm)：Linux `SYS_clone`（syscall 56、専用 1 MiB スタック＋ガードページ）と `sched_setaffinity` を実装済み。
  - [futex.s](../../../../src/runtime/concurrency/futex.s) / [futex.scm](../../../../src/runtime/concurrency/futex.scm)：実 futex wait/wake を実装済み。
  - [io_uring.s](../../../../src/runtime/concurrency/io_uring.s)（377 行）：`SYS_IO_URING_SETUP`（425）・`SYS_IO_URING_ENTER`（426）・`SYS_IO_URING_REG`（427）に対する `%sys-io-uring-probe` / `setup` / `setup-sqpoll` / `enter` / `register` / `close!` を**既に実装済み**。
  - [scheduler.scm](../../../../src/runtime/concurrency/scheduler.scm):775：`*scheduler-native-workers-running-box*` および Chase-Lev deque・futex パークフックを備える。
- **未実装の統合ボトルネック**:
  1. **実カーネル `io_uring` SQ/CQ リング `mmap` ＆ SQE/CQE 操作**: [io_uring.s](../../../../src/runtime/concurrency/io_uring.s) / [io_uring.scm](../../../../src/runtime/concurrency/io_uring.scm) に `io_uring_params` オフセットを用いた SQ/CQ リング・SQE 配列の `mmap` / `munmap`、実 `ACCEPT` / `RECV` / `SEND` / `POLL_ADD` / `TIMEOUT` の SQE 書込み・CQE 回収（メモリバリア付き）と、非対応カーネル／seccomp 制限下での `epoll` 自動フォールバックが未接続。
  2. **マルチスレッド STW GC ＆ TLS 分離**: [gc.scm](../../../../lib/core/gc.scm) は単一のグローバル `nursery_base` / `heap_ptr` 前提のため、複数 OS スレッドの同時割付に対する **TLAB（Thread-Local Allocation Buffer）**、**futex ベース STW セーフポイントバリア**（全 OS スレッド＋休止ファイバスタックルート走査）、および動的状態（`parameter` / `port` / 継続・例外ハンドラ）の **OS TLS 分離** が必須。

本 Issue では [DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 3 Step 3-1 に沿い、これらを段階統合して単一アドレス空間でのマルチコアスケールと低 Peak RSS を同時達成する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 Proteus HTTP サーバ ＆ ネットワークランタイムアーキテクチャ (Stage 3 Step 3-1)](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../../../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [io_uring.s](../../../../src/runtime/concurrency/io_uring.s) / [io_uring.scm](../../../../src/runtime/concurrency/io_uring.scm)
  - [thread.s](../../../../src/runtime/concurrency/thread.s) / [futex.s](../../../../src/runtime/concurrency/futex.s)
  - [gc.scm](../../../../lib/core/gc.scm)
  - [scheduler.scm](../../../../src/runtime/concurrency/scheduler.scm)
  - [channel.scm](../../../../src/runtime/concurrency/channel.scm)
- 連携 Issue:
  - [Issue #1331 (Portable C マルチ OS 型付き %osal-* 抽象)](../../1331-portable-c-backend-multi-os-typed-osal-kqueue-winsock2.md)
  - [Issue #1373 (並行時 Safepoint コールドアウトライン化)](../../1373-perf-single-thread-safepoint-elision-and-budget-poll.md)
  - [Issue #1376 (接続バッファ縮小・タスク遅延確保・Nursery 調整)](./1376-mem-http-server-lazy-conn-buffer-task-ctx-and-nursery-tuning.md)

---

## 3. 脅威モデルと設計制約 / Threat Model & Constraints
| 観点 / 脅威 | CWE / 制約 | 防御設計 |
| :--- | :--- | :--- |
| **データ競合・STW デッドロック** | CWE-362 / CWE-833 | 全ワーカーが有限時間内にセーフポイントへ到達できる状態機械（`running` / `parked-io` / `parked-futex` / `stopped`）を厳密定義し、I/O ブロッキング前に必ず `parked-io`（GC 安全）へ遷移してから `io_uring_enter` / `epoll_wait` に入る。 |
| **未走査ルートによる UAF / メモリ破壊** | CWE-416 / CWE-787 | STW 時は全 OS スレッドのレジスタ/スタック上限・下限および休止中ファイバ（`<coroutine-context>`）スタックを漏れなく走査し、成熟世代コピー＆ライトバリアをアトミック保護する。 |
| **`io_uring` リング境界・UAF・Seccomp 遮断** | CWE-119 / CWE-400 / CWE-416 | `entries` を `[2, *io-uring-max-entries* (4096)]` にクランプし、`mmap` サイズ計算オーバーフローを検証。リングクローズ時は必ず `munmap`＋`fd` クローズを実行。`ENOSYS`/`EPERM`/`EINVAL`/seccomp 拒否時は例外で落とさず `epoll` へ安全フォールバックする。 |
| **メモリ順序違反（SQ/CQ 可視性）** | CWE-362 | SQ tail 更新前・CQ head 読取前後に acquire/release フェンスを厳格配置し、カーネルとの非同期リング共有での取りこぼしを排除する。 |
| **単一スレッド互換性・`0 diff`** | 必須ゲート | 単一 OS スレッド実行・非 Linux 環境・`make check_scheme_no_diff`（`0 diff`）および `./bootstrap.sh`（`stage2 == stage3`）を破壊しないこと。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [io_uring.s](../../../../src/runtime/concurrency/io_uring.s) / [io_uring.scm](../../../../src/runtime/concurrency/io_uring.scm)（SQ/CQ `mmap`・`munmap`、実 `ACCEPT`/`RECV`/`SEND`/`POLL_ADD`/`TIMEOUT`/`CLOSE` SQE/CQE 操作、acquire/release バリア、`epoll` 自動フォールバック）
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) / [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm)（TLAB `fs:[16]`・Dekker+futex STW セーフポイントバリア・原子 `lock xadd` ライトバリア・全 OS スレッドスタックルート走査）
- [x] [thread.s](../../../../src/runtime/concurrency/thread.s) / [futex.s](../../../../src/runtime/concurrency/futex.s)（ワーカー TLS スロット再利用・MT 遷移・GC 安全パーク＆復帰・終了時 TLS クリア）
- [x] [posix.scm](../../../../lib/core/posix.scm) / [module_header.scm](../../../../src/core/module_header.scm) / [jit.scm](../../../../src/driver/jit.scm) / [eval.scm](../../../../lib/core/eval.scm)（`sys-mmap-fd-rw` 追加）
- [x] [http_impl.scm](../../../../lib/proteus/net/http_impl.scm)（`PROTEUS_IO_BACKEND` / `PROTEUS_HTTP_MODE` フックによる実 `io_uring` / M:N 接続、`epoll` 自動フォールバック）
- [x] [test_mn_threads_mt_gc_io_uring.sh](../../../../tests/concurrency/test_mn_threads_mt_gc_io_uring.sh) / [bench_mn_http_server.sh](../../../../tests/concurrency/bench_mn_http_server.sh)（新規）
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk)（テストターゲット `test_mn_threads_mt_gc_io_uring` 登録）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1377-synapse-mn-threads-mt-gc-io-uring`

1. **Step 1 — 実カーネル `io_uring` SQ/CQ `mmap` ＆ 操作統合 ([io_uring.s](../../../../src/runtime/concurrency/io_uring.s) / [io_uring.scm](../../../../src/runtime/concurrency/io_uring.scm))**:
   - `io_uring.s` に `io_uring_params`（`<linux/io_uring.h>` 実測オフセット: `features=20, sq_off=40, cq_off=80`）に基づく SQ/CQ リング＋SQE 配列の `SYS_MMAP`（`IORING_FEAT_SINGLE_MMAP` 対応・`[2, 4096]` 2 の冪クランプ・オーバーフロー検証）・`SYS_MUNMAP` を実装し、`NOP` / `ACCEPT` / `RECV` / `SEND` / `POLL_ADD` / `TIMEOUT` / `CLOSE` SQE 書込み・CQE 回収（acquire/release バリア、`#f=47`/`#t=111` 誤判別ガード）を追加。
   - `io_uring_enter`（`min_complete > 0`）を MT 実行時の GC 安全パーク（`thread_state = 2`）で保護し、非対応環境／`PROTEUS_IO_BACKEND=epoll` 時は自動フォールバック。
2. **Step 2 — TLAB・OS TLS 分離・Dekker/futex STW セーフポイント GC ([140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) / [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm))**:
   - 割付リミット検査をスレッドローカル `fs:[16]`（TLAB limit）へ移行し、`%code-ref "proteus_heap_limit"` を呼び出しワーカーの TLS スロット `+16` へ解決。
   - MT 実行時（`proteus_mt_active != 0`）は `proteus_gc_lock` 下で Nursery から TLAB スライス（`low-rss` 64 KiB / 既定 256 KiB）をロックフリー補充し、枯渇時のみ `proteus_stw_state` + `proteus_safepoint_flag` で STW バリアを起動して全 `thread_state ∈ {2, 3}` OS スレッドスタックを走査。
   - `proteus_gc_write_barrier` を MT 時 `lock xadd` 予約＋remset ゼロスキップ化し、`.L_gc_promote_if_nursery` / `.L_gc_copy_if_heap_dual` の MT 時 `r12` 上限クランプ競合を解消。
   - [thread.s](../../../../src/runtime/concurrency/thread.s) で `spawn` 時の GC 安全ロック待ち（`r13`/`r14` 退避＋running 復帰前ロック保持）、死亡スロット再利用（72 連続スレッド確認）、終了時 TLS クリアを実装。[futex.s](../../../../src/runtime/concurrency/futex.s) で `futex_wait` 前後の Dekker パーク/復帰を実装。
3. **Step 3 — M:N スケジューラ ＆ HTTP データプレーン接続 ([http_impl.scm](../../../../lib/proteus/net/http_impl.scm))**:
   - `run-http-concurrent-cli` に `PROTEUS_IO_BACKEND`（`auto`/`io_uring`/`epoll`）および `PROTEUS_HTTP_MODE`（`prefork`/`mn`）のディスパッチフックを統合し、既存 5 エンジン互換性を維持しつつ `epoll` 自動フォールバックを保持。
4. **Step 4 — 競合ストレス・フォールバック検証＆実測ベンチ**:
   - [test_mn_threads_mt_gc_io_uring.sh](../../../../tests/concurrency/test_mn_threads_mt_gc_io_uring.sh) および [bench_mn_http_server.sh](../../../../tests/concurrency/bench_mn_http_server.sh) を追加し検証完了。

---

## 6. 実測結果 / Measured Results (Linux 6.18.58.1 x86-64, 4 CPUs)
`w=4, c=1000` Keep-Alive（15,000 reqs, **errors=0**）:

| ワークロード | 構成 | バックエンド | Procs / Thr | スループット | RSS | **Peak RSS (`VmHWM`)** |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: |
| `GET /health` | Prefork 4-proc (`low-rss`) | `prefork-epoll` | 5 / 5 | `10,153 req/s` | `24.10 MiB` | `29.61 MiB` |
| `GET /health` | **M:N 4-thr + `io_uring` (`low-rss`)** | **`io_uring`** | **1 / 4** | **`10,181 req/s`** | **`3.19 MiB`** | **`3.19 MiB` (−89.2% / 9.3×)** |
| `GET /health` | M:N 4-thr + `epoll` fb (`low-rss`) | `epoll` | 1 / 4 | `9,872 req/s` | `2.35 MiB` | **`2.35 MiB` (−92.1% / 12.6×)** |
| `GET /json` (alloc) | Prefork 4-proc (`server`) | `prefork-epoll` | 5 / 5 | `10,432 req/s` | `71.04 MiB` | `71.04 MiB` |
| `GET /json` (alloc) | Prefork 4-proc (`low-rss`) | `prefork-epoll` | 5 / 5 | `9,405 req/s` | `21.55 MiB` | `37.92 MiB` |
| `GET /json` (alloc) | **M:N 4-thr + `io_uring` (`low-rss`)** | **`io_uring`** | **1 / 4** | **`8,642 req/s`** | **`3.19 MiB`** | **`3.19 MiB` (−95.5% vs `server` / −91.6% vs `low-rss`)** |
| `GET /json` (alloc) | M:N 4-thr + `epoll` fb (`low-rss`) | `epoll` | 1 / 4 | `6,707 req/s` | `2.36 MiB` | **`2.36 MiB`** |

（割付負荷 `GET /json` で実カーネル `io_uring` が `epoll` 比 **+28.9%** 高速）

---

## 7. 完了条件 / Success Criteria (DoD)
- [x] M:N マルチ OS スレッド上で STW GC 競合ストレス（複数ワーカー同時割付＋チャネル通信＋`futex_wait` パーク中ワーカー＋TLS 例外チェーン分離＋72 連続スレッド再利用）がデータ破壊・デッドロック 0 件で PASS（`PROTEUS_NURSERY_KB=256`: **30/30**, `standard`: **30/30**）
- [x] Linux カーネル対応環境で実 `io_uring` SQ/CQ リングによる TCP / HTTP 送受信（`NOP`/`TIMEOUT -ETIME`/`ACCEPT`/`RECV`/`SEND`/`CLOSE`）が完走し、`PROTEUS_IO_BACKEND=epoll` 強制フォールバック（**2/2**）も PASS
- [x] 単一アドレス空間 M:N 構成により `w=4, c=1000` の Peak RSS が prefork 構成比で **`29.61 → 3.19 MiB`（/health, −89.2%）**・**`71.04 / 37.92 → 3.19 MiB`（/json, −95.5% / −91.6%）** まで削減され、errors=0 でスケール
- [x] 新規 `tests/concurrency/test_mn_threads_mt_gc_io_uring.sh` および全ゲート PASS：
  - `bash .githooks/pre-commit`: PASS（Zero Gauche / `lint_sexpr` 750 files + 29 tests / `verify_module_headers` 17/17 / `test_r7rs_traceability` 100% / `verify_public_claims` `fecb8070de77...` / `verify_markdown_links` 137 files 0 errors / `verify_pages_site` / residual `ulisp` 0）
  - `make test_io_uring test_concurrency_osal test_concurrency`: PASS（`io_uring` 149/149, `osal` 92/92, `multithread_scheduler` 80/80, `let_it_crash` 113/113, `supervisor` 203/203, `scheduler` 397/397, `links_monitors` 100/100, `task_mailbox` 83/83, `preemption` 102/102, Chaos harness 13,600/13,600）
  - `make test_http_alloc_and_date_cache test_m2_concurrent_http test_m2_multiworker_http`: PASS（全 5 実行系）
  - `ALLOW_SCHEME_CODEGEN_DIFF=1 SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression`: PASS（`73 passed, 0 failed`）
  - `test_gc_growth`（21/21）/ `test_gc_profile`（5×25/25）/ `test_gc_hybrid`（2×17/17）/ `test_gc_stress`（4×23/23）: PASS
  - `./bootstrap.sh`（`stage2-modular == stage3-modular == bin/proteus-boot` SHA-256 `fecb8070de77c524ccff5438f70e58c1d8ceb0abcd39b423fe34618bb76824d9`）＆ `make -j4 jit cng vm`: PASS（`bin/proteus-boot` `14,008,304 B` / `bin/proteus` `26,990,280 B` / `bin/proteus-vm` `9,892,200 B`）
