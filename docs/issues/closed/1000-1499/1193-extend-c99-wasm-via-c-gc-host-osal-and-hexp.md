---
ID: 1193
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-23
ブランチ: feat/1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp
---

# [FEAT/ENH] Wasm 化 Stage 1: C99 バックエンド `--target=wasm-via-c` 拡張（Wasm セミスペース GC・`:wasm-js` OSAL/VFS・Host Export テーブル・`wasm_linker.scm` 拡張） (ID: 1193)

## 1. 概要 / Summary

本物の `proteus-vm`（[Issue #1194](../../1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)）および Proteus コンパイラ本体（[Issue #1195](../../1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)）を WebAssembly 上で稼働させるための Stage 1 基盤として、C99 バックエンド（[160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)）および単一 TU Wasm リンカ（[wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm)）の `--target=wasm-via-c` 経路を拡張した。

既存の 0-import ライブラリ輸出（`--target=wasm-via-c`, `discount_rules.wasm`）との後方互換性を 100% 維持しつつ、新規モード `--target=wasm-js-via-c`（`wasm32-js-via-c` エイリアス含む）を追加し、以下 6 要素を実装・検証した。

1. Wasm セミスペースコピー GC 有効化（`__builtin_wasm_memory_grow`, 上限 128 MB, 既定セミスペース 4 MB × 2）
2. `:wasm-js` 4 インポート互換ブリッジ・`%syscall` OSAL・読み取り専用 VFS（CWE-22 パストラバーサル防御付き）
3. `proteus_hexp_bounds` / `proteus_host_export_table` の C99 生成（`jit.scm` / `ucng_cache.scm` 1:1 互換レイアウト、`bounds[1]` = エントリ件数 `N`）
4. Wasm32 `uintptr_t` 型安全性（`-Wall -Wextra -Werror` クリーン化）
5. `wasm_linker.scm` の Section 2 ホワイトリスト保持リンク ＋ all-zero `.bss` データセグメント除去（`libdiscount.wasm`: `528,936 B → 4,476 B`、`gc_stress.wasm`: `269,120 B → 6,284 B`）
6. `goto *catch_target` / `<setjmp.h>` を完全に置換する Wasm32 MVP 準拠・協調的例外巻き戻し（`guard` / `%with-handler`）

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行・後続 Issue:
  - [#1140 (Zero-dep C99 経由 Wasm32 / WASI 輸出パイプライン)](1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md)（Closed）
  - [#1188 (LIR → Wasm32 ホスト抽象化 `--target=wasm-js` ＆ WAT プレビュー出力)](1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1194 (Stage 2: 本物の `proteus-vm.wasm` ビルド ＆ Playground 統合)](../../1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)（Open・後続）
  - [#1195 (Stage 3: 本物の `proteus-compiler.wasm` ＆ リアルタイムコンパイル)](../../1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Open・後続）
  - [#1196 (Stage 4: ネイティブ Wasm32 バックエンド GC/ランタイム拡張)](../../1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Open・後続）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model

- **CWE-787 / CWE-190 / CWE-400 (Wasm GC・線形メモリ安全性)**:
  - `copy_if_heap` / `proteus_gc_collect` の転送ヘッダ・オブジェクトサイズ検証を `c-wasm-mode?` でも有効化（単一アリーナ `ctx` 安全性のため `!from_space || !to_space || semi_space_size == 0` で `proteus_oom_exit()`）。
  - `__builtin_wasm_memory_grow(0, pages)` にはハード上限（`PROTEUS_WASM_MAX_HEAP_BYTES = 128U * 1024U * 1024U`）を課し、上限超過または `-1` 返却時は `proteus_oom_exit()` で安全にトラップする。
  - `proteus_wasm_syscall` が受け取るポインタ／長さは線形メモリサイズ（`__builtin_wasm_memory_size(0) * 65536U`）以内であることを検証する。
- **CWE-22 (埋め込み VFS パストラバーサル防御)**:
  - 読み取り専用インメモリ VFS（`proteus_vfs_entries[]`）は `..`・`\\`・NUL 非終端・ホワイトリスト未登録パスを拒否し、ホスト FS へのエスケープを構造的にゼロ化する。
- **CWE-20 / Fail-Closed**:
  - 未対応システムコール番号（例: `999`）は決定的に `-38`（`-ENOSYS`）を返却。
  - 既存の 0-import `--target=wasm-via-c` は `'standalone` モードとして全関数インポートを拒否し、`--target=wasm-js-via-c` 明示時のみ `env.proteus_host_{write,read,clock_ns,io}` の 4 関数インポートを許可（非ホワイトリスト `env.evil_import` は両モードで Fail-Closed 拒否）。
- **自己ホスティング制約**:
  - `make verify_zero_gauche`・`make lint_sexpr`・`make test_lint_sexpr`・`make check_scheme_no_diff`（Scheme コード生成 0 差分）・`./bootstrap.sh`（`stage2 == stage3`）をすべて通過。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [src/backends/c/160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)
- [x] [src/backends/common/wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm)
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [Makefile](../../../../Makefile)
- [x] [tests/backend/test_wasm_via_c_runtime_e2e.sh](../../../../tests/backend/test_wasm_via_c_runtime_e2e.sh)（新規作成）
- [x] `bin/proteus-boot` / [README.md](../../../../README.md) / [SECURITY.md](../../../../SECURITY.md) / [site/index.html](../../../../site/index.html) / [benchmarks/VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md)（`./bootstrap.sh` ＆ `verify_public_claims.py --sync` 同期）

（補足: `src/driver/jit.scm`・[proteus-wasm-host.js](../../../../examples/export/wasm/proteus-wasm-host.js)・[test_wasm_via_c_e2e.sh](../../../../tests/backend/test_wasm_via_c_e2e.sh) は変更不要で完全互換を確認）

---

## 5. 実装内容と検証結果 / Implementation & Verification Summary

Target Branch: `feat/1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp`

1. **`wasm_linker.scm`**:
   - `%wasm-allowed-host-import?`（`env.proteus_host_{write,read,clock_ns,io}` のみ許可）、`%wasm-filter-import-section`（`'standalone` は全 `kind=0` 拒否、`'wasm-js` はホワイトリスト保持＋非許可 `kind=0` 拒否＋clang 合成 `kind=1/2/3` 除去）、`%wasm-bv-all-zero?`（all-zero `.bss` セグメントをペイロード出力から除外しつつアドレス空間と `total-pages` を予約）、`wasm-link-object-file-opts!` を追加。`wasm-link-object-file!` は `'standalone` へ委譲。
2. **`160_backend_c.scm`**:
   - `*c-backend-wasm-host-mode*`（`set-c-wasm-host-mode!`, `c-wasm-host-mode`, `c-wasm-js-mode?`）および Wasm32 MVP 協調的例外巻き戻し（`*c-fn-handlers*`, `*c-in-scheme-entry*`, `%c-collect-push-handlers`, `%c-emit-wasm-exn-check!`, `%c-emit-wasm-exn-dispatch!`）を実装し、GCC `&&lbl`/`goto *` を排除。`%capture-cc` は `__builtin_trap()` を出力。
   - `c-wasm-mode?` で `__builtin_wasm_memory_grow` ベースヒープ（`PROTEUS_WASM_MAX_HEAP_BYTES = 128 MB`, `PROTEUS_WASM_DEFAULT_SEMI_BYTES = 4 MB`）、`stack_mem[256 * 1024]`、読み取り専用埋め込み VFS（`proteus/vfs-probe.txt`, `fd >= 100`, CWE-22 検査付き）、`proteus_wasm_syscall`（`0/1/3/8/60/228/231/257`, 既定 `-38` `-ENOSYS`）、および `proteus_gc_collect` を有効化。
   - `c-wasm-js-mode?` で 4 関数インポート宣言、`proteus_read_char` / `proteus_peek_char`（1 バイト peek スロット）/ `proteus_write_char` / `proteus_write_string`（`val - STRING_TAG`）/ `proteus_flush`（`%c-call` にも明示ケース追加）/ `proteus_emit_str`（512 B stdout バッファ）、および `c-export-specs` が空のときの `proteus_main` エクスポートを実装。
   - `(!emit-host-exports #t)` 時に `proteus_hexp_entries[2*N]` と `proteus_host_export_table[1 + 2*N]` を重複なく直接生成し、`proteus_init_hexp_tables()` で `proteus_hexp_bounds[0] = entries`, `proteus_hexp_bounds[1] = N`（件数）を設定。
3. **`driver.scm`**:
   - `%driver-wasm-via-c-target?` / `%driver-wasm-via-c-js?` を追加し、`--target=wasm-js-via-c` / `--target=wasm32-js-via-c` 受付、`%driver-maybe-inject-wasm-js-prelude`、`wasm-link-object-file-opts!` 常時使用（4 インポートホワイトリスト強制）、条件付き `.h` 出力、`--emit-wat` 対応を統合。
4. **E2E テスト (`tests/backend/test_wasm_via_c_runtime_e2e.sh`, `mk/test_compiler.mk`, `Makefile`)**:
   - `make test_wasm_via_c_runtime_e2e`（6 グループ）を新設し全項目 PASS:
     1. コピー GC `>6 MB` 割当＋`tak(12,6,0)=1`（`bin/proteus` と数学的一致確認）＋`gc_stress.wasm` **`6,284 B`**（`imports=1`, `mem=9,830,400 B`）＋`--emit-wat`
     2. `:wasm-js` `peek-char`/`read-char`/`display`/`clock_gettime`（`rc == 0`）
     3. 読み取り専用 VFS `openat`/`read`/`lseek`/`close`＋CWE-22 `..` 拒否
     4. `(!emit-host-exports #t)` `proteus_hexp_bounds` & `proteus_host_export_table` 件数一致（`count=4`）
     5. 関数横断 `guard`/`raise`＋ネスト再送出（`77,78,15`）
     6. 未対応 syscall `999 -> -38 ENOSYS`、非許可 `env.evil_import` 拒否（`standalone`/`wasm-js` 双方）、`discount_rules.wasm` **`4,476 B`**

### 検証ゲート結果
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: **PASS**（540 ファイル, 27 単体テスト, 168 `.sld`, 67 `.scm`）
- `make -j4 compiler build/proteus-modular jit cng vm`: **PASS**
- `make test_wasm_via_c_e2e`: **PASS**（5/5, `libdiscount.wasm` **`4,476 B`**, 0 imports）
- `make test_wasm_via_c_runtime_e2e`: **PASS**（6/6, `gc_stress.wasm` **`6,284 B`**）
- `make test_wasm_js_e2e`: **PASS**（4/4）
- `make test_wasm_native_e2e`: **PASS**（3/3）
- `make test_playground_site_e2e`: **PASS**（4/4, DOM ID `86/86`, HTTP 200 × 14）
- `make check_scheme_no_diff`: **PASS**（0 差分, baseline `f644ce6`）
- `make test_c`: **PASS**（`gcc -Wall -Wextra -Werror`）
- `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular` SHA-256 `c0437fbfa46e4752e05516c9656c1f24603dd86444c5fb525ee6bbb9ff315383`, `10,196,112 B`）
- `python3 scripts/verify_public_claims.py --sync && --check`: **PASS**
- `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML, 4 JS, 10 required assets）
- `bash .githooks/pre-commit`: **PASS**
- `make test_fast test_verify_regression`: **PASS**（73/73 assertions）

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [x] `--target=wasm-js-via-c` でライブラリモード（`define-export`）および実行可能モード（`proteus_main`）の双方がビルド・実行できること。
- [x] セミスペースコピー GC が稼働し、`256 KB` を超える割当および `tak(12,6,0)=1` が OOM せず完了すること。
- [x] `env.proteus_host_{write,read,clock_ns,io}` 4 インポート経由で標準入出力・クロック・埋め込み VFS 読込（CWE-22 防御付き）が動作すること。
- [x] `(!emit-host-exports #t)` で `proteus_hexp_bounds`（`[0]=entries`, `[1]=count`）および `proteus_host_export_table` が生成・参照可能であること。
- [x] 関数横断 `guard` / `raise` が `<setjmp.h>` なしで Wasm32 MVP 上で正常動作すること。
- [x] `wasm_linker.scm` が `env.proteus_host_*` インポート付き単一 TU `.o` を `wasm-ld` なしでリンクし `WebAssembly.validate` を通過すること。
- [x] 既存の 0-import `--target=wasm-via-c` が 100% 後方互換であること。

### 品質・セキュリティゲート
- [x] `make test_wasm_via_c_e2e` PASS（0-import 回帰なし）
- [x] `make test_wasm_via_c_runtime_e2e` PASS（上記 6 項目すべて）
- [x] `make test_c` PASS
- [x] `make check_scheme_no_diff`（Scheme コード生成 0 差分）PASS
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit` PASS
- [x] `./bootstrap.sh`（3-stage `stage2 == stage3` ビット完全一致）PASS
