---
ID: 1126
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] `--mode=trace` / `--mode=eval` における `(import ...)` 起動時間（94 ms）と Peak RSS（20 MiB）削減 (ID: 1126)

## 1. 概要 / Summary
[Issue #1122 ネットワークベンチマーク](../../benchmarks/network/RESULTS.md) の計測結果において、`Proteus AOT ELF`（起動 `0.4 ms` / RSS `6.9 MiB`）および `Proteus vm`（起動 `2.0 ms` / RSS `7.7 MiB`）が軽量高速起動を達成している一方、`--mode=trace` と `--mode=eval` は [minimal_http_server.scm](../../examples/http/minimal_http_server.scm) の起動に約 `94 ms`・Peak RSS 約 `20 MiB` を要している。

`(import (scheme base) (srfi 106) (srfi 207) (srfi 19) (srfi 27) (scheme json))` 時のライブラリ環境構築・動的ロード・Core ANF 変換の重複処理を遅延化・キャッシュ化し、コールドスタート時間とメモリフットプリントを削減する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../benchmarks/network/RESULTS.md)
  - [Issue #1122 (DSN-38 Examples ベンチマーク比較: クローズ済み)](closed/1000-1499/1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python.md)
  - [Issue #1115 (動的 import 基盤整備: クローズ済み)](closed/1000-1499/1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/eval.scm](../../lib/core/eval.scm) — `make-interaction-environment` / `%eval-import-sets!` の共有テンプレート・遅延バインディング構築
- [ ] [src/driver/interpreter_large_libs.scm](../../src/driver/interpreter_large_libs.scm) — 静的ライブラリエクスポート表のインデックス／遅延解決最適化
- [ ] [src/driver/jit.scm](../../src/driver/jit.scm) — `--mode=trace` / `--mode=eval` 初期環境生成・キャッシュ整備
- [ ] `tests/r7rs/` — 起動性能・メモリ計測・動的 import 隔離回帰テスト追加予定

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1126-optimize-trace-eval-startup-latency-and-rss-on-import`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(import ...)` を含むスクリプト実行時の `--mode=trace` / `--mode=eval` 起動時間（`ms`）と Peak RSS（`MiB`）が有意に削減されること
- [ ] 環境間の独立性（`interaction-environment` / テスト間非干渉）を維持し、`make test_dynamic_import`, `make test_r7rs_jit_cng`, `make test_fast` および全品質ゲートを通過すること
