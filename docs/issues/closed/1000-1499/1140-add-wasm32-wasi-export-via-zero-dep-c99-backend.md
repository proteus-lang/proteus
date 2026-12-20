---
ID: 1140
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] Zero-dep C99 ライブラリ出力経由の Wasm32 / WASI 輸出パイプライン（--target=wasm-via-c）＆ ブラウザ・エッジ実行実証 (ID: 1140)

## 1. 概要 / Summary
Proteus バックエンドに WebAssembly (Wasm32) サポートを追加し、**Proteus で記述・検証した `(define-export ...)` モジュールをブラウザ上で直接動作させること**をゴールとする。

[Issue #1138](1138-implement-c-abi-shared-library-export-and-ffi-templates.md) で構築した `--target=c-lib`（Zero-dep C99 ライブラリ出力）を基盤に、`--target=wasm-via-c` パイプラインを実装する。[`src/backends/c/160_backend_c.scm`](../../../../src/backends/c/160_backend_c.scm) の出力を 32-bit アドレス空間（ILP32 / Wasm32）・外部 libc 完全非依存（`wasm32-unknown-unknown` / WASI、外部 `env` インポートゼロ）に適合させ、ブラウザ（`WebAssembly.instantiate` / インタラクティブ `index.html` デモ）および WASI / Node.js ランタイムでの E2E 実行テストを整備する。また、検証環境に `wasm-ld` が不在（`clang --target=wasm32-unknown-unknown -c` および `node v18.19.1` は導入済み）のため、単一 TU Wasm32 オブジェクトリンカ（[`src/backends/common/wasm_linker.scm`](../../../../src/backends/common/wasm_linker.scm)）を純粋 Scheme で内蔵し、`wasm-ld` 不在環境でも完結できるようにする（[Issue #1141](../../1141-implement-native-wasm32-backend-and-embedded-dsl-package.md) の基盤にも直結）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 §4.1 (Phase 1: Zero-dep C99 経由輸出 `--target=wasm-via-c`)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md#41-phase-1-zero-dep-c99-経由輸出targetwasm-via-c)
  - [DSN-33-13 (型付き機械語 LIR ＆ 多重ターゲットバックエンド)](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-31 (Zero-libc ベアメタルランタイム)](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [REQ-01 (REQ-FR-03)](../../../requirements/REQ-01-system_requirements.md)
  - 前提完了 Issue:
    - [Issue #1138 (C ABI ライブラリ輸出工場 ＆ Python/Go/Rust FFI テンプレート)](1138-implement-c-abi-shared-library-export-and-ffi-templates.md)
    - [Issue #1139 (Synapse 二層分離パス群統合 ＆ HTTP Data Plane)](1139-integrate-synapse-dual-plane-passes-and-http-data-plane.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)（freestanding Wasm32 / ILP32 C99 ライブラリモード）
- [x] [wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm)（新設: 純粋 Scheme 単一 TU Wasm32 オブジェクトリンカ・LEB128/セクションエンコーダ）
- [x] [sources.mk](../../../../mk/sources.mk)（`BACKEND_MULTI_TOOLS_PASSES` に `wasm_linker.scm` を追加）
- [x] [driver.scm](../../../../src/driver/driver.scm)（`--target=wasm-via-c`、`.wasm` 自動判定、`clang` + `wasm-ld` / 内蔵リンカ連携）
- [x] [examples/export/wasm/](../../../../examples/export/wasm/)（`index.html`, `test_wasm.mjs`, `test_wasi.mjs`, `README.md`）, [examples/export/README.md](../../../../examples/export/README.md), [examples/README.md](../../../../examples/README.md)
- [x] [test_wasm_via_c_e2e.sh](../../../../tests/backend/test_wasm_via_c_e2e.sh), [mk/test_compiler.mk](../../../../mk/test_compiler.mk), [Makefile](../../../../Makefile)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1140-add-wasm32-wasi-export-via-zero-dep-c99-backend`

### 4.1 Freestanding Wasm32 / ILP32 C99 出力 (`src/backends/c/160_backend_c.scm`)
1. `*c-backend-wasm-mode*` ボックス（`enable-c-wasm-mode!` / `disable-c-wasm-mode!` / `c-wasm-mode?`）を追加し、`reset-compiler-session-state!` でリセットする。
2. `#if defined(__wasm__)`（および `(c-wasm-mode?)` 有効時）で以下を出力する:
   - コンパイラ組み込みヘッダ `<stdint.h>`, `<stddef.h>`, `<stdarg.h>` のみをインクルードし、全 libc / POSIX ヘッダ（`<stdio.h>`, `<stdlib.h>`, `<string.h>`, `<setjmp.h>`, `<signal.h>`, `<math.h>`, `<time.h>`, `<sys/mman.h>`, `<unistd.h>`, `<pthread.h>`, `<sched.h>`）を除外する。
   - 自己完結の `memcpy` / `memset` / `memcmp` / `strlen` / `strcmp` を内蔵し、`proteus_unhandled_exception` / `proteus_oom_exit` を `__builtin_trap()` に落とす。
   - 全ポインタ ⇔ Tagged 値変換を `(uint64_t)(uintptr_t)` / `(void *)(uintptr_t)` 経由に統一し、ILP32（32-bit ポインタ）環境で `-Wall -Wextra -Werror` 警告ゼロを保証する。
   - `PROTEUS_TLS` を `static`（`__thread` 非使用）、`PROTEUS_API` を `__attribute__((visibility("default")))` とする。
   - 線形メモリ上の静的バンプアロケータ（`static uint8_t proteus_wasm_heap[256 * 1024]`）と公開関数 `<mod>_wasm_alloc(size_t)` / `<mod>_wasm_reset(void)` を提供し、libc `malloc` なしで `<mod>_ctx_create` / `<mod>_ctx_init_static` をブラウザ上で動作させる。

### 4.2 内蔵 Wasm32 単一 TU リンカ (`src/backends/common/wasm_linker.scm`)
環境調査により `clang --target=wasm32-unknown-unknown -ffreestanding -O2 -c` および `node v18.19.1`（`WebAssembly` / `node:wasi`）が利用可能である一方、`wasm-ld` が未導入であることを確認済み。
1. 純粋 Scheme で `wasm-link-object-file!` を実装し、`clang -c` が出力する relocatable Wasm `.o` の各セクション（Type, Import, Function, Table, Memory, Global, Export, Element, Code, Data, および custom `linking` / `reloc.CODE` / `reloc.DATA`）を解析する。
2. 線形メモリ配置（`[0..65536)` スタック領域、`65536+` データセグメント）、32-bit LEB128 / I32 リロケーション適用、内部 `memory`（`"memory"` として export）、内部 `__stack_pointer` グローバル（初期値 `65536`）、内部 `funcref` テーブルを合成し、`(define-export ...)` / `<mod>_ctx_*` / `<mod>_wasm_*` の全シンボルを **外部 `env` インポートゼロ** でエクスポートするスタンドアロン `.wasm` を生成する。
3. `PATH` 上に `wasm-ld` が存在する場合は `wasm-ld` を優先利用し、不在時は内蔵 `wasm-link-object-file!` へ自動フォールバックする。
4. `mk/sources.mk` の `BACKEND_MULTI_TOOLS` に `src/backends/common/wasm_linker.scm` を追加する（通常ビルドへの影響ゼロ、`make check_scheme_no_diff` 0 差分維持）。

### 4.3 `--target=wasm-via-c` CLI 統合 (`src/driver/driver.scm`)
1. `--target=wasm-via-c` および `.wasm` 拡張子自動判定（`resolve-default-target`）を追加し、`proteus build --target=wasm-via-c`, `proteus export --target=wasm-via-c`, `build/proteus-modular --target=wasm-via-c` の全経路で同一動作させる。
2. `process-exec`（シェル非経由・CWE-78 防御）により `clang --target=wasm32-unknown-unknown -ffreestanding -fno-builtin -O2 -Wall -Wextra -Werror -c` を起動し、リンクして `<out>.wasm` および `<stem>.h` を出力する。

### 4.4 ブラウザ実行デモ ＆ Node / WASI 実証 (`examples/export/wasm/`)
1. `examples/export/wasm/index.html`: 依存ゼロの単一 HTML デモ。`WebAssembly.instantiateStreaming` で `libdiscount.wasm` をロードし、`discount_eval_discount`, `discount_checksum_bytes`, `discount_echo_bytes`, および境界エラーコードをブラウザ UI 上で対話実行可能にする。
2. `examples/export/wasm/test_wasm.mjs`: ブラウザ標準 `WebAssembly.instantiate` API の E2E テスト（スカラー、`bytes-slice`、`bytes-out`、NULL / 境界超過 / バッファ不足 / Fuel 超過エラーコード、**`WebAssembly.Module.imports(mod).length === 0`** 検証）。
3. `examples/export/wasm/test_wasi.mjs`: Node.js `node:wasi`（WASI preview1）でのインスタンス化・実行検証。
4. `examples/export/wasm/README.md`: ブラウザ（`python3 -m http.server`）および CLI 実行手順。

### 4.5 セキュリティ脅威分析 ＆ 緩和策 (Threat Model)
| 脅威 / CWE | 発生箇所 | 緩和策 |
| :--- | :--- | :--- |
| **CWE-125 / CWE-787**（境界外読取・書込） | Wasm 線形メモリ上の `bytes-slice` / `bytes-out` | ラッパ入口での NULL・`len > PROTEUS_MAX_SLICE_LEN`・`out_cap` 境界チェック（`-1`/`-2`/`-5`）＋ Wasm 線形メモリ境界トラップ。 |
| **CWE-400**（CPU/メモリ枯渇） | ブラウザ / エッジでの DSL 実行 | `fuel_limit`（`-3`）と固定バンプアリーナ上限（`-4`）により有界実行を強制。 |
| **CWE-78 / CWE-22**（コマンド注入・パストラバーサル） | `clang` / `wasm-ld` 起動・出力先指定 | シェル非経由の `process-exec` 起動および出力パス安全性検証。 |
| **CWE-843**（型混同・ポインタ切り詰め） | ILP32 (32-bit pointer) ⇔ 64-bit Tagged 値変換 | `(uint64_t)(uintptr_t)` / `(void *)(uintptr_t)` の明示キャストと `-Wall -Wextra -Werror` 検証。 |

### 4.6 E2E テスト ＆ Makefile 統合
- `tests/backend/test_wasm_via_c_e2e.sh` を新設し、以下を一括検証する:
  1. freestanding `clang --target=wasm32-unknown-unknown -Wall -Wextra -Werror -c` 警告ゼロコンパイル
  2. `proteus build --target=wasm-via-c` および `proteus export --target=wasm-via-c` による外部インポートゼロ `.wasm` + `.h` 生成
  3. `node examples/export/wasm/test_wasm.mjs`（ブラウザ互換 WebAssembly API）PASS
  4. `node examples/export/wasm/test_wasi.mjs`（WASI ランタイム）PASS
  5. `examples/export/wasm/index.html` の静的整合チェック（`WebAssembly` ロード・相対パス・エクスポート名一致）
- [mk/test_compiler.mk](../../../../mk/test_compiler.mk) および [Makefile](../../../../Makefile) に `test_wasm_via_c_e2e` を登録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `--target=c-lib` 出力コードが `wasm32-unknown-unknown`（freestanding）および WASI で `-Wall -Wextra -Werror` 警告ゼロ・外部 libc 依存ゼロ（`WebAssembly.Module.imports(mod).length === 0`）でビルドできること。
- [x] `proteus build --target=wasm-via-c` / `proteus export --target=wasm-via-c` がスタンドアロン `.wasm` + `.h` を生成し、`examples/export/wasm/`（`index.html` デモ、`test_wasm.mjs`、`test_wasi.mjs`）で `(define-export ...)` 関数呼び出し＋境界エラー返却が往復検証されること。
- [x] 必須品質ゲートを全件 PASS すること:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: PASS（531 files, 27 lint tests, 168 `.sld`, 67 `.scm`）
  - `make check_scheme_no_diff`: PASS（0 diff lines, baseline=`9daa2be`）
  - `./bootstrap.sh`: PASS（`stage2-modular == stage3-modular`, SHA-256: `a99cc88c58b5f0e887bce5b948829a0e6ef1fc051148642b66378669c30f394a`）
  - `make -j4 jit cng vm`: PASS
  - `python3 scripts/verify_public_claims.py --sync && make verify_public_claims && python3 scripts/verify_pages_site.py`: PASS
  - `make test_wasm_via_c_e2e`: PASS（5/5 groups: `libdiscount.wasm` 332,242 B, 0 imports, browser WebAssembly API, WASI preview1, `index.html`）
  - `make test_c_lib_ffi_e2e`: PASS（6/6 groups）
  - `make test_c`: PASS（143/143 `-Werror`）
  - `make test_fast && bash .githooks/pre-commit`: PASS

## 6. 検証ノート / Verification Notes
- `src/backends/c/160_backend_c.scm`:
  - `__builtin_{add,sub,mul}_overflow` を `!defined(__wasm__)` でガードし、32-bit Wasm32 における compiler-rt `env.__multi3` 依存を完全除去。
  - `proteus_continuation_invoke` の `longjmp` を `(c-wasm-mode?)` 時に `__builtin_trap()` へガード。
  - `#pragma clang diagnostic ignored` を freestanding ヘルパ群の前へ配置し、`-Wall -Wextra -Werror` 警告ゼロを達成。
- `examples/export/wasm/test_wasi.mjs`:
  - Node.js 18 と 20+ の双方で動作するよう `wasi.getImportObject()` / `{ wasi_snapshot_preview1: wasi.wasiImport }` フォールバックを実装。
- `src/backends/common/wasm_linker.scm`:
  - `wasm-ld` 不在環境で `clang -c` 生成 `.o` から 332,242 B の外部インポートゼロ・スタンドアロン `.wasm` を直接リンク可能（Issue #1141 の直接バックエンド基盤へ接続）。
