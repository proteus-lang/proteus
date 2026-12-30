# [DSN-38] Zero-libc ネットワーク ＆ TCP / HTTP サーバ・クライアント基盤設計書（`epoll` / `io_uring` / OSAL）
## 〜 Single-Source Dual Execution：段階分割（Stage 1〜3）と層分離（L4 TCP / L7 HTTP サーバ・クライアント / マルチ OS OSAL）の二軸アーキテクチャ 〜

- **文書番号**: `DSN-38`
- **文書ステータス**: `ACTIVE (Stage 1 & Stage 2 Core Implemented; Stage 3 / DSN-33-25 Data Plane Integration Planned)`
- **上位・関連文書**:
  - [[REQ-01] システム要求事項定義書](../requirements/REQ-01-system_requirements.md)
  - [[REQ-02] 主要機能一覧](../requirements/REQ-02-feature_list.md)
  - [[MNG-01] 文書管理・ドキュメント台帳](../processes/MNG-01-document_ledger.md)
  - [[DSN-33] Proteus ネイティブ AOT コンパイラ包括設計仕様書](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
  - [[DSN-33-31] Zero-libc / Freestanding Pure Scheme ベアメタルランタイム包括設計仕様書](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [[DSN-33-43] 3方式統合・二村射影 Scheme インタプリタ自動生成アーキテクチャ設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-37] Synapse 二面並行処理ランタイム設計書](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [[DSN-33-25] 検証付きメタコンパイラ＆言語ワークベンチ統合アーキテクチャ設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [[DSN-33-14] 外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場アーキテクチャ設計書](DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)
- **対象サブシステム**:
  - `lib/core/` ([posix.scm](../../lib/core/posix.scm), [port.scm](../../lib/core/port.scm), [eval.scm](../../lib/core/eval.scm), [bytevector.scm](../../lib/core/bytevector.scm), [string.scm](../../lib/core/string.scm), [gc.scm](../../lib/core/gc.scm), [parameter.scm](../../lib/core/parameter.scm), [continuation.scm](../../lib/core/continuation.scm))
  - `lib/scheme/`, `lib/srfi/`
  - `src/vm/` ([bytecode_vm.scm](../../src/vm/bytecode_vm.scm), [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm))
  - `src/driver/` ([jit.scm](../../src/driver/jit.scm), [compile_and_go.scm](../../src/driver/compile_and_go.scm), [driver.scm](../../src/driver/driver.scm), [stdlib_entry.scm](../../src/driver/entries/stdlib_entry.scm))
  - `src/frontends/scheme/` ([010_library.scm](../../src/frontends/scheme/010_library.scm))
  - `src/backends/c/` ([160_backend_c.scm](../../src/backends/c/160_backend_c.scm))
  - `src/runtime/concurrency/` ([context.scm](../../src/runtime/concurrency/context.scm), [io_uring.scm](../../src/runtime/concurrency/io_uring.scm), [io_kqueue.scm](../../src/runtime/concurrency/io_kqueue.scm))
  - `mk/` ([build.mk](../../mk/build.mk))
  - 実装済みネットワーク標準ライブラリ・サンプル配置先: `lib/proteus/net/` ([tcp.sld](../../lib/proteus/net/tcp.sld), [http.sld](../../lib/proteus/net/http.sld)), `examples/tcp/`, `examples/http/`
- **関連 Issue**: [Issue #1108](../issues/closed/1000-1499/1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md)（SRFI 170 POSIX 基盤統合）、[Issue #1114](../issues/closed/1000-1499/1114-create-dsn38-tcp-http-server-and-network-runtime-architecture.md)（DSN-38 策定・Closed）、[Issue #1115](../issues/closed/1000-1499/1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)〜[Issue #1119](../issues/closed/1000-1499/1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)（Stage 1 完了）、[Issue #1120](../issues/closed/1000-1499/1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md)〜[Issue #1129](../issues/closed/1000-1499/1129-add-tcp-nodelay-and-reduce-c1000-fiber-continuation-gc-overhead.md)・[Issue #1133](../issues/closed/1000-1499/1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md)（Stage 2・L4/L7 ライブラリ分離・`epoll`/`TCP_NODELAY` 最適化完了）、[Issue #1130](../issues/closed/1000-1499/1130-optimize-tiered-jit-and-vm-m2-concurrent-http-throughput-and-rss.md)・[Issue #1131](../issues/closed/1000-1499/1131-add-so-reuseport-multi-worker-parallelism-for-http-server.md)（Tiered/VM ＆ `SO_REUSEPORT` 拡張）、[Issue #1139](../issues/closed/1000-1499/1139-integrate-synapse-dual-plane-passes-and-http-data-plane.md)（`DSN-33-25` 連携 Synapse Data Plane 統合）
- **【主査・報告】**: Project Manager (PM) / Systems Architect (SA) / Network Specialist (NET)
- **【共同主査】**: IT Specialist (PLC) / Software Development (SWD) / Information Security Specialist (SEC) / Software Quality Assurance Specialist (QA) / Embedded Systems Specialist (EMB)
- **【参画・協調】**: 全 16 大専門エージェント参画（PM, SEC, SA, QA, DB, NET, IR, STR, SM, EMB, AUD, DES, EDU, SWD, APS, PLC）

---

## 体系目次

- [1. エグゼクティブサマリー ＆ 二段階設計哲学](#1-エグゼクティブサマリー--二段階設計哲学)
  - [1.1 背景と目的](#11-背景と目的)
  - [1.2 段階分割（Stage 1〜3）と層分離（L4 TCP サーバ vs L7 HTTP サーバ）の二軸設計原則](#12-段階分割stage-13と層分離l4-tcp-サーバ-vs-l7-http-サーバの二軸設計原則)
  - [1.3 全体レイヤ構成と二段階アーキテクチャ俯瞰図](#13-全体レイヤ構成と二段階アーキテクチャ俯瞰図)
- [2. 現行コードベース実測ギャップ分析（Baseline Gap Analysis）](#2-現行コードベース実測ギャップ分析baseline-gap-analysis)
  - [2.1 OS・ネットワーク層](#21-osネットワーク層)
  - [2.2 ポート・文字列・バイト列層](#22-ポート文字列バイト列層)
  - [2.3 インタプリタ群固有の制約（VM / Tiered JIT / CNG / eval）](#23-インタプリタ群固有の制約vm--tiered-jit--cng--eval)
  - [2.4 GC・グローバル状態・並行性制約](#24-gcグローバル状態並行性制約)
  - [2.5 AOT コンパイル実行経路固有の制約](#25-aot-コンパイル実行経路固有の制約)
- [3. 機能仕分けマトリクス（第一段階：規格標準層 vs 第二段階以降：規格外層）](#3-機能仕分けマトリクス第一段階規格標準層-vs-第二段階以降規格外層)
- [4. 第一段階詳細設計 — R7RS-small / R7RS-large / SRFI 必須標準基盤](#4-第一段階詳細設計--r7rs-small--r7rs-large--srfi-必須標準基盤)
  - [4.1 Step 1-1: R7RS-small 補完 ＆ 既存 R7RS-large ライブラリのインタプリタ統合](#41-step-1-1-r7rs-small-補完--既存-r7rs-large-ライブラリのインタプリタ統合)
  - [4.2 Step 1-2: SRFI 106 (Basic Socket Interface) の Zero-libc 設計](#42-step-1-2-srfi-106-basic-socket-interface-の-zero-libc-設計)
  - [4.3 Step 1-3: SRFI 170 (POSIX API 必須サブセット) ＆ Issue #1108 統合設計](#43-step-1-3-srfi-170-posix-api-必須サブセット--issue-1108-統合設計)
  - [4.4 Step 1-4: SRFI 207 (Bytestrings) ＆ `(scheme bytevector)`](#44-step-1-4-srfi-207-bytestrings--scheme-bytevector)
  - [4.5 Step 1-5: SRFI 19 (Time/Date UTC サブセット) ＆ SRFI 27 (Random Bits / `getrandom`)](#45-step-1-5-srfi-19-timedate-utc-サブセット--srfi-27-random-bits--getrandom)
  - [4.6 第一段階から意図的に除外する SRFI と根拠](#46-第一段階から意図的に除外する-srfi-と根拠)
  - [4.7 AOT コンパイラ統合設計（GC 有効 stdlib・シンボル境界・マルチターゲット）](#47-aot-コンパイラ統合設計gc-有効-stdlibシンボル境界マルチターゲット)
- [5. 第二段階以降詳細設計 — R7RS / SRFI 規格外コンポーネント](#5-第二段階以降詳細設計--r7rs--srfi-規格外コンポーネント)
  - [5.1 OS 多重化 I/O ＆ シグナル処理](#51-os-多重化-io--シグナル処理)
  - [5.2 M:1 グリーンスレッド設計 ＆ 並列アーキテクチャの進化（Prefork + Fiber → M:N）](#52-m1-グリーンスレッド設計--並列アーキテクチャの進化prefork--fiber--mn)
  - [5.3 インタプリタ群の実行性能・常駐耐性強化](#53-インタプリタ群の実行性能常駐耐性強化)
  - [5.4 汎用 TCP サーバ層（L4 トランスポート基盤: `lib/proteus/tcp/`）](#54-汎用-tcp-サーバ層l4-トランスポート基盤-libproteustcp)
  - [5.5 HTTP/1.1 サーバ層（L7 アプリケーション基盤: `lib/proteus/http/`）](#55-http11-サーバ層l7-アプリケーション基盤-libproteushttp)
  - [5.6 TLS (HTTPS) / 圧縮 / FFI アーキテクチャ方針（L4.5 ストリーム抽象）](#56-tls-https--圧縮--ffi-アーキテクチャ方針l45-ストリーム抽象)
- [6. セキュリティ脅威モデル ＆ CWE 防御契約](#6-セキュリティ脅威モデル--cwe-防御契約)
- [7. 実装ロードマップ（Implementation Roadmap）](#7-実装ロードマップimplementation-roadmap)
  - [7.1 全体ロードマップ依存関係グラフ](#71-全体ロードマップ依存関係グラフ)
  - [7.2 第一段階（Stage 1: R7RS / SRFI 標準基盤 ＆ AOT Dual Execution）詳細計画](#72-第一段階stage-1-r7rs--srfi-標準基盤--aot-dual-execution詳細計画)
  - [7.3 第二段階（Stage 2: 多重化・M:1 グリーンスレッド・最適化・TCP / HTTP サーバ）詳細計画](#73-第二段階stage-2-多重化m1-グリーンスレッド最適化tcp--http-サーバ詳細計画)
  - [7.4 第三段階（Stage 3: M:N 並列・実 `io_uring`・本番 HTTPS / マルチプラットフォーム展開）詳細計画](#74-第三段階stage-3-mn-並列実-io_uring本番-https--マルチプラットフォーム展開詳細計画)
  - [7.5 Example サーバ実装カタログ（`examples/tcp/` ＆ `examples/http/`）](#75-example-サーバ実装カタログexamplestcp--exampleshttp)
  - [7.6 マイルストーン別 E2E 実証シナリオ（M1 / M2 / M3）](#76-マイルストーン別-e2e-実証シナリオm1--m2--m3)
  - [7.7 全ステップ共通の必須品質ゲート基準（`.agents/AGENTS.md` 準拠）](#77-全ステップ共通の必須品質ゲート基準agentsagentsmd-準拠)
- [8. 全 16 大専門エージェント多角的設計レビュー総括（PM 主査）](#8-全-16-大専門エージェント多角的設計レビュー総括pm-主査)

---

## 1. エグゼクティブサマリー ＆ 二段階設計哲学

### 1.1 背景と目的

Proteus は、[DSN-33-43](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) で確立された 4 系統のインタプリタ実行モード（`bin/proteus-vm` バイトコード VM、`bin/proteus` Tiered JIT / `--no-jit` Core-ANF SSOT / `--mode=trace`、`bin/proteus-cng` インメモリ Compile-and-Go）を備え、全 923 件の R7RS-small 適合テストで 100% PASS を達成している。一方で、ランタイムが [DSN-33-31](DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md) に基づく **Zero-libc フリースタンディング静的バイナリ**として設計されているため、OS ネットワーク機能・多重化 I/O・シグナル制御・常駐サーバ向けの言語仕様および実行系サポートが未整備であり、現状のままでは HTTP ウェブサーバを実装・運用することができない。

本設計書（`DSN-38`）は、Proteus のインタプリタ群および AOT コンパイラ双方で実用的かつ安全なネットワークサーバを構築するために不足している要素および改善点を体系的に整理し、**同一の Scheme ソースコードを無改変で (a) 4 系統インタプリタモード と (b) AOT コンパイル生成ネイティブバイナリ（x86-64 / AArch64 ELF）の双方で実行可能にする（Single-Source Dual Execution）**ためのアーキテクチャと実装ロードマップを定義する。

### 1.2 段階分割（Stage 1〜3）と層分離（L4 TCP サーバ vs L7 HTTP サーバ）の二軸設計原則

1. **軸 A — 段階分割（標準層 vs 規格外層）**:
   - **第一段階（Stage 1: R7RS-small / R7RS-large / SRFI 標準仕様層）**: ポータブルな Scheme 標準仕様（R7RS-small のポート/モジュール補完、既存 R7RS-large ライブラリのインタプリタ統合、AOT 向け GC 有効 stdlib ＆ シンボル境界整備、および未実装 SRFI 106 / 170 / 207 / 19 / 27・`(scheme bytevector)`）を先に整備し、TCP Echo および最小 HTTP/1.1 の双方を標準 API のみで動かせる基盤を確立する。
   - **第二・第三段階（Stage 2/3: R7RS / SRFI 規格外コンポーネント層）**: `epoll` / 実カーネル `io_uring` / `rt_sigaction`、M:1 グリーンスレッドと M:N スレッド並列、VM/JIT/CNG フォールバック解消と燃料制御、汎用 TCP サーバ基盤、RFC 9110/9112 準拠 HTTP/1.1 フレームワーク、TLS/FFI 連携を分離して段階導入する。
2. **軸 B — 責務層分離（L4 汎用 TCP サーバ vs L7 HTTP サーバ）**:
   - **L4 汎用 TCP サーバ層（`lib/proteus/tcp/`）**: ソケット待ち受け、接続上限・バックプレッシャー、M:1 グリーンスレッドへの 1 接続＝1 ファイバ割り当て、読み書き/アイドルタイムアウト、例外隔離と確実なクローズ、`SIGINT`/`SIGTERM` 時のグレースフルドレインのみを担当し、**HTTP の知識を一切持たない**。これにより Echo・カスタムバイナリプロトコル・RPC 等にも共通利用できる。
   - **L7 HTTP/1.1 サーバ層（`lib/proteus/http/`）**: L4 TCP サーバから渡される双方向バイトストリーム接続（または L4.5 TLS ラッパ接続）の上で動作するプロトコルアダプタとして設計し、RFC 9110/9112 パース/シリアライズ、Keep-Alive ループ、`chunked`、ルータ、静的配信、HTTP 固有セキュリティ防御を担当する。

### 1.3 全体レイヤ構成と二段階アーキテクチャ俯瞰図

```mermaid
flowchart TD
    subgraph Stage2["第二段階以降 (Stage 2+: 規格外・高並列・L4 TCP / L7 HTTP 分離層)"]
        subgraph LayerL7["L7: HTTP サーバ層 (lib/proteus/http/, examples/http/)"]
            HTTP["HTTP/1.1 パーサ/シリアライザ & ルータ\n(Keep-Alive, Chunked, 静的配信, CWE防御)"]
        end
        subgraph LayerL4_5["L4.5: ストリーム保護層"]
            TLS["TLS / 圧縮方針\n(前段リバースプロキシ併用 または C-ABI FFI)"]
        end
        subgraph LayerL4["L4: 汎用 TCP サーバ層 (lib/proteus/tcp/, examples/tcp/)"]
            TCP["汎用 TCP サーバ\n(Accept, 接続上限, タイムアウト, ドレイン, 例外隔離)"]
            MUX["イベント多重化 & シグナル\n(epoll / 実io_uring / rt_sigaction / writev / sendfile)"]
            PAR["M:1 グリーンスレッド + Prefork -> M:N 並列\n(VM ファイバ / AOT マイクロスタック + epoll 自動パーク)"]
        end
        ENG["インタプリタ最適化\n(guard/record/UTF-8 フォールバック解消, リクエスト燃料隔離)"]
        HTTP --> TLS
        TLS --> TCP
        HTTP -.->|"平文直結"| TCP
        TCP --> MUX
        TCP --> PAR
        ENG --> HTTP
        ENG --> TCP
    end

    subgraph Stage1["第一段階 (Stage 1: R7RS-small / R7RS-large / SRFI 標準層)"]
        STD["既存 R7RS-large 統合 & import 実動作化\n(hash-table, json, regex, list, format, charset 等)"]
        PORT["R7RS-small ポート安全化\n(short-write 再送, EINTR/EAGAIN/EOF 分離)"]
        S106["SRFI 106: Basic Socket Interface\n(socket/bind/listen/accept4/sendto MSG_NOSIGNAL)"]
        S170["SRFI 170: POSIX API 必須サブセット\n(stat, getdents64, mkdir, getcwd, pid, nanosleep)"]
        S207["SRFI 207 Bytestrings & scheme/bytevector\n(O(n) バイト列検索/分割, エンディアン変換)"]
        S1927["SRFI 19 UTC日時 & SRFI 27 乱数\n(RFC 9110 Date整形, Linux getrandom)"]
        S106 --> PORT
        STD --> S207
    end

    subgraph Base["現行 Proteus Zero-libc 基盤 (Dual Execution)"]
        SYSCALL["直接 Linux x86-64 / AArch64 %raw-syscall\n(lib/core/posix.scm)"]
        INTERP["4系統インタプリタ実行系\n(proteus-vm / proteus tiered,eval / proteus-cng)"]
        AOT["AOT コンパイラ & 内蔵 ELF リンカ\n(driver.scm / proteus_stdlib_gc.o / Pass 010)"]
    end

    TCP --> S106
    HTTP --> S170
    HTTP --> S207
    HTTP --> S1927
    HTTP --> STD
    MUX --> S106
    S106 --> SYSCALL
    S170 --> SYSCALL
    S1927 --> SYSCALL
    PORT --> SYSCALL
    STD --> INTERP
    STD --> AOT
    ENG --> INTERP
    PAR --> AOT
```

---

## 2. 現行コードベース実測ギャップ分析（Baseline Gap Analysis）

本節は、現行リポジトリの各ソースファイルを直接検証して特定したギャップを記録する。

### 2.1 OS・ネットワーク層

1. **TCP/IP ソケット用システムコールと Scheme API の欠如**:
   - [lib/core/posix.scm](../../lib/core/posix.scm) に定義されている Linux システムコールは `read`, `write`, `open`/`openat`, `close`, `lseek`, `access`/`faccessat`, `unlink`/`unlinkat`, `chmod`/`fchmodat`, `dup2`/`dup3`, `fork`/`clone`, `execve`, `wait4`, `mmap`, `mprotect`, `munmap`, `mremap`, `clock_gettime`, `poll`/`ppoll` のみに限定されている。
   - **`socket`, `bind`, `listen`, `accept`/`accept4`, `connect`, `sendto`, `recvfrom`, `setsockopt`, `getsockopt`, `getsockname`, `getpeername`, `shutdown`, `fcntl` (`O_NONBLOCK`/`FD_CLOEXEC`)** が存在せず、[docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md) においても **SRFI 106 は未サポート (`×`)** と記録されている。
   - さらに [lib/core/eval.scm](../../lib/core/eval.scm) の `make-interaction-environment` には `%raw-syscall` や `sys-*` 系プリミティブが露出していないため、インタプリタ上のユーザースクリプトから直接システムコールを発行することもできない。
2. **シグナル制御（`SIGPIPE` / `SIGINT` / `SIGTERM`）の欠如**:
   - `rt_sigaction` が未実装である。Linux 上でクライアントが切断した TCP ソケットへ `sys-write` を発行すると **`SIGPIPE` によりサーバプロセスが即死**する。`SIGPIPE` の `SIG_IGN` 設定、または `sendto(..., MSG_NOSIGNAL)` の利用が不可欠である。
   - グレースフルシャットダウン向けの `SIGINT` / `SIGTERM` ハンドリングも存在しない。
3. **複数 FD の I/O 多重化および実カーネル `io_uring` の未接続**:
   - [lib/core/posix.scm](../../lib/core/posix.scm) の `sys-fd-ready?` は単一 FD・タイムアウト 0 固定の `poll` のみであり、複数接続を同時に待機するイベントループを構成できない。
   - [src/runtime/concurrency/io_uring.scm](../../src/runtime/concurrency/io_uring.scm) は `io-uring-poll-completions!` 内で `result-bytes = len` を返すユーザー空間シミュレータとして動作しており、SQ/CQ リングの `mmap` や `IORING_OP_ACCEPT` / `RECV` / `SEND` / `POLL_ADD` / `TIMEOUT` の実カーネル投入は行われていない。また [src/runtime/concurrency/io_kqueue.scm](../../src/runtime/concurrency/io_kqueue.scm) の低レベルスタブは `#f` を返す状態である。
   - [mk/build.mk](../../mk/build.mk) における `bin/proteus` および `bin/proteus-vm` のビルド定義には、Synapse 並行ランタイム（`scheduler.scm`, `io_uring.scm`, `context.o`, `thread.o`, `futex.o`, `io_uring.o`）が一切リンクされていない。
4. **静的配信・時間・暗号論的乱数向け POSIX API の不足**:
   - `stat`/`fstat`/`newfstatat`、`getdents64`、`mkdir`、`getcwd`、`getpid`、`nanosleep`、`getrandom`、`writev`、`sendfile` が未実装である。

### 2.2 ポート・文字列・バイト列層

1. **[lib/core/port.scm](../../lib/core/port.scm) のストリーム I/O 不適合**:
   - **Short-write 未対応**: `port-flush-output`, `port-write-string-range`, `port-write-bytevector-range` が `sys-write` の戻り値（実際に書き込まれたバイト数または負のエラーコード）を検査せず破棄しているため、カーネル送信バッファ満杯時の部分書き込みでデータ欠損が発生する。
   - **読み込みエラーと EOF の混同**: `port-read-char` / `port-peek-char` は `sys-read` の戻り値が `<= 0` であれば一律 `(eof-object)` を返すため、正常切断 (`0`)、非ブロッキング待ち (`-EAGAIN`)、割り込み (`-EINTR`)、接続リセット (`-ECONNRESET`) を区別できない。
   - **ブロッキング過多**: `port-read-bytevector!` は要求バイト数に達するか EOF になるまで `port-read-u8` を 1 バイトずつ繰り返す。HTTP/1.1 Keep-Alive のように EOF が即座に到来しないストリームでは永久にブロックするため、「1 回の `recv`/`read` で受信できたバイト数だけ返す」操作と、FD から双方向ソケットポートを生成する機構が必要である。
2. **文字列参照の計算量問題**:
   - [lib/core/eval.scm](../../lib/core/eval.scm) および [src/vm/bytecode_vm.scm](../../src/vm/bytecode_vm.scm) では `string-length` / `string-ref` が `%utf8-string-length` / `%utf8-string-ref`（[lib/core/string.scm](../../lib/core/string.scm)）に結合されており、UTF-8 可変長コードポイントの先頭から毎回 `O(n)` で走査する。
   - 文字列に対して 1 文字ずつ `string-ref` で HTTP ヘッダをパースすると `O(n^2)` となり、CPU 枯渇（CWE-400）の原因になる。HTTP パースには `bytevector` ベースの `O(1)` インデックスアクセスおよびバイト列操作（SRFI 207）が不可欠である。

### 2.3 インタプリタ群固有の制約（VM / Tiered JIT / CNG / eval）

1. **デフォルト Fuel 上限による常駐プロセスの強制終了**:
   - [src/vm/bytecode_vm.scm](../../src/vm/bytecode_vm.scm) で `*vm-default-fuel*` が `50000000` に定義されている。`proteus-vm` および `proteus` (tiered) は `--fuel=unlimited` を指定しない限り一定命令実行後に `fuel limit exceeded` で停止する。
   - 一方で無限ループを許容すると暴走リクエストハンドラがサーバ全体を停止させるため、イベントループ外殻は無制限としつつ**1 リクエスト単位で fuel を区切る機構**が求められる。
2. **Web サーバ中核構文の低速 Tree-Walk `eval` へのフォールバック**:
   - [src/driver/jit.scm](../../src/driver/jit.scm)（`%tiered-uses-dynamic-macro?`）では、`guard`, `with-exception-handler`, `raise`, `raise-continuable`, `define-record-type`, `call/cc` 等を含むフォームが Bytecode VM / Tier-1 JIT をバイパスし、低速な `eval` にフォールバックする。
   - [src/vm/bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)（`%vm-uses-dynamic-macro?`）でも `define-record-type`, `call/cc` 等が同様のフォールバック対象となっている。
   - [src/driver/compile_and_go.scm](../../src/driver/compile_and_go.scm)（`*cng-ssot-fallback-syms*`）では `string-ref`, `string-length`, `utf8->string`, `string->utf8`, `define-record-type`, `case-lambda`, `guard`, `raise` 等が SSOT フォールバック対象になっている。
   - リクエスト/レスポンス構造体（`define-record-type`）、ハンドラ例外隔離（`guard`）、バイト/UTF-8 変換は HTTP サーバのホットパスそのものであり、フォールバック解消が性能上の重要課題となる。
3. **動的 `import` と既存 R7RS-large ライブラリの未露出**:
   - [src/vm/bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm) では `(import ...)` が何も行わない no-op（未指定値返却）になっている。
   - リポジトリには [lib/core/hashtable.scm](../../lib/core/hashtable.scm)、[lib/core/json.scm](../../lib/core/json.scm)、[lib/core/regex.scm](../../lib/core/regex.scm) などが実装済みであるにもかかわらず、[lib/core/eval.scm](../../lib/core/eval.scm) の `%lookup-library-exports` / `make-interaction-environment` にはこれらが未登録であり、`json.scm` や `regex.scm` は [mk/build.mk](../../mk/build.mk) の `bin/proteus`・`bin/proteus-vm` 結合リストにも含まれていない。

### 2.4 GC・グローバル状態・並行性制約

1. **シングルスレッド前提の STW コピー GC**:
   - [lib/core/gc.scm](../../lib/core/gc.scm) は単一スレッドのコールスタック（`%get-rsp`〜`gc-gen-bottom`）と単一のヒープポインタ（`%r12`）を前提としており、OS マルチスレッド上で共有ヒープから並列アロケーションを行うことができない。
2. **プロセスグローバル可変セルの競合**:
   - `current-input-port` / `current-output-port` / `current-error-port`（[lib/core/port.scm](../../lib/core/port.scm)）、`make-parameter`（[lib/core/parameter.scm](../../lib/core/parameter.scm)）、`dynamic-wind` の `*proteus-wind-cell*`（[lib/core/continuation.scm](../../lib/core/continuation.scm)）がすべて単一の共有 `cons` セルで実装されており、複数接続・複数タスクの並行処理で状態が破壊される。
3. **GC ファイナライザの不在**:
   - [lib/core/ephemeron.scm](../../lib/core/ephemeron.scm) による弱参照はあるが、ソケットやファイルの FD を GC 回収時に自動クローズするファイナライザが存在しない。例外パス等で `close-port` 漏れが起きると FD リークにより `EMFILE` に至るリスクがある。

### 2.5 AOT コンパイル実行経路固有の制約

1. **AOT 標準ライブラリ (`build/proteus_stdlib.o`) の `(!gc none)` 制約**:
   - `proteus --target=elf`（[src/driver/driver.scm](../../src/driver/driver.scm)）が自動リンクする標準ライブラリオブジェクト `build/proteus_stdlib.o` は、[src/driver/entries/stdlib_entry.scm](../../src/driver/entries/stdlib_entry.scm) および [mk/build.mk](../../mk/build.mk) において **`(!gc none)`** でコンパイルされている。
   - 長時間常駐する AOT ウェブサーバでは GC が必須だが、`proteus_stdlib.o` 側に GC セーフポイント・スタックマップ・ライトバリアが無い状態でユーザー側のみ GC を有効にすると、stdlib 内部でのヒープ確保によるリークや世代間ポインタ破損を引き起こす。
2. **分割コンパイル時のシンボル境界未定義リスク**:
   - AOT コンパイラは Pass 010（[src/frontends/scheme/010_library.scm](../../src/frontends/scheme/010_library.scm)）で `(import ...)` された `.sld` を `(include ...)` 展開する。新設する SRFI モジュール群と `proteus_stdlib*.o` に含めるコアモジュールの責務境界を明確に定義しない場合、静的リンク時のシンボル重複定義（または未定義参照）が発生する。
3. **内蔵 ELF リンカのリンク対象制限**:
   - [src/driver/driver.scm](../../src/driver/driver.scm) の `--target=elf` 経路は現在 `(list user-obj-bv stdlib-path)` の 2 オブジェクトのみをリンクするため、アセンブリ実装（`io_uring.o` / `thread.o` / `context.o`）を追加で必要とする場合は単一コマンドで自動リンクできない。
4. **Portable C バックエンドの `%syscall` 展開制約**:
   - [src/backends/c/160_backend_c.scm](../../src/backends/c/160_backend_c.scm) は `%syscall` LIR 命令を Linux 前提の `syscall(...)` 呼び出しとしてそのまま出力するため、macOS / BSD / Windows 等へ移植可能な C99 ソースを出力する経路ではそのまま利用できない。

---

## 3. 機能仕分けマトリクス（第一段階：規格標準層 vs 第二段階以降：規格外層）

| 段階 | 責務層 | 仕様 / 技術要素 | 現行ステータス | 主な対象・新設ファイル | 役割・優先度 |
| :---: | :---: | :--- | :---: | :--- | :--- |
| **第1段階** | 共通基盤 | **R7RS-small §5.2 / §5.6** `(import ...)` 動的解決 | 一部 / VM no-op | [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm), [eval.scm](../../lib/core/eval.scm), [jit.scm](../../src/driver/jit.scm) | **P0**: ライブラリ分割された TCP/HTTP コードの実行に必須 |
| **第1段階** | 共通基盤 | **R7RS-small §6.13** ポート I/O 堅牢化（short-write / errno 分離） | △（一部欠陥） | [port.scm](../../lib/core/port.scm) | **P0**: ソケット/ファイル書き込み欠損と誤 EOF 判定の解消 |
| **第1段階** | 共通基盤 | **AOT GC 有効 stdlib (`build/proteus_stdlib_gc.o`) ＆ シンボル境界規約** | 未対応 (`(!gc none)` 固定) | [stdlib_entry.scm](../../src/driver/entries/stdlib_entry.scm), [driver.scm](../../src/driver/driver.scm), [build.mk](../../mk/build.mk) | **P0**: 常駐 AOT サーバの安全な GC 稼働と二重定義防止 |
| **第1段階** | 共通基盤 | **既存 R7RS-large / SRFI 統合**（`hash-table`, `json`, `regex`, `list`, `format`, `charset`, `comparator`, `text`, `bitwise`, `flexvector`） | AOT ◎ / インタプリタ未結合 | [build.mk](../../mk/build.mk), [eval.scm](../../lib/core/eval.scm) | **P0**: JSON API、ヘッダ辞書、ルーティングの標準基盤 |
| **第1段階** | **L4 TCP** | **SRFI 106** Basic Socket Interface (`(srfi 106)`) | ×（未実装） | [posix.scm](../../lib/core/posix.scm), `lib/core/socket.scm`, `lib/srfi/106.sld` | **P0**: Zero-libc TCP ソケット生成・Accept・Send/Recv |
| **第1段階** | 共通基盤 | **SRFI 170** POSIX API 必須サブセット (`(srfi 170)`) | △（一部） | [posix.scm](../../lib/core/posix.scm), `lib/srfi/170.sld`（[Issue #1108](../issues/closed/1000-1499/1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) 統合） | **P0**: `stat`, `getdents64`, `mkdir`, `getcwd`, `pid`, `nanosleep`, `posix-error` |
| **第1段階** | **L4/L7 共通** | **SRFI 207** Bytestrings ＆ **`(scheme bytevector)`** | ×（未実装） | `lib/core/bytestring.scm`, `lib/srfi/207.sld`, `lib/scheme/bytevector.sld` | **P1**: `O(n)` バイト列パース・エンディアン変換 |
| **第1段階** | **L7 HTTP** | **SRFI 19** Time Data Types（UTC 日時サブセット） | ×（未実装） | `lib/core/time_srfi19.scm`, `lib/srfi/19.sld` | **P1**: RFC 9110 `Date` / `Last-Modified` / `Expires` 生成 |
| **第1段階** | **L7 HTTP** | **SRFI 27** Sources of Random Bits (`getrandom`) | ×（未実装） | `lib/core/random.scm`, `lib/srfi/27.sld` | **P1**: セッション ID / CSRF トークン / Request ID 生成 |
| **第1段階** | **Example** | **Stage 1 リファレンス Example（TCP Echo / 最小 HTTP/1.1）** | 未実装 | `examples/tcp/minimal_echo_server.scm`, `examples/http/minimal_http_server.scm` | **P0**: M1 検証用・単一ソース Dual Execution 参照実装 |
| **第2段階** | **L4 TCP** | **I/O 多重化・シグナル・ゼロコピー送信**（`epoll` / `rt_sigaction` / `writev` / `sendfile` / FD ファイナライザ） | 未実装 | [posix.scm](../../lib/core/posix.scm), `lib/proteus/net/`, [gc.scm](../../lib/core/gc.scm) | **P0 (Stage 2)**: C10K 非同期多重化、`SIGPIPE` 無視、グレースフル終了 |
| **第2段階** | **L4 TCP** | **M:1 グリーンスレッド（SRFI 18 互換 API / VM ファイバ ＆ AOT マイクロスタック GC ルート連携 / タスクローカル動的状態）** | 未実装 | [context.scm](../../src/runtime/concurrency/context.scm), [bytecode_vm.scm](../../src/vm/bytecode_vm.scm), [gc.scm](../../lib/core/gc.scm), [parameter.scm](../../lib/core/parameter.scm), [port.scm](../../lib/core/port.scm), [continuation.scm](../../lib/core/continuation.scm) | **P0 (Stage 2)**: 1 接続＝1 ファイバの同期記述と STW GC 競合ゼロの両立 |
| **第2段階** | **L4 TCP** | **汎用 TCP サーバ基盤（接続ループ・同時接続上限・タイムアウト・ドレイン・`SO_REUSEPORT` プレフォーク）** | 未実装 | `lib/proteus/tcp/`, `examples/tcp/concurrent_tcp_server.scm` | **P0 (Stage 2)**: HTTP 非依存の再利用可能な L4 サーバエンジン |
| **第2段階** | 共通基盤 | **インタプリタ高速化・燃料制御**（`guard`/`define-record-type`/`case-lambda`/UTF-8 フォールバック解消、リクエスト単位 fuel） | 課題あり | [jit.scm](../../src/driver/jit.scm), [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm), [compile_and_go.scm](../../src/driver/compile_and_go.scm), [bytecode_vm.scm](../../src/vm/bytecode_vm.scm) | **P1 (Stage 2)**: 実用スループット確保・DoS 隔離 |
| **第2段階** | **L7 HTTP** | **HTTP/1.1 サーバ層 ＆ Web 基盤**（パーサ/シリアライザ、`chunked`、Keep-Alive、ルータ、静的配信、CWE 防御） | 未実装 | `lib/proteus/http/`, `examples/http/concurrent_web_server.scm` | **P0 (Stage 2)**: L4 TCP 上で動作する RFC 9110/9112 準拠サーバ |
| **第3段階** | **L4/共通** | **実 `io_uring` ・ M:N マルチスレッド GC/OS TLS ・ AOT リンカ拡張** | シミュレータ / 未実装 | [io_uring.scm](../../src/runtime/concurrency/io_uring.scm), [gc.scm](../../lib/core/gc.scm), [driver.scm](../../src/driver/driver.scm), [build.mk](../../mk/build.mk) | **P1 (Stage 3)**: マルチコア並列・ゼロ syscall I/O・Synapse 結合 |
| **第3段階** | **L4.5 / 多環境** | **TLS (HTTPS) / 圧縮 / FFI 連携 ・ Portable C OSAL 抽象** | 未実装 | `src/runtime/`, `lib/proteus/crypto/`, [160_backend_c.scm](../../src/backends/c/160_backend_c.scm), `examples/http/realtime_https_server.scm` | **P2 (Stage 3)**: 本番 HTTPS 終端・WebSocket・macOS/BSD/Win 対応 |

---

## 4. 第一段階詳細設計 — R7RS-small / R7RS-large / SRFI 必須標準基盤

### 4.1 Step 1-1: R7RS-small 補完 ＆ 既存 R7RS-large ライブラリのインタプリタ統合

#### 4.1.1 [lib/core/port.scm](../../lib/core/port.scm) のストリーム I/O 堅牢化
1. **`%sys-write-all` による short-write ＆ `EINTR` 再試行ループ**:
   - `sys-write` の戻り値 `n` を検査し、`n = -4` (`EINTR`) の場合は再試行、`0 < n < remaining` の場合はポインタを進めて残余バイトを書き切る。
   - `-32` (`EPIPE`) や `-104` (`ECONNRESET`) 等の致命的エラー時は `(list 'file-error ...)`（または SRFI 170 統合後は `posix-error` を兼ねる例外）を送出する。
2. **読み込みにおける EOF とエラーの厳格分離**:
   - `sys-read` 戻り値 `n = 0` のみを `(eof-object)` とする。
   - `n = -4` (`EINTR`) は自動リトライし、`n = -11` (`EAGAIN`/`EWOULDBLOCK`) は非ブロッキング待機状態として呼び出し元（ソケット層／イベントループ）が判別可能とする。その他の負値 (`< 0`) は I/O 例外とする。
3. **非ブロック部分読み出し（`port-read-some-bytevector!`）の基盤整備**:
   - 従来の R7RS `read-bytevector!`（要求長または EOF までループ）とは別に、1 回のカーネル `read` / `recv` で到着済みのバイト列を即座に返す内部プリミティブを用意し、SRFI 106 の `socket-recv` および HTTP リクエストバッファリングと直結させる。

#### 4.1.2 インタプリタ群の `(import ...)` 実動作化 ＆ 既存 R7RS-large 結合
1. **ビルド結合（[mk/build.mk](../../mk/build.mk)）**:
   - `build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` の結合対象に、既存実装済みの `lib/core/list.scm`, `lib/core/charset.scm`, `lib/core/hashtable.scm`, `lib/core/json.scm`, `lib/core/regex.scm`, `lib/core/text.scm`, `lib/core/flexvector.scm`, `lib/core/mapping.scm`, `lib/core/set.scm`, `lib/core/stream.scm`, `lib/core/generator.scm`, `lib/core/lseq.scm`, `lib/core/ideque.scm`, `lib/core/ilist.scm`, `lib/core/rlist.scm`, `lib/core/list-queue.scm`, `lib/core/maybe.scm` のうち未結合モジュールを（`lint_sexpr` 準拠・AOT サイズ影響を確認の上で）段階統合する。最低限 HTTP サーバで必須となる **`hashtable.scm`, `json.scm`, `regex.scm`, `text.scm`, `flexvector.scm`** は最優先で組み込む。
2. **`%lookup-library-exports` 拡張（[lib/core/eval.scm](../../lib/core/eval.scm)）**:
   - `(scheme hash-table)`, `(srfi 69)`, `(srfi 125)`, `(scheme json)`, `(srfi 180)`, `(scheme regex)`, `(srfi 115)`, `(scheme list)`, `(srfi 1)`, `(scheme charset)`, `(srfi 14)`, `(scheme format)`, `(srfi 28)`, `(srfi 48)`, `(scheme bitwise)`, `(srfi 151)`, `(scheme text)`, `(srfi 135)`, `(scheme flexvector)`, `(srfi 214)` 等をライブラリ登録する。
3. **VM / Eval / CNG における `(import ...)` 解決**:
   - [src/vm/bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm) の `((eq? head 'import) ...)` を no-op から脱却させ、`environment` / `%resolve-import-set` を通じて解決したシンボル束縛（`only`/`except`/`prefix`/`rename` 修飾子適用済み）を `glob-env` へ注入する。
   - ユーザー定義 `.sld` については `proteus-resolve-load-path`（`-I` / `-A` 指定パス対応）を用いてオンデマンドロード・キャッシュする。

### 4.2 Step 1-2: SRFI 106 (Basic Socket Interface) の Zero-libc 設計

#### 4.2.1 公開 API 仕様（`(srfi 106)` / `lib/srfi/106.sld`）
- **ソケット生成・接続・待ち受け**:
  - `make-client-socket node service [ai-family [ai-socktype [ai-flags [ai-protocol]]]]`
  - `make-server-socket service [ai-family [ai-socktype [ai-protocol]]]`（デフォルトで `SO_REUSEADDR = 1` を設定、`backlog` はシステム上限内にクランプ）
- **状態・送受信・終了**:
  - `socket?`, `socket-accept`, `socket-recv socket size [flags]`, `socket-send socket bv [flags]`, `socket-shutdown socket how`, `socket-close socket`, `call-with-socket socket proc`
  - `socket-input-port socket`, `socket-output-port socket`（同一ソケット FD をラップする R7RS バイナリポート。片側クローズで二重 `sys-close` しないよう共有状態セルで FD ライフサイクルを管理する）
- **定数**:
  - `*af-unspec*`, `*af-inet*`, `*af-inet6*`, `*sock-stream*`, `*sock-dgram*`, `*ai-passive*`, `*ipproto-ip*`, `*ipproto-tcp*`, `*ipproto-udp*`, `*shut-rd*`, `*shut-wr*`, `*shut-rdwr*`, `*msg-peek*`, `*msg-oob*`, `*msg-waitall*`

#### 4.2.2 Linux 直接システムコール番号 ＆ ABI 契約

| システムコール | Linux x86-64 番号 | Linux AArch64 番号 | 主な用途・セキュリティ要件 |
| :--- | :---: | :---: | :--- |
| `socket` | `41` | `198` | `SOCK_CLOEXEC` (`02000000` / `0x80000`) を自動付与し `execve` への FD 漏洩を防止 |
| `bind` | `49` | `200` | `sockaddr_in` (16B) / `sockaddr_in6` (28B) のバインド |
| `listen` | `50` | `201` | パッシブ待ち受け化 |
| `accept` / `accept4` | `43` / `288` | `202` / `242` | `accept4(..., SOCK_CLOEXEC)` を優先使用（フォーク時 FD 漏洩防止） |
| `connect` | `42` | `203` | クライアント接続（結合テストでも必須） |
| `sendto` | `44` | `206` | **`MSG_NOSIGNAL` (`0x4000`) を常時 OR 付与**し、相手先切断時の `SIGPIPE` 即死を防止 |
| `recvfrom` | `45` | `207` | `socket-recv` 用。1 回のカーネル受信で取得したバイト列のみ返却（Keep-Alive で詰まらない） |
| `shutdown` | `48` | `210` | `SHUT_RD=0`, `SHUT_WR=1`, `SHUT_RDWR=2` |
| `setsockopt` / `getsockopt` | `54` / `55` | `208` / `209` | `SOL_SOCKET=1`, `SO_REUSEADDR=2`, `SO_REUSEPORT=15`, `IPPROTO_TCP=6`, `TCP_NODELAY=1` |
| `getsockname` / `getpeername` | `51` / `52` | `204` / `205` | エフェメラルポート (`0` バインド) 取得・接続元 IP ログ記録 |

#### 4.2.3 Zero-libc におけるアドレス解決（`node` / `service`）と GC 安全性
- **GC 移動安全性**: Proteus はコピー GC を採用しているため、カーネルシステムコール実行中に GC が走らないこと（`sys-*` ラッパー内でのゼロアロケーション、または必要時の pinned/off-heap バッファ使用）を保証する。
- **ホスト名・サービス解決**: Zero-libc 環境には glibc `getaddrinfo` が存在しないため、第一段階では (1) `#f` / `"0.0.0.0"` / `"::"`（ワイルドカード）、`"localhost"` (`127.0.0.1` / `::1`)、ドット区切り IPv4（`inet_pton` 相当の Pure Scheme パーサ）、コロン区切り IPv6、(2) ポート番号文字列・整数（`"8080"` / `8080`）、(3) `/etc/hosts` 参照を実装する。外部 DNS（UDP/TCP ポート 53 クエリ）は拡張点として分離する。
- **送信保証**: `socket-send` は `sendto(..., MSG_NOSIGNAL)` を短書込み再送ループ付きで呼び出し、全バイト送信完了またはエラー送出を保証する。

### 4.3 Step 1-3: SRFI 170 (POSIX API 必須サブセット) ＆ Issue #1108 統合設計

[Issue #1108](../issues/closed/1000-1499/1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) で計画されている `sys-pipe` / `sys-mkdir` / `sys-getdents64` / `stat` と完全に整合させ、共通の低レベル syscall を [lib/core/posix.scm](../../lib/core/posix.scm) に集約した上で、標準 API として `(srfi 170)` を提供する。

#### 4.3.1 Linux システムコール番号（x86-64 / AArch64）

| システムコール | Linux x86-64 番号 | Linux AArch64 番号 | 用途 |
| :--- | :---: | :---: | :--- |
| `newfstatat` / `fstat` | `262` / `5` | `79` / `80` | ファイルサイズ (`st_size`)、更新時刻 (`st_mtime`)、種別 (`S_ISREG`, `S_ISDIR`, `S_ISLNK`) |
| `getdents64` | `217` | `61` | ディレクトリエントリ列挙（静的ファイル一覧、パス探索） |
| `mkdir` / `mkdirat` | `83` / `258` | `34` (`mkdirat`) | ディレクトリ作成（AArch64 は `AT_FDCWD=-100` で `mkdirat` 統一可能） |
| `getcwd` / `chdir` | `79` / `80` | `17` / `49` | カレントディレクトリ取得・変更 |
| `getpid` | `39` | `172` | プロセス ID 取得（ログ、一時ファイル分離、ワーカー識別） |
| `nanosleep` | `35` | `101` | サブセカンド待機・リトライバックオフ |
| `fcntl` | `72` | `25` | `F_GETFL`/`F_SETFL` (`O_NONBLOCK`)、`F_GETFD`/`F_SETFD` (`FD_CLOEXEC`) |

> **アーキテクチャ注意**: Linux `struct stat` のフィールドオフセット（`st_mode`, `st_size`, `st_mtim`）は x86-64 と AArch64 でレイアウトが異なるため、`cond-expand` によりアーキテクチャ別に正確なバイトオフセットでデコードする（あるいはオフセット検証単体テストを `tests/runtime/` に配置する）。

#### 4.3.2 SRFI 170 必須公開 API
- **エラー表現**: `posix-error?`, `posix-error-name`, `posix-error-number`, `posix-error-message`
- **ファイル・ディレクトリ**: `file-info path/port [follow?]`, `file-info?`, `file-info:size`, `file-info:mtime`, `file-info:mode`, `file-info:regular?`, `file-info:directory?`, `file-info:symlink?`, `directory-files dir [dotfiles?]`, `create-directory fname [mode]`, `current-directory [dir]`
- **プロセス・時刻**: `pid`, `posix-time`, `monotonic-time`

### 4.4 Step 1-4: SRFI 207 (Bytestrings) ＆ `(scheme bytevector)`

1. **SRFI 207 (`lib/core/bytestring.scm`, `lib/srfi/207.sld`)**:
   - Proteus では [lib/core/string.scm](../../lib/core/string.scm) の `string-ref` が UTF-8 コードポイント走査のため `O(n)` になる制約がある。SRFI 207 は `bytevector`（固定 1 バイト `O(1)` 参照）上で ASCII 互換の検索・スライス・分割・結合を提供する。
   - **必須実装 API**: `bytestring`, `make-bytestring`, `bytestring->list`, `bytevector->hex-string`, `hex-string->bytevector`, `bytevector->base64`, `base64->bytevector`, `bytestring=?`, `bytestring<?`, `bytestring-index`, `bytestring-index-right`, `bytestring-break`, `bytestring-span`, `bytestring-split`, `bytestring-join`, `bytestring-starts-with?`, `bytestring-ends-with?`, `bytestring-replace`。
   - **副次メリット**: SRFI 207 標準に含まれる `bytevector->base64` / `base64->bytevector` により、HTTP Basic 認証や WebSocket ハンドシェイク用エンコードも規格準拠の範囲で同時に手に入る。
2. **`(scheme bytevector)` (`lib/scheme/bytevector.sld`)**:
   - R6RS / R7RS-large 互換のエンディアン指定数値アクセス（`endianness`, `bytevector-u16-ref`, `bytevector-u16-set!`, `bytevector-u32-ref`, `bytevector-u32-set!`, `bytevector-u64-ref`, `bytevector-u64-set!`, `bytevector-s16-ref`, `bytevector-s32-ref` 等）を追加し、`sockaddr` 構築やバイナリプロトコル処理を安全・高速化する。

### 4.5 Step 1-5: SRFI 19 (Time/Date UTC サブセット) ＆ SRFI 27 (Random Bits / `getrandom`)

1. **SRFI 19 (`lib/core/time_srfi19.scm`, `lib/srfi/19.sld`)**:
   - 既存の `sys-clock-gettime-realtime` / `sys-clock-gettime-monotonic`（[lib/core/posix.scm](../../lib/core/posix.scm)）と直結させ、`current-time`, `time-utc`, `time-monotonic`, `time-difference`, `time-utc->date`, `date->time-utc`, `date-year`, `date-month`, `date-day`, `date-hour`, `date-minute`, `date-second`, `date-week-day`, `date->string`, `string->date` を提供する。
   - HTTP サーバで必須となる **RFC 9110 IMF-fixdate 形式**（例: `Tue, 15 Dec 2026 01:45:21 GMT`）および ISO-8601 ログ時刻の正確なフォーマット・パースに対応する。
2. **SRFI 27 (`lib/core/random.scm`, `lib/srfi/27.sld`)**:
   - Linux `getrandom` システムコール（x86-64: `318`, AArch64: `278`）を直接呼び出し、暗号論的に安全なエントロピー取得（`sys-getrandom!`）を実装する。
   - `default-random-source`, `make-random-source`, `random-integer`, `random-real`, `random-source-randomize!` に加え、セッション ID や CSRF トークン生成向けにカーネル `getrandom` 直結のランダムバイト列ソースを提供する。

### 4.6 第一段階から意図的に除外する SRFI と根拠

| SRFI | 名称 | 第一段階から除外する根拠 |
| :--- | :--- | :--- |
| **SRFI 18** | Multithreading | 現行 [lib/core/gc.scm](../../lib/core/gc.scm) の STW コピー GC がシングルスレッド前提であり、かつ `parameter.scm` / `port.scm` / `continuation.scm` の状態が共有されているため。**Stage 2a で現行 GC と衝突しない「M:1 グリーンスレッド＋`epoll` 自動パーク」として SRFI 18 互換 API を先行実装**し、Stage 3 の M:N マルチスレッド化へユーザーコード無改変で橋渡しする（§5.2）。 |
| **SRFI 35 / 36** | Conditions / I/O Conditions | 第一段階では R7RS-small 標準の `error-object?` / `file-error?` と SRFI 170 の `posix-error?` で全エラー表現が完結するため、優先度を下げてよい。 |

### 4.7 AOT コンパイラ統合設計（GC 有効 stdlib・シンボル境界・マルチターゲット）

#### 4.7.1 GC 有効 AOT 標準ライブラリ (`build/proteus_stdlib_gc.o`) と自動リンク選択
1. **デュアル stdlib オブジェクト構成**:
   - コンパイラの自己ブートストラップ（`stage2 == stage3`）およびビルド時間最適化のための `(!gc none)` 版 `build/proteus_stdlib.o` はそのまま維持し、既存 AOT コード生成への影響（`make check_scheme_no_diff`）をゼロに保つ。
   - 常駐サーバや一般の GC 有効 AOT バイナリ向けに、**GC 有効（セーフポイント・スタックマップ・ライトバリア付き）の `build/proteus_stdlib_gc.o`**（エントリ：`src/driver/entries/stdlib_gc_entry.scm` 等）を [mk/build.mk](../../mk/build.mk) に追加する。
2. **`driver.scm` による自動選択リンク**:
   - [src/driver/driver.scm](../../src/driver/driver.scm) の `--target=elf` リンク処理は、ソースの `gc-mode` が `'none` のときは `build/proteus_stdlib.o` を、GC 有効（`'all` / `'generational` 等）のときは `build/proteus_stdlib_gc.o` を自動選択してリンクする。

#### 4.7.2 分割コンパイル・シンボル境界規約
静的リンク時の二重定義・未定義参照を防ぐため、モジュール配置を以下の 2 層に厳格分離する：

| 層 | 配置モジュール例 | AOT コンパイル時の結合方法 | インタプリタ群での結合方法 |
| :--- | :--- | :--- | :--- |
| **コアランタイム層** | `posix.scm`, `port.scm`, `list.scm`, `string.scm`, `bytevector.scm`, `exception.scm`, `gc.scm` 等（`PROTEUS_STD_LIBS`） | `proteus_stdlib*.o` に事前コンパイル・リンク（`.sld` は空または再エクスポートのみで重複定義させない） | インタプリタ本体バイナリへ静的結合済み |
| **拡張 SRFI ライブラリ層** | `socket.scm` (SRFI 106), `bytestring.scm` (SRFI 207), `time_srfi19.scm` (SRFI 19), `random.scm` (SRFI 27), `json.scm` (SRFI 180), `regex.scm` (SRFI 115), `hashtable.scm` (SRFI 125) 等 | Pass 010 ([010_library.scm](../../src/frontends/scheme/010_library.scm)) が `(import ...)` に応じて `.sld` の `(include ...)` をオンデマンド展開・AOT コンパイル | 組み込み統合＋`%lookup-library-exports` / 動的 `(import ...)` 解決 |

#### 4.7.3 AOT でのネイティブランタイム結合方針
- Stage 1（SRFI 106 / 170 / 27）および Stage 2 の `epoll` / `rt_sigaction` / `writev` / `sendfile` は、外部アセンブリ `.o` を要さない **Pure Scheme ＋ `%raw-syscall`** で統一する。これにより、`proteus --target=elf server.scm -o server` の単一コマンドだけで自己完結したネイティブ HTTP サーババイナリを生成できる。
- Stage 2 でアセンブリ補助（`io_uring.o` / `thread.o` / `context.o`）を必要とする Synapse 並行実行を AOT バイナリでも使う場合は、[src/driver/driver.scm](../../src/driver/driver.scm) の ELF リンク対象へオプション（例：`--with-synapse` または自動検出）で追加リンクする経路を設ける。

#### 4.7.4 マルチターゲット対応境界（x86-64 / AArch64 / Portable C）
- **Stage 1 公式サポート**: Linux x86-64 および Linux AArch64 のネイティブ AOT（Zero-libc `%raw-syscall`）を公式サポート対象とする。
- **Stage 2 以降（Portable C バックエンド拡張）**: [src/backends/c/160_backend_c.scm](../../src/backends/c/160_backend_c.scm) 経由で macOS / BSD / Windows をターゲットとする場合は、Pure Scheme 側の `%raw-syscall` 呼び出しを直接出力する代わりに、C99 ランタイム側で POSIX `<sys/socket.h>` / `kqueue` / Winsock2 へディスパッチする薄い OSAL ラッパー層を導入する。

---

## 5. 第二段階以降詳細設計 — R7RS / SRFI 規格外コンポーネント

### 5.1 OS 多重化 I/O ＆ シグナル処理

1. **`epoll` イベントループ基盤（`(proteus net epoll)`）**:
   - Linux `epoll_create1` (x86-64: `291` / AArch64: `20`, `EPOLL_CLOEXEC`), `epoll_ctl` (`233` / `21`), `epoll_pwait` (`281` / `22`) と `fcntl(O_NONBLOCK)` を組み合わせ、多数同時接続を 1 スレッドで非同期処理する。
   - `epoll_pwait` の `timeout` 引数により、アイドル Keep-Alive 接続や Slowloris タイムアウト監視を `O(1)` イベントループに統合する。
2. **Synapse `io_uring` の実カーネル統合**:
   - [src/runtime/concurrency/io_uring.scm](../../src/runtime/concurrency/io_uring.scm) のシミュレータ実装を拡張し、`sys_mmap` による SQ/CQ リング共有マッピング、`IORING_OP_ACCEPT` / `IORING_OP_RECV` / `IORING_OP_SEND` / `IORING_OP_POLL_ADD` / `IORING_OP_TIMEOUT` を実装した上で、[mk/build.mk](../../mk/build.mk) にて `bin/proteus`・`bin/proteus-vm` とリンク結合する。
3. **シグナル制御（`rt_sigaction`: x86-64 `13` / AArch64 `134`）**:
   - サーバ起動時に `SIGPIPE` を `SIG_IGN` に設定し、あらゆる書き込み経路でのプロセス強制終了を根絶する。
   - `SIGINT` / `SIGTERM` を捕捉してアトミックなシャットダウンフラグを立て、新規 `accept` 停止と処理中リクエストの完了待ち（グレースフルシャットダウン）を行う。
4. **ゼロコピー送信 ＆ FD リーク対策**:
   - ヘッダ＋ボディを一括送信する `writev`（x86-64 `20` / AArch64 `66`）、静的ファイルをカーネル空間内で直接転送する `sendfile`（x86-64 `40` / AArch64 `71`）を導入する。
   - [lib/core/gc.scm](../../lib/core/gc.scm) のエピフェメロン走査（[lib/core/ephemeron.scm](../../lib/core/ephemeron.scm)）を拡張してファイナライザ機構を設け、未クローズのソケット FD を GC 回収時に安全に `sys-close` する。

### 5.2 M:1 グリーンスレッド設計 ＆ 並列アーキテクチャの進化（Prefork + Fiber → M:N）

#### 5.2.1 なぜ M:1 グリーンスレッドを導入するのか
1. **HTTP サーバ記述の単純化（手動ステートマシンの回避）**:
   - `epoll` を直接叩く設計では、Keep-Alive・`chunked` 受信・short-write・上流 API 待ちのたびに接続ごとの手動ステートマシンが必要になる。グリーンスレッド上で非ブロッキング I/O の `-EAGAIN` を自動的に `epoll` 待機＋`yield` へ変換すれば、**「1 接続＝1 グリーンスレッド」の素直な同期スタイル**のまま C10K 接続を捌ける。
2. **現行シングルスレッド STW GC との完全両立**:
   - 1 プロセス内では常に 1 OS スレッドしか Scheme コードを実行しないため、[lib/core/gc.scm](../../lib/core/gc.scm) のマルチスレッド STW 同期を待たずに GC 競合ゼロで安全な並行実行が可能になる。さらに `sys-fork` + `SO_REUSEPORT` でワーカープロセスをコア数分起動すれば、全 CPU コアを使い切れる。
3. **SRFI 18 互換 API による M:N へのシームレスな橋渡し**:
   - `make-thread`, `thread-start!`, `thread-yield!`, `thread-sleep!`, `thread-join!`, `make-mutex`, `mutex-lock!`, `mutex-unlock!` の SRFI 18 互換 API（および Synapse チャネル互換インターフェース）を提供することで、Stage 3 で M:N マルチ OS スレッドへ移行してもウェブサーバ側のコードは無改変で動作する。

#### 5.2.2 実行系別コンテキスト切替アーキテクチャ（`call/cc` 依存の回避）
[spec_continuations_and_unwind.md](../spec_continuations_and_unwind.md) の `call/cc` はスタックセグメントコピー方式であるため高頻度切替の負荷が高く、またインタプリタ群では [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm) / [jit.scm](../../src/driver/jit.scm) で tree-walk `eval` へフォールバックする。そのため、実行系ごとに専用の軽量コンテキスト切替方式を採用する：

| 実行経路 | 切替メカニズム | GC ルート連携と安全性 |
| :--- | :--- | :--- |
| **AOT ネイティブ実行** | Synapse マイクロスタック切替（[context.scm](../../src/runtime/concurrency/context.scm) / `context.s`：15 命令 callee-saved 切替、4KB〜16KB マイクロスタック + ガード境界） | [lib/core/gc.scm](../../lib/core/gc.scm) のルートスキャンに**「休止中全グリーンスレッドのマイクロスタック範囲（saved SP 〜 stack top）」の走査フック**を追加し、休止中スタック上のヒープ参照を確実に移動・更新する |
| **インタプリタ群**<br>(`proteus-vm` / `tiered`) | **VM ネイティブファイバ**: [bytecode_vm.scm](../../src/vm/bytecode_vm.scm) の VM 実行状態（値スタック配列、フレーム配列、PC、レキシカル環境、継続チェーン）をそのままヒープ上のファイバオブジェクトへ退避・再開 | OS スタックのコピーやアセンブリ切替が不要。ファイバオブジェクトは通常の Scheme ヒープ構造体のため、既存 GC が自動的に全ルートを追跡する |

#### 5.2.3 タスクローカル動的状態・`epoll` 自動パーク・プリエンプション
1. **タスクローカル動的状態の切替**:
   - `current-input-port` / `current-output-port` / `current-error-port`（[lib/core/port.scm](../../lib/core/port.scm)）、`make-parameter`（[lib/core/parameter.scm](../../lib/core/parameter.scm)）、`dynamic-wind` の `*proteus-wind-cell*`（[lib/core/continuation.scm](../../lib/core/continuation.scm)）、例外ハンドラチェーンを「カレントグリーンスレッドコンテキスト」に紐づけ、スレッド切替時に O(1) でポインタを差し替える（M:1 のため OS TLS 操作は不要）。
2. **`epoll` 自動パーク連携**:
   - ソケット I/O プリミティブは非ブロッキング FD（`O_NONBLOCK`）に対して実行し、`-EAGAIN` 返却時にカレントグリーンスレッドを FD の待機マップ＋`epoll` インスタンスへ登録して `yield` する。`epoll_pwait` が準備完了またはタイムアウトを返した時点で、該当グリーンスレッドを `ready` キューへ戻して再開する。
3. **協調＋バジェットプリエンプション（飢餓防止）**:
   - 1 リクエストの重い CPU 計算で他接続が飢餓状態にならないよう、VM ファイバでは一定 fuel 消費ごとに自動 `yield` し、AOT では [DSN-37](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md) のリダクション方式セーフポイントでタイムスライス超過時に自動 `yield` する。

#### 5.2.4 並列アーキテクチャ進化図

```mermaid
flowchart LR
    subgraph Phase2a["Phase 2a (Stage 2): M:1 グリーンスレッド + Prefork (現行 STW GC 互換)"]
        K["Linux Kernel\n(SO_REUSEPORT ロードバランス)"]
        W0["Worker Process 0\n(epoll + M:1 Fiber群 + 独立 GC)"]
        W1["Worker Process 1\n(epoll + M:1 Fiber群 + 独立 GC)"]
        WN["Worker Process N\n(epoll + M:1 Fiber群 + 独立 GC)"]
        K --> W0
        K --> W1
        K --> WN
    end

    subgraph Phase2b["Phase 2b (Stage 3): Synapse M:N スレッド並列"]
        SK["Synapse Work-Stealing + 実 io_uring"]
        T0["OS Thread 0\n(OS TLS + STW 協調 GC)"]
        T1["OS Thread 1\n(OS TLS + STW 協調 GC)"]
        SK --> T0
        SK --> T1
    end

    Phase2a -->|"GC/TLS マルチスレッド対応後\n(アプリコード無改変)"| Phase2b
```

- **Phase 2a（Stage 2・現行 GC 互換の最適解）**: `sys-fork` + `SO_REUSEPORT` でコア数分のワーカープロセスを起動し、各プロセス内で `epoll` ＋ M:1 グリーンスレッドが数千接続を並列処理する。
- **Phase 2b（Stage 3・M:N マルチスレッド並列）**: [lib/core/gc.scm](../../lib/core/gc.scm) にマルチスレッド STW セーフポイント同期（全 OS ワーカー停止＋各スレッドスタック・マイクロスタック走査）またはスレッドローカル・アリーナ分離（[DSN-37](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)）を導入し、動的状態を OS TLS へ昇格させる。

### 5.3 インタプリタ群の実行性能・常駐耐性強化

1. **Tree-walk `eval` フォールバックの解消**:
   - [src/driver/jit.scm](../../src/driver/jit.scm)、[src/vm/bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)、[src/driver/compile_and_go.scm](../../src/driver/compile_and_go.scm) におけるフォールバック条件から、`define-record-type`、`guard`/`with-exception-handler`/`raise`、`case-lambda`、`string-ref`/`string-length`/`utf8->string`/`string->utf8` を段階的に除外し、Bytecode VM・Tier-1 JIT・CNG の高速ネイティブパスで直接コンパイル・実行できるようにする。
2. **文字列操作の高速化**:
   - ASCII のみの文字列フラグ（またはバイト長キャッシュ）を導入し、ASCII 文字列に対する `string-length` / `string-ref` を `O(1)` 化する。
3. **リクエスト単位の Fuel バジェット隔離**:
   - 常駐イベントループは `--fuel=unlimited`（または無制限ループモード）で稼働させつつ、個別リクエストハンドラ呼び出し時のみ `(with-fuel-limit n thunk)` で命令数／タイムスライス上限を適用し、1 リクエストの無限ループでサーバ全体が停止することを防ぐ。

### 5.4 汎用 TCP サーバ層（L4 トランスポート基盤: `lib/proteus/tcp/`）

HTTP 以外のプロトコル（Echo、独自バイナリプロトコル、RPC、Redis 互換プロトコル等）でも共通利用できる、**プロトコル非依存の L4 サーバエンジン**を `(proteus tcp server)`（`lib/proteus/tcp/`）として分離構築する。

1. **接続抽象とハンドラインターフェース**:
   - サーバ生成 API: `make-tcp-server`（`host`, `port`, `handler`, `max-connections`, `read-timeout-ms`, `write-timeout-ms`, `idle-timeout-ms`, `backlog`, `reuseport?`, `nodelay?`, `workers`）および起動/停止 API `tcp-server-start!`, `tcp-server-stop!`。
   - 接続オブジェクト `<tcp-connection>`（FD、ピアアドレス、入力/出力バイナリポート、非ブロッキング `recv-some!` / `send-all!` / `writev` / `sendfile`、クローズ状態管理）を任意のハンドラ `(lambda (conn) ...)` へ引き渡す。
2. **L4 責務の厳格集約（HTTP 非依存）**:
   - **Accept ＆ 同時接続制限（CWE-400）**: `accept4(..., SOCK_NONBLOCK | SOCK_CLOEXEC)` ループで接続を受理し、`max-connections` 超過時は即座に `socket-close` して FD 枯渇（`EMFILE`）を防ぐ。
   - **ファイバディスパッチ ＆ 例外隔離**: 受理した接続ごとに M:1 グリーンスレッド（§5.2）を 1 本起動し、ハンドラ内の未捕捉例外を `guard` で捕捉してログ記録した上で確実に `tcp-connection-close!` を実行する。
   - **タイムアウト・ドレイン制御**: `read`/`write`/`idle` タイムアウト監視と、`SIGINT`/`SIGTERM` 受信時の新規 `accept` 停止＋進行中接続のグレースフルドレインを L4 側で一括制御する。

### 5.5 HTTP/1.1 サーバ層（L7 アプリケーション基盤: `lib/proteus/http/`）

L4 TCP サーバ（§5.4）の `handler` に接続される **L7 プロトコル層**として `(proteus http server)` / `(proteus http parser)` / `(proteus http router)`（`lib/proteus/http/`）を独立構成する。

1. **HTTP/1.1 プロトコルハンドラ（`(lambda (conn) ...)` の実装）**:
   - 1 本の `<tcp-connection>`（または §5.6 の L4.5 TLS ラッパ接続）上で Keep-Alive ループを回し、SRFI 207 `bytestring` ベースのインクリメンタルパーサでリクエストを受理する。
   - リクエストライン（`METHOD SP target SP HTTP/1.x CRLF`）、小文字正規化ヘッダ辞書（ハッシュテーブル）、`Content-Length` 固定長ボディ、`Transfer-Encoding: chunked` デコード、および HTTP/1.1 レスポンスシリアライズ（`Date` ヘッダ自動付与・`Connection: keep-alive/close` 制御）を処理する。
2. **Web アプリケーション支援**:
   - パーセントデコード・クエリ文字列解析、`application/x-www-form-urlencoded` / `multipart/form-data` 解析。
   - パスルーティング（静的・パラメータ `:id`・HTTP メソッド別）、ミドルウェアチェイン、MIME タイプ辞書、静的ファイル配信（`sendfile` / `Range` / `If-Modified-Since` / `ETag`）、構造化アクセスログ（JSON / Common Log Format）。
3. **L7 固有セキュリティ防御**:
   - リクエストライン／ヘッダ総サイズ／ヘッダ行数／ボディサイズ上限（CWE-400）、`Content-Length` + `Transfer-Encoding` 併存拒否（CWE-444）、レスポンスヘッダ CRLF 拒否（CWE-113）、ドキュメントルート正規化＋`O_NOFOLLOW`（CWE-22）を L7 境界で強制する。

### 5.6 TLS (HTTPS) / 圧縮 / FFI アーキテクチャ方針（L4.5 ストリーム抽象）

Proteus の Zero-libc 静的単一バイナリ特性を踏まえ、TLS は **L4 TCP 接続と L7 HTTP 層の間に挟む L4.5 ストリームラッパ（`tls-wrap-connection`）** として差し替え可能に設計し、以下の 2 方針を提供する。

1. **Option A（推奨初期運用：リバースプロキシ分離）**:
   - 前段に Nginx / Caddy / Envoy 等を配置して TLS 1.3（ALPN / HTTP/2 / HTTP/3）・Brotli/gzip 圧縮を終端させ、Proteus はループバック／Unix ドメインソケット上で動作する平文 HTTP/1.1（L4 TCP ＋ L7 HTTP）アプリケーションサーバに徹する。
2. **Option B（単体 HTTPS / 圧縮 / WebSocket 対応：C-ABI FFI + 暗号プリミティブ）**:
   - OpenSSL / BoringSSL / BearSSL / zlib 等と連携するための最小限の **C-ABI FFI（またはビルド時静的リンクブリッジ）** を導入し、L4 `<tcp-connection>` を暗号化ストリームへラップする。
   - WebSocket（RFC 6455）および署名検証向けに、Pure Scheme（または C99 ランタイム）による SHA-1 / SHA-256 / HMAC-SHA256 ライブラリを整備する（Base64 は Stage 1 の SRFI 207 で獲得済み）。

---

## 6. セキュリティ脅威モデル ＆ CWE 防御契約

HTTP サーバは外部の信頼できないネットワーク入力を直接処理するため、以下の CWE 対策を Stage 1 / Stage 2 の設計不変条件として組み込む。

| CWE ID | 脅威・脆弱性分類 | 防御契約（設計上の必須対策） | 実装段階 |
| :--- | :--- | :--- | :---: |
| **CWE-400** | Uncontrolled Resource Consumption (Slowloris / メモリ枯渇 / FD 枯渇) | ヘッダ総サイズ上限（例: 8KB〜16KB）、ヘッダ行数上限、ボディサイズ上限、最大同時接続数制限、ヘッダ受信/アイドルタイムアウト、リクエスト単位の fuel 上限、`O(n)` バイト列パース | Stage 1/2 |
| **CWE-444** | HTTP Request Smuggling | `Content-Length` と `Transfer-Encoding` の同時指定を `400 Bad Request` で即拒否、重複 `Content-Length` 値の不一致拒否、厳格な `CRLF` 行終端検証 | Stage 2 |
| **CWE-113** | HTTP Response Splitting (CRLF Injection) | レスポンスヘッダ名・値に `\r`, `\n`, `\0` が含まれる場合は例外またはサニタイズで送出拒否 | Stage 2 |
| **CWE-22** | Path Traversal（静的ファイル配信） | URL パス正規化、`..` / NUL バイト拒否、ドキュメントルート実パス配下チェック、シンボリックリンク追従制限（`O_NOFOLLOW`） | Stage 1/2 |
| **CWE-330** | Insufficiently Random Values | SRFI 27 のデフォルト／トークン用ソースに Linux `getrandom` システムコールを接続し、予測可能な PRNG のセッション利用を禁止 | Stage 1 |
| **CWE-754 / CWE-391** | Improper Check for Unusual Conditions (`SIGPIPE` / short-write / `EINTR`) | `sendto(..., MSG_NOSIGNAL)` + `SIGPIPE` 無視、`port.scm` の全量送信ループ、全 syscall での `EINTR` リトライと `errno` 厳密判定 | Stage 1/2 |
| **CWE-416 / CWE-119** | GC 移動・境界外アクセス | syscall 呼び出し間のバッファ移動防止、全 `bytevector` スライス／オフセットの厳格境界チェック | Stage 1 |

---

## 7. 実装ロードマップ（Implementation Roadmap）

本設計書（`DSN-38`）の全要件を、安全かつ確実に段階導入するための **3 段階・11 ステップ** の実装ロードマップおよび **Example サーバ実装群** を以下に定義する。各ステップは `.agents/AGENTS.md` §3 に従い、Issue 起票（`create-issue` / `polish-issue`）→ 実装 → 品質ゲート検証（§7.7）を経てクローズする。

### 7.1 全体ロードマップ依存関係グラフ

```mermaid
flowchart LR
    subgraph Stage1["Stage 1: R7RS / SRFI 標準基盤 & AOT Dual Execution"]
        S1_1["Step 1-1\nport安全化 / import実動作\nAOT proteus_stdlib_gc.o"]
        S1_2["Step 1-2\nSRFI 106 Socket\n+ TCP Echo Example"]
        S1_3["Step 1-3\nSRFI 170 POSIX\n(Issue #1108 統合)"]
        S1_4["Step 1-4\nSRFI 207 Bytestrings\nscheme/bytevector"]
        S1_5["Step 1-5\nSRFI 19 UTC / SRFI 27\n+ 最小 HTTP Example"]
        M1["M1: 最小 TCP & HTTP/1.1\nDual Execution E2E 検収"]
        S1_1 --> S1_2
        S1_1 --> S1_3
        S1_1 --> S1_4
        S1_2 --> S1_5
        S1_3 --> S1_5
        S1_4 --> S1_5
        S1_5 --> M1
    end

    subgraph Stage2["Stage 2: 多重化・M:1 Fiber・L4 TCP 層・L7 HTTP/1.1 層"]
        S2_1["Step 2-1\nepoll / rt_sigaction\nwritev / sendfile / FD回収"]
        S2_2["Step 2-2\nM:1 グリーンスレッド & Prefork\nL4 TCP サーバ (lib/proteus/tcp/)\n+ 並列 TCP Example"]
        S2_3["Step 2-3\nVM/JIT/CNG フォールバック解消\nリクエスト単位 fuel 隔離"]
        S2_4["Step 2-4\nL7 HTTP/1.1 サーバ (lib/proteus/http/)\nCWE防御 + 並列 Web Example"]
        M2["M2: 高並列 TCP & HTTP/1.1\n1000+ 並列 & 攻撃耐性検収"]
        M1 --> S2_1
        S2_1 --> S2_2
        S2_2 --> S2_3
        S2_2 --> S2_4
        S2_3 --> S2_4
        S2_4 --> M2
    end

    subgraph Stage3["Stage 3: M:N 並列・実 io_uring・本番 HTTPS / 多環境"]
        S3_1["Step 3-1\n実 io_uring (SQ/CQ mmap)\nM:N STW GC & OS TLS\nAOT リンカ拡張"]
        S3_2["Step 3-2\nTLS/圧縮 (Proxy/C-FFI)\nSHA/HMAC & Portable C OSAL\n+ HTTPS/WS Example"]
        M3["M3: 本番グレード・マルチコア\nHTTPS & 多環境展開検収"]
        M2 --> S3_1
        M2 --> S3_2
        S3_1 --> M3
        S3_2 --> M3
    end
```

### 7.2 第一段階（Stage 1: R7RS / SRFI 標準基盤 ＆ AOT Dual Execution）詳細計画

| ステップ | 前提依存 | Issue 連携・起票 | 主な作業内容 ＆ 成果物 | 完了条件 (Exit Criteria / DoD) |
| :--- | :---: | :--- | :--- | :--- |
| **Step 1-1**<br>ポート・import・AOT GC stdlib | なし | [Issue #1115](../issues/closed/1000-1499/1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md) | 1. [port.scm](../../lib/core/port.scm): `%sys-write-all`（short-write / `EINTR` リトライ）、`EOF` vs `-EAGAIN`/`errno` 分離、`port-read-some-bytevector!` 追加<br>2. [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm) / [eval.scm](../../lib/core/eval.scm): 動的 `(import ...)` 実動作化、`hashtable`/`json`/`regex`/`text`/`flexvector` の結合・露出<br>3. [build.mk](../../mk/build.mk) / [driver.scm](../../src/driver/driver.scm): **`build/proteus_stdlib_gc.o`** 追加と `gc-mode` 連動自動リンク選択、シンボル境界規約確立 | 4 インタプリタモードと AOT (`--target=elf`) 双方で `(import (scheme hash-table) (scheme json) (scheme regex))` が動作し、923 R7RS＋ポート/GC 回帰テスト PASS |
| **Step 1-2**<br>SRFI 106 ソケット ＆ TCP Echo Example | Step 1-1 | [Issue #1116](../issues/closed/1000-1499/1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md) | 1. [posix.scm](../../lib/core/posix.scm): `socket`/`bind`/`listen`/`accept4`/`connect`/`sendto`/`recvfrom`/`setsockopt`/`getsockname`/`getpeername`/`shutdown` syscall 実装<br>2. 新設 `lib/core/socket.scm`, `lib/srfi/106.sld`: `MSG_NOSIGNAL` 常時付与、数値 IP / `/etc/hosts` 解決、`socket-input-port`/`socket-output-port`<br>3. 新設 `examples/tcp/minimal_echo_server.scm` | `tests/srfi/test_srfi_106.scm` および `minimal_echo_server.scm` の TCP エコー／`MSG_NOSIGNAL` 切断耐性テストが AOT ＆ 4 インタプリタモードで PASS |
| **Step 1-3**<br>SRFI 170 POSIX 基盤 | Step 1-1 | [Issue #1117](../issues/closed/1000-1499/1117-implement-srfi-170-posix-api-essential-subset.md) ＆ [Issue #1108](../issues/closed/1000-1499/1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) | 1. [posix.scm](../../lib/core/posix.scm): `newfstatat`/`fstat`, `getdents64`, `mkdir`/`mkdirat`, `getcwd`/`chdir`, `getpid`, `nanosleep`, `fcntl`, `sys-pipe` 実装<br>2. 新設 `lib/srfi/170.sld`: `file-info` 系、`directory-files`、`create-directory`、`current-directory`、`pid`、`posix-error` 系 | Linux x86-64 / AArch64 双方で `struct stat` オフセット検証・`getdents64`・`#1108` サブプロセス捕捉テスト PASS |
| **Step 1-4**<br>SRFI 207 ＆ `(scheme bytevector)` | Step 1-1 | [Issue #1118](../issues/closed/1000-1499/1118-implement-srfi-207-bytestrings-and-scheme-bytevector.md) | 1. 新設 `lib/core/bytestring.scm`, `lib/srfi/207.sld`: `O(n)` バイト列検索/分割/結合/Hex/Base64<br>2. 新設 `lib/scheme/bytevector.sld`: 16/32/64-bit エンディアン指定数値読み書き | HTTP ヘッダ・chunked 行分割マイクロテスト、Base64/Hex/エンディアン変換テストが AOT ＆ 4 インタプリタモードで PASS |
| **Step 1-5**<br>SRFI 19 / SRFI 27 ＆ 最小 HTTP Example | Step 1-2, 1-3, 1-4 | [Issue #1119](../issues/closed/1000-1499/1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md) | 1. 新設 `lib/core/time_srfi19.scm`, `lib/srfi/19.sld`: UTC 時刻・IMF-fixdate / ISO-8601 書式化・解析<br>2. 新設 `lib/core/random.scm`, `lib/srfi/27.sld`: `getrandom` (`318`/`278`) 直結乱数ソース<br>3. 新設 `examples/http/minimal_http_server.scm`, `examples/README.md` | マイルストーン **M1（§7.6）** の Dual Execution E2E テストが 100% PASS、かつ `test_r7rs_traceability` 100% PASS |

### 7.3 第二段階（Stage 2: 多重化・M:1 グリーンスレッド・最適化・TCP / HTTP サーバ）詳細計画

| ステップ | 前提依存 | Issue 連携・起票 | 主な作業内容 ＆ 成果物 | 完了条件 (Exit Criteria / DoD) |
| :--- | :---: | :--- | :--- | :--- |
| **Step 2-1**<br>`epoll`・シグナル・ゼロコピー | M1 | Stage 2 Issue 起票 | 1. `lib/proteus/net/epoll.scm`: `epoll_create1` / `epoll_ctl` / `epoll_pwait`、`O_NONBLOCK` 制御<br>2. [posix.scm](../../lib/core/posix.scm): `rt_sigaction`（`SIGPIPE` 無視、`SIGINT`/`SIGTERM` フラグ）、`writev`、`sendfile`<br>3. [gc.scm](../../lib/core/gc.scm): エピフェメロン連携 FD 自動クローズファイナライザ | 非同期エコー試験での 1,000+ 並列接続、`SIGINT` グレースフル終了、未クローズ FD 回収テスト PASS |
| **Step 2-2**<br>M:1 グリーンスレッド ＆ L4 TCP サーバ層 | Step 2-1 | [Issue #1120](../issues/closed/1000-1499/1120-implement-srfi-18-m1-green-threads-and-task-local-dynamic-state.md)（L4 TCP 層は [Issue #1133](../issues/closed/1000-1499/1133-extract-proteus-net-tcp-and-http-libraries-and-refactor-examples.md) 完了） | 1. AOT マイクロスタック（[context.scm](../../src/runtime/concurrency/context.scm)）の休止中スタックを [gc.scm](../../lib/core/gc.scm) ルートスキャンへ統合<br>2. [bytecode_vm.scm](../../src/vm/bytecode_vm.scm): **VM ネイティブファイバ**実装 ＆ 動的状態のタスクローカル化<br>3. `-EAGAIN` 時 `epoll` 自動パーク・SRFI 18 互換 API・`SO_REUSEPORT` + `sys-fork` プレフォーク<br>4. 実装済み **[tcp.sld](../../lib/proteus/net/tcp.sld)**（L4 TCP サーバ基盤） | `concurrent_http_server.scm` 等（1 接続＝1 ファイバの同期コード）で 1,000 並列接続＋GC ストレス実行に耐え、メモリ破壊・飢餓 0 件 |
| **Step 2-3**<br>インタプリタ高速化・燃料隔離 | Step 2-2 | [Issue #1121](../issues/closed/1000-1499/1121-eliminate-interpreter-eval-fallbacks-and-optimize-ascii-strings.md) | 1. [jit.scm](../../src/driver/jit.scm), [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm), [compile_and_go.scm](../../src/driver/compile_and_go.scm): `define-record-type`、`guard`/`raise`、`case-lambda`、`string-ref`/`utf8->string` のフォールバック解消<br>2. ASCII 文字列の `O(1)` 高速パス<br>3. `(with-fuel-limit n thunk)` によるリクエスト単位の計算量隔離 | フォールバック件数ゼロ化（対象構文群）確認、暴走無限ループハンドラがタイムアウト／fuel 超過で隔離され他接続が無停止であること |
| **Step 2-4**<br>L7 HTTP/1.1 サーバ層 ＆ Web Example | Step 2-2, 2-3 | Stage 2 Issue 起票 | 1. 新設 **`lib/proteus/http/`**: L4 TCP サーバ上で動く RFC 9110/9112 準拠パーサ（`Content-Length` / `chunked` / Keep-Alive）・シリアライザ<br>2. URL/クエリ/フォーム/`multipart`、ルータ、ミドルウェア、静的配信（`sendfile` / `ETag`）、構造化ログ、CWE-400/444/113/22 防御<br>3. 新設 **`examples/http/concurrent_web_server.scm`** | マイルストーン **M2（§7.6）** の E2E 負荷・攻撃テスト 100% PASS |

### 7.4 第三段階（Stage 3: M:N 並列・実 `io_uring`・本番 HTTPS / マルチプラットフォーム展開）詳細計画

| ステップ | 前提依存 | Issue 連携・起票 | 主な作業内容 ＆ 成果物 | 完了条件 (Exit Criteria / DoD) |
| :--- | :---: | :--- | :--- | :--- |
| **Step 3-1**<br>実 `io_uring` ＆ M:N STW GC | M2 | [#1377](../issues/closed/1000-1499/1377-mem-perf-synapse-mn-threads-mt-stw-gc-and-real-io-uring.md), [#1376](../issues/closed/1000-1499/1376-mem-http-server-lazy-conn-buffer-task-ctx-and-nursery-tuning.md) | 1. [io_uring.scm](../../src/runtime/concurrency/io_uring.scm): SQ/CQ リング `mmap` と `ACCEPT`/`RECV`/`SEND`/`POLL_ADD`/`TIMEOUT` の実カーネル投入<br>2. [gc.scm](../../lib/core/gc.scm): マルチスレッド STW セーフポイント同期＆全スレッド/ファイバスタック走査、動的状態の OS TLS 化<br>3. 接続バッファ初期 1 KiB 遅延拡張・`task-context` 遅延確保・Nursery 調整による M2 `w=4, c=1000` RSS 圧縮 | M:N マルチ OS スレッド上で TCP / HTTP ベンチマークが線形スケールし、STW GC 競合テスト・低 RSS 検証 PASS |
| **Step 3-2**<br>TLS / クライアント / Portable C OSAL / 高速化 | M2 | [#1331](../issues/closed/1000-1499/1331-portable-c-backend-multi-os-typed-osal-kqueue-winsock2.md), [#1374](../issues/closed/1000-1499/1374-perf-avx2-byte-scan-and-http-static-responder-cache.md), [#1380](../issues/1380-proteus-net-uri-and-http-client-with-tls-and-ssrf-guard.md) | 1. `(proteus net uri)` RFC 3986 パーサ ＆ `(proteus net http client)`（TLS/HTTPS・リダイレクト上限・SSRF 防御；[DSN-39](DSN-39-proteus_module_manager_and_supply_chain_architecture.md) `proteus mod` 基盤）<br>2. AVX2 バイト/CRLF 走査 ＆ `http-static-responder` 事前連結キャッシュ<br>3. Portable C 向け型付き `%osal-*` 抽象（macOS `kqueue` / BSD / Windows `Winsock2`・3-OS CI クロス検証）<br>4. 新設 **`examples/http/realtime_https_server.scm`** | マイルストーン **M3（§7.6）** の HTTPS 終端・HTTP クライアント・高速静的配信・Portable C 3-OS クロスビルド検証 PASS |

### 7.5 Example サーバ実装カタログ（`examples/tcp/` ＆ `examples/http/`）

開発者および利用者が Proteus のネットワーク機能を即座に試用・検証できるよう、L4 TCP サーバと L7 HTTP サーバを明確に分けた段階別リファレンス実装を `examples/` 配下に整備する：

```text
examples/
├── README.md                          # 4 インタプリタ & AOT ビルド共通起動ガイド
├── tcp/
│   ├── minimal_echo_server.scm        # [M1 / Stage 1] SRFI 106 のみの最小 TCP Echo サーバ
│   └── concurrent_tcp_server.scm      # [M2 / Stage 2] lib/proteus/tcp/ + M:1 ファイバ並列 TCP サーバ
└── http/
    ├── minimal_http_server.scm        # [M1 / Stage 1] 標準 SRFI のみの最小 HTTP/1.1 サーバ (JSON + 静的)
    ├── concurrent_web_server.scm      # [M2 / Stage 2] lib/proteus/http/ + ルータ + Keep-Alive + 静的配信
    └── realtime_https_server.scm      # [M3 / Stage 3] M:N io_uring + TLS (L4.5) + WebSocket サーバ
```

| Example 実装 | 層 | マイルストーン | 使用する主要ライブラリ | 実証対象・学習ポイント |
| :--- | :---: | :---: | :--- | :--- |
| `examples/tcp/minimal_echo_server.scm` | **L4 TCP** | **M1** | `(scheme base)`, `(srfi 106)` | 最小の TCP `accept` ループ、`socket-recv`/`socket-send`、相手切断耐性（`MSG_NOSIGNAL`） |
| `examples/tcp/concurrent_tcp_server.scm` | **L4 TCP** | **M2** | `(proteus tcp server)`, `(srfi 18)`, `(srfi 207)` | `make-tcp-server` によるカスタム行指向/バイナリプロトコルサーバ、1,000+ 並列ファイバ、`SIGINT` ドレイン |
| `examples/http/minimal_http_server.scm` | **L7 HTTP** | **M1** | `(srfi 106)`, `(srfi 170)`, `(srfi 180)`, `(srfi 207)`, `(srfi 19)`, `(srfi 27)` | 規格標準のみ（フレームワークなし）で構築する最小 HTTP/1.1 サーバ（JSON API・静的ファイル・`Date` ヘッダ） |
| `examples/http/concurrent_web_server.scm` | **L7 HTTP** | **M2** | `(proteus http server)`, `(proteus tcp server)`, `(scheme json)` | ルータ・ミドルウェア・Keep-Alive・`chunked`・`sendfile` 静的配信・`SO_REUSEPORT` プレフォーク・CWE 防御 |
| `examples/http/realtime_https_server.scm` | **L7 HTTP + L4.5 TLS** | **M3** | `(proteus http server)`, `(proteus tls)`, `(proteus http websocket)` | M:N `io_uring` 並列、単体 TLS 1.3 または前段プロキシ構成、WebSocket 双方向通信 |

#### 起動コマンド規約（Single-Source Dual Execution）
すべての Example サーバは**ソースコード無改変**で以下のいずれの実行系でも起動できるようにする（ポート等はコマンドライン引数 `--port 8080` 等で指定可能とする）：

```bash
# 1. インタプリタ実行（Bytecode VM / Tiered JIT / CNG）
./bin/proteus-vm --fuel=unlimited examples/http/minimal_http_server.scm -- --port 8080
./bin/proteus    --fuel=unlimited examples/http/minimal_http_server.scm -- --port 8080
./bin/proteus-cng                 examples/http/minimal_http_server.scm -- --port 8080

# 2. AOT ネイティブコンパイル実行（GC 有効 stdlib リンク）
./bin/proteus --target=elf examples/http/minimal_http_server.scm -o build/minimal_http_server
./build/minimal_http_server --port 8080
```

### 7.6 マイルストーン別 E2E 実証シナリオ（M1 / M2 / M3）

すべてのマイルストーンにおいて、**同一の Example サーバソースコードを無改変で (a) インタプリタ 4 モード（`proteus-vm`, `proteus` tiered / `--no-jit`, `proteus-cng`）と (b) AOT ネイティブバイナリ（`proteus --target=elf` + `build/proteus_stdlib_gc.o`）の双方で動作させる（Single-Source Dual Execution）**ことを検収基準とする。

1. **M1（Stage 1 完了検収：標準基盤＋TCP Echo / 最小 HTTP/1.1 Example）**:
   - **L4 TCP 検証**: `examples/tcp/minimal_echo_server.scm` を `127.0.0.1:0` で起動し、クライアントの連続エコー送受信および突然のクライアント切断（`SIGPIPE` 発生状況）でサーバが無停止であることを検証する。
   - **L7 HTTP 検証**: `examples/http/minimal_http_server.scm` を `127.0.0.1:0` で起動し、自動クライアントから Keep-Alive 連続リクエスト（数千回規模）で JSON API（SRFI 180）および静的ファイル（SRFI 170）を取得し、全実行系で **100% 同一の HTTP 応答** と **GC 正常稼働（RSS/ヒープが単調増加しないこと）** を確認する。
2. **M2（Stage 2 完了検収：M:1 グリーンスレッド＋プレフォーク＋L4 TCP / L7 HTTP）**:
   - **L4 TCP 検証**: `examples/tcp/concurrent_tcp_server.scm` で 1,000+ 並列接続の負荷テスト、`SIGINT` グレースフルドレイン、および単一スレッド計算負荷時の飢餓防止を確認する。
   - **L7 HTTP 検証**: `examples/http/concurrent_web_server.scm` で 1,000+ 並列 HTTP/1.1 Keep-Alive / `chunked` / `sendfile` 負荷テスト、リクエスト単位 fuel 隔離による暴走耐性、および CWE-400/444/113/22 の不正リクエスト拒否を検証する。
3. **M3（Stage 3 完了検収：M:N 並列＋実 `io_uring`＋HTTPS / 多環境）**:
   - `examples/http/realtime_https_server.scm` による実 `io_uring` ＆ M:N スレッド並列下での連続高負荷テスト、HTTPS 終端 / WebSocket 接続テスト、および Portable C バックエンド経由のクロス環境ビルドテストを検証する。

### 7.7 全ステップ共通の必須品質ゲート基準（`.agents/AGENTS.md` 準拠）
すべての実装ステップで以下を必ず通過させる：
1. `make verify_zero_gauche`（予期せぬ Gauche 依存ゼロ）
2. `make lint_sexpr` ＆ `make test_lint_sexpr`（Proteus セルフホスト S 式制約 100% 適合）
3. `make test_r7rs_traceability`（新設 `.sld` / `lib/core/*.scm` / [ref_r7rs_compliance.md](../ref_r7rs_compliance.md) のトレーサビリティ 100% 整合）
4. `make check_scheme_no_diff`（既存 Scheme AOT コード生成の不変性維持）
5. `./bootstrap.sh`（3-Stage セルフホスト不動点 `stage2 == stage3` 一致）
6. `make test_r7rs_jit_cng`（全 4 インタプリタモードの R7RS 100% 準拠維持）

---

## 8. 全 16 大専門エージェント多角的設計レビュー総括（PM 主査）

本設計書（`DSN-38`）の策定にあたり、`.agents/AGENTS.md` §1 に基づく全 16 大専門エージェントによる多角的レビューを実施し、設計ベースラインとして統合承認した。

| No. | 専門エージェント | 評価 | 設計反映事項・審査所見 |
| :---: | :--- | :---: | :--- |
| 1 | **Project Manager (PM)** | **APPROVED** | R7RS/SRFI 標準層（第1段階）と規格外・高並列層（第2段階）の明確な段階分割、および既存 [Issue #1108](../issues/closed/1000-1499/1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) との統合ロードマップを承認。 |
| 2 | **Systems Architect (SA)** | **APPROVED** | 言語標準・OSAL/POSIX・実行エンジン最適化・AOT/インタプリタ共通（Single-Source Dual Execution）の依存方向を一方向に整理し、循環依存を排除。 |
| 3 | **Network Specialist (NET)** | **APPROVED** | Keep-Alive 対応の非ブロック `socket-recv` 契約、`MSG_NOSIGNAL` 常時付与、L4 TCP 層と L7 HTTP 層の明確分離、Stage 2 の `epoll` + M:1 ファイバおよび Stage 3 の実 `io_uring` 統合方針を承認。 |
| 4 | **IT Specialist (PLC)** | **APPROVED** | `(import ...)` の VM 実動作化、既存 R7RS-large ライブラリのインタプリタ露出、AOT シンボル境界規約、VM ネイティブファイバ＆フォールバック解消計画を承認。 |
| 5 | **Software Development (SWD)** | **APPROVED** | `port.scm` の short-write ループ・`EINTR`/`EAGAIN`/`EOF` 分離、SRFI 207 バイト列パース、`build/proteus_stdlib_gc.o` 分離、および AOT マイクロスタックの GC ルート走査連携を承認。 |
| 6 | **Information Security Specialist (SEC)** | **APPROVED** | `SIGPIPE` 対策、CWE-400 (Slowloris/燃料隔離)、CWE-444 (Smuggling)、CWE-113 (CRLF)、CWE-22 (Path Traversal)、CWE-330 (`getrandom`) の防御契約を承認。 |
| 7 | **Software QA Specialist (QA)** | **APPROVED** | M1/M2/M3 段階のループバック・負荷・攻撃 E2E テスト（4 インタプリタモード＋AOT ネイティブバイナリの無改変実行）と `test_r7rs_traceability` ゲート基準を承認。 |
| 8 | **Embedded Systems Specialist (EMB)** | **APPROVED** | Zero-libc 維持の x86-64 / AArch64 直接 syscall 番号定義、`struct stat` アーキテクチャ差異の `cond-expand` 吸収、および Portable C 向け Stage 2 分離設計を承認。 |
| 9 | **Systems Auditor (AUD)** | **APPROVED** | [ref_r7rs_compliance.md](../ref_r7rs_compliance.md) および `.sld` トレーサビリティ規約の維持、AOT 不変性 (`check_scheme_no_diff`) と `stage2 == stage3` 検証を承認。 |
| 10 | **IT Strategist (STR)** | **APPROVED** | `string-ref` の `O(n^2)` 罠を回避する SRFI 207 採用、および現行 GC 互換で即戦力となる「M:1 グリーンスレッド＋`epoll`＋`SO_REUSEPORT` プレフォーク」段階ロードマップを承認。 |
| 11 | **IT Service Manager (SM)** | **APPROVED** | [mk/build.mk](../../mk/build.mk) の `proteus` / `proteus-vm` バイナリ結合影響の管理と、前段リバースプロキシ併用（Option A）の運用容易性を承認。 |
| 12 | **Database / Data Infra Specialist (DB)** | **APPROVED** | 静的キャッシュ・MIME/ルート辞書・セッションデータの境界と永続化拡張余地を確認。 |
| 13 | **IT Specialist (IR)** | **APPROVED** | 既存 [regex.scm](../../lib/core/regex.scm) (SRFI 115) および [json.scm](../../lib/core/json.scm) (SRFI 180) のインタプリタ統合方針を承認。 |
| 14 | **Application Specialist (APS)** | **APPROVED** | L4 TCP (`lib/proteus/tcp/`) と L7 HTTP (`lib/proteus/http/`) の分離、および `examples/tcp/`・`examples/http/` の段階別サンプル構成を確認。 |
| 15 | **UI/UX Designer (DES)** | **APPROVED** | エラー診断（`posix-error` メッセージ）、構造化ログ、および `examples/README.md` の統一起動コマンド導線を確認。 |
| 16 | **Education Specialist (EDU)** | **APPROVED** | Stage 1〜3（標準規格 / 処理系固有拡張 / 本番展開）と L4/L7 責務分離、段階別 Example 群の用語統一・可読性を承認。 |
