---
ID: 1130
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-17
---

# [FEAT/ENH] `Proteus tiered` / `Proteus vm` の M2 並行 HTTP/1.1 スループット ＆ RSS 改善 (ID: 1130)

## 1. 概要 / Summary

### 経緯と最新実測ベースライン (`2026-12-17`)
本 Issue 起票時（[Issue #1127](1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md) 直後）は `c = 1,000` において `Proteus tiered`（`8,537.9 req/s`, `157.0 MiB`）および `Proteus vm`（`7,617.2 req/s`, `144.6 MiB`）であった。その後、[Issue #1128](1128-implement-persistent-epoll-registration-for-srfi18-sockets.md)（`EPOLLET` 持続登録）、[Issue #1133](1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)（`(proteus net tcp)` / `(proteus net http)` 2 層標準ライブラリ化）、および [Issue #1129](1129-add-tcp-nodelay-and-reduce-c1000-fiber-continuation-gc-overhead.md)（`TCP_NODELAY`・循環リングバッファ・限定継続境界・Type 8 事前フィルタ）により、[ネットワークベンチマーク](../../../../benchmarks/network/RESULTS.md) の最新結果は以下の水準まで改善した：

| Concurrency | Proteus AOT ELF (M2) | Proteus `cng` (M2) | Proteus `vm` (M2) | Proteus `tiered` (M2) |
| :--- | ---: | ---: | ---: | ---: |
| `c = 64` | `100,018.9 req/s` (`33.5 MiB`) | `97,931.8 req/s` (`38.7 MiB`) | `99,745.2 req/s` (`31.6 MiB`) | **`94,072.7 req/s` (`33.9 MiB`)** |
| `c = 256` | `100,355.6 req/s` (`52.7 MiB`) | `95,779.1 req/s` (`60.3 MiB`) | `94,284.3 req/s` (`52.8 MiB`) | **`91,236.3 req/s` (`56.8 MiB`)** |
| `c = 1,000` | `84,434.7 req/s` (`55.5 MiB`) | `81,722.3 req/s` (`62.1 MiB`) | **`80,709.4 req/s` (`55.0 MiB`)** | **`78,113.4 req/s` (`59.2 MiB`)** |

しかし現在もなお、(a) **`Proteus tiered` が全並列度 (`c = 64 / 256 / 1,000`) で `Proteus vm`・`Proteus cng`・`Proteus AOT ELF` を下回っている**こと、および (b) **`c = 1,000` での Peak RSS (`VmHWM`) が `55.0–62.1 MiB` に達している**（Go `22.7 MiB`、Rust `16.0 MiB` に対して 2.5〜3.8 倍）ことが残課題となっている。

### 現行 HEAD 実機プロファイリングで特定した 4 つの根本原因
`./bin/proteus --mode=tiered --stats`、`PROTEUS_GC_STATS=1`、`/proc/<pid>/status`、および `readelf`/`nm` による実機計測（[concurrent_http_server.scm](../../../../examples/http/concurrent_http_server.scm)）で、以下の 4 要因を特定した：

| 実測項目 (`c = 64`, `1.0s + 0.3s warmup`) | AOT ELF | `Proteus vm` | `Proteus tiered` |
| :--- | ---: | ---: | ---: |
| Tiered JIT 統計 (`--stats`) | — | — | **`promotions=0 dispatches=0 code-bytes=0`** (`/health`, `/json` 双方) |
| Minor GC 回数 / Copied | `76` / `9.18 MB` | `78` / `8.55 MB` | `76` / `8.81 MB` |
| **GC Time (占有率)** | **`9 ms (0%)`** | **`25 ms (1%)`** | **`92 ms (7%)`**（AOT の **10.2×**、VM の **3.7×**） |
| `__proteus_stackmap_table` エントリ数 | 極小 | `15,538` (`373 KB`) | **`72,059` (`1.73 MB`, 未ソート・逆転 `6,882` 件)** |
| `c = 1,000` `IDLE VmRSS` → `PEAK VmHWM` → Major GC 後 `VmRSS` | `3.2 → 56.8 → 16.4 MiB` | `3.4 → 56.0 → 11.3 MiB` | `6.1 → 60.2 → 49.8 MiB` |

1. **ホスト→VM コールバック橋渡し (`%vm-export-arg` / `vm-apply-closure`) における Tier-1 バイパス ＆ 毎リクエスト割当** ([src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm), [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm), [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)):
   - `(proteus net http)` の `http-router`（ホスト AOT 側）は毎リクエストごとにユーザのルートハンドラ VM クロージャ（`(lambda (req) *health-resp*)`, `handle-info` 等）を `%vm-export-arg` 経由で呼び出す。
   - `%vm-export-arg` は可変長 1 節 `(case-lambda (args (vm-apply-closure ...)))` のみのため毎リクエストで残余引数リストを新規割当し、さらに `vm-apply-closure` は `%vm-bind-closure-frame-list`（`fvec` + `cons` 割当）経由で `vm-execute-proto-with-env` を直接呼ぶため **Tier-1 / Tier-2 昇格判定（`%vm-try-tier1-call`）を一切経由しない**。
   - また [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) が `(not (eq? name 'lambda))` で非キャプチャ無名ラムダへ `tier1-meta` を付与せず、[src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) も `(< sz 6)` で小型ハンドラ（`(lambda (req) *health-resp*)` 等）を一律除外しているため、`GET /health` も `GET /json` も `promotions=0 dispatches=0` となっている。
2. **GC スタックマップ検索の `O(stack_words × N_safepoints)` 線形走査** ([src/backends/x86_64/141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm)):
   - `.L_gc_minor_sm_walk` / `.L_gc_major_sm_walk` / `.L_gc_dual_sm_walk` がスタック上の全 8 バイトワード（95% 以上は `0`・即値・ヒープ／スタックポインタ等の非コード値）に対して `__proteus_stackmap_table`（`bin/proteus` で **`72,059` 件 = `1.73 MB`**、`bin/proteus-vm` で **`15,538` 件 = `373 KB`**）を毎回全件線形走査している。
   - これにより `bin/proteus` では 1 回の 4 MB Minor GC あたり約 `1.2 ms`（`c = 64` で `92 ms` = CPU 7%）を浪費し、初回 Minor GC で `1.73 MB` の `.rodata` が丸ごと `RssFile`（`4.3 → 6.1 MiB`）へページインされている。
3. **Standard プロファイルの Major GC 発動閾値（`44.8 MiB` 固定）による Peak RSS 膨張** ([src/backends/x86_64/141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm), [src/backends/x86_64/140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)):
   - Standard プロファイル（`mature_size = 64 MiB`）の Major GC は `used > 70% × 64 MiB = 44.8 MiB` まで発動しない。`c = 1,000` の実生存メモリは **`~6–11 MiB`**（Major GC 直後の `vm` `VmRSS = 11.3 MiB`）に過ぎないにもかかわらず、起床済みファイバの既死 Type 8 継続が `44.8 MiB` 溜まるまで回収されないため、`mature_from (44.8 MiB) + mature_to (生存 ~6 MiB) + nursery (4 MiB)` で `VmHWM` が `55–63 MiB` まで跳ね上がっている。
4. **VM 実行バッファ初期容量過大とプール返却時の参照残留** ([src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)):
   - `%vm-acquire-buf!` が毎回 `stack(512)` + `frames(320)` + `vstate(7)` = **`6,760 B`** を確保し、`%vm-release-buf!` 時に `vstate` 参照をクリアしない。VM バイトコード内部でパークするファイバ（`POST /echo` の `http-request-body` やユーザ定義 SRFI 18 ファイバ等）が `1,000` 本同時待機した場合、不要な VM バッファだけで `~6.8 MiB` のヒープを占有し、さらに返却済みバッファが古い Nursery/Mature 参照を保持する。

本 Issue では上記 4 要因（および `144a_x86_assembler.scm` の符号なし `cmovb`/`cmovae`/`cmovbe`/`cmova` 欠落による AOT ELF 側 `Major` GC 閾値クランプ無効化）を一挙に解消し、`Proteus tiered` の実効 Tier-1 昇格達成・`Proteus tiered` / `vm` の M2 スループット向上・`c = 1,000` Peak RSS の大幅削減を実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1124 (Tiered JIT Tier-1 昇格拡大: クローズ済み)](1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)
  - [Issue #1127 (M2 並行 HTTP サーバ & 多重接続ベンチマーク: クローズ済み)](1127-implement-m2-concurrent-http-server-example-and-multi-conn-benchmark.md)
  - [Issue #1128 (`epoll` 持続登録化: クローズ済み)](1128-implement-persistent-epoll-registration-for-srfi18-sockets.md)
  - [Issue #1129 (`TCP_NODELAY` & `c = 1,000` 待機ファイバ GC 負荷削減: クローズ済み)](1129-add-tcp-nodelay-and-reduce-c1000-fiber-continuation-gc-overhead.md)
  - [Issue #1133 (`(proteus net tcp/http)` 2 層標準ライブラリ化: クローズ済み)](1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)
  - [Issue #1092 (Tier-1 昇格における極小関数の除外条件の精査)](../../1092-review-tier1-promotion-minimum-size-condition.md)
  - [DSN-33-43 3方式統合 Scheme インタプリタ設計書](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-38 TCP / HTTP サーバ ＆ ネットワーク基盤設計書](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [ネットワークベンチマーク結果 (benchmarks/network/RESULTS.md)](../../../../benchmarks/network/RESULTS.md)
  - [ベンチマークベースライン (benchmarks/BASELINE.md)](../../../../benchmarks/BASELINE.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — `%vm-export-arg` 固定引数（0〜3 引数）特殊化、`vm-apply-closure-{0,1,2,3}` の Tier-1/Tier-2 高速ディスパッチ＋非エスケープ `loc-base=0` ゼロ環境割当実行、`%vm-acquire-buf!` 初期容量適正化（`128` スタック / `16×5` フレーム）＆ `%vm-release-buf!` 参照クリア
- [x] [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) — 非キャプチャ無名ラムダへの一意シンボル付き `tier1-meta` 付与
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — ブロッキングソケット系手続き（`socket-accept`/`socket-recv`/`socket-send`/`tcp-recv`/`tcp-send-all`）の `*cng-tier1-unsafe-host-externs*` 追加、`*vm-tier1-allow-small*` によるホストコールバック限定小型関数昇格解禁、グローバル参照 proto の再定義無効化登録
- [x] [src/backends/x86_64/141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm) ＆ [src/backends/x86_64/140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) — `proteus_sm_cache`（`.bss` 512 エントリ直接マップキャッシュ）＋ RIP 相対 `±256 MiB` コード領域事前フィルタによるスタックマップ検索 `O(1)` 化、および Standard プロファイル向け適応的 Major GC ウォーターマーク（`proteus_gc_state[264]`）導入
- [x] [src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) — 内蔵 x86-64 アセンブラへの符号なし条件転送命令（`cmovb`/`cmovc`/`cmovae`/`cmovnc`/`cmovbe`/`cmova`）追加
- [x] [src/backends/aarch64/150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm) ＆ [lib/core/gc.scm](../../../../lib/core/gc.scm) — `proteus_gc_state` の `288 B` 拡張およびオフセット `264` ゼロ初期化の同期
- [x] [tests/jit/test_tiered_tier1_srfi_promotion.scm](../../../../tests/jit/test_tiered_tier1_srfi_promotion.scm) ＆ [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — ホストコールバック経由（`http-router` / 名前付き＆無名ラムダ）Tier-1 昇格・燃料隔離・ブロッキング I/O 除外・再定義無効化の回帰テスト追加
- [x] [benchmarks/network/RESULTS.md](../../../../benchmarks/network/RESULTS.md) ＆ [benchmarks/BASELINE.md](../../../../benchmarks/BASELINE.md) — `PROTEUS_GC_STATS=1` ＆ M1/M2 再計測結果の記録

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-703 / CWE-362 / CWE-787**<br>Tier-1 Slab Fiber Yield & Shared `arg-buf` Re-entrancy | M2 並行サーバ（`socket-set-wait-hooks!` 有効時）で `socket-recv`/`socket-send`/`socket-accept`/`tcp-recv`/`tcp-send-all` を呼ぶユーザ関数が Tier-1 昇格すると、ネイティブスラブ実行中に `%raw-call/cc` で別ファイバへ切替わり、単一グローバル `*cng-tier1-arg-buf*` 破壊や C スタック／ヒープポインタ不整合を引き起こす。 | `socket-accept`, `socket-recv`, `socket-send`, `tcp-recv`, `tcp-send-all` を `*cng-tier1-unsafe-host-externs*` に明示追加し、継続捕捉・ファイバ待機を起こし得る I/O 手続きを含む関数を Tier-1 昇格対象から完全除外する。 |
| **CWE-703 / CWE-400**<br>Fuel Limit Bypass & Stale Closure/Global Binding in Host Callbacks | `vm-apply-closure-{0,1,2,3}` の Tier-1 高速パスが `(with-fuel-limit ...)` 下でも発動すると燃料隔離（CWE-400）を突破する。また非キャプチャ判定漏れで上位レキシカル変数を参照する無名ラムダを昇格させたり、グローバル再定義時にスラブを無効化し忘れると意味論乖離が起きる。 | 1) `vm-apply-closure-*` の Tier-1 分岐は必ず `(and has-tier1? (not (car *proteus-fuel-limit*)))` を検査する。2) 無名ラムダへの `tier1-meta` 付与時は、収集した全 `gvars` および `real-callees` に対し `(not (%vm-lex-lookup sym lex))` を検証し、上位レキシカル変数を 1 つでも参照する場合は付与しない。3) `(or (pair? callees) (pair? gvars))` の昇格 proto を `vm-tier1-register-transitive-proto!` に登録する。 |
| **CWE-401 / CWE-416**<br>GC Pointer Retention in Scratch/Pooled VM Vectors | ホストコールバック用スクラッチベクタ `*vm-t1-cb-args*` や再利用プール `*vm-buf-pool-vec*`（Mature 領域）に古い Nursery/Mature オブジェクト参照が残留すると、メモリリークや不要な世代間 write-barrier / remset 汚染が発生する。 | `*vm-t1-cb-args*` の使用スロット `0..argc-1` は `%vm-try-tier1-call` 復帰直後に即座に `#f` でクリアし、`%vm-release-buf!` でも `vstate[0..6]` および使用済みスタックスロットをクリアして返却する。 |
| **CWE-416 / CWE-125**<br>GC Stackmap Cache False Hit / Missed Root | `proteus_sm_cache` の衝突・未初期化ゼロ値誤一致、あるいは PC 範囲フィルタ誤判定により有効なスタックマップを見逃すと、Exact 走査や `test_gc_hybrid`（`gc-hybrid-rescued-count`）が破綻する。 | 1) PC 範囲フィルタは `lea r11, [rip + proteus_gc_collect]` からの符号なし距離 `±256 MiB`（`add r11, 268435456; cmp r11, 536870912`）を用い、PIE/ASLR 環境かつ `r8 != 0` を保証する（外部リンカスクリプト固有シンボルに依存しない）。2) キャッシュは `.bss` ゼロ初期化で `pc == 0` を空スロット、`frame_size == -1` を負キャッシュとし、ヒット条件は厳密一致 `[slot + 0] == r8` のみ。ミス時は既存の全件線形走査を実行して結果をキャッシュ登録し、Pass 1 後の Pass 2 保守的フォールバック（`test_gc_hybrid`）を完全維持する。 |
| **CWE-400**<br>Adaptive Major GC Threshold & Heap Growth Regression | 適応的 Major GC 閾値の導入により、実生存データが `64 MiB` 以上へ成長するワークロードで過度な Major GC ループや `mremap` 拡張阻害、`test_gc_profile` / `test_gc_growth` の仕様違反を起こすリスク。 | Standard プロファイル（`profile_id == 0`）かつ `mature_size >= 32 MiB` かつ `mature_to != 0` の場合のみ適用し、`mature_size` 自体は `64 MiB` を厳守する（`test_gc_profile` 100% 互換）。Major GC 後の新閾値は `max(16 MiB, live * 2)` とし、`70% × mature_size` との併用により `live > 70% × mature_size` なら既存の `mremap`/アリーナ倍増拡張をそのまま実行する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1130-optimize-tiered-jit-and-vm-m2-concurrent-http-throughput-and-rss`

### Phase 1: ホスト→VM コールバック高速化 ＆ 無名ラムダ Tier-1 昇格対応
1. **[src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)**:
   - `%vm-export-arg`（359 行付近）を 0〜3 引数の固定引数節＋可変長フォールバックを持つ `case-lambda`（各節固定引数 `<= 3 <= 6`、`lint_sexpr.py` 準拠）へ特殊化し、毎リクエストの残余引数リスト割当を排除する。
   - `vm-apply-closure-0` / `vm-apply-closure-1` / `vm-apply-closure-2` / `vm-apply-closure-3` および共通ディスパッチヘルパを実装する：
     - 対象が非エスケープ・固定引数（`(and (not (vm-proto-escapes? proto)) (not (vm-proto-rest? proto)) (= (vm-proto-arity proto) argc))`）の場合：
       - **Tier-1 / Tier-2 高速パス**（`(and (car *vm-tier1-promoter*) (not (car *proteus-fuel-limit*)))`）:
         - 既に昇格済み（`vector?` / `procedure?`）なら Tier-2 昇格チェック（`tier-level == 1` かつ `d >= tier2-th`）を行いつつ、0〜3 引数を直接 `arg-buf` へ `%raw-store!` して `%jit-call-raw1`（または `%vm-tier1-call-alloc-vec-direct`）を呼び出す（`buf-entry` 取得・VM ループ・`fvec` 割当ゼロ）。
         - 未昇格（`#f`）かつ `tier1-meta` ありなら、事前割当スクラッチベクタ `*vm-t1-cb-args*`（長さ 8）へ引数を格納し、ホストコールバック許可フラグ `*vm-tier1-allow-small*` を一時的に `#t` にして `%vm-try-tier1-call` を呼び出し、復帰・例外時ともに `*vm-t1-cb-args*` の使用スロットを `#f` クリアする。
       - **VM ゼロ環境割当パス**（Tier-1 無効または `'tier1-disabled` 時）:
         - `%vm-bind-closure-frame-list`（`fvec` + `cons` 割当）を使わず、共通コア `%vm-execute-proto-core` の `stack-args?` 経路で `init-stack[0..argc-1]` に引数を直接書き込み、`loc-base = 0`・`sp = num-locals`・`init-env = (vm-closure-env closure)` でバイトコードループを開始する。
2. **[src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)**:
   - `%vm-compile-lambda` を拡張し、`(eq? name 'lambda)` の無名ラムダについても、`(not rest-sym)`・`(not (vm-proto-escapes? proto))`・`(<= arity 8)` を満たし、かつ `%vm-tier1-collect-callees-ctx` で抽出した全 `gvars` および `real-callees` が外側の `lex` に 1 つも束縛されていない（`%vm-tier1-no-lex-capture?`）場合に限り、単調増加カウンタ `*vm-tier1-anon-id*` から一意名 `__t1_anon_<n>` を生成して `tier1-meta` を付与する。
3. **[src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)**:
   - `*cng-tier1-unsafe-host-externs*` に `socket-accept`, `socket-recv`, `socket-send`, `tcp-recv`, `tcp-send-all` を追加する。
   - `%cng-collect-tier1-closure` の最小ノード数チェックを `(and (not has-loop?) (not (car *vm-tier1-allow-small*)) (< sz 6))` とし、ホストコールバック経由のホット小型ハンドラ（`(lambda (req) *health-resp*)` 等）の昇格を許可する。
   - `%cng-promote-vm-proto-with-tier!` で `(or (pair? callees) (pair? gvars))` の場合に `vm-tier1-register-transitive-proto!` へ登録する。

### Phase 2: VM 実行バッファのフットプリント削減 ＆ 参照衛生化
1. **[src/vm/bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)**:
   - `%vm-acquire-buf!` の新規割当サイズを `stack = 128`（旧 `512`）・`frames = (* 16 *vm-frame-stride*)` = `80`（旧 `320`）へ縮小し、`CALL` / `TAILCALL` のスタック拡張閾値を `64` へ調整する。
   - `%vm-release-buf!` で `vstate[0..6]` を `#f` クリアし、`stack-args?` 終了時に使用した引数・ローカルスロットを `0` クリアしてからプールへ返却する。

### Phase 3: GC スタックマップ検索の PC 範囲事前フィルタ ＆ `O(1)` 直接マップキャッシュ化
1. **[src/backends/x86_64/140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)**:
   - `.bss` に `proteus_sm_cache`（`512 × 24 = 12,288 B`、`64 B` アライン、`.weak` / `.globl`）を追加出力する（スロット構造：`[0]=pc`, `[8]=frame_size (-1=負キャッシュ)`, `[16]=bitmap`）。
2. **[src/backends/x86_64/141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm)**:
   - `.L_gc_minor_sm_walk`、`.L_gc_major_sm_walk`、および `.L_gc_dual_sm_walk` に 4 命令 RIP 相対 `±256 MiB` コード領域事前フィルタと `proteus_sm_cache` 512 エントリ直接マップ `O(1)` 検索を組み込む。

### Phase 4: Standard プロファイル向け適応的 Major GC ウォーターマーク ＆ アセンブラ修正
1. **[src/backends/x86_64/140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)**, **[src/backends/aarch64/150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)**, **[lib/core/gc.scm](../../../../lib/core/gc.scm)**:
   - `proteus_gc_state` を `272 B → 288 B` へ拡張し、オフセット `264`（`major_gc_threshold`）を `0` 初期化する。
2. **[src/backends/x86_64/141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm)**:
   - `.L_gc_minor_finish` および `.L_gc_major_done` にて、Standard プロファイル（`profile_id == 0`, `mature_size >= 32 MiB`, `mature_to != 0`）に対し適応的 Major GC ウォーターマーク（`16 MiB` 下限 / `live × 2`）を実装する。
3. **[src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)**:
   - `--target=elf` 用の内蔵 x86-64 アセンブラに `cmovb`/`cmovc`/`cmovae`/`cmovnc`/`cmovbe`/`cmova` 命令エンコードを追加し、AOT ELF ビルドの `.L_gc_major_done` 等で `cmovb` / `cmova` が欠落する不具合を解消した。

### Phase 5: 回帰テスト・実機ベンチマーク・全品質ゲート検証
1. **[tests/jit/test_tiered_tier1_srfi_promotion.scm](../../../../tests/jit/test_tiered_tier1_srfi_promotion.scm)** ＆ **[mk/test_runtime.mk](../../../../mk/test_runtime.mk)** へホストコールバック経由の Tier-1 昇格・再定義無効化・キャプチャ無名ラムダ・ブロッキング I/O 除外・`with-fuel-limit` 隔離の回帰テストを追加し、全品質ゲートと M2 ネットワークベンチマークを完走する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] [concurrent_http_server.scm](../../../../examples/http/concurrent_http_server.scm) に対する `--mode=tiered --stats` 実行で、`GET /health` および `GET /json` のユーザルートハンドラが Tier-1 へ昇格・ディスパッチされること（`promotions=2 dispatches=58 code-bytes=6228`、`c = 64` 連続負荷時 `promotions=1 dispatches=230781 code-bytes=2536`）
- [x] `PROTEUS_GC_STATS=1` 計測において、`proteus_sm_cache` ＋ PC 範囲事前フィルタにより `Proteus tiered`（`c = 64`）の GC Time がベースライン `92 ms (7%)` から **`14 ms (0%)`**（`<= 20 ms (<= 2%)`）へ大幅短縮されること
- [x] M2 並行 HTTP/1.1 ベンチマーク（`run_network_bench.py`, 全ターゲット `errors = 0`）において：
  - `Proteus tiered` が `c = 64 / 256 / 1,000` 全てでベースライン（`94.1k / 91.2k / 78.1k req/s`）を上回り、`Proteus vm` を上回るスループット（`99,477.8` / `96,962.2` / `82,305.9 req/s`）を達成すること
  - 適応的 Major GC ウォーターマークおよび VM バッファ削減により、`c = 1,000` における `Proteus tiered` / `Proteus vm` の Peak RSS (`VmHWM`) がベースライン（`59.2 MiB` / `55.0 MiB`）から **`34.5 MiB`（-41.7%）/ `25.9 MiB`（-52.9%）**（`<= 38 MiB`）へ改善すること
- [x] セキュリティ境界テスト（ブロッキングソケット手続きの Tier-1 除外、レキシカルキャプチャ無名ラムダ除外、`with-fuel-limit` 隔離、グローバル再定義無効化）が全 PASS し、[test_gc_hybrid.scm](../../../../tests/runtime/test_gc_hybrid.scm)・[test_gc_growth.scm](../../../../tests/runtime/test_gc_growth.scm)・[test_gc_profile.scm](../../../../tests/runtime/test_gc_profile.scm) を含む既存 GC 仕様が 100% 維持されること
- [x] `test_m2_concurrent_http`, `test_proteus_net_libs`, `test_tiered_tier1_srfi_promotion`, `test_srfi_18`, `test_srfi_106`, `test_eval_fallback_and_fuel`, `test_r7rs_jit_cng`（`923/923×4`）, `./bootstrap.sh`（`stage2 == stage3`）, `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`, `ALLOW_SCHEME_CODEGEN_DIFF=1 make check_scheme_no_diff test_fast`, `make test_verify_regression`, `bash .githooks/pre-commit` が 100% PASS すること

---

## 7. 検証・ベンチマーク結果サマリー / Verification & Benchmark Results (`2026-12-17`)

### 品質ゲート・テスト結果
| ゲート / テストスイート | 結果 | 備考 |
| :--- | :---: | :--- |
| `./bootstrap.sh` (3-stage fixed-point) | **PASS** | `stage2-modular == stage3-modular` (SHA-256 `e13f98496ce7682ccc27a919193da7f9d221ae7361c83e467550f21ae42b82d8`)、Stage 0b 5/5・Stage 0c 49/49・Stage 3 スモーク `42` |
| `verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` | **PASS** | 417 ファイル括弧均衡、23/23 lint 単体、124 `.sld` & 56 `.scm` トレーサビリティ |
| `test_gc_hybrid` / `test_gc_growth` / `test_gc_profile` | **PASS** | `gc-hybrid` 17/17×2、`gc-growth` 21/21、`gc-profile` 25/25×5 |
| `make test_tiered_tier1_srfi_promotion` | **PASS** | 4 モード＋AOT ELF、Tier-1 `--stats`（`promotions=5 dispatches=405 code-bytes=17408`）、`redef=(16 115)`・`higher-order=1176`・`host-cb`・`io-guard`・`fuel-cb` 検証 |
| `test_m2_concurrent_http` / `test_proteus_net_libs` / `test_srfi_18` / `test_srfi_106` / `test_eval_fallback_and_fuel` | **PASS** | 全実行モード＋AOT ELF＋3 サーバ × 5 モード E2E PASS |
| `make test_r7rs_jit_cng` | **PASS** | R7RS **923/923×4 エンジン**（Differential Agreement 923/923、0 FAIL/ERROR/TIMEOUT） |
| `ALLOW_SCHEME_CODEGEN_DIFF=1 make check_scheme_no_diff test_fast` / `test_verify_regression` / `pre-commit` | **PASS** | `proteus_sm_cache` / 適応的 Major GC 閾値追加に伴う想定差分確認付き `test_fast` 全 PASS、`test_verify_regression` 6/6、`pre-commit` PASS |

### GC プロファイル比較 (`PROTEUS_GC_STATS=1`, `concurrent_http_server.scm`, `1.5s + 0.4s warmup`)
| エンジン (`c = 64`) | Tiered JIT 統計 | Minor / Major | GC Time (Before → After) | 高速化率 |
| :--- | :--- | :--- | :--- | :---: |
| **`Proteus tiered`** | `promotions=1 dispatches=230,781 code-bytes=2,536` | `109 / 0` | `92 ms (7%)` → **`14 ms (0%)`** | **6.6×** |
| **`Proteus vm`** | — | `101 / 0` | `25 ms (1%)` → **`11 ms (0%)`** | **2.3×** |
| **`Proteus AOT ELF`** | — | `94 / 0` | `9 ms (0%)` → **`9 ms (0%)`** | — |

### M2 並行 HTTP/1.1 ベンチマーク実測 (`python3 benchmarks/network/run_network_bench.py --m2-only`, `failures = 0`, 全ターゲット `errors = 0`)
| Concurrency | Proteus `tiered` (Before → After) | Proteus `vm` (Before → After) | Proteus `cng` (M2) | Proteus AOT ELF (M2) | Rust 1.75.0 | Go 1.22.2 | Python 3.12.3 | Erlang OTP 25 |
| :--- | :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| **`c = 64`** | `94.1k` (`33.9 MiB`) → **`99,477.8 req/s`** (`p99=1.32ms`, `31.2 MiB`) | `99.7k` (`31.6 MiB`) → **`98,328.2 req/s`** (`23.3 MiB`) | `101,488.3 req/s` (`31.1 MiB`) | `96,517.9 req/s` (`23.0 MiB`) | 185,697.3 | 174,820.6 | 87,887.6 | 83,045.6 |
| **`c = 256`** | `91.2k` (`56.8 MiB`) → **`96,962.2 req/s`** (`p99=5.81ms`, **`32.0 MiB`**) | `94.3k` (`52.8 MiB`) → **`95,337.1 req/s`** (**`24.2 MiB`**) | `99,027.2 req/s` (`31.6 MiB`) | `95,670.3 req/s` (`23.9 MiB`) | 192,578.8 | 169,965.6 | 87,202.3 | 83,195.1 |
| **`c = 1,000`** | `78.1k` (`59.2 MiB`) → **`82,305.9 req/s`** (**`p99=19.05ms`**, **`34.5 MiB`** [`-41.7%`]) | `80.7k` (`55.0 MiB`) → **`79,928.9 req/s`** (**`25.9 MiB`** [`-52.9%`]) | `82,306.4 req/s` (**`34.4 MiB`**) | `72,342.6 req/s` (**`25.9 MiB`**) | 196,713.7 | 159,794.2 | 72,450.5 | 81,691.6 |
