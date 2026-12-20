# Proteus Canonical Performance Baseline Report (BASELINE.md)

- **Measurement Timestamp**: `2026-10-30T00:38:57.583650+00:00`
- **Execution Architecture**: `x86-64 Native (Freestanding / libc-free)` vs `Proteus C Backend (-O2)` vs `Pure C Baseline (-O2)`
- **System Platform**: `Linux x86_64 (6.18.54.1-microsoft-standard-WSL2)`
- **CPU Architecture**: `11th Gen Intel(R) Core(TM) i7-1165G7 @ 2.80GHz` (4 Cores)
- **Total Physical Memory**: `12251728 kB`
- **C Toolchain**: `GCC 13` (`-O2 -Wall -Wextra`)
- **Statistical Parameters**: `30 反復試行 (Warmup: 5 回)` による平均値 (Mean) ± 標準偏差 (StdDev) および中央値 (Median)
- **Conforms to**: **DSN-33 (Proteus 統合仕様書)**, **Issue #620**, **Issue #622**, **Issue #623**

---

## 1. 概要と正典ベースラインの位置付け / Executive Summary

本ドキュメントは、Proteus の次世代最適化施策（Issue #618 関数間アンボックス特化、Issue #578 スタック配置最適化、Pass 132/133 SSA/ピープホール）に着手する前に確定された**「公式正典ベースライン数値（Canonical Baseline Metrics）」**である。

Proteus ネイティブコンパイラ（`bin/proteus-boot`）によって生成された Freestanding x86-64 ELF バイナリは、外部 C ライブラリ（glibc/musl）を一切リンクせず、Linux システムコール（`sys_write`, `sys_mmap`, `sys_clock_gettime`, `sys_exit`）を直接発行する完全自己完結型バイナリである。

---

## 2. 実行時間ベンチマーク結果（Execution Latency — Phase 4 完了時点）

| ワークロード | x86-64 Native (ms) | Proteus C -O2 (ms) | Pure C -O2 (ms) | Chez Scheme (ms) | Gauche (ms) | 対 Pure C 比率 (x86/Pure) | 対 Chez 比率 (x86/Chez) |
|---|---|---|---|---|---|:---:|:---:|
| **Fibonacci (fib 30)** | 4.17 ± 0.23 (med: 4.10) | 7.91 ± 0.37 | 1.81 ± 0.20 | 50.82 ± 1.92 | 80.61 ± 3.51 | **2.30x** | **0.08x** |
| **Tail-Recursive Loop (10M)** | 1.75 ± 0.16 (med: 1.68) | 0.50 ± 0.07 | 0.48 ± 0.09 | 61.36 ± 2.31 | 200.96 ± 7.70 | **3.67x** | **0.03x** |
| **Ackermann (ack 3 7)** | 2.92 ± 0.29 (med: 2.81) | 3.70 ± 0.26 | 0.98 ± 0.07 | 49.17 ± 4.82 | 59.64 ± 2.08 | **2.98x** | **0.06x** |
| **Higher-Order Closure (1M)** | 2.99 ± 0.21 (med: 2.99) | 4.89 ± 0.35 | 0.47 ± 0.05 | 52.64 ± 6.09 | 59.41 ± 2.10 | **6.39x** | **0.06x** |
| **List Alloc & Traverse (100k)** | 2.17 ± 0.61 (med: 1.97) | 1.60 ± 0.20 | 1.14 ± 0.15 | 48.02 ± 1.40 | 45.37 ± 1.52 | **1.90x** | **0.05x** |
| **Vector Indexing & Traverse (100k)** | 0.99 ± 0.11 (med: 0.96) | 1.47 ± 0.22 | 0.80 ± 0.10 | 52.45 ± 3.10 | 47.90 ± 5.45 | **1.25x** | **0.02x** |

### 各最適化フェーズ（Phase 1〜4）における性能推移

| ワークロード | Initial (ms) | Phase 1: Direct Call (ms) | Phase 2: SysV Reg ABI (ms) | Phase 3: Interproc Unbox (ms) | Phase 4: Loop Opt & JMP (ms) | 対 Initial 改善率 |
|---|---|---|---|---|---|:---:|
| **Fibonacci (fib 30)** | 17.12 ± 4.63 | 7.39 ± 0.35 | 5.59 ± 0.26 | 4.12 ± 0.15 | **4.17 ± 0.23 (med: 4.10)** | **-75.6% (< 4.3ms DoD 達成)** |
| **Tail-Recursive Loop (10M)** | 3.54 ± 0.24 | 3.41 ± 0.18 | 3.32 ± 0.14 | 3.33 ± 0.20 | **1.75 ± 0.16 (med: 1.68)** | **-50.6% (< 2.0ms DoD 達成)** |
| **Ackermann (ack 3 7)** | 5.89 ± 0.78 | 4.03 ± 0.31 | 4.17 ± 0.64 | 2.95 ± 0.25 | **2.92 ± 0.29 (med: 2.81)** | **-50.4% (< 5.1ms DoD 達成)** |
| **Higher-Order Closure (1M)** | 5.22 ± 2.25 | 4.88 ± 0.42 | 4.33 ± 0.67 | 3.01 ± 0.50 | **2.99 ± 0.21 (med: 2.99)** | **-42.7%** |
| **List Alloc & Traverse (100k)** | 2.74 ± 1.12 | 2.12 ± 0.25 | 1.75 ± 0.21 | 1.45 ± 0.21 | **2.17 ± 0.61 (med: 1.97)** | **-20.8%** |
| **Vector Indexing & Traverse (100k)** | 1.95 ± 0.57 | 1.52 ± 0.19 | 1.17 ± 0.06 | 0.99 ± 0.03 | **0.99 ± 0.11 (med: 0.96)** | **-49.2%** |

---

## 3. バイナリフットプリントと自己完結性（Binary Footprint & Self-Containment）

| ワークロード | x86-64 Native (Bytes) | Proteus C -O2 (Bytes) | Pure C -O2 (Bytes) | libc 依存 | リンカ構成 |
|---|---|---|---|:---:|---|
| **Fibonacci (fib 30)** | 20,160 B | 17,192 B | 16,048 B | **なし (Freestanding)** | `ld -m elf_x86_64 -static` |
| **Tail-Recursive Loop (10M)** | 19,968 B | 17,120 B | 16,016 B | **なし (Freestanding)** | `ld -m elf_x86_64 -static` |
| **Ackermann (ack 3 7)** | 20,096 B | 17,232 B | 16,048 B | **なし (Freestanding)** | `ld -m elf_x86_64 -static` |
| **Higher-Order Closure (1M)** | 20,032 B | 21,920 B | 16,024 B | **なし (Freestanding)** | `ld -m elf_x86_64 -static` |
| **List Alloc & Traverse (100k)** | 20,096 B | 21,880 B | 16,104 B | **なし (Freestanding)** | `ld -m elf_x86_64 -static` |
| **Vector Indexing & Traverse (100k)** | 20,176 B | 22,016 B | 16,104 B | **なし (Freestanding)** | `ld -m elf_x86_64 -static` |

---

## 4. ハードウェア性能カウンタ（Hardware Performance Counters via Linux perf）

| ワークロード | x86-64 IPC | x86-64 Branch Miss % | x86-64 Cache Miss % | Proteus C IPC | Pure C IPC |
|---|---|---|---|---|---|
| **Fibonacci (fib 30)** | 2.68 | 0.03% | 58.55% | 1.90 | 4.06 |
| **Tail-Recursive Loop (10M)** | 3.31 | 0.12% | 30.34% | 0.67 | 0.56 |
| **Ackermann (ack 3 7)** | 1.05 | 14.21% | 58.03% | 1.13 | 1.82 |
| **Higher-Order Closure (1M)** | 3.12 | 0.03% | 64.91% | 2.16 | 0.75 |
| **List Alloc & Traverse (100k)** | 1.46 | 0.11% | 75.14% | 1.22 | 0.94 |
| **Vector Indexing & Traverse (100k)** | 2.95 | 0.12% | 78.57% | 1.78 | 0.98 |

---

## 5. 実行時メモリ割当＆GC統計（Runtime Memory Allocation & GC Profile）

| ワークロード | 累積ヒープ割当量 | 生存コピー量 | GC 停止時間 (ms) | GC 回収回数 | 備考 |
|---|---|---|---|:---:|---|
| **Fibonacci (fib 30)** | 0 bytes | 0 bytes | 0 ms (0% of total) | 0) | バンプポインタ直結割当 |
| **Tail-Recursive Loop (10M)** | 0 bytes | 0 bytes | 0 ms (0% of total) | 0) | バンプポインタ直結割当 |
| **Ackermann (ack 3 7)** | 0 bytes | 0 bytes | 0 ms (0% of total) | 0) | バンプポインタ直結割当 |
| **Higher-Order Closure (1M)** | 24 bytes | 0 bytes | 0 ms (0% of total) | 0) | バンプポインタ直結割当 |
| **List Alloc & Traverse (100k)** | 2400000 bytes | 0 bytes | 0 ms (0% of total) | 0) | バンプポインタ直結割当 |
| **Vector Indexing & Traverse (100k)** | 800064 bytes | 0 bytes | 0 ms (0% of total) | 0) | バンプポインタ直結割当 |

---

## 7. Mermaid 可視化図表（Mermaid Visualizations）

### (1) 対 Pure C 相対実行速度比率（倍率: 1.0x が Pure C と同等）
```mermaid
graph LR
    subgraph "Execution Time Ratio (Lower is Faster, Pure C = 1.0x)"
        fib_30["Fibonacci (fib 30): 2.30x"]
        loop_10m["Tail-Recursive Loop (10M): 3.67x"]
        ack_3_7["Ackermann (ack 3 7): 2.98x"]
        closure_1m["Higher-Order Closure (1M): 6.39x"]
        list_100k["List Alloc & Traverse (100k): 1.90x"]
        vector_100k["Vector Indexing & Traverse (100k): 1.25x"]
    end
```

### (2) x86-64 ネイティブの IPC (Instructions Per Cycle) 特性
```mermaid
graph TD
    subgraph "CPU Pipeline Efficiency (IPC)"
        fib_30_ipc["Fibonacci (fib 30): 2.68 IPC"]
        loop_10m_ipc["Tail-Recursive Loop (10M): 3.31 IPC"]
        ack_3_7_ipc["Ackermann (ack 3 7): 1.05 IPC"]
        closure_1m_ipc["Higher-Order Closure (1M): 3.12 IPC"]
        list_100k_ipc["List Alloc & Traverse (100k): 1.46 IPC"]
        vector_100k_ipc["Vector Indexing & Traverse (100k): 2.95 IPC"]
    end
```

---

## 8. 次期最適化施策における改善目標（Optimization Roadmap）

| Issue ID | 最適化対象 | ボトルネック分析 | 目標性能向上 |
|:---:|---|---|:---:|
| **#618** | S-RTyper（Pass 090）アンボックス特化 | `fib 30`, `loop 10m` におけるタグ付け (`salq $3`, `orq $1`) および型タグ判定の完全撲滅 | **2.0x〜3.0x 高速化** (Pure C と完全同等の 1.0x 到達) |
| **#578** | スタック配置最適化 | `closure 1M` における非エスケープクロージャ・フレームのスタック化 | **1.5x 高速化** / ヒープ割当 0 B |
| **#547** | バックエンド末尾ループ回転・アンローリング | ループジャンプ先のアライメントおよびレジスタシャッフル最小化 | **1.3x 高速化** |

---

## 9. 最新計測更新（2026-11-29 Step 1 & Step 2 完了時点 / `#982`・`#984`・`#985`・`#986`・`#987`）

- **Measurement Timestamp**: `2026-11-29T08:18:16.550745+00:00`
- **Compiler Engine**: `bin/proteus-boot` / `bin/proteus-cc` (`Linux 6.18.58.1-microsoft-standard-WSL2 x86_64`, `i7-1165G7`, `GCC 13.3`)

### (1) Scheme 6 標準ベンチマーク（`30 反復 + 5 Warmup`）

| ワークロード | x86-64 Native (ms) | Proteus C `-O2` (ms) | Pure C `-O2` (ms) | Chez Scheme (ms) | Gauche (ms) | 対 Pure C 比率 | x86 / Pure C バイナリサイズ |
| :--- | ---: | ---: | ---: | ---: | ---: | :---: | :---: |
| **Fibonacci (`fib 30`)** | **1.77 ± 0.12** (med: 1.74) | 2.12 ± 0.09 | 1.99 ± 0.25 | 49.96 ± 1.18 | 83.83 ± 7.97 | **0.89x** | **11,400 B** / 16,048 B (**0.71x**) |
| **Tail-Recursive Loop (10M)** | **0.33 ± 0.04** (med: 0.33) | 0.55 ± 0.05 | 0.49 ± 0.03 | 65.37 ± 2.93 | 204.64 ± 12.32 | **0.68x** | **11,400 B** / 16,016 B (**0.71x**) |
| **Ackermann (`ack 3 7`)** | **0.33 ± 0.05** (med: 0.32) | 0.57 ± 0.09 | 0.98 ± 0.05 | 50.21 ± 0.96 | 61.16 ± 0.83 | **0.34x** | **11,400 B** / 16,048 B (**0.71x**) |
| **Higher-Order Closure (1M)** | 0.58 ± 1.27 (med: 0.34) | 0.60 ± 0.19 | 0.50 ± 0.05 | 50.61 ± 1.49 | 60.47 ± 0.76 | **1.16x** *(med: 0.71x)* | **11,408 B** / 16,024 B (**0.71x**) |
| **List Alloc & Traverse (100k)** | 1.46 ± 0.18 (med: 1.44) | 1.69 ± 0.14 | 1.24 ± 0.19 | 50.21 ± 2.60 | 45.35 ± 0.73 | **1.18x** | **12,456 B** / 16,104 B (**0.77x**) |
| **Vector Indexing & Traverse (100k)** | 1.04 ± 0.20 (med: 0.98) | 2.63 ± 1.60 | 0.82 ± 0.09 | 49.83 ± 2.37 | 45.03 ± 0.82 | **1.27x** | **12,512 B** / 16,104 B (**0.78x**) |

### (2) C99 / Lua 5.4.7 コードサイズ ＆ 実行性能実測（Step 2 完了時点）

- **Lua 5.4.7 33 TU `.o` 合算 (`size -B` `.text`)**: **`233,383 B`**（`readelf -SW` 純粋 `.text = 221,996 B`, `.rodata = 11,387 B`）
  - Phase baseline `398,477 B` 比 **-41.4% (`-165,094 B`)**、GCC `-O2` 33 TU（`245,201 B`）比 **-4.8% (`-11,818 B`)**、従来 `lua_gcc` 基準（`267,873 B`）比 **-12.9%** となり GCC `-O2` を撃破。
- **完全静的リンク ELF (`lua_proteus`, musl 220 メンバ + Pass 144 Section GC)**: **`392,208 B`**（`667,592 B` 比 **-41.2% / -275,384 B**; 動的リンク版 `lua_gcc = 313,904 B` 比 `1.25x`）。
- **Lua 実行性能 / ビルド速度**: `all.lua` **0.950 s**（1.86x GCC）、`big.lua` **0.235 s**（2.25x GCC）、`proteus-cc JOBS=4` ビルド **4.79 s**（詳細推移は [ref_benchmarks.md](../docs/ref_benchmarks.md) 及び [lua_547_build_phase_profile.md](../docs/benchmarks/lua_547_build_phase_profile.md) 参照）。

---

## 10. Step 3 完了時再計測（2026-11-30 / Issues #983・#973・#976）

- **Measurement Timestamp**: `2026-11-30` (`benchmark_c_vs_x86.py --iterations 30 --warmup 5 --include-schemes`, `test_lua_selfhost_e2e.sh`, `profile_lua_build.py`)
- **Compiler Engine**: `bin/proteus-boot` / `bin/proteus-cc` (`Linux 6.18.58.1-microsoft-standard-WSL2 x86_64`, `i7-1165G7`, `GCC 13`)

### (1) Scheme 6 標準ベンチマーク（`30 反復 + 5 Warmup`）

| ワークロード | x86-64 Native (ms) | Proteus C `-O2` (ms) | Pure C `-O2` (ms) | Chez Scheme (ms) | Gauche (ms) | 対 Pure C 比率 | x86 / Pure C バイナリサイズ |
| :--- | ---: | ---: | ---: | ---: | ---: | :---: | :---: |
| **Fibonacci (`fib 30`)** | **1.84 ± 0.22** (med: 1.79) | 2.14 ± 0.16 | 1.89 ± 0.26 | 49.16 ± 1.94 | 77.16 ± 4.29 | **0.97x** | **11,400 B** / 16,048 B (**0.71x**) |
| **Tail-Recursive Loop (10M)** | **0.35 ± 0.05** (med: 0.34) | 0.56 ± 0.09 | 0.53 ± 0.06 | 65.35 ± 5.92 | 194.52 ± 22.09 | **0.65x** | **11,400 B** / 16,016 B (**0.71x**) |
| **Ackermann (`ack 3 7`)** | **0.35 ± 0.05** (med: 0.33) | 0.91 ± 1.02 | 1.00 ± 0.09 | 48.34 ± 2.78 | 75.21 ± 14.95 | **0.34x** | **11,400 B** / 16,048 B (**0.71x**) |
| **Higher-Order Closure (1M)** | **0.38 ± 0.06** (med: 0.37) | 0.54 ± 0.07 | 0.56 ± 0.07 | 50.50 ± 4.37 | 59.18 ± 3.23 | **0.67x** | **11,408 B** / 16,024 B (**0.71x**) |
| **List Alloc & Traverse (100k)** | **1.35 ± 0.17** (med: 1.31) | 1.88 ± 0.31 | 1.33 ± 0.15 | 45.77 ± 1.36 | 44.98 ± 1.96 | **1.02x** | **12,456 B** / 16,104 B (**0.77x**) |
| **Vector Indexing & Traverse (100k)** | **0.93 ± 0.10** (med: 0.91) | 1.36 ± 0.17 | 0.83 ± 0.06 | 45.95 ± 0.79 | 42.34 ± 0.85 | **1.12x** | **12,512 B** / 16,104 B (**0.78x**) |

### (2) C99 / Lua 5.4.7 コードサイズ ＆ 実行性能実測（Step 3 完了時点）

- **Lua 5.4.7 33 TU `.o` 合算 (`size -B` `.text`)**: **`227,934 B`**（純粋 `.text = 216,547 B`, `.rodata = 11,387 B`）
  - Step 2（`233,383 B`）比 **-5,449 B (-2.3%)**、`#928–#981` 基準（`398,477 B`）比 **-42.8% (`-170,543 B`)**、GCC `-O2` 33 `.o`（`245,201 B`）比 **-7.0%**、従来 `lua_gcc`（`267,873 B`）比 **-14.9%**。
- **`%rsp` 命令数 / ストア数（33 TU `.o`）**: **`12,283` 命令 / `4,470` ストア**（`#928–#981`: `21,222` / `6,489` → **`-42.1%` / `-31.1%`**、Step 2: `13,510` / `5,448` → **`-9.1%` / `-18.0%`**）。
- **完全静的リンク ELF (`lua_proteus`, musl 220 メンバ込)**: **`388,112 B`**（Step 2 `392,208 B` 比 **-4,096 B**、`667,592 B` 比 **-41.9%**）。
- **Lua 実行性能 / ビルド速度**: `all.lua` **0.900 s**（1.96x GCC）、`big.lua` **0.247 s**（2.37x GCC）、`fib_recursion` **0.1407 s**（1.67x）、`vm_arith_loop` **0.1699 s**（1.83x）、`string_pattern_pack` **0.2266 s**（2.15x）、`proteus-cc JOBS=1` **6.94 s** / `JOBS=4` **5.13 s**（詳細推移は [ref_benchmarks.md](../docs/ref_benchmarks.md) 及び [lua_547_build_phase_profile.md](../docs/benchmarks/lua_547_build_phase_profile.md) 参照）。


---

## 11. Step 3 最終再計測（2026-12-01 / Issues #983・#973・#976、スタック圧縮・ABI 引数マスク修正後）

