---
ID: 1128
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-16
---

# [FEAT/ENH] `epoll` 持続登録化による SRFI 18 + SRFI 106 毎リクエスト `EPOLL_CTL` 削減 (ID: 1128)

## 1. 概要 / Summary
[Issue #1127 ネットワークベンチマーク](../../../../benchmarks/network/RESULTS.md) の M2 並行 HTTP/1.1 Keep-Alive 計測において、[lib/core/green_thread.scm](../../../../lib/core/green_thread.scm) は `-EAGAIN` による待機のたびに `sys-epoll-ctl EPOLL_CTL_ADD`、起床のたびに `sys-epoll-ctl EPOLL_CTL_DEL` を毎回実行していた（1 リクエストあたり 2 回の `epoll_ctl` システムコール）。一方、Go (`netpoller`) や Python (`selectors`) の対照実装ではソケットを `epoll` へ持続登録して使い回している。

本 Issue では以下を実装し、Keep-Alive 2 リクエスト目以降の `epoll_ctl` を **0 回/req** へ削減した：
1. **需要駆動の持続エッジトリガ登録 (`EPOLLET`)**:
   - Proteus の 62-bit fixnum 幅（[lib/core/fixnum.scm](../../../../lib/core/fixnum.scm) `fx-width = 62`）を活用し、`EPOLLET = 2147483648` (`0x80000000`)・`EPOLLRDHUP = 8192` を設定。
   - 初回 `-EAGAIN` 時に要求方向のみ（読込なら `EPOLLIN | EPOLLRDHUP | EPOLLET`、書込なら `EPOLLOUT | EPOLLRDHUP | EPOLLET`）で `EPOLL_CTL_ADD` し、同一 FD で逆方向の `-EAGAIN` が初めて発生した場合のみ `EPOLL_CTL_MOD` で双方向へスティッキー昇格する。
2. **読込／書込ウェイタ分離 ＋ `events` ビットマスク判定 ＋ Ready ラッチ**:
   - `*srfi18-epoll-read-vec*` と `*srfi18-epoll-write-vec*` に分離し、`%gt-poll-epoll!` で `struct epoll_event` の `events` ビットマスクを検査して該当方向のウェイタのみ起床する（`EPOLLERR | EPOLLHUP` は両方向、`EPOLLRDHUP` は読込方向を起床）。
   - ウェイタ未待機中に `epoll_pwait` が消費した `EPOLLET` エッジは `*srfi18-epoll-ready-bv*` へ記録し、次の `green-wait-fd-*!` で即消費してリトライさせることで、エッジ取りこぼしによるデッドロックを構造的に排除した。
3. **FD クローズ・再利用時の確実な登録解除（多層防御）**:
   - [lib/core/posix.scm](../../../../lib/core/posix.scm) の `sys-close` に軽量なオプショナルフック（`*posix-close-hook*` / `%posix-set-close-hook!`）を導入し、`%gt-ensure-epoll-fd!` 初期化時に `green-epoll-unregister-fd!` を自動接続するとともに、[lib/core/socket.scm](../../../../lib/core/socket.scm) にも `*socket-close-hook*`（`socket-set-wait-hooks!` の 2/3 引数 `case-lambda` 拡張）を備え、OS `close(fd)` 直前に `EPOLL_CTL_DEL` と全テーブルのクリアを冪等に保証した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.6 / §5.1 / §5.2 ネットワークランタイム仕様](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1120 (SRFI 18 M:1 グリーンスレッド & epoll: クローズ済み)](1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md)
  - [Issue #1127 (M2 並行 HTTP サーバ & 多重接続ベンチマーク: クローズ済み)](1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md)
  - [Issue #1129 (`TCP_NODELAY` & `c = 1,000` 待機ファイバ継続 GC 最適化: 後続・責務分離)](../../1129-add-tcp-nodelay-and-reduce-c1000-fiber-continuation-gc-overhead.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../../../benchmarks/network/RESULTS.md)
  - [ベンチマークベースライン (benchmarks/BASELINE.md)](../../../../benchmarks/BASELINE.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/posix.scm](../../../../lib/core/posix.scm) — `*posix-close-hook*` / `%posix-set-close-hook!` 追加、`sys-close` 内での事前フック呼び出し
- [x] [lib/core/green_thread.scm](../../../../lib/core/green_thread.scm) — 需要駆動 `EPOLLET` 持続登録、`EPOLL_CTL_MOD` 昇格、読込／書込ウェイタ分離、`events` マスク判定、ready ラッチ、`green-epoll-unregister-fd!`、`green-epoll-stats`、`%gt-ensure-epoll-fd!` での自動フック登録
- [x] [lib/srfi/18.sld](../../../../lib/srfi/18.sld) — `green-epoll-unregister-fd!`, `green-epoll-stats` のエクスポート追加
- [x] [lib/core/socket.scm](../../../../lib/core/socket.scm) — `*socket-close-hook*` 追加、`socket-set-wait-hooks!` の 2/3 引数 `case-lambda` 後方互換拡張、`socket-close` での `sys-close` 前フック実行
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm) — `make-interaction-environment` へ `%posix-set-close-hook!` を露出
- [x] [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) — `(srfi 18)` に `green-epoll-unregister-fd!` / `green-epoll-stats` 追加、`(srfi 106)` の `socket-set-wait-hooks!` を本体束縛へ修正
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — CNG `keep-list` (`proteus_host_export_table`) に `%posix-set-close-hook!`, `green-epoll-unregister-fd!`, `green-epoll-stats` を追加
- [x] [examples/http/concurrent_http_server.scm](../../../../examples/http/concurrent_http_server.scm) — `(socket-set-wait-hooks! green-wait-fd-readable! green-wait-fd-writable! green-epoll-unregister-fd!)` へ更新
- [x] [tests/srfi/test_srfi_18.scm](../../../../tests/srfi/test_srfi_18.scm) ＆ [tests/runtime/test_m2_concurrent_http.py](../../../../tests/runtime/test_m2_concurrent_http.py) — 持続登録 `EPOLL_CTL` カウント検証（テスト 7〜11）、FD 再利用安全テスト、読込/書込併用（`EPOLL_CTL_MOD`）テスト、待機中 FD クローズ起床テスト、M2 多重 Keep-Alive・2 波 FD 回転テスト拡充
- [x] [benchmarks/network/run_network_bench.py](../../../../benchmarks/network/run_network_bench.py) ＆ [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) ＆ [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — 再計測結果記録

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-672 / CWE-703**<br>Stale `epoll` Registration & FD Number Reuse | クローズされた FD がユーザー空間登録テーブルに残存し、カーネルが同一 FD 番号を別ソケットへ再利用した際に `EPOLL_CTL_ADD` がスキップされて永久ハング（または旧 ready ラッチによる誤起床）が起きるリスク。 | `sys-close`（`*posix-close-hook*`）と `socket-close`（`*socket-close-hook*`）の二層で OS `close(fd)` 前に冪等な `green-epoll-unregister-fd!` を実行し、`EPOLL_CTL_DEL`・登録マスク・ready ラッチ・ウェイタを完全消去する。万一の外部不整合でも `EPOLL_CTL_ADD` の `-EEXIST` → `MOD`、`EPOLL_CTL_MOD` の `-ENOENT` → `ADD`、`-EBADF` の即時返却でフェイルセーフとする。 |
| **CWE-125**<br>Out-of-Bounds FD Table Access | 負値または `*srfi18-epoll-fd-vec-cap*`（`8192`）以上の FD が `green-wait-fd-*!` / `green-epoll-unregister-fd!` に渡され、ベクタ／バイトベクタ境界外アクセスを起こすリスク。 | すべての FD アクセサで `(and (integer? fd) (>= fd 0))` を検証し、`fd < 8192` は O(1) 配列、`fd >= 8192` はオーバーフロー連想リストへ安全にフォールバックし、unregister 時にオーバーフロー要素も確実に除去する。 |
| **CWE-833 / CWE-835**<br>`EPOLLET` Missed Wakeup Deadlock / Spurious Spin | ウェイタ未待機中に到着したエッジを `epoll_pwait` が消費して破棄すると永久デッドロック、逆に `EPOLLOUT` を無条件登録・誤起床すると CPU 100% スピンを引き起こすリスク。 | 需要駆動マスク（初期は要求方向のみ、逆方向 `-EAGAIN` 時のみ `MOD` で両方向化）＋読込／書込ウェイタ分離＋`events` マスク厳密判定＋FD 別 ready ラッチ（次回 `green-wait-fd-*!` で即クリアして 1 回だけリトライ）により、取りこぼしと無限ループの両方を構造的に防止する。 |
| **CWE-400**<br>Leaked Waiter Count & Overflow List Growth | 別ファイバが待機中の FD を閉じた際に `*srfi18-epoll-wait-cnt*` が減算されずスケジューラが永久待機に陥る、あるいは高 FD 番号のオーバーフローリストが無限増大するリスク。 | `green-epoll-unregister-fd!` が対象 FD の読込・書込全ウェイタを回収・起床して `*srfi18-epoll-wait-cnt*` を正確に減算（下限 `0` クランプ）し、登録カウンタとオーバーフローリストからも完全削除する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1128-implement-persistent-epoll-registration-for-srfi18-sockets`

- Phase 1 (`sys-close` フック基盤)、Phase 2 (`lib/core/green_thread.scm` 需要駆動 `EPOLLET` 持続登録・分離ウェイタ・ready ラッチ・`green-epoll-unregister-fd!`・`green-epoll-stats`)、Phase 3 (`lib/core/socket.scm` 2/3 引数 `socket-set-wait-hooks!`・`socket-close` フック・`concurrent_http_server.scm`)、および Phase 4 (テスト拡充・再計測・全品質ゲート) をすべて計画どおり実装・検証完了。

---

## 6. 完了条件 / Success Criteria (DoD) ＆ 検証結果
- [x] `green-epoll-stats` による検証テスト（[tests/srfi/test_srfi_18.scm](../../../../tests/srfi/test_srfi_18.scm) テスト 7〜11）で、同一 FD 上の複数回パーク／起床で `EPOLL_CTL_ADD` が初回のみ・`EPOLL_CTL_DEL == 0` となり、クローズ時に `EPOLL_CTL_DEL` 発行・アクティブ登録 FD 数 `0` へ戻ること、および FD 再利用・`EPOLL_CTL_MOD` 昇格・待機中クローズ起床が全 4 インタプリタモード＋AOT ELF で 100% PASS した。
- [x] M2 並行 HTTP/1.1 テスト（[tests/runtime/test_m2_concurrent_http.py](../../../../tests/runtime/test_m2_concurrent_http.py)）で、1 slow + Wave 1 (`64×12`) + Wave 2 (`32×7`, FD 番号再利用) が AOT ELF / `proteus-vm` / `proteus-cng` / `proteus --mode=tiered` 全ランナーで `errors = 0`・クリーン終了で PASS した。
- [x] M2 並行 HTTP/1.1 ベンチマーク（`c = 64 / 256 / 1,000`, `errors = 0`）で全並列度・全 Proteus 実行系にて大幅なスループット向上と `p99` レイテンシ削減を確認し、[benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) および [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録した：
  - **`c = 64`**: `AOT ELF` `51,440.2 → 81,373.6 req/s` (`+58.2%`, `p50=550.4 us`)、`cng` `47,980.2 → 84,421.6 req/s` (`+76.0%`, `p99=3.83 ms`)、`tiered` `19,633.6 → 33,001.1 req/s` (`+68.1%`)、`vm` `9,730.1 → 14,714.6 req/s` (`+51.2%`)
  - **`c = 256`**: `AOT ELF` `29,470.2 → 77,228.9 req/s` (`2.62×`, `p99=13.80 ms` `-60.0%`)、`cng` `21,992.8 → 77,900.0 req/s` (`3.54×`, `p99=9.13 ms` `-71.8%`)、`tiered` `9,532.2 → 27,460.8 req/s` (`2.88×`)、`vm` `9,096.0 → 13,972.2 req/s` (`+53.6%`)
  - **`c = 1,000`**: `AOT ELF` `21,702.2 → 64,792.1 req/s` (`2.99×`, `p99=30.54 ms` `-73.3%`)、`cng` `33,240.0 → 50,991.0 req/s` (`+53.4%`, `p99=39.82 ms` `-48.0%`)、`tiered` `8,537.9 → 13,290.4 req/s` (`+55.7%`)、`vm` `7,617.2 → 9,491.5 req/s` (`+24.6%`)
- [x] 全品質ゲート 100% PASS：
  - `./bootstrap.sh`: `stage2-modular == stage3-modular` SHA-256 完全一致 (`798d502f629516e41f45e0536011a600cf4037c076b3295f522e4bc887a824de`)・Stage 0b/0c (`49/49`)・Stage 3 スモーク (`42`) PASS
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`: PASS (`404` ファイル均衡、`23/23` リントテスト、`119` `.sld` / `56` `.scm` トレーサビリティ、Scheme コード生成差分 `0` 行)
  - `make test_srfi_18 test_srfi_106 test_m2_concurrent_http test_srfi_19_27_m1 test_http_alloc_and_date_cache`: PASS
  - `make test_r7rs_jit_cng` (`923/923×4`)・`make test_fast`・`make test_verify_regression` (`6/6`)・`bash .githooks/pre-commit`: PASS
