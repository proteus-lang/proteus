# Proteus AOT vs JIT Performance Evaluation & Architecture Report

本ドキュメントは、**Issue #512, Issue #514** および **DSN-33 (統合仕様書)** に基づき、以下 2 つの実行可能バイナリのアーキテクチャ特性、自己完結性、および性能評価結果をまとめたものです。

1. **`build/scheme-stage2`**: Proteus の純粋な Nanopass AOT ネイティブコンパイラバイナリ (Layer 1)
2. **`bin/proteus`**: Proteus AOT コンパイラ基盤とメタトレーシング JIT 動的評価系を統合したワンバイナリ (Layer 2)

---

## 1. アーキテクチャ不変条件（Unified Architecture Invariants）

### 原則: RPython スタイル 3 層統合アーキテクチャ
- **完全内包**: 旧 `mlisp/` はすべて `proteus/jit/` へ完全統合され、`/mlisp/` ディレクトリは完全消去された。
- **ブートストラップの完全性 (Layer 1)**: `proteus` のセルフホスティング固定点検証 (`stage2.s` と `stage3.s` の `diff == 0`) は純粋な Nanopass パイプライン (< 5,000行) のみで完結し、JIT ランタイムに依存しない。
- **統合 JIT バイナリ (Layer 2)**: `bin/proteus` は、AOT コンパイラとメタトレーシング JIT の双方を単一のネイティブバイナリで提供する。
- **ゼロ外部依存**: 全コンポーネントが `proteus/` 配下のみで自己完結し、外部ディレクトリへの依存はゼロである。

---

## 2. ワンバイナリ (`bin/proteus`) のアーキテクチャ

`proteus` は以下のコンポーネントを 1 つのネイティブ ELF バイナリに包含しています：

```mermaid
graph TD
    Input[Scheme S-expression Input / File] --> Dispatcher{Input Mode Dispatcher}
    
    subgraph "AOT Compilation Pipeline"
        Dispatcher -->|starts with '!compile' or '!target'| Nanopass[Proteus Nanopass Pipeline]
        Nanopass --> P0[00b Macro Expander]
        P0 --> P1[01 Desugar]
        P1 --> P2[02 Analysis]
        P2 --> P3[03 CP0 Optimize]
        P3 --> P4[04 ANF Convert]
        P4 --> P5[05 Closure Convert]
        P5 --> P6[06 LIR Generate]
        P6 --> P7[07 Backend x86-64 / C / AArch64]
        P7 --> AsmOut[Native Assembly / C Output]
    end

    subgraph "Dynamic JIT Runtime"
        Dispatcher -->|regular Scheme expression| AutoInst[MLisp Auto-Instrumentation]
        AutoInst --> MiniEval[Mini Scheme Evaluator]
        MiniEval --> HotDetect{Hot Loop Detection}
        HotDetect -->|hot threshold reached| Tracer[MLisp Meta-Tracer]
        Tracer --> Opt[PE & Virtuals Optimizer]
        Opt --> Bridge[LIR Bridge & JIT Buffer]
        Bridge --> NativeExec[Direct Native Trace Execution]
    end
```

---

## 3. 実測ベンチマーク結果（Performance Benchmark Results）

計測環境: Linux x86_64, GCC 13.x (-O2), 30 回反復試行による統計値（平均 ± 標準偏差）。

### (1) バイナリフットプリント（Binary Artifact Metrics）
| バイナリ | ファイルサイズ | `.text` セグメント | `.data` セグメント | `.bss` セグメント |
|---|---|---|---|---|
| **`build/scheme-stage2`** | 374,152 bytes (374 KB) | 359,005 bytes | 664 bytes | 128 bytes |
| **`bin/proteus`**       | 501,296 bytes (501 KB) | 490,192 bytes | 664 bytes | 128 bytes |
| **差分（Δ JIT エンジン追加分）** | **+127,144 bytes (+127 KB)** | **+131,187 bytes** | **0 bytes** | **0 bytes** |

