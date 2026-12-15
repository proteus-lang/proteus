---
ID: 1133
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-16
---

# [FEAT/ENH] `(proteus net tcp)` / `(proteus net http)` 2 層標準ライブラリの切り出し ＆ ネットワークサンプル群リファクタリング (ID: 1133)

## 1. 概要 / Summary
現在、Proteus のネットワークサンプルサーバ 3 種（L4 TCP Echo M1: [minimal_echo_server.scm](../../../../examples/tcp/minimal_echo_server.scm)、L7 HTTP/1.1 M1: [minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm)、L7 HTTP/1.1 Concurrent M2: [concurrent_http_server.scm](../../../../examples/http/concurrent_http_server.scm)）に、ソケットライフサイクル（`accept`/`close`/CLI 引数パース）、`SRFI 18` + `epoll` 並行フック、1 秒 RFC 9110 `Date` キャッシュ、CWE-125 境界安全なゼロコピー HTTP/1.1 パース、`\r\n\r\n` ヘッダフレーミング、`Content-Length` 読み取り、Keep-Alive 状態遷移、および単一バッファレスポンス組み立てのボイラープレートが重複していた。

Single-Source Dual Execution（全インタプリタモード＋AOT ELF）と既存ゼロアロケーション性能を維持しつつ **R7RS（`lib/scheme/`）・SRFI（`lib/srfi/`）・Proteus 独自（`lib/proteus/`）の厳格な層分離**を実現するため、以下のアーキテクチャを実装した：
1. **厳格な 3 層ライブラリ配置と依存 DAG**:
   - `lib/scheme/`（R7RS 標準）・`lib/srfi/`（SRFI 標準）・`lib/core/`（R7RS/SRFI 実装本体）には Proteus 独自ネットワークコードを一切混在させない。
   - Proteus 独自 2 層ネットワークライブラリは `lib/proteus/net/` 配下に完結させた（[tcp.sld](../../../../lib/proteus/net/tcp.sld) + [tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm)、[http.sld](../../../../lib/proteus/net/http.sld) + [http_impl.scm](../../../../lib/proteus/net/http_impl.scm) — 既存 `lib/proteus/axiom/`・`lib/proteus/synapse/passes/` と同一規約）。
   - ビルド定義も [mk/sources.mk](../../../../mk/sources.mk) に専用変数 `PROTEUS_NET_LIBS` を新設し、インタプリタ登録ファイルも [proteus_net_libs.scm](../../../../src/driver/proteus_net_libs.scm) として R7RS/SRFI 用の [interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) から厳格分離した。
2. **AOT Pass 010（[010_library.scm](../../../../src/frontends/scheme/010_library.scm)）の推移的 `import` 展開対応**:
   - 従来の `desugar-libraries-and-imports` はトップレベルの `import` のみを展開し、ライブラリ定義内部の `(lib-rec-imports rec)` を再帰展開しなかったため、ユーザースクリプトが `(import (proteus net http))` のみを記述した際に `(proteus net tcp)` や `(srfi 18)`/`(srfi 19)`/`(srfi 106)`/`(srfi 207)`/`(scheme json)` が未展開となった。
   - `010_library.scm` に循環検出付き推移的展開（`instantiate-library-with-deps`）と `import-subst` 伝播を追加し、1 ライブラリ 1 回限りの実体化（共有状態 `*tcp-active-conns*` の単一化）と `check_scheme_no_diff` 0 差分を両立した。
3. **全インタプリタモードでのネイティブ速度維持（ベンチマーク無劣化保証）**:
   - `lib/proteus/net/{tcp_impl,http_impl}.scm` を `PROTEUS_NET_LIBS` として `build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` にネイティブ結合し、[proteus_net_libs.scm](../../../../src/driver/proteus_net_libs.scm) で `(%eval-register-library! '(proteus net tcp) ...)` / `'(proteus net http)` を登録した。
   - [compile_and_go.scm](../../../../src/driver/compile_and_go.scm) の `%cng-r7rs-small-builtin-import?` で `(proteus net tcp)` / `(proteus net http)` を認識させて `proteus-cng` の sticky `eval` フォールバックを回避し、[jit.scm](../../../../src/driver/jit.scm) の `keep-list`（`proteus_host_export_table`）へ全 25 エクスポートを公開した。
   - コールバック橋渡し：`proteus-vm` / `tiered` では `%vm-export-arg`（[bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)）が直接引数の VM クロージャを自動ラップするため、`http-route` に渡されたハンドラはネイティブ呼び出し可能となり、`eval` / `trace` でも `%eval-wrap-callable` によりそのまま呼び出せる。
