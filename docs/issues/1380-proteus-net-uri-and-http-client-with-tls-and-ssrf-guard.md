---
ID: 1380
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] (proteus net uri) RFC 3986 パーサ ＆ (proteus net http client)（HTTPS/TLS 連携・リダイレクト上限・SSRF/ダウングレード防御付き） (ID: 1380)

## 1. 概要 / Summary
`proteus mod` が外部の `curl` / `git` に依存せずに Git リポジトリのリリースアーカイブ（例：`https://github.com/<org>/<repo>/archive/v0.2.0.tar.gz`）を直接取得するには、既存のサーバ側ネットワーク資産（[tcp.sld](../../lib/proteus/net/tcp.sld), [http.sld](../../lib/proteus/net/http.sld)）に加え、クライアント側の 2 つの標準ライブラリが不可欠である。

本 Issue では以下を R7RS `.sld` として整備する。
1. **`(proteus net uri)`**: RFC 3986 準拠の URI パーサ・正規化器・パーセントデコード／エンコード（`scheme`, `userinfo`, `host`, `port`, `path`, `query`, `fragment` 抽出および CWE-20/CWE-74 制御文字・CRLF インジェクション拒否）。
2. **`(proteus net http client)`**: HTTP/1.1 クライアント（Keep-Alive・`Content-Length` / `Transfer-Encoding: chunked` ストリーミング読取・タイムアウト・最大サイズ上限 CWE-400）および HTTPS（TLS 1.3 終端・SNI・証明書検証、DSN-38 Stage 3 L4.5 TLS 連携）対応。GitHub 等の 301/302/307/308 リダイレクト追従（`github.com` → `codeload.github.com`）において、**リダイレクト回数上限・`https://` → `http://` ダウングレード禁止（CWE-319）・ループバック/リンクローカル等への SSRF 防御（CWE-918）** を Fail-Closed で強制する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 Proteus HTTP サーバ ＆ ネットワークランタイムアーキテクチャ](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [tcp.sld](../../lib/proteus/net/tcp.sld)
  - [http.sld](../../lib/proteus/net/http.sld)
- 連携 Issue:
  - [Issue #1379 (proteus.mod / proteus.sum スキーマ ＆ MVS)](./1379-proteus-mod-manifest-sum-mvs-and-unified-sld-resolver.md)
  - [Issue #1381 (純粋 Scheme .tar.gz 展開器 ＆ モジュールキャッシュ)](./1381-mod-safe-pure-scheme-targz-extractor-and-content-addressed-cache.md)
  - [Issue #1382 (統合ドライバ proteus mod CLI サブコマンド群)](./1382-proteus-mod-cli-init-get-tidy-verify-vendor-and-offline.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `lib/proteus/net/uri.sld`（新規：RFC 3986 URI パーサ＆バリデータ）
- [ ] `lib/proteus/net/uri_impl.scm`（新規）
- [ ] `lib/proteus/net/http/client.sld`（新規：HTTP/HTTPS クライアント）
- [ ] `lib/proteus/net/http/client_impl.scm`（新規）
- [ ] `tests/runtime/test_net_uri_and_http_client.scm`（新規：ローカルループバック HTTP サーバ対向＆負例テスト）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1380-proteus-net-uri-and-http-client`

> （`polish-issue` フェーズで詳細化予定）

1. `(proteus net uri)` を純粋 Scheme（ゼロ外部依存）で実装し、IPv4/IPv6/ドメイン/相対 URI 解決・パーセントエンコード・CRLF/NUL インジェクション拒否を網羅する。
2. `(proteus net http client)` を [tcp.sld](../../lib/proteus/net/tcp.sld) 上に実装し、ストリーミング読取（ダウンロードと同時に SHA-256 逐次計算可能）・チャンク転送デコード・リダイレクト安全追従・レスポンスサイズ/時間上限（CWE-400）を実装する。
3. HTTPS 経路については TLS 1.3 ソケットアダプタ（C-ABI OpenSSL/BoringSSL 最小 FFI または Pure Scheme TLS 層への抽象トランスポート口）を定義し、証明書検証失敗・`https→http` ダウングレード・認証ヘッダ他ホスト漏洩を Fail-Closed で拒否する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(proteus net uri)` が RFC 3986 正常系・相対解決・インジェクション負例テストを 100% PASS すること
- [ ] `(proteus net http client)` が Proteus 自身の `(proteus net http)` ローカルサーバに対して GET・リダイレクト・チャンク転送・タイムアウト・サイズ超過拒否を 100% PASS すること
- [ ] `https://` → `http://` ダウングレード・過剰リダイレクト・SSRF 禁止先（デフォルト拒否＋テスト用明示許可フラグ）が Fail-Closed で遮断されること
- [ ] `make test_r7rs_traceability`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