- **Measurement Timestamp**: `2026-12-01`（`test_lua_selfhost_e2e.sh`、`profile_lua_build.py --runs 3 --gosh-runs 1`、`benchmark_c_vs_x86.py --iterations 30 --warmup 5 --include-schemes`）
- 本節は §10 以降の追加修正（`lir-color-stack-slots`、C99 呼び出し引数マスクの ABI 修正、Scheme LIR 側の C99 専用最適化の無効化）を反映した実測値です。§10 の値は修正前の履歴として残します。

### (1) C99 / Lua 5.4.7 静的指標（33 TU）

| 指標 | Proteus `-O2` | GCC 13 `-O2 -c`（同 33 TU） | 備考 |
| :--- | ---: | ---: | :--- |
| `size -B` `.text` 合算 | 227,623 B | 235,900 B | Proteus が -3.5% |
| 純粋 `.text` セクション合算 | 216,236 B | 183,482 B | Proteus が +17.9%（GCC の方が小さい） |
| `.rodata` 合算 | 11,387 B | 6,239 B | — |
| `%rsp` 相対命令数 | 11,559 | — | 基線 21,222 から **-45.5%** |
| `%rsp` ストア数 | 3,932 | — | 基線 6,489 から **-39.4%** |
| `lua_proteus` ELF サイズ | 388,112 B | `lua_gcc` 313,904 B | 1.24x |

- `%rsp` 最多 TU: `lvm.o` 1,336、`lparser.o` 1,059、`lcode.o` 1,053、`lstrlib.o` 1,047、`lapi.o` 715。
- `luaV_execute` のフレームは 1,736 B から 600 B へ縮小（`lvm.c` 単体のドライラン計測。ABI 引数マスク修正後の再計測値は未取得）。
- **目標未達**: `%rsp` 命令の 80% 削減（実測 -45.5%）、および純粋 `.text` での GCC 超えは達成していません。

### (2) Lua 実行性能（`lua_gcc` 対 `lua_proteus`）

| ワークロード | `lua_gcc` (s) | `lua_proteus` (s) | 比率 |
| :--- | ---: | ---: | ---: |
| `all.lua` | 0.440 | 0.790 | 1.80x |
| `big.lua` | 0.106 | 0.231 | 2.18x |
| `vm_arith_loop` | 0.1047 | 0.1372 | 1.31x |
| `fib_recursion` | 0.0846 | 0.1268 | 1.50x |
| `table_hash_array` | 0.1364 | 0.1527 | 1.12x |
| `string_pattern_pack` | 0.1062 | 0.2301 | 2.17x |
| `coroutine_gc_churn` | 0.0253 | 0.0863 | 3.41x |

- **実行速度で GCC を上回る目標は未達**（全ワークロードで GCC が速い）。
- 出典は `build/lua_perf_comparison.md`（`test_lua_selfhost_e2e.sh` の出力）です。

### (3) Scheme 6 標準ベンチマーク（`benchmark_c_vs_x86.py`、x86-64 Native 対 Pure C `-O2`）

| ワークロード | x86-64 Native (ms) | Proteus C `-O2` (ms) | Pure C `-O2` (ms) | x86 / Pure C |
| :--- | ---: | ---: | ---: | :---: |
| Fibonacci (`fib 30`) | 1.81 | 2.31 | 2.05 | 0.88x |
| Tail-Recursive Loop (10M) | 0.31 | 0.67 | 0.51 | 0.62x |
| Ackermann (`ack 3 7`) | 0.35 | 0.60 | 1.06 | 0.33x |
| Higher-Order Closure (1M) | 0.37 | 0.54 | 0.55 | 0.68x |
| List Alloc & Traverse (100k) | 1.48 | 1.84 | 1.25 | 1.19x |
| Vector Indexing & Traverse (100k) | 0.95 | 1.43 | 0.86 | 1.09x |

- ビルド時間の詳細は [lua_547_build_phase_profile.md](../docs/benchmarks/lua_547_build_phase_profile.md)（`profile_lua_build.py` が自動生成）を参照してください。

---

## 12. Issues #988・#989 完了後再計測（2026-12-01 / 明示的 ABI 引数マスク ＆ Scheme WB 契約恒久化）

- **Measurement Timestamp**: `2026-12-01T12:13:35Z`（`PROTEUS_CC_BIN=bin/proteus-cc bash proteus/tests/test_compile_lua.sh`、`test_lua_selfhost_e2e.sh`、`test_c99_bounds_sanitizer.sh`、`test_proteus_cc_native`、`profile_lua_build.py --runs 3 --gosh-runs 1`）
- 本節は Issue `#988`（5 オペランド `abi_info` 明示化と `def-since-reset` 撤廃）および Issue `#989`（`nanopass_meta.scm` での `%store`/`%atomic-cas!`/`%managed-write-barrier` clobber 契約恒久化）実装後の実測値です。§11 の値は `#988/#989` 導入前（`add0f188d`）の履歴として残します。

### (1) C99 / Lua 5.4.7 静的指標（33 TU `.o` & 静的 ELF）