4. **事前エンコード応答によるゼロアロケーション高速パス継承**:
   - `http-route` 生成時にメソッド・パスを UTF-8 バイトベクタへ事前変換し、`http-text` / `http-response` 等の静的レスポンス記述子に事前計算済み `Content-Length` テーブル（0..128）および Keep-Alive サフィックスを保持させることで、`/health` 等のホットパスを 1 回の `make-bytevector` + 3 回の `bytevector-copy!` で完結させ、Issue #1125 / #1128 以上のスループットを達成した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §1.2 / §5.4 / §5.5 L4 汎用 TCP サーバ ＆ L7 HTTP/1.1 サーバ層分離アーキテクチャ](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1116 (SRFI 106 & M1 TCP Echo Example: クローズ済み)](1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md)
  - [Issue #1119 (SRFI 19/27 & M1 HTTP/1.1 Example: クローズ済み)](1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)
  - [Issue #1125 (HTTP 短期アロケーション削減 & 1秒 Date キャッシュ: クローズ済み)](1125-reduce-http-per-request-allocations-and-p99-gc-spikes.md)
  - [Issue #1127 (M2 並行 HTTP/1.1 Example & ベンチマーク: クローズ済み)](1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md)
  - [Issue #1128 (`epoll` 持続登録化: クローズ済み)](1128-implement-persistent-epoll-registration-for-srfi18-sockets.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../../../benchmarks/network/RESULTS.md)
  - [ベンチマークベースライン (benchmarks/BASELINE.md)](../../../../benchmarks/BASELINE.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [tcp.sld](../../../../lib/proteus/net/tcp.sld) ＆ [tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm)（新設）— `(proteus net tcp)` L4 トランスポートライブラリ（R7RS `lib/scheme/`・SRFI `lib/srfi/`・`lib/core/` から厳格分離）
- [x] [http.sld](../../../../lib/proteus/net/http.sld) ＆ [http_impl.scm](../../../../lib/proteus/net/http_impl.scm)（新設）— `(proteus net http)` L7 HTTP/1.1 プロトコルライブラリ
- [x] [proteus_net_libs.scm](../../../../src/driver/proteus_net_libs.scm)（新設）— `(proteus net tcp)` / `(proteus net http)` 専用のインタプリタ動的 import 登録（R7RS/SRFI 用の [interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) と厳格分離）
- [x] [src/frontends/scheme/010_library.scm](../../../../src/frontends/scheme/010_library.scm) — `define-library` 内部 `import` の循環安全・推移的展開と `import-subst` 伝播
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `%cng-r7rs-small-builtin-import?` への `(proteus net tcp)` / `(proteus net http)` 追加および `*cng-tier1-unsafe-host-externs*` へのコールバック伴う I/O 手続き登録
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — `keep-list`（`proteus_host_export_table`）への `(proteus net tcp)` / `(proteus net http)` 全エクスポート追加
- [x] [mk/sources.mk](../../../../mk/sources.mk), [mk/build.mk](../../../../mk/build.mk), [mk/test_compiler.mk](../../../../mk/test_compiler.mk), [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `PROTEUS_NET_LIBS` 定義、JIT/VM 結合・`lint_sexpr` 対象登録、`test_proteus_net_libs` 追加、および `test_http_alloc_and_date_cache` のネイティブライブラリ化整合
- [x] [examples/tcp/minimal_echo_server.scm](../../../../examples/tcp/minimal_echo_server.scm), [examples/http/minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm), [examples/http/concurrent_http_server.scm](../../../../examples/http/concurrent_http_server.scm), [examples/README.md](../../../../examples/README.md) — 3 サンプルのリファクタリングおよびドキュメント同期
- [x] [test_proteus_net_libs.scm](../../../../tests/runtime/test_proteus_net_libs.scm) ＆ [test_proteus_net_e2e.py](../../../../tests/runtime/test_proteus_net_e2e.py)（新設）— 単体テスト（4 モード＋AOT ELF）および全 5 実行モード・Keep-Alive・未読ボディ自動ドレイン・431/413/400・`max-conns` FD リーク検証
- [x] [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) ＆ [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — 再計測および無劣化確認記録

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-125**<br>Out-of-Bounds Bytevector Read | 悪意ある HTTP リクエスト（空行・スペース欠落・境界値スライス）でバイトベクタ走査が範囲外アクセスを起こすリスク。 | 全スライス補助手続き（`%http-bv-index-u8`, `%http-bv-index-crlf`, `%http-bv-eq-range?`, `%http-bv-ascii-ci-eq?`, `%http-bv-ascii-ci-prefix?`, `%http-parse-decimal-range`）で `0 <= start <= end <= (bytevector-length bv)` を厳密検査し、異常時は `#f` 返却して `400 Bad Request` へフェイルクローズする。 |
| **CWE-400**<br>Connection, Header & Body Exhaustion / FD Leak | 大量同時接続、巨大ヘッダ、巨大 `Content-Length`、またはハンドラ例外時のソケット未クローズにより FD・ヒープが枯渇するリスク。 | `tcp-serve-concurrent` で同時アクティブ接続上限（既定 `4096`）超過時に即 `socket-close` し、`tcp-serve-seq`（`dynamic-wind` + `guard`）と `tcp-serve-concurrent`（`guard`）で例外時も確実に `socket-close` ＆アクティブ数減算を行う。HTTP 層ではヘッダ `8192` B 超を `431`、ボディ `65536` B 超を `413`、`Content-Length` 桁溢れ（`> 10000000`）を `400` で即時拒否し接続を閉じる。 |
| **CWE-444**<br>HTTP Request Smuggling / Keep-Alive Desync | `POST` リクエストのボディをハンドラが読まずに終了した場合（例: `404` ルート）や重複・不正 `Content-Length` により、後続バイト列が別リクエストとして誤解釈されるリスク。 | 10 進数以外の文字や矛盾する重複 `Content-Length` ヘッダを `400 Bad Request` で拒否する。ハンドラ終了時に `keep-alive?` かつ `clen > 0` かつ `body-status == 'unread` であれば自動で `clen` バイトをドレインし、ドレイン中 EOF 時は `keep-alive?` を `#f` へ降格して確実に切断する。 |
| **CWE-835**<br>Circular `define-library` Import Loop | AOT Pass 010 でライブラリ間の循環 `import` によりコンパイラが無限再帰に陥るリスク。 | [010_library.scm](../../../../src/frontends/scheme/010_library.scm) の推移的展開で `loading-stack` を追跡し、循環検知時に `[R7RS §5.6.1] circular library import detected` エラーで即時停止する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples`

### Phase 1: AOT Pass 010 の推移的ライブラリ展開対応 (`src/frontends/scheme/010_library.scm`)
1. **[src/frontends/scheme/010_library.scm](../../../../src/frontends/scheme/010_library.scm)**:
   - `instantiate-library` を拡張し、`import-subst`（依存ライブラリの公開名 → 名前空間付き内部名）を受け取って `full-subst = (append own-subst import-subst)` で本体をリネーム・再エクスポート解決できるようにする（既存 1 引数呼び出しの後方互換も維持）。
   - `instantiate-library-with-deps` を新設し、`(lib-rec-imports rec)` を循環検査（`loading-stack`）付きで再帰的に実体化してから `rec` を実体化する。既に `cur-aliases` に登録済みのライブラリは再実体化せず再利用することで、共有セル（例: `*tcp-active-conns*`）の一意性を保証する。
   - `desugar-libraries-and-imports` のトップレベル `import` 展開を `instantiate-library-with-deps` 経由に統一する（`import` を含まないコードへの影響ゼロ → `check_scheme_no_diff` 0 差分）。

### Phase 2: L4 トランスポートライブラリ `(proteus net tcp)` 新設 (`lib/proteus/net/tcp.sld`, `lib/proteus/net/tcp_impl.scm`)
1. **[lib/proteus/net/tcp.sld](../../../../lib/proteus/net/tcp.sld)**:
   - ヘッダに `;;; Traceability: docs/ref_r7rs_compliance.md` を明記。
   - `(define-library (proteus net tcp) (export tcp-active-connections tcp-send-all tcp-recv tcp-for-each-chunk tcp-pipe! tcp-serve-seq tcp-serve-concurrent run-tcp-seq-cli run-tcp-concurrent-cli) (import (scheme base) (scheme write) (scheme process-context) (srfi 18) (srfi 106)) (include "tcp_impl.scm"))`。
2. **[lib/proteus/net/tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm)**（2 引数算術・固定引数手続き厳守・`%tcp-*` / `*tcp-*` 内部接頭辞で名前衝突防止）:
   - `*tcp-active-conns*` (`(cons 0 '())`)、`*tcp-default-max-active*` (`4096`)、`*tcp-chunk-size*` (`4096`)。
   - `tcp-active-connections`, `tcp-send-all`, `tcp-recv`, `tcp-for-each-chunk`, `tcp-pipe!`, `tcp-serve-seq`, `tcp-serve-concurrent`, `run-tcp-seq-cli`, `run-tcp-concurrent-cli` を実装（`dynamic-wind` + `guard` クローズ保護、`socket-set-wait-hooks! green-wait-fd-readable! green-wait-fd-writable! green-epoll-unregister-fd!` 連携、CWE-400 上限管理、`max-conns` 到達時 `thread-join!` 完了待機）。

### Phase 3: L7 HTTP/1.1 プロトコルライブラリ `(proteus net http)` 新設 (`lib/proteus/net/http.sld`, `lib/proteus/net/http_impl.scm`)
1. **[lib/proteus/net/http.sld](../../../../lib/proteus/net/http.sld)**:
   - ヘッダに `;;; Traceability: docs/ref_r7rs_compliance.md` を明記し、16 手続きをエクスポート。
2. **[lib/proteus/net/http_impl.scm](../../../../lib/proteus/net/http_impl.scm)**（2 引数算術・固定引数手続き厳守・`%http-*` / `*http-*` 内部接頭辞・インポート名衝突回避）:
   - 1 秒 RFC 9110 Date キャッシュ (`get-rfc9110-date-bv`)。
   - ゼロコピー・CWE-125 境界安全走査。
   - 12 スロット固定ベクタ `#(head-bv m0 m1 p0 p1 h0 h1 clen peer leftover body-status body-bv)` によるリクエスト表現と遅延 `http-request-body` / 未読ボディ自動ドレイン（CWE-444 対策）。
   - `431`（8,192 B 超ヘッダ）・`413`（65,536 B 超ボディ）・`400`（不正リクエスト／矛盾 `Content-Length`）・`404`（未一致ルート）。
   - 静的応答 Keep-Alive サフィックス事前構築 ＆ 単一バッファ `make-bytevector` + `bytevector-copy!` シリアライズ。
   - `http-route`, `http-router`, `http-serve-seq`, `http-serve-concurrent`, `run-http-server-cli`, `run-http-concurrent-cli`。

### Phase 4: インタプリタ・ビルド配線 ＆ サンプルサーバ 3 種リファクタリング
1. **[src/driver/proteus_net_libs.scm](../../../../src/driver/proteus_net_libs.scm)**（R7RS/SRFI の `interpreter_large_libs.scm` から分離）。
2. **[src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)** ＆ **[src/driver/jit.scm](../../../../src/driver/jit.scm)**。
3. **[mk/sources.mk](../../../../mk/sources.mk)**, **[mk/build.mk](../../../../mk/build.mk)**, **[mk/test_compiler.mk](../../../../mk/test_compiler.mk)**, **[mk/test_runtime.mk](../../../../mk/test_runtime.mk)**。
4. 既存 3 サンプルのリファクタリング ＆ [examples/README.md](../../../../examples/README.md) 同期。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `lib/scheme/`（R7RS）・`lib/srfi/`（SRFI）・`lib/core/` と厳格分離された `lib/proteus/net/`（`tcp.sld`/`tcp_impl.scm`・`http.sld`/`http_impl.scm`）および [proteus_net_libs.scm](../../../../src/driver/proteus_net_libs.scm) が実装され、全 25 エクスポート（TCP 9 + HTTP 16）と 2 引数算術・固定引数制約・外部依存ゼロを満たすこと
- [x] 既存 3 サンプル（[minimal_echo_server.scm](../../../../examples/tcp/minimal_echo_server.scm), [minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm), [concurrent_http_server.scm](../../../../examples/http/concurrent_http_server.scm)）が宣言的な最小構成へリファクタリングされ、`bin/proteus` (JIT / `--mode=tiered`), `bin/proteus-vm`, `bin/proteus-cng`, および `proteus --target=elf` の全 5 実行経路で `LISTENING <port>` 出力とプロトコル互換（`status`/`server`/`active_conns`/`nonce`）を維持して PASS すること
- [x] `test_proteus_net_libs` により、Keep-Alive 連続リクエスト（`GET /health`, `GET /json`, `POST /echo`）、未読ボディ自動ドレイン（ボディ付き `POST /unknown` 404 直後の同一接続 `GET /health` 200）、8,192 B 超ヘッダ `431`、65,536 B 超 `Content-Length` `413`、不正ヘッダ `400`、`max-conns` 終了・FD リークなしが全 5 実行経路で 100% PASS すること
- [x] `python3 benchmarks/network/run_network_bench.py` で全ターゲット `errors = 0` を達成し、リファクタリング前（#1128 基準）と比較してスループット・レイテンシに有意な劣化がないことが [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) および [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録されること
- [x] `./bootstrap.sh` (`stage2 == stage3`)、`make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`、`test_proteus_net_libs`、`test_srfi_106`、`test_srfi_19_27_m1`、`test_srfi_18`、`test_http_alloc_and_date_cache`、`test_m2_concurrent_http`、`test_cng_import_no_fallback`、`test_tiered_tier1_srfi_promotion`、`test_trace_eval_import_startup`、`test_r7rs_jit_cng` (`923/923×4`)、`make test_fast`、`make test_verify_regression`、および `bash .githooks/pre-commit` が 100% PASS すること

---

## 7. 検証・ベンチマーク結果サマリー / Verification & Benchmark Results (`2026-12-16`)

### 品質ゲート・テスト結果
| ゲート / テストスイート | 結果 | 備考 |
| :--- | :---: | :--- |
| `./bootstrap.sh` (3-stage fixed-point) | **PASS** | `stage2-modular == stage3-modular` (SHA-256 `56e340420674c018bc6712b06ec31364321b90ab8262c62d1672d80ad1df3986`)、Stage 0b/0c 49/49、Stage 3 スモーク `42` |
| `verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` / `check_scheme_no_diff` | **PASS** | 409 ファイル括弧均衡、23/23 lint 単体、121 `.sld` & 56 `.scm` トレーサビリティ、`check_scheme_no_diff` **0 差分** |
| `make test_proteus_net_libs` | **PASS** | `(proteus net tcp/http)` 単体（4 モード＋AOT ELF）＋ 3 サーバ × 5 モード E2E（Keep-Alive, `POST` 未読ボディ自動ドレイン, `431`, `413`, `400`, `max-conns`）全 PASS |
| `test_srfi_106` / `test_srfi_19_27_m1` / `test_srfi_18` / `test_http_alloc_and_date_cache` / `test_m2_concurrent_http` | **PASS** | 全 4 モード＋AOT ELF＋M1/M2 E2E PASS |
| `test_cng_import_no_fallback` / `test_tiered_tier1_srfi_promotion` / `test_trace_eval_import_startup` | **PASS** | CNG/Tiered ネイティブ昇格・`trace`/`eval` 起動 `3.4 / 3.2 ms`・env セル隔離 PASS |
| `make test_r7rs_jit_cng` / `make test_fast` / `make test_verify_regression` | **PASS** | R7RS **923/923×4**（100% 差分化一致）、`test_fast` Tier 1〜3 全 PASS、`test_verify_regression` 6/6 |

### ネットワークベンチマーク実測（`python3 benchmarks/network/run_network_bench.py`, `errors = 0`, `failures = 0`）
| Workload | Proteus `cng` | Proteus AOT ELF | Proteus `vm` | Proteus `tiered` | Proteus `trace` | Proteus `eval` | Rust 1.75.0 | Go 1.22.2 | Python 3.12.3 | Erlang OTP 25 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **M1 TCP Echo (`c = 1`)** | 15,441.8 req/s | 15,505.7 req/s | 15,447.8 req/s | 15,338.7 req/s | 15,523.8 req/s | 15,125.9 req/s | 15,906.9 req/s | 13,940.9 req/s | 15,166.3 req/s | 14,758.2 req/s |
| **M1 HTTP (`c = 1`)** | 14,602.9 req/s | 14,408.6 req/s | 14,200.3 req/s | 14,128.5 req/s | 14,211.9 req/s | 13,917.7 req/s | 14,760.0 req/s | 12,434.9 req/s | 12,590.8 req/s | 11,965.9 req/s |
| **M2 HTTP (`c = 64`)** | **94,537.0 req/s** | 81,467.4 req/s | **68,480.9 req/s** | **63,588.7 req/s** | - | - | 200,198.4 req/s | 194,435.2 req/s | 93,525.2 req/s | 89,894.7 req/s |
| **M2 HTTP (`c = 256`)** | **87,261.2 req/s** | 79,341.1 req/s | **65,860.8 req/s** | **56,547.7 req/s** | - | - | 203,234.2 req/s | 190,190.6 req/s | 93,515.0 req/s | 90,292.2 req/s |
| **M2 HTTP (`c = 1,000`)** | **62,730.9 req/s** | 65,572.6 req/s | **52,006.5 req/s** | **46,784.2 req/s** | - | - | 206,818.1 req/s | 173,415.3 req/s | 83,144.7 req/s | 82,147.5 req/s |
