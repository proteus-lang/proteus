---
ID: 1331
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] Portable C バックエンドのマルチ OS 対応（`DSN-38` Stage 3: 型付き `%osal-*` LIR 境界・`kqueue` / `Winsock2` OSAL・CI 3-OS クロスコンパイル検証） (ID: 1331)

## 1. 概要 / Summary

従来の Portable C バックエンド（[160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm) L827–L836）は、非 Wasm ターゲットにおいて `%syscall` LIR 命令を Linux 固有の `syscall(...)` 呼出しとしてそのまま出力していたため、I/O・ネットワーク・タイマーを含む Scheme / Synapse プログラムを macOS / BSD / Windows 向けにクロスコンパイルできなかった（[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 3 の残課題）。

本 Issue では、LIR / ランタイム間に**薄い型付き `%osal-*` プリミティブ境界**（ファイル I/O・ソケット・イベントポーリング・クロック・メモリマップの 14 命令）を導入し、[lir_op_meta.scm](../../../../src/lir/lir_op_meta.scm) / [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) SSOT に 1:1 登録した上で、Linux ネイティブ AOT（x86-64 / AArch64）ではゼロコストの生システムコールへ直結させ、Portable C バックエンドでは [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) の `%c-rt-unit!` ツリーシェイク可能 C99 OSAL（Linux `epoll` / macOS・BSD `kqueue` / Windows `Winsock2`・`WSAPoll`）へ降下させた。あわせて CI に 3-OS クロスコンパイル検証（`-Wall -Wextra -Werror`）を常設した。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-38 Proteus HTTP サーバ ＆ ネットワークランタイムアーキテクチャ (Stage 3)](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [DSN-33-31 Zero-libc Pure Scheme ベアメタルランタイム](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [osal.scm](../../../../src/runtime/concurrency/osal.scm) / [io_kqueue.scm](../../../../src/runtime/concurrency/io_kqueue.scm) / [io_uring.scm](../../../../src/runtime/concurrency/io_uring.scm)
  - [lir_op_meta.scm](../../../../src/lir/lir_op_meta.scm) / [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) / [verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py)
- 関連 Issue:
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化 ＆ CMake/pkg-config 自動出力)](./1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants

1. **CWE-22（パストラバーサル / 空パス防御）**: `proteus_osal_io_open` で `NULL`/空パスを `-22` (`-EINVAL`) で拒否し、Wasm 側では既存の `proteus_wasm_path_safe` 検証を維持。
2. **CWE-400（リソース枯渇）**: ポーリングイベント上限は `*osal-max-events* = 4096`（[osal.scm](../../../../src/runtime/concurrency/osal.scm) L14）にクランプし、スタックバッチ 64 件で有界化。
3. **CWE-190 / CWE-758（整数オーバーフロー＆UB 回避）**: 負値 `count` / `len <= 0` 拒否、`uint64_t` オーバーフロー安全な単調増加クロック計算、`memcpy` による厳密エイリアシング安全な 16B イベント出力を強制し、生成 C99 は GCC / Clang `-std=c99 -O2 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all` をパス。
4. **LIR 命令 SSOT バイジェクション**: 新規 `%osal-*` 全 14 命令を [lir_op_meta.scm](../../../../src/lir/lir_op_meta.scm)（`:side-effect 'call`、非 `'pure`）と [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) に 1:1 登録（**172/172**）。また既存バグであった `%load`/`%load-byte-zx` の `:reads` モード（`'op2` → `'op2-op3`）を修正。
5. **DCE ＆ Wasm 予算**: OSAL ヘルパ 5 ユニットを `%c-emit-blob!` + 非ルート `%c-rt-unit!` で登録し、未使用時は `--dce-output` で **0 バイト**（Windows では `-lws2_32` 不要）にツリーシェイク。`build/proteus-codegen-preview.wasm` は `7,700,586 B`（`7.34 MiB < 7.50 MiB`、`163,734 B` 余白）。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm) / [lir_op_meta.scm](../../../../src/lir/lir_op_meta.scm) / [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) / [module_header.scm](../../../../src/core/module_header.scm) / [verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py)（14 種 `%osal-*` SSOT 登録、`lir-osal-op?`/`lir-osal-op-arity` 追加、`%load`/`%load-byte-zx` `'op2-op3` 修正）
- [x] [primitives.scm](../../../../src/core/primitives.scm) / [scope.scm](../../../../src/core/scope.scm) / [stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm) / [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) / [130_lir.scm](../../../../src/lir/130_lir.scm)（Scheme → LIR 低レベル化）
- [x] [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) / [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm) / [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) / [133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm) / [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm) / [133d2_c99_local_addr_fold.scm](../../../../src/lir/133d2_c99_local_addr_fold.scm) / [133d3_c99_diamond_join.scm](../../../../src/lir/133d3_c99_diamond_join.scm) / [133d7_polyglot_inline.scm](../../../../src/lir/133d7_polyglot_inline.scm) / [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（検証器・最適化バリア・LIR VM 整合）
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) / [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)（5 独立自己完結 OSAL ユニット ＆ `%osal-*` 降下、Wasm スタブ含む）
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) / [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)（Linux ゼロコスト `syscall` / `svc #0` 直結）
- [x] [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm) / [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) / [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)（Wasm / R7RS Scheme ディスパッチ整合）
- [x] [osal.scm](../../../../src/runtime/concurrency/osal.scm) / [io_kqueue.scm](../../../../src/runtime/concurrency/io_kqueue.scm)（型付き `%osal-*` 契約定数 ＆ kqueue 変換ヘルパ統一）
- [x] [ci.yml](../../../../.github/workflows/ci.yml) / [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)（`test_c_backend_multi_os_osal` 登録）
- [x] [test_c_backend_multi_os_osal.sh](../../../../tests/backend/test_c_backend_multi_os_osal.sh)（新規・5 グループ 11 項目）
- [x] [test_lir_op_meta_dce.scm](../../../../tests/lir/test_lir_op_meta_dce.scm)（SSOT 件数 158 → 172 更新）

