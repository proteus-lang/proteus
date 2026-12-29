---
ID: 1331
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Portable C バックエンドのマルチ OS 対応（DSN-38 Stage 3: 型付き %osal-* LIR 境界・kqueue / Winsock2 OSAL・CI 3-OS クロスコンパイル検証） (ID: 1331)

## 1. 概要 / Summary
現行の Portable C バックエンド（[160b_c_isel.scm](../../src/backends/c/160b_c_isel.scm)）は、非 Wasm ターゲットにおいて `%syscall` LIR 命令を Linux 固有の `syscall(...)` 呼び出しとしてそのまま出力しているため、I/O・ネットワーク・タイマーを含む Scheme / Synapse プログラムを macOS / BSD / Windows 向けにクロスコンパイルできない（[DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 3 の残課題）。

ここで Linux の生システムコール番号テーブルを C 側で macOS/Windows 向けに逐一エミュレーションする方式は、`struct stat` / `sockaddr` / `kevent` レイアウトや `errno` 定数の OS 差異により保守が破綻しやすい。

本 Issue では、LIR / ランタイム間に**薄い型付き `%osal-*` プリミティブ境界**（ファイル I/O・ソケット・イベントポーリング・クロック・メモリマップ）を導入し、Linux ネイティブ AOT ではゼロコストの現行 `%raw-syscall` へ直結させつつ、Portable C バックエンドでは [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm) の C99 OSAL（Linux `epoll` / macOS・BSD `kqueue` / Windows `Winsock2`・`WSAPoll`）へ降下させる。あわせて CI に 3-OS クロスコンパイル検証（`-Werror`）を常設する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 Proteus HTTP サーバ ＆ ネットワークランタイムアーキテクチャ (Stage 3)](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [DSN-33-31 Zero-libc Pure Scheme ベアメタルランタイム](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [osal.scm](../../src/runtime/concurrency/osal.scm)
  - [io_kqueue.scm](../../src/runtime/concurrency/io_kqueue.scm)
  - [io_uring.scm](../../src/runtime/concurrency/io_uring.scm)
- 関連 Issue:
  - [Issue #1326 (クロス OS 共有ライブラリ実運用化 ＆ CMake/pkg-config 自動出力)](./1326-cross-os-shared-library-dylib-dll-and-cmake-pkgconfig-export.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm)
- [ ] [160b_c_isel.scm](../../src/backends/c/160b_c_isel.scm)
- [ ] [osal.scm](../../src/runtime/concurrency/osal.scm)
- [ ] [io_kqueue.scm](../../src/runtime/concurrency/io_kqueue.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [150a_aarch64_isel.scm](../../src/backends/aarch64/150a_aarch64_isel.scm)
- [ ] [ci.yml](../../.github/workflows/ci.yml)
- [ ] `tests/backend/test_c_backend_multi_os_osal.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1331-portable-c-multi-os-typed-osal`

> （`polish-issue` フェーズで詳細化予定）

1. OS 固有 ABI 構造体・errno 差異を吸収する型付き `%osal-*` LIR プリミティブ（`io` / `net` / `poll` / `clock` / `mmap`）を定義し、Linux ネイティブバックエンドでは既存の `%raw-syscall` へゼロオーバーヘッド展開する。
2. [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm) に DCE 単位で Tree-Shake 可能な C99 OSAL 層（POSIX / macOS・BSD `kqueue` / Windows `Winsock2` + `WSAStartup` 遅延初期化）を追加し、[160b_c_isel.scm](../../src/backends/c/160b_c_isel.scm) から呼び出す。
3. CI にて生成された Portable C 出力（HTTP / ソケット / ファイル I/O サンプル）を Linux / macOS / Windows ターゲット向けにクロスコンパイル構文・型検証（`clang --target` / MinGW-w64 / `zig cc` 等）し、回帰を自動検出する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] ファイル I/O・クロック・TCP ソケット・非同期イベントループを含む Scheme プログラムが `--target=c` から Linux 固有 `syscall(...)` 依存なしで出力されること
- [ ] Linux（実実行＋UBSan）、macOS（`kqueue` 分岐）、Windows（`Winsock2` 分岐）の 3 ターゲット向け C99 コンパイルが `-Wall -Wextra -Werror` で PASS すること
- [ ] 出力 DCE（`--dce-output`）時に未使用 OSAL ユニットが完全に Tree-Shake されること
- [ ] `make test_c`、`make test_c_ubsan_diff`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
