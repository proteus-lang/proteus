---
ID: 1238
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Playground: 仮想ループバックによる TCP / HTTP サーバ（(proteus net tcp) / (proteus net http)）体験機能の追加 (ID: 1238)

## 1. 概要 / Summary
ブラウザ内仮想ループバック（`proteus_host_io` 経由のインメモリ仮想ソケット OSAL）と Playground 内蔵 HTTP/TCP クライアント UI を実装し、`examples/http/minimal_http_server.scm` と同一の `(proteus net tcp)` / `(proteus net http)` コードを静的サイト完結のままブラウザ上で体験できるようにする（案 A ベース）。

※ 将来拡張として、Service Worker 連携による `fetch` / `<iframe>` ライブプレビュー（案 B: [1239](1239-playground-service-worker-live-http-preview.md)）も検討対象として整理する。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue: [1234](1234-playground-cleanup-legacy-eval-and-add-pure-vm-libs.md)（純粋計算系ライブラリ `bytestring` / `json` / `random` 追加）
- 関連資料: （`polish-issue` で詳細化）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/socket.scm](../../lib/core/socket.scm)
- [ ] [lib/proteus/net/tcp_impl.scm](../../lib/proteus/net/tcp_impl.scm)
- [ ] [lib/proteus/net/http_impl.scm](../../lib/proteus/net/http_impl.scm)
- [ ] [examples/http/minimal_http_server.scm](../../examples/http/minimal_http_server.scm)
- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [site/proteus-wasm-host.js](../../site/proteus-wasm-host.js)
- [ ] [site/playground.html](../../site/playground.html)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1238-playground-virtual-loopback-tcp-http-server`

1. （`polish-issue` で詳細化）**案 A（主軸）: 仮想ソケット層（`:wasm-js` OSAL）** — `proteus_host_io` 経由のインメモリ仮想 FD テーブル（`listen` / `accept` / `connect` / `recv` / `send` / `close`）および `socket-realtime-sec` ホスト接続、静的ファイル配信の無効化または VFS 化の設計。
2. （`polish-issue` で詳細化）**依存ライブラリ・ビルド配置の整理** — Issue 1234 の純粋計算系ライブラリ（`bytestring` / `json` / `random`）を活用し、`(proteus net tcp)` / `(proteus net http)` を `proteus-vm.wasm` に同梱するか遅延ロード Wasm へ分離するかのサイズ計測と決定。
3. （`polish-issue` で詳細化）**Worker リクエスト駆動 & 内蔵クライアント UI** — リクエストキュー（複数リクエスト・Keep-Alive・生 TCP バイト列）を Fuel/タイムアウト保護付きで `http-serve-seq` / `tcp-serve-seq` へ投入し、Status / Headers / Body / 生 HTTP ワイヤダンプを表示する UI と E2E テストの実装。
4. （将来拡張: [1239](1239-playground-service-worker-live-http-preview.md)）**案 B: Service Worker / `<iframe>` ライブプレビュー連携** — スコープ管理および CSP（`frame-src`）設計を伴う後続拡張として位置付ける。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] （`polish-issue` で詳細化）静的サイトのまま、`examples/http/minimal_http_server.scm` ベースの HTTP/TCP サーバが仮想ループバック上で動作し、内蔵クライアント UI からリクエスト送信・応答確認・ワイヤダンプ表示ができること。
- [ ] （`polish-issue` で詳細化）Fuel / タイムアウト保護、境界チェック（CWE-125/400/787）、および `test_playground_site_e2e` を含む関連品質ゲートが PASS すること。
