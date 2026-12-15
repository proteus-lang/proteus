---
ID: 1126
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-15
---

# [FEAT/ENH] `--mode=trace` / `--mode=eval` における `(import ...)` 起動時間（94 ms）と Peak RSS（20 MiB）削減 (ID: 1126)

## 1. 概要 / Summary
[Issue #1122〜#1125 ネットワークベンチマーク](../../../../benchmarks/network/RESULTS.md) の計測結果において、`Proteus AOT ELF`（起動 `0.4–0.5 ms` / RSS `6.8–7.0 MiB`）および `Proteus vm`（起動 `1.5–3.2 ms` / RSS `6.4–7.8 MiB`）が軽量高速起動を達成している一方、`--mode=trace` と `--mode=eval` は [minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm) の起動に `92–125 ms`・Peak RSS `20–22 MiB` を要している。

実機計測による原因切り分けの結果、以下のボトルネックを特定した：
- `eval empty`: **`3.7 ms`** / `eval (import (scheme base))`: **`4.5 ms`** / `tiered` + SRFI 群: **`4.4 ms`** / `vm` + SRFI 群: **`2.1 ms`**
- `eval (import (scheme base) (srfi 106) (srfi 207) (srfi 19) (srfi 27) (scheme json))`: **`103.3 ms`**
- `trace (import (scheme base) (srfi 106) (srfi 207) (srfi 19) (srfi 27) (scheme json))`: **`189.7 ms`**

主因は [src/driver/jit.scm](../../../../src/driver/jit.scm) の `%eval-forms-ssot` にある：
1. `--mode=trace` および `--mode=eval` は [r7rs-frontend-compile-to-core-anf](../../../../src/frontends/scheme/072_r7rs_frontend_ssot.scm) → `desugar-libraries-and-imports` を無条件に実行する。`aot-stdlib-baked-library-name?` に含まれない `(srfi 106/207/19/27)`, `(scheme json)` やローカル `.sld` を `(import ...)` すると、バイナリ内に組込済みであるにもかかわらずディスクから 5 つの `.sld` ＋ `lib/core/*.scm` 全行を読み込んでマクロ展開・スコープ解決・ANF 変換（さらに `trace` では `jit-instrument-core-anf` 計装）を実行し、`~10 MiB` 消費と `100–190 ms` の無駄なコンパイルを行う。その後 `eval-core-anf` が組込外部シンボルや不純 I/O で即座に失敗（`unbound-variable` / `impure-primitive-in-now-stage`）してコンパイル結果全体を破棄し、最終的に `'%jit-fallback`（`make-interaction-environment` + `eval`）へフォールバックしている。
2. さらに [lib/core/eval.scm](../../../../lib/core/eval.scm) の `make-interaction-environment` が毎回 R5RS / process-context / time / case-lambda / proteus runtime 全ラッパークロージャリストをゼロから再生成している。

本 Issue では、`%ssot-uses-dynamic-macro-or-record?`（および新規ヘルパ `%ssot-r7rs-small-import?`）で非 R7RS-small `(import ...)`／`(define-library ...)` 含有プログラムを Core ANF 空回り前に早期バイパスし、同時に `make-interaction-environment` の基底束縛テンプレートを遅延キャッシュ＋セル複製化することで、コールドスタート時間を `100 ms` 級から `<= 15 ms` 級へ、Peak RSS を `<= 14 MiB` へ削減する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../../../benchmarks/network/RESULTS.md)
  - [Issue #1122 (DSN-38 Examples ベンチマーク比較: クローズ済み)](1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python.md)
  - [Issue #1123 (CNG 組込動的 import フォールバック解消: クローズ済み)](1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import.md)
  - [Issue #1124 (Tiered JIT Tier-1 昇格拡大: クローズ済み)](1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)
  - [Issue #1125 (HTTP 短期アロケーション削減: クローズ済み)](1125-reduce-http-per-request-allocations-and-p99-gc-spikes.md)
  - [Issue #1115 (動的 import 基盤整備: クローズ済み)](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — `%ssot-r7rs-small-import?` 導入 ＆ `%ssot-uses-dynamic-macro-or-record?` による非 R7RS-small `(import ...)` / `(define-library ...)` の無駄な Core ANF 前処理スキップ（純 R7RS-small トレース JIT ループは維持）
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm) — `make-interaction-environment` の基底束縛構築テンプレート（`*r7rs-interaction-base-template*`）遅延キャッシュ化と `%r7rs-copy-binding-alist` による環境セル独立性維持
- [x] [tests/r7rs/test_trace_eval_import_startup.scm](../../../../tests/r7rs/test_trace_eval_import_startup.scm) ＆ [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — 起動レイテンシ（`3.5 / 3.8 ms`）・Trace JIT ループ維持・環境分離回帰テスト追加
- [x] [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) / [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — `--mode=trace` / `--mode=eval` 起動時間（`5.3 / 5.2 ms`）・Peak RSS（`13.6 / 13.7 MiB`）改善結果の反映

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-22 / CWE-400**<br>Import Path Traversal & Cyclic Depth Bypass | `%eval-forms-ssot` が `r7rs-frontend-compile-to-core-anf` をスキップした際、`import` パストラバーサル（`..`, `/`, `\`）や循環ライブラリ依存深度ガード（`> 16`）を迂回するリスク。 | フォールバック先の [lib/core/eval.scm](../../../../lib/core/eval.scm) (`%eval-import-sets!`) 自体が厳格なパストラバーサル検査（CWE-22）とロード深度制限（CWE-400）を実施することを検証し、`make test_dynamic_import` の全セキュリティテストを維持する。 |
| **CWE-200 / CWE-662**<br>Cross-Environment State Leakage | `make-interaction-environment` のテンプレート共有により、ある評価環境内の `(set! ...)` / `(define ...)` が別環境へ漏洩・破壊するリスク。 | キャッシュするのは静的な `(sym . val)` イミュータブルテンプレートのみとし、`make-interaction-environment` 呼び出しごとに全ペアセル `(cons (car p) (cdr p))` をシャローコピーすることで、`set-cdr!` 等による環境ミューテーションが別環境へ絶対に波及しないよう分離する。 |
| **Regression Guard**<br>Unintended Trace JIT Bypass | R7RS-small の純粋数値・リストループまで Core ANF スキップすると、`--mode=trace` の `Dispatched Native JIT Loops` が `0` になる退行リスク。 | `(import (scheme base write read ...))` 等の R7RS-small 組込（および裸プログラム）は `%ssot-r7rs-small-import?` で `#t` を返し、従来どおり `eval-core-anf` ＋ `jit-core-anf-trace-hook` を通してネイティブトレース JIT が起動することをテストで担保する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1126-optimize-trace-eval-startup-latency-and-rss-on-import`

### Phase 1: `%eval-forms-ssot` の非 R7RS-small `import` 早期バイパス (`src/driver/jit.scm`)
1. **`%ssot-r7rs-small-import?` ヘルパの追加**:
   - Bare な `(scheme base/write/read/time/file/process-context/cxr/inexact/complex/char/lazy/case-lambda/eval/repl/r5rs/load)` のみを `#t` とする判定ヘルパを追加する。
2. **`%ssot-uses-dynamic-macro-or-record?` の拡張**:
   - `(define-library ...)`、および R7RS-small 以外の組込・外部 `(import ...)`（`(srfi ...)`、`(scheme json)`、`(scheme bytevector)`、ローカル `.sld` 等）を検出した場合に `#t` を返し、`r7rs-frontend-compile-to-core-anf` → 5 `.sld` ディスク再展開（`100–190 ms` ＋ `~10 MiB`）をスキップして直接 `%eval-forms-ssot` フォールバック（組込済み `lib/core/eval.scm` インタプリタ環境）で即座に `(import ...)` 解決する。
   - **重要**: R7RS-small のみのプログラム（`r7rs_tests.scm` 等）では `#f` を返すため、`jit-core-anf-trace-hook` および `eval-core-anf` による `--mode=trace` ネイティブトレース JIT は 100% 維持される（`check_scheme_no_diff` 0 差分）。

### Phase 2: `make-interaction-environment` 基底束縛テンプレート遅延キャッシュ (`lib/core/eval.scm`)
1. **`*r7rs-interaction-base-template*` 導入**:
   - `(make-vector 1 #f)` の遅延ボックスを用意し、初回 `make-interaction-environment` 時にのみ `append` 5 連呼（`%build-scheme-r5rs-bindings` 等）を構築・キャッシュする。
   - 2 回目以降の `make-interaction-environment` 呼び出し（および各 `(import ...)` リセット）では、事前構築された 1 リストを `(cons (car p) (cdr p))` の 1 パス走査でシャローコピーし、不要なクロージャ再生成と 5 段リストコピーを削減しつつ環境間の束縛変更分離を厳守する。

### Phase 3: 回帰テスト ＆ 起動時間／RSS 実測
1. `tests/r7rs/test_trace_eval_import_startup.scm` を新規作成し、`make-interaction-environment` 間の変数変更非干渉（`(eval '(set! ...) e1)` が `e2` に影響しない）、および `(srfi 106/207/19/27)` + `(scheme json)` import を含む動的実行を全 4 モード＋AOT ELF で検証する。
2. [mk/test_runtime.mk](../../../../mk/test_runtime.mk) に `test_trace_eval_import_startup` を登録し、以下を自動検証する：
   - `--mode=trace --stats` で純粋 R7RS-small ループが `Dispatched Native JIT Loops: [1-9]` を維持すること。
   - `--mode=trace` / `--mode=eval` で `(import (scheme base) (srfi 106) (srfi 207) (srfi 19) (srfi 27) (scheme json)) 42` の起動時間が `< 30 ms` に収まること（事前 `103–190 ms`）。
3. `python3 benchmarks/network/run_network_bench.py` を再実行し、[benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) と [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に起動時間 (`startup`) および Peak RSS (`rss`) 改善結果を記録する。

### Phase 4: 全品質ゲート実行
1. `make verify_zero_gauche && make lint_sexpr && make test_lint_sexpr && make test_r7rs_traceability && make check_scheme_no_diff`
2. `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
3. `rm -f build/proteus_stdlib_gc.o && make -j4 jit cng vm build/proteus_stdlib_gc.o`
4. `make test_trace_eval_import_startup && make test_dynamic_import && make test_srfi_106 && make test_srfi_19_27_m1 && make test_r7rs_jit_cng && make test_fast && bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] [minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm) 等の `(srfi ...)` / `(scheme json)` `(import ...)` を含むスクリプトの `--mode=trace` / `--mode=eval` 起動時間（ベースライン `92–125 ms`）が **`5.3 / 5.2 ms`**（`-e` 計測 `3.5 / 3.8 ms`）へ、Peak RSS（`19.9–21.7 MiB`）が **`13.6 / 13.7 MiB`** へ大幅に削減されること
- [x] 純粋 R7RS-small スクリプトの `--mode=trace --stats` 実行で `Dispatched Native JIT Loops > 0` が維持され、`make-interaction-environment` 間の状態分離と CWE-22/CWE-400 セキュリティガードが 100% 維持されること
- [x] 新規 `test_trace_eval_import_startup`、`test_dynamic_import`、`test_r7rs_jit_cng`（923/923×4）、`./bootstrap.sh`（`stage2 == stage3`）、`check_scheme_no_diff`（0 差分）、`make test_fast`、および `bash .githooks/pre-commit` が 100% PASS すること
