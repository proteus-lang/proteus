---
ID: 1116
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-15
---

# [FEAT/ENH] DSN-38 Step 1-2: SRFI 106 (Basic Socket Interface) Zero-libc 実装 ＆ 最小 TCP Echo Example サーバ整備 (ID: 1116)

## 1. 概要 / Summary
[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 1（Step 1-2）として、R7RS / SRFI 準拠のソケット通信規格 **SRFI 106 (`(srfi 106)`)** を Zero-libc 直接 Linux システムコール（x86-64 / AArch64）で実装し、L4 TCP リファレンス実装である `examples/tcp/minimal_echo_server.scm` および多実行系結合テストを整備する。

[Issue #1115](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md) で確立した以下の基盤上に構築する：
- `sys-write` short-write 再送 / `EINTR` リトライ / `-EAGAIN` 分離 / `%open-fd-input-port` & `%open-fd-output-port`（共有クローズ参照カウントセル付き FD バイナリポート）
- 全 4 インタプリタ実行経路（`bin/proteus` `tiered`/`trace`/`eval`、`bin/proteus-vm`、`bin/proteus-cng`）での動的 `(import ...)` 解決
- AOT `--target=elf` の GC 有効標準ライブラリ (`build/proteus_stdlib_gc.o`) ＆ Pass 010 `.sld` オンデマンド展開

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.2 / §4.7 / §7.2 / §7.5](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1115 (Step 1-1: クローズ済み)](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)
- 後続ブロック対象 Issue:
  - [#1119](../../1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)（DSN-38 Step 1-5: M1 最小 HTTP/1.1 Example サーバ E2E 検収 — `(srfi 106)` を直接利用）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/posix.scm](../../../../lib/core/posix.scm) — Zero-libc Linux x86-64 / AArch64 ソケット syscall 群・`sys-fcntl` 追加
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm) — 新規 `sys-*` ソケットプリミティブのインタプリタ／`r7rs-env` バインディング登録
- [x] [lib/core/socket.scm](../../../../lib/core/socket.scm)（新規作成） — SRFI 106 ソケットレコード、数値 IPv4/IPv6 パーサ、`/etc/hosts` 解決、`socket-*` API、`socket-input-port`/`socket-output-port`（`%open-fd-input-port`/`%open-fd-output-port` + 共有クローズセル）
- [x] [lib/srfi/106.sld](../../../../lib/srfi/106.sld)（新規作成） — R7RS `define-library (srfi 106)` エクスポート定義 ＆ Traceability ヘッダ
- [x] [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) — `(srfi 106)` のインタプリタ静的エクスポート登録
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — `run-cng-execute-opts` シンボル保持登録
- [x] [mk/sources.mk](../../../../mk/sources.mk) / [mk/build.mk](../../../../mk/build.mk) — `lib/core/socket.scm` のインタプリタバンドル統合（`build/proteus_jit_combined.scm` / `build/proteus_vm_combined.scm`）
- [x] [examples/tcp/minimal_echo_server.scm](../../../../examples/tcp/minimal_echo_server.scm)（新規作成） — Single-Source Dual Execution 対応 L4 TCP Echo リファレンスサーバ
- [x] [tests/srfi/test_srfi_106.scm](../../../../tests/srfi/test_srfi_106.scm)（新規作成） — SRFI 106 単体・ループバック結合・`MSG_NOSIGNAL`・共有 FD クローズ・セキュリティ負例テスト
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `test_srfi_106` ターゲット登録（全 4 インタプリタモード ＋ AOT ELF ＋ `minimal_echo_server`）
- [x] [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) — SRFI 106 サポート状況を `◎` へ更新（Issue `#1116` 紐付け）

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

Zero-libc ネットワーク I/O およびカーネルシステムコール境界を新設するため、以下の脅威と防御要件を必須実装とする：

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-403**<br>FD Leak Across `execve` | 待ち受け・クライアントソケット FD が子プロセス `execve` へ継承・漏洩 | `socket` および `accept4` に **`SOCK_CLOEXEC` (`0x80000`)** を自動付与する（旧 `accept` フォールバック時も `fcntl(FD_CLOEXEC)` を設定）。 |
| **CWE-754 / CWE-391**<br>Unhandled `SIGPIPE` / Unchecked Syscall | 相手切断済みソケットへの `sendto` で `SIGPIPE` 即死、または短書込み・負 `errno` 無視による静かな破損 | `sendto` に **`MSG_NOSIGNAL` (`0x4000`)** を常時 OR 付与し、`socket-send` で short-send 再送・`EINTR` (`-4`) 再試行・ゼロ進捗/致命的 `errno` 時 `file-error` 送出を行う。 |
| **CWE-416 / CWE-675**<br>Double-Close / FD Reuse Hijack | `socket-input-port`・`socket-output-port`・`socket-close` 間で同一ソケット FD を二重クローズ | `#1115` の共有ミュータブル参照カウントセル（ポート用 2 本 ＋ ソケット用閉じ状態管理）を用い、`sys-close` が高々 1 回のみ実行されることを保証する。 |
| **CWE-20 / CWE-125**<br>Malformed Addr / OOB Read-Write | 不正な IPv4/IPv6 文字列・範囲外ポート番号（`< 0` / `> 65535`）・不正 `sockaddr` 長・負サイズや範囲外 `bytevector` による OOB アクセス | IP/ポート文字列パーサの厳格検査、`socket-recv`/`socket-send` 引数型・負長・容量チェック、および固定サイズオフヒープ／ローカルバッファ境界検証を実施する。 |
| **GC Safety**<br>Copying GC Pointer Movement | カーネル syscall 実行前後のオブジェクト移動による不正メモリアクセス | `sys-*` ラッパー内で Scheme ヒープ確保を行わず、`sockaddr`/受信バッファ等のポインタ渡しでは引数・オフセットを安全にアンタグして直ちに `%raw-syscall` を呼ぶ。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example`

### Phase 1: Zero-libc Linux ソケット syscall 層 ([lib/core/posix.scm](../../../../lib/core/posix.scm))
1. **アーキテクチャ別 syscall 番号定数** (`(cond-expand ((or aarch64 arm64) ...) (else ...))`):
   - x86-64: `socket=41`, `connect=42`, `accept=43`, `sendto=44`, `recvfrom=45`, `shutdown=48`, `bind=49`, `listen=50`, `getsockname=51`, `getpeername=52`, `setsockopt=54`, `getsockopt=55`, `fcntl=72`, `accept4=288`
   - AArch64: `socket=198`, `bind=200`, `listen=201`, `accept=202`, `connect=203`, `getsockname=204`, `getpeername=205`, `sendto=206`, `recvfrom=207`, `setsockopt=208`, `getsockopt=209`, `shutdown=210`, `accept4=242`, `fcntl=25`
2. **生ラッパー手続き追加**:
   - `sys-socket` (`domain`, `type`, `protocol`), `sys-bind` (`fd`, `addr-ptr`, `addrlen`), `sys-listen` (`fd`, `backlog`), `sys-accept4` (`fd`, `addr-ptr`, `addrlen-ptr`, `flags`), `sys-connect` (`fd`, `addr-ptr`, `addrlen`), `sys-sendto` (`fd`, `buf-ptr`, `len`, `flags`, `dest-ptr`, `addrlen`), `sys-recvfrom` (`fd`, `buf-ptr`, `len`, `flags`, `src-ptr`, `addrlen-ptr`), `sys-setsockopt` (`fd`, `level`, `optname`, `optval-ptr`, `optlen`), `sys-getsockopt`, `sys-getsockname`, `sys-getpeername`, `sys-shutdown` (`fd`, `how`), `sys-fcntl` (`fd`, `cmd`, `arg`)。
   - **自己ホスティング制約遵守**: [lib/core/posix.scm](../../../../lib/core/posix.scm) は `scripts/lint_sexpr.py`・`verify_zero_gauche`・`check_scheme_no_diff` 準拠（2 引数 `+`/`*`、first-class `car`/`cdr` 回避）。
3. **インタプリタエクスポート**:
   - [lib/core/eval.scm](../../../../lib/core/eval.scm) の `%build-proteus-runtime-bindings` へ上記 `sys-*` 手続きを登録し、全 4 インタプリタモードから直接呼び出せるようにする。

### Phase 2: SRFI 106 実装 ＆ 全実行系統合 (`lib/core/socket.scm`, `lib/srfi/106.sld`)
1. **定数群**:
   - Address family: `*af-unspec*` (0), `*af-inet*` (2), `*af-inet6*` (10)
   - Socket type: `*sock-stream*` (1), `*sock-dgram*` (2), 内部 `*sock-cloexec*` (`#x80000`), `*sock-nonblock*` (`#x800`)
   - Protocol / flags: `*ipproto-ip*` (0), `*ipproto-tcp*` (6), `*ipproto-udp*` (17), `*ai-passive*` (1), `*ai-numerichost*` (4), `*ai-numericserv*` (1024), `*msg-oob*` (1), `*msg-peek*` (2), `*msg-waitall*` (256), 内部 `*msg-nosignal*` (`#x4000`), `*shut-rd*` (0), `*shut-wr*` (1), `*shut-rdwr*` (2)
   - `setsockopt` 用: `*sol-socket*` (1), `*so-reuseaddr*` (2), `*so-reuseport*` (15), `*tcp-nodelay*` (1)
2. **ソケット構造 ＆ アドレス解決**:
   - ベクタタグ `'%srfi-106-socket`（FD、ドメイン、種別、閉じ済みフラグ、共有クローズ参照カウントセル、キャッシュ済み入力/出力ポート）。
   - Pure Scheme `sockaddr_in` (16B) / `sockaddr_in6` (28B) エンコーダ/デコーダ：
     - `"0.0.0.0"` / `"::"` / `#f`、`127.0.0.1` / `"::1"` / `"localhost"`、数値 IPv4 ドット区切りパーサ、IPv6 コロン圧縮 (`::`) パーサ、`/etc/hosts` フォールバック、ポート文字列・整数 (`0..65535`) 検証。
3. **SRFI 106 公開 API**:
   - `socket?`, `make-client-socket`, `make-server-socket`（自動 `SO_REUSEADDR = 1`・`SOCK_CLOEXEC` 設定、`backlog` 上限クランプ）
   - `socket-accept`（`accept4(..., SOCK_CLOEXEC)` 使用、`EINTR` 再試行）
   - `socket-recv socket size [flags]`（単発 `sys-recvfrom` + `EINTR` 再試行 + `-EAGAIN` 時空/非ブロックハンドリング、取得分を `bytevector` で返却、相手 EOF 時は空 bytevector `make-bytevector 0`）
   - `socket-send socket bv [flags]`（`MSG_NOSIGNAL` 常時 OR、short-send ループ、`EINTR` 再試行、致命的 `errno` 時 `file-error` 送出、実送信バイト数返却）
   - `socket-shutdown socket how`, `socket-close socket`, `call-with-socket socket proc`
   - `socket-input-port socket` / `socket-output-port socket`: `%open-fd-input-port` / `%open-fd-output-port` に共有クローズ参照カウントセルを渡してキャッシュ・返却し、`close-port` と `socket-close` 間で二重 `sys-close` を完全に防止する。
   - 補助診断手続き（テスト／エフェメラルポート確認用）: `socket-local-port` / `socket-peer-port` 等（または `(srfi 106)` 標準手続きに加え `minimal_echo_server.scm` / テスト向け補助）。
4. **`lib/srfi/106.sld` ＆ バンドル統合**:
   - `lib/srfi/106.sld` を作成し `Traceability: docs/ref_r7rs_compliance.md` ＆ `;; §...` を付与（`test_r7rs_traceability` 準拠）。
   - [mk/sources.mk](../../../../mk/sources.mk), [mk/build.mk](../../../../mk/build.mk), [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) へ統合し、`bin/proteus`・`bin/proteus-cng`・`bin/proteus-vm` および `--target=elf` の全経路から `(import (srfi 106))` で利用可能にする。

### Phase 3: L4 TCP Example サーバ ＆ 多実行系結合テスト
1. **`examples/tcp/minimal_echo_server.scm`**:
   - `(import (scheme base) (scheme write) (scheme process-context) (srfi 106))` のポータブル構成で、`make-server-socket` / `socket-accept` / `socket-recv` / `socket-send` による最小 TCP Echo サーバ（IPv4 ループバック・Keep-Alive 多回数往復・相手切断耐性・エフェメラルポートまたは引数指定ポート対応）を実装する。
2. **`tests/srfi/test_srfi_106.scm`**:
   - `(make-server-socket "0")` 等で OS 割り当てポート（ephemeral port `0`）を取得し、`make-client-socket` とのループバック TCP 送受信（IPv4 ＆ IPv6 `::1` 可用環境検査付き）、複数チャンク Keep-Alive エコー、`(socket-input-port)`/`(socket-output-port)` の二重クローズ防止、`socket-shutdown`（`SHUT_WR` -> EOF）、相手ソケット閉鎖後 `socket-send` での `SIGPIPE` 非発生（プロセス生存＋`file-error` 送出）、および不正 IP/ポート拒否を検証する（全 4 インタプリタモード ＋ `--target=elf` 両方で動作するよう構成）。
3. **[mk/test_runtime.mk](../../../../mk/test_runtime.mk)**:
   - `test_srfi_106` ターゲットを追加し、`bin/proteus --mode={tiered,trace,eval}`、`bin/proteus-cng`、`bin/proteus-vm`、および `./build/proteus-modular --target=elf` の全 6 実行系・さらに `examples/tcp/minimal_echo_server.scm` の起動・エコー・切断耐性スモークを自動検証する。

### Phase 4: ドキュメント同期 ＆ 品質ゲート
1. [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) の SRFI 106 行を `○`（実装済み・Issue `#1116`）へ更新する。
2. 全品質ゲートを実行・検証する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Linux x86-64 / AArch64 直接 syscall（`socket`, `bind`, `listen`, `accept`/`accept4`, `connect`, `sendto` [`MSG_NOSIGNAL`], `recvfrom`, `setsockopt`, `getsockopt`, `getsockname`, `getpeername`, `shutdown`, `fcntl`）が [lib/core/posix.scm](../../../../lib/core/posix.scm) に実装され、`lint_sexpr.py` を通過すること
- [x] 第 4 節のセキュリティ要件（`SOCK_CLOEXEC` 付与、`MSG_NOSIGNAL` 常時 OR、short-send / `EINTR` 再試行、共有クローズセルによる二重クローズ防止、IP/ポート/長さ検証）が負例テストを含め検証されること
- [x] SRFI 106 API（`make-client-socket`, `make-server-socket`, `socket-accept`, `socket-recv`, `socket-send`, `socket-shutdown`, `socket-close`, `socket-input-port`, `socket-output-port`, `call-with-socket`, 定数群）が AOT (`--target=elf`) ＆ 全 4 インタプリタモード（`tiered`/`trace`/`eval`/`proteus-cng`/`proteus-vm`）で動作すること
- [x] `examples/tcp/minimal_echo_server.scm` および `tests/srfi/test_srfi_106.scm`（Keep-Alive 連続送受信・相手切断時の `SIGPIPE` 非発生・IPv4/port 0 バインド）が AOT ＆ インタプリタ全モードで PASS すること
- [x] [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) を更新し、以下すべての品質ゲートを最終修正後に実行して 100% PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr && make test_lint_sexpr`
  - `make test_r7rs_traceability`
  - `make check_scheme_no_diff`
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm build/proteus_stdlib_gc.o && make test_r7rs_jit_cng`
  - `make test_srfi_106` ＆ `make test_fast`
  - `bash .githooks/pre-commit`