| 指標 | `#988/#989` 後 Proteus `-O2` | `#988/#989` 前（§11） | GCC 13 `-O2 -c`（同 33 TU） | 備考 |
| :--- | ---: | ---: | ---: | :--- |
| `size -B` `.text` 合算 | **224,729 B** | 227,623 B | 235,900 B | Proteus が **-4.7% (-11,171 B)**、前比 `-2,894 B` |
| 純粋 `.text` セクション合算 (`readelf -SW`) | **213,342 B** (`208.3 KB`) | 216,236 B | 183,482 B | Proteus が +16.3%（[Issue #991](../docs/issues/closed/0500-0999/991-beat-gcc-pure-text-code-size-on-lua-33-tu.md) で達成） |
| `.rodata` 合算 (`readelf -SW`) | **11,387 B** | 11,387 B | 6,239 B | `.data = 4,952 B`, `.bss = 16 B` |
| 総機械語命令数 (`objdump -d`) | **55,501** | 56,408 *(§10)* | 50,180 | `sub/add rsp = 1,922`, `movsxd = 3,725`, `nop = 0` |
| `%rsp` 参照命令数（`objdump -d` `%rsp` 全出現） | **11,406** | 11,559 | — | 基線 `21,222` から **-46.3%**、`lvm.o` `1,336 → 1,196` |
| ├ `(%rsp` メモリ参照命令 / `mov` ストア | **9,471** / **4,286** | — / 3,932 | — | Issue [#990](../docs/issues/closed/0500-0999/990-reduce-c99-rsp-accesses-by-80-percent-via-global-ssa-and-xmm-regalloc.md) で 80% 削減達成 |
| `luaV_execute` スタックフレーム / `(%rsp` 参照 | **600 B** / **758** | 600 B *(未再計測)* | — | 修正後も `sub $0x258,%rsp` を維持検証 |
| `lua_proteus` 静的 ELF サイズ（`musl` 込） | **384,016 B** | 388,112 B | `lua_gcc` 313,904 B *(動的)* | 前比 **-4,096 B**、対 `lua_gcc` **1.22x** |

- **`%rsp` 参照上位 TU (`objdump -d` `%rsp` 出現数)**: `lvm.o` `1,196`（`(%rsp` `1,136`）、`lparser.o` `1,058`（`888`）、`lcode.o` `1,053`（`874`）、`lstrlib.o` `1,043`（`907`）、`lapi.o` `714`（`571`）、`lauxlib.o` `651`（`518`）。

### (2) Lua 実行性能 ＆ ビルド性能（`build/lua_perf_comparison.md` / `lua_547_build_phase_profile.md`）

| ワークロード | `lua_gcc` (s) | `lua_proteus` (s) | 比率 (`Proteus / GCC`) | チェックサム / 補足 |
| :--- | ---: | ---: | :---: | :--- |
| **Official `all.lua` (`_U=true`, 26 モジュール)** | 0.590 s | 0.910 s | **1.54x** | PASS (`final OK !!!`)；5回中央値: `0.546 s` vs `1.051 s` |
| **Heavy `big.lua` (非 soft)** | 0.133 s | 0.319 s | **2.40x** | PASS；5回中央値: `0.1141 s` vs `0.3678 s` |
| **`vm_arith_loop`** | 0.1094 s | 0.1640 s | **1.50x** | Exact Match (`37491572188592:625001.50`) |
| **`fib_recursion`** | 0.0907 s | 0.1510 s | **1.66x** | Exact Match (`1346269`) |
| **`table_hash_array`** | 0.0918 s | 0.1687 s | **1.84x** | Exact Match (`67500300000`) |
| **`string_pattern_pack`** | 0.1362 s | 0.2561 s | **1.88x** | Exact Match (`16250125000`) |
| **`coroutine_gc_churn`** | 0.0400 s | 0.1000 s | **2.50x** | Exact Match (`40000600000`) |

- **Lua 5.4.7 33 TU ビルド時間（`profile_lua_build.py --runs 3 --gosh-runs 1`）**: `proteus-cc JOBS=1` 中央値 **`9,322.81 ms`**、`proteus-cc JOBS=4` **`4,925.69 ms`** vs `gosh JOBS=4` **`61,590.85 ms`**（**12.50x 高速化**、`PROFILE_PHASES=0/1` 34/34 SHA-256 一致）。
- ビルド内訳の詳細は [lua_547_build_phase_profile.md](../docs/benchmarks/lua_547_build_phase_profile.md)、完了 Issue は Closed Issue [#990](../docs/issues/closed/0500-0999/990-reduce-c99-rsp-accesses-by-80-percent-via-global-ssa-and-xmm-regalloc.md) / [#991](../docs/issues/closed/0500-0999/991-beat-gcc-pure-text-code-size-on-lua-33-tu.md) / [#992](../docs/issues/closed/0500-0999/992-beat-gcc-execution-speed-on-lua-547-workloads.md) / [#998](../docs/issues/closed/0500-0999/998-reduce-proteus-compiler-bootstrap-memory-footprint.md) / [#1005](../docs/issues/closed/1000-1499/1005-beat-gcc-o2-across-all-lua-547-workloads.md) を参照。

---

## 13. Issue #990 完了後再計測（2026-12-02 / Global SSA Interval Coloring・XMM 昇格・Typed/Narrowing Forwarding・push/pop）

- **Measurement Timestamp**: `2026-12-02T00:05Z` (`REBUILD_MUSL=1 PROTEUS_CC_BIN=bin/proteus-cc make compile_musl compile_lua test_lua_e2e`)
- 本節は [Issue #990](../docs/issues/closed/0500-0999/990-reduce-c99-rsp-accesses-by-80-percent-via-global-ssa-and-xmm-regalloc.md) 完了後の実測値です（§12 の `#988/#989` 完了時比較基準と併せて保存）。

### (1) C99 / Lua 5.4.7 静的指標（33 TU `.o` & 静的 ELF）

| 指標 | `#990` 後 Proteus `-O2` | `#990` 前（§12） | GCC 13 `-O2 -c`（同 33 TU） | 備考 |
| :--- | ---: | ---: | ---: | :--- |
| `size -B` `.text` 合算 | **201,597 B** | 224,729 B | 235,900 B | GCC 比 **-14.5% (`-34,303 B`)**、前比 `-23,132 B` |
| 純粋 `.text` セクション合算 (`readelf -SW`) | **190,210 B** (`185.8 KB`) | 213,342 B | 183,482 B | GCC 比 +3.7%（前比 **-23,132 B / -10.8%**） |
| `.rodata` 合算 (`readelf -SW`) | **11,387 B** | 11,387 B | 6,239 B | `.data = 4,952 B`, `.bss = 16 B` |
| 総機械語命令数 (`objdump -d`) | **55,439** | 55,501 | 50,180 | `sub/add rsp = 576`（前比 `-1,346`） |
| **`%rsp` 参照命令数（`objdump -d` `%rsp` 全出現）** | **3,849** | 11,406 | — | 基線 `21,222` から **-81.9% (`-17,373`, 目標 `<= 4,244` 達成)** |
| ├ 内訳（`mem / arith`） | **3,162 / 687** | 9,471 / 1,935 | — | `load=1,382`, `store=1,048`, `lea=475`, `xmm=257` |
| `luaV_execute` スタックフレーム / `%rsp` 参照 | **600 B** / **699** | 600 B / 758 | — | `sub $0x258,%rsp`、関数内 6 callee-saved 活用 |
| `lua_proteus` 静的 ELF サイズ（`musl` 込） | **347,152 B** | 384,016 B | `lua_gcc` 313,904 B *(動的)* | 前比 **-36,864 B**、対 `lua_gcc` **1.11x** |

- **`%rsp` 参照上位 TU (`objdump -d` `%rsp` 出現数)**: `lvm.o` `885`（`(%rsp` `851`）、`lstrlib.o` `477`（`420`）、`lcode.o` `429`（`341`）、`lparser.o` `295`（`207`）、`lapi.o` `177`（`139`）、`lauxlib.o` `173`（`127`）。

### (2) Lua 実行性能（`build/lua_perf_comparison.md`）

| ワークロード | `lua_gcc` (s) | `lua_proteus` (s) | 比率 (`Proteus / GCC`) | チェックサム / 補足 |
| :--- | ---: | ---: | :---: | :--- |
| **Official `all.lua` (`_U=true`, 26 モジュール)** | 0.460 s | 0.780 s | **1.70x** | PASS (`final OK !!!` / 171 checkpoints)；`cstack.lua` **1.41x**, `sort.lua` **1.49x**, `locals.lua` **1.63x** |
| **Heavy `big.lua` (非 soft)** | 0.104 s | 0.228 s | **2.20x** | PASS |
| **`vm_arith_loop`** | 0.0881 s | 0.1381 s | **1.57x** | Exact Match (`37491572188592:625001.50`) |
| **`fib_recursion`** | 0.0775 s | 0.1633 s | **2.11x** | Exact Match (`1346269`) |
| **`table_hash_array`** | 0.0802 s | 0.1428 s | **1.78x** | Exact Match (`67500300000`) |
| **`string_pattern_pack`** | 0.1022 s | 0.2118 s | **2.07x** | Exact Match (`16250125000`) |
| **`coroutine_gc_churn`** | 0.0278 s | 0.0875 s | **3.15x** | Exact Match (`40000600000`) |

---

## 14. Issue #991 完了後再計測（2026-12-02 / Lua 33 TU 純粋 `.text` GCC `-O2` 撃破・命令圧縮）

- **Measurement Timestamp**: `2026-12-02T04:11:54Z` (`make bootstrap proteus-cc && REBUILD_MUSL=1 PROTEUS_CC_BIN=bin/proteus-cc make compile_musl compile_lua test_lua_e2e`)
- 本節は [Issue #991](../docs/issues/closed/0500-0999/991-beat-gcc-pure-text-code-size-on-lua-33-tu.md)（`disp8` ホットスロット優先配置、callee-saved 符号拡張保持、同型 `< 64`-bit キャスト省略、`%rbp` 優先彩色、アキュムレータ imm32 短縮符号化、`140c` 重なり幅対応＆リーフ `push`/`pop`、`jcc` 反転、`mov -1 -> or -1`、`add/sub +-1 -> inc/dec`、`movsxd`/`movzx`/`setcc` 融合、内部ラベル整理 ＆ フレームレス TCO）完了後の最終実測値です。

### (1) C99 / Lua 5.4.7 静的指標（33 TU `.o` & 静的 ELF）

| 指標 | `#991` 後 Proteus `-O2` | `#990` 完了時（§13） | GCC 13 `-O2 -c`（同 33 TU） | 備考 |
| :--- | ---: | ---: | ---: | :--- |
| **`readelf -SW` 純粋 `.text` 合算** | **183,288 B** (`179.0 KB`) | 190,210 B | 183,482 B *(直接比較 183,322 B)* | **GCC 比 `-194 B` / `-34 B`（目標 `< 183,482 B` 撃破）**、前比 **`-6,922 B (-3.64%)`** |
| `size -B` `.text` 合算 | **194,675 B** | 201,597 B | 235,900 B | GCC 比 **-17.5% (`-41,225 B`)**、前比 `-6,922 B` |
| `.rodata` / `.data` / `.bss` (`readelf -SW`) | **11,387 B** / **4,952 B** / **16 B** | 11,387 B / 4,952 B / 16 B | 6,239 B (`.rodata`) | セクションデータ肥大化ゼロ |
| 総機械語命令数 (`objdump -d`) | **54,161** | 55,439 | 50,180 | 前比 **`-1,278` 命令**、`movsxd` **`3,751 → 2,881 (-870)`** |
| `%rsp` 参照命令数（`objdump -d` `%rsp` 全出現） | **3,474** | 3,849 | — | 基線 `21,222` から **-83.6%**、`[rsp` メモリ参照 **`2,786`** |
| `luaV_execute` スタックフレーム | **600 B** | 600 B | — | `sub $0x258,%rsp` + 6 callee-saved `push` (`rbx/r12/rbp/r13/r14/r15`) |
| `lua_proteus` 静的 ELF サイズ（`musl` 込） | **338,960 B** | 347,152 B | `lua_gcc` 313,904 B *(動的)* | 前比 **`-8,192 B`**、対 `lua_gcc` **`1.08x`** |

### (2) Lua 実行性能（`build/lua_perf_comparison.md`）

| ワークロード | `lua_gcc` (s) | `lua_proteus` (s) | 比率 (`Proteus / GCC`) | チェックサム / 補足 |
| :--- | ---: | ---: | :---: | :--- |
| **Official `all.lua` (`_U=true`, 26 モジュール)** | 0.870 s | 1.250 s | **1.44x** | PASS (`final OK !!!` / 171 checkpoints)；`sort.lua` **0.87x**, `errors.lua` **0.84x**, `cstack.lua` **1.39x**, `db.lua` **1.42x** |
| **Heavy `big.lua` (非 soft)** | 0.200 s | 0.495 s | **2.48x** | PASS |
| **`vm_arith_loop`** | 0.1227 s | 0.2606 s | **2.12x** | Exact Match (`37491572188592:625001.50`) |
| **`fib_recursion`** | 0.1317 s | 0.2530 s | **1.92x** | Exact Match (`1346269`) |
| **`table_hash_array`** | 0.1169 s | 0.3083 s | **2.64x** | Exact Match (`67500300000`) |
| **`string_pattern_pack`** | 0.1531 s | 0.2673 s | **1.75x** | Exact Match (`16250125000`) |
| **`coroutine_gc_churn`** | 0.0444 s | 0.1371 s | **3.09x** | Exact Match (`40000600000`) |

- 実行速度での GCC `-O2` 撃破マイルストーン（安定版）は [Issue #992 (Closed)](../docs/issues/closed/0500-0999/992-beat-gcc-execution-speed-on-lua-547-workloads.md)、全 7 ワークロード GCC `-O2` 全面撃破は [Issue #1005 (Closed)](../docs/issues/closed/1000-1499/1005-beat-gcc-o2-across-all-lua-547-workloads.md)、コンパイラ本体メモリ削減は [Issue #998 (Closed)](../docs/issues/closed/0500-0999/998-reduce-proteus-compiler-bootstrap-memory-footprint.md) を参照。

---

## 15. Issue #998 完了後再計測（2026-12-02 / セルフホストコンパイラ省メモリ化 ＆ GC 物理回収）

- **Measurement Timestamp**: `2026-12-02T07:50:38Z`（`stage2-modular --time-passes`、`PROTEUS_CC_BIN=bin/proteus-cc bash tests/test_compile_lua.sh`、クリーン `-j4` `make bootstrap_modular`、`test_proteus_cc_native`、`make test`）
- 本節は [Issue #998](../docs/issues/closed/0500-0999/998-reduce-proteus-compiler-bootstrap-memory-footprint.md)（`133e/f` ビットセット生存解析・`pm-run-lir-core/frontend-dirty-fixpoint` シンボルセンチネル有効化・`050_cp0`/`060_lvn`/`080_annotator`/`100_contify` Copy-on-Change ＆ハッシュ化・x86-64 GC ランタイム 14 GPR 退避＋Remset 4096 超過フォールバック＋Major GC＋`sys_madvise(MADV_DONTNEED)`・`gc-reclaim-if-over! 128` 段階回収）完了後の最終実測値です。

### (1) セルフホストコンパイラ 単体モジュール別 MaxRSS / Heap / Wall 比較

| モジュール (`build/*_in.scm`) | 変更前 MaxRSS (`proteus-boot`) | 変更後 MaxRSS (`stage2-modular`) | 削減率 | 変更前 Heap | 変更後 Heap | 変更前 Wall | 変更後 Wall |
| :--- | ---: | ---: | :---: | ---: | ---: | ---: | ---: |
| `backend_passes` | 6,883 MB | **827.0 MB** (`846,864 KB`) | **-87.7%** | 6,848 MB | **3,186 MB** (`3,185,630 KB`) | 25.20 s | **11.42 s** (-54.7%) |
| `frontend_passes` | 6,074 MB | **805.7 MB** (`825,008 KB`) | **-86.4%** | 6,053 MB | **2,980 MB** (`2,980,332 KB`) | 30.81 s | **11.53 s** (-62.6%) |
| `lir_passes` | 4,867 MB | **801.8 MB** (`821,040 KB`) | **-83.1%** | 4,838 MB | **2,516 MB** (`2,515,566 KB`) | 17.35 s | **7.51 s** (-56.7%) |
| `compiler_base` | 4,715 MB | **1,005.9 MB** (`1,030,096 KB`) | **-78.2%** | 4,678 MB | **3,314 MB** (`3,313,585 KB`) | 17.16 s | **10.14 s** (-40.9%) |

### (2) `bin/proteus-cc`（Lua 5.4.7 33 TU）＆ 並列 3-Stage ブートストラップ実測

| ワークロード | 変更前 | 変更後 | 削減・改善 | 検証結果 |
| :--- | ---: | ---: | :---: | :--- |
| **クリーン `-j4` 3-Stage モジュラーブートストラップ** (`bootstrap_modular`) | 4 並列不可 (`MEM_PER_JOB=7000 MB`, 12 GB 環境 `-j1`) | **Wall = 67.34 s** / 単体ピーク **1,007.3 MB** (`1,031,520 KB`, **`-j4` 並列**) | **約 7× 省メモリ + 4 並列安全完走** | Stage 2 == Stage 3 全 5 モジュール完全一致 |
| **`bin/proteus-cc` Lua 5.4.7 33 TU コンパイル** (`test_compile_lua.sh`) | 1,757 MB (`PROTEUS_CC_MEM_PER_JOB=3000 MB`) | **839.4 MB** (`859,512 KB`, `Wall = 10.68 s`, `MEM_PER_JOB=1200 MB`) | **-52.3%** (`< 1.0 GB` 達成) | 33/33 `.o` & ELF `100% SHA-256` 一致・11/11 smoke・`test_lua_e2e` 171/171 PASS |
| **`test_proteus_cc_native` ベンチマーク** (`FUZZ=500` / Lua 33 TU) | — | **4.619 s** (対 `gosh` 24.04×) / **4.549 s** (対 `gosh` 13.22×) | **13.22×–24.04× 高速** | `ALL Issue #932 Native AOT Driver Checks PASSED` |

---

## 16. Issue #992 完了後再計測（2026-12-05 / 安定版リリース・Phase 79 7回逐次中央値 ＆ E2E 検証）

- **Measurement Timestamp**: `2026-12-05`
- 本節は Closed Issue [#992](../docs/issues/closed/0500-0999/992-beat-gcc-execution-speed-on-lua-547-workloads.md)（Intra-TU 静的インライン展開拡大・Call-spanning 安全区間彩色・純 Scheme [c99_fast_rt.scm](../src/runtime/c99_fast_rt.scm) 0-push リーフアロケータ化、`call` 前 `rax` 死滅解析・TCO 無フレーム化・`shl+add -> lea` 融合・LIR/x86 Peephole ＆ 安定化修正）完了後の正典実測値です。

### (1) Phase 79 Lua 5.4.7 実行速度ベンチマーク（1-Warmup + 7-Run 逐次中央値, `os.clock()` / Wall）

| ワークロード | `lua_gcc` (GCC 13.3 `-O2`) | `lua_proteus` (Proteus `-O2`) | 比率 (`Proteus / GCC`) | 差分 (`Proteus - GCC`) | パリティ・判定 |
| :--- | ---: | ---: | :---: | ---: | :--- |
| **`string_pattern_pack`** | 0.088294 s | **0.083733 s** | **0.948x** | -4.56 ms | Exact Match (`16250125000`) — **BEATS GCC `-O2`** |
| **`table_hash_array`** | 0.069952 s | **0.069480 s** | **0.993x** | -0.47 ms | Exact Match (`67500300000`) — **BEATS GCC `-O2`** |
| **Official `all.lua` (`_U=true`, 26 モジュール)** | 0.444857 s | **0.451981 s** | **1.016x** | +7.12 ms | PASS (`final OK !!!` / 171/171 checkpoint 一致) |
| **`vm_arith_loop`** | 0.065472 s | **0.067481 s** | **1.031x** | +2.01 ms | Exact Match (`37491572188592:625001.50`) |
| **Heavy `big.lua` (`_soft=false`)** | 0.092353 s | **0.097113 s** | **1.052x** | +4.76 ms | PASS (`OK`) |
| **`fib_recursion`** | 0.067843 s | **0.073637 s** | **1.085x** | +5.79 ms | Exact Match (`1346269`) |
| **`coroutine_gc_churn`** | 0.021356 s | **0.024623 s** | **1.153x** | +3.27 ms | Exact Match (`40000600000`) |

### (2) `test_lua_selfhost_e2e.sh` 全スイート・モジュール内訳実測（`2026-12-05`）

| スイート / ワークロード | `lua_gcc` (GCC 13.3 `-O2`) | `lua_proteus` (Proteus `-O2`) | 比率 (`Proteus / GCC`) | パリティ・判定 |
| :--- | ---: | ---: | :---: | :--- |
| **`table_hash_array`** | 0.0905 s | **0.0736 s** | **0.81x** | Exact Match (`67500300000`) — **BEATS GCC `-O2`** |
| **`string_pattern_pack`** | 0.0995 s | **0.0954 s** | **0.96x** | Exact Match (`16250125000`) — **BEATS GCC `-O2`** |
| **`vm_arith_loop`** | 0.0938 s | **0.0939 s** | **1.00x** | Exact Match (`37491572188592:625001.50`) |
| **`fib_recursion`** | 0.0867 s | **0.0888 s** | **1.02x** | Exact Match (`1346269`) |
| **`coroutine_gc_churn`** | 0.0263 s | **0.0288 s** | **1.10x** | Exact Match (`40000600000`) |
| **Heavy `big.lua` (`_soft=false`)** | 0.104 s | **0.106 s** | **1.02x** | PASS (`OK`) |
| **Official `all.lua` (`_U=true`, 26 モジュール)** | 0.460 s | **0.500 s** | **1.09x** | PASS (`final OK !!!` / 171/171 checkpoint 一致) |
| `all.lua`: `sort.lua` | 0.0159 s | **0.0139 s** | **0.87x** | PASS — **BEATS GCC `-O2`** |
| `all.lua`: `math.lua` | 0.0231 s | **0.0209 s** | **0.90x** | PASS — **BEATS GCC `-O2`** |
| `all.lua`: `locals.lua` | 0.0977 s | **0.0911 s** | **0.93x** | PASS — **BEATS GCC `-O2`** |
| `all.lua`: `constructs.lua` | 0.0284 s | **0.0285 s** | **1.00x** | PASS |
| `all.lua`: `errors.lua` | 0.0046 s | **0.0055 s** | **1.20x** | PASS |
| `all.lua`: `calls.lua` | 0.0698 s | **0.0851 s** | **1.22x** | PASS |
| `all.lua`: `db.lua` | 0.0229 s | **0.0287 s** | **1.26x** | PASS |
| `all.lua`: `nextvar.lua` | 0.0142 s | **0.0179 s** | **1.27x** | PASS |
| `all.lua`: `cstack.lua` | 0.0656 s | **0.0910 s** | **1.39x** | PASS |

### (3) バイナリ・33 TU `.o` 静的指標・計算 5 種ベンチ（`2026-12-06` 再計測含む）

| 検証項目 / 指標 | 測定値 / 結果 | 備考 |
| :--- | :--- | :--- |
| **`lua_proteus` 静的 ELF サイズ** | **`393,768 B`** (`1.25x` vs `lua_gcc` `313,904 B`) | `musl-1.2.5` + `c99_fast_rt.o` 完全静的リンク |
| **Lua 33 TU `.o` (`size -B` `.text` / 純 `.text` / `.rodata`)** | **`253,638 B`** / **`243,030 B`** / **`10,608 B`** | `.data = 29,560 B` (Jump Table/定数含), `.bss = 16 B` |
| **33 TU 総機械語命令数 / `sub+add rsp` / `movsxd`** | **`78,090`** / **`558` (0.63x GCC)** / **`3,616`** | `%rsp` 出現 `3,487` (`(%rsp` `2,828`, store `1,068`), `nop` `9,992` (O2整列) |
| **上位 TU `%rsp` (`lvm` / `lcode` / `lparser` / `lapi`)** | **`659`** (`622`) / **`300`** / **`361`** / **`163`** | `lvm.o` `luaV_execute` **`6,518i`** (`12-05` 初期時点 `4,573i`) |
| **自前ビルド `musl libc.a` / `c99_fast_rt.scm`** | **`603,016 B`** / **全 3 エントリ 0-push** | `malloc 149i 0p`, `realloc 58i 0p`, `free 43i 0p` (`.c` 0 件) |
| **計算 5 種ベンチ 3回中央値 (`fib 35` / `mandel` / `sum 50M` / `hash 200k` / `closures 5M`)** | **`1.05x` (`0.5513 s`) / `1.04x` (`0.5707 s`) / `1.01x` (`0.2830 s`) / `1.09x` (`0.2078 s`) / `0.88x` (`0.4062 s`, GCC 勝利)** | 全 5 種目チェックサム GCC 13.3 `-O2` と完全一致 |
| **`test_c99_e2e` / `test_c99_pch_opt`** | **14/14 PASS** / **28/28 + E2E 18/18 PASS** | 安定版ゲート全 PASS |
| **`test_aot` / `make py_compile`** | **Stage 2 == Stage 3 ELF 一致 (`d18455f2...`)** / **0 エラー** | 3-Stage ブートストラップ・Python 構文全 PASS |
| **`test_compile_lua.sh` / 残課題** | **11/11 smoke PASS** | 全面 `< 1.000x` 残 5 種目は Closed Issue [#1005](../docs/issues/closed/1000-1499/1005-beat-gcc-o2-across-all-lua-547-workloads.md)（§19）にて完全達成 |

---

## 19. Issue #1005 完了後再計測（2026-12-15 / Lua 5.4.7 全 7 ワークロード GCC 13.3 `-O2` 全面撃破 `< 1.000x`）

- **Measurement Timestamp**: `2026-12-15`
- 本節は Closed Issue [#1005](../docs/issues/closed/1000-1499/1005-beat-gcc-o2-across-all-lua-547-workloads.md)（純 Scheme ランタイム [c99_fast_rt.scm](../src/runtime/c99_fast_rt.scm) の `u_lcache` 20 MB 化＆`u_malloc_small` 再利用・`realloc(NULL, n)` バンプ高速パス直展開、x86-64 コールド分岐・短腕分岐・脱出近接コールドループのアウトライン化、`rsp` コールドストアシンク＆ゼロスタック引数呼出追跡、`mul`/`div`/`imul` 生存解析バグ修正、移動連鎖・分岐整理、`133d` 単一呼出インライン拡大／EBB ヒープ CSE）完了後の正典実測値です。

### (1) 2 回連続独立 1-Warmup + 7-Run 逐次中央値計測（`ALL_WIN: True` 7/7 全面撃破）

両回とも `build/lua_gcc` (GCC 13.3 `-O2`) に対し **全 7 ワークロードすべてで `< 1.000x`**・チェックサム ＆ `all.lua` (`final OK !!!`) / `big.lua` 100% 一致を達成した。

| ワークロード | Run #1 GCC (s) | Run #1 Proteus (s) | Run #1 比率 / 差分 | Run #2 GCC (s) | Run #2 Proteus (s) | Run #2 比率 / 差分 | パリティ・判定 |
| :--- | ---: | ---: | :---: | ---: | ---: | :---: | :--- |
| **`string_pattern_pack`** | 0.083803 | **0.076489** | **0.913x** (-7.31 ms) | 0.088985 | **0.078667** | **0.884x** (-10.32 ms) | Exact Match (`16250125000`) — **2/2 WIN** |
| **`table_hash_array`** | 0.067215 | **0.060798** | **0.905x** (-6.42 ms) | 0.068115 | **0.063787** | **0.936x** (-4.33 ms) | Exact Match (`67500300000`) — **2/2 WIN** |
| **Official `all.lua` (`_U=true`, 26 モジュール)** | 0.427588 | **0.420779** | **0.984x** (-6.81 ms) | 0.438083 | **0.428140** | **0.977x** (-9.94 ms) | PASS (`final OK !!!` / 171/171 checkpoint 一致) — **2/2 WIN** |
| **`vm_arith_loop`** | 0.068775 | **0.064602** | **0.939x** (-4.17 ms) | 0.068994 | **0.067818** | **0.983x** (-1.18 ms) | Exact Match (`37491572188592:625001.50`) — **2/2 WIN** |
| **Heavy `big.lua` (`_soft=false`)** | 0.086286 | **0.084133** | **0.975x** (-2.15 ms) | 0.089246 | **0.085592** | **0.959x** (-3.65 ms) | PASS (`BIG_OK`) — **2/2 WIN** |
| **`fib_recursion`** | 0.068713 | **0.066735** | **0.971x** (-1.98 ms) | 0.072241 | **0.069566** | **0.963x** (-2.67 ms) | Exact Match (`1346269`) — **2/2 WIN** |
| **`coroutine_gc_churn`** | 0.021522 | **0.020368** | **0.946x** (-1.15 ms) | 0.022723 | **0.021770** | **0.958x** (-0.95 ms) | Exact Match (`40000600000`) — **2/2 WIN** |

### (2) 品質ゲート・ブートストラップ・E2E 検証結果（`2026-12-15`）

| 検証項目 / ゲート | 実測結果 | 備考 |
| :--- | :--- | :--- |
| **`make test`** | **PASS（exit code 0 / 0 エラー, 18m33s）** | Phase 1〜7 全スイート＋3-Stage モジュラー固定点検証完走 |
| **`./bootstrap.sh` 3-Stage 固定点 (`stage2 == stage3`)** | **100% ビット一致 PASS** | 14 モジュール・`proteus_stdlib`・ELF 同一 (`0ba19aa71d7f56a97aa50c2387a843e053d7701dd1e417c217e2c04b3f8a0f47`) |
| **`make verify_zero_gauche lint_sexpr test_lint_sexpr`** | **ALL PASS** | Zero Gauche 依存、393 ファイル括弧整合、23/23 lint 単体テスト PASS |
| **`make test_r7rs_traceability check_scheme_no_diff`** | **ALL PASS** | R7RS 112 `.sld` + 49 `.scm` 100%、Scheme モード差分 **0 行** |
| **`make -j4 jit cng vm proteus-cc`** | **PASS** | 全バイナリ（`bin/proteus`, `proteus-cng`, `proteus-vm`, `proteus-cc`）正常生成 |
| **`tests/c99/test_lua_selfhost_e2e.sh`** | **ALL PASS** | 11/11 smoke・171/171 checkpoints 一致・`lua_proteus` 静的 ELF `398,392 B` |

---

## 17. Issue #999 完了後再計測（2026-12-06 / インメモリ直結パイプライン・`--emit-obj`・`--batch`）

- **Measurement Timestamp**: `2026-12-06`
- 本節は [Issue #999](../docs/issues/closed/0500-0999/999-implement-in-memory-compiler-pipeline-and-batch-test-runner.md)（`%ir-lbl`/`%ir-align`/`%ir-sec`/`%ir-inst` 構造化 x86 IR 経路 `compile-x86-64-ir`・`assemble-x86-relocatable-ir`、`build-x86-64-elf-obj`、`link-elf64-relocatable-bytevectors`、ドライバ `--emit-obj` / `--batch` 常駐ワーカー ＆ CWE-22/78/400 防御、`BOOTSTRAP_IN_MEMORY=1`）完了後の実測値です。

### (1) ビルド・パイプライン ＆ 検証結果一覧

| 測定対象 / ゲート | 従来経路 (`.s` / 都度起動) | インメモリ / `--batch` 新経路 | 効果・保証 |
| :--- | ---: | ---: | :--- |
| **`test_in_memory_pipeline.scm` (6/6 ユニット)** | テキスト `.s` 経由 + ディスク `.o` 読込 | **`build-x86-64-elf-obj` / `link-elf64-relocatable-bytevectors`** | レガシー `.s` → `--as`・ディスクリンクと **100% ビット一致 (6/6 PASS)** |
| **`test_in_memory_pipeline.sh` CLI & セキュリティ** | `.s` + `--as` / 個別実行 | **`--emit-obj` バイト一致・`--batch` 3+2ジョブ分離・CWE-22/78 4種拒否** | クロスジョブ状態リーク 0 件・安全パス検証全 PASS |
| **単体モジュール `--emit-obj --nostdlib` (`compiler_driver_in.scm`)** | `0.490 s` (`.s` + `--as --64`, 2プロセス) | **`0.416 s`** (1プロセス, 中間 `.s` 0 件) | **`1.18x` 高速化 (`-15.1%`)** ＆ `.o` `cmp -s` 100% 一致 |
| **20 ジョブ `compile-link` 常駐比較** | `2.908 s` (40プロセス起動 + 20 `.o` 書出) | **`2.757 s`** (1プロセス起動, 中間 `.s`/`.o` **0 件**) | **起動回数 40→1**・出力 `(40, 59)` 完全一致 |
| **`BOOTSTRAP_IN_MEMORY=1 bootstrap_verify_modular`** | `.s` 12 ファイル経由 (`--as` 実行) | **`--emit-obj --nostdlib` ELF `.o` 直出力** (`.s` **0 件**) | **Stage 2 == Stage 3 全 6 `.o` ＆ 最終 ELF (`d18455f2...`) 100% ビット一致 PASS** |

---

## 18. Issue #1000 完了後再計測（2026-12-06 / `133_lir_peephole.scm` 5分割・4 並列 LIR モジュール化・`fuse-window-rules` 律速解消）

- **Measurement Timestamp**: `2026-12-06`
- 本節は [Issue #1000](../docs/issues/closed/1000-1499/1000-split-133-lir-peephole-for-parallel-bootstrap-speedup.md)（`133_lir_peephole.scm` を `133a_lir_window_dse.scm`・`133b_lir_liveness_forward.scm`・`133c_lir_regalloc.scm`・`133d_lir_c99_opt.scm`・`133_lir_peephole.scm` へ責務別 5 分割、`lir_passes` を `lir_passes`/`lir_ssa_passes`/`lir_peep_passes`/`lir_c99_opt_passes` へ 4 並列モジュール化、および `rule-lir-f64-store-load-forward` 12 節の指数展開を 3×4 節ルール + `lir-peephole-window-pass-1..4/2b/2c/2d` へ分解）完了後の実測値です。

### (1) 並列ブートストラップ ＆ フル回帰テスト所要時間比較

| 計測対象 | 分割前 (`#999` 時点) | 分割＋展開律速解消後 (`#1000`) | 高速化率 | 検証結果・ビット一致 |
| :--- | ---: | ---: | :---: | :--- |
| **`lir_c99_opt_passes` 単体コンパイル** | ~1,080 s (`~18m`, 12節一括展開) | **2.81 s** (`3.0 MB` `.s` 出力) | **約 384×** | `lint_sexpr`・単体パス完全バランス |
| **`BOOTSTRAP_IN_MEMORY=1 bootstrap_verify_modular` (`-j4`)** | 31m52s (`1,912 s`) / 34m21s (`2,061 s`) | **81.39 s** (`1m21s`, user `181.74 s`) | **23.5×** | Stage 2 == Stage 3 全 9 `.o` (`proteus_stdlib.o` + 8 モジュール) ＆ ELF `2bb79287...` 一致 |
| **`make BOOTSTRAP_JFLAG=-j4 test_aot` (全テスト + clean `.s`/`.o` Bootstrap)** | 34m07s (`2,047 s`) | **5m33s** (`333.22 s`) | **6.14×** | Phase 1〜7 + 8 モジュール `.s`/`.o`/ELF (`2bb79287...`) 完全一致 PASS |
| **`make test_c99_e2e test_c99_pch_opt`** | 6m51s (PCH `30.86s` / `31.70s`) | **45 s** (PCH `4.34s` / `3.43s`) | **9.1×** | `test_c99_e2e` 47/47、`test_c99_pch_opt` 28/28 + E2E 18/18 PASS |
| **`bin/proteus-cc` Lua 33 TU + E2E (`test_compile_lua.sh` / `test_lua_selfhost_e2e.sh`)** | `lua_proteus` `393,768 B` | **`393,768 B` (完全一致)** / `all.lua 0.490s (0.89x)` | **劣化ゼロ** | 11/11 smoke・171 checkpoints 一致・`vm_arith 0.87x` / `string 0.85x` / `table 0.95x` |

---

## 19. DSN-38 ネットワークベンチマーク（TCP Echo / HTTP/1.1 Keep-Alive vs Erlang / Go / Rust / Python — Issue #1122）

- **Measurement Timestamp**: `2026-12-15`
- **Harness & Full Report**: [network/RESULTS.md](network/RESULTS.md) / [network/run_network_bench.py](network/run_network_bench.py) ([Issue #1122](../docs/issues/closed/1000-1499/1122-benchmark-dsn38-tcp-http-examples-vs-erlang-go-rust-python.md))
- **負荷条件**: `127.0.0.1` (`TCP_NODELAY`) 統一 Go 製負荷生成クライアント（`loadgen.go`）、ウォームアップ 300 ms + 5 × 1,000 ms 計測中央値。

| Workload | Proteus AOT ELF | Proteus `vm` | Proteus `tiered` | Proteus `cng` / `trace` / `eval` | Rust 1.75.0 (-O) | Go 1.22.2 | Erlang OTP 25 | Python 3.12.3 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **L4 TCP Echo (64 B)** | **14,284.4 req/s** (`65.8 us`, `0.4 ms` 起動) | **14,419.4 req/s** (`68.9 us`) | **14,087.3 req/s** (`69.7 us`) | `13,866.3–13,945.4 req/s` | 15,505.8 req/s | 13,669.4 req/s | 12,185.6 req/s | 14,228.6 req/s |
| **L7 HTTP/1.1 Keep-Alive** | **12,726.2 req/s** (`76.0 us`, **総合 1 位**) | **10,108.0 req/s** (`90.0 us`) | **9,939.0 req/s** (`90.4 us`) | `2,910.6–3,079.4 req/s` (`(import ...)` 経由 `eval` 滞在) | 12,163.8 req/s | 11,752.9 req/s | 12,141.9 req/s | 12,039.8 req/s |

### Issue #1123 完了後再計測（`proteus-cng` 動的 `(import ...)` sticky `eval` 解消 — `2026-12-15`）
- **対象 Issue**: [Issue #1123](../docs/issues/closed/1000-1499/1123-eliminate-cng-trace-sticky-eval-fallback-on-dynamic-import.md)（`%cng-r7rs-small-builtin-import?` 拡張 ＋ `run-cng-execute-opts` `keep-list` による `proteus_host_export_table` 公開 ＋ 遅延 `synced-imports-box`）

| Workload | Proteus `cng` (修正後) | Proteus AOT ELF | Proteus `vm` | Proteus `tiered` | Proteus `trace` / `eval` | Rust 1.75.0 (-O) | Python 3.12.3 | Go 1.22.2 | Erlang OTP 25 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **L4 TCP Echo (64 B)** | **14,366.9 req/s** (`67.0 us`) | 14,601.5 req/s | 14,525.5 req/s | 13,997.3 req/s | 13,536.5 / 13,535.9 req/s | 15,406.0 req/s | 14,546.8 req/s | 13,313.0 req/s | 10,119.8 req/s |
| **L7 HTTP/1.1 Keep-Alive** | **11,862.2 req/s** (`78.9 us`, **対基準 4.08×**) | 11,781.4 req/s | 10,034.2 req/s | 9,413.0 req/s | 2,927.1 / 2,969.3 req/s | 13,149.3 req/s | 11,382.5 req/s | 10,200.3 req/s | 10,145.6 req/s |

### Issue #1124 完了後再計測（`--mode=tiered` Tier-1 JIT 昇格拡大 — `2026-12-15`）
- **対象 Issue**: [Issue #1124](../docs/issues/closed/1000-1499/1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)（`*vm-tier1-alloc-prims*` 拡充 ＋ `%cng-tier1-safe-host-extern?` ホスト外部手続き昇格解禁）

| Workload | Proteus `tiered` (修正後) | Proteus `cng` | Proteus AOT ELF | Proteus `vm` | Proteus `trace` / `eval` | Rust 1.75.0 (-O) | Erlang OTP 25 | Go 1.22.2 | Python 3.12.3 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **L4 TCP Echo (64 B)** | **14,572.5 req/s** (`66.0 us`) | 14,855.5 req/s | 15,577.8 req/s | 15,054.0 req/s | 14,095.4 / 14,033.9 req/s | 15,581.5 req/s | 13,777.3 req/s | 14,293.7 req/s | 15,129.5 req/s |
| **L7 HTTP/1.1 Keep-Alive** | **10,780.8 req/s** (`81.0 us`, **対 `vm` +20.2%**) | 12,257.7 req/s | 12,776.6 req/s | 8,968.7 req/s | 2,829.5 / 2,913.6 req/s | 14,351.3 req/s | 12,253.6 req/s | 12,136.3 req/s | 12,108.6 req/s |

### Issue #1125 完了後再計測（HTTP 短期アロケーション削減 ＆ `p99` スパイク抑制 — `2026-12-15`）
- **対象 Issue**: [Issue #1125](../docs/issues/closed/1000-1499/1125-reduce-http-per-request-allocations-and-p99-gc-spikes.md)（`socket-recv` スクラッチバッファ＋`*srfi19-two-digits*`＋RFC 9110 `Date:` 1 秒キャッシュ＋ゼロコピー解析＋単一バッファ応答＋CWE-400 ガード順序修正）

| Workload | Proteus `cng` | Proteus AOT ELF | Proteus `tiered` | Proteus `vm` | Proteus `trace` / `eval` | Rust 1.75.0 (-O) | Python 3.12.3 | Go 1.22.2 | Erlang OTP 25 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **L4 TCP Echo (64 B)** | **15,250.1 req/s** (`p50=64.7 us`, `p99=104.8 us`) | **15,354.2 req/s** (`p50=65.2 us`, `p99=102.5 us`) | 14,792.1 req/s (`p99=106.4 us`) | 14,622.5 req/s (`p99=107.5 us`) | 14,218.7 / 14,307.8 req/s | 15,432.0 req/s | 15,066.5 req/s | 14,261.8 req/s | 14,675.4 req/s |
| **L7 HTTP/1.1 Keep-Alive** | **13,581.8 req/s** (`p50=71.2 us`, **`p99=114.1 us`**) | **13,575.3 req/s** (`p50=71.5 us`, **`p99=117.4 us`**) | **12,791.2 req/s** (`p50=76.2 us`, **`p99=122.2 us`**) | **10,777.3 req/s** (`p50=86.6 us`, **`p99=155.6 us`**) | 1,746.1 / 1,758.4 req/s | 14,211.3 req/s (`p99=109.8 us`) | 12,151.7 req/s (`p99=140.1 us`) | 12,003.6 req/s (`p99=135.5 us`) | 11,933.8 req/s (`p99=134.7 us`) |

### Issue #1126 完了後再計測（`--mode=trace` / `--mode=eval` 起動時間・RSS 削減 — `2026-12-15`）
- **対象 Issue**: [Issue #1126](../docs/issues/closed/1000-1499/1126-optimize-trace-eval-startup-latency-and-rss-on-import.md)（`%ssot-uses-dynamic-macro-or-record?` 非 R7RS-small `(import ...)` 早期バイパス ＋ `make-interaction-environment` `*r7rs-interaction-base-template*` 遅延キャッシュ＋セル複製）

| Target / Workload | Startup (`#1125` 前) | Startup (`#1126` 後) | 高速化率 | Peak RSS (`#1125` 前) | Peak RSS (`#1126` 後) | RSS 削減率 | Throughput (Median) |
| :--- | ---: | ---: | :---: | ---: | ---: | :---: | ---: |
| **`Proteus trace` (HTTP/1.1)** | `113.5 ms` | **`5.3 ms`** | **21.4×** | `21.7 MiB` | **`13.6 MiB`** | **-37.3%** | 1,721.8 req/s |
| **`Proteus eval` (HTTP/1.1)** | `92.3 ms` | **`5.2 ms`** | **17.8×** | `19.9 MiB` | **`13.7 MiB`** | **-31.3%** | 1,771.1 req/s |
| **`Proteus trace` (TCP Echo)** | `22.5 ms` | **`3.9 ms`** | **5.8×** | `16.7 MiB` | **`15.6 MiB`** | -6.6% | 14,602.3 req/s |
| **`Proteus eval` (TCP Echo)** | `21.9 ms` | **`4.0 ms`** | **5.5×** | `16.7 MiB` | **`15.6 MiB`** | -6.6% | 14,631.5 req/s |

### Issue #1127 完了後再計測（DSN-38 M2 並行 HTTP/1.1 Keep-Alive `c = 64 / 256 / 1000` — `2026-12-15`）
- **対象 Issue**: [Issue #1127](../docs/issues/closed/1000-1499/1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md)（[concurrent_http_server.scm](../examples/http/concurrent_http_server.scm)・SRFI 106 `O_NONBLOCK` ＋ `-EAGAIN` 自動パーク・SRFI 18 `epoll` 256 イベント再利用バッファ / O(1) FD テーブル / O(1) ルートスケジューラトランポリン）
- **負荷条件**: [loadgen.go](network/loadgen.go) (`-mode http -concurrency {64,256,1000}`、3 × 1,500 ms 計測中央値、全ターゲット **`errors = 0`**)。

| Concurrency | Proteus AOT ELF (M2) | Proteus `cng` (M2) | Proteus `tiered` (M2) | Proteus `vm` (M2) | Rust 1.75.0 (`std::thread`) | Go 1.22.2 (`goroutine`) | Erlang OTP 25 (`BEAM spawn`) | Python 3.12.3 (`selectors`) |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **`c = 64`** | **51,440.2 req/s** (`p50=1.08ms`, `24.5 MiB`) | **47,980.2 req/s** (`p50=1.10ms`, `61.5 MiB`) | **19,633.6 req/s** (`p50=1.96ms`, `62.7 MiB`) | **9,730.1 req/s** (`p50=5.55ms`, `36.3 MiB`) | 116,319.9 req/s (`4.0 MiB`) | 97,264.4 req/s (`10.5 MiB`) | 46,460.1 req/s (`58.0 MiB`) | 53,567.2 req/s (`13.2 MiB`) |
| **`c = 256`** | **29,470.2 req/s** (`p50=6.54ms`, `52.5 MiB`) | **21,992.8 req/s** (`p50=9.69ms`, `62.9 MiB`) | **9,532.2 req/s** (`p50=19.29ms`, `74.2 MiB`) | **9,096.0 req/s** (`p50=24.92ms`, `65.2 MiB`) | 83,921.1 req/s (`6.1 MiB`) | 82,827.5 req/s (`11.6 MiB`) | 26,117.0 req/s (`73.9 MiB`) | 30,605.2 req/s (`13.5 MiB`) |
| **`c = 1,000`** | **21,702.2 req/s** (`p50=41.36ms`, `55.8 MiB`) | **33,240.0 req/s** (`p50=27.91ms`, `67.3 MiB`) | **8,537.9 req/s** (`p50=97.96ms`, `157.0 MiB`) | **7,617.2 req/s** (`p50=121.36ms`, `144.6 MiB`) | 80,726.4 req/s (`15.9 MiB`) | 84,156.9 req/s (`22.6 MiB`) | 46,676.2 req/s (`97.4 MiB`) | 33,544.1 req/s (`13.9 MiB`) |

### Issue #1128 完了後再計測（`epoll` 需要駆動 `EPOLLET` 持続登録化 — `2026-12-16`）
- **対象 Issue**: [Issue #1128](../docs/issues/closed/1000-1499/1128-implement-persistent-epoll-registration-for-srfi18-sockets.md)（[green_thread.scm](../lib/core/green_thread.scm) 需要駆動 `EPOLLET` 持続登録・読込/書込ウェイタ分離・ready ラッチ・`sys-close` / `socket-close` 自動解除による毎リクエスト `EPOLL_CTL_ADD/DEL` 削減）
- **負荷条件**: [loadgen.go](network/loadgen.go) (`-mode http -concurrency {64,256,1000}`、3 × 1,500 ms 計測中央値、全ターゲット **`errors = 0`**)。詳細テーブル: [network/RESULTS.md](network/RESULTS.md)

| Concurrency | Proteus AOT ELF (M2) | Proteus `cng` (M2) | Proteus `tiered` (M2) | Proteus `vm` (M2) | Rust 1.75.0 (`std::thread`) | Go 1.22.2 (`goroutine`) | Erlang OTP 25 (`BEAM spawn`) | Python 3.12.3 (`selectors`) |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **`c = 64`** | **81,373.6 req/s** (`p50=550.4us`, `p99=6.69ms`, `37.5 MiB`) | **84,421.6 req/s** (`p50=586.3us`, `p99=3.83ms`, `61.3 MiB`) | **33,001.1 req/s** (`p50=1.06ms`, `p99=13.35ms`, `67.2 MiB`) | **14,714.6 req/s** (`p50=3.54ms`, `p99=14.08ms`, `50.1 MiB`) | 209,761.5 req/s (`4.2 MiB`) | 184,342.5 req/s (`10.5 MiB`) | 86,907.5 req/s (`55.4 MiB`) | 88,354.2 req/s (`13.2 MiB`) |
| **`c = 256`** | **77,228.9 req/s** (`p50=2.35ms`, `p99=13.80ms`, `52.4 MiB`) | **77,900.0 req/s** (`p50=2.77ms`, `p99=9.13ms`, `62.7 MiB`) | **27,460.8 req/s** (`p50=5.36ms`, `p99=35.96ms`, `76.2 MiB`) | **13,972.2 req/s** (`p50=14.98ms`, `p99=42.53ms`, `65.2 MiB`) | 212,232.1 req/s (`6.5 MiB`) | 190,271.1 req/s (`11.5 MiB`) | 89,818.4 req/s (`68.1 MiB`) | 92,224.9 req/s (`13.5 MiB`) |
| **`c = 1,000`** | **64,792.1 req/s** (`p50=13.78ms`, `p99=30.54ms`, `56.0 MiB`) | **50,991.0 req/s** (`p50=17.39ms`, `p99=39.82ms`, `68.0 MiB`) | **13,290.4 req/s** (`p50=68.02ms`, `p99=175.63ms`, `158.6 MiB`) | **9,491.5 req/s** (`p50=93.80ms`, `p99=179.57ms`, `148.7 MiB`) | 217,166.4 req/s (`16.0 MiB`) | 181,045.8 req/s (`22.5 MiB`) | 78,711.6 req/s (`113.2 MiB`) | 82,695.9 req/s (`13.9 MiB`) |

- **対 #1127 改善効果**:
  - **`c = 64`**: `AOT ELF` `51,440 → 81,374 req/s` (**+58.2%**), `cng` `47,980 → 84,422 req/s` (**+76.0%**), `tiered` `19,634 → 33,001 req/s` (**+68.1%**), `vm` `9,730 → 14,715 req/s` (**+51.2%**)。
  - **`c = 256`**: `AOT ELF` `29,470 → 77,229 req/s` (**2.62×**, `p99` `-60.0%`), `cng` `21,993 → 77,900 req/s` (**3.54×**, `p99` `-71.8%`), `tiered` `9,532 → 27,461 req/s` (**2.88×**), `vm` `9,096 → 13,972 req/s` (**+53.6%**)。
  - **`c = 1,000`**: `AOT ELF` `21,702 → 64,792 req/s` (**2.99×**, `p99` `114.5 → 30.5 ms` **-73.3%**), `cng` `33,240 → 50,991 req/s` (**+53.4%**, `p99` `-48.0%`), `tiered` `8,538 → 13,290 req/s` (**+55.7%**), `vm` `7,617 → 9,492 req/s` (**+24.6%**)。

### Issue #1133 完了後再計測（`(proteus net tcp)` / `(proteus net http)` 2 層標準ライブラリ化 — `2026-12-16`）
- **対象 Issue**: [Issue #1133](../docs/issues/closed/1000-1499/1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)（[tcp.sld](../lib/proteus/net/tcp.sld) / [http.sld](../lib/proteus/net/http.sld) 2 層分離・`PROTEUS_NET_LIBS` ネイティブ結合・AOT Pass 010 推移的 `import` 展開・3 サンプル宣言的リファクタリング）
- **負荷条件**: [loadgen.go](network/loadgen.go) (`c = 1` M1 TCP Echo / M1 HTTP Keep-Alive 5 × 1,000 ms、および `c = 64 / 256 / 1000` M2 HTTP Keep-Alive 3 × 1,500 ms、全ターゲット **`errors = 0`**)。詳細テーブル: [network/RESULTS.md](network/RESULTS.md)

| Workload | Proteus `cng` | Proteus AOT ELF | Proteus `vm` | Proteus `tiered` | Proteus `trace` | Proteus `eval` | Rust 1.75.0 | Go 1.22.2 | Python 3.12.3 | Erlang OTP 25 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **M1 TCP Echo (`c = 1`)** | 15,441.8 req/s | 15,505.7 req/s | 15,447.8 req/s | 15,338.7 req/s | **15,523.8 req/s** | 15,125.9 req/s | 15,906.9 req/s | 13,940.9 req/s | 15,166.3 req/s | 14,758.2 req/s |
| **M1 HTTP (`c = 1`)** | **14,602.9 req/s** | **14,408.6 req/s** | **14,200.3 req/s** | **14,128.5 req/s** | **14,211.9 req/s** | **13,917.7 req/s** | 14,760.0 req/s | 12,434.9 req/s | 12,590.8 req/s | 11,965.9 req/s |
| **M2 HTTP (`c = 64`)** | **94,537.0 req/s** | 81,467.4 req/s | **68,480.9 req/s** | **63,588.7 req/s** | - | - | 200,198.4 req/s | 194,435.2 req/s | 93,525.2 req/s | 89,894.7 req/s |
| **M2 HTTP (`c = 256`)** | **87,261.2 req/s** | 79,341.1 req/s | **65,860.8 req/s** | **56,547.7 req/s** | - | - | 203,234.2 req/s | 190,190.6 req/s | 93,515.0 req/s | 90,292.2 req/s |
| **M2 HTTP (`c = 1,000`)** | **62,730.9 req/s** | 65,572.6 req/s | **52,006.5 req/s** | **46,784.2 req/s** | - | - | 206,818.1 req/s | 173,415.3 req/s | 83,144.7 req/s | 82,147.5 req/s |

- **無劣化確認および 2 層標準ライブラリ化の効果**:
  - `AOT ELF` は M1/M2 全領域で Issue #1128 水準を維持・上回り（M1 HTTP `14,140.5 → 14,408.6`、M2 `c=64`: `81,373.6 → 81,467.4`、`c=256`: `77,228.9 → 79,341.1`、`c=1,000`: `64,792.1 → 65,572.6 req/s`）、抽象化オーバーヘッドゼロを実証。
  - `PROTEUS_NET_LIBS` のネイティブ結合により全インタプリタ系でも劇的な高速化を達成：`M2 c = 1,000` で `vm` が `9,491.5 → 52,006.5 req/s`（**5.48×**、Peak RSS `148.7 → 58.0 MiB`）、`tiered` が `13,290.4 → 46,784.2 req/s`（**3.52×**、Peak RSS `158.6 → 61.3 MiB`）、`cng` が `50,991.0 → 62,730.9 req/s`（**+23.0%**、さらに `c = 64` では `94,537.0 req/s` で Erlang OTP 25 / Python 3.12.3 を上回る）、M1 HTTP の `trace` / `eval` も **`1,721.8 / 1,771.1 → 14,211.9 / 13,917.7 req/s`**（**8.25× / 7.86×**）へ向上した。

### Issue #1129 完了後再計測（SRFI 106 `TCP_NODELAY` ＋ 限定継続・GC remset/Type 8 最適化 — `2026-12-16`）
- **対象 Issue**: [Issue #1129](../docs/issues/closed/1000-1499/1129-add-tcp-nodelay-and-reduce-c1000-fiber-continuation-gc-overhead.md)（`socket-set-nodelay!` ＋ [tcp_impl.scm](../lib/proteus/net/tcp_impl.scm) 自動有効化・[green_thread.scm](../lib/core/green_thread.scm) 動的状態インプレース更新 / 循環リングバッファ / 子ファイバ `S_sched` 限定継続境界・`proteus_gc_state[256]` 連携・`remset` `65,536` 拡張 ＆ Type 8 インライン事前フィルタ・`144a_x86_assembler.scm` `test r8, imm8` REX `0x40` 修正）
- **負荷条件**: [loadgen.go](network/loadgen.go) (`c = 64 / 256 / 1000` M2 HTTP Keep-Alive 3 × 1,500 ms、全ターゲット **`errors = 0`**)。詳細テーブル: [network/RESULTS.md](network/RESULTS.md)

| Concurrency | Proteus AOT ELF (M2) | Proteus `cng` (M2) | Proteus `vm` (M2) | Proteus `tiered` (M2) | Rust 1.75.0 | Go 1.22.2 | Python 3.12.3 | Erlang OTP 25 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **`c = 64`** | **100,018.9 req/s** (`p50=601.9us`, **`p99=1.36ms`**, `33.5 MiB`) | **97,931.8 req/s** (`p99=2.24ms`, `38.7 MiB`) | **99,745.2 req/s** (`p99=1.31ms`, **`31.6 MiB`**) | **94,072.7 req/s** (`p99=2.27ms`, `33.9 MiB`) | 182,318.9 req/s | 178,421.0 req/s | 85,224.3 req/s | 83,600.0 req/s |
| **`c = 256`** | **100,355.6 req/s** (`p50=2.41ms`, **`p99=5.41ms`**, `52.7 MiB`) | **95,779.1 req/s** (`p99=6.32ms`, `60.3 MiB`) | **94,284.3 req/s** (`p99=6.43ms`, `52.8 MiB`) | **91,236.3 req/s** (`p99=6.05ms`, `56.8 MiB`) | 186,997.8 req/s | 168,715.4 req/s | 87,412.8 req/s | 82,559.9 req/s |
| **`c = 1,000`** | **84,434.7 req/s** (`p50=11.73ms`, **`p99=18.32ms`**, `55.5 MiB`) | **81,722.3 req/s** (`p99=20.75ms`, `62.1 MiB`) | **80,709.4 req/s** (`p99=26.79ms`, `55.0 MiB`) | **78,113.4 req/s** (`p99=22.43ms`, `59.2 MiB`) | 196,683.6 req/s | 156,745.0 req/s | 79,440.4 req/s | 82,123.6 req/s |

- **`PROTEUS_GC_STATS=1` (`http_concurrent_proteus_aot`, `1.5s + 0.4s warmup`) 改善結果**:
  - **`c = 64`**: `GC Time` `240 ms (12%) →` **`12 ms (0%)`（20.0× 高速化）**、`Collections` `112 → 87`、`Alloc` `472.4 → 368.5 MB`、`Copied` `15.3 → 10.4 MB`。`c = 64` にて Proteus 全 4 モードが Python (`85.2k`)・Erlang (`83.6k`) を全面撃破（AOT **`100,018.9 req/s`**, `p99 -79.2%`）。
  - **`c = 256`**: `GC Time` `559 ms (28%) →` **`30 ms (1%)`（18.6× 高速化）**、`Copied` `45.9 → 37.4 MB`。Proteus 全 4 モードが 91k〜100k req/s へ到達し Python (`87.4k`)・Erlang (`82.6k`) を上回る。
  - **`c = 1,000`**: `GC Time` `630 ms (31%) →` **`124 ms (6%)`（5.1× 高速化）**、`Major GC` `3 → 2`、`Copied` `146.0 → 128.5 MB`。`AOT ELF` が `65,572.6 → 84,434.7 req/s`（**+28.8%**、Erlang `82.1k` / Python `79.4k` を上回り **`p99 = 18.32 ms` [-42.6%] は全比較言語中最短**）、`cng` `+30.3%`、`vm` `52,007 → 80,709 req/s`（**+55.2%**）、`tiered` `46,784 → 78,113 req/s`（**+67.0%**）を達成した。

### Issue #1130 完了後再計測（Tiered JIT ホストコールバック昇格 ＋ GC スタックマップ直接キャッシュ ＆ 適応的 Major GC 閾値 — `2026-12-17`）
- **対象 Issue**: [Issue #1130](../docs/issues/closed/1000-1499/1130-optimize-tiered-jit-and-vm-m2-concurrent-http-throughput-and-rss.md)（[bytecode_vm.scm](../src/vm/bytecode_vm.scm) `%vm-export-arg` 0〜3 固定引数特殊化・`vm-apply-closure-{0,1,2,3}` Tier-1/2＆ゼロ環境割当・実行バッファ `128 / 16×5` 縮小＆参照クリア、[bytecode_compiler.scm](../src/vm/bytecode_compiler.scm) 非キャプチャ無名ラムダ `tier1-meta`、[compile_and_go.scm](../src/driver/compile_and_go.scm) `*vm-tier1-allow-small*`・ブロッキングソケット除外・`gvars` 再定義無効化、[141_backend_x86_gc.scm](../src/backends/x86_64/141_backend_x86_gc.scm) ＆ [140e_x86_runtime_stubs.scm](../src/backends/x86_64/140e_x86_runtime_stubs.scm) `proteus_sm_cache`（512 エントリ）＋ `±256 MiB` PC 範囲事前フィルタ・Standard 適応的 Major GC 閾値（`16 MiB` 下限 / `live × 2`）、[144a_x86_assembler.scm](../src/backends/x86_64/144a_x86_assembler.scm) 符号なし `cmovb`/`cmovae`/`cmovbe`/`cmova` 対応）
- **負荷条件**: [loadgen.go](network/loadgen.go) (`c = 64 / 256 / 1000` M2 HTTP Keep-Alive 3 × 1,500 ms、全ターゲット **`errors = 0`**)。詳細テーブル: [network/RESULTS.md](network/RESULTS.md)

| Concurrency | Proteus AOT ELF (M2) | Proteus `cng` (M2) | Proteus `tiered` (M2) | Proteus `vm` (M2) | Rust 1.75.0 | Go 1.22.2 | Python 3.12.3 | Erlang OTP 25 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **`c = 64`** | **96,517.9 req/s** (`p99=1.39ms`, **`23.0 MiB`**) | **101,488.3 req/s** (`p99=1.32ms`, `31.1 MiB`) | **99,477.8 req/s** (`p99=1.32ms`, `31.2 MiB`) | **98,328.2 req/s** (`p99=1.35ms`, **`23.3 MiB`**) | 185,697.3 req/s | 174,820.6 req/s | 87,887.6 req/s | 83,045.6 req/s |
| **`c = 256`** | **95,670.3 req/s** (`p99=5.57ms`, **`23.9 MiB`**) | **99,027.2 req/s** (`p99=5.39ms`, `31.6 MiB`) | **96,962.2 req/s** (`p99=5.81ms`, `32.0 MiB`) | **95,337.1 req/s** (`p99=5.88ms`, **`24.2 MiB`**) | 192,578.8 req/s | 169,965.6 req/s | 87,202.3 req/s | 83,195.1 req/s |
| **`c = 1,000`** | **72,342.6 req/s** (`25.9 MiB`) | **82,306.4 req/s** (`p99=19.59ms`, `34.4 MiB`) | **82,305.9 req/s** (**`p99=19.05ms`**, **`34.5 MiB`**) | **79,928.9 req/s** (`p99=20.35ms`, **`25.9 MiB`**) | 196,713.7 req/s | 159,794.2 req/s | 72,450.5 req/s | 81,691.6 req/s |

- **Tiered JIT 実効昇格・GC Time ＆ Peak RSS 改善結果**:
  - **ホストコールバック Tier-1 昇格**: [concurrent_http_server.scm](../examples/http/concurrent_http_server.scm) の `--mode=tiered --stats` にて `/health`（無名ラムダ）・`/json`（`handle-info`）双方が Tier-1 昇格（`promotions=2 dispatches=58 code-bytes=6228`、`c = 64` 連続負荷では `promotions=1 dispatches=230,781 code-bytes=2,536`）。`Proteus tiered` は `c = 64 / 256 / 1,000` 全並列度で `Proteus vm` を上回り、`c = 1,000` では **`82,305.9 req/s`**（`+5.4%` vs `#1129` `78,113.4`、Erlang `81.7k` / Python `72.5k` を上回り **`p99 = 19.05 ms` は全 8 ターゲット最短**）を達成。
  - **GC スタックマップ `O(1)` キャッシュ効果 (`PROTEUS_GC_STATS=1`, `c = 64`)**: `Proteus tiered` の GC Time が `92 ms (7%) →` **`14 ms (0%)`（6.6× 高速化）**、`Proteus vm` が `25 ms (1%) →` **`11 ms (0%)`（2.3× 高速化）** へ短縮。
  - **Peak RSS (`VmHWM`) 削減**: 適応的 Major GC 閾値と VM バッファ縮小により、`c = 1,000` の Peak RSS が `Proteus tiered` `59.2 →` **`34.5 MiB`（-41.7%）**、`Proteus vm` `55.0 →` **`25.9 MiB`（-52.9%）**、`Proteus cng` `62.1 →` **`34.4 MiB`（-44.6%）**、`Proteus AOT ELF` `55.5 →` **`25.9 MiB`（-53.3%）** へ大幅削減された。

### Issue #1131 完了後再計測（`SO_REUSEPORT` マルチワーカー並列化 `w = 4` — `2026-12-17`）
- **対象 Issue**: [Issue #1131](../docs/issues/closed/1000-1499/1131-add-so-reuseport-multi-worker-parallelism-for-http-server.md)（[posix.scm](../lib/core/posix.scm) `sys-kill`/`sys-getppid`/`sys-prctl`/`sys-rt-sigprocmask`/`sys-signalfd4`、[socket.scm](../lib/core/socket.scm) `*so-reuseport*`・5 引数 `make-server-socket`・`make-server-socket-reuseport`、[posix_srfi170.scm](../lib/core/posix_srfi170.scm) `process-fork`/`process-waitpid`/`process-kill`、[green_thread.scm](../lib/core/green_thread.scm) `green-reset-epoll-after-fork!`、[tcp_impl.scm](../lib/proteus/net/tcp_impl.scm) / [http_impl.scm](../lib/proteus/net/http_impl.scm) `--workers <N>`・ポート `0` アンカーバインド＋起動完了パイプ＋`signalfd4`・`PR_SET_PDEATHSIG` 監督ループ）
- **負荷条件**: [loadgen.go](network/loadgen.go) (`c = 64 / 256 / 1000` M2 HTTP Keep-Alive 3 × 1,500 ms、全ターゲット **`errors = 0`**、4 コア CPU 環境、マルチワーカー Peak RSS はマスター＋全ワーカーの `VmHWM` 合算値)。詳細テーブル: [network/RESULTS.md](network/RESULTS.md)

| Concurrency | Proteus `vm` (`w=4`) | Proteus `tiered` (`w=4`) | Proteus `cng` (`w=4`) | Proteus AOT ELF (`w=4`) | Go 1.22.2 | Rust 1.75.0 | Erlang OTP 25 | Python 3.12.3 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **`c = 64`** | **171,148.8 req/s** (`p50=163.9us`, `p99=3.49ms`, `40.9 MiB`) | **169,068.5 req/s** (`p50=160.0us`, `p99=4.11ms`, `74.5 MiB`) | **166,031.1 req/s** (`p50=153.6us`, `p99=4.22ms`, `69.9 MiB`) | **163,553.9 req/s** (`p50=160.7us`, `p99=3.54ms`, `43.8 MiB`) | 165,210.5 req/s | 217,117.8 req/s | 85,298.9 req/s | 83,038.4 req/s |
| **`c = 256`** | **168,905.1 req/s** (`p50=756.0us`, `p99=8.72ms`, `70.3 MiB`) | **168,418.0 req/s** (`p50=810.5us`, `p99=8.99ms`, `104.3 MiB`) | **168,297.3 req/s** (`p50=820.6us`, `p99=8.89ms`, `99.9 MiB`) | **162,773.2 req/s** (`p50=840.9us`, `p99=9.07ms`, `77.5 MiB`) | 175,152.0 req/s | 194,154.1 req/s | 83,500.0 req/s | 76,665.7 req/s |
| **`c = 1,000`** | **151,676.2 req/s** (`p50=6.05ms`, `p99=21.28ms`, `96.2 MiB`) | **152,800.6 req/s** (`p50=5.81ms`, `p99=23.71ms`, `127.8 MiB`) | **149,430.7 req/s** (`p50=6.19ms`, `p99=22.72ms`, `120.2 MiB`) | **145,705.5 req/s** (`p50=6.17ms`, `p99=23.29ms`, `99.6 MiB`) | 164,194.1 req/s | 199,291.2 req/s | 78,783.7 req/s | 77,812.1 req/s |

- **マルチコア・スケーリング実績 (`w = 4` vs `w = 1`)**:
  - **`c = 64`**: `vm` **`101.9k → 171.1k req/s`（+68.0%）**・`tiered` **`104.8k → 169.1k req/s`（+61.4%）**・`cng` **`105.1k → 166.0k req/s`（+58.0%）** がいずれも同一環境 Go 1.22.2 (`165.2k`) を上回り、AOT (`163.6k`, +60.5%) も Go 対比 99.0% に到達。
  - **`c = 256`**: 全 4 実行系が **`162.8k–168.9k req/s`（+67.6%〜+72.2%）** へ拡大し、p50 レイテンシも約 `2.4–2.6 ms → 0.76–0.84 ms`（約 3× 低減）。
  - **`c = 1,000`**: `tiered` **`82.5k → 152.8k req/s`（+85.3%）**・`vm` **`82.3k → 151.7k req/s`（+84.2%）**・`cng` **`84.7k → 149.4k req/s`（+76.4%）**・`AOT` **`81.0k → 145.7k req/s`（+80.0%）** を達成し、Erlang OTP 25 (`78.8k`) および Python (`77.8k`) の約 2 倍に到達した。

### Issue #1091 完了後再計測（Suite 2 ベースライン ＆ Tier-1 昇格拒否診断 — `2026-12-17`）
- **対象 Issue**: [Issue #1091](../docs/issues/closed/1000-1499/1091-establish-suite2-baseline-and-tier1-promotion-diagnostics.md)（[bytecode_vm.scm](../src/vm/bytecode_vm.scm)・[compile_and_go.scm](../src/driver/compile_and_go.scm)・[jit.scm](../src/driver/jit.scm) 固定長 19 スロット Tier-1 昇格拒否カウンタ ＆ `--stats` `[Tiered JIT Rejects]` 出力 ＆ `(exit ...)` 時統計フラッシュ、[bench_suite2.py](bench_suite2.py) 再現ベンチマーク基盤新設）
- **計測コマンド ＆ ワークロード**:
  - `python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`（`tier1-threshold=8192`、ウォームアップ 1 回 ＋ 本計測 5 回）
  - 入力: `build/compiler_driver_in.scm`（`93,493 B`）を `build/compiler_r7rs_expanded.scm`（`gosh` は `build/compiler.scm`）で x86-64 アセンブリ（`697,962 B`）へコンパイル

| Engine | Median (s) | Mean (s) | Min..Max (s) | Peak RSS (MiB) | vs Gauche | ASM SHA-256 |
| :--- | ---: | ---: | :---: | ---: | ---: | :--- |
| **Proteus `--mode=tiered` (`th=8192`)** | **13.704** | 13.744 | 13.341..14.536 | 218.1 | 1.48x | `9dec466520c9` |
| **Proteus `--vm` (`proteus-vm`)** | **17.903** | 17.863 | 17.751..17.973 | 187.8 | 1.94x | `9dec466520c9` |
| **Gauche (`gosh`)** | **9.233** | 9.242 | 9.188..9.341 | 206.8 | 1.00x | `9dec466520c9` |
| Proteus `--cng` (`cold --no-ucng-cache`) | `BLOCKED` | - | - | - | - | 注記参照 |

- **出力アセンブリ完全一致**: `tiered == vm == gosh` 全 3 エンジンで生成アセンブリ `697,962 B` の SHA-256 (`9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`) がビット完全一致。
- **別パス無計測 `--stats` 診断出力**（`13.471s`, Peak RSS `217.8 MiB`）:
  ```text
  [Tiered JIT Stats] tier=fast promotions=119 dispatches=13211225 tier2-promotions=92 tier2-dispatches=13160257 code-bytes=689268
  [Tiered JIT Rejects] total=432 meta-missing=221 too-small=26 node-limit=19 gvar-unbound=2 callee-captured=154 callee-unsafe-extern=10
  ```
- **定量的知見 ＆ 後続 Issue（`#1083` / `#1092` 等）向け発見事項**:
  1. **Tier-1 昇格拒否内訳 (`total=432`)**: 最多は **`meta-missing=221` (51.2%)**、次いで **`callee-captured=154` (35.6%)**、`too-small=26` (6.0%)、`node-limit=19` (4.4%)、`callee-unsafe-extern=10` (2.3%)、`gvar-unbound=2` (0.5%) となった。`#1092` 対象の `too-small` (26 件) より、上位 2 要因（`meta-missing` と `callee-captured` 合計 375 件 = **86.8%**）のインパクトが遥かに大きいことが判明した。
  2. **既存 `callee-captured` バグの特定 (`#1083` / `#1092` 向け追跡)**: [bytecode_vm.scm](../src/vm/bytecode_vm.scm#L1601-L1604) (`%vm-run-core`) がトップレベル実行時に `init-env = (cons init-fvec '())`（ローカル変数 0 個でも `'#()` を含む 1 要素リスト）を渡しているため、すべてのトップレベル `(define (f x) ...)` が非空 `vm-closure-env` `(#())` を保持する。その結果、[compile_and_go.scm](../src/driver/compile_and_go.scm#L1451-L1453) (`%cng-collect-tier1-closure`) の `(null? (vm-closure-env val))` 判定がトップレベル callee に対して常に `#f` となり、純粋なトップレベル helper を呼ぶ呼び出し元がすべて `callee-captured` として誤拒否されていた（挙動不変原則のため `#1091` では未修正のまま記録）。
  3. **既存 `proteus-cng --cng-whole-module` ブロック事象 (`#1134` / `c4d3775` 起因)**: `--cng-whole-module` で `build/compiler_r7rs_expanded.scm` を実行すると、`run-cogen-cli`（[cogen.scm](../src/workbench/cogen.scm)）が参照する `process-exec` が `eval.scm` / `proteus_host_export_table` に未公開であるため `CWE-829: Unresolved external symbol in JIT slab -> "proteus_fn_process_exec"` で停止する。ABI・外部シンボル公開面のセキュリティ精査を要するため、専用後続 Issue にて分離対応する契約とし `#1091` では変更しない。

### Issue #1092 完了後再計測（推移閉包 Tier-1 昇格修正 ＆ `(< sz 6)` A/B 検証 — `2026-12-17`）
- **対象 Issue**: [Issue #1092](../docs/issues/closed/1000-1499/1092-review-tier1-promotion-minimum-size-condition.md)（[bytecode_vm.scm](../src/vm/bytecode_vm.scm) `%vm-run-core` `num-locals=0` 時 `init-env='()` 化、[compile_and_go.scm](../src/driver/compile_and_go.scm) `%cng-tier1-env-empty?` 導入 ＆ `(< sz 6)` 設計根拠確定、[bytecode_compiler.scm](../src/vm/bytecode_compiler.scm) `%vm-compile-lambda` レキシカルシャドウイング保護全手続き適用）
- **マイクロベンチ ＆ `(< sz 6)` 定量 A/B 比較（5 回試行中央値・`bin/proteus --mode=tiered`）**:
  - **Pre-fix**: 現行コード（`#1091` 時点）
  - **Cond A (`(< sz 6)` 維持・採用)**: 上記 3 ファイルのバグ修正のみ適用（単体極小葉関数 `(< sz 6)` 除外を維持、推移 BFS インライン展開は非制限）
  - **Cond B (`(< sz 0)` 実験・不採用)**: Cond A ＋ 単体極小葉関数のサイズ制限解除

| Workload | Pre-fix Median (ms) | Cond A (`< 6`) Median (ms) | Cond B (`< 0`) Median (ms) | Pre → Cond A Rejects / Notes |
| :--- | ---: | ---: | ---: | :--- |
| **`inc_300k`** (`(+ x 1)` 300k) | 73.99 | 71.75 (`prom=0`, `too-small=1`) | **64.33** (`prom=1`) | Cond B のみ昇格（~7 ms 差） |
| **`chain_tiny_300k`** (5 段, `f5=(+ x 1)`) | 207.86 | **70.66** (`prom=1`, `2.94×`) | 72.50 (`prom=1`) | `too-small=1, callee-captured=5` → **`total=0`** |
| **`chain_larger_300k`** (5 段, `f5=(+ (* x 3) 1)`) | 207.07 | **69.25** (`prom=1`, `2.99×`) | 73.57 (`prom=1`) | `callee-captured=5` → **`total=0`** |
| **`fib_36`** | 119.86 | **125.50** (`+4.7%`) | 128.00 | `total=0`, `code-bytes=2734`, `<10%` 退行なし |
| **`loop_100m`** | 192.28 | **182.60** (`-5.0%`) | 191.43 | `total=0`, `code-bytes=2713`, `<10%` 退行なし |

- **Suite 2 5 回中央値再計測 (`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`, `tier1-threshold=8192`)**:

| Engine / Config | Median (s) | Mean (s) | Min..Max (s) | Peak RSS (MiB) | vs Gauche | ASM SHA-256 |
| :--- | ---: | ---: | :---: | ---: | ---: | :--- |
| **Proteus `--mode=tiered` (Cond A 採用, 5 trials)** | **13.680** | 13.701 | 13.589..13.884 | 297.8 | 1.47x | `9dec466520c9` |
| Proteus `--mode=tiered` (Cond B 実験, 3 trials) | 13.249 | 13.334 | 13.176..13.578 | 302.9 | - | `9dec466520c9` |
| **Proteus `--vm` (`proteus-vm`, 5 trials)** | **17.873** | 17.903 | 17.849..18.015 | 187.6 | 1.92x | `9dec466520c9` |
| **Gauche (`gosh`, 5 trials)** | **9.315** | 9.307 | 9.194..9.375 | 206.9 | 1.00x | `9dec466520c9` |

- **Suite 2 `--stats` 診断差分（`#1091` → `#1092` Cond A）**:
  - **#1092 Cond A (`13.576s`, `code-bytes=1,257,298`)**:
    ```text
    [Tiered JIT Stats] tier=fast promotions=175 dispatches=11922275 tier2-promotions=137 tier2-dispatches=11819021 code-bytes=1257298
    [Tiered JIT Rejects] total=378 meta-missing=245 too-small=23 node-limit=43 fn-limit=6 callee-meta-missing=24 callee-unsafe-extern=10 compile-error=25 invalidated=2
    ```
  - **#1092 Cond B 実験値（参考, `code-bytes=1,367,433`）**:
    `promotions=198 dispatches=16528732 tier2-promotions=160 tier2-dispatches=16413702 code-bytes=1367433` / `Rejects total=355`（`too-small=0`）
  - **改善および結論**:
    1. `callee-captured` が **`154 → 0`（100% 解消）** に低下し、実昇格関数数が **`119 → 175`（+47.1%）**・Tier-2 昇格数が **`92 → 137`（+48.9%）** へ増加。
    2. Cond B（`(< sz 6)` 解除）は 23 個の単体極小葉関数を追加コンパイルし `code-bytes` を `+110 KB`（`+8.8%`）・Peak RSS を `+5.1 MiB` 増加させた一方、`chain_tiny_300k`・`chain_larger_300k`・`fib_36`・`loop_100m` のすべてで Cond A より僅かに遅く、Suite 2 でも `3.1%` 差に留まった（現在の主律速は `meta-missing=245` / `node-limit=43` / `compile-error=25`）。
    3. よって **5 段チェーン除外の真因は `callee-captured=5` のトップレベルクロージャ環境バグであり、`(< sz 6)` 自体は推移 BFS インライン展開を妨げない健全なコスト対効果ガードとして維持（Cond A 採用）** することを確定した。

### Issue #1083 完了後再計測（Tier-1 → VM アップコール・トランポリン ＆ 高階関数／非インライン callee 昇格 — `2026-12-17`）
- **対象 Issue**: [Issue #1083](../docs/issues/closed/1000-1499/1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md)（[bytecode_vm.scm](../src/vm/bytecode_vm.scm) Pure Scheme ホスト公開トランポリン `%vm-tier1-upcall-{0,1,2,3,n}` ＆ 非アロケート Tier-1 直接呼び出し経路・燃料・深度・例外ガード、[bytecode_compiler.scm](../src/vm/bytecode_compiler.scm) 高階仮引数／ローカル／複合ヘッド許可 ＆ `%tier1-upcall` メタ付与、[compile_and_go.scm](../src/driver/compile_and_go.scm) AST 書換 `%cng-tier1-rewrite-upcalls`・BFS 未インライン callee (`fn-limit`/`callee-meta-missing`/callee 側 `node-limit`/`gvar-limit`) ライブセル upcall フォールバック・`%cng-register-live-val!` リサイズ CSE バグ修正、[jit.scm](../src/driver/jit.scm) `proteus_host_export_table` 公開 ＆ `--stats` `upcalls=<N>`、バックエンド・LIR・コンパイラパス変更ゼロ `check_scheme_no_diff = 0`）
- **マイクロベンチ（5 回試行中央値・`bin/proteus --mode=tiered` vs `#1092` Cond A / Gauche 0.9.15）**:

| Workload | Before (#1092) (ms) | After (#1083) (ms) | Gauche `gosh` (ms) | Speedup / Change | Tiered `--stats` / Notes |
| :--- | ---: | ---: | ---: | ---: | :--- |
| **`closure(1M)`** (`iter 1M (lambda (x) (+ x 1))`) | 232.05 (`prom=0`) | **35.85** (`all=35.47..37.93`) | 33.95 | **6.47×** (`vs gosh 1.06x`) | `prom=2 disp=999970 code=5437 upcalls=999969`, `Rejects total=0` |
| **`compose(1M)`** (`(compose inc1 inc2)` 1M) | - (Tier-0 VM) | **359.75** (`all=352.18..390.48`) | 52.12 | - | `prom=1 disp=1 code=2996 upcalls=999969` (`Rejects: meta-missing=1 too-small=2`) |
| **`fib(36)`** (`14930352`) | 125.50 | **117.48** (`all=115.55..123.24`) | - | **-6.4%** (退行なし) | `prom=1 disp=32 code=2734 upcalls=0`, `Rejects total=0` |
| **`loop_count(100M)`** (`100000000`) | 182.60 | **175.80** | - | **-3.7%** (退行なし) | `prom=1 disp=5 code=2713 upcalls=0`, `Rejects total=0` |

- **Suite 2 5 回中央値再計測 (`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`, `tier1-threshold=8192`)**:

| Engine / Config | Median (s) | Mean (s) | Min..Max (s) | Peak RSS (MiB) | vs Gauche | ASM SHA-256 |
| :--- | ---: | ---: | :---: | ---: | ---: | :--- |
| **Proteus `--mode=tiered` (#1083, 5 trials)** | **13.424** | 13.539 | 13.418..13.885 | **291.7** | **1.44x** | `9dec466520c9` |
| **Proteus `--vm` (`proteus-vm`, 5 trials)** | **17.984** | 17.999 | 17.891..18.116 | 187.8 | 1.93x | `9dec466520c9` |
| **Gauche (`gosh`, 5 trials)** | **9.337** | 9.473 | 9.186..9.843 | 206.7 | 1.00x | `9dec466520c9` |

- **Suite 2 `--stats` 診断差分（`#1092` Cond A → `#1083`）**:
  - **#1083 (`15.519s` `--stats` 有効時 / `13.424s` 計測本戦, `code-bytes=1,842,899`)**:
    ```text
    [Tiered JIT Stats] tier=fast promotions=228 dispatches=14726527 tier2-promotions=169 tier2-dispatches=13163883 code-bytes=1842899 upcalls=7830427
    [Tiered JIT Rejects] total=302 meta-missing=210 too-small=16 node-limit=16 callee-unsafe-extern=19 compile-error=38 invalidated=3
    ```
  - **改善および知見**:
    1. `fn-limit`（`6 → 0`）・`callee-meta-missing`（`24 → 0`）が完全に解消され、`node-limit` も **`43 → 16`（-62.8%）**・総拒否数 **`378 → 302`（-20.1%）** へ減少。昇格関数数は **`175 → 228`（+30.3%）**・Tier-2 昇格数は **`137 → 169`（+23.4%）** へ増加し、実行中に **`7,830,427` 回の upcall** を 100% ビット完全一致（SHA-256 `9dec466520c9`）で完遂した。
    2. Suite 2 中央値は `#1092` 対比 **`13.680 s → 13.424 s`**、Peak RSS は **`297.8 → 291.7 MiB`（-6.1 MiB）** へ改善した一方、`compile_r7rs_expanded` 上のホットループで Tier-1 ↔ ホスト間トランポリンを 783 万回往復するコスト（特にキャプチャクロージャ呼び戻し・VM 再入）が上乗せされたため、`closure(1M)` の `6.47×` 改善に比べてコンパイラ自身の壁時計短縮は `-1.9%` に留まった（[Issue #1084](../docs/issues/closed/1000-1499/1084-support-captured-closure-promotion-and-loop-osr-in-tiered-jit.md) で捕捉クロージャ直接昇格とループ OSR を実装）。
    3. 全対象を 100% 検証する過程で、AOT コンパイラ CSE が条件付き `(set-car! *cng-live-env-vals* new-vec)` を跨いで旧ベクタ参照を再利用し、65 個目のライブセル登録（Promotion #90 `contify-subst-bindings`）時に範囲外書込を引き起こす既存リサイズパターンを発見・修正（[compile_and_go.scm](../src/driver/compile_and_go.scm) `%cng-register-live-val!` + Group 17.7 で永続回帰防止）。

### Issue #1084 完了後再計測（キャプチャ済みクロージャ昇格 ＆ ループバックエッジ OSR — `2026-12-17`）

- **対象 Issue**: [Issue #1084](../docs/issues/closed/1000-1499/1084-support-captured-closure-promotion-and-loop-osr-in-tiered-jit.md)
- **変更箇所**:
  - [bytecode_isa.scm](../src/vm/bytecode_isa.scm): `vm-make-proto` / `vm-proto?` を `15 → 16` スロットへ拡張（スロット `15` = `osr-table`、`vm-proto-osr-table` / `vm-proto-set-osr-table!` 追加、`*vm-op-max* = 63` 不変）。
  - [bytecode_compiler.scm](../src/vm/bytecode_compiler.scm): `%vm-tier1-partition-captures`・`%vm-collect-set-vars` で非 `set!` 外側レキシカル捕捉 `(sym depth slot)` を抽出し、末尾専用 `named-let` で `osr-table` 記述子（`loop-pc`, `exit-pc`, `vars`, `slots`, `cap-locs`, `osr-meta`）を収集。
  - [compile_and_go.scm](../src/driver/compile_and_go.scm): `%cng-compile-tier1-plan!` を抽出し、trailing `arg-buf` スロット渡し（`arity .. arity + n-caps - 1 <= 8`）の 6 要素キャッシュと `%cng-promote-vm-osr-loop!` を実装。
  - [bytecode_vm.scm](../src/vm/bytecode_vm.scm) & [jit.scm](../src/driver/jit.scm): `*vm-osr-threshold* = 256` で `*vm-op-jmp*` バックエッジ OSR と `vm-closure-env` キャプチャ高速経路を実装し、`--stats` に `osr-promotions=<N> osr-dispatches=<N>` を出力。
- **マイクロベンチマーク再計測（`bin/proteus --mode=tiered --fuel unlimited`、5 回試行中央値）**:

| Workload | #1083 (ms) | #1084 (ms) | Speedup vs #1083 | DoD 目標 | `--stats` / `--rejects` 要約 |
| :--- | ---: | ---: | ---: | :--- | :--- |
| **`sieve_1m_named_let`** | 305.97 | **52.21** | **5.86×** | `<= 60 ms` (PASS) | `osr-promotions=2 osr-dispatches=56 code-bytes=7031`, `Rejects total=0` |
| **`sieve_1m_internal_def`** | 459.22 | **63.29** | **7.26×** | `<= 65 ms` (PASS) | `promotions=2 dispatches=78499 tier2-promotions=1 upcalls=78487`, `Rejects total=0` |
| **`make_adder_1m`** | 145.56 | **45.62** | **3.19×** | `<= 50 ms` (PASS) | `promotions=2 dispatches=999970 upcalls=999969`, `Rejects total=0` |
| **`compose_1m`** | 357.24 | **112.24** | **3.18×** | `<= 130 ms` (PASS) | `promotions=4 dispatches=2999908 upcalls=2999907`, `Rejects total=0` |
| **`single_call_loop_10m`** | 835.36 | **40.10** | **20.83×** | `<= 60 ms` (PASS) | `osr-promotions=1 osr-dispatches=1 code-bytes=2943`, `Rejects total=0` |
| `closure_1m` (回帰監視) | 35.85 | **36.24** | 0.99× (+1.1%) | `<= 10%` 退行内 | `[37.83, 36.06, 36.21, 36.91, 36.24]`, `Rejects total=0` |
| `fib_36` (回帰監視) | 117.48 | **123.67** | 0.95× (+5.3%) | `<= 10%` 退行内 | `[135.23, 124.18, 121.05, 121.76, 123.67]`（vs #1092 `125.50 ms` は `-1.5%`） |
| `loop_100m_osr` (単発100M) | 175.80 | **180.54** | 0.97× (+2.7%) | `<= 10%` 退行内 | `[180.17, 202.94, 179.92, 184.11, 180.54]`, `osr-promotions=1 osr-dispatches=1` |

- **Suite 2 5-Trial 計測結果（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`）**:

| Mode | Median | Mean | Min..Max | Peak RSS | vs Gauche | Parity (`tiered == vm == gosh`) |
| :--- | ---: | ---: | --- | ---: | ---: | :--- |
| **`proteus --mode=tiered` (`th=8192`)** | **14.618s** | 14.639s | 14.516..14.805s | **303.7 MiB** | **1.61x** | **PASS** (SHA-256 `9dec466520c9...`) |
| **`proteus --mode=vm`** | **17.527s** | 17.494s | 17.315..17.585s | 190.2 MiB | 1.93x | **PASS** (SHA-256 `9dec466520c9...`) |
| **Gauche `gosh`** | **9.085s** | 9.107s | 8.987..9.216s | 206.7 MiB | 1.00x | Reference (SHA-256 `9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002`) |

- **Suite 2 `--stats` 診断差分（`#1083` → `#1084`）**:
  - **#1084 (`14.606s` `--stats` 有効時, `code-bytes=2,599,094`)**:
    ```text
    [Tiered JIT Stats] tier=fast promotions=232 dispatches=13996974 tier2-promotions=166 tier2-dispatches=12768211 code-bytes=2599094 upcalls=8187889 osr-promotions=161 osr-dispatches=309826
    [Tiered JIT Rejects] total=235 meta-missing=126 too-small=18 node-limit=19 callee-unsafe-extern=27 compile-error=39 invalidated=6
    ```
  - **改善および知見**:
    1. キャプチャ済みクロージャ昇格とループ OSR により、`meta-missing` 拒否が **`210 → 126`（-40.0%）**・総拒否数が **`302 → 235`（-22.2%）** へさらに減少し、新たに **`161` 個のホット `named-let` ループが OSR 昇格（`309,826` 回ディスパッチ）** された。
    2. 全 `compile_r7rs_expanded` 自己コンパイル出力は Gauche / VM / Tiered 3 者間で SHA-256 `9dec466520c96be2b3d79dd7778f7c8c7de1eba1a0167b4d12353f71f85a5002` の完全一致を維持し、マイクロベンチ 5 課題もすべて DoD 上限以下（対 #1083 で `3.18×〜20.83×`、単発/シーブは Gauche も撃破）を達成した。
    3. 全品質ゲート: `make test_bootstrap_diagnostics`（Group 1–18 `78/78`）・`make test_tiered_tier1_srfi_promotion`（4 モード＋AOT ELF）・`make check_scheme_no_diff`（`0 diff`）・`./bootstrap.sh`（`stage2-modular == stage3-modular` SHA-256 `650e7326e6371290ef124ce0a07924174d75fb4d51bd557b3999f195997463c4`）・`make test_fast`・`make test_r7rs_jit_cng`（`923/923 × 4` + `#1063` 4/4）すべて PASS。

### Issue #1085 完了後再計測（bin/proteus-vm ネイティブ・ジャンプテーブル化 ＆ Direct-Threaded 末尾複製 — `2026-12-17`）

- **対象 Issue**: [Issue #1085](../docs/issues/closed/1000-1499/1085-add-native-jump-table-dispatch-for-proteus-vm.md)
- **変更箇所**:
  - [027_desugar_conditionals.scm](../src/frontends/scheme/027_desugar_conditionals.scm): `desugar-case-small-fixnum?` を追加し、`[-2^30, 2^30-1]` の exact small fixnum に対して `(eq? k d)` を生成（inexact `0.0` や bignum は `eqv?` を維持）。
  - [126_lir_control.scm](../src/lir/126_lir_control.scm): 密 exact-fixnum 分岐鎖を単一 fixnum タグ検査＋`%sar %ret (repr-fixnum-shift)`＋LIR `(%switch %ret def-lbl cases)` へ降格（ゼロスピル版 `lir-compile-int-switch-ex` 含む）。
  - [140c_x86_layout.scm](../src/backends/x86_64/140c_x86_layout.scm): Scheme モード時に `.section .rodata.<jt-lbl>,"a",@progbits` へ W^X 読み取り専用ジャンプテーブルを出力（C99 `'c-tu` は `.data` のまま不変）。
  - [143b_x86_peephole_cf.scm](../src/backends/x86_64/143b_x86_peephole_cf.scm): Stage B Direct-Threaded 末尾ディスパッチ複製（`jne`/`jnz`/`ja` 許容・全 73 箇所へ `jmp qword ptr [r11 + rax*8]` を展開）。
  - [bytecode_vm.scm](../src/vm/bytecode_vm.scm): `%vm-execute-proto-core` の 5〜6 段二分木分岐を 64 命令（`0..63`）＋`(else ...)` のフラットな `(case (vector-ref code pc) ...)` へ刷新。
- **`bin/proteus-vm --fuel unlimited` マイクロベンチ段階比較（A/B 実測、`2026-12-17`）**:

| Workload | #1084 前 (ms) | Stage A 共有テーブル (ms) | Stage B Direct-Threaded (ms) | Stage B+ Zero-Spill (ms) | vs 変更前 | 備考（#1085 / #1086 境界） |
| :--- | ---: | ---: | ---: | ---: | ---: | :--- |
| **`loop_100m`** | 5,602.19 | 5,443.94 | 5,517.62 | **5,069.04** | **-9.5%** | 残余は [Issue #1086](../docs/issues/closed/1000-1499/1086-optimize-proteus-vm-loop-registers-accumulator-and-superinstructions.md) の 6 引数ループスピル支配 |
| **`fib_36`** | 5,722.97 | 5,354.35 | 5,438.41 | **4,877.25** | **-14.8%** | DoD `<= 4,900 ms` 達成 |
| **`sieve_1m_named_let`** | 468.84 | 427.68 | 415.57 | **404.38** | **-13.7%** | `[393.02..415.12]` |
| **`list_sum_200k`** | 452.29 | 424.41 | 431.95 | **411.13** | **-9.1%** | `[389.84..416.64]` |

- **Suite 2 5-Trial 計測結果（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`、Stage B+）**:

| Mode | #1084 Median | #1085 Median | 改善率 | Mean | Min..Max | Peak RSS | vs Gauche | Parity |
| :--- | ---: | ---: | ---: | ---: | --- | ---: | ---: | :--- |
| **`proteus-vm`** | 17.527 s | **15.416 s** | **-12.0%** | 15.471 s | 15.323..15.676s | **189.9 MiB** | **1.73x** | **PASS** (SHA-256 `9dec466520c9...`) |
| **`proteus --mode=tiered` (`th=8192`)** | 14.618 s | **13.482 s** | **-7.8%** | 13.751 s | 13.442..14.749s | 306.9 MiB | **1.51x** | **PASS** (SHA-256 `9dec466520c9...`) |
| **Gauche `gosh`** | 9.085 s | **8.903 s** | — | 8.916 s | 8.860..9.013s | 206.7 MiB | 1.00x | Reference (`9dec466520c9...`) |

- **アセンブリ検証 ＆ 品質ゲートサマリー**:
  - `build/proteus_vm.s`（`proteus_fn__pctvm_execute_proto_core`）に `.section .rodata..L_jt_0,"a",@progbits`（64 `.quad` エントリ）および **73 箇所** の Direct-Threaded 11 命令ディスパッチ（`and r10d, 3` / `jne` / `sar rax, 2` / `cmp rax, 63` / `ja` / `lea r11, [rip + .L_jt_0]` / `jmp qword ptr [r11 + rax*8]`）を確認（従来の `op` スタックスピルおよび 5〜6 段二分木比較は完全消滅）。
  - 全品質ゲート: `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`（`0 diff`）・`./bootstrap.sh`（`stage2-modular == stage3-modular` SHA-256 `2a420b6b66990e5b23c03d4ceecde45aa42975595e79d3d5b8769e3755ffcd4e`）・`make test_bytecode_vm`（4/4）・`make test_bootstrap_diagnostics`（Group 1–19 **82/82**）・`make test_tiered_tier1_srfi_promotion`・`make test_c`・`make test_fast`（`test_126_lir_control.scm` 15/15 含む）・`make test_r7rs_jit_cng`（`923/923 × 4` + `#1063` 4/4）すべて PASS。

### Issue #1086 完了後再計測（ループ不変状態昇格・`val0` アキュムレータ・スーパー命令 `64..81`・インラインライトバリア除去 — `2026-12-18`）

- **対象 Issue**: [Issue #1086](../docs/issues/closed/1000-1499/1086-optimize-proteus-vm-loop-registers-accumulator-and-superinstructions.md)
- **変更箇所**:
  - [125_lir_continuation.scm](../src/lir/125_lir_continuation.scm): Path-3 `%cont-call` 汎用転送で `cont-unchanged-self-arg?` による不変自己渡し引数の退避・書き戻し除去 ＆ 単一変更スロットの直接書き込み化（`make check_scheme_no_diff = 0 diff`）。
  - [140a_x86_isel.scm](../src/backends/x86_64/140a_x86_isel.scm): `%store` の GC ライトバリア前に即時値タグスキップ `test <reg8>, 1; jnz .L_wb_slow_*`（`*x86-cold-asm-insts*` コールド領域アウトライン付き）を実装。
  - [bytecode_isa.scm](../src/vm/bytecode_isa.scm): `*vm-op-max* = 81`（命令 `64..81` 追加）と `vm-op-size`・3 パス静的検証 `verify-bytecode-proto` を拡張。
  - [bytecode_compiler.scm](../src/vm/bytecode_compiler.scm): R7RS 非シャドー条件付きの比較分岐・単項・算術融合（`64..79`）および `named-let` 末尾呼び出し向けのトポロジカル直接ローカル更新スケジューラ `%vm-try-emit-direct-loop-step!`（`80..81`）を追加。
  - [bytecode_vm.scm](../src/vm/bytecode_vm.scm): `consts` / `gcache` ループ不変状態昇格、Top-of-Stack アキュムレータ `val0`、`req-fuel-box` インラインガード（無制限時の外部呼び出し削減）、命令 `64..81`（後方分岐 `%vm-backjump-fuel!` 付き）を実装。
  - [test_bytecode_vm_verifier.scm](../tests/compiler/test_bytecode_vm_verifier.scm) ＆ [test_bootstrap_diagnostics.sh](../tests/compiler/test_bootstrap_diagnostics.sh): 境界不正オペコード検査（`82` = `*vm-op-max* + 1`）および新命令群の静的検証テストを追加。
- **`bin/proteus-vm --fuel unlimited` マイクロベンチ比較（5 回試行中央値、`2026-12-18`）**:

| Workload | #1085 (ms) | #1086 第1パス (ms) | #1086 最終 (ms) | vs #1085 | 最終 5 試行 (ms) | DoD / 参考値 |
| :--- | ---: | ---: | ---: | ---: | --- | :--- |
| **`loop_100m`** | 5,069.04 | 2,922.31 | **1,747.70** | **-65.5% (2.90×)** | `[1714.86, 1938.42, 1752.05, 1714.30, 1747.70]` | DoD `< 2,500 ms` 大幅達成（Gauche `-r7` 約 `1,543 ms`） |
| **`fib_36`** | 4,877.25 | 2,999.05 | **3,129.82** | **-35.8% (1.56×)** | `[3465.25, 3129.82, 3293.03, 3091.32, 3085.62]` | 第1パス `2,999.05 ms` |
| **`sieve_1m_named_let`** | 404.38 | 248.31 | **260.02** | **-35.7% (1.55×)** | `[225.81, 293.22, 260.02, 271.92, 233.57]` | `min 225.81 ms` |
| **`list_sum_200k`** | 411.13 | 31.50 | **31.95** | **-92.2% (12.87×)** | `[33.58, 34.06, 31.95, 30.80, 29.62]` | Gauche `-r7` (`49.92 ms`) を **1.56×** 撃破 |

- **Suite 2 5-Trial 最終計測結果（`python3 benchmarks/bench_suite2.py --trials 5 --warmup 1`）**:

| Mode | #1085 Median | #1086 Median | 改善率 | Mean | Min..Max | Peak RSS | vs Gauche | ASM Parity (`tiered == vm == gosh`) |
| :--- | ---: | ---: | ---: | ---: | --- | ---: | ---: | :--- |
| **`proteus-vm`** | 15.416 s | **8.010 s** | **-48.0% (1.92×)** | 7.988 s | 7.902..8.066s | **185.3 MiB** | **1.10x** | **PASS** (SHA-256 `3f48b74399e5b71f...`) |
| **`proteus --mode=tiered` (`th=8192`)** | 13.482 s | **10.718 s** | **-20.5% (1.26×)** | 10.781 s | 10.626..11.062s | 293.0 MiB | **1.47x** | **PASS** (SHA-256 `3f48b74399e5b71f...`) |
| **Gauche `gosh`** | 8.903 s | **7.285 s** | — | 7.268 s | 7.150..7.368s | 206.6 MiB | 1.00x | Reference (`3f48b74399e5b71f...`) |

- **アセンブリ検証 ＆ 品質ゲートサマリー**:
  - `build/proteus_vm.s`（`proteus_fn__pctvm_execute_proto_core`, 18,056 行）にて 82 ケース（`case_lbls=82`, `.L_jt_0` `.quad` = 82 エントリ）、および全 140 箇所のライトバリア呼出に対する `jnz .L_wb_slow_*`（`wb_calls=140`, `wb_jnz=140`）のインライン即時値スキップ＋コールド分離を確認（不変パラメータ自己コピーシャッフル消滅）。
  - 3 段階ブートストラップ（`./bootstrap.sh`、コンパイラ本体パス全 14 モジュール＋`proteus_stdlib`）: `stage2-modular == stage3-modular` SHA-256 `3e286a0c588a001900769668e057a9effb506c153a892cfa5ae00517141e701d` 一致。
  - 最終コード編集後の全回帰・品質ゲート: `make verify_zero_gauche`, `make lint_sexpr`（417/417）, `make test_lint_sexpr`（23/23）, `make test_r7rs_traceability`, `make check_scheme_no_diff`（`0 diff`）, `make -j4 jit cng vm`, `make test_bytecode_vm`（4/4, 11/11 静的検証含む）, `bash tests/compiler/test_bootstrap_diagnostics.sh`（Group 1–19 **82/82**）, `make test_tiered_tier1_srfi_promotion`, `make test_gc_hybrid`, `make test_gc_stress`, `make test_exceptions`, `make test_call_cc`, `make test_c`（143/143）, `make test_fast`, `make test_r7rs_jit_cng`（`923/923 × 4` + `#1063` 4/4）すべて PASS。

### Issue #1149 完了後再計測（(proteus net tcp/http) 外部 .sld 分離 — `2026-12-20`）

- **対象 Issue**: [Issue #1149](../docs/issues/closed/1000-1499/1149-decouple-proteus-net-libraries-to-external-sld-with-vm-jit-cng-parity.md)
- **主な変更箇所**:
  - [scripts/gen_lib_registry_core.scm](../scripts/gen_lib_registry_core.scm) / [scripts/gen_lib_registry.scm](../scripts/gen_lib_registry.scm): `--mode=keep-fn` を追加し、`build/gen_proteus_net_keep.scm` を SSOT 自動生成化。
  - [mk/build.mk](../mk/build.mk): 既定 `PROTEUS_STATIC_EMBED=0` 時に `build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` から `$(PROTEUS_NET_LIBS)` を除外（`=1` 単一バイナリ互換も維持）。
  - [lib/core/eval.scm](../lib/core/eval.scm) / [src/vm/bytecode_vm.scm](../src/vm/bytecode_vm.scm) / [src/driver/vm_main.scm](../src/driver/vm_main.scm): `%eval-set-library-body-eval-hook!`・`%eval-set-library-finalize-hook!` および `vm-bind-env-closures!` を追加し、外部 `.sld` のバイトコード実行＋`gcache` 事前束縛＋Tier-1/2 JIT 昇格を実現。
  - [src/driver/compile_and_go.scm](../src/driver/compile_and_go.scm) / [src/driver/jit.scm](../src/driver/jit.scm) / [src/core/helpers.scm](../src/core/helpers.scm) / [src/frontends/scheme/010_library.scm](../src/frontends/scheme/010_library.scm): 外部インポート時の `cng-compile-whole-module-slab` 自動ルーティング、`*helpers-extra-baked-library-pred*` フック追加。
  - [lib/proteus/net/http.sld](../lib/proteus/net/http.sld) / [lib/proteus/net/tcp_impl.scm](../lib/proteus/net/tcp_impl.scm) / [lib/scheme/json.sld](../lib/scheme/json.sld) / [lib/srfi/180.sld](../lib/srfi/180.sld): 不足インポート補完と `(%tcp-sleep-ms 10)` への置換による CNG フォールバック解消。
- **バイナリサイズ比較（既定 `PROTEUS_STATIC_EMBED=0`）**:

| Binary | Before (embedded AOT) | After (`PROTEUS_STATIC_EMBED=0`) | 差分 | `nm` (`tcp_serve_\|http_serve_`) |
| :--- | ---: | ---: | ---: | :---: |
| **`bin/proteus`** | 25,184,000 B | **25,034,512 B** | **-149,488 B (-0.59%)** | **0** |
| **`bin/proteus-vm`** | 8,811,976 B | **8,643,496 B** | **-168,480 B (-1.91%)** | **0** |

  - `PROTEUS_STATIC_EMBED=1` 切替検証（`bin/proteus-vm`）: `nm` = **14**、`test_proteus_net_libs.scm` **PASS**（検証後 `=0` へ復元確認）。
- **コールド起動時間比較（5 回試行中央値、`(import (scheme base) (proteus net tcp) (proteus net http))`）**:

| Mode | Before (embedded AOT) | After (external `.sld`) | 5 試行 (ms) | #1150 への引き継ぎ所見 |
| :--- | ---: | ---: | --- | :--- |
| **`tiered`** | 3.35 ms | **12.44 ms** | `[12.93, 12.43, 13.16, 11.99, 12.44]` | `.ubc` 永続化キャッシュで短縮対象 |
| **`cng`** | 16.89 ms | **169.61 ms** | `[169.61, 172.5, 174.11, 166.47, 165.18]` | 初回 whole-module スラブ生成（`.ucng` キャッシュ最優先対象） |
| **`trace`** | 3.44 ms | **8.35 ms** | `[9.68, 8.41, 7.9, 8.35, 8.02]` | 外部 `.sld` パース分（`+4.91 ms`） |
| **`eval`** | 3.70 ms | **8.58 ms** | `[9.11, 8.58, 8.68, 8.01, 8.5]` | 外部 `.sld` パース分（`+4.88 ms`） |
| **`vm`** | 1.15 ms | **8.51 ms** | `[8.63, 7.85, 7.88, 8.83, 8.51]` | `.ubc` 永続化キャッシュで短縮対象 |

- **M2 並行 HTTP/1.1 比較（`c=64`, `warmup=300ms`, `duration=1500ms`, `errors=0`）**:

| Mode | Before req/s (embedded AOT) | After req/s (external `.sld`) | Requests | p50 (us) | p95 (us) | p99 (us) | RSS | 備考 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :--- |
| **`tiered`** | 128,076.1 | **39,506.3** | 59,334 | 1,583.0 | 2,049.8 | 2,636.6 | **25.8 MiB** | 外部バイトコード上の Tier-1 JIT 昇格で `vm` 比 **1.91×** |
| **`cng`** | 130,996.0 | **118,437.1** | 177,760 | 493.1 | 916.8 | 1,140.4 | **26.5 MiB** | 外部 `.sld` 実行で埋め込み AOT 比 **90.4%** のスループットを達成 |
| **`vm`** | 128,146.2 | **20,722.0** | 31,158 | 3,112.2 | 3,749.2 | 5,138.4 | **13.7 MiB** | 純バイトコード実行（RSS **-4.7 MiB** vs Before `18.4 MiB`） |

- **品質ゲートサマリー**:
  - `make test_proteus_net_libs`: PASS（ユニット 5 モード + AOT、3 サーバ × 5 モード E2E、ゼロ埋め込み `nm`: `bin/proteus=0, bin/proteus-vm=0`、無再ビルド 5 モードホットリロード）。
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_compiler_kernel_boundary check_scheme_no_diff`: 全 PASS（516 ファイル, 27 テスト, 168 `.sld` + 66 `.scm`, `0 diff`）。
  - `make test_gen_lib_registry test_library_search_path test_proteus_workbench_libs test_tiered_tier1_srfi_promotion test_m2_concurrent_http test_m2_multiworker_http test_eval_fallback_and_fuel`: 全 PASS。
  - `./bootstrap.sh`: `stage2-modular == stage3-modular`（SHA-256 `ec2604b05b759994eb7e024b39924ca92af332ff9c2c8d53c1f444831dbc5ad8`）。
  - `make test_fast`: PASS / `make test_verify_regression`: **73/73 PASS** / `make test_r7rs_aot`: **923/923 PASS** / `make test_r7rs_jit_cng`: **923/923 × 4** + `#1063` 4/4 PASS。
  - 注記: `#1149` 以前の `bin/proteus-vm` / `bin/proteus` は `tcp_impl.scm`・`http_impl.scm` を AOT x86-64 で静的埋め込みしていた。分離後は `vm` が純バイトコード、`tiered` がバイトコード＋Tier-1 JIT、`cng` が whole-module W^X スラブで実行する。コールド起動（特に `cng` の `169.61 ms` および `vm`/`tiered` の `8.5–12.4 ms`）と AOT 分割リンクは後続の [Issue #1150](../docs/issues/closed/1000-1499/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)（`.ubc`/`.ucng` キャッシュ）にて解消済み。

### Issue #1150 完了後再計測（外部ライブラリ `.ubc`/`.ucng` キャッシュ ＆ AOT 分割 `.o` リンク — `2026-12-20`）

- **対象 Issue**: [Issue #1150](../docs/issues/closed/1000-1499/1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
- **主な変更箇所**:
  - [src/vm/ubc_cache.scm](../src/vm/ubc_cache.scm)（新規）: 59-bit fixnum インライン `syntax-rules` SHA-256、`*ubc-sha256-hook*` / `ubc-set-sha256-hook!`、コンパクトバイナリ形式 `UBCLIB02`（84 B 固定ヘッダ + 境界チェック付きバイナリコーデック、全ペイロード SHA-256 先行検証）、CWE-22/59/377 アトミック読み書き、`ubc-make-lib-cache-hooks`。
  - [lib/core/eval.scm](../lib/core/eval.scm): `*eval-library-cache-hooks*`・`%eval-set-library-cache-hooks!`・`*eval-loaded-lib-keys*` を追加し、ヒット時の `include` パース＆コンパイル完全スキップを実現。
  - [src/driver/cli_common.scm](../src/driver/cli_common.scm) / [src/driver/vm_main.scm](../src/driver/vm_main.scm): `PROTEUS_LIB_CACHE_DIR`・`--lib-cache`・`--no-lib-cache` 追加（`..`/NUL 拒否、`"off"` 無効化）。
  - [src/driver/ucng_cache.scm](../src/driver/ucng_cache.scm) / [src/driver/jit.scm](../src/driver/jit.scm): `ucng-collect-include-deps` の外部 `.sld`＋推移的 `include` 収集拡張、`run-cng-execute-opts` 外部インポート経路への `.ucng` 自動キャッシュ接続、`tiered` 向けネイティブ `ucng-sha256-bytevector` フック接続。
  - [mk/build.mk](../mk/build.mk): `src/vm/ubc_cache.scm` 編入、および `test_split_link` への最小カーネル `build/proteus_kernel_stdlib_gc.o`＋ライブラリ別 `.o`/`.sbi` 分割リンク検証追加。
- **コールド vs ウォーム起動時間比較（5 回試行中央値、`(import (scheme base) (proteus net tcp) (proteus net http))`）**:

| Mode | Cold (`--no-lib-cache`) | S 式 `.ubc` v1 (途中計測) | Final Warm (`PROTEUS_LIB_CACHE_DIR`) | 改善倍率 / 備考 |
| :--- | ---: | ---: | ---: | :--- |
| **`cng`** | 204.96 ms | 25.00 ms | **31.55 ms**（静穏時 **23.39–25.00 ms**） | **`compile-ms=0 ucng-cache=hit`（約 6.5–8.1× 高速化）**, `.ucng` 1 件 `182,909 B` |
| **`tiered`** | 14.07 ms | 126.62 ms | **12.27 ms** | **コールド比 -12.8% / v1 比 10.3× 高速化**（`ucng-sha256-bytevector` フック有効）, `UBCLIB02` 2 件 `[53,216, 50,860] B` |
| **`vm`** | 9.46 ms | 125.01 ms | **27.81 ms**（静穏時 **16.44–19.33 ms**） | **v1 比 4.5–7.6× 高速化**（Pure-Scheme SHA-256 の `quotient`/`idiv` コスト支配、下記注記） |
| **`trace`** | 11.24 ms | — | 11.59 ms | キャッシュ非対象（不変） |
| **`eval`** | 16.95 ms | — | 10.97 ms | キャッシュ非対象（不変） |

  - 注記: `proteus-vm`（AOT スタンドアロン VM）はコンパイラ非搭載のため Pure-Scheme FIPS 180-4 SHA-256 を維持している。`src/lir/129_lir_primitives.scm` で `bitwise-arithmetic-shift` が未インラインのため、約 144 KB の検証で約 200 万回の `idiv`（`quotient`）が走り、小規模（38 KB）ライブラリではコールドコンパイル（`9.46 ms`）が上回る。一方 `proteus --mode=tiered` は既存ネイティブ SHA-NI/スカラアクセラレータをフックで共用してコールド比 `-12.8%`、`proteus-cng` は `.ucng` により `6.5–8.1×` の大幅短縮を達成した。`proteus-vm` の `sar` 命令インライン化は後続課題とする。
- **AOT 最小カーネル＋ライブラリ別 `.o`/`.sbi` 分割リンク比較（`make test_split_link`）**:

| Binary | リンク構成 | バイナリサイズ | 差分 | 実行出力 |
| :--- | :--- | ---: | ---: | :--- |
| **`build/test_split_mono_app`** | 一括 `build/proteus_stdlib_gc.o` | 2,343,800 B | — | `SPLIT-OK:126` |
| **`build/test_split_lib_app`** | **`build/proteus_kernel_stdlib_gc.o`** + `lib_a.o` + `lib_b.o` + `app.o` | **1,203,152 B** | **-1,140,648 B (-48.7%)** | `SPLIT-OK:126`（完全一致） |

- **品質ゲートサマリー**:
  - `make test_split_link`: **PASS**（2-split + 最小カーネル分割リンク `-48.7%`）。
  - `make test_lib_cache_and_split_aot`: **PASS**（`vm`/`tiered` 選択的無効化、`cng` miss→hit→stale→hit、1 ビット反転拒否、CWE-22 `..` / CWE-59 シンボリックリンク拒否、`--no-lib-cache` 0 ファイル、`PROTEUS_LIB_PATH` 切替 0 誤ヒット）。
  - `make test_ucng_cache`: **49/49 PASS** / `make test_proteus_net_libs`: **PASS**（5 モード + AOT + 3 サーバ×5 モード + `nm=0` + ホットリロード）。
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_compiler_kernel_boundary check_scheme_no_diff test_library_search_path test_gen_lib_registry test_proteus_workbench_libs`: 全 **PASS**（516 ファイル, 27 テスト, 168 `.sld` + 66 `.scm`, `0 diff`, `test_gen_lib_registry` 42/42）。
  - `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`, SHA-256 `ec2604b05b759994eb7e024b39924ca92af332ff9c2c8d53c1f444831dbc5ad8`）。
  - `make test_fast`: **PASS** / `make test_verify_regression`: **73/73 PASS** / `make test_r7rs_aot`: **923/923 PASS**（17.66s）/ `make test_r7rs_jit_cng`: **923/923 × 4** + `#1063` 4/4 **PASS**。

### Issue #1151 完了後再計測（カーネル ABI バージョニング・宣言的 JIT 契約・Workbench 外部 `.sld` 分離 — `2026-12-20`）

- **対象 Issue**: [Issue #1151](../docs/issues/closed/1000-1499/1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling.md)
- **主な変更箇所**:
  - [lib/core/kernel_abi.scm](../lib/core/kernel_abi.scm)（新規、Layer 0 SSOT）: `*proteus-kernel-abi-version* = 1`、`proteus-kernel-abi-version`、`proteus-kernel-abi-compatible?`、`proteus-validate-abi-decl!`、`*proteus-kernel-pure-prims*` / `*proteus-kernel-alloc-gc-safe-prims*` / `*proteus-kernel-unsafe-prims*`、`proteus-kernel-prim-class`、およびフェイルクローズ静的呼び出しグラフ検証器 `proteus-verify-and-register-jit-hints!`（サイクル検出・深度上限 `64`・`set!`/動的マクロ/`eval`/`load`/`include`/`unsafe`/未知シンボル拒否）。
  - [lib/core/eval.scm](../lib/core/eval.scm) / [src/frontends/scheme/010_library.scm](../src/frontends/scheme/010_library.scm) / [src/vm/ubc_cache.scm](../src/vm/ubc_cache.scm): ランタイム・AOT 双方で `(proteus-abi <min> [<max>])` 検証および `(proteus-jit-hints (safe ...))` 処理を追加（`.ubc` ヒット時もヒント本文を再検証）。`.ubc` キャッシュキーへ `*proteus-kernel-abi-version*` を組み込み。
  - [src/driver/compile_and_go.scm](../src/driver/compile_and_go.scm) / [src/driver/ucng_cache.scm](../src/driver/ucng_cache.scm) / [src/driver/jit.scm](../src/driver/jit.scm) / [mk/build.mk](../mk/build.mk) / [lib/proteus/workbench.sld](../lib/proteus/workbench.sld): `PROTEUS_WORKBENCH_LIBS` を `#1149` パターンで外部 `.sld` 分離（`PROTEUS_STATIC_EMBED=0` 既定ゼロ埋め込み、`=1` 互換維持）。`%cng-tier1-safe-host-extern?` を `proteus-kernel-prim-class` と連携。
  - [mk/test_compiler.mk](../mk/test_compiler.mk) / [Makefile](../Makefile): `verify_kernel_boundary`（`PROTEUS_KERNEL_LIBS` 逆依存 0 件＋`nm` Net/Workbench ゼロ埋め込み）および `test_kernel_abi_and_jit_intrinsics` を新設。
- **バイナリサイズ比較（既定 `PROTEUS_STATIC_EMBED=0`、`lib/core/kernel_abi.scm` ＆ 静的検証器追加後）**:

| Binary | Before (#1150 時点) | After (#1151 時点) | 差分 | `nm` Net + Workbench |
| :--- | ---: | ---: | ---: | ---: |
| **`bin/proteus`** | 25,281,760 B | **25,214,744 B** | **-67,016 B** | **0** |
| **`bin/proteus-vm`** | 8,873,584 B | **8,816,184 B** | **-57,400 B** | **0** |

- **Workbench 外部 `.sld` コールド vs ウォーム起動時間比較（5 回試行中央値、`(import (scheme base) (scheme write) (proteus workbench))`）**:

| Mode | Cold | Warm | 5 試行 (ms) | 備考 |
| :--- | ---: | ---: | --- | :--- |
| **`vm`** | 4.56 ms | 7.30 ms | Cold `[10.64, 4.35, 4.58, 4.56, 4.17]` / Warm `[7.3, 7.74, 7.15, 7.76, 7.18]` | Pure-Scheme SHA-256 検証コスト（#1150 注記と同一要因） |
| **`tiered`** | 7.00 ms | 9.28 ms | Cold `[7.37, 7.0, 6.86, 7.35, 6.76]` / Warm `[10.26, 10.34, 9.28, 8.72, 9.2]` | キャッシュ保存/検証込み |
| **`cng`** | 80.65 ms | **22.62 ms** | Cold `[78.43, 83.25, 78.63, 84.37, 80.65]` / Warm `[22.5, 23.21, 22.62, 22.07, 23.08]` | **3.57× 高速化**（`.ucng` ヒット） |
| **`trace`** | 5.89 ms | 5.68 ms | — | キャッシュ非対象 |
| **`eval`** | 5.94 ms | 5.83 ms | — | キャッシュ非対象 |

- **品質ゲートサマリー**:
  - `make verify_compiler_kernel_boundary verify_kernel_boundary`: **PASS**（`PROTEUS_KERNEL_LIBS` 逆依存 0、`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`［Net + Workbench］）。
  - `make test_kernel_abi_and_jit_intrinsics`: **PASS**（単体 5 モード + E2E `[1]` 6/6, `[2]` 12/12, `[3]` 4/4、`tiered` `promotions=1 dispatches=100 code-bytes=2711 Rejects: total=0`）。
  - `make test_gen_lib_registry`: **43/43 PASS** / `make test_proteus_workbench_libs`: **PASS**（5 モード + AOT ELF + `nm=0` + 5 モードホットリロード `evaluator-hr-1151`）。
  - `make test_proteus_net_libs`: **PASS**（5 モード + AOT + 3 サーバ×5 モード + `nm=0` + ホットリロード `x-hr=1149`）。
  - `make test_lib_cache_and_split_aot`: **PASS**（`test_split_link` `-48.7%` 含む）/ `make test_library_search_path`: **PASS**（全 6 セクション + `PROTEUS_STATIC_EMBED=1 install`）/ `PROTEUS_STATIC_EMBED=1 vm` 互換確認済み（既定 `0` に復帰済み）。
  - `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`, SHA-256 `7c72a549f03be2ba2c29e78d4d8c790112cc783b3a9f88fee352d2a9959df9fb`, `bin/proteus-boot` 更新済み）。
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`: 全 **PASS**（517 ファイル, 27 テスト, 168 `.sld` + 67 `.scm`, `0 diff` baseline=`7cdca65`）。
  - `make test_fast`: **PASS** / `make test_verify_regression`: **73/73 PASS** / `make test_r7rs_aot`: **923/923 PASS**（18.44s）+ `#1064` PASS / `make test_r7rs_jit_cng`: **923/923 × 4**（`bin/proteus` 6.82s, `bin/proteus-cng` 18.45s, `--no-jit` 8.20s, `bin/proteus-vm` 6.96s）+ `#1063` 4/4 **PASS**。

### Issue #1183 完了後再計測（内蔵アセンブラ／ELF64 関数単位セクション保持 ＆ `SHF_GNU_RETAIN` による `--gc-sections` Tree-Shaking 完全有効化 — `2026-12-20`）

- **対象 Issue**: [Issue #1183](../docs/issues/closed/1000-1499/1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)
- **主な変更箇所**:
  - [src/backends/x86_64/144a_x86_assembler.scm](../src/backends/x86_64/144a_x86_assembler.scm): `%assemble-x86-relocatable-impl` を拡張し、`.text.*` / `.data.*` / `.rodata.*` / `.bss.*` の動的サブセクション追跡、`28000` 上限ガード（`SHN_LORESERVE` 対策）、`asm-relax-and-materialize-text-sec!` 切り出し、厳密セクション ID 比較による `rel32` / `sym_diff32` 解決、および第 13 要素 `extra-sections` 出力を追加。
  - [src/backends/common/elf64_builder.scm](../src/backends/common/elf64_builder.scm): `elf64-build-rel-symtab-with-sections`・`O(relocs)` `.rela.*` バケット化・`elf64-build-dynamic-shstrtab`・動的セクションヘッダ／`STT_SECTION` `1..N` 出力、`proteus_globals_sec`（`WAR`）/ `proteus_symtab_sec`（`AR`）への `SHF_GNU_RETAIN`（`#x200000`）付与、および `ET_REL` の `EI_OSABI=3`（`ELFOSABI_GNU`）設定（`ET_EXEC` は `0` 維持）。
  - [tests/backend/test_elf_sections_and_reloc.scm](../tests/backend/test_elf_sections_and_reloc.scm)（Group 7 追加） / [tests/backend/test_gc_sections_tree_shaking.sh](../tests/backend/test_gc_sections_tree_shaking.sh)（新規）: 動的サブセクション・`SHF_GNU_RETAIN`・セクション間リロケーション・`nm` 未使用関数除去・GC/`string->symbol`/`guard`/`call/cc` 統合検証を追加。
- **バイナリサイズ ＆ セクション数比較（Before vs After）**:

| Target | Before (単一 `.text` / 18 sections) | After (関数・クロージャ単位セクション) | 差分 | 備考 |
| :--- | ---: | ---: | ---: | :--- |
| **`hi.scm` + `proteus_kernel_stdlib_gc.o` (GNU `ld --gc-sections`)** | 1,242,784 B | **240,864 B** | **-80.6%** | `proteus_fn_` `812 → 76`（**736 個除去**） |
| **`hi.scm` + `proteus_kernel_stdlib_gc.o` (built-in `--ld`)** | 1,126,656 B | **216,040 B** | **-80.8%** | 実行出力 `hi` 一致 |
| **`build/lint_sexpr`** | 1,400,712 B | **501,512 B** | **-64.2%** | `size` text `1,240,247 → 440,775 B`（**-64.5%**） |
| **`build/verify_r7rs_traceability`** | 2,390,936 B | **703,304 B** | **-70.6%** | 全トレーサビリティ検証 PASS |
| **`build/test_split_lib_app`** | 1,243,424 B | **311,928 B** | **-74.9%** | `SPLIT-OK:126` 一致 |
| **`build/test_split_mono_app`** | 2,388,568 B | **446,216 B** | **-81.3%** | `SPLIT-OK:126` 一致 |
| **`build/proteus_kernel_stdlib_gc.o`** | 2,014,496 B（18 sec） | 2,418,616 B（**3,562 sec**） | +20.1%（中間 `.o`） | `SHF_GNU_RETAIN` `WAR`/`AR`, `ELFOSABI_GNU` |
| **`build/proteus_stdlib_gc.o`** | 4,053,152 B（18 sec） | 4,839,016 B（**6,864 sec**） | +19.4%（中間 `.o`） | 関数・クロージャ単位サブセクション保持 |

- **`proteus_stdlib_init` 強参照監査メモ**: カーネル側 19 件（`lib/core/bitwise.scm` 別名定義・スローパス算術）・フル stdlib 側 99 件の `proteus_fn_*` 参照を確認。`check_scheme_no_diff` `0 diff` を維持するため `.s` 生成は不変とした。
- **品質ゲートサマリー**:
  - `make test_elf_sections_and_reloc`: **80/80 PASS** / `make test_gc_sections_tree_shaking`: **PASS**（全 4 ステップ、`proteus_fn_` `812 → 76`）/ `make test_builtin_ld`: **9/9 PASS** / `make test_differential_elf`: **13/13 PASS** / `make test_split_link`: **PASS** / `make test_in_memory_pipeline`: **6/6 + CLI/セキュリティ PASS**。
  - `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`, SHA-256 `5a148b3e65380fd4a37310b93509cdfbd9d40f14c8bd0d26bdfbb8bc2d325dd6`, 全 14 モジュール＋`proteus_kernel_stdlib` 完全一致、`bin/proteus-boot` 更新済み）。
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_compiler_kernel_boundary verify_kernel_boundary check_scheme_no_diff`: 全 **PASS**（517 ファイル, 27 テスト, 168 `.sld` + 67 `.scm`, `nm` Net+Workbench `0`, `0 diff` baseline=`aadfd13`）。
  - `make test_fast`: **PASS** / `make test_verify_regression`: **73/73 PASS** / `make test_r7rs_aot`: **923/923 PASS**（15.62s）+ `#1064` PASS / `make test_r7rs_jit_cng`: **923/923 × 4**（`bin/proteus` 6.04s, `bin/proteus-cng` 16.25s, `--no-jit` 7.14s, `bin/proteus-vm` 6.30s）+ `#1063` 4/4 **PASS**。

### Issue #1184 完了後再計測（`bin/proteus`・`bin/proteus-vm` モジュラー GC 分割ビルド ＆ ライブラリプロファイル `minimal` / `standard` / `full` — `2026-12-20`）

- **対象 Issue**: [Issue #1184](../docs/issues/closed/1000-1499/1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)
- **主な変更箇所**:
  - [src/core/helpers.scm](../src/core/helpers.scm) / [src/core/c_driver_module_header.scm](../src/core/c_driver_module_header.scm) / [src/driver/driver.scm](../src/driver/driver.scm) / [src/core/primitives.scm](../src/core/primitives.scm) / [src/lir/129_lir_primitives.scm](../src/lir/129_lir_primitives.scm) / [src/backends/x86_64/140e_x86_runtime_stubs.scm](../src/backends/x86_64/140e_x86_runtime_stubs.scm) / [src/backends/x86_64/144a_x86_assembler.scm](../src/backends/x86_64/144a_x86_assembler.scm) / [src/backends/aarch64/150_backend_aarch64.scm](../src/backends/aarch64/150_backend_aarch64.scm) / [src/backends/c/160_backend_c.scm](../src/backends/c/160_backend_c.scm): `(!emit-host-exports #t)` でゲートされたマルチ `.o` 対応 `proteus_hexp_sec`（`"aR"` `SHF_GNU_RETAIN`）＋ `proteus_hexp_bounds`（`__start_proteus_hexp_sec` / `__stop_proteus_hexp_sec`）を導入（`#f` 既定時は通常 AOT 生成物 0 差分）。
  - [src/driver/jit.scm](../src/driver/jit.scm) / [src/driver/ucng_cache.scm](../src/driver/ucng_cache.scm) / [src/driver/compile_and_go.scm](../src/driver/compile_and_go.scm) / [src/driver/proteus_large_keep_template.scm](../src/driver/proteus_large_keep_template.scm): `(%get-hexp-bounds)` 優先解決（`<= 65536` 上限ガード）、`*proteus-large-static-embedded*` 条件 keep-list/埋め込み制御、および Tier-1 JIT R7RS 数値・等価述語リライト `%cng-tier1-rewrite-r7rs-prims` を追加（flonum/rational に対する `(number? x)` / `(real? x)` 等の誤判定修正）。
  - [Makefile](../Makefile) / [mk/sources.mk](../mk/sources.mk) / [mk/build.mk](../mk/build.mk) / [scripts/gen_interp_sbi.scm](../scripts/gen_interp_sbi.scm) / [tests/compiler/test_interp_profiles.sh](../tests/compiler/test_interp_profiles.sh) / [mk/test_compiler.mk](../mk/test_compiler.mk): CWE-20 ホワイトリスト付き `PROTEUS_LIB_PROFILE=minimal|standard|full`（`PROTEUS_STATIC_EMBED=1` で `full` 自動昇格）、18 分割 GC 有効モジュラー並列ビルド（`bin/proteus-vm` と `bin/proteus` で共通 `.o` 共有、`gc_compiler_base_core` のみ `(!emit-host-exports #t)` 付与で `abs` 等 `helpers.scm` シンボルを公開）、および `test_interp_profiles` 自動検証ターゲットを追加。
- **バイナリサイズ比較（Before モノリシック `standard` vs After モジュラー分割ビルド）**:

| Binary / Profile | Before (モノリシック `standard`) | After (`minimal`) | After (`standard` 既定) | After (`full` / `STATIC_EMBED=1`) | 備考 |
| :--- | ---: | ---: | ---: | ---: | :--- |
| **`bin/proteus`** | 25,214,776 B | **18,385,816 B (-27.1%)** | **23,166,392 B (-8.1%)** | 23,434,976 B | `proteus_hexp_sec`: `158,288 B` (`9,893` 件, 上限 `65,536`) |
| **`bin/proteus-vm`** | 8,816,184 B | **4,330,168 B (-50.9%)** | **9,123,128 B** | 9,393,720 B | `minimal`: `nm` `json`/`net`/`workbench` = **0** |

- **ビルド時間比較（4 コア、`make -j4`）**:

| Scenario | Before (モノリシック) | After (モジュラー GC 分割) | 改善率 |
| :--- | ---: | ---: | ---: |
| **クリーン並列ビルド (`make -j4 vm jit cng`)** | ~5m47s + VM | **~60 s** | **約 5.8× 高速化** |
| **`src/driver/jit.scm` 1 ファイル修正後の差分再ビルド (`make -j4 jit`)** | ~347 s | **9.207 s** | **37.7× 高速化** |
| **`src/driver/vm_main.scm` 1 ファイル修正後の差分再ビルド (`make -j4 vm`)** | — | **0.205 s** | — |

- **品質ゲートサマリー**:
  - `./bootstrap.sh`: **PASS**（全 14 モジュール・`proteus_kernel_stdlib` `.s`/`.o`・最終 ELF `stage2-modular == stage3-modular`, SHA-256 `ef464a89b7da5b75176495e5622b140af98953721b0917cb9ea632ada0bc5b33`、`bin/proteus-boot` 更新済み）。
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_compiler_kernel_boundary verify_kernel_boundary check_scheme_no_diff`: 全 **PASS**（518 ファイル, 27 テスト, 168 `.sld` + 67 `.scm`, `nm` Net+Workbench `0`, `0 diff` baseline=`5c0e64e`）。
  - `make test_interp_profiles`: **PASS**（不正値 CWE-20 拒否、`standard`/`minimal` サイズ、`nm=0`、外部 `(scheme json)` 全 5 モードロード、`standard` 復帰＋`verify_kernel_boundary` PASS）。
  - `minimal` 外部 `.sld` スモーク: **45/45 PASS**（`scheme json`, `srfi 18/19/27/106/170`, `proteus process`, `proteus net http`, `proteus workbench` × 全 5 モード）、`minimal`/`full` 双方で `test_r7rs_jit_cng` `923/923 × 4` PASS。
  - `make test_fast`: **PASS**（3/3 層）/ `make test_verify_regression`: **73/73 PASS** / `make test_r7rs_aot`: **923/923 PASS**（12.95s）+ `#1064` PASS / `make test_r7rs_jit_cng`: **923/923 × 4**（`bin/proteus` 6.14s, `bin/proteus-cng` 12.95s, `--no-jit` 6.51s, `bin/proteus-vm` 5.01s）+ `#1063` 4/4 **PASS**。
