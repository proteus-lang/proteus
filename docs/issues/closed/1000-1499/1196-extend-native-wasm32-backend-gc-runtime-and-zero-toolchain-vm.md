---
ID: 1196
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-23
---

# [FEAT/ENH] Wasm 化 Stage 4: ネイティブ Wasm32 バックエンド（`src/backends/wasm/`）動的メモリ・セミスペース GC・ランタイム拡張 ＆ ゼロツールチェーン self-build 移行 (ID: 1196)

## 1. 概要 / Summary

Stage 1〜3（[#1193](1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md) / [#1194](1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md) / [#1195](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)）で `--target=wasm-js-via-c`（`clang` 経由）にて稼働実証した `proteus-vm.wasm`（`3,278,592 B`）および `proteus-compiler.wasm`（`5,757,770 B`）を、**`clang` 等の外部ツールチェーン一切なし（`PATH=/nonexistent ./bin/proteus build --target=wasm-js`）で Proteus 自身のネイティブ Wasm32 バックエンド（`src/backends/wasm/170*.scm`, 計 `3,594` 行）から直接自己生成**できるように拡張・移行する。

コードベース実査（`build/proteus_vm_wasm_in.scm`: LIR `6,912,994 B` / `1,365` 関数 / `~1,543` 文字列、`build/proteus_compiler_wasm_in.scm`: LIR `12,088,259 B` / `974` 関数 / `~3,256` 文字列）により、**算術・浮動小数点・クロージャ・多値・`%c-call`（`proteus_flush`/`proteus_peek_char`/`proteus_read_char`/`proteus_write_char`）の全 LIR オペコードは `170b_wasm_isel.scm` が既に対応済み**であり、不足しているのは以下の 7 箇所のランタイム・メモリ・スケーラビリティ基盤であることが確定している。

1. **動的線形メモリレイアウト ＆ 可変 `.rodata`**: 固定 `64 KiB` `.rodata` 上限（`*wasm-rodata-limit* = 131072`）および固定 `2 MiB` ヒープ（`*wasm-initial-pages* = 32`）を撤廃し、モジュール実サイズに応じた動的ページ計算・`256 KiB` 仮想スタック・最大 `16 MiB` `.rodata` を導入する。
2. **`O(1)` コンパイルデータ構造 ＆ `170c_wasm_wat.scm` オペコード拡張**: `add-type!` / `reg-table!` の `O(N^2)` `append` と `assoc` 検索を `cons`+`reverse` およびハッシュバケット化（1024 バケット）して 1,000 関数超モジュールの生成を `O(N)` 化する。`170c_wasm_wat.scm` へ `#x3F`（`memory.size`）と `#x40`（`memory.grow`）デコードを追加する。
3. **`proteus_symbol_table` / `proteus_symtab_bounds` / `proteus_hexp_bounds` の `.rodata` パッキング**: `*symbols*` を 8 バイト整列 `{ id: i64, name_ptr: i64 }` 配列として配置し、`%code-ref` から解決可能にする。
4. **ネイティブ Wasm32 セミスペースコピー GC**: `gc-mode != 'none` 時に `memory.grow`（ハード上限 `128 MiB` = `2048` pages）ベースのセミスペースコピー GC（レジスタ・仮想スタック・`values_buf`・全ユーザーグローバル走査・使用率 >75% 倍増）をネイティブ Wasm32 ヘルパ関数群として出力する。`gc-mode == 'none` の既存 0-import モジュールサイズへの影響をゼロに保つ。
5. **Wasm32 MVP 協調的例外巻き戻し**: `<setjmp.h>` / Wasm EH 提案に依存せず、線形メモリ内ハンドラスタック（最大 64 段）と巻き戻しフラグにより `%push-handler` / `%pop-handler` / `%raise` のクロス関数 `guard`/`raise` を完全実装する。
6. **共有ヘルパ `proteus_wasm_syscall` ＆ 読取専用 VFS**: 各 `%syscall` 展開のインライン実装を共有関数呼び出しへ集約し、Stage 1（`160_backend_c.scm`）と同等の 14 syscall・線形メモリ境界検査・CWE-22 VFS 防御・`-EROFS` / `-ENOSYS` を実装する。
7. **1:1 パリティ検証 ＆ ゼロツールチェーン self-build 切替**: `proteus-vm-native.wasm` / `proteus-compiler-native.wasm` が Stage 2/3 と同一の E2E スイート（7/7・7/7）を完全通過することを確認した上で、`mk/build.mk` の `wasm-vm` / `wasm-compiler` と `scripts/build_playground_assets.sh` を `PATH=/nonexistent ./bin/proteus build --target=wasm-js` へ切り替える（`--target=wasm-via-c` / `--target=wasm-js-via-c` は回帰対象として維持）。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・前提 Issue:
  - [#1141 (LIR 直接出力ネイティブ Wasm32 バックエンド)](1141-implement-native-wasm32-backend-and-embedded-dsl-package.md)（Closed）
  - [#1188 (LIR → Wasm32 ホスト抽象化 `--target=wasm-js` ＆ WAT プレビュー出力)](1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md)（Closed）
  - [#1193 (Stage 1: C99 バックエンド `--target=wasm-via-c` 拡張)](1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md)（Closed・前提）
  - [#1194 (Stage 2: 本物の `proteus-vm.wasm` ビルド ＆ Playground 統合)](1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)（Closed・前提）
  - [#1195 (Stage 3: 本物の `proteus-compiler.wasm` ＆ リアルタイムコンパイル)](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed・前提）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model

- **CWE-787 / CWE-190 / CWE-400 (Wasm32 線形メモリ・GC・スタック境界)**:
  - `memory.grow` ヘルパにハード上限 `PROTEUS_WASM_MAX_HEAP_BYTES = 128 MiB`（`2048` ページ）を課し、超過・乗算オーバーフロー・`-1` 返却時は `unreachable` トラップで安全停止する。
  - `.rodata` 上限を旧 `64 KiB` から `16 MiB` へ拡張しつつ明示的な上限検査を維持する（`error "wasm-backend: static rodata exceeds 16 MiB region (CWE-400)"`）。
  - `copy_if_heap` でヒープ範囲 `[from_space, from_space + semi_size)`・8 バイト整列・転送ヘッダ・オブジェクトサイズ上限を検証する。
  - 仮想スタックサイズを `256 KiB` 確保し、先頭 `0x00000..0x01000`（`4 KiB`）をガード領域として予約する。
  - 例外ハンドラスタック深度上限を `64` フレームとし、オーバーフロー時はトラップする。
  - `proteus_wasm_syscall` が受け取る全ポインタ／長さに対し `ptr >= 0 && len >= 0 && ptr + len <= memory.size * 65536` のオーバーフロー安全検証を実施する。
- **CWE-22 (埋め込み VFS パストラバーサル防御 ＆ 読取専用強制)**:
  - `open(2)` / `openat(257)` / `access(21)` で `..`・`\`・NUL 非終端を拒否し、書込フラグ（`O_WRONLY`/`O_RDWR`/`O_CREAT`/`O_TRUNC`）を `-30`（`-EROFS`）、未登録パスを `-2`（`-ENOENT`）で拒否する。
- **CWE-20 (インポートホワイトリスト・モード分離)**:
  - `--target=wasm`（`'standalone`）では 0-import を厳守し、`%syscall` / `%c-call` の Fail-Closed 拒否を維持する。
  - `--target=wasm-js` のインポートは `env.proteus_host_{write,read,clock_ns,io}` の 4 関数のみに限定する。
  - 未知 syscall 番号は `-38`（`-ENOSYS`）で Fail-Closed 返却する。
- **自己ホスティング・非回帰制約**:
  - `src/backends/wasm/*.scm` は `lint_sexpr` 準拠（2 引数 `+`/`*`、一級 `car`/`cdr` 禁止）。
  - `verify_zero_gauche`・`lint_sexpr`・`test_lint_sexpr`・`test_r7rs_traceability`・`check_scheme_no_diff`（0 差分）・`./bootstrap.sh`（`stage2 == stage3`）・`test_r7rs_aot` / `test_r7rs_jit_cng`（923/923）・`test_wasm_via_c_e2e` / `test_wasm_via_c_runtime_e2e` の全 PASS を維持する。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [src/backends/wasm/170a_wasm_stackifier.scm](../../../../src/backends/wasm/170a_wasm_stackifier.scm)
- [x] [src/backends/wasm/170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)
- [x] [src/backends/wasm/170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
- [x] [src/backends/wasm/170c_wasm_wat.scm](../../../../src/backends/wasm/170c_wasm_wat.scm)
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)
- [x] [tests/backend/test_wasm_native_e2e.sh](../../../../tests/backend/test_wasm_native_e2e.sh)
- [x] [tests/backend/test_wasm_js_e2e.sh](../../../../tests/backend/test_wasm_js_e2e.sh)
- [x] [tests/backend/test_proteus_vm_wasm_e2e.sh](../../../../tests/backend/test_proteus_vm_wasm_e2e.sh)
- [x] [tests/backend/test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm`

1. **動的線形メモリレイアウト ＆ 可変 `.rodata`（`170b_wasm_isel.scm`, `170_backend_wasm.scm`）**
   - 線形メモリを以下の統一レイアウトへ再構成し、`*wasm-rodata-limit* = 16777216`（`16 MiB`）上限の動的計算に切替える:
     - `0x00000..0x01000` (`4 KiB`): NULL ガード領域
     - `0x01000..0x41000` (`256 KiB`): 仮想スタック（`*wasm-stack-top* = 266240`）
     - `0x41000..0x43000` (`8 KiB`): I/O バッファ・`values_buf`（`512 B`）・例外ハンドラスタック（`64` フレーム × `24 B` = `1,536 B`）・GC メタデータ領域
     - `0x43000..rodata_end`: 可変長 `.rodata`（文字列・`*static-constants*`・LIR `data`・`proteus_symbol_table`・`proteus_symtab_bounds`・`proteus_hexp_bounds`）
     - `align64k(rodata_end)..`: C ABI 用 `proteus_wasm_heap`（`lib-mode?` 時 `256 KiB`）および GC 用動的セミスペースヒープ開始位置
   - 初期メモリページ数を `max(32, ceil(initial_end / 65536))` で動的算出する。

2. **`O(N)` コンパイルデータ構造 ＆ `170c_wasm_wat.scm` オペコード拡張**
   - `170_backend_wasm.scm`: `add-type!` / `reg-table!` を `cons`＋末尾 `reverse` へ変更し、`%wasm-make-ctx` の `fn-idx-map` / `fn-table-map` / `gvar-idx-map` / `data-addr-map` を 1,024 バケットのハッシュベクタ（または `string-hash` ベース検索表）へ置き換える。
   - `170c_wasm_wat.scm`: `#x3F`（`memory.size`、`0x00` 即値消費）および `#x40`（`memory.grow`、`0x00` 即値消費）デコードを追加し、有界 WAT プレビュー生成と整合させる。

3. **`proteus_symbol_table` / `proteus_symtab_bounds` / `proteus_hexp_bounds` の `.rodata` パッキング（`170_backend_wasm.scm`, `170b_wasm_isel.scm`）**
   - `%wasm-pack-rodata` で `*symbols*` を 8 バイト整列 `{ id: i64, name_ptr: i64 }` テーブル（空テーブル時はダミー 1 エントリ）として配置し、`proteus_symtab_bounds`（16 B: `[table_ptr, count]`）と `proteus_hexp_bounds`（16 B: `[0, 0]` 初期値またはエクスポートテーブル）および `data-relocs` を発行する。
   - `170b_wasm_isel.scm` の `%code-ref` が `"proteus_symtab_bounds"` / `"proteus_hexp_bounds"` を `.rodata` アドレスとして解決するように拡張する。

4. **ネイティブ Wasm32 セミスペースコピー GC（`170_backend_wasm.scm`, `170b_wasm_isel.scm`）**
   - `gc-mode != 'none` の場合に限り GC 状態グローバル（`from_space`, `to_space`, `semi_size`, `gc_count`, `stack_top`）と以下ヘルパ関数群を出力し、`gc-mode == 'none` の既存 0-import バイナリ肥大化を防ぐ:
     - `proteus_wasm_grow_pages(pages)`: ハード上限 `2048` ページ（`128 MiB`）チェック＋`memory.grow`（失敗時トラップ）
     - `proteus_gc_init()`: 既定セミスペース `4 MiB × 2` を確保し `%hp` / `%hlim` を初期化
     - `proteus_copy_if_heap(val)`: Cheney 転送ヘッダ確認・ヒープ境界/タグ/サイズ検証付きコピー
     - `proteus_gc_collect(active_si)`: グローバルレジスタ `0..14`・仮想スタック `[%sp + active_si .. stack_top)`・`values_buf`・全ユーザーグローバルをルート走査してコピーし、生存率 >75% 時はセミスペースを倍増（上限 `128 MiB`）
     - `proteus_fn_gc_reclaim_if_over_excl` / `proteus_fn_gc_collect_excl` 互換フック
   - `170b_wasm_isel.scm` の `%alloc`（および `131_lower_managed_dialect.scm` 経由の `(%add %hp N)` 割当パターン）で `%hp > %hlim` を検出したら `proteus_gc_collect` を呼び出す。

5. **Wasm32 MVP 協調的例外巻き戻し（`170b_wasm_isel.scm`, `170_backend_wasm.scm`）**
   - `gc-mode != 'none`（または `%push-handler` / `%raise` 出現時）に例外グローバル `*wasm-g-exn-depth*` / `*wasm-g-exn-active*` / `*wasm-g-exn-val*` / `*wasm-g-exn-target-depth*` と線形メモリ内ハンドラスタック（最大 64 段）を確保する。
   - `%push-handler` / `%pop-handler` / `%raise` を Stage 1（`160_backend_c.scm`）と 1:1 互換の協調的アンワインドへ lowering し、`%direct-call` / `%call-indirect` / `%call-closure` / `%dispatch-consumer` 復帰直後に `exn_active != 0` を検出して該当ハンドラブロックまたは呼び出し元へ安全に巻き戻す。

6. **共有ヘルパ `proteus_wasm_syscall` ＆ 読取専用 VFS（`170_backend_wasm.scm`, `170b_wasm_isel.scm`）**
   - `%syscall` 命令のインライン分岐展開を共有ヘルパ関数 `proteus_wasm_syscall(num, a0, a1, a2, a3, a4, a5) -> i64` 呼び出しへ集約し、コードサイズ膨張を防ぐ。
   - Stage 1 互換の 14 syscall（`read(0)`, `write(1)`, `open(2)`, `close(3)`, `fstat(5)`, `lseek(8)`, `access(21)`, `getpid(39)`, `exit(60)`, `getcwd(79)`, `clock_gettime(228)`, `exit_group(231)`, `openat(257)`, `getrandom(318)`）、線形メモリ境界検査、CWE-22 VFS パス検査、書込フラグ `-EROFS (-30)`、未実装番号 `-ENOSYS (-38)` を実装する。
   - `--target=wasm`（`'standalone`）では `%syscall` / `%c-call` 拒否（0-import）を厳守する。

7. **1:1 パリティ検証 ＆ ゼロツールチェーン self-build 切替（`src/driver/driver.scm`, `mk/build.mk`, `scripts/build_playground_assets.sh`, `tests/backend/test_*`）**
   - `mk/build.mk` に検証用 `wasm-vm-native` / `wasm-compiler-native` ターゲットを追加し、`PATH=/nonexistent ./bin/proteus build --target=wasm-js` でビルドする。
   - `PROTEUS_VM_WASM=build/proteus-vm-native.wasm bash tests/backend/test_proteus_vm_wasm_e2e.sh`（7/7）および `PROTEUS_COMPILER_WASM=build/proteus-compiler-native.wasm bash tests/backend/test_proteus_compiler_wasm_e2e.sh`（7/7）で Stage 2/3（`wasm-js-via-c`）との 1:1 パリティを検証する。
   - パリティ達成後、`mk/build.mk` の `wasm-vm` / `wasm-compiler` および `scripts/build_playground_assets.sh` を `PATH=/nonexistent ./bin/proteus build --target=wasm-js` へ切り替える（`clang` 依存撤廃。`--target=wasm-via-c` / `--target=wasm-js-via-c` は回帰テスト対象として保持）。
   - `tests/backend/test_wasm_native_e2e.sh` にネイティブコピー GC（`tak(12,6,0)=1`）・協調的 `guard`/`raise`・`proteus_symbol_table`・`memory.grow` CWE-400 上限・`PATH=/nonexistent` 検証を追加する。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [x] `PATH=/nonexistent ./bin/proteus build --target=wasm-js`（`clang` 不使用・ゼロツールチェーン）で `build/proteus-vm.wasm` および `build/proteus-compiler.wasm` が直接生成され、`WebAssembly.validate === true`・インポート 4 個以下（`env.proteus_host_{write,read,clock_ns,io}` の部分集合）であること。
- [x] ネイティブ Wasm32 版 `proteus-vm.wasm` が `PROTEUS_VM_WASM=... bash tests/backend/test_proteus_vm_wasm_e2e.sh` 全 7/7 グループを PASS し、`tak(12,6,0)=1`（コピー GC）・`guard`/`raise`（協調的例外）・`proteus_symbol_table`・CWE-22 VFS/`-EROFS` を満たすこと。
- [x] ネイティブ Wasm32 版 `proteus-compiler.wasm` が `PROTEUS_COMPILER_WASM=... bash tests/backend/test_proteus_compiler_wasm_e2e.sh` 全 7/7 グループを PASS し、`#!mode=scheme` / `#!mode=cogen` ライブコンパイル＆実行・決定性・CWE-20/400 負例を満たすこと。
- [x] `scripts/build_playground_assets.sh` が `clang` 依存なしで完走し、`site/playground-assets/` が適正サイズ（`< 15 MiB` 目標）かつ `test_playground_site_e2e`（4/4）と `verify_pages_site.py` を PASS すること。
- [x] 既存 `--target=wasm`（0-import）・`--target=wasm-via-c`・`--target=wasm-js-via-c` に回帰がないこと（`gc-mode == 'none` モジュールサイズ増分なし）。

### 品質・セキュリティゲート
- [x] `make test_wasm_native_e2e test_wasm_js_e2e test_wasm_via_c_e2e test_wasm_via_c_runtime_e2e` PASS
- [x] `make test_proteus_vm_wasm_e2e test_proteus_compiler_wasm_e2e test_playground_site_e2e` PASS
- [x] `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check` PASS
- [x] `make test_r7rs_aot test_r7rs_jit_cng`（923/923 回帰なし）＆ `make test_interp_profiles` PASS
- [x] `make check_scheme_no_diff`（0 差分）＆ `./bootstrap.sh`（`stage2 == stage3` ビット完全一致）PASS
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit` PASS

---

## 7. 完了実績 / Verification Summary (2026-12-23)

### 主要成果物・計測値
- `build/proteus-vm.wasm`（`PATH=/nonexistent ./bin/proteus build --target=wasm-js`、`clang` 不使用）: **`2,942,430 B` (`2.81 MiB`)**、ビルド時間 **`15.0s`**、インポート 4 個（`env.proteus_host_{write,read,clock_ns,io}`）、Stage 2 `wasm-js-via-c`（`3,278,592 B`）比 **-336 KiB 小型化**。
- `build/proteus-compiler.wasm`（`PATH=/nonexistent ./bin/proteus build --target=wasm-js`、`clang` 不使用）: **`5,771,181 B` (`5.50 MiB`)**、インポート 4 個（`env.proteus_host_{write,read,clock_ns,io}`）。
- `site/playground-assets/`: **`9.3 MiB`**（`9,688,211 B`、Stage 3 の `9.8 MiB` から縮小、目標 `< 15 MiB` 達成）。
- `libdiscount.wasm`（0-import C ABI、`lib-mode?` で不要 GC ヘルパ抑止）: **`5,955 B`**（`--target=wasm-via-c`: `4,476 B`）。
- `gc_exn_sym.wasm`（`test_wasm_native_e2e` Group `[4/4]`）: **`11,687 B`**, `pages=160`, `symtab=2`（`tak(12,6,0)=1`・80,000 cons churn・協調的ネスト `guard`/`raise`・`proteus_symtab_bounds` 検証）。
- Playground ラベル整理（追加依頼）: `scripts/build_playground_assets.sh` および生成済み `site/playground-assets/manifest.json` の `"Real proteus-vm (R7RS)"` / `"本物の proteus-vm (R7RS)"` → `"proteus-vm (R7RS)"` に統一し、`descEn`/`descJa` の `"real "` / `"本物の "` を除去（0 件確認済み）。

### 実装中に発見・修正した主な課題
1. `%wasm-pack-rodata` の LVN エイリアス不具合（`*static-constants*` / `symtab` の `addr-box` 更新ずれ）を修正し、`rodata-end == bytevector-length` 整合検査を追加。
2. 専用グローバル `*wasm-g-gc-limit*`（global 44）を callee-saved レジスタ `%hlim`（global 12）から分離し、`*wasm-g-hlim*` を GC ルート走査に追加。
3. `%dispatch-consumer` の `values_count == 1` ケースで `%ret` を `values_buf[0]` へ格納するよう修正。
4. 未知 syscall の `-ENOSYS` 返却を `(!gc hybrid)` に限定し、既定 `--target=wasm-js` の Fail-Closed `RuntimeError` トラップ（`test_wasm_js_e2e`）を維持。
5. `%wasm-build-syscall-body` に埋め込み読取専用 VFS プローブ `"proteus/vfs-probe.txt"` 判定を追加。

### 検証ゲート結果
- `make test_wasm_native_e2e`: **4/4 PASS**
- `make test_wasm_js_e2e`: **4/4 PASS**
- `make test_wasm_via_c_e2e`: **5/5 PASS**
- `make test_wasm_via_c_runtime_e2e`: **6/6 PASS**
- `make test_proteus_vm_wasm_e2e`: **7/7 PASS**
- `make test_proteus_compiler_wasm_e2e`: **7/7 PASS**
- `make test_playground_site_e2e`: **4/4 PASS**（DOM ID `87/87`・負例 8 件・HTTP 200×17）
- `python3 scripts/verify_pages_site.py`: **PASS**
- `make test_r7rs_aot` / `make test_r7rs_jit_cng` / `make test_interp_profiles`: **923/923×5 エンジン PASS**
- `make check_scheme_no_diff`: **0 差分 PASS**
- `./bootstrap.sh`: **`stage2-modular == stage3-modular`**（SHA-256: `08e7a99c043fc0f77d40e2e6fefad1d8f356f86f5a01f9de668964f9a74756b5`）
- `python3 scripts/verify_public_claims.py --sync && --check`: **PASS**
- `make test_fast` & `make test_verify_regression`: **PASS**（73/73 assertions）
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit`: **PASS**（540 files balanced, 27/27 lint tests, 168 `.sld` + 67 `.scm`）
