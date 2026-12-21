---
ID: 1145
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-21
---

# [FEAT/ENH] DSN-38 Stage 2後半〜3: `(proteus net tcp/http)` 本番耐性機能（`SIGINT` グレースフルドレイン・`chunked`・`sendfile`・L4.5 TLS 抽象・`io_uring` 統合） (ID: 1145)

## 1. 概要 / Summary
Issue `#1133`・`#1128`・`#1129`・`#1139` により [`(proteus net tcp)`](../../../../lib/proteus/net/tcp.sld) / [`(proteus net http)`](../../../../lib/proteus/net/http.sld) の M1/M2 コア基盤（`epoll` + `signalfd4` マルチワーカー監督・Zero-Alloc Data Plane 等）は完成している。一方、コードベース実測により、[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) §5.1–§5.6 および §7.6 の本番耐性・Stage 3 機能として以下 5 点が未実装であることが確認された。

1. **Linux 直接システムコール不足 ([`lib/core/posix.scm`](../../../../lib/core/posix.scm) / [`lib/core/eval.scm`](../../../../lib/core/eval.scm))**: `sys-rt-sigprocmask`・`sys-signalfd4`・`sys-epoll-*` は実装済みだが、`sys-rt-sigaction`・`sys-ignore-sigpipe!`・`sys-sendfile`・`sys-io-uring-{setup,enter,register,probe}` が未実装。
2. **単一プロセス・逐次サーバのグレースフルドレイン未接続 ([`tcp_impl.scm`](../../../../lib/proteus/net/tcp_impl.scm) / [`http_impl.scm`](../../../../lib/proteus/net/http_impl.scm))**: マルチワーカー版（`tcp-serve-concurrent-workers`）のみ `signalfd4` 監視を持っており、`tcp-serve-seq`・`tcp-serve-concurrent`・`%http-serve-epoll-data-plane` では `SIGINT`/`SIGTERM` 受信時の新規 `accept` 停止・処理中リクエスト完了待ち（グレースフルドレイン）と `SIGPIPE` 無視が未配線。
3. **`Transfer-Encoding: chunked`・`sendfile` 静的配信・CWE-444/113/22 防御の未実装 ([`http_impl.scm`](../../../../lib/proteus/net/http_impl.scm))**: 現行ヘッダパーサは `Content-Length` と `Connection` のみ扱い、`Transfer-Encoding: chunked`（リクエスト／レスポンス）・`Content-Length`+`Transfer-Encoding` 併存拒否（CWE-444）・ヘッダ行数上限・レスポンス CRLF 検証（CWE-113）・`sys-sendfile` ゼロコピー静的ファイル配信（CWE-22）が未実装。
4. **L4.5 TLS ストリーム抽象の未実装 ([`tcp.sld`](../../../../lib/proteus/net/tcp.sld) / [`tcp_impl.scm`](../../../../lib/proteus/net/tcp_impl.scm))**: 平文ソケットと HTTP 層の間に挟む差し替え可能な L4.5 TLS 接続ラッパ境界（`tls-wrap-connection` / `tcp-set-tls-wrapper!`）が存在しない。
5. **実 `io_uring` オペコード ＆ イベントループ切替契約の未整備 ([`io_uring.scm`](../../../../src/runtime/concurrency/io_uring.scm) / [`green_thread.scm`](../../../../lib/core/green_thread.scm))**: 現行 `io_uring.scm` は `READ`/`WRITE`/`READ_FIXED`/`WRITE_FIXED`/`NOP` のみ定義しており、`POLL_ADD` / `TIMEOUT` / `ACCEPT` / `SEND` / `RECV` および `epoll` ⇄ `io_uring`（Seccomp 制限時のグレースフルフォールバック付き）の切替 API が未実装。

