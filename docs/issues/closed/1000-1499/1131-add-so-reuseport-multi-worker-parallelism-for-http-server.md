---
ID: 1131
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-17
---

# [FEAT/ENH] `SO_REUSEPORT` マルチワーカープロセス並列化による HTTP サーバのスケーリング拡張 (ID: 1131)

## 1. 概要 / Summary
[ネットワークベンチマーク結果 (RESULTS.md)](../../../../benchmarks/network/RESULTS.md) の最新計測（Issue `#1128`–`#1130` 反映済み）では、Proteus M2 は単一コア（1 プロセス・SRFI 18 M:1 グリーンスレッド + 持続 `EPOLLET` `epoll`）でありながら、単一コアの Python `selectors` および Erlang OTP 25 を全並列度で上回るスループットを達成していた：
- `c = 64`: CNG `101,488.3 req/s`, `tiered` `99,477.8 req/s`, `vm` `98,328.2 req/s`, AOT `96,517.9 req/s`
- `c = 256`: CNG `99,027.2 req/s`, `tiered` `96,962.2 req/s`, AOT `95,670.3 req/s`, `vm` `95,337.1 req/s`
- `c = 1,000`: CNG `82,306.4 req/s`, `tiered` `82,305.9 req/s`, `vm` `79,928.9 req/s`, AOT `72,342.6 req/s`

一方、4 CPU コアを並列活用する Go や Rust との差は、主に **1 プロセス・1 コア実行（M:1）かマルチコア並列（M:N / マルチワーカー）か** のアーキテクチャ差に起因していた。

本 Issue では、[DSN-38 §5.2.4 (Phase 2a)](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) で設計された **共有状態なし（Share-Nothing）の `SO_REUSEPORT` プレフォーク・マルチワーカープロセスモデル** を SRFI 106 / SRFI 170 / SRFI 18 / `(proteus net tcp)` / `(proteus net http)` / Example CLI として整備し、シングルスレッド STW GC の高速性・安全性を保ったままマルチコア並列で HTTP/1.1 スループットを大幅にスケーリングさせた。

