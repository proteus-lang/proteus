---
ID: 1129
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-16
---

# [FEAT/ENH] SRFI 106 `TCP_NODELAY` 対応 ＆ `c = 1,000` 待機ファイバ継続 GC 走査負荷削減 (ID: 1129)

## 1. 概要 / Summary
[Issue #1127](1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md) 以降、[Issue #1128](1128-implement-persistent-epoll-registration-for-srfi18-sockets.md)（`EPOLLET` 持続登録）および [Issue #1133](1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)（`(proteus net tcp)` / `(proteus net http)` 2 層標準ライブラリ化）を経て、`Proteus AOT ELF (M2)` は [ネットワークベンチマーク](../../../../benchmarks/network/RESULTS.md) において `c = 64` で `81,467.4 req/s`、`c = 256` で `79,341.1 req/s` まで到達した。しかし `c = 1,000` では **`65,572.6 req/s`（`p99 = 31.89 ms`, `55.4 MiB`）** へ低下し、Go (`173,415 req/s`)・Python (`83,145 req/s`)・Erlang (`82,148 req/s`) に対して `c = 1,000` スケーリングに差が残っていた。

`PROTEUS_GC_STATS=1` による実機プロファイリング（`build/bench_net/http_concurrent_proteus_aot`, `1.5s + 0.4s warmup`）で以下が実測された：

| 同時接続数 | Req/s | Collections (Minor / Major) | Alloc Total | Copied (生存コピー) | GC Time (占有率) | 1 GC 平均時間 |
| :--- | ---: | :--- | ---: | ---: | ---: | ---: |
| `c = 64` | `105,990` | 112 (112 / 0) | `472.4 MB` (`~2,340 B/req`) | `15.3 MB` (`3.2%`) | `240 ms` (**`12%`**) | `2.14 ms` |
| `c = 256` | `75,154` | 86 (86 / 0) | `361.3 MB` (`~2,520 B/req`) | `45.9 MB` (`12.7%`) | `559 ms` (**`28%`**) | `6.50 ms` |
| `c = 1,000` | `64,883` | 74 (71 / 3) | `300.4 MB` (`~2,420 B/req`) | **`146.0 MB` (`48.6%`)** | **`630 ms` (`31%`)** | **`8.51 ms`** |

調査の結果、根本原因は以下の 4 点に特定された：
1. **`TCP_NODELAY` 設定 API の欠如**: [lib/core/socket.scm](../../../../lib/core/socket.scm) に `TCP_NODELAY` オプション設定手続きがなく、対照 4 言語サーバがすべて有効化している `TCP_NODELAY` を [(proteus net tcp)](../../../../lib/proteus/net/tcp_impl.scm) の接続受理経路で設定できない。
2. **ファイバ待機・起床ごとの不必要なヒープ割当と世代間書込バリア**: [lib/core/green_thread.scm](../../../../lib/core/green_thread.scm) において `%gt-save-cur-dyn!` がパークごとに 6 スロットの `vector`（`64 B`）を新規確保し、`%gt-enqueue-ready!` が起床ごとに `cons` セル（`24 B`）を新規確保して Mature 上のスレッドやルートセルへ書き込むため、`c = 1,000` では老世代から新世代への参照（remset エントリ）が大量発生する。
3. **`%capture-cc`（Type 8 継続）の過大キャプチャ**: [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) の `%capture-cc` が、子ファイバにおいて `%gt-run-scheduler-loop!` のスタック境界 `S_sched` を超えて `proteus_stack_base` まで遡及キャプチャするため、待機中の 1,000 本の継続オブジェクトが不要な上位ルートフレームごと Nursery → Mature に昇格・滞留していた（注：Proteus x86-64 ABI は `[rsp - offset]` のローカルフレーム領域を使用するため下位 `rsp - 256` ウィンドウ自体は維持し、上限側を `S_sched` で限定した）。
4. **GC remset 溢れによる Mature 空間全走査と Type 8 継続走査ループのオーバーヘッド**: [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm) の remset 上限が `4,096` エントリ（32 KB）に制限されているため、`c = 1,000` では毎 4 MB Nursery 回収で remset がオーバーフロー（`[216] = 1`）し、最大 45 MB 分の既死含む Mature 全体（大半が Type 8 継続）を線形スキャンする（`L_gc_minor_overflow_loop`）。さらに各 Type 8 継続の 8 バイトワード走査で即値／非対象ポインタの事前フィルタなしに全ワードで 6 レジスタ `push` + `.L_gc_promote_if_nursery` 呼び出し + `pop` を実行しており、1 回の GC が `8.51 ms`（全体 CPU の `31%`）に膨張していた。加えて、[144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) の `test r8, imm8` 命令エンコードにおける `reg-rex?` チェック欠落（`test dil, 1` が `test %bh, 1` へ誤変換される問題）も同時修正した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.2 / §4.6 / §5.2 ネットワークランタイム仕様](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1120 (SRFI 18 M:1 グリーンスレッド & Type 8 GC 走査: クローズ済み)](1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md)
  - [Issue #1127 (M2 並行 HTTP サーバ & 多重接続ベンチマーク: クローズ済み)](1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md)
  - [Issue #1128 (`epoll` 持続登録化: クローズ済み)](1128-implement-persistent-epoll-registration-for-srfi18-sockets.md)
  - [Issue #1133 (`(proteus net tcp/http)` 2 層標準ライブラリ化: クローズ済み)](1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../../../benchmarks/network/RESULTS.md)
  - [ベンチマークベースライン (benchmarks/BASELINE.md)](../../../../benchmarks/BASELINE.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/socket.scm](../../../../lib/core/socket.scm), [lib/srfi/106.sld](../../../../lib/srfi/106.sld), [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm), [src/driver/jit.scm](../../../../src/driver/jit.scm) — `*tcp-nodelay*` / `socket-set-nodelay!` 実装および全実行系への公開・エクスポート
- [x] [lib/proteus/net/tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm) — `tcp-serve-seq` / `%tcp-spawn-fiber` 受理直後の `(socket-set-nodelay! peer #t)` 有効化（全 3 サンプルサーバへ自動適用）
- [x] [lib/core/green_thread.scm](../../../../lib/core/green_thread.scm) — 動的状態インプレース更新、`*srfi18-ready-ring*` 循環リングバッファ、`proteus_gc_state[256]` 限定継続境界設定とスケジューラ非末尾呼び出し維持
- [x] [src/backends/x86_64/140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm), [src/backends/aarch64/150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm) — `proteus_gc_state` の `272 B` 拡張とオフセット `256` (`cont_stack_limit`) ゼロ初期化
- [x] [src/backends/x86_64/140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm), [src/backends/x86_64/142_backend_x86_freestanding.scm](../../../../src/backends/x86_64/142_backend_x86_freestanding.scm), [src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) — `%capture-cc` の `cont_stack_limit` 境界キャプチャ対応および `test r8, imm8` の `reg-rex?` REX `0x40` エンコード修正
- [x] [src/backends/x86_64/141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm), [lib/core/gc.scm](../../../../lib/core/gc.scm), [src/runtime/gc.scm](../../../../src/runtime/gc.scm) — remset 上限 `65,536` 拡張（`512 KB`）および Type 8 継続 GC 走査ループのインライン即値／非対象アドレス事前フィルタ導入
- [x] [tests/srfi/test_srfi_106.scm](../../../../tests/srfi/test_srfi_106.scm), [tests/srfi/test_srfi_18.scm](../../../../tests/srfi/test_srfi_18.scm) — `socket-set-nodelay!` 単体テスト、限定継続境界 ＆ レディリングバッファラップアラウンド／倍増検証追加
- [x] [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md), [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — `PROTEUS_GC_STATS=1` ＆ M1/M2 ベンチマーク再計測結果記録

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-20**<br>Improper Input Validation (`socket-set-nodelay!`) | 非ソケット値や既にクローズされたソケットに対して `socket-set-nodelay!` が呼ばれ、誤った FD に対して `setsockopt(2)` が発行されるリスク。 | `(%check-socket "socket-set-nodelay!" sock)` でソケット型と `open-cell` を事前検査し、`enable?` は真偽値正規化（事前割当 u32 バッファ `*socket-u32-one*` / `*socket-u32-zero*`）して `sys-setsockopt` エラー時は `(raise (list 'file-error ...))` で通知する。 |
| **CWE-125 / CWE-787**<br>Out-of-Bounds Stack Copy via `cont_stack_limit` | `proteus_gc_state[256]`（`cont_stack_limit`）がリセット漏れ・未初期化・`rsp` より小さい値・`proteus_stack_base` より大きい値を保持し、`%capture-cc` で範囲外／負サイズコピーや別コンテキストのフレーム破壊を起こすリスク。 | 1) スケジューラ側 `%gt-park-cur-fiber!` で**非ルート子ファイバ専用**に設定し、かつ `%raw-call/cc` のラムダ内入口および再開直後の双方で即座に `0` へリセットする（通常 `call/cc` に一切漏洩させない）。2) `140a_x86_isel.scm` の `%capture-cc` で `r9 == 0` 時は従来通り `proteus_stack_base` を使い、`r9 != 0` の場合も `r9 > rsp` かつ `r9 <= proteus_stack_base` を検証した場合のみベース上書きし、下位 `[rsp - 256 .. rcx)` のローカル ABI 領域は厳密に維持する。3) `%gt-run-scheduler-loop!` は `(%gt-run-new-thread! next)` を必ず非末尾呼び出し（`(begin (%gt-run-new-thread! next) (loop))`）とし、子ファイバの全フレームが常に `< S_sched` 内に収まる構造的不変条件を保つ。 |
| **CWE-400 / CWE-401**<br>Ring Buffer Growth Limit & Pointer Retention | レディキューリングバッファの容量上限欠如による無制限ヒープ拡大、またはデキュー済みスロットの参照残留による終了済みファイバ GC リーク。 | 倍増拡張は `*srfi18-max-fibers*` 上限付きとし、Pass 060 LVN CSE による旧ベクタ再参照を防ぐため `%gt-ready-ring-grow!` が新ベクタを直接返却する。デキュー時に旧スロットへ即座に `#f` を上書きして参照を解放する。`remset` 上限拡張（`65,536`）後も `[216]` オーバーフローフラグ＋全走査フォールバックを維持する。 |
| **CWE-416**<br>Use-After-Collection in Type 8 Fast Filter | Type 8 継続走査ループに即値／範囲外事前フィルタを追加した際、誤エンコードや範囲誤判定により有効ヒープポインタを見逃すリスク。 | `144a_x86_assembler.scm` の `test r8, imm8` で `(reg-rex? d-info)` による REX `0x40` 付与を修正し（`40 f6 c7 01 = test $0x1, %dil` を `objdump` で検証済み）、無タグ化アドレスの境界チェック（Minor / Overflow `[nursery_base, nursery_end)`、Major `[old_mature_from, old_mature_free)`）で `.L_gc_promote_if_nursery` / `.L_gc_copy_if_mature` と同等の安全性を維持した。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1129-add-tcp-nodelay-and-reduce-c1000-fiber-continuation-gc-overhead`

### Phase 1: SRFI 106 `TCP_NODELAY` 対応 & `(proteus net tcp)` 統合
1. **[lib/core/socket.scm](../../../../lib/core/socket.scm)**: `*tcp-nodelay* = 1`、事前割当済み定数バッファ `*socket-u32-one*` / `*socket-u32-zero*`、および `(socket-set-nodelay! sock enable?)` を追加。
2. **[lib/srfi/106.sld](../../../../lib/srfi/106.sld)**, **[src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm)**, **[src/driver/jit.scm](../../../../src/driver/jit.scm)**: `*tcp-nodelay*` / `socket-set-nodelay!` をエクスポート・登録。
3. **[lib/proteus/net/tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm)**: `tcp-serve-seq` および `%tcp-spawn-fiber` の接続受理直後に `(guard (ex (else #f)) (socket-set-nodelay! peer #t))` を設定。

### Phase 2: SRFI 18 ゼロアロケーション化 ＆ 限定継続スタック境界設定 (`lib/core/green_thread.scm`)
1. 動的状態 `%gt-save-cur-dyn!` の 6 スロットインプレース更新および `%gt-restore-dyn!` の差分更新スキップ。
2. `*srfi18-ready-ring*`（初期容量 `2048`、最大 `*srfi18-max-fibers*`）循環リングバッファ実装（`%gt-ready-ring-grow!` が新ベクタを直接返し LVN CSE を回避）。
3. `*srfi18-delimited-cc-supported*`・`*srfi18-sched-rsp*` 導入、`%gt-run-scheduler-loop!` 非末尾 `(%gt-run-new-thread! next)` 固定、および `%gt-park-cur-fiber!` での `proteus_gc_state[256]` 境界設定＆即時ゼロクリア。

### Phase 3: x86-64 `%capture-cc`・アセンブラ ＆ GC remset / Type 8 走査最適化
1. **[140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)**, **[150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)**: `proteus_gc_state` を `272 B` へ拡張し `[rbx + 256]` をゼロ初期化。
2. **[140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)**, **[142_backend_x86_freestanding.scm](../../../../src/backends/x86_64/142_backend_x86_freestanding.scm)**: `[rsp - 256]` ローカルフレームコピーを維持しつつ `proteus_gc_state + 256` (`r9`) が `(rsp, proteus_stack_base]` にある場合のみ上限ベースを上書き。
3. **[141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm)**, **[lib/core/gc.scm](../../../../lib/core/gc.scm)**, **[src/runtime/gc.scm](../../../../src/runtime/gc.scm)**: remset 上限 `4096 → 65536` 拡張、および Type 8 継続走査 4 ループへ `test dil, 1`＋範囲チェックのインライン事前フィルタ追加。
4. **[144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)**: `test r8, imm8` エンコードで `(or (reg-ext? d-info) (reg-rex? d-info))` を検査し `dil`/`sil`/`bpl`/`spl` に REX `0x40` を正しく付与。

### Phase 4: テスト・ブートストラップ・品質ゲート・ベンチマーク
1. [tests/srfi/test_srfi_106.scm](../../../../tests/srfi/test_srfi_106.scm) に `TCP_NODELAY` 単体／エラーテスト、[tests/srfi/test_srfi_18.scm](../../../../tests/srfi/test_srfi_18.scm) に限定継続境界 (`#12`) および `2,200` ファイバリング成長 (`#13`) テストを追加。
2. `./bootstrap.sh`、`make -j4 jit cng vm build/proteus_stdlib.o build/proteus_stdlib_gc.o`、全品質ゲート、および `PROTEUS_GC_STATS=1` + `run_network_bench.py` を完走。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `socket-set-nodelay!` が SRFI 106 拡張として全実行モード（AOT ELF / `proteus` / `proteus-vm` / `proteus-cng` / `--mode=tiered`）で利用可能になり、`lib/proteus/net/tcp_impl.scm` 経由でネットワークサンプルサーバ群で有効化され、`tests/srfi/test_srfi_106.scm` が全モード＋AOT ELF で PASS すること
- [x] `lib/core/green_thread.scm`（動的状態インプレース更新・循環リングバッファ・限定継続境界）・x86-64 `%capture-cc` 境界限定・`144a_x86_assembler.scm` REX `0x40` 修正・remset `65,536` 拡張 ＆ Type 8 インライン事前フィルタにより、`c = 1,000` の `PROTEUS_GC_STATS=1` において `GC Time` 占有率が大幅に低下（`31% [630 ms] → 6% [124 ms]`）し、M2 `c = 1,000` スループットと `p99` レイテンシが Issue #1128/#1133 比で有意に改善（`AOT 65.6k → 84.4k req/s [+28.8%]`, `p99 31.89 → 18.32 ms [-42.6%]`, `errors = 0`）すること
- [x] `test_srfi_106`, `test_srfi_18`, `test_proteus_net_libs`, `test_m2_concurrent_http`, `test_srfi_19_27_m1`, `test_http_alloc_and_date_cache`, `test_r7rs_jit_cng` (`923/923×4`), `./bootstrap.sh` (`stage2 == stage3`), `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`, `ALLOW_SCHEME_CODEGEN_DIFF=1 make check_scheme_no_diff test_fast`, `make test_verify_regression`, `bash .githooks/pre-commit` が 100% PASS すること

---

## 7. 検証・ベンチマーク結果サマリー / Verification & Benchmark Results (`2026-12-16`)

### 品質ゲート・テスト結果
| ゲート / テストスイート | 結果 | 備考 |
| :--- | :---: | :--- |
| `./bootstrap.sh` (3-stage fixed-point) | **PASS** | `stage2-modular == stage3-modular` (SHA-256 `8675f0ea8cbd87538f822336f7384123e5319d7e85d23ead591bfbe77afc220f`)、Stage 0b/0c 49/49、Stage 3 スモーク `42` |
| `verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` | **PASS** | 409 ファイル括弧均衡、23/23 lint 単体、121 `.sld` & 56 `.scm` トレーサビリティ |
| `objdump -d build/proteus_stdlib_gc.o` | **PASS** | 全 4 箇所 Type 8 継続ループで `40 f6 c7 01 test $0x1,%dil` 確認 |
| `make test_srfi_106` / `make test_srfi_18` | **PASS** | 4 モード＋AOT ELF（`TCP_NODELAY`・限定継続 `#12`・`2,200` ファイバリング成長 `#13` 含む） |
| `test_proteus_net_libs` / `test_m2_concurrent_http` / `test_srfi_19_27_m1` / `test_http_alloc_and_date_cache` | **PASS** | 全実行モード＋3 サーバ × 5 モード E2E PASS |
| `test_cng_import_no_fallback` / `test_tiered_tier1_srfi_promotion` / `test_trace_eval_import_startup` | **PASS** | 4 モード＋AOT ELF PASS |
| `make test_r7rs_jit_cng` / `ALLOW_SCHEME_CODEGEN_DIFF=1 make check_scheme_no_diff test_fast` / `test_verify_regression` / `pre-commit` | **PASS** | R7RS **923/923×4**、Type 8 / `%capture-cc` 変更に伴う想定差分確認付き `test_fast` 全 PASS、`test_verify_regression` 6/6、`pre-commit` PASS |

### GC プロファイル比較 (`PROTEUS_GC_STATS=1` on `http_concurrent_proteus_aot`, `1.5s + 0.4s warmup`)
| 同時接続数 | Collections (Before → After) | Copied (Before → After) | GC Time (Before → After) | 高速化率 |
| :--- | :--- | :--- | :--- | :---: |
| `c = 64` | `112 (112 / 0)` → `87 (87 / 0)` | `15.3 MB` → **`10.4 MB`** | `240 ms (12%)` → **`12 ms (0%)`** | **20.0×** |
| `c = 256` | `86 (86 / 0)` → `82 (82 / 0)` | `45.9 MB` → **`37.4 MB`** | `559 ms (28%)` → **`30 ms (1%)`** | **18.6×** |
| `c = 1,000` | `74 (71 / 3)` → `75 (73 / 2)` | `146.0 MB` → **`128.5 MB`** | `630 ms (31%)` → **`124 ms (6%)`** | **5.1×** |

### M2 並行 HTTP/1.1 ベンチマーク実測 (`python3 benchmarks/network/run_network_bench.py`, `failures = 0`, 全ターゲット `errors = 0`)
| Concurrency | Proteus AOT ELF (M2) | Proteus `cng` (M2) | Proteus `vm` (M2) | Proteus `tiered` (M2) | Rust 1.75.0 | Go 1.22.2 | Python 3.12.3 | Erlang OTP 25 |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **`c = 64`** | **100,018.9 req/s** (`p99=1.36ms`) | **97,931.8 req/s** (`p99=2.24ms`) | **99,745.2 req/s** (`p99=1.31ms`) | **94,072.7 req/s** (`p99=2.27ms`) | 182,318.9 req/s | 178,421.0 req/s | 85,224.3 req/s | 83,600.0 req/s |
| **`c = 256`** | **100,355.6 req/s** (`p99=5.41ms`) | **95,779.1 req/s** (`p99=6.32ms`) | **94,284.3 req/s** (`p99=6.43ms`) | **91,236.3 req/s** (`p99=6.05ms`) | 186,997.8 req/s | 168,715.4 req/s | 87,412.8 req/s | 82,559.9 req/s |
| **`c = 1,000`** | **84,434.7 req/s** (`p99=18.32ms`) | **81,722.3 req/s** (`p99=20.75ms`) | **80,709.4 req/s** (`p99=26.79ms`) | **78,113.4 req/s** (`p99=22.43ms`) | 196,683.6 req/s | 156,745.0 req/s | 79,440.4 req/s | 82,123.6 req/s |
