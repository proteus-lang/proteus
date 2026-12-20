# Proteus Examples

言語ワークベンチ DSL チュートリアル（`dsl/mini_rules/`）および Single-Source Dual Execution 準拠の L4 TCP / L7 HTTP/1.1 ネットワークサーバ実装集です。

---

## 0. Language Workbench DSL Tutorial (`dsl/mini_rules/`)

「30分で検証付き小言語を作る」看板チュートリアルです。約 20 行の PEG 文法と約 40 行のステージ多相評価器から、解釈実行 (`Now`)・残余コード導出 (`proteus cogen`)・Zero-libc ELF 生成 (`proteus build`) までを体験できます。詳細は [docs/guide_dsl_workbench.md](../docs/guide_dsl_workbench.md) および [dsl/mini_rules/README.md](dsl/mini_rules/README.md) を参照してください。

```bash
# 1. インタプリタ実行 (Now ステージ) -> exit=2 (ALERT)
./bin/proteus run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  -- 503 250 443 1; echo "exit=$?"

# 2. 残余コード導出 (1st Futamura / Tower Collapse)
./bin/proteus cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  -o build/mini_rules_compiled.scm

# 3. Zero-libc ネイティブ ELF64 ビルド & 実行
./bin/proteus build build/mini_rules_compiled.scm -o build/mini_rules_bin
./build/mini_rules_bin 503 250 443 1; echo "ALERT=$?"  # 2
./build/mini_rules_bin 200 50 22 1;   echo "DROP=$?"   # 1
./build/mini_rules_bin 200 50 443 1;  echo "ALLOW=$?"  # 0
```

| ディレクトリ / ファイル | レイヤー | 依存ライブラリ | 概要 |
| :--- | :--- | :--- | :--- |
| [dsl/mini_rules/](dsl/mini_rules/) | **DSL / Workbench** | `(scheme base)`, `(proteus workbench)` | HTTP/TCP 整数フィルタ判定ルール DSL（`rules.peg` / `rules_interp.scm` / `sample.rules`） |
| [export/](export/) | **C ABI / FFI Export** | `(define-export ...)` | `--target=c-lib` / `--target=shared` / `--target=wasm-via-c` による Python / Go / Rust / ブラウザ Wasm32 テンプレート |
| [synapse/embedded_data_plane_dsl.scm](synapse/embedded_data_plane_dsl.scm) | **Synapse / Zero-libc** | `(define-data-plane ...)` | `--enable-synapse-planes` によるアフィン検証・GC 0・Fuel 有界停止組み込み DSL |

---

## 1. Network & Server Examples (`tcp/`, `http/`)

Single-Source Dual Execution（単一 Scheme ソースが全 4 インタプリタ経路および AOT ネイティブ ELF バイナリの双方で無改変動作）に準拠した、L4 TCP と L7 HTTP/1.1 の分離リファレンス実装集です。詳細は [DSN-38](../docs/designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) を参照してください。

| ファイル | レイヤー | 標準ライブラリ依存 | 概要 |
| :--- | :--- | :--- | :--- |
| [tcp/minimal_echo_server.scm](tcp/minimal_echo_server.scm) | **L4 TCP** | `(scheme base)`, `(proteus net tcp)` | 最小 TCP Echo サーバ（Keep-Alive・エフェメラルポート `0`・`MSG_NOSIGNAL` 相手切断耐性） |
| [http/minimal_http_server.scm](http/minimal_http_server.scm) | **L7 HTTP/1.1** | `(scheme base)`, `(srfi 27)`, `(proteus net http)` | Stage 1 (M1) 最小 HTTP/1.1 サーバ（Keep-Alive・`Date:` IMF-fixdate・`/`, `/health`, `/json`・`400`/`404`/`413`/`431` 応答） |
| [http/concurrent_http_server.scm](http/concurrent_http_server.scm) | **L7 HTTP/1.1** | `(scheme base)`, `(srfi 27)`, `(srfi 170)`, `(proteus net tcp)`, `(proteus net http)` | Stage 2 (M2) 並行 HTTP/1.1 サーバ（SRFI 18 M:1 グリーンスレッド + 持続 `EPOLLET` `epoll` + `--workers N` `SO_REUSEPORT` マルチワーカー・`/`, `/health`, `/api/info`, `/json`, `POST /echo`） |

---

## 2. ネットワークサーバ実行方法 / Usage (Dual Execution)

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

# SO_REUSEPORT マルチワーカー並列起動（4 プロセス）
./bin/proteus --fuel unlimited examples/http/concurrent_http_server.scm 8080 --workers 4
./bin/proteus-vm --fuel unlimited examples/http/concurrent_http_server.scm 8080 --workers 4
```

### AOT ネイティブ ELF コンパイル ＆ 実行

```bash
# GC 有効標準ライブラリ (build/proteus_stdlib_gc.o) と自動リンクして自己完結 ELF を生成
./bin/proteus build -o build/minimal_echo_server examples/tcp/minimal_echo_server.scm
./build/minimal_echo_server 8080

./bin/proteus build -o build/minimal_http_server examples/http/minimal_http_server.scm
./build/minimal_http_server 8080

./bin/proteus build -o build/concurrent_http_server examples/http/concurrent_http_server.scm
./build/concurrent_http_server 8080
./build/concurrent_http_server 8080 --workers 4
```

### HTTP/1.1 動作確認 (`curl`)

```bash
curl -i http://127.0.0.1:8080/
curl -i http://127.0.0.1:8080/health
curl -i http://127.0.0.1:8080/json
```