> **スコープ境界**: `Transfer-Encoding: chunked`・`sys-sendfile` ゼロコピー静的配信・L4.5 TLS 抽象・実 `io_uring` 統合は [Issue #1145](../../1145-add-production-http-resilience-signals-chunked-sendfile-tls-and-io-uring.md) で扱う。本 Issue (#1131) は `SO_REUSEPORT` プリバインド、`signalfd4` + `PR_SET_PDEATHSIG` によるマスター・ワーカー協調、`--workers <N>` オプション、およびマルチコアベンチマーク比較に特化して実装・検証を完了した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.2 / §5.2 / §5.4 / §6 ネットワークランタイム仕様](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1127 (M2 並行 HTTP サーバ & 多重接続ベンチマーク: Closed)](1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md)
  - [Issue #1130 (Tiered/VM M2 スループット & RSS 最適化: Closed)](1130-optimize-tiered-jit-and-vm-m2-concurrent-http-throughput-and-rss.md)
  - [Issue #1133 (`(proteus net tcp/http)` 2 層標準ライブラリ分離: Closed)](1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)
  - [Issue #1145 (DSN-38 Stage 2後半〜3 本番耐性機能: スコープ境界)](../../1145-add-production-http-resilience-signals-chunked-sendfile-tls-and-io-uring.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../../../benchmarks/network/RESULTS.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/posix.scm](../../../../lib/core/posix.scm) ＆ [lib/core/eval.scm](../../../../lib/core/eval.scm) ＆ [src/driver/jit.scm](../../../../src/driver/jit.scm) ＆ [src/core/module_header.scm](../../../../src/core/module_header.scm) — Linux x86-64 / AArch64 直接システムコール（`sys-kill`, `sys-getppid`, `sys-prctl`, `sys-rt-sigprocmask`, `sys-signalfd4`, `sys-read-bv`, `sys-write-bv`, `sys-waitpid-status`）と評価環境・AOT keep-list エクスポート
- [x] [lib/core/socket.scm](../../../../lib/core/socket.scm) ＆ [lib/srfi/106.sld](../../../../lib/srfi/106.sld) ＆ [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) ＆ [src/driver/jit.scm](../../../../src/driver/jit.scm) — Linux `*so-reuseport*` (`15`)、`socket-set-reuseport!`、`socket-get-reuseport`、5 引数 `make-server-socket`（`reuseport?` プリバインド対応・既定 `#f`）、`make-server-socket-reuseport`
- [x] [lib/core/posix_srfi170.scm](../../../../lib/core/posix_srfi170.scm) ＆ [lib/srfi/170.sld](../../../../lib/srfi/170.sld) ＆ [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) ＆ [src/driver/jit.scm](../../../../src/driver/jit.scm) ＆ [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `*sigint*` / `*sigterm*` / `*sigkill*` / `*sigchld*` / `*wnohang*`、`parent-pid`, `process-fork`, `process-waitpid`, `process-kill` 公開 ＆ `*cng-tier1-unsafe-host-externs*` 登録
- [x] [lib/core/green_thread.scm](../../../../lib/core/green_thread.scm) ＆ [lib/srfi/18.sld](../../../../lib/srfi/18.sld) ＆ [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) ＆ [src/driver/jit.scm](../../../../src/driver/jit.scm) — `green-reset-epoll-after-fork!`（`fork()` 後の継承 `epoll` FD 共有破壊防止）
- [x] [lib/proteus/net/tcp.sld](../../../../lib/proteus/net/tcp.sld) ＆ [lib/proteus/net/tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm) ＆ [lib/proteus/net/http.sld](../../../../lib/proteus/net/http.sld) ＆ [lib/proteus/net/http_impl.scm](../../../../lib/proteus/net/http_impl.scm) ＆ [src/driver/proteus_net_libs.scm](../../../../src/driver/proteus_net_libs.scm) ＆ [src/driver/jit.scm](../../../../src/driver/jit.scm) ＆ [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `tcp-serve-concurrent-workers` / `http-serve-concurrent-workers` / `tcp-set-worker-init-hook!`、`--workers <N>` / `--workers=<N>` 解析（`1..64`）、ポート `0` アンカーバインド＋起動完了パイプ＋`signalfd4`/`PR_SET_PDEATHSIG` 監視
- [x] [examples/http/concurrent_http_server.scm](../../../../examples/http/concurrent_http_server.scm) ＆ [examples/README.md](../../../../examples/README.md) — `--workers <N>` 対応、`fork()` 後の `random-source-randomize!` 再初期化フック、`/api/info` JSON への `worker_pid` 付与
- [x] [tests/srfi/test_srfi_106.scm](../../../../tests/srfi/test_srfi_106.scm) ＆ [tests/runtime/test_proteus_net_libs.scm](../../../../tests/runtime/test_proteus_net_libs.scm) ＆ [tests/runtime/test_m2_multiworker_http.py](../../../../tests/runtime/test_m2_multiworker_http.py) ＆ [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `SO_REUSEPORT` 単体・5 モードマルチワーカー E2E・シグナル/孤立プロセス/FD リーク/不正引数フェイルクローズ検証
- [x] [benchmarks/network/run_network_bench.py](../../../../benchmarks/network/run_network_bench.py) ＆ [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) ＆ [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — プロセスツリー合算 `VmHWM` 計測 ＆ `--m2-workers` マルチコア比較セクション追加

---

## 4. セキュリティ脅威分析 ＆ CWE 防御契約 / Threat Analysis & Security Mitigations

| CWE ID | 脅威・脆弱性分類 | 本 Issue における防御契約（必須対策） |
| :--- | :--- | :--- |
| **CWE-605** | Multiple Binds to the Same Port（同一 UID プロセスによるローカルポート横取り） | 既存 1〜4 引数 `make-server-socket` の既定挙動は `SO_REUSEPORT` 無効（`#f`）を維持し、5 引数指定・`make-server-socket-reuseport`・`--workers > 1` 指定時のみ明示的に有効化する（Linux カーネルの実行 UID 一致検査と併用）。 |
| **CWE-400** | Uncontrolled Resource Consumption（Fork 爆弾・メモリ/FD 枯渇） | `--workers` および `tcp-serve-concurrent-workers` のワーカー数は厳密整数 `1..64`（`*tcp-max-workers* = 64`）に制限し、`<= 0`・`> 64`・非数値・未知の `--*` フラグは即座にエラー終了（フェイルクローズ）する。各ワーカーの同時接続上限 `max-active`（既定 `4096`）も独立強制する。 |
| **CWE-404 / CWE-772** | Improper Resource Shutdown / Release（孤立ワーカー・ゾンビプロセス・FD リーク） | ワーカー生成直後に `sys-prctl(PR_SET_PDEATHSIG=1, SIGTERM=15)` と `sys-getppid() != master-pid` 競合検査を実施し親が `SIGKILL` されても即終了させる。すべての新規 FD は `SOCK_CLOEXEC`/`O_CLOEXEC`/`SFD_CLOEXEC` を付与し、ワーカー側は `fork()` 直後にアンカーソケット・未使用パイプ端・親用 `sigfd`・継承 `epfd` を必ずクローズする。マスター停止時は全ワーカーへ `SIGTERM` 送出→猶予 `2000ms` 待機→未終了時 `SIGKILL`＋全回収を保証する。 |
| **CWE-330** | Insufficiently Random Values（`fork()` 後の全ワーカー乱数状態同一化） | `examples/http/concurrent_http_server.scm` が `tcp-set-worker-init-hook!` 経由で各ワーカープロセス内の `fork()` 後に `(random-source-randomize! default-random-source)`（Linux `getrandom`）を再実行し、ワーカー間で乱数系列が重複しないようにする。 |
| **CWE-20** | Improper Input Validation（`kill(pid <= 0)` による自プロセスグループ巻き込み） | `process-kill` は `pid <= 0` および `sig <= 0` の不正引数をエラーとして拒否する。 |
| **CWE-362** | Concurrent Execution / Async-Signal-Safety（非同期シグナルハンドラ内の GC/ヒープ破壊） | `rt_sigaction` で Scheme コールバックを直接走らせず、`sys-rt-sigprocmask(SIG_BLOCK)` ＋ `sys-signalfd4(SFD_NONBLOCK \| SFD_CLOEXEC)` によりシグナルを通常の読み出し可能 FD へ変換し、`epoll` イベントループ／`poll` で同期処理する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1131-add-so-reuseport-multi-worker-parallelism-for-http-server`

### Step 1: Zero-libc プロセス制御 ＆ `signalfd4` システムコール基盤
- [lib/core/posix.scm](../../../../lib/core/posix.scm), [lib/core/eval.scm](../../../../lib/core/eval.scm), [src/driver/jit.scm](../../../../src/driver/jit.scm), [src/core/module_header.scm](../../../../src/core/module_header.scm) に `sys-kill` (`62`/`129`), `sys-getppid` (`110`/`173`), `sys-prctl` (`157`/`167`), `sys-rt-sigprocmask` (`14`/`135`), `sys-signalfd4` (`289`/`74`), `sys-read-bv`, `sys-write-bv`, `sys-waitpid-status` を実装・公開。

### Step 2: SRFI 106 `SO_REUSEPORT` プリバインド対応
- [lib/core/socket.scm](../../../../lib/core/socket.scm), [lib/srfi/106.sld](../../../../lib/srfi/106.sld), [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm), [src/driver/jit.scm](../../../../src/driver/jit.scm) に `*so-reuseport*` (`15`)、`socket-set-reuseport!`、`socket-get-reuseport`、5 引数 `make-server-socket`（既定 `#f`）、`make-server-socket-reuseport` を追加。

### Step 3: SRFI 170 プロセス監視ヘルパ ＆ SRFI 18 `fork()` 後 `epoll` 安全リセット
- [lib/core/posix_srfi170.scm](../../../../lib/core/posix_srfi170.scm), [lib/srfi/170.sld](../../../../lib/srfi/170.sld), [lib/core/green_thread.scm](../../../../lib/core/green_thread.scm), [lib/srfi/18.sld](../../../../lib/srfi/18.sld), [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) へ `parent-pid`, `process-fork`, `process-waitpid`, `process-kill`, `green-reset-epoll-after-fork!` および `*cng-tier1-unsafe-host-externs*` 登録を実装。

### Step 4: `(proteus net tcp)` / `(proteus net http)` マルチワーカー・スーパーバイザ ＆ `--workers <N>` CLI
- [lib/proteus/net/tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm) / [lib/proteus/net/http_impl.scm](../../../../lib/proteus/net/http_impl.scm) 等へ `--workers <N>`（`1..64` フェイルクローズ）・ポート `0` アンカーバインド・起動同期パイプ・`signalfd4` + `EPOLLET` ウォッチャファイバ・`PR_SET_PDEATHSIG(SIGTERM)` + `getppid` 競合検査を実装。

### Step 5: Example サーバ ＆ ドキュメント整備
- [examples/http/concurrent_http_server.scm](../../../../examples/http/concurrent_http_server.scm)（`worker_pid` 出力・`tcp-set-worker-init-hook!` 乱数再シード）および [examples/README.md](../../../../examples/README.md) を更新。

### Step 6: 回帰テスト・マルチワーカー E2E テストの整備
- [tests/srfi/test_srfi_106.scm](../../../../tests/srfi/test_srfi_106.scm), [tests/runtime/test_proteus_net_libs.scm](../../../../tests/runtime/test_proteus_net_libs.scm), [tests/runtime/test_m2_multiworker_http.py](../../../../tests/runtime/test_m2_multiworker_http.py), [mk/test_runtime.mk](../../../../mk/test_runtime.mk) を整備。

### Step 7: マルチコアベンチマーク拡張 ＆ ドキュメント同期
- [benchmarks/network/run_network_bench.py](../../../../benchmarks/network/run_network_bench.py) に `read_process_tree_peak_rss_kib` と `--m2-workers` 比較を追加し、実機 4 コア計測結果を [RESULTS.md](../../../../benchmarks/network/RESULTS.md) と [BASELINE.md](../../../../benchmarks/BASELINE.md) に反映。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `SO_REUSEPORT` 拡張（`*so-reuseport*`, 5 引数 `make-server-socket`, `make-server-socket-reuseport`, `socket-set-reuseport!`, `socket-get-reuseport`）が全 4 インタプリタモードおよび AOT ELF で動作し、既定 `make-server-socket` は `SO_REUSEPORT` 無効（CWE-605 準拠）であることを `make test_srfi_106` で確認済み。
- [x] `concurrent_http_server.scm --workers 4` および `tcp-serve-concurrent-workers` / `http-serve-concurrent-workers` が全 5 実行モード（`proteus`, `proteus-vm`, `proteus-cng`, `proteus --mode=tiered`, AOT ELF）でエフェメラルポート `0` 上に独立バインドし、カーネル負荷分散により全 4 ワーカー `worker_pid` へ分散しながら並行リクエスト（`errors = 0`）を捌けることを `make test_m2_multiworker_http` / `make test_proteus_net_libs` / `make test_m2_concurrent_http` で確認済み。
- [x] `SIGTERM` / `SIGINT` 受信時およびマスター `SIGKILL` 時（`PR_SET_PDEATHSIG`）に孤立プロセス・ゾンビ・継承 FD リークを残さずクリーン終了すること、また `--workers` 不正値（`<=0`, `>64`, 非数値）がフェイルクローズで拒否されることを E2E テストで確認済み。
- [x] マルチコアベンチマーク（`w = 4`）が `errors = 0` で完走し、`w = 1` 比の明確なスケーリング向上およびプロセスツリー合算 Peak RSS を含めて [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md)・[benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) へ記録済み。
- [x] 必須品質ゲート（`make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh` [`stage2 == stage3`], `make check_scheme_no_diff` 0 差分, `make test_fast`, `make test_r7rs_jit_cng` [`923/923×4`], `bash .githooks/pre-commit`）がすべて 100% PASS 済み。

---

## 7. 検証結果サマリー / Verification Summary
- **静的ゲート & トレーサビリティ**: `make verify_zero_gauche`, `make lint_sexpr`（417 ファイル均等検証）, `make test_lint_sexpr`（23/23）, `make test_r7rs_traceability`（124 `.sld` & 56 `.scm`）, `bash .githooks/pre-commit` すべて 100% PASS。
- **3-Stage 自己ホスティング不動点 (`./bootstrap.sh`)**: `stage2-modular == stage3-modular`（SHA-256: `650e7326e6371290ef124ce0a07924174d75fb4d51bd557b3999f195997463c4`）、Stage 0b 5/5、Stage 0c 49/49、Stage 3 スモーク `42` PASS。
- **コンパイラ・ランタイム・SRFI・E2E スイート**:
  - `make check_scheme_no_diff`: **0 差分**（2 スイート完全不変）。
  - `make test_fast`: 全面 PASS。
  - `make test_r7rs_jit_cng`: 全 4 エンジン（`bin/proteus`, `bin/proteus-cng`, `proteus --no-jit`, `bin/proteus-vm`）で **`923/923` PASS**（0 FAIL / 0 ERROR / 0 TIMEOUT）。
  - `make test_srfi_106 test_srfi_170 test_srfi_18 test_proteus_net_libs test_m2_concurrent_http test_m2_multiworker_http`: すべて PASS（5 実行モードすべてで 4/4 ワーカー分散・32/32 一意乱数・FD リークなし・`SIGTERM`/`SIGINT`/`SIGKILL` 後孤立ゼロ・不正引数フェイルクローズを確認）。
- **マルチコアネットワークベンチマーク (`python3 benchmarks/network/run_network_bench.py --m2-only`, `failures=0`, `errors=0`)**:
  - `c = 64`: `Proteus vm (M2, w=4)` **`171,148.8 req/s`** (`+68.0%` vs `w=1`, `40.9 MiB`・Go `165.2k` を上回る)・`Proteus tiered (M2, w=4)` **`169,068.5 req/s`** (`74.5 MiB`)・`Proteus cng (M2, w=4)` **`166,031.1 req/s`** (`69.9 MiB`)・`Proteus AOT ELF (M2, w=4)` **`163,553.9 req/s`** (`43.8 MiB`)。
  - `c = 256`: `vm` **`168,905.1`** (`+72.2%`, `70.3 MiB`), `tiered` **`168,418.0`** (`+67.6%`, `104.3 MiB`), `cng` **`168,297.3`** (`+68.0%`, `99.9 MiB`), `AOT ELF` **`162,773.2 req/s`** (`+71.6%`, `77.5 MiB`)。
  - `c = 1,000`: `tiered` **`152,800.6 req/s`** (**`+85.3%`** vs `w=1`, `127.8 MiB`)・`vm` **`151,676.2 req/s`** (`+84.2%`, `96.2 MiB`)・`cng` **`149,430.7 req/s`** (`+76.4%`, `120.2 MiB`)・`AOT ELF` **`145,705.5 req/s`** (`+80.0%`, `99.6 MiB`)。