---

## 5. 実装内容 / Implementation Summary

Target Branch: `feat/1331-portable-c-multi-os-typed-osal`

1. **Phase 1: 型付き `%osal-*` 14 命令 & SSOT 登録**
   - `%osal-io-open`, `%osal-io-read`, `%osal-io-write`, `%osal-io-close`, `%osal-clock-mono-ns`, `%osal-net-socket`, `%osal-net-bind-listen`, `%osal-net-accept`, `%osal-net-connect`, `%osal-poll-create`, `%osal-poll-ctl`, `%osal-poll-wait`, `%osal-mmap`, `%osal-munmap` を導入（負値 `-errno` 返却、正規化フラグ、16B/event `{int64_t fd; uint64_t events;}`）。
   - `scripts/verify_backend_opcode_conformance.py` の `NON_PURE_REQUIRED_OPS` に全 14 命令を追加し、全 5 バックエンドで 100% 実装（`DEFERRED_ALLOWLIST` 追加なし）。またコミット `7c005ba` 以来 stale だった `wasm` の `%inline-asm` allowlist エントリを解消。
   - Pass 135 (`lir-dce`) が `(%load-byte-zx %ret %arg2 %ret)` のオフセット定義を除去していた既存バグ（`lir_op_meta.scm` の `:reads` `'op2` → `'op2-op3`）を修正。
2. **Phase 2: ツリーシェイク可能 C99 OSAL（5 自己完結ユニット）**
   - `osal_io`, `osal_clock`, `osal_net`, `osal_poll`, `osal_mmap` を非ルート `%c-rt-unit!` + `%c-emit-blob!` で定義し、各ユニットが自身の OS ヘッダを内包（`proteus_platform_alloc_heap` が除去されても単体コンパイル可能）。
   - Linux（`epoll`）、macOS/BSD（`kqueue` / `EV_SET` / `kevent`）、Windows（`Winsock2` スレッドセーフ遅延 `WSAStartup` / `WSAPoll` / フック経由で `osal_net`/`osal_poll` 非使用時の `-lws2_32` 不要化）を完備。
3. **Phase 3: 3-OS クロスコンパイル検証 & CI 常設**
   - [test_c_backend_multi_os_osal.sh](../../../../tests/backend/test_c_backend_multi_os_osal.sh) を新設し、CI のバックエンドゲートへ組み込み。
   - なお検証中に、既存の `(%ptr-untag <string-literal>)` が LVN/CP0 側で別リテラルとエイリアスされる挙動を観測したため、本テストフィクスチャでは変数束縛（`path-s`/`msg-s`）で回避し、別 Issue フォローアップ対象として記録。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] ファイル I/O・クロック・TCP ソケット・非同期イベントループを含む Scheme プログラムが `--target=c --dce-output` から Linux 固有 `syscall(` **0 件**で出力
- [x] Linux（GCC & Clang UBSan 実実行 = `42`）、macOS（`__APPLE__`/`kqueue` 分岐 `-Wall -Wextra -Werror`）、Windows（MinGW-w64 `Winsock2`/`WSAPoll` PE32+ ビルド、`-lws2_32` なしツリーシェイクビルド、Wine64 実実行 = `42`）、およびネイティブ Linux x86-64 ゼロ libc 実実行（`42`）がすべて PASS（`test_c_backend_multi_os_osal`: **11/11 PASS**）
- [x] `--dce-output` 時に未使用 OSAL ユニットが 0 バイトへ完全に Tree-Shake（`osal_min` / `osal_clk_only` / `osal_io_only` 検証済）、`make test_backend_opcode_conformance`（**11/11 + 172/172 SSOT**）、`make test_lir_op_meta_dce`（**32/32**）、`make test_backend_dce_ratchet`（**24 matrix + 5 preview + 13/13 semantic + 5/5 self-test**）がすべて PASS
- [x] `make test_c`（**143/143**）、`UBSAN=1 make test_c`（**143/143**）、`make test_c_ubsan_diff`（**28/28 + 6/6**）、`make test_concurrency_osal`（**92/92**）、`build/proteus-codegen-preview.wasm` = **`7,700,586 B`**（`7.34 MiB < 7.50 MiB`）、`bash .githooks/pre-commit`（PASS、Markdown リンク 125 ファイル 0 エラー）、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **0 diff** vs `8f4153d`）、`make test_proteus_codegen_preview_wasm_e2e`（全 7 グループ PASS）、`make test_verify_regression`（**73/73**）、`./bootstrap.sh`（`stage2 == stage3` ビット完全一致、`bin/proteus-boot` **`15,009,576 B`** SHA-256 `779c9257b12f383613f427de3c505f4c89b8b0d3c2e7d10eb7940009997f07e1`）がすべて PASS
