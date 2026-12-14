---
ID: 1114
種別: Documentation
優先度: High
ステータス: Closed
完了日: 2026-12-15
---

# [DOC] DSN-38 TCP / HTTP サーバ ＆ Zero-libc ネットワーク基盤アーキテクチャ設計書策定 ＆ 台帳同期 (ID: 1114)

## 1. 概要 / Summary
Proteus の 4 系統インタプリタ実行モード（`proteus-vm` / `proteus` tiered & `--no-jit` / `proteus-cng`）および AOT コンパイラ（`--target=elf`）の双方で同一ソースコードを無改変実行（Single-Source Dual Execution）しながら実用的な TCP / HTTP ウェブサーバを構築するため、設計仕様書 [DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) を新設し、[MNG-01](../../../processes/MNG-01-document_ledger.md) および [docs/README.md](../../../README.md) へ同期登録した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 TCP / HTTP サーバ ＆ Zero-libc ネットワーク基盤アーキテクチャ設計書](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [MNG-01 文書管理・ドキュメント台帳](../../../processes/MNG-01-document_ledger.md)
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [docs/designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
- [x] [docs/processes/MNG-01-document_ledger.md](../../../processes/MNG-01-document_ledger.md)
- [x] [docs/README.md](../../../README.md)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `docs/1114-create-dsn38-tcp-http-server-and-network-runtime-architecture`

1. Stage 1（R7RS-small / R7RS-large / SRFI 標準基盤）、Stage 2（`epoll` / M:1 グリーンスレッド / L4 TCP 層・L7 HTTP/1.1 層分離 / フォールバック解消）、Stage 3（実 `io_uring` / M:N GC・OS TLS / TLS・FFI・Portable C OSAL）の 3 段階ロードマップと段階別 Example サーバ構成（`examples/tcp/`, `examples/http/`）を定義した。
2. `MNG-01` および `docs/README.md` に `DSN-38` を登録し、関連 Issue（`#1108`, `#1115`〜`#1121`）を起票・紐づけた。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] [DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)、[MNG-01](../../../processes/MNG-01-document_ledger.md)、[docs/README.md](../../../README.md) において絶対パス混入 0 件・相対リンク切れ 0 件であること
- [x] `bash .githooks/pre-commit`（`verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` / 残留チェック）をすべて通過すること

---

## 6. 検証結果 / Verification Results
- 絶対パス混入チェック: 0 件
- 相対リンク実在チェック: リンク切れ 0 件 (`BROKEN_LINKS=0`)
- `bash .githooks/pre-commit`: PASS（`verify_zero_gauche`, `lint_sexpr` 393 files, `test_lint_sexpr` 23 tests, `test_r7rs_traceability` 112 `.sld` / 49 `.scm`, residual `ulisp` check）
