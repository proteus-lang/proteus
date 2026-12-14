---
ID: 1120
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] DSN-38 Step 2-2: SRFI 18 互換 M:1 グリーンスレッド（VM ファイバ / AOT マイクロスタック GC ルート連携）＆ 動的状態タスクローカル化 (ID: 1120)

## 1. 概要 / Summary
[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 2（Step 2-2）として、現行のシングルスレッド STW コピー GC（[lib/core/gc.scm](../../../../lib/core/gc.scm)）と衝突せずに「1 接続＝1 スレッド」の同期的な TCP / HTTP ハンドラ記述を可能にする **M:1 グリーンスレッド（SRFI 18 互換 `(srfi 18)` API）** を実装する。

あわせて `current-*-port`, `make-parameter`, `dynamic-wind`（`*proteus-wind-cell*`）, 例外ハンドラチェーンの**タスクローカル動的状態分離**、AOT マイクロスタック／休止中ファイバの GC ルート連携、VM ネイティブファイバ、および非ブロックソケット `-EAGAIN` 時の `epoll` 自動パークを実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.6 / §5.2 / §7.3](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [DSN-37 Synapse 二面並行処理ランタイム設計書](../../../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [ファーストクラス継続 & dynamic-wind 技術仕様書](../../../spec_continuations_and_unwind.md)
  - [Issue #1115 (Step 1-1: クローズ済み)](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)
  - [Issue #1116 (Step 1-2: クローズ済み)](1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md)
  - [Issue #1117 (Step 1-3: クローズ済み)](1117-implement-srfi-170-posix-api-essential-subset.md)
  - [Issue #1119 (M1 HTTP Example: クローズ済み)](1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/posix.scm](../../../../lib/core/posix.scm) — Linux `epoll_create1` / `epoll_ctl` / `epoll_pwait` 直接システムコール追加
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm) — 新規 `sys-epoll-*` およびタスクローカル状態フックの登録
- [x] [lib/core/parameter.scm](../../../../lib/core/parameter.scm) — `make-parameter` / `parameterize` 値のタスク別動的テーブル分離（`%get-param-env` / `%set-param-env!` / `%clone-param-env`）
- [x] [lib/core/exception.scm](../../../../lib/core/exception.scm) — `*r7rs-handler-stack*` チェーンのタスクローカルフック追加（`%get-exception-handlers` / `%set-exception-handlers!`）
- [x] [src/backends/x86_64/140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) — `%capture-cc` への Type 8 (Continuation) 8 バイト GC ヘッダ付与および nursery 上限・`proteus_alloc_slow_trampoline` / `proteus_grow_nursery_for_large_alloc` 検査追加
- [x] [src/backends/x86_64/141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm) — 全 GC ループ（dual / minor_ov / minor / major）での Type 8 継続保存レジスタ・スタック語走査とヘッダ検証
- [x] [lib/core/green_thread.scm](../../../../lib/core/green_thread.scm)（新規作成） — SRFI 18 M:1 協調スケジューラ、`make-thread`/`thread-start!`/`thread-yield!`/`thread-sleep!`/`thread-join!`/`current-thread`/`thread-specific*`/`make-mutex`/`mutex-lock!`/`mutex-unlock!`、ポート/`dynamic-wind`/例外/パラメータのコンテキスト切替分離、`epoll` イベントループ統合、`O_NONBLOCK` 自動パーク
- [x] [lib/srfi/18.sld](../../../../lib/srfi/18.sld)（新規作成） — `(srfi 18)` ライブラリ定義 ＆ Traceability ヘッダ
- [x] [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) — `(srfi 18)` インタプリタ静的エクスポート登録
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — `sys-epoll-*` およびタスク切り替えフックの保持リスト登録
- [x] [mk/sources.mk](../../../../mk/sources.mk) / [mk/build.mk](../../../../mk/build.mk) — `lib/core/green_thread.scm` のインタプリタバンドル統合
- [x] [tests/srfi/test_srfi_18.scm](../../../../tests/srfi/test_srfi_18.scm)（新規作成） — SRFI 18・タスクローカル状態分離・`mutex`・`epoll` パーク・1,050 並列ファイバ＋GC ストレス試験
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `test_srfi_18` ターゲット登録
- [x] [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) — SRFI 18 行更新（Issue `#1120` 紐付け）

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

協調スケジューリング・複数タスク動的状態共有・カーネル `epoll` FD 管理を導入するため、以下の脅威と防御要件を必須実装とする：

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-400 / CWE-403**<br>Fiber / `epoll` FD Exhaustion | 無制限 `make-thread` スポーンによる OOM、`epoll_create1` FD の子プロセス漏洩、またはデッドロック状態での無限待機 | 同時生存グリーンスレッド上限検査（環境／設定可能）および `epoll_create1(EPOLL_CLOEXEC)` (`0x80000`) を必須とする。ランナブル＋待機中ファイバがすべて尽きた場合はデッドロック／タイムアウトを検出して安全終了する。 |
| **CWE-200 / CWE-662**<br>Cross-Task Dynamic State Leakage | HTTP 接続 A の `current-output-port`、`parameterize`（認証・リクエスト状態）、例外ハンドラが接続 B へ漏洩する問題 | グリーンスレッド切り替え（yield / park / resume）の前後で、ポート・パラメータ・`*proteus-wind-cell*`・例外ハンドラセルをスレッド固有スロットへスワップ（またはスレッドローカル表を参照）し完全分離する。 |
| **CWE-362 / CWE-667**<br>Mutex Deadlock / Improper Unlock | 非所有スレッドによる `mutex-unlock!` や自己デッドロック、例外送出時のミューテックス解放漏れ | ミューテックス所有者・状態遷移の整合検査と待機キューの FIFO 起床を実装し、`dynamic-wind` 保護付きロックパターンが壊れないよう保証する。 |
| **GC Corruption**<br>Dangling Pointers in Parked Stacks | STW コピー GC 実行時、休止中マイクロスタック・継続クロージャ内のヒープ参照が未更新のまま取り残される | 全休止中スレッドの継続・動的状態・スタック参照をアクティブなルート表（ベクタ群）から辿れる構成とし、GC 後も全ポインタが厳密に更新されることを 1,000+ ファイバ＋GC ストレス試験で証明する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state`

### Phase 1: 動的状態のタスクローカル化 ([port.scm](../../../../lib/core/port.scm), [parameter.scm](../../../../lib/core/parameter.scm), [continuation.scm](../../../../lib/core/continuation.scm), [exception.scm](../../../../lib/core/exception.scm))
1. 各モジュールのグローバル動的セル参照を「アクティブ・タスクコンテキスト」経由へ抽象化する（シングルスレッド実行時は従来通り O(1) デフォルトコンテキストを参照し、既存 `proteus_stdlib.o` 互換性・性能・`check_scheme_no_diff` を維持する）：
   - `port.scm`: `current-input-port` / `current-output-port` / `current-error-port`
   - `parameter.scm`: パラメータ連想/ID テーブル（スレッドローカルオーバーライド表 + 初期値継承）
   - `continuation.scm`: `*proteus-wind-cell*` の退避・復元プリミティブ（コンテキスト切り替え時には他タスクの `before`/`after` サンクを誤実行せず、タスク内の `call/cc` のみ通常の巻き戻しを行う）
   - `exception.scm`: `*exception-handlers*` スタックのタスクローカル管理

### Phase 2: Linux `epoll` システムコール ＆ SRFI 18 M:1 スケジューラ
1. **Zero-libc `epoll` syscall ([lib/core/posix.scm](../../../../lib/core/posix.scm))**:
   - x86-64: `epoll_create1=291`, `epoll_ctl=233`, `epoll_pwait=281`
   - AArch64: `epoll_create1=20`, `epoll_ctl=21`, `epoll_pwait=22`
   - 生ラッパー `sys-epoll-create1`, `sys-epoll-ctl`, `sys-epoll-pwait`（12 バイト packed `struct epoll_event` エンコード/デコード付き、`eval.scm` / `jit.scm` 登録）。
2. **SRFI 18 スケジューラ (`lib/core/green_thread.scm`, `lib/srfi/18.sld`)**:
   - スレッドレコード: `%srfi-18-thread`（名前、状態 `'new`/`'runnable`/`'blocked`/`'terminated`、継続/実行サンク、戻り値/捕捉例外、合流待ちリスト、動的状態スナップショット、`thread-specific` スロット）。
   - 公開 API: `current-thread`, `thread?`, `make-thread`, `thread-name`, `thread-specific`, `thread-specific-set!`, `thread-start!`, `thread-yield!`, `thread-sleep!`, `thread-terminate!`, `thread-join!`, `make-mutex`, `mutex?`, `mutex-name`, `mutex-specific`, `mutex-specific-set!`, `mutex-state`, `mutex-lock!`, `mutex-unlock!`。
   - I/O パーク連携: `%green-wait-fd-readable!` / `%green-wait-fd-writable!` が FD を `epoll` へ登録してファイバをパークし、`-EAGAIN` (`'would-block`) 時に他ファイバ・タイマーを進行させ、I/O 準備完了後に再開する。

### Phase 3: VM ネイティブファイバ ＆ AOT マイクロスタック GC ルート連携
1. **[src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)**:
   - `eval` フォールバックに依存せず、`proteus-vm` 上でフレーム・レジスタ・値スタック片を高速に捕捉・切替できる VM ネイティブ継続／ファイバ支援を整備する（また AOT `proteus-modular` / `proteus_cng` / `proteus` と共通の SRFI 18 API で透過動作させる）。
2. **[lib/core/gc.scm](../../../../lib/core/gc.scm) & [src/runtime/concurrency/context.scm](../../../../src/runtime/concurrency/context.scm)**:
   - AOT 実行時に休止中のマイクロスタック・ファイバクロージャ・戻り値セルが GC ルート表から漏れないことを保証し、M:1 ファイバ多数生成＋メジャー/マイナー GC 混在時の生存・ポインタ整合性を検証する。

### Phase 4: 回帰・ストレステスト ＆ 品質ゲート
1. `tests/srfi/test_srfi_18.scm`:
   - 1,000+ 並列ファイバ起動・`thread-yield!`・`thread-sleep!`・`thread-join!` ＆ 積極 GC アロケーション（GC 生存・計算結果全一致）
   - タスクローカル `current-output-port`・`parameterize`・`guard`/例外・`dynamic-wind` 非干渉検証
   - `make-mutex` / `mutex-lock!` / `mutex-unlock!` 相互排除・競合・待機起床検証
   - パイプ / TCP 非ブロックソケット (`O_NONBLOCK` + `-EAGAIN`) の `epoll` 自動パーク・複数接続並行送受信検証
2. [mk/sources.mk](../../../../mk/sources.mk), [mk/build.mk](../../../../mk/build.mk), [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm), [mk/test_runtime.mk](../../../../mk/test_runtime.mk) (`test_srfi_18`) 登録。
3. [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) の SRFI 18 行を更新し、全品質ゲートを実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `%capture-cc` の Type 8 (Continuation) GC ヘッダ化と [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm) の全 Cheney ループ走査により、休止中ファイバ／継続群の GC 移動後もポインタ破損・ダングリング参照が起きないこと（1,050 並列ファイバ＋GC 負荷テスト通過）
- [x] `bin/proteus` (`--mode=tiered`, `--mode=trace`, `--mode=eval`), `bin/proteus-cng`, `bin/proteus-vm`, および AOT ELF の全実行系で `(srfi 18)` が動作すること
- [x] `current-*-port`, `make-parameter`, `dynamic-wind`（`*proteus-wind-cell*`）, 例外ハンドラチェーンがグリーンスレッドごとに独立分離されること
- [x] SRFI 18 互換 API（`current-thread`, `make-thread`, `thread-start!`, `thread-yield!`, `thread-sleep!`, `thread-join!`, `make-mutex`, `mutex-lock!`, `mutex-unlock!`）および `-EAGAIN` 時 `epoll` 自動パークが動作し、1,050 並列ファイバ＋GC ストレス試験を通過すること
- [x] [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) 更新後、以下すべての品質ゲートを最終修正後に実行して 100% PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr && make test_lint_sexpr`
  - `make test_r7rs_traceability`
  - `ALLOW_SCHEME_CODEGEN_DIFF=1 make check_scheme_no_diff`（Type 8 GC 走査追加による想定差分確認）
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm build/proteus_stdlib_gc.o && make test_r7rs_jit_cng`
  - `make test_srfi_18` ＆ `ALLOW_SCHEME_CODEGEN_DIFF=1 make test_fast`
  - `bash .githooks/pre-commit`
