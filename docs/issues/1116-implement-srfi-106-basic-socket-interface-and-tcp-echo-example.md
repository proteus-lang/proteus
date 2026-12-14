---
ID: 1116
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DSN-38 Step 1-2: SRFI 106 (Basic Socket Interface) Zero-libc 実装 ＆ 最小 TCP Echo Example サーバ整備 (ID: 1116)

## 1. 概要 / Summary
[DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 1（Step 1-2）として、R7RS / SRFI 準拠のソケット通信規格 **SRFI 106 (`(srfi 106)`)** を Zero-libc 直接 Linux システムコール（x86-64 / AArch64）で実装し、L4 TCP リファレンス実装である `examples/tcp/minimal_echo_server.scm` を整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.2 / §7.2 / §7.5](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1115 (Step 1-1)](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/posix.scm](../../lib/core/posix.scm)
- [ ] [lib/core/eval.scm](../../lib/core/eval.scm)
- [ ] [docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md)
- [ ] `lib/core/socket.scm`（新規予定）
- [ ] `lib/srfi/106.sld`（新規予定）
- [ ] `examples/tcp/minimal_echo_server.scm`（新規予定）
- [ ] `tests/srfi/test_srfi_106.scm`（新規予定）
- [ ] [mk/test_runtime.mk](../../mk/test_runtime.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Linux x86-64 / AArch64 直接 syscall（`socket`, `bind`, `listen`, `accept`/`accept4`, `connect`, `sendto` [`MSG_NOSIGNAL`], `recvfrom`, `setsockopt`, `getsockopt`, `getsockname`, `getpeername`, `shutdown`）が実装されること
- [ ] SRFI 106 API（`make-client-socket`, `make-server-socket`, `socket-accept`, `socket-recv`, `socket-send`, `socket-shutdown`, `socket-close`, `socket-input-port`, `socket-output-port`, `call-with-socket`, 定数群）が AOT ＆ 4 インタプリタモードで動作すること
- [ ] `examples/tcp/minimal_echo_server.scm` および `tests/srfi/test_srfi_106.scm`（Keep-Alive、相手切断時の `SIGPIPE` 非発生）が AOT ＆ インタプリタ全モードで PASS すること
- [ ] [docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md) を更新し、`make test_r7rs_traceability` 含む全品質ゲートを通過すること