本 Issue では上記 5 点を段階的・後方互換かつ Zero-libc / Pure Scheme で実装し、全 5 実行モード（VM / Tiered / `--no-jit` / CNG / AOT ELF）および既存 `test_proteus_net_libs`・`test_io_uring` との完全整合を実現した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §5.1–§5.6 / §6 / §7.6 (本番耐性機能・脅威モデル・M2/M3 シナリオ)](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [DSN-37 (Synapse 二面並行処理ランタイム設計書)](../../../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [REQ-01 (REQ-FR-06)](../../../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [posix.scm](../../../../lib/core/posix.scm) — `sys-rt-sigaction`（x86-64: `13` / AArch64: `134`）、`sys-ignore-sigpipe!`、`sys-sendfile`（x86-64: `40` / AArch64: `71`）、`sys-io-uring-setup`（`425`）・`sys-io-uring-enter`（`426`）・`sys-io-uring-register`（`427`）・`sys-io-uring-probe` を追加。
- [x] [eval.scm](../../../../lib/core/eval.scm), [jit.scm](../../../../src/driver/jit.scm), [module_header.scm](../../../../src/core/module_header.scm), [compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — 追加した `sys-*`（および `sys-lseek`）プリミティブを全 5 実行モード（VM / Tiered / `--no-jit` / CNG / AOT ELF）へ露出・外部シンボル登録。
- [x] [tcp.sld](../../../../lib/proteus/net/tcp.sld), [tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm) — `SIGINT`/`SIGTERM` グレースフルドレイン API・`signalfd4` 統合、`tcp-sendfile`（TLS ラップ時は自動 read+send フォールバック）、L4.5 TLS ストリーム抽象（`make-tls-stream`, `tls-stream?`, `tls-wrap-connection`, `tcp-set-tls-wrapper!`, `tcp-tls-wrapper`, `tcp-stream-close!`）、`io_uring` / `epoll` バックエンド切替 API（`tcp-io-backend`, `tcp-set-io-backend!`）、および AOT での可変フラグ CSE 誤キャッシュ回避のため可変セルを 1 要素ベクタ化。
- [x] [http.sld](../../../../lib/proteus/net/http.sld), [http_impl.scm](../../../../lib/proteus/net/http_impl.scm) — `Transfer-Encoding: chunked`（リクエスト逐次デコード・レスポンスエンコード）、CWE-444（Smuggling 拒否・ヘッダ行数上限）、CWE-113（CRLF インジェクション拒否）、`http-file-response` / `http-static-handler`（`sys-sendfile` 静的ファイル配信＋CWE-22 防御）、`%http-serve-epoll-data-plane` への `signalfd4` 統合（`draining?` / `srv-closed?` の 1 要素ベクタ化含む）。
- [x] [green_thread.scm](../../../../lib/core/green_thread.scm), [18.sld](../../../../lib/srfi/18.sld), [interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm), [proteus_large_keep_template.scm](../../../../src/driver/proteus_large_keep_template.scm) — `green-io-backend`, `green-set-io-backend!`, `green-io-uring-available?` による `epoll` ⇄ `io_uring` バックエンド切替契約（Seccomp/コンテナ制限時は自動で `epoll` へフォールバック）。
- [x] [io_uring.scm](../../../../src/runtime/concurrency/io_uring.scm) — `IORING_OP_POLL_ADD (6)` / `IORING_OP_TIMEOUT (11)` / `IORING_OP_ACCEPT (13)` / `IORING_OP_SEND (26)` / `IORING_OP_RECV (27)` および `io-uring-submit-{accept,recv,send,poll-add}!` を追加。
- [x] [concurrent_http_server.scm](../../../../examples/http/concurrent_http_server.scm) — 既存インターフェース互換性を維持し、全 5 モード E2E で `chunked` / CWE-444 / `SIGINT` ドレインを検証。
- [x] [test_proteus_net_libs.scm](../../../../tests/runtime/test_proteus_net_libs.scm), [test_proteus_net_e2e.py](../../../../tests/runtime/test_proteus_net_e2e.py), [test_io_uring.scm](../../../../tests/concurrency/test_io_uring.scm) — 単体・結合・攻撃耐性（CWE-444/113/22/400）・`SIGINT` ドレイン・L4.5 TLS モック・`io_uring` 切替・Group 10 ネットワークオペコード検証を追加。

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1145-add-production-http-resilience-signals-chunked-sendfile-tls-and-io-uring`

### 4.1 Direct Linux Syscall 拡張 (`lib/core/posix.scm` & `lib/core/eval.scm`)

| システムコール | Linux x86-64 | Linux AArch64 | ラッパー / 契約 |
| :--- | :---: | :---: | :--- |
| `rt_sigaction` | `13` | `134` | `sys-rt-sigaction (signum act-bv oldact-bv sigsetsize)` — `sigaction` 構造体（`sa_handler`, `sa_flags`, `sa_restorer`, `sa_mask`）を渡し、戻り値を fixnum 返却。補助 `sys-ignore-sigpipe!`（`SIGPIPE=13`, `SIG_IGN=1`）を提供。 |
| `sendfile` | `40` | `71` | `sys-sendfile (out-fd in-fd off-bv count)` — `off-bv` は `#f`（現在ファイルオフセット）または 8-byte LE `bytevector`（`off_t*`）。`EINTR (-4)` 再試行・short-write 処理は上位 `tcp-sendfile` でループ管理。 |
| `io_uring_setup` | `425` | `425` | `sys-io-uring-setup (entries params-bv)` |
| `io_uring_enter` | `426` | `426` | `sys-io-uring-enter (fd to-submit min-complete flags sig-bv sigsz)` |
| `io_uring_register` | `427` | `427` | `sys-io-uring-register (fd opcode arg-bv nr-args)` |
| プローブ | — | — | `sys-io-uring-probe ()` — 最小リング作成/即時クローズまたは `ENOSYS`/`EPERM` 判定で `#t`/`#f` を安全返却。 |

- 上記全 `sys-*` 関数を [`lib/core/eval.scm`](../../../../lib/core/eval.scm) の `make-interaction-environment`・[`jit.scm`](../../../../src/driver/jit.scm)・[`module_header.scm`](../../../../src/core/module_header.scm) に登録し、VM / Tiered / `--no-jit` / CNG / AOT ELF の全 5 モードで同一 API を保証した。

### 4.2 グレースフルドレイン・`tcp-sendfile`・L4.5 TLS 抽象・バックエンド切替 (`tcp.sld` / `tcp_impl.scm`)
1. **`SIGINT` / `SIGTERM` グレースフルドレイン（GC 安全・async-signal-safe）**:
   - `sys-rt-sigprocmask` + `sys-signalfd4` を全サーバ経路（`tcp-serve-seq`, `tcp-serve-concurrent`, `%http-serve-epoll-data-plane`, `tcp-serve-concurrent-workers`）へ横展開した。
   - 公開 API: `tcp-request-shutdown!`, `tcp-shutdown-requested?`, `tcp-reset-shutdown!`。
   - 起動時に `sys-ignore-sigpipe!` を実行し、`SIGINT`/`SIGTERM` 受信時は即座に新規 `accept` を停止して `*tcp-active-conns*` が 0 になるまで（上限タイムアウト付きで）処理中リクエストを完了させてから終了する。
2. **ゼロコピー送信 `tcp-sendfile (peer in-fd offset count)`**:
   - 通常ソケット時は `sys-sendfile` を `EINTR (-4)` 再試行・`EAGAIN (-11)` 時の `green-wait-fd-writable!` 待機付きループで全バイト送信する。
   - L4.5 TLS ラップ済みストリーム時は自動的に `in-fd` から 4KB バッファへ `sys-read-bv` し、`tcp-send-all` 経由で暗号化送信するフォールバックへ切り替える。
3. **L4.5 ストリーム抽象（TLS 終端フック）**:
   - 表現: `#(%tls-stream inner-sock recv-fn recv-into-fn send-fn close-fn)`。
   - 公開 API: `make-tls-stream`, `tls-stream?`, `tls-wrap-connection`, `tcp-set-tls-wrapper!`, `tcp-tls-wrapper`, `tcp-stream-close!`。
4. **I/O バックエンド切替契約**:
   - 公開 API: `tcp-io-backend`, `tcp-set-io-backend!`（`'auto` / `'epoll` / `'io_uring` を受理し、不正値はエラー拒否。不可環境では `'epoll` へフォールバック）。

### 4.3 HTTP/1.1 `chunked`・`sendfile` 静的配信・CWE-444/113/22 防御 (`http.sld` / `http_impl.scm`)
1. **厳格ヘッダ検証（CWE-444 / CWE-400）**: `*http-max-header-lines* = 128`, `*http-max-chunk-count* = 1024`。`Content-Length` + `Transfer-Encoding` 併存・重複/未知 TE を `400 Bad Request` で拒否、行数超過を `431` で拒否。
2. **`Transfer-Encoding: chunked` デコード＆エンコード（RFC 9112 §7.1）**: リクエスト逐次デコード（分割到着・Keep-Alive 残余保持・トレーラ対応）および `http-encode-chunked-body` / `http-response-chunked`。
3. **レスポンスヘッダ CRLF インジェクション防止（CWE-113）**: `%http-validate-header-bv!` により `\r`/`\n`/`\0` 混入を送出前に拒否。
4. **静的ファイル配信（`http-file-response` / `http-static-handler`、CWE-22 + `sendfile`）**: 相対パス検証、`O_RDONLY | O_NOFOLLOW | O_CLOEXEC`、`S_ISREG` 検査、拡張子 MIME 推定、`tcp-sendfile` ゼロコピー送信。
5. **単一ワーカー Data Plane の `signalfd4` 統合**: `%http-serve-epoll-data-plane` での `SIGINT`/`SIGTERM` 受信時ドレイン停止。

### 4.4 `io_uring` オペコード拡張 ＆ イベントループ切替契約 (`io_uring.scm` / `green_thread.scm`)
1. [`src/runtime/concurrency/io_uring.scm`](../../../../src/runtime/concurrency/io_uring.scm): `IORING_OP_POLL_ADD (6)`, `IORING_OP_TIMEOUT (11)`, `IORING_OP_ACCEPT (13)`, `IORING_OP_SEND (26)`, `IORING_OP_RECV (27)` および `io-uring-submit-{accept,recv,send,poll-add}!` 追加。
2. [`lib/core/green_thread.scm`](../../../../lib/core/green_thread.scm): `green-io-backend`, `green-set-io-backend!`, `green-io-uring-available?` を追加・エクスポート。

### 4.5 セキュリティ脅威モデル (Threat Model)

| CWE ID | 脅威・攻撃面 | 緩和策 |
| :--- | :--- | :--- |
| **CWE-444** | HTTP Request Smuggling（`Content-Length` + `Transfer-Encoding` 併存、不正 `chunked` 境界、重複 `Transfer-Encoding`） | 併存・重複・未知エンコーディングを即 `400 Bad Request` でクローズし、チャンク長16進と全 `CRLF` を厳密検証。 |
| **CWE-113** | HTTP Response Splitting（`status` / `Content-Type` / ヘッダ値の `\r`/`\n`/`\0` 混入） | `%http-validate-header-bv!` で制御文字混入を送出前に拒否。 |
| **CWE-22** | Path Traversal（静的ファイル配信での `../`・symlink・NUL・`\` 経由の任意ファイル読取） | 相対パス正規化・拒否に加え、`O_RDONLY | O_NOFOLLOW | O_CLOEXEC` および `S_ISREG` 検査を強制。 |
| **CWE-400** | リソース枯渇（過大ヘッダ行数、チャンク爆弾、接続枯渇、巨大 `sendfile`） | `*http-max-header-lines* = 128`、`*http-max-chunk-count* = 1024`、`*http-max-body-bytes*`、同時接続上限、ドレイン待機上限を強制。 |
| **CWE-754 / CWE-391** | `SIGPIPE` による突然死、`EINTR`/`EAGAIN`/short-write 見落とし | `sys-ignore-sigpipe!` + `MSG_NOSIGNAL`、`signalfd4` 経由の安全なシグナル受信、全 `sendfile`/`recv` での `EINTR`/`EAGAIN` ループ処理。 |
| **CWE-119 / CWE-125 / CWE-843** | バッファ境界外アクセス、`io_uring` 非リング型混入、TLS ラッパ型誤用 | `bytevector` 長境界チェック、`io-uring?` / `tls-stream?` 型チェック、不正バックエンド名の拒否。 |

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `SIGINT`/`SIGTERM` 受信時に新規 `accept` を停止し、処理中リクエストを完了させてグレースフル終了できること（`tcp-serve-seq`, `tcp-serve-concurrent`, `%http-serve-epoll-data-plane`, `tcp-serve-concurrent-workers` 全経路）。
- [x] `Transfer-Encoding: chunked`（リクエスト／レスポンス）および `sys-sendfile` 静的ファイル配信が全 5 実行モード（JIT / VM / CNG / Tiered / AOT ELF）で動作すること。
- [x] CWE-444（`Content-Length` + `Transfer-Encoding` 併存・未知/重複 TE 拒否・不正 `chunked` 境界）、CWE-113（CRLF インジェクション拒否）、CWE-22（Path Traversal / symlink 拒否）、CWE-400（ヘッダ行数・チャンク数上限）のセキュリティテストがすべて PASS すること。
- [x] L4.5 ストリーム抽象（`tls-wrap-connection` / `tcp-set-tls-wrapper!`）および `io_uring` ⇄ `epoll` バックエンド切替テスト（Seccomp フォールバック・新規オペコード含む）が PASS すること。
- [x] `make test_proteus_net_libs`、`make test_io_uring` がすべて PASS すること。
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make check_scheme_no_diff`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make test_fast`, `bash .githooks/pre-commit` をすべて PASS すること。

---

## 6. 実装・検証結果サマリー

### 主な追加・修正とデバッグ知見
- **AOT における可変ペアセル誤読の解消**: `minimal_echo_server_1133_aot` および `minimal_http_server_1133_aot` にて、入れ子 named `let`（`accept-loop` 内の `ev-scan`）で `(car *tcp-shutdown-flag*)` が `#t` と誤評価され `accept4` を呼ばずに終了する現象を確認した。`lib/proteus/net/tcp_impl.scm` および `lib/proteus/net/http_impl.scm` の可変フラグ／カウンタセル（`*tcp-active-conns*`, `*tcp-worker-init-hook*`, `*tcp-shutdown-flag*`, `*tcp-tls-wrapper*`, `stop-flag`, `draining?`, `srv-closed?`）を `(cons ... '())` から 1 要素ベクタ `(make-vector 1 ...)` へ移行し、`tcp-serve-seq` の `ev-scan` でも `saw-sig?` を明示追跡することで全 3 サーバ × 5 モードで解消した。
- **固定引数化による CNG/AOT 安定化**: `http_impl.scm` の `%http-reset-request!` をドット可変長から 12 固定引数へ整理した。
- **外部ライブラリゼロ埋め込み維持**: `#1149` ホットリロード契約を維持し、`bin/proteus` / `bin/proteus-vm` への `tcp_serve_`/`http_serve_` 埋め込みシンボル数 `0` を確認した。

### 検証結果
- `make lint_sexpr`: **PASS**（536 ファイル、括弧整合）
- `make test_lint_sexpr`: **PASS**（27 tests）
- `make verify_zero_gauche`: **PASS**
- `make test_r7rs_traceability`: **PASS**（168 `.sld`, 67 `.scm`）
- `make test_proteus_net_libs`: **PASS**（ユニット 5 インタプリタモード + AOT ELF、E2E 3 サーバ × 5 モード + `resilience/chunked/CWE-444/SIGINT` 全 5 モード、`nm` zero-embed `bin/proteus=0, bin/proteus-vm=0`、無再ビルドホットリロード 5 モード）
- `make test_io_uring`: **PASS**（**149 / 149**、Group 10 Network `io_uring` Opcodes 含む）
- `make check_scheme_no_diff`: **PASS**（0 diff lines, baseline=`c7235a5`）
- `./bootstrap.sh`: **PASS**（14 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF すべてビット完全一致、`stage2-modular == stage3-modular` SHA-256: `0a6689bbc37a82171da019da1c93c11b2d1afd338efc94847663dee206595cbe`）
- `make -j4 jit cng vm`: **PASS**
- `make test_fast`: **PASS**（Tier 1〜3、C99 PCH/O2 E2E 18/18、runtime 27/27、in-memory pipeline 6/6 含む）
- `bash .githooks/pre-commit`: **PASS**
