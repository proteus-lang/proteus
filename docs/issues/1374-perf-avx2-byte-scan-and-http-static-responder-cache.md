---
ID: 1374
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] ネットワーク・バイト走査ホットパス高速化（AVX2 バイト/CRLF 走査 ＆ http-static-responder 事前連結キャッシュ） (ID: 1374)

## 1. 概要 / Summary
HTTP サーバ（[http_impl.scm](../../lib/proteus/net/http_impl.scm)）およびテキスト／パーサ系ワークロードでは、1 バイトずつの線形走査（`\r\n\r\n` ヘッダ終端検出・`memchr`・トークン区切り走査）と、リクエスト毎の静的レスポンス断片結合が CPU ボトルネックになっている。

本 Issue では以下の 2 つのホットパス最適化を導入し、HTTP サーバのスループットと P99 レイテンシを大幅に引き上げる（カーネル側 `io_uring` 本番投入は [Issue #1377](./closed/1000-1499/1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md) と連携）。
1. **SIMD（SSE2 / AVX2 実行時ディスパッチ）バイト走査プリミティブ**: 16〜32 バイト並列の `bytevector-index-u8` / `bytevector-find-crlf2` プリミティブを導入（CPU 非対応時は安全に SSE2 / スカラーへフォールバック）。
2. **`http-static-responder` 事前連結キャッシュ**: 固定ルート／静的ボディに対してステータス行・ヘッダ・1 秒更新 `Date` スロット・ボディを単一連続 `bytevector` へ事前連結キャッシュし、リクエスト当たりのヒープ割付および `writev` / コピー回数を最小化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 Proteus HTTP サーバ ＆ ネットワークランタイムアーキテクチャ](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [http_impl.scm](../../lib/proteus/net/http_impl.scm)
- 連携 Issue:
  - [Issue #1300 (最適化基盤 Phase O4: SLP 自動ベクトル化)](./closed/1000-1499/1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1376 (並行サーバ低フットプリント化)](./closed/1000-1499/1376-mem-http-server-lazy-conn-buffer-task-ctx-and-nursery-tuning.md)
  - [Issue #1377 (Synapse M:N マルチ OS スレッド ＆ 実カーネル io_uring 統合)](./closed/1000-1499/1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [http_impl.scm](../../lib/proteus/net/http_impl.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] `tests/runtime/test_simd_byte_scan_and_http_static_cache.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1374-avx2-byte-scan-and-http-static-responder`

> （`polish-issue` フェーズで詳細化予定）

1. 境界安全な SSE2 / AVX2（CPUID 判定付き）のバイト走査・`\r\n\r\n` 検出高速経路を追加し、アライメント境界・末尾 1〜31 バイト端数・0 長入力で 1 バイトの OOB 読取も起きないことを保証する（CWE-125 厳守）。
2. [http_impl.scm](../../lib/proteus/net/http_impl.scm) に `(make-http-static-responder status content-type body)` を追加し、事前連結済み連続バッファ内の固定オフセットにのみ 1 秒周期で `Date` 29 バイトをインプレース更新して、1 回の `socket-send` で応答完結させる。
3. スカラー参照実装との全境界長（0〜4096 バイト）一致テスト、および HTTP ベンチマークでの req/sec・アロケーション削減率計測を追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] SIMD バイト走査が長さ 0〜4096 の全境界パターン（マッチ位置 0〜末尾・非マッチ・改行分断）でスカラー実装と 100% 一致し、OOB 読取が 0 件であること
- [ ] `http-static-responder` がリクエスト当たりゼロヒープ割付で HTTP/1.1 Keep-Alive / Close 応答を返却し、1 秒ごとの `Date` ヘッダ更新が RFC 9110 準拠であること
- [ ] HTTP ベンチマークでスループット向上・GC 回数削減が確認できること
- [ ] `make test_http`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
