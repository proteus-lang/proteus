---
ID: 1139
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Synapse 二層分離パス群（split_planes / check_affine / fbip / inject_safepoints）のメインコンパイラ統合 ＆ (proteus net http)・組み込み DSL Data Plane 実証 (ID: 1139)

## 1. 概要 / Summary
現在 [`lib/proteus/synapse/passes/`](../../lib/proteus/synapse/passes/) 配下の二層分離コンパイラパス群（`pass_split_planes.scm`, `pass_check_affine.scm`, `pass_fbip.scm`, `pass_inject_safepoints.scm`, `pass_inline_hotpath.scm`）は [`mk/test_runtime.mk`](../../mk/test_runtime.mk#L227-L250) の単体テスト経路にのみ閉じている。本 Issue ではこれらを `build/compiler.scm` および [`src/driver/driver.scm`](../../src/driver/driver.scm) のメインパイプラインに統合（`(define-data-plane ...)` / `--enable-synapse-planes`）し、コンパイル時アフィン所有権診断を接続した上で、`(proteus net http)` のホットパス Data Plane 化による `c = 1,000+` STW-GC 0 ms 実証および Zero-libc 組み込み DSL 実行実証を行う。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-25 §4 (Synapse 二層分離ランタイムの本流コンパイラ統合)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#4-柱-3-synapse-二層分離ランタイムの本流コンパイラ統合dsn-37--dsn-38-連携)
  - [DSN-37 (Synapse 二面並行処理ランタイム設計書)](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [DSN-38 (TCP / HTTP サーバ ＆ ネットワーク基盤)](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [REQ-01 (REQ-FR-06)](../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [pass_split_planes.scm](../../lib/proteus/synapse/passes/pass_split_planes.scm), [pass_check_affine.scm](../../lib/proteus/synapse/passes/pass_check_affine.scm), [pass_fbip.scm](../../lib/proteus/synapse/passes/pass_fbip.scm), [pass_inject_safepoints.scm](../../lib/proteus/synapse/passes/pass_inject_safepoints.scm)
- [ ] [arena.scm](../../src/runtime/concurrency/arena.scm), [boundary.scm](../../src/runtime/concurrency/boundary.scm)
- [ ] [driver.scm](../../src/driver/driver.scm), [sources.mk](../../mk/sources.mk)
- [ ] [diagnostic.scm](../../src/core/diagnostic.scm)
- [ ] [http_impl.scm](../../lib/proteus/net/http_impl.scm)
- [ ] `tests/concurrency/`, `benchmarks/network/`

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1139-integrate-synapse-dual-plane-passes-and-http-data-plane`

1. （`polish-issue` にて `build/compiler.scm` 統合順・セルフホスト制約検証・`(proteus net http)` アリーナ境界・ベンチマーク目標を確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--enable-synapse-planes` 有効時に `split_planes` / `check_affine` / `fbip` / `inject_safepoints` が本流パイプラインで動作し、既存通常ビルド（`make check_scheme_no_diff`）が不変であること。
- [ ] アフィン所有権違反・不正エスケープがコンパイル時に `(diagnostic ...)` で拒否されること。
- [ ] `(proteus net http)` の Data Plane 経路で `c = 1,000` 並行負荷時の STW-GC 停止時間 0 ms ＆ `errors = 0`、および Zero-libc 組み込み DSL の固定メモリ＋Fuel 停止動作が実証されること。
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `./bootstrap.sh`（`stage2 == stage3`）を PASS すること。