> **知見**:
> 全動的トレーサ、部分評価器、仮想オブジェクト縮退、自動計装パス、動的メタ循環評価器の全 JIT ツールチェーンが、わずか **+127 KB** のコードサイズ増でワンバイナリに統合されています。

---

### (2) AOT コンパイル速度（スループット比較）
Scheme ソースコードから x86-64 アセンブリ（`.s`）を生成するコンパイル所要時間（30 回試行）：

| ワークロード | `scheme-stage2` (ms) | `proteus` (ms) | スループット比 |
|---|---|---|---|
| **基本式 `(+ 40 2)`** | 1.07 ± 0.33 ms | 0.93 ± 0.24 ms | **0.87x** (同等 / 高速) |
| **再帰階乗 `(fact 10)`** | 3.09 ± 0.60 ms | 2.13 ± 0.17 ms | **0.69x** (高速) |
| **分岐再帰 `(fib 12)`** | 2.56 ± 0.26 ms | 2.58 ± 0.27 ms | **1.00x** (完全同等) |

> **知見**:
> `proteus` の AOT コンパイルパイプラインは、元のスタンドアロンコンパイラ `scheme-stage2` と比較して**オーバーヘッドが全く存在せず（1ms〜3ms の超高速スループット）**、同一品質の機械語コードを出力します。

---

### (3) 実行レイテンシ比較（AOT スタンドアロンバイナリ vs JIT 動的評価）
1,000 回ループワークロード `(let loop ((i 0) (sum 0)) (if (< i 1000) (loop (+ i 1) (+ sum i)) sum))` の実行速度：

| 実行モード | 平均所要時間 (ms) | 最小 (ms) | 最大 (ms) | 備考 |
|---|---|---|---|---|
| **AOT コンパイル済バイナリ** | 0.51 ± 0.07 ms | 0.45 ms | 0.81 ms | GCC アセンブル経由の純粋ネイティブ実行 |
| **JIT 動的インプロセス評価 (`proteus`)** | 67.01 ± 32.29 ms | 54.39 ms | 184.99 ms | 構文解析 + 自動計装 + トレース抽出 + JIT 機械語ディスパッチ |

> **知見**:
> - **AOT 実行**: コンパイル済み ELF バイナリは 0.51ms で即時完了（極限のランタイム性能）。
> - **JIT 実行**: S 式の動的入力から外部アセンブラ・リンカを一切呼び出さず、メモリ内で直接ループを検知して機械語トレースを合成・実行。対話的 REPL やスクリプト実行において、GCC を介さない極めて高い開発アジリティを提供します。

---

## 4. 利用方法（Usage Guide）

### JIT 動的評価モード（デフォルト）
S 式を直接評価し、ホットループを自動検出してネイティブ JIT ディスパッチします：
```bash
./bin/proteus program.scm
# または標準入力から
echo "(let loop ((i 0) (s 0)) (if (< i 10) (loop (+ i 1) (+ s i)) s))" | ./bin/proteus
```

### AOT コンパイルモード (`(!compile)` または `(!target ...)`)
S 式先頭に `(!compile)` を指定することで、Proteus の Nanopass パイプライン経由でネイティブ x86-64 アセンブリを出力します（libc 依存ゼロの Freestanding ELF）：
```bash
echo "(!compile) (define (fact n) (if (<= n 1) 1 (* n (fact (- n 1))))) (fact 5)" | ./bin/proteus > fact.s
as --64 fact.s -o fact.o && ld -m elf_x86_64 -static fact.o -o fact
./fact # => 120
```

C 言語バックエンド出力（自己完結型 Standalone C99）：
```bash
echo "(!target c) (+ 40 2)" | ./bin/proteus > out.c
gcc -Wall -Wextra -Werror -Wno-unused-label -O2 out.c -o out
./out # => 42
```

---

## 5. ベンチマークスイートの実行（Benchmark Harness）

Proteus では、Freestanding x86-64 ネイティブ、Proteus C バックエンド、および同一アルゴリズムの純粋 C99 実装（Pure C Baseline）の 3 者を公平に比較する自動計測ハーネスを提供しています（Issue #620 準拠）。

