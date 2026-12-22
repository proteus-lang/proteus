---
ID: 1193
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] Wasm 化 Stage 1: C99 バックエンド `--target=wasm-via-c` 拡張（Wasm セミスペース GC・`:wasm-js` OSAL/VFS・Host Export テーブル・`wasm_linker.scm` 拡張） (ID: 1193)

## 1. 概要 / Summary

本物の `proteus-vm`（[Issue #1194](1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)）および Proteus コンパイラ本体（[Issue #1195](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)）を WebAssembly 上で稼働させるための Stage 1 基盤として、C99 バックエンド（[160_backend_c.scm](../../src/backends/c/160_backend_c.scm)）および単一 TU Wasm リンカ（[wasm_linker.scm](../../src/backends/common/wasm_linker.scm)）の `--target=wasm-via-c` 経路を拡張する。

既存の 0-import ライブラリ輸出（`--target=wasm-via-c`, `discount_rules.wasm`）との後方互換性を 100% 維持しつつ、新規モード `--target=wasm-js-via-c`（`wasm32-js-via-c` エイリアス含む）を追加し、以下 6 要素をコード実査に基づく正確な設計で実装する。

1. Wasm セミスペースコピー GC 有効化（`__builtin_wasm_memory_grow`, 上限 128 MB）
2. `:wasm-js` 4 インポート互換ブリッジ・`%syscall` OSAL・読み取り専用 VFS
3. `proteus_hexp_bounds` / `proteus_host_export_table` の C99 生成（`jit.scm` / `ucng_cache.scm` 1:1 互換レイアウト）
4. Wasm32 `uintptr_t` 型安全性（`-Wall -Wextra -Werror` クリーン化）
5. `wasm_linker.scm` の Section 2 ホワイトリスト保持リンク
6. `goto *catch_target` / `<setjmp.h>` を完全に置換する Wasm32 MVP 準拠・協調的例外巻き戻し（`guard` / `%with-handler`）

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行・後続 Issue:
  - [#1140 (Zero-dep C99 経由 Wasm32 / WASI 輸出パイプライン)](closed/1000-1499/1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md)（Closed）
  - [#1188 (LIR → Wasm32 ホスト抽象化 `--target=wasm-js` ＆ WAT プレビュー出力)](closed/1000-1499/1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](closed/1000-1499/1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1194 (Stage 2: 本物の `proteus-vm.wasm` ビルド ＆ Playground 統合)](1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)（Open・後続）
  - [#1195 (Stage 3: 本物の `proteus-compiler.wasm` ＆ リアルタイムコンパイル)](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Open・後続）
  - [#1196 (Stage 4: ネイティブ Wasm32 バックエンド GC/ランタイム拡張)](1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Open・後続）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model

- **CWE-787 / CWE-190 / CWE-400 (Wasm GC・線形メモリ安全性)**:
  - `copy_if_heap` / `proteus_gc_collect` の転送ヘッダ・オブジェクトサイズ検証（8 バイト整列・`from_space` / `to_space` 範囲内チェック・オーバーフロー防止）を `c-wasm-mode?` でも有効化する。
  - `__builtin_wasm_memory_grow(0, pages)` にはハード上限（`PROTEUS_WASM_MAX_HEAP_BYTES = 128U * 1024U * 1024U`）を課し、上限超過または `-1` 返却時は `proteus_oom_exit()` で安全にトラップする。
  - `proteus_wasm_syscall` が受け取るポインタ／長さは線形メモリサイズ（`__builtin_wasm_memory_size(0) * 65536U`）以内であることを必ず検証する。
- **CWE-22 (埋め込み VFS パストラバーサル防御)**:
  - 読み取り専用インメモリ VFS（`proteus_vfs_entries[]`）は `..`・NUL バイト・ホワイトリスト未登録パスを拒否（`-ENOENT` / `-EINVAL`）し、ホスト FS へのエスケープを構造的にゼロ化する。
- **CWE-20 / Fail-Closed**:
  - 未対応システムコール番号は決定的に `-38`（`-ENOSYS`）返却またはトラップする。
  - 既存の 0-import `--target=wasm-via-c` は `'standalone` モードとして引き続き全関数インポートを拒否し、`--target=wasm-js-via-c` 明示時のみ `env.proteus_host_{write,read,clock_ns,io}` の 4 関数インポートを許可する。
- **自己ホスティング制約**:
  - `make verify_zero_gauche`・`make lint_sexpr`・`make test_lint_sexpr`・`make check_scheme_no_diff`（Scheme コード生成 0 差分）・`./bootstrap.sh`（`stage2 == stage3`）をすべて通過すること。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [src/backends/c/160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [src/backends/common/wasm_linker.scm](../../src/backends/common/wasm_linker.scm)
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)
- [ ] [src/driver/jit.scm](../../src/driver/jit.scm)
- [ ] [examples/export/wasm/proteus-wasm-host.js](../../examples/export/wasm/proteus-wasm-host.js)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [Makefile](../../Makefile)
- [ ] [tests/backend/test_wasm_via_c_e2e.sh](../../tests/backend/test_wasm_via_c_e2e.sh)
- [ ] `tests/backend/test_wasm_via_c_runtime_e2e.sh`（新規作成）

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp`

1. **CLI / ターゲットモード追加 (`src/driver/driver.scm`, `src/driver/jit.scm`, `src/backends/c/160_backend_c.scm`)**
   - `160_backend_c.scm` に `*c-backend-wasm-host-mode*`（`'standalone` 既定 / `'wasm-js`）とアクセサ（`set-c-wasm-host-mode!`, `c-wasm-host-mode?`, `c-wasm-js-mode?`）を追加する。
   - `driver.scm` と `jit.scm`（`%proteus-has-target-flag?`）で `--target=wasm-js-via-c` / `--target=wasm32-js-via-c` を受理する。
   - `--target=wasm-js-via-c` では **`(define-export ...)` ライブラリモード** と **実行可能 `proteus_main` モード** の双方に対応する（`c-export-specs` が空の場合、Wasm セミスペース GC ヒープを初期化して `scheme_entry(from_space)` を呼ぶ `__attribute__((export_name("proteus_main"))) int64_t proteus_main(void)` を出力する）。
   - 既存の `--target=wasm-via-c` は `'standalone`（0-import）のまま完全後方互換を保つ。

2. **Wasm32 セミスペースコピー GC 有効化 (`src/backends/c/160_backend_c.scm`)**
   - `c-wasm-mode?` で `__builtin_trap()` に落ちている `proteus_gc_collect`（L2819–2824）を有効化する。単一アリーナ `ctx` ライブラリ呼び出しとの互換のため、`if (!from_space || !to_space || semi_space_size == 0) { proteus_oom_exit(); return; }` を先頭に置く。
   - `proteus_platform_alloc_heap(size_t size)` を `c-wasm-mode?` で `__builtin_wasm_memory_grow(0, pages)` ベースに実装する（初期セミスペース既定 `4 MB × 2 = 8 MB`、ハード上限 `PROTEUS_WASM_MAX_HEAP_BYTES = 128U * 1024U * 1024U`）。
   - `proteus_gc_collect` 内の `struct timespec` 計測を、`c-wasm-js-mode?` では `proteus_host_clock_ns()`、`standalone` では `0` に切り替える。

3. **`:wasm-js` 4 インポート・`%syscall` OSAL・読み取り専用 VFS (`src/backends/c/160_backend_c.scm`)**
   - `c-wasm-js-mode?` 時に [proteus-wasm-host.js](../../examples/export/wasm/proteus-wasm-host.js) と完全一致する 4 関数インポートを宣言する:
     ```c
     __attribute__((import_module("env"), import_name("proteus_host_write")))
     extern int32_t proteus_host_write(int32_t fd, int32_t ptr, int32_t len);
     __attribute__((import_module("env"), import_name("proteus_host_read")))
     extern int32_t proteus_host_read(int32_t fd, int32_t ptr, int32_t cap);
     __attribute__((import_module("env"), import_name("proteus_host_clock_ns")))
     extern int64_t proteus_host_clock_ns(void);
     __attribute__((import_module("env"), import_name("proteus_host_io")))
     extern int32_t proteus_host_io(int32_t op, int32_t a0, int32_t a1, int32_t a2);
     ```
   - `proteus_read_char` / `proteus_peek_char`（1 バイト peek スロット付き）/ `proteus_write_char` / `proteus_write_string` / `proteus_flush` を上記インポートへ接続する。
   - `c-wasm-mode?` 下の `%syscall`（L1255–1265）を `proteus_wasm_syscall(int64_t num, int64_t a0, int64_t a1, int64_t a2, int64_t a3, int64_t a4, int64_t a5)` へ降下する:
     - `0` (`read`), `1` (`write`), `3` (`close`), `8` (`lseek`), `60`/`231` (`exit`/`exit_group`), `228` (`clock_gettime`), `257` (`openat`: 埋め込み読み取り専用 VFS 照合、CWE-22 防御付き)。未対応 syscall は `-38`（`-ENOSYS`）返却。
   - `static const struct ProteusVfsEntry { const char *path; const uint8_t *data; size_t len; } proteus_vfs_entries[]` と `fd >= 100` の軽量記述子テーブルを用意する（標準入出力 `0/1/2` と非衝突）。

4. **Host Export テーブル生成 (`src/backends/c/160_backend_c.scm`)**
   - [jit.scm](../../src/driver/jit.scm#L855-L875) および [ucng_cache.scm](../../src/driver/ucng_cache.scm#L1167-L1175) の実測レイアウトに 1:1 で合わせる（重要: **`proteus_hexp_bounds[1]` は終端アドレスではなくエントリ件数 `N`**）:
     - `proteus_hexp_bounds[0] = (uint64_t)(uintptr_t)proteus_hexp_entries;`
     - `proteus_hexp_bounds[1] = (uint64_t)N;`
     - 各エントリ（16 バイト）: `{ (uint64_t)(uintptr_t)name_cstr, (uint64_t)(uintptr_t)c_fn_ptr }`（Wasm32 上の `(uintptr_t)c_fn_ptr` は `R_WASM_TABLE_INDEX_I32` 経由の `call_indirect` テーブル添字）。
     - 併せて `proteus_host_export_table`（`[N, name_0, fn_0, ...]`）も `(!emit-host-exports #t)` 時に初期化する。

5. **協調的・関数横断例外巻き戻し (`src/backends/c/160_backend_c.scm`)**
   - 現行の `%push-handler` / `%raise`（L1808–1827）は GCC 拡張 `&&lbl` / `goto *catch_target` を使っており、C 関数境界越えが未定義動作かつ Wasm32 で無効。
   - `c-wasm-mode?` では `<setjmp.h>` や Wasm EH 拡張フラグを一切要しない **Wasm32 MVP 準拠の協調的アンワインド** へ切り替える:
     - グローバル: `static int proteus_exn_active = 0;`, `static uint64_t proteus_exn_val = 0;`。
     - `%push-handler`: `proteus_handler_chain` に `{ prev, saved_sp, handler_id, handler_closure }` を積む。
     - `%raise`: `!proteus_handler_chain` なら `proteus_unhandled_exception(reg_ret)`。そうでなければ `proteus_exn_val = reg_ret; proteus_exn_active = 1;` とし、関数内に `%push-handler` があれば `goto __proteus_fn_exn_dispatch;`、なければ `return;`。
     - `c-wasm-mode?` の全 `%direct-call` / `%call-closure` / `%indirect-call` / `%dispatch-consumer` 直後に `if (proteus_exn_active) goto __proteus_fn_exn_dispatch;`（または `return;`）を出力する。
     - `__proteus_fn_exn_dispatch:` で自関数のハンドラフレームと一致すれば `proteus_exn_active = 0`、復元 `reg_sp`・pop `proteus_handler_chain`、`reg_arg0 = proteus_exn_val`、`reg_ret = reg_tmp0 = handler_closure` として対応 `catch_lbl` へ `goto`、不一致なら `return;`。
   - フル `call/cc` 継続再呼び出しは別課題として分離・明記する。

6. **純粋 Scheme Wasm リンカ Section 2 フィルタ保持 (`src/backends/common/wasm_linker.scm`)**
   - `(wasm-link-object-file-opts! in-obj-path out-wasm-path host-mode)` を追加（既存の `(wasm-link-object-file! in out)` は `'standalone` 0-import Fail-Closed のまま維持）。
   - `'wasm-js` 時は Section 2 (`sec-imp`) をパースし、**ホワイトリスト化された `env.proteus_host_{write,read,clock_ns,io}` 関数インポート（`kind == 0`）のみを保持**、非許可の関数インポートは Fail-Closed で拒否、clang の合成インポート（`env.__linear_memory`, `env.__indirect_function_table`, `env.__stack_pointer`）は除去して Section 3 直前に出力する（関数インデックスの再番号付けドリフトを回避）。
   - `wasm-ld` が導入された環境でも互換検証できるよう維持しつつ、`wasm_linker.scm` 単体で完結することを保証する。

7. **`wasm32` 型安全性監査 ＆ E2E テスト新設 (`tests/backend/test_wasm_via_c_runtime_e2e.sh`, `mk/test_compiler.mk`, `Makefile`)**
   - `160_backend_c.scm` の全 `(uint64_t)` ポインタキャストを `(uint64_t)(uintptr_t)` へ統一し、`clang --target=wasm32-unknown-unknown -ffreestanding -fno-builtin -O2 -Wall -Wextra -Werror` をクリーンに通過させる。
   - `tests/backend/test_wasm_via_c_runtime_e2e.sh` と `make test_wasm_via_c_runtime_e2e` を新設し、以下 6 項目を Node.js 上で自動検証する:
     1. コピー GC 生存検証（`>2 MB` 割当、`tak(12,6,0) = 7` を OOM なしで完走）。
     2. `:wasm-js` `display` / `read-char` / `peek-char` / `clock_gettime`（`proteus-wasm-host.js` 経由）。
     3. 読み取り専用 VFS `openat` / `read` / `lseek` / `close` ＋ CWE-22 `..` 拒否。
     4. `(!emit-host-exports #t)` で `proteus_hexp_bounds`（`[0]=entries`, `[1]=count`）参照と `call_indirect` 呼び出し。
     5. 関数横断 `guard` / `raise`（およびネスト `guard` 再送出）が `<setjmp.h>` なしで動作すること。
     6. 未対応 syscall (`-ENOSYS`) および非許可インポートの Fail-Closed 拒否。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [ ] `--target=wasm-js-via-c` でライブラリモード（`define-export`）および実行可能モード（`proteus_main`）の双方がビルド・実行できること。
- [ ] セミスペースコピー GC が稼働し、`256 KB` を超える割当および `tak(12,6,0)` が OOM せず完了すること。
- [ ] `env.proteus_host_{write,read,clock_ns,io}` 4 インポート経由で標準入出力・クロック・埋め込み VFS 読込（CWE-22 防御付き）が動作すること。
- [ ] `(!emit-host-exports #t)` で `proteus_hexp_bounds`（`[0]=entries`, `[1]=count`）および `proteus_host_export_table` が生成・参照可能であること。
- [ ] 関数横断 `guard` / `raise` が `<setjmp.h>` なしで Wasm32 MVP 上で正常動作すること。
- [ ] `wasm_linker.scm` が `env.proteus_host_*` インポート付き単一 TU `.o` を `wasm-ld` なしでリンクし `WebAssembly.validate` を通過すること。
- [ ] 既存の 0-import `--target=wasm-via-c` が 100% 後方互換であること。

### 品質・セキュリティゲート
- [ ] `make test_wasm_via_c_e2e` PASS（0-import 回帰なし）
- [ ] `make test_wasm_via_c_runtime_e2e` PASS（上記 6 項目すべて）
- [ ] `make test_c` PASS
- [ ] `make check_scheme_no_diff`（Scheme コード生成 0 差分）PASS
- [ ] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit` PASS
- [ ] `./bootstrap.sh`（3-stage `stage2 == stage3` ビット完全一致）PASS
