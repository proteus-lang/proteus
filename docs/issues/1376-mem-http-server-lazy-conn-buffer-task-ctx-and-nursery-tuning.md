---
ID: 1376
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 並行サーバ（M2 w=4, c=1000）低フットプリント化（接続バッファ 1KiB 遅延拡張・task-context / atomic-box 遅延確保・Nursery 調整・CoW 汚染防止） (ID: 1376)

## 1. 概要 / Summary
並行 HTTP サーバベンチマーク（M2 `w=4, c=1000`）における Peak RSS が現在 **96〜128 MiB** に達しており、Rust / Go 水準（十数〜数十 MiB 台）との差が大きい。

実コード監査（[http_impl.scm](../../lib/proteus/net/http_impl.scm), [scheduler.scm](../../src/runtime/concurrency/scheduler.scm), [context.scm](../../src/runtime/concurrency/context.scm), [gc.scm](../../lib/core/gc.scm)）により、M:N スレッド化（[Issue #1377](./1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)）の前段で即効性の高いメモリ浪費要因が特定されている。
1. **接続ごとの固定大バッファ**: 1,000 同時接続のそれぞれが初期から 4〜8 KiB（`*http-max-header-bytes* = 8192`, `*http-read-chunk-size* = 4096`）を確保するため、アイドル Keep-Alive 接続だけで数〜十数 MiB を消費する。
2. **タスク制御ブロックの先行割付**: `task-context` や `atomic-box` が軽量タスク生成時にフル確保されており、実際にサスペンド・チャネル操作しない短命リクエストでもメモリを消費する。
3. **ワーカー Nursery サイズと prefork CoW ページ汚染**: 各ワーカーの初期セミスペース／Nursery が過大であり、fork 後に共有データ構造（シンボル表・グローバルボックス等）への不要な書込みが Copy-on-Write ページを分離・4 重化している。

本 Issue ではこれら 3 点を改善し、M2 `w=4, c=1000` の Peak RSS を大幅に圧縮する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 Proteus HTTP サーバ ＆ ネットワークランタイムアーキテクチャ](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [http_impl.scm](../../lib/proteus/net/http_impl.scm)
  - [scheduler.scm](../../src/runtime/concurrency/scheduler.scm)
  - [context.scm](../../src/runtime/concurrency/context.scm)
  - [gc.scm](../../lib/core/gc.scm)
- 連携 Issue:
  - [Issue #1374 (AVX2 バイト走査 ＆ http-static-responder キャッシュ)](./1374-perf-avx2-byte-scan-and-http-static-responder-cache.md)
  - [Issue #1377 (Synapse M:N マルチ OS スレッド ＆ マルチスレッド STW GC)](./1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [http_impl.scm](../../lib/proteus/net/http_impl.scm)
- [ ] [context.scm](../../src/runtime/concurrency/context.scm)
- [ ] [scheduler.scm](../../src/runtime/concurrency/scheduler.scm)
- [ ] [gc.scm](../../lib/core/gc.scm)
- [ ] `tests/concurrency/test_http_low_rss_footprint.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1376-http-server-low-rss-footprint`

> （`polish-issue` フェーズで詳細化予定）

1. [http_impl.scm](../../lib/proteus/net/http_impl.scm) の接続読取バッファを初期 1 KiB（必要時のみ 2 KiB → 4 KiB → 上限 8 KiB へ段階拡張、Keep-Alive アイドル遷移時は小型プールへ返却）へ変更し、431 Header Too Large 防御（CWE-400）を維持する。
2. [context.scm](../../src/runtime/concurrency/context.scm) / [scheduler.scm](../../src/runtime/concurrency/scheduler.scm) で `task-context` 内の補助スロット（ハンドラチェイン・拡張メールボックス・`atomic-box`）を初回利用時までの遅延確保（Lazy Allocation）へ変更する。
3. [gc.scm](../../lib/core/gc.scm) のワーカー Nursery 初期サイズ・回収トリガ（環境変数／プロファイル調整可能）を見直し、prefork 前の静的領域凍結・GC コンパクションで CoW ページ汚染を抑制する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 1,000 同時 Keep-Alive 接続時の `w=4, c=1000` Peak RSS が現行 96〜128 MiB から大幅に削減されること（測定値をベンチマークレポートへ記録）
- [ ] 1 KiB 超ヘッダ・チャンク転送・431 / 413 境界超過リクエストを含む全 HTTP 機能テストが 100% PASS すること
- [ ] `PROTEUS_GC_STRESS=1` 下での同時接続・タスク生成ストレスにメモリ破壊・リークが 0 件であること
- [ ] `make test_http`、`make test_concurrency`、`./bootstrap.sh` がすべて PASS すること
