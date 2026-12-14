---
ID: 1123
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-15
---

# [FEAT/ENH] `proteus-cng` / `--mode=trace` における動的 `(import ...)` 起因の sticky `eval` フォールバック解消 (ID: 1123)

## 1. 概要 / Summary
[Issue #1122 ネットワークベンチマーク](../../../../benchmarks/network/RESULTS.md) の実測において、`Proteus AOT ELF`（`12,726.2 req/s`）および `Proteus vm`（`10,108.0 req/s`）と比較して、`Proteus cng`（`2,910.6 req/s`）および `Proteus trace`（`2,993.1 req/s`）が HTTP/1.1 Keep-Alive で `Proteus eval`（`3,079.4 req/s`）と同水準に留まっている。

主因は [minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm) の動的 `(import (srfi 106) (srfi 207) (srfi 19) (srfi 27) (scheme json))` により `*cng-ssot-session-sticky*` や SSOT フォールバックが発動し、後続のサーバ定義・イベントループ全体が tree-walk `eval` に張り付く点にある。CNG / Trace で `(import ...)` 済みライブラリ束縛をホストエクスポート経由でネイティブ解決できるようにし、`eval` フォールバックへの sticky 固定を解消する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../../../benchmarks/network/RESULTS.md)
  - [Issue #1122 (DSN-38 Examples ベンチマーク比較: クローズ済み)](1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python.md)
  - [Issue #1115 (動的 import 基盤整備: クローズ済み)](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)
  - [Issue #1121 (eval フォールバック解消: クローズ済み)](1121-eliminate-interpreter-eval-fallbacks-and-optimize-ascii-strings.md)
  - [DSN-38 TCP / HTTP サーバ ＆ ネットワーク基盤設計書](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `%cng-r7rs-small-builtin-import?` の組込 SRFI / R7RS-large 拡張により、組込 `(import ...)` 時の `*cng-ssot-session-sticky*` 発動を抑制
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — `keep-list`（`proteus_host_export_table` 公開対象）への SRFI 18/19/27/106/170/207・`(scheme bytevector)`・`(scheme json)` 公開手続き登録、および遅延フォールバック環境向けのセッション単位 import 同期（`synced-imports-box`）
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk) ＆ [tests/jit/test_cng_import_no_fallback.scm](../../../../tests/jit/test_cng_import_no_fallback.scm) — 組込 `(import ...)` 非 sticky 検証（`code-bytes > 0`＋全 4 モード＋AOT ELF）回帰テスト
- [x] [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) / [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — 改善後再計測結果の反映（`Proteus cng` HTTP/1.1 Keep-Alive `2,910.6 -> 11,862.2 req/s`, **4.08x**）
- *設計境界注記 (`--mode=trace`)*: `eval-core-anf`（`--mode=trace`）は純粋計算の Now ステージ評価器であり、`display` / `socket-accept` 等の不純 I/O・ホストクロージャ呼出は仕様上 SSOT フォールバックへ委譲されるため、`src/core/eval_in_language.scm` および [src/frontends/scheme/010_library.scm](../../../../src/frontends/scheme/010_library.scm) は無変更とし `check_scheme_no_diff = 0` を維持。

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

動的 `(import ...)` のネイティブ実行解禁にあたり、以下のセキュリティ境界を厳守する：

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-829 / CWE-22**<br>Untrusted External `.sld` Bypass | 悪意ある任意のファイルシステム `.sld` ロードが組込ホワイトリストに混入し、検証をバイパスするリスク | `%cng-r7rs-small-builtin-import?`（または組込判定関数）でバイパスを許可するのは、バイナリ内に事前リンク済みの標準 SRFI / R7RS-large ホワイトリストのみに限定し、未知のローカル `.sld` / 相対パス import は引き続き [lib/core/eval.scm](../../../../lib/core/eval.scm) のパス検証付きローダを経由させる。 |
| **CWE-703**<br>Semantic Divergence Across Engines | CNG / Trace のネイティブ実行と VM / AOT 間で import 済み束縛・マクロ・再エクスポートの挙動が食い違う | 全 4 エンジン differential suite（`make test_r7rs_jit_cng` 923 テスト）および `test_dynamic_import`, `test_srfi_106`, `test_srfi_19_27_m1`, `test_srfi_18` すべてで 100% 出力一致を検証する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import`

### Phase 1: `proteus-cng` 組込 `(import ...)` の sticky `eval` 解除 (`src/driver/compile_and_go.scm`, `src/driver/jit.scm`)
1. **[src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)（886–909 行付近）の拡張**:
   - `%cng-r7rs-small-builtin-import?`（または新規ヘルパ `%cng-builtin-library-import?`）に、すでにネイティブリンク済みの組込ライブラリ群（`(srfi 18)`, `(srfi 19)`, `(srfi 27)`, `(srfi 106)`, `(srfi 170)`, `(srfi 207)`, `(scheme bytevector)`, `(scheme json)`, `(scheme case-lambda)` 等）および `only`/`except`/`prefix`/`rename` 修飾子を含める。
   - インポート束縛を `r7rs-env` / `fenv`（および `%eval-import-sets!` のキャッシュ）へ登録する際、組込ライブラリのみの `(import ...)` では `*cng-ssot-session-sticky*` を `#t` にせず、`ssot-fallback` ではなくネイティブ CNG コンパイル経路へ留まらせる。
2. **[src/driver/jit.scm](../../../../src/driver/jit.scm) `keep-list`（922–968 行付近）および `*cng-r7rs-core-prelude*` の補完**:
   - [minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm) および各種 SRFI Example が使用する全公開シンボル（`make-server-socket`, `socket-local-port`, `socket-accept`, `socket-recv`, `socket-send`, `socket-close`, `bytestring`, `bytestring-contains`, `bytestring-split`, `current-date`, `date->string`, `default-random-source`, `random-source-randomize!`, `random-integer`, `json->string`, `make-thread`, `thread-start!`, `thread-join!`, `green-wait-fd-readable!` 等）が `proteus_host_export_table` から落ちないよう `keep-list` へ確実に含める。
   - 多アリティ手続き（`make-server-socket`, `bytestring-split`, `current-date` 等の `case-lambda`）が CNG 経由で正しく呼び出せることを確認する。

### Phase 2: `--mode=trace` (`%eval-forms-ssot`) の組込 `(import ...)` 対応 (`src/driver/jit.scm`)
1. **`%eval-forms-ssot`（1075 行付近）での `(import ...)` 前処理**:
   - スクリプト先頭の組込 `(import ...)` 形式をフロントエンド環境 `fenv`／動的環境へ適切に注入し、`eval-core-anf` がトレース実行中に `eval` フォールバックへ落ちずネイティブトレース JIT (`jit-core-anf-trace-hook`) で実行できるようにする。

### Phase 3: 回帰テスト・実測ベンチマーク再検証
1. `tests/jit/test_cng_import_no_fallback.scm` を新規作成し、組込 SRFI `(import (srfi 106) (srfi 207) (srfi 19) (srfi 27) (scheme json))` を伴うコードが `proteus-cng` で `ssot-fallback = 0`（ネイティブコード生成あり）で実行されることを検証し、[mk/test_runtime.mk](../../../../mk/test_runtime.mk) に `test_cng_import_no_fallback` を登録する。
2. `python3 benchmarks/network/run_network_bench.py` を再実行し、HTTP/1.1 Keep-Alive の `Proteus cng` / `Proteus trace` スループット改善結果を [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) と [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) に記録する。

### Phase 4: 全品質ゲート実行
1. `make verify_zero_gauche && make lint_sexpr && make test_lint_sexpr && make test_r7rs_traceability && make check_scheme_no_diff`
2. `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
3. `make -j4 jit cng vm build/proteus_stdlib_gc.o && make test_r7rs_jit_cng`（全 4 エンジン 923/923 PASS）
4. `make test_cng_import_no_fallback && make test_srfi_106 && make test_srfi_19_27_m1 && make test_srfi_18 && make test_fast && bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 組込 SRFI / R7RS-large の動的 `(import ...)` で `*cng-ssot-session-sticky*` が発動せず、`minimal_http_server.scm` 等が `proteus-cng` でネイティブ実行されること（`code-bytes=24476`, `11,862.2 req/s`）
- [x] `--mode=trace` の Core ANF（Now ステージ評価器）は設計上 `display`/`socket-accept` 等の不純 I/O・ホスト手続き呼出で SSOT フォールバックする境界を確認・維持し（`src/core/eval_in_language.scm` / `010_library.scm` 無変更で `check_scheme_no_diff = 0`）、純粋計算パス及び全モード実行互換性（`test_cng_import_no_fallback`）を保証すること
- [x] `benchmarks/network/run_network_bench.py` の HTTP/1.1 Keep-Alive で `Proteus cng` がベースライン（`2,910.6 req/s`）から大幅に高速化すること（**`11,862.2 req/s`**, `p50=78.9 us`, **4.08x** — Python/Go/Erlang 越え・AOT 同等）
- [x] 新規 `test_cng_import_no_fallback`、`test_srfi_106`、`test_srfi_19_27_m1`、`test_srfi_18`、`test_dynamic_import`、923/923×4（`test_r7rs_jit_cng`）、`./bootstrap.sh`、`make test_fast`、および `bash .githooks/pre-commit` が 100% PASS すること
