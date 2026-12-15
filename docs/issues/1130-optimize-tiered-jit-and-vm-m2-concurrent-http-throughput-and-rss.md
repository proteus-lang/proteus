---
ID: 1130
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] `Proteus tiered` / `Proteus vm` の M2 並行 HTTP/1.1 スループット ＆ RSS 改善 (ID: 1130)

## 1. 概要 / Summary
[Issue #1127 ネットワークベンチマーク](../../benchmarks/network/RESULTS.md) の `c = 1,000` 並行 HTTP/1.1 Keep-Alive 計測において、`Proteus cng` (`33,240.0 req/s`, `67.3 MiB`) や `Proteus AOT ELF` (`21,702.2 req/s`, `55.8 MiB`) に比べ、`Proteus tiered` (`8,537.9 req/s`, `157.0 MiB`) および `Proteus vm` (`7,617.2 req/s`, `144.6 MiB`) は約 1/3〜1/4 のスループットと 2.5 倍超の Peak RSS に留まっている。

本 Issue では、`examples/http/concurrent_http_server.scm` 上での `--mode=tiered --stats` 昇格状況を精査してホット関数（`handle-http-request`, `parse-header-meta`, `build-health-response` 等）の Tier-1 昇格率を高めるとともに、バイトコード VM の継続キャプチャ時メモリ消費を削減し、`tiered` / `vm` の M2 性能と RSS を大幅に改善する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1124 (Tiered JIT Tier-1 昇格拡大: クローズ済み)](closed/1000-1499/1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)
  - [Issue #1127 (M2 並行 HTTP サーバ & 多重接続ベンチマーク: クローズ済み)](closed/1000-1499/1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../benchmarks/network/RESULTS.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/driver/compile_and_go.scm](../../src/driver/compile_and_go.scm) ＆ [src/driver/jit.scm](../../src/driver/jit.scm) — M2 並行サーバのホット関数 Tier-1 昇格阻害要因の解消
- [ ] [src/vm/bytecode_vm.scm](../../src/vm/bytecode_vm.scm) ＆ [lib/core/green_thread.scm](../../lib/core/green_thread.scm) — VM `%raw-call/cc` 継続フレーム複製量・Peak RSS 削減
- [ ] [benchmarks/network/RESULTS.md](../../benchmarks/network/RESULTS.md) ＆ [benchmarks/BASELINE.md](../../benchmarks/BASELINE.md) — `tiered` / `vm` M2 再計測結果記録

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1130-optimize-tiered-jit-and-vm-m2-concurrent-http-throughput-and-rss`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `concurrent_http_server.scm` のリクエスト解析・応答パスにおける Tier-1 昇格が `--mode=tiered --stats` で確認でき、`c = 64 / 256 / 1,000` スループットが有意に向上すること
- [ ] VM 継続キャプチャ時のコピー／割り当て負荷が低減し、`c = 1,000` における `Proteus tiered` / `Proteus vm` の Peak RSS が削減されること
- [ ] `test_m2_concurrent_http`, `test_tiered_tier1_srfi_promotion`, `test_srfi_18`, `923/923×4`, `./bootstrap.sh`, `make test_fast`, `bash .githooks/pre-commit` が 100% PASS すること
