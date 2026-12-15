# Proteus Network & Server Examples

Single-Source Dual Execution（単一 Scheme ソースが全 4 インタプリタ経路および AOT ネイティブ ELF バイナリの双方で無改変動作）に準拠した、L4 TCP と L7 HTTP/1.1 の分離リファレンス実装集です。詳細は [DSN-38](../docs/designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) を参照してください。

---

## 1. ディレクトリ構成 / Layout

| ファイル | レイヤー | 標準ライブラリ依存 | 概要 |
| :--- | :--- | :--- | :--- |
| [tcp/minimal_echo_server.scm](tcp/minimal_echo_server.scm) | **L4 TCP** | `(scheme base)`, `(scheme write)`, `(scheme process-context)`, `(srfi 106)` | 最小 TCP Echo サーバ（Keep-Alive・エフェメラルポート `0`・`MSG_NOSIGNAL` 相手切断耐性） |
| [http/minimal_http_server.scm](http/minimal_http_server.scm) | **L7 HTTP/1.1** | `(scheme base)`, `(scheme write)`, `(scheme process-context)`, `(srfi 106)`, `(srfi 207)`, `(srfi 19)`, `(srfi 27)`, `(scheme json)` | Stage 1 (M1) 最小 HTTP/1.1 サーバ（Keep-Alive・`Date:` IMF-fixdate・`/`, `/health`, `/json`・`400`/`404`/`431` 応答） |
| [http/concurrent_http_server.scm](http/concurrent_http_server.scm) | **L7 HTTP/1.1** | 上記 + `(srfi 18)` | Stage 2 (M2) 並行 HTTP/1.1 サーバ（M:1 グリーンスレッド + 非ブロッキング SRFI 106 + `epoll` 自動パーク・`/`, `/health`, `/api/info`, `/json`, `POST /echo`） |

---

## 2. 実行方法 / Usage (Dual Execution)

### インタプリタ実行 (`proteus`, `proteus-vm`, `proteus-cng`)

```bash
# L4 TCP Echo サーバ（ポート 8080、省略可）
./bin/proteus examples/tcp/minimal_echo_server.scm 8080
./bin/proteus-vm examples/tcp/minimal_echo_server.scm 8080
./bin/proteus-cng examples/tcp/minimal_echo_server.scm 8080

# L7 HTTP/1.1 サーバ（M1 逐次 / M2 並行、ポート 8080、第2引数で最大接続数制限も指定可）
./bin/proteus examples/http/minimal_http_server.scm 8080
./bin/proteus-vm examples/http/minimal_http_server.scm 8080
./bin/proteus examples/http/concurrent_http_server.scm 8080
./bin/proteus-cng examples/http/concurrent_http_server.scm 8080
```

### AOT ネイティブ ELF コンパイル ＆ 実行

```bash
# GC 有効標準ライブラリ (build/proteus_stdlib_gc.o) と自動リンクして自己完結 ELF を生成
./build/proteus-modular --target=elf -o build/minimal_echo_server examples/tcp/minimal_echo_server.scm
./build/minimal_echo_server 8080

./build/proteus-modular --target=elf -o build/minimal_http_server examples/http/minimal_http_server.scm
./build/minimal_http_server 8080

./build/proteus-modular --target=elf -o build/concurrent_http_server examples/http/concurrent_http_server.scm
./build/concurrent_http_server 8080
```

### HTTP/1.1 動作確認 (`curl`)

```bash
curl -i http://127.0.0.1:8080/
curl -i http://127.0.0.1:8080/health
curl -i http://127.0.0.1:8080/json
```
