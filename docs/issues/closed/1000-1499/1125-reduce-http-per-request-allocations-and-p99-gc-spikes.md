---
ID: 1125
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-15
---

# [FEAT/ENH] HTTP リクエスト処理における短期アロケーション削減 ＆ `p99` GC レイテンシスパイク抑制 (ID: 1125)

## 1. 概要 / Summary
[Issue #1122〜#1124 ネットワークベンチマーク](../../../../benchmarks/network/RESULTS.md) の HTTP/1.1 Keep-Alive 計測では、`Proteus tiered`（`p50 = 81.0 us` に対し `p99 = 185.3 us`）、`Proteus vm`（`p50 = 100.8 us` に対し `p99 = 215.9 us`）、`Proteus cng`（`p50 = 77.3 us` に対し `p99 = 134.7 us`）、`Proteus AOT ELF`（`p50 = 76.1 us` に対し `p99 = 126.0 us`）、さらに `eval` / `trace` でも `p99 = 1,340–1,366 us`（`p50` の約 4.2 倍）のテールスパイクが発生している。

アロケーション箇所の静的監査により、毎リクエストで以下の大量短期オブジェクト（1 リクエストあたり数十個〜数 KB）が生成・破棄されていることが判明した：
1. **[lib/core/socket.scm](../../../../lib/core/socket.scm) (`socket-recv`)**: デフォルト `size = 4096` の受信ごとに 4,096 バイトの新規 `bytevector` を確保し、`sys-recvfrom` 後に `bytevector-copy` で約 60 B を切り出して残余 4 KB バッファを即座にゴミ化している（12k req/s で **約 49 MB/s** の短期ヒープ汚染）。
2. **[lib/core/time_srfi19.scm](../../../../lib/core/time_srfi19.scm) (`date->string` / `%srfi19-pad-num`) ＆ [examples/http/minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm)**: 毎リクエスト `current-date` 構築 ＋ `open-output-string` ＋ `%srfi19-pad-num` の `number->string` / 再帰 `string-append` により RFC 9110 `Date:` ヘッダ（29 B）を毎回一から再生成している。
3. **[examples/http/minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm) (`read-http-head` / `handle-http-request` / `build-http-response`)**:
   - `read-http-head` が `hit = (bytestring-contains buf *crlf2*)` 後でも空の `rest` を毎回 `bytevector-copy`（`+hit+4 == len` 時も複製）し、初回呼び出し時の `buf = ""`（長さ 0）でも無条件で `bytevector-append` を実行する。
   - `handle-http-request` / `header-wants-close?` がヘッダ行ごとに `bytestring-split`（リスト＋複数部分 `bytevector`）→ `utf8->string` → `ascii-downcase`（毎行新規文字列）を生成する。
   - `build-http-response` が `string->utf8`（ボディ＋ヘッダの 2 回）＋ 13 引数 `string-append` ＋ `bytevector-append` により中間バッファを多重確保する。

本 Issue では、`socket-recv` 再利用スクラッチバッファ、`*srfi19-two-digits*` テーブル、RFC 9110 `Date:` 1 秒粒度キャッシュ、ゼロコピー・バイトベクタ範囲スキャナ、および単一バッファ `bytevector-copy!` レスポンス組立を導入し、意味論と安全性を保ったまま毎リクエストのアロケーション数・GC 頻度を劇的に削減して `p99` スパイクを抑制する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../../../benchmarks/network/RESULTS.md)
  - [Issue #1122 (DSN-38 Examples ベンチマーク比較: クローズ済み)](1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python.md)
  - [Issue #1123 (CNG 組込動的 import フォールバック解消: クローズ済み)](1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import.md)
  - [Issue #1124 (Tiered JIT Tier-1 昇格拡大: クローズ済み)](1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)
  - [Issue #1119 (SRFI 19 / HTTP Example: クローズ済み)](1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)
  - [DSN-38 TCP / HTTP サーバ ＆ ネットワーク基盤設計書](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/socket.scm](../../../../lib/core/socket.scm) — `socket-recv` の `<= 4096` 受信向け再利用スクラッチバッファ `*socket-recv-scratch*` 導入（返却時は厳密長 `bytevector-copy` を新規返却しエイリアシング防止）
- [x] [lib/core/time_srfi19.scm](../../../../lib/core/time_srfi19.scm) — `%srfi19-pad-num` の 00–99 事前確保テーブル `*srfi19-two-digits-zero*` / `*srfi19-two-digits-space*` 導入による `number->string` / `string-append` 削減
- [x] [examples/http/minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm) — RFC 9110 `Date:` 1 秒キャッシュ、ゼロコピー範囲スキャナ（`bv-index-u8`, `bv-index-crlf`, `bv-eq-range?`, `bv-ascii-ci-eq?`）、`read-http-head` 空残余ゼロコピー化＆CWE-400 ヘッダサイズガード修正、単一バッファ `bytevector-copy!` レスポンス構築
- [x] [tests/srfi/test_http_alloc_and_date_cache.scm](../../../../tests/srfi/test_http_alloc_and_date_cache.scm) ＆ [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `socket-recv` 非エイリアシング・RFC 9110 日時キャッシュ鮮度・HTTP/1.1 Keep-Alive/パイプライニング/400/404/431 境界・`/json` 回帰テスト追加
- [x] [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) / [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — `p99`・スループット改善結果の反映（`Proteus cng` `13,581.8 req/s / p99=114.1 us`, `Proteus tiered` `12,791.2 req/s / p99=122.2 us`）

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-416 / Buffer Aliasing**<br>`socket-recv` Shared Scratch Corruption | 共有スクラッチバッファを直接返却すると、次の `socket-recv` が前回返却したバイトベクタを上書き・破壊するリスク。 | `*socket-recv-scratch*` はカーネル `sys-recvfrom` の一時受信先としてのみ使用し、呼び出し元へは必ず `(bytevector-copy buf 0 n)` で厳密長 `n` の独立コピーを返却する（4,096 B 廃棄だけを撲滅）。また将来の並行呼び出しに備え、`n = 0` や部分読み取りでも共有バッファ参照を絶対に残さない。 |
| **CWE-125 / CWE-787 / CWE-400**<br>Out-of-Bounds Offset & Header Smuggling | ゼロコピーオフセット走査および単一バッファ `bytevector-copy!` で範囲外読み書きやヘッダサイズ上限回避が生じるリスク。 | `%bv-index-u8`, `%bv-index-crlf`, `%bv-eq-range?`, `%bv-ascii-ci-eq?` はすべて `start <= end <= (bytevector-length bv)` を明示検証し、`*http-max-header-bytes*`（8,192 B, CWE-400）超過時の `431` 拒否および不正リクエストライン時 `400` 拒否を維持する。 |
| **RFC 9110 §5.6.7**<br>Stale `Date:` Header Cache | キャッシュ更新判定に誤りがあると古い時刻の `Date:` ヘッダが返り続けるリスク。 | キャッシュキーは `(time-second (current-time time-utc))` の整数秒厳密一致（`=`）のみとし、秒が切り替わった瞬間に RFC 9110 GMT 文字列の UTF-8 バイトベクタを再計算して `*cached-date-sec*` / `*cached-date-bv*` ボックスセルを更新する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1125-reduce-http-per-request-allocations-and-p99-gc-spikes`

### Phase 1: `socket-recv` スクラッチバッファ導入 ＆ SRFI 19 二桁テーブル化 (`lib/core/socket.scm`, `lib/core/time_srfi19.scm`)
1. **[lib/core/socket.scm](../../../../lib/core/socket.scm)**:
   - デフォルト受信チャンク（`<= 4096` B）用の再利用バッファ `*socket-recv-scratch*` (`(make-bytevector 4096 0)`) を用意し、`(= size 0)` 用の共有空バイトベクタ `*socket-empty-bv*`（不変返却）と合わせて毎回 4 KB 確保・破棄を解消する。
   - `sys-recvfrom` 後は長さに依存せず常に `(bytevector-copy buf 0 n)`（厳密長 `n` の独立オブジェクト）を返し、呼び出し間のエイリアシングを完全に防ぐ（`size > 4096` 時は必要サイズ確保）。
2. **[lib/core/time_srfi19.scm](../../../../lib/core/time_srfi19.scm)**:
   - 0〜99 のゼロ埋め 2 桁／スペース埋め 2 桁文字列テーブルを用意し、`%srfi19-pad-num`（幅 2 かつ `0 <= val < 100`）で `number->string` ＆ 再帰 `string-append` の割り当てをゼロにする。

### Phase 2: `examples/http/minimal_http_server.scm` のゼロコピー解析 ＆ Date キャッシュ ＆ 単一バッファ応答組立
1. **RFC 9110 `Date:` 1 秒粒度キャッシュ**:
   - ボックス化セル（`*http-date-sec-cell*`, `*http-date-bv-cell*`）を保持し、`(time-second (current-time time-utc))` が前回と一致する場合は事前にエンコード済みの `Date: <RFC9110>\r\n` バイトベクタを即返却する。
   - 注意: `proteus` の全実行モード（`aot`, `vm`, `tiered`, `cng`）で安全に動作するボックスセル更新パターンを使用する。
2. **ゼロコピー・リクエストライン／ヘッダ走査**:
   - `bytestring-split`・`utf8->string`・`ascii-downcase` による行分割／文字列生成を廃止し、`head-bv` 上をインプレース（開始・終了バイトオフセット）で走査するヘルパ群（`%bv-index-u8`, `%bv-index-crlf`, `%bv-eq-range?`, `%bv-ascii-ci-eq?`）を実装する。
   - `GET`・パス（`/`, `/health`, `/json`）・HTTP バージョン（`HTTP/1.0` / `HTTP/1.1`）・`Connection: close` / `Connection: keep-alive` を部分バイトベクタ確保ゼロで直接判定する。
   - `read-http-head` では、`(> (bytevector-length leftover) 0)` 時のみ `bytestring-contains` を調べ、初回 `0` バイト時は即 `socket-recv` してコピーなしの高速経路を通す。また、`(+ hit 4) = len` 時は空の `(make-bytevector 0)` コピーを省略する（定数バイト列・高速戻り）。
3. **単一バッファ `bytevector-copy!` レスポンス構築**:
   - よく使う定数パート（`HTTP/1.1 `, `\r\nServer: Proteus-M1/0.1\r\nContent-Type: `, `; charset=utf-8` 含む定数バイトベクタ、`\r\nContent-Length: `, `\r\nConnection: keep-alive\r\n\r\n` / `close\r\n\r\n`）を事前バイトベクタ化しておき、`build-http-response` では合計バイト長を算出して **1 回の `(make-bytevector total-len)`** ＋ `bytevector-copy!` だけで最終レスポンスバイトベクタを組み立てる（固定よく使われる小レスポンス長 `3` 等の長さ文字列事前テーブルも併用）。
   - ※ Phase 2 の実装関数が [Issue #1124](1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md) で有効化した `--mode=tiered` Tier-1 昇格予算（`max-nodes = 360/480`・引数 `<= 8`）から溢れないよう小関数粒度を保つ。

### Phase 3: 回帰テスト ＆ ネットワークベンチマーク再計測
1. `tests/srfi/test_http_alloc_and_date_cache.scm` を新規作成し、`socket-recv` 連続受信データの非破壊性（複数ソケット・分割受信）、RFC 9110 `Date:` キャッシュ更新、および HTTP Keep-Alive / パイプライニング / `400` / `404` / `431` / `/json` を全 4 インタプリタモード＋AOT ELF で検証し、[mk/test_runtime.mk](../../../../mk/test_runtime.mk) に `test_http_alloc_and_date_cache` として登録する。
2. `python3 benchmarks/network/run_network_bench.py` を再実行し、HTTP/1.1 Keep-Alive の `p99`・`p50`・スループット改善結果を [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) および [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録する。

### Phase 4: 全品質ゲート実行
1. `make verify_zero_gauche && make lint_sexpr && make test_lint_sexpr && make test_r7rs_traceability && make check_scheme_no_diff`
2. `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
3. `rm -f build/proteus_stdlib_gc.o && make -j4 jit cng vm build/proteus_stdlib_gc.o`
4. `make test_http_alloc_and_date_cache && make test_srfi_106 && make test_srfi_19_27_m1 && make test_srfi_207 && make test_srfi_18 && make test_cng_import_no_fallback && make test_tiered_tier1_srfi_promotion && make test_r7rs_jit_cng && make test_fast && bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `socket-recv` 再利用スクラッチバッファ、`*srfi19-two-digits-*`、RFC 9110 `Date:` 1 秒キャッシュ、ゼロコピーリクエスト解析、および単一バッファ `bytevector-copy!` レスポンス構築が導入され、既存 HTTP/1.1 Keep-Alive・`400`/`404`/`431`/`/json`・RFC 9110 正確性・非エイリアシング契約を完全に維持すること
- [x] `benchmarks/network/run_network_bench.py` の HTTP/1.1 Keep-Alive 計測で、`Proteus tiered`（`p99: 185.3 -> 122.2 us`, `12,791.2 req/s`）・`Proteus cng`（`p99: 134.7 -> 114.1 us`, `13,581.8 req/s`）・`Proteus AOT ELF`（`p99: 126.0 -> 117.4 us`, `13,575.3 req/s`）・`Proteus vm`（`p99: 215.9 -> 155.6 us`, `10,777.3 req/s`）の `p99` テールレイテンシおよびスループットがベースラインから大幅に改善すること
- [x] `minimal_http_server.scm` が `--mode=tiered --stats` において引き続き Tier-1 昇格（`promotions > 0`, `dispatches > 0`）を維持すること
- [x] 新規 `test_http_alloc_and_date_cache`、`test_srfi_106`、`test_srfi_19_27_m1`、`test_srfi_207`、`test_srfi_18`、`test_cng_import_no_fallback`、`test_tiered_tier1_srfi_promotion`、`test_r7rs_jit_cng`（923/923×4）、`./bootstrap.sh`、`make test_fast`、および `bash .githooks/pre-commit` が 100% PASS すること
