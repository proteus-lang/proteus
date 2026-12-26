---
ID: 1124
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-15
---

# [FEAT/ENH] `--mode=tiered` における Bytevector / 文字列 / SRFI ホスト呼び出し関数の Tier-1 JIT 昇格拡大 (ID: 1124)

## 1. 概要 / Summary
[Issue #1122 / #1123 ネットワークベンチマーク](../../../../benchmarks/network/RESULTS.md) の HTTP/1.1 Keep-Alive 計測において、`Proteus tiered`（`9,413.0–9,939.0 req/s`, `p50 = 90.4–95.7 us`）は `Proteus vm`（`10,034.2–10,108.0 req/s`, `p50 = 90.0–90.1 us`）と同等以下であり、`Proteus cng`（`11,862.2 req/s`, `p50 = 78.9 us`）および `Proteus AOT ELF`（`11,781.4–12,726.2 req/s`）に大きく遅れている。

実機計測の結果、`./bin/proteus --mode=tiered --stats examples/http/minimal_http_server.scm` では **`promotions=0 dispatches=0 code-bytes=0`** となり、Tier-1 昇格が 1 件も発生していないことが判明した。主因は以下の 2 点にある：
1. [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) の `*vm-tier1-alloc-prims*` が `cons` / `list` / `symbol->string` の 3 手続きのみで、HTTP ホットパスが使う bytevector / string / list / vector 操作（`make-bytevector`, `bytevector-copy`, `bytevector-append`, `string-append`, `utf8->string`, `string->utf8`, `substring`, `number->string`, `string->number` 等）を含まないため callee 扱いになる。
2. [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) の `%cng-collect-tier1-closure` が、callee として呼び出されるホスト標準／SRFI 公開手続き（`bytestring`, `bytestring-contains`, `bytestring-split`, `socket-recv`, `socket-send`, `current-date`, `date->string`, `random-integer`, `json->string` 等）に対し `(vm-closure? val)` を要求して即 `#f` 返却し、関数全体の Tier-1 昇格を拒否している。

本 Issue では、安全なホスト外部手続き（`host-extern-symbol?` に該当し、かつ継続捕捉・高階コールバック・グリーンスレッド切替を伴わない手続き）を含むホット関数を Tier-1 ネイティブスラブへ昇格可能にし、`minimal_http_server.scm` 等の HTTP / ネットワークワークロードで Tier-1 昇格と高速化を実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../../../benchmarks/network/RESULTS.md)
  - [Issue #1122 (DSN-38 Examples ベンチマーク比較: クローズ済み)](1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python.md)
  - [Issue #1123 (CNG 組込動的 import フォールバック解消: クローズ済み)](1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import.md)
  - [Issue #1083 (Tier-1 → VM トランポリン / 昇格制限緩和)](../../1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md)
  - [DSN-33-43 3方式統合 Scheme インタプリタ設計書](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-38 TCP / HTTP サーバ ＆ ネットワーク基盤設計書](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) — `*vm-tier1-alloc-prims*` の拡充（bytevector / 文字列 / リスト / ベクタ構成手続き）、および Tier-1 callee 収集制限の整理
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `%cng-tier1-safe-host-extern?` の新設、`%cng-collect-tier1-closure` におけるホスト外部手続き呼び出し・`max-nodes` 予算拡張（`360/480`）・`vm-tier1-register-transitive-proto!` による再定義無効化対応
- [x] [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — `%vm-tier1-call-alloc-vec` の `host-gc` 高速パスと引数マーシャリング（`<= 8` 引数）整合確認
- [x] [tests/jit/test_tiered_tier1_srfi_promotion.scm](../../../../tests/jit/test_tiered_tier1_srfi_promotion.scm) ＆ [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `test_tiered_tier1_srfi_promotion` による `promotions=3` / `dispatches=227` / `code-bytes=11680` 回帰・再定義無効化・高階コールバック除外テスト追加
- [x] [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) / [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — `Proteus tiered` 改善後再計測結果の記録（HTTP/1.1 Keep-Alive `10,780.8 req/s`, `p50=81.0 us`）

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

Tier-1 ネイティブスラブからホスト手続き（`proteus_host_export_table` 経由）を直接呼び出すにあたり、以下のセキュリティ・安全性境界を厳守する：

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-703 / CWE-787**<br>Cross-Boundary Continuation & Closure ABI Safety | `%jit-call-raw1` でホスト側へ渡された後、ホスト側で `call/cc`・例外送出・グリーンスレッド切替を行う、または VM クロージャ (`vm-closure`) を直接呼び出す高階ホスト関数（`map` 等）へ渡すと、C/ネイティブスタック整合性破壊や異常終了が起きる。 | `%cng-tier1-safe-host-extern?` において、継続捕捉・例外・動的スコープ評価・高階コールバック・グリーンスレッド系手続き（`call/cc`, `call-with-current-continuation`, `dynamic-wind`, `raise`, `raise-continuable`, `with-exception-handler`, `eval`, `apply`, `load`, `map`, `for-each`, `string-map`, `string-for-each`, `vector-map`, `vector-for-each`, `call-with-*`, `with-*-file`, `with-fuel-limit`, `make-thread`, `thread-*`, `green-wait-fd-*`, `mutex-*`）を明示ブロックリストで除外し、かつ引数・自由変数が `vm-closure` を含まない単純手続き呼出に限定する。 |
| **CWE-400**<br>Unbounded JIT Slab Compilation | 大きなユーザ関数や推移的 callee 展開により、コンパイル時間やスラブコードサイズが爆発するリスク。 | `%cng-collect-tier1-closure` の AST ノード上限（`max-nodes`）、関数数上限（`max-fns`）、グローバル変数上限（`12`）および `cng-max-code-bytes` / `cng-max-native-cache-entries` 上限を維持する。 |
| **CWE-703**<br>Stale Slab After Global Redefinition | ホスト手続きまたは推移的 callee が実行時にユーザ側で再定義された場合、古い昇格スラブが旧定義を参照し続けるセマンティック乖離リスク。 | ホスト外部参照または推移的 callee を含む昇格プロトタイプも `vm-tier1-register-transitive-proto!` に登録し、グローバル再定義時にスラブを確実に無効化する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi`

### Phase 1: `*vm-tier1-alloc-prims*` 拡充 (`src/vm/bytecode_compiler.scm`)
1. `*vm-tier1-alloc-prims*`（597 行付近）に、CNG ネイティブスラブ／`proteus_host_export_table` 経由で直接コンパイル可能な主要アロケーション系 R7RS プリミティブを追加する：
   - Bytevector 系: `make-bytevector`, `bytevector`, `bytevector-copy`, `bytevector-copy!`, `bytevector-append`, `utf8->string`, `string->utf8`
   - 文字列・変換系: `make-string`, `string`, `string-append`, `substring`, `string-copy`, `number->string`, `string->number`, `list->string`, `string->list`
   - リスト・ベクタ系: `append`, `reverse`, `make-vector`, `vector`, `vector-copy`, `list->vector`, `vector->list`
2. これにより、これらを含む関数で不要な `%vm-env-find-cell` callee 解決を防ぎ、同時に `allocs? = #t` として適切な GC 境界付き Tier-1 スラブ（`tier1-host-gc?`）を生成させる。

### Phase 2: ホスト外部手続きの Tier-1 昇格解禁 (`src/driver/compile_and_go.scm`, `src/vm/bytecode_vm.scm`)
1. **`%cng-tier1-safe-host-extern?` の実装**:
   - `host-extern-symbol?`（`proteus_host_export_table` に解決可能なホスト手続き／変数）であり、`glob-env` 上でユーザ再定義された別閉包ではなくホスト手順と同値、かつ Section 4 の危険・高階・継続・スレッド手続きブロックリストに該当しないシンボルを昇格許可とする。
2. **`%cng-collect-tier1-closure` ＆ `%cng-promote-vm-proto!` の拡張**:
   - `callees` 走査時、ユーザ定義 `vm-closure` だけでなく `%cng-tier1-safe-host-extern?` を満たすホスト外部シンボルも透過（展開不要なネイティブ直接呼び出し対象、`any-allocs?` を `#t` として扱う）できるよう緩和する。
   - HTTP ハンドラ関数（`parse-http-request-head`, `build-http-response`, `handle-http-request`, `read-http-head`, `serve-http-connection`）が収まるよう `max-nodes` 上限を適切に見直し、ホスト外部参照を持つ proto も `vm-tier1-register-transitive-proto!` へ登録してグローバル再定義時無効化を担保する。
   - `src/vm/bytecode_vm.scm` の `%vm-tier1-call-alloc-vec`（`host-gc` パス）でホスト呼び出し後の `%get-heap-ptr` 書き戻し・引数渡し（0–8 引数）に不整合がないか検証する。

### Phase 3: 回帰テスト・実機 HTTP ベンチマーク検証
1. `tests/jit/test_tiered_tier1_srfi_promotion.scm` を新規作成し、bytevector・文字列・`(srfi 207)` / `(srfi 19)` / `(srfi 27)` / `(scheme json)` を含むホットループが `--mode=tiered` で `promotions > 0`, `dispatches > 0`, `code-bytes > 0` でネイティブ実行されることを検証し、[mk/test_runtime.mk](../../../../mk/test_runtime.mk) に `test_tiered_tier1_srfi_promotion` を登録する。
2. `./bin/proteus --mode=tiered --stats examples/http/minimal_http_server.scm` 単体で `promotions > 0` / `dispatches > 0` を確認した上で、`python3 benchmarks/network/run_network_bench.py` を再実行し、[benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) と [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) を更新する。

### Phase 4: 全品質ゲート実行
1. `make verify_zero_gauche && make lint_sexpr && make test_lint_sexpr && make test_r7rs_traceability && make check_scheme_no_diff`
2. `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
3. `make -j4 jit cng vm build/proteus_stdlib_gc.o`
4. `make test_tiered_tier1_srfi_promotion && make test_cng_import_no_fallback && make test_srfi_106 && make test_srfi_19_27_m1 && make test_srfi_18 && make test_r7rs_jit_cng && make test_fast && bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `minimal_http_server.scm`（`promotions=3 dispatches=148 code-bytes=12513`）および `test_tiered_tier1_srfi_promotion`（`promotions=3 dispatches=227 code-bytes=11680`）の `--mode=tiered --stats` 実行で、`promotions > 0`、`dispatches > 0`、`code-bytes > 0` を達成すること
- [x] 高階コールバック・継続捕捉・グリーンスレッド切替・危険手続きが `%cng-tier1-safe-host-extern?` で安全に除外され、グローバル再定義時にスラブ無効化されること（`redef invalidation=(16 115)`, `higher-order guard=1176` PASS）
- [x] HTTP/1.1 Keep-Alive ベンチマークにおける `Proteus tiered` のスループット／`p50` レイテンシが `Proteus vm`（`8,968.7 req/s`, `p50 = 100.8 us`）を上回り、`10,780.8 req/s` (`p50 = 81.0 us`, `+20.2%`) を達成すること
- [x] `test_tiered_tier1_srfi_promotion`、`test_r7rs_jit_cng`（923/923×4 エンジン）、`./bootstrap.sh`（`stage2 == stage3`）、`check_scheme_no_diff`（0 差分）、`make test_fast`、および `bash .githooks/pre-commit` が 100% PASS すること