```bash
# Proteus 標準ベンチマークの実行（6大ワークロード、ウォームアップ3回+本試行10回）
make bench
```

### 測定対象 6 大ワークロード
1. **Fibonacci (`fib 30`)**: 再帰分岐・コールフレームオーバーヘッド・整数演算
2. **Tail-Recursive Loop (`loop 10M`)**: TCO（末尾呼出最適化）・レジスタピン留め・ループ分岐速度
3. **Ackermann (`ack 3 7`)**: 深いスタックネスト・多重再帰関数呼出し
4. **Higher-Order Closure (`closure 1M`)**: ファーストクラスクロージャ呼出し・環境参照
5. **List Allocation & Traverse (`list 100k`)**: バンプアロケータ・ヒープ走査・ペアリスト走査
6. **Vector Indexing & Traverse (`vector 100k`)**: ベクタインデックス参照・メモリ走査

### レポート出力先
- **Markdown レポート**: `build/bench_c_x86/bench_results.md` および `build/benchmark_c_vs_x86.md`
- **JSON メトリクス**: `build/bench_c_x86/bench_results.json` および `benchmarks/baselines/latest.json`

---

## 6. 正典性能ベースライン（Canonical Performance Baseline）

最適化施策（Issue #618 S-RTyper 関数間アンボックス特化等）の効果測定および客観的比較の基準点として、30 回試行の安定測定データに基づく**「公式正典ベースライン」**を策定しています。

- **正典ベースラインレポート**: [BASELINE.md](BASELINE.md)
- **機械可読データセット**: [canonical_baseline.json](baselines/canonical_baseline.json)

### 正典ベースラインの再記録プロトコル
システム環境や基盤アーキテクチャの大幅な改訂時に、30 反復試行＋perf カウンタ＋GC 統計付きでベースラインを再確定します：
```bash
make bench_baseline
```

---

## 7. 継続的性能監視と回帰検知（Continuous Regression Monitoring）

日常の開発や CI パイプラインにおいて、Welch's t-test（片側上側検定）を用いた統計的有意性判定により、環境ノイズと真の性能回帰・バイナリ肥大化を切り分けて自動検知します：

```bash
# 最新の測定値と正典ベースラインを比較し、統計的回帰（閾値 +15%, p < 0.05）やサイズ肥大化（閾値 +5%）を自動判定
make bench_verify
```

統計的に有意な回帰が検出された場合は終了コード 1 で停止し、`build/regression_report.md` に詳細差分レポート（Welch `t` / `p` 値付き）が出力されます。

```bash
# カスタム閾値・有意水準・JSONレポート出力・厳格モードでの手動検証
./bin/proteus -l lib/core/json.scm -l benchmarks/stats_regression.scm benchmarks/verify_regression.scm \
  --threshold-latency 10.0 \
  --threshold-size 5.0 \
  --p-value 0.05 \
  --json-out build/regression_report.json

# 高分散の警告（WARN）も失敗扱いとする厳格モード / 統計検定無効化モード
./bin/proteus -l lib/core/json.scm -l benchmarks/stats_regression.scm benchmarks/verify_regression.scm --strict
./bin/proteus -l lib/core/json.scm -l benchmarks/stats_regression.scm benchmarks/verify_regression.scm --no-stats
```

---

## 8. DSN-38 ネットワークベンチマーク（TCP Echo / HTTP/1.1 Keep-Alive — Issue #1122）

L4 TCP Echo（[minimal_echo_server.scm](../examples/tcp/minimal_echo_server.scm)）および L7 HTTP/1.1 Keep-Alive（[minimal_http_server.scm](../examples/http/minimal_http_server.scm)）について、Proteus インタプリタ群・AOT ELF と Erlang / Go / Rust / Python 標準ライブラリ実装を比較測定します：

```bash
python3 benchmarks/network/run_network_bench.py
```

最新の計測表と詳細分析は [network/RESULTS.md](network/RESULTS.md) および [BASELINE.md §19](BASELINE.md#19-dsn-38-ネットワークベンチマークtcp-echo--http11-keep-alive-vs-erlang--go--rust--python--issue-1122) を参照してください。

