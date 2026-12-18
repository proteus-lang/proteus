---
ID: 1111
種別: Feature
優先度: Low
ステータス: Closed
---

# [FEAT/ENH] Phase 3: ベンチマーク・プロファイラ・差分テストドライバ群およびインライン Python 呼び出しの Proteus Scheme 移行 ＆ Python スクリプト廃止 (ID: 1111)

## 1. 概要 / Summary

[Issue #1108](1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) で整備した `(proteus process)`（`process-run`, `file-size`, `file-regular?`, `create-directory-parents`, `make-temp-directory`, `delete-directory-recursive`, `%posix-monotonic-ns`）、`(scheme json)`（`lib/core/json.scm`）、`(srfi 19)`（`current-date` / `date->string`）、および [Issue #1107](1107-migrate-statistical-regression-scripts-to-scheme.md) の統計回帰コア（[`benchmarks/stats_regression.scm`](../../../../benchmarks/stats_regression.scm) / [`benchmarks/verify_regression.scm`](../../../../benchmarks/verify_regression.scm)）を基盤として、**ベンチマーク・プロファイラ・差分テストの Python ドライバ 6 本を Proteus Scheme へ完全移行し `git rm` で廃止・削除する**とともに、`tests/c99/` および `benchmarks/` シェルスクリプト内のインライン `python3` 呼び出しを Proteus Scheme / POSIX 標準コマンドへ置換する。

### 移行対象と既存 Python 版の潜在バグ是正
1. **共通ベンチマーク基盤 (`benchmarks/bench_common.scm`) 新設**:
   - 6 ドライバ間で重複していたプロセス実行・Mytkowicz 4 KiB 環境変数パディング（`BENCHMARK_ENV_PAD`）・高精度ナノ秒計測・統計量算出（mean / median / min / max / stdev）・`perf stat -x,` 解析・`[PROTEUS GC STATS]` 解析・ELF `size` 解析・システム情報取得（`/proc/cpuinfo`, `/proc/meminfo`, `uname`, `gcc -dumpversion`）・CWE-22/73 出力パス検証・JSON/Markdown 整形を共通ライブラリへ集約する。
2. **対象 6 Python ドライバの完全移行 ＆ `git rm` 廃止**:
   - `benchmarks/benchmark_stage2_vs_proteus.py`（200 行）→ [`benchmarks/benchmark_stage2_vs_proteus.scm`](../../../../benchmarks/benchmark_stage2_vs_proteus.scm)（既存 Phase 2 残留パス `proteus/build/...` および `exe_path.with_suffix(".o")` の `str` バグを同時に修正）
   - `benchmarks/run_bench_multi_scheme.py`（275 行）→ [`benchmarks/run_bench_multi_scheme.scm`](../../../../benchmarks/run_bench_multi_scheme.scm)（既存 Phase 2 残留パス ＆ `ilisp` 依存を排除）
   - `benchmarks/benchmark_proteus.py`（864 行）→ [`benchmarks/benchmark_proteus.scm`](../../../../benchmarks/benchmark_proteus.scm)（Trio 計測＋Mytkowicz パディング＋`perf stat`＋`verify_regression.scm --trio-check` 連携を Python サブプロセスなしで直接統合）
   - `benchmarks/benchmark_c_vs_x86.py`（1,008 行）→ [`benchmarks/benchmark_c_vs_x86.scm`](../../../../benchmarks/benchmark_c_vs_x86.scm)（6 大ワークロード・`--perf`・`--baseline`・`--include-nanopass`・`verify_regression.scm` 互換 JSON スキーマ維持）
   - `scripts/profile_lua_build.py`（893 行）→ [`scripts/profile_lua_build.scm`](../../../../scripts/profile_lua_build.scm)（既存 3 バグ：`tests/test_compile_lua.sh` → `tests/c99/test_compile_lua.sh`・`repo_root = proteus_dir.parent` → フラットルート・`aot_pch.get("tus", [])` → `tu_medians` を同時修正）
   - `tools/differential_test_proteus.py`（601 行）→ [`tools/differential_test_proteus.scm`](../../../../tools/differential_test_proteus.scm)（10 ワークロード × 最大 6 処理系の差分一致検証＋JSON/Markdown レポート）
3. **シェルスクリプト内インライン `python3` 呼び出しの整理**:
   - [`tests/c99/test_c99_pch_and_opt.sh`](../../../../tests/c99/test_c99_pch_and_opt.sh)（時刻計測 `date +%s%3N` 化 ＆ `.sbi` 破損バイト反転の Scheme 化）
   - [`tests/c99/test_proteus_cc_native.sh`](../../../../tests/c99/test_proteus_cc_native.sh)（S 式引数クォート ＆ `>= 5.0x` 高速化率検証の Scheme 化）
   - [`tests/c99/test_sse2_xmm_abi.sh`](../../../../tests/c99/test_sse2_xmm_abi.sh)（HEX 変換 ＆ GNU `as` vs Pass 144a `objdump` 逆アセンブリ・RIP `disp32` 検証の `tests/c99/verify_sse2_disasm.scm` 化）
   - [`tests/c99/test_lua_selfhost_e2e.sh`](../../../../tests/c99/test_lua_selfhost_e2e.sh)（Lua 5.4.7 `lua_gcc` vs `lua_proteus` 性能・ELF サイズ比較レポート生成の `tests/c99/report_lua_perf.scm` 化）
   - [`benchmarks/run_bench_c_vs_x86.sh`](../../../../benchmarks/run_bench_c_vs_x86.sh)（旧 `$ILISP` ＆ インライン Python タイマーを `bin/proteus-boot` ＆ Scheme 計測へ置換）

### スコープ外（Python 維持）
- Windows CI 専用 `tests/backend/run_windows_c99_native.py`、GitHub Pages 検証 `scripts/verify_pages_site.py`、`pytest` ベース `tests/backend/test_bare_metal_proteus.py`、DSN-38 ネットワーク比較ベンチ／HTTP テストクライアント群（`benchmarks/network/`・`benchmarks/bench_suite2.py`・`tests/runtime/test_m2_*.py`・`tests/runtime/test_proteus_net_e2e.py`）、および `gosh` / `proteus-cc` 不在時のレガシー `ilisp` フォールバック分岐は本 Issue のスコープ外とする。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [benchmarks/README.md](../../../../benchmarks/README.md)（ベンチマーク・回帰検証運用手順）
  - [docs/ref_benchmarks.md](../../../ref_benchmarks.md)（ベンチマーク基準・手順リファレンス）
  - [docs/guide_testing.md](../../../guide_testing.md)（Layer 6 差分テスト手順）
- 関連 Issue:
  - 前提基盤: [Issue #1108 (Scheme スクリプト向け POSIX OS・プロセス出力キャプチャ基盤)](1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md)
  - 先行実績: [Issue #1107 (統計回帰検証スクリプト群の Proteus Scheme 移行)](1107-migrate-statistical-regression-scripts-to-scheme.md)
  - 先行実績: [Issue #1109 (S 式リンタの Proteus Scheme セルフホスト化 ＆ Python 削除)](1109-self-host-lint-sexpr-in-proteus-scheme.md)
  - 先行実績: [Issue #1110 (R7RS トレーサビリティ検証・マルチエンジンテストランナー移行 ＆ Python 削除)](1110-migrate-r7rs-traceability-and-runner-scripts-to-scheme.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成
- [x] [`benchmarks/bench_common.scm`](../../../../benchmarks/bench_common.scm)（6 ドライバ共通ライブラリ：実行ファイル探索、Mytkowicz 4 KiB 環境パディング、高精度計測・統計、CWE-22/73 パス検証、`perf stat`/`GC STATS`/`size`/システム情報パーサ、JSON/Markdown 出力補助）
- [x] [`benchmarks/benchmark_stage2_vs_proteus.scm`](../../../../benchmarks/benchmark_stage2_vs_proteus.scm)（`build/scheme-stage2` / `build/proteus-modular` / `bin/proteus-boot` vs `bin/proteus` 比較スイート）
- [x] [`benchmarks/run_bench_multi_scheme.scm`](../../../../benchmarks/run_bench_multi_scheme.scm)（Proteus x86-64 / C vs Chez / Guile / Chibi / Gauche 比較スイート）
- [x] [`benchmarks/benchmark_proteus.scm`](../../../../benchmarks/benchmark_proteus.scm)（Ref Interp vs Proteus AOT vs Proteus JIT 3 層ベンチマーク ＆ Welch's t-test 回帰判定統合）
- [x] [`benchmarks/benchmark_c_vs_x86.scm`](../../../../benchmarks/benchmark_c_vs_x86.scm)（正典 6 大ワークロード：x86-64 Freestanding vs Proteus C vs Pure C `-O2` ＆ `--baseline` / `--perf` / `--include-nanopass`）
- [x] [`scripts/profile_lua_build.scm`](../../../../scripts/profile_lua_build.scm)（Lua 5.4.7 33 TU フェーズ別プロファイラ ＆ Pass 144a アセンブラ往復解析・SHA-256 ビット一致検証）
- [x] [`tools/differential_test_proteus.scm`](../../../../tools/differential_test_proteus.scm)（10 ワークロード × 最大 6 処理系 差分テストフレームワーク）
- [x] [`tests/c99/c99_test_helpers.scm`](../../../../tests/c99/c99_test_helpers.scm)（`test_c99_pch_and_opt.sh` 破損 `.sbi` 生成・`test_proteus_cc_native.sh` S 式クォート＆高速化率検証ヘルパ）
- [x] [`tests/c99/verify_sse2_disasm.scm`](../../../../tests/c99/verify_sse2_disasm.scm)（`test_sse2_xmm_abi.sh` 用 GNU `as` vs Pass 144a `objdump` 命令・RIP `disp32` 検証器）
- [x] [`tests/c99/report_lua_perf.scm`](../../../../tests/c99/report_lua_perf.scm)（`test_lua_selfhost_e2e.sh` 用 `lua_gcc` vs `lua_proteus` 性能・ELF サイズ比較レポート生成器）
- [x] [`tests/compiler/test_bench_drivers.scm`](../../../../tests/compiler/test_bench_drivers.scm)（`bench_common.scm`・`profile_lua_build.scm`・`c99_test_helpers.scm`・`verify_sse2_disasm.scm`・`report_lua_perf.scm` パーサ／セキュリティ負例／6 ドライバ `--help` 単体テストスイート）

### 廃止・削除対象 (`git rm`)
- [x] `benchmarks/benchmark_stage2_vs_proteus.py`（`git rm` により削除済み）
- [x] `benchmarks/run_bench_multi_scheme.py`（`git rm` により削除済み）
- [x] `benchmarks/benchmark_proteus.py`（`git rm` により削除済み）
- [x] `benchmarks/benchmark_c_vs_x86.py`（`git rm` により削除済み）
- [x] `scripts/profile_lua_build.py`（`git rm` により削除済み）
- [x] `tools/differential_test_proteus.py`（`git rm` により削除済み）

### 更新対象
- [x] [Makefile](../../../../Makefile)（`.PHONY` へ `test_bench_drivers` 追加）
- [x] [mk/bench.mk](../../../../mk/bench.mk)（`profile_lua`・`bench`・`bench_baseline`・`bench_verify`・`bench_stage2_vs_jit`・`bench_trio`・`bench_perf`・`bench_ci`・`diff_test` を `./bin/proteus --no-jit` 実行へ切替、および `test_bench_drivers` ターゲット追加）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)（`lint_sexpr` 対象リストへ新規 `.scm` 全 11 ファイルを追加）
- [x] [benchmarks/verify_regression.scm](../../../../benchmarks/verify_regression.scm)（`--trio-check` ヘルプ表記を `benchmark_proteus.scm` へ更新）
- [x] [benchmarks/run_bench_c_vs_x86.sh](../../../../benchmarks/run_bench_c_vs_x86.sh)（インライン Python ＆ `$ILISP` 呼び出しを `bin/proteus-boot` / `bin/proteus` へ置換）
- [x] [tests/c99/test_c99_pch_and_opt.sh](../../../../tests/c99/test_c99_pch_and_opt.sh)（時刻計測 `date +%s%3N` 化 ＆ 破損 `.sbi` 生成を `c99_test_helpers.scm` へ置換）
- [x] [tests/c99/test_proteus_cc_native.sh](../../../../tests/c99/test_proteus_cc_native.sh)（引数クォート ＆ `>= 5.0x` 検証を `c99_test_helpers.scm` へ置換）
- [x] [tests/c99/test_sse2_xmm_abi.sh](../../../../tests/c99/test_sse2_xmm_abi.sh)（インライン Python 2 箇所を `verify_sse2_disasm.scm` へ置換）
- [x] [tests/c99/test_lua_selfhost_e2e.sh](../../../../tests/c99/test_lua_selfhost_e2e.sh)（インライン Python レポート生成を `report_lua_perf.scm` へ置換）
- [x] アクティブドキュメント・エージェント定義の更新：
  - [docs/guide_testing.md](../../../guide_testing.md)
  - [docs/ref_benchmarks.md](../../../ref_benchmarks.md)
  - [docs/README.md](../../../README.md)
  - [docs/processes/MNG-01-document_ledger.md](../../../processes/MNG-01-document_ledger.md)
  - [docs/requirements/REQ-02-feature_list.md](../../../requirements/REQ-02-feature_list.md)
  - [.agents/agents/information-technology-strategist.agent.md](../../../../.agents/agents/information-technology-strategist.agent.md)

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-22 / CWE-73**（パストラバーサル・外部ファイル上書き） | `--json-out` / `--markdown-out` / `--output-json` / `--output-md` / `--export-hot-lir` へ `../` やリポジトリ外絶対パスを指定して任意ファイルを上書きする | `bench-validate-repo-output-path` で空文字・制御文字（`< 0x20`）・NUL・`..` セグメントおよびリポジトリルート外への逸脱を事前拒否する。既存 `benchmark_proteus.py` / `profile_lua_build.py` の隔離水準と同等以上を維持する。 |
| **CWE-78**（コマンドインジェクション） | 外部コンパイラ・`as`/`ld`/`gcc`/`perf`/`readelf`/`objdump`/`sha256sum` 起動時にシェル経由で引数展開される、または `PROTEUS_COMPILER` 環境変数にメタ文字が含まれる | すべてのサブプロセス起動に `(proteus process)` の `process-run`（`argv` 直接 `sys-execve`）のみを使用し、シェル呼び出しを一切行わない。`--extract-lir-fn` や外部バイナリパス中の NUL バイトを拒否する。 |
| **CWE-377**（安全でない一時ファイル競合 / TOCTOU） | `.scm`/`.s`/`.o`/実行ファイル・プローブ用一時ファイルを予測可能な `/tmp` パスに生成して競合・残留を招く | 作業単位ごとに `(make-temp-directory "proteus-bench-...")`（`sys-getrandom` 64-bit hex＋原子的 `#o700`）を作成し、`guard` により正常終了・例外終了の双方で `(delete-directory-recursive tmpdir)` を確実に実行する。 |
| **CWE-400**（リソース枯渇・暴走サブプロセス・$O(N^2)$ 遅延） | 暴走ベンチマーク子プロセスによるハング、巨大ログ読込による OOM、または Proteus UTF-8 `string-ref` ループによる $O(N^2)$ 遅延 | 全 `process-run` 呼び出しに明示的 `timeout-ms`（既定 `60000` ms、Lua ビルドプロファイルは `300000` ms）および `max-output-bytes` 上限を設定する。反復回数（`--iterations` / `--warmup` / `--runs`）を正の有界整数で検証する。大規模ログ・バイナリ解析は `open-binary-input-file` ＋ `bytevector-u8-ref` の $O(N)$ 線形走査とする。 |
| **CWE-369**（ゼロ除算） | 実行時間 `0.00 ms`・`cycles = 0`・`total_us = 0` での加速比・IPC・占有率計算によるゼロ除算例外 | すべての比率・IPC・百分率算出関数で分母 `<= 0` を明示ガードし、`0.0` / `"N/A"` を安全返却する。 |
| **Self-Hosting Lint 準拠** | 新規 `.scm` スクリプトが二項 `+`/`*`/`-` 制約や括弧均衡に違反する | 新規 11 `.scm` すべてを `mk/test_compiler.mk` の `lint_sexpr` 対象へ追加し、`make lint_sexpr` 100% PASS を強制する。 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1111-migrate-benchmark-profiler-and-differential-test-drivers-to-scheme`

### Phase 1: 共通ベンチマーク基盤 (`benchmarks/bench_common.scm`) 実装
1. `benchmarks/bench_common.scm` に以下を実装する（`(import (scheme base) (scheme file) (scheme write) (scheme process-context) (scheme json) (srfi 19) (proteus process))`、全関数二項 `+`/`*`/`-` 準拠）：
   - 文字列・バイトベクタ $O(N)$ ユーティリティ（`bench-read-file-string`, `bench-read-file-bv`, `bench-write-file-string`, `bench-str-split-lines`, `bench-str-split-ws`, `bench-str-split-char`, `bench-str-trim`, `bench-str-contains?`, `bench-str-starts-with?`, `bench-str-replace`, `bench-format-fixed`, `bench-format-int-commas`）
   - セキュリティ検証：`bench-validate-repo-output-path`（CWE-22/73）、`bench-parse-bounded-int`、`bench-parse-pos-number`
   - OS / ツールチェーン検出：`bench-which`（`PATH` 走査＋`file-regular?`）、`bench-find-aot-compiler`（`PROTEUS_COMPILER` → `bin/proteus-boot` → `build/proteus-modular` → `build/scheme-stage2`）、`bench-system-specs`（`uname -s/-m/-r`、`/proc/cpuinfo`、`/proc/meminfo`、`nproc`、`gcc -dumpversion`）、`bench-utc-iso8601` / `bench-local-timestamp`（`(srfi 19)`）
   - Mytkowicz 4 KiB 環境パディング：`bench-make-padded-env`（`(get-environment-variables)` から既存バイト長を算出し `BENCHMARK_ENV_PAD` を 4096 バイト境界へ厳密アライン）
   - 統計関数：`bench-mean`, `bench-median`, `bench-min`, `bench-max`, `bench-stdev`（標本標準偏差 $n-1$）
   - 計測・パーサ補助：`bench-extract-result`（`=> Result:` 優先、末尾非空行フォールバック）、`bench-parse-size-output`（`size` / `size -B` 出力から text/data/bss 抽出）、`bench-run-with-perf`（`perf stat -x,` 解析）、`bench-measure-gc-stats`（`PROTEUS_GC_STATS=1` 解析）、`bench-sha256-file`（`sha256sum` 実行）、`bench-compile-scheme-aot`（コンパイル→`as --64`→`ld -m elf_x86_64 -static`）
   - Pretty JSON シリアライザ：`bench-json-write-pretty`（`(scheme json)` 互換のインデント付き JSON 出力）

### Phase 2: 対象 6 Python ドライバの Proteus Scheme 移行
1. **`benchmarks/benchmark_stage2_vs_proteus.scm`**:
   - `build/scheme-stage2`（不在時は `build/proteus-modular` → `bin/proteus-boot` へフォールバック、または `--stage2` 指定）と `bin/proteus` を比較し、バイナリメトリクス・AOT コンパイル速度（3 ワークロード）・実行レイテンシ（AOT vs JIT）の Markdown 表を出力する。
2. **`benchmarks/run_bench_multi_scheme.scm`**:
   - `fib_30`・`loop_10m`・`closure_1m`・`list_100k` を Proteus x86-64 / Proteus C (`-O2`) / Chez / Guile / Chibi / Gauche で計測・期待値照合し、比較サマリー表を出力する。
3. **`benchmarks/benchmark_proteus.scm`**:
   - 全 12 CLI オプション（`--iterations`, `--compiler`, `--jit-bin`, `--ref-interp`, `--json-out`, `--markdown-out`, `--compare`, `--threshold`, `--p-value`, `--strict`, `--workloads`, `--perf`, `--help`）を完全移植する。
   - `--compare` 時は `benchmarks/verify_regression.scm --trio-check` を `./bin/proteus` 上で直接呼び出し（または `stats_regression.scm` の関数を直接呼び出し）、Welch's t-test による回帰判定・終了コード `1` を完全再現する。
4. **`benchmarks/benchmark_c_vs_x86.scm`**:
   - 全 6 CLI オプション（`--perf`, `--baseline`, `--iterations`, `--warmup`, `--include-nanopass`, `--include-schemes` / `--no-schemes`, `--help`）および 6 大ワークロードを完全移植する。
   - 出力 JSON（`build/bench_c_x86/bench_results.json`・`benchmarks/baselines/latest.json`）が既存の [`benchmarks/verify_regression.scm`](../../../../benchmarks/verify_regression.scm) で 100% そのまま検証できるスキーマ（`id`, `name`, `expected`, `x86.{mean_ms,median_ms,min_ms,max_ms,std_ms,iterations,raw_samples_ms,size_bytes}`, `proteus_c`, `pure_c`, `ratio_x86_to_pure_c`, `ratio_x86_to_proteus_c`, `perf`, `gc_stats`）を厳密維持する。
5. **`scripts/profile_lua_build.scm`**:
   - 全 6 CLI オプション（`--runs`, `--gosh-runs`, `--output-json`, `--output-md`, `--export-hot-lir`, `--extract-lir-fn`, `--help`）を完全移植し、既存 Python 版の 3 バグ（`tests/c99/test_compile_lua.sh` パス・フラット `repo_root`・`tu_medians` 参照）を修正する。
   - `[c99-profile]` レコード解析・`< 2%` フェーズ総和整合検査・`PROFILE_PHASES=0/1` 34 ファイル SHA-256 ビット一致検証・`readelf -SW` `.text` 合算・`--profile-asm-parse` マイクロプローブ・JSON/Markdown レポート生成を完全実装する。
6. **`tools/differential_test_proteus.scm`**:
   - 全 7 CLI オプション（`--compiler`, `--jit-bin`, `--vm-bin`, `--json-out`, `--markdown-out`, `--workloads`, `--verbose` / `-v`, `--help`）および 10 ワークロード（`fib_loop`〜`list_sum`、`skip_runners` 含む）を完全移植し、Mytkowicz 4 KiB パディング下での全処理系一致検証・JSON/Markdown 出力・不一致時終了コード `1` を実装する。

### Phase 3: `tests/c99/` ＆ `benchmarks/` インライン `python3` 呼び出しの Scheme 移行
1. **`tests/c99/c99_test_helpers.scm`**:
   - `flip-last-byte <src> <dst>`: `test_c99_pch_and_opt.sh` の破損 `.sbi` 生成を純粋 R7RS バイトベクタ I/O で置換。
   - `quote-scheme-arg <str>`: `test_proteus_cc_native.sh` の `run_gosh_driver_args` 用 S 式文字列エスケープ。
   - `check-cc-speedup <fg0> <fg1> <fn0> <fn1> <lg0> <lg1> <ln0> <ln1>`: `test_proteus_cc_native.sh` のナノ秒高速化率出力および `>= 5.0x` アサーション。
2. **`tests/c99/verify_sse2_disasm.scm`**:
   - `test_sse2_xmm_abi.sh` のバイナリ HEX 化および `objdump -D -b binary -m i386:x86-64 -M intel` 逆アセンブリ・命令一致・RIP 相対 `disp32` 検証を完全移植する。
3. **`tests/c99/report_lua_perf.scm`**:
   - `test_lua_selfhost_e2e.sh` の `lua_gcc` vs `lua_proteus` ELF セクションサイズ・`all.lua` モジュール別時間・`big.lua`・5 マイクロベンチ比較の Markdown/JSON レポート生成を完全移植する。
4. **`tests/c99/test_c99_pch_and_opt.sh`・`test_proteus_cc_native.sh`・`test_sse2_xmm_abi.sh`・`test_lua_selfhost_e2e.sh`・`benchmarks/run_bench_c_vs_x86.sh`** の各インライン `python3` ブロックを上記 Scheme スクリプト / `date +%s%3N` へ置換する。

### Phase 4: 単体テスト・パリティ検証・旧 Python 6 本の `git rm` 削除・Makefile/ドキュメント統合
1. **`tests/compiler/test_bench_drivers.scm`** を作成し、`bench_common.scm`・`profile_lua_build.scm`・`c99_test_helpers.scm`・`verify_sse2_disasm.scm`・`report_lua_perf.scm` のパーサ・統計計算・セキュリティ負例（CWE-22/73/369/400）および全 6 ドライバ `--help` を検証する。
2. 実機実行検証：
   - `make diff_test`（全 10 ワークロード 100% 一致）
   - `make bench_stage2_vs_jit`（または `--iterations 5` スモーク＋標準実行）
   - `make bench_trio` / `make bench_ci`（Welch's t-test 回帰判定通過）
   - `make bench_verify`（`benchmark_c_vs_x86.scm` 生成 JSON が `verify_regression.scm` で正常処理されることを確認）
   - `./bin/proteus -l benchmarks/bench_common.scm benchmarks/run_bench_multi_scheme.scm --iterations 1`（全 4 ワークロード期待値一致）
   - `make test_c99_pch_opt`・`make test_sse2_xmm_abi`（インライン Python 撤去後の E2E PASS 確認）
   - `scripts/profile_lua_build.scm` の単体パーサ・レポート生成テストおよび `--help`（および Lua ソース存在時は `--runs 1` 実測確認）
3. 検証完了後、旧 Python 6 本を完全に削除する：
   - `git rm benchmarks/benchmark_stage2_vs_proteus.py benchmarks/run_bench_multi_scheme.py benchmarks/benchmark_proteus.py benchmarks/benchmark_c_vs_x86.py scripts/profile_lua_build.py tools/differential_test_proteus.py`
4. [`Makefile`](../../../../Makefile)・[`mk/bench.mk`](../../../../mk/bench.mk)・[`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)・[`benchmarks/verify_regression.scm`](../../../../benchmarks/verify_regression.scm)・アクティブドキュメントおよびエージェント定義を更新し、全品質ゲートを実行する。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] 対象 Python ドライバ 6 本（`benchmark_stage2_vs_proteus.py`, `run_bench_multi_scheme.py`, `benchmark_proteus.py`, `benchmark_c_vs_x86.py`, `profile_lua_build.py`, `differential_test_proteus.py`）が `git rm` により完全に削除され、リポジトリ内の Makefile・スクリプト・アクティブ設定からこれら `.py` 版への実行参照が 0 件であること
- [x] `benchmarks/bench_common.scm` および 6 本の Scheme ドライバ、ならびに `tests/c99/` ヘルパ 3 本（`c99_test_helpers.scm`, `verify_sse2_disasm.scm`, `report_lua_perf.scm`）と `tests/compiler/test_bench_drivers.scm` が実装され、全 11 ファイルが `make lint_sexpr` に 100% 合格すること
- [x] `tests/c99/test_c99_pch_and_opt.sh`・`test_proteus_cc_native.sh`・`test_sse2_xmm_abi.sh`・`test_lua_selfhost_e2e.sh`・`benchmarks/run_bench_c_vs_x86.sh` からインライン `python3` 呼び出しが撤去され、該当テスト（`make test_c99_pch_opt`, `make test_sse2_xmm_abi` 等）がすべて PASS すること
- [x] 第 4 節の全セキュリティ要件（CWE-22 / 73 / 78 / 369 / 377 / 400・非シェル直接 `argv` 起動・一時ディレクトリ確実削除）が単体テストおよび実機実行で検証されること
- [x] 以下の必須品質ゲートおよび `mk/bench.mk` ターゲットがすべて PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr` ＆ `make test_lint_sexpr`
  - `make test_r7rs_traceability` ＆ `make test_verify_r7rs_traceability`
  - `make test_bench_drivers` ＆ `make test_verify_regression`
  - `make diff_test`（全 10 ワークロード 100% 一致）
  - `make bench_stage2_vs_jit`・`make bench_trio`・`make bench_ci`（Welch's t-test 回帰ゲート PASS）・`make bench_verify`（`benchmark_c_vs_x86.scm` → `verify_regression.scm` 連携完走）
  - `make test_c99_pch_opt` ＆ `make test_sse2_xmm_abi`
  - `make check_scheme_no_diff`（0 差分）
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm` ＆ `make test_fast` ＆ `bash .githooks/pre-commit`

---

## 7. 実装サマリー・検証結果 / Implementation Summary & Verification

- **実装概要**:
  - 共通ライブラリ [`benchmarks/bench_common.scm`](../../../../benchmarks/bench_common.scm) と 6 本のドライバ `.scm`、3 本の C99 ヘルパ `.scm`、および単体テスト [`tests/compiler/test_bench_drivers.scm`](../../../../tests/compiler/test_bench_drivers.scm)（全 11 ファイル）を実装し、`make lint_sexpr` 全 443 ファイル PASS を確認した。
  - [`mk/bench.mk`](../../../../mk/bench.mk) の各ベンチマーク／差分テスト実行ドライバを `RUN_BENCH_DRIVER = ./bin/proteus --no-jit` へ統一し、ハーネス側 JIT ウォームアップ揺らぎと長時間オーケストレーション時の Tier-1 JIT 起因ハングを回避した（計測対象の子プロセス側は既定のフル JIT / AOT で実行）。
  - 旧 Python 6 ファイルを `git rm` により削除し、C99 テストスクリプト 4 本・[`benchmarks/run_bench_c_vs_x86.sh`](../../../../benchmarks/run_bench_c_vs_x86.sh) からインライン `python3` 呼び出しを撤去した（`gosh` / `proteus-cc` 不在時の既存 `$ILISP` フォールバック分岐はスコープ外として維持）。
- **検証結果**:
  - `make test_bench_drivers`: 69 passed, 0 failed（CWE-22/73/369/400 負例・6 ドライバ `--help`・Lua/SSE2/PCH ヘルパ検証）
  - `make test_verify_regression`: 73 passed, 0 failed / `make test_r7rs_traceability` ＆ `make test_verify_r7rs_traceability`: PASS（9 tests）
  - `make diff_test`: 10/10 ワークロード 100% 一致 / `make bench_stage2_vs_jit`・`make bench_trio`・`make bench_ci`: PASS / `./bin/proteus -l benchmarks/bench_common.scm benchmarks/run_bench_multi_scheme.scm --iterations 1`: PASS（Proteus x86/C・Chez・Guile・Gauche 一致）
  - `make bench_verify`: `benchmark_c_vs_x86.scm` 6 ワークロード生成 JSON → `verify_regression.scm` Welch's t-test 連携の正常完走を確認（既存ベースライン比サイズ増加 `+28..33%` 検出後、`benchmarks/baselines/latest.json` はベースライン保持のため `git checkout` で復元済み）
  - `make test_c99_pch_opt`: Unit 28 passed / E2E 18/18 PASS、`make test_sse2_xmm_abi`: Unit 48/48 PASS / 47 SSE2 命令 (252 B) GNU `as` 一致 ＆ E2E 9/9 PASS
  - `make verify_zero_gauche`・`make lint_sexpr`（443 ファイル）・`make test_lint_sexpr`（27 テスト）・`make check_scheme_no_diff`（0 diff lines）・`./bootstrap.sh`（14 モジュールおよび ELF バイナリ bit-for-bit 一致）・`make -j4 jit cng vm`・`make test_fast`・`bash .githooks/pre-commit`: すべて PASS。
