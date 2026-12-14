---
ID: 1124
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] `--mode=tiered` における Bytevector / 文字列 / SRFI ホスト呼び出し関数の Tier-1 JIT 昇格拡大 (ID: 1124)

## 1. 概要 / Summary
[Issue #1122 ネットワークベンチマーク](../../benchmarks/network/RESULTS.md) の HTTP/1.1 Keep-Alive 計測において、`Proteus tiered`（`9,939.0 req/s`, `p50 = 90.4 us`）は `Proteus vm`（`10,108.0 req/s`, `p50 = 90.0 us`）とほぼ同等であり、`Proteus AOT ELF`（`12,726.2 req/s`, `p50 = 76.0 us`）まで到達していない。

[minimal_http_server.scm](../../examples/http/minimal_http_server.scm) のホットパス（`read-http-head`, `handle-http-request`, `build-http-response`）がバイトベクタ・文字列操作および SRFI ホスト手続き呼び出しを含むため Tier-1 昇格対象から外れる（または昇格ブリッジコストがかかる）問題を解消し、Tier-1 JIT 昇格カバレッジを拡大する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../benchmarks/network/RESULTS.md)
  - [Issue #1122 (DSN-38 Examples ベンチマーク比較: クローズ済み)](closed/1000-1499/1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python.md)
  - [DSN-33-43 3方式統合 Scheme インタプリタ設計書](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [DSN-38 TCP / HTTP サーバ ＆ ネットワーク基盤設計書](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/vm/bytecode_vm.scm](../../src/vm/bytecode_vm.scm) — Tier-1 昇格判定・ホットスラブ引数／ホスト手続きディスパッチ最適化
- [ ] [src/driver/jit.scm](../../src/driver/jit.scm) — `%cng-promote-vm-proto!` の対応プリミティブ／SRFI ホスト関数ブリッジ拡充
- [ ] [src/driver/compile_and_go.scm](../../src/driver/compile_and_go.scm) — Tier-1 スラブ生成のバイトベクタ・文字列高速パス対応
- [ ] `tests/jit/` — Tier-1 昇格確認・回帰テスト追加予定

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] バイトベクタ・文字列・SRFI ホスト手続きを含むホット関数が `--mode=tiered` で Tier-1 JIT 昇格・ネイティブ実行されること
- [ ] HTTP/1.1 Keep-Alive ベンチマークにおける `Proteus tiered` のスループット／`p50` レイテンシが `Proteus vm` を上回り、AOT ELF 水準へ接近すること
- [ ] 923 R7RS テスト（全 4 エンジン）および全品質ゲートを通過すること
