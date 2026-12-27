---
ID: 1303
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] proteus-codegen-preview.wasm サイズダイエット（余白 400 KiB 以上確保）＆ site/playground-assets 再同期 (ID: 1303)

## 1. 概要 / Summary
`#1302`（47-bit 素数多項式シンボルハッシュ化）完了時点の実測ベースラインは以下のとおりであった。

- `build/proteus-codegen-preview.wasm`: **`7,844,504 B`（`7.48 MiB`）**（Code `7,301,043 B` = `93.1%`, Data `537,418 B` = `6.9%`）
  - 上限 `7.50 MiB`（`7,864,320 B`）に対する残余白はわずか **`19,816 B`（`19.4 KiB`）**。
- `site/playground-assets/proteus-codegen-preview.wasm`: `7,764,493 B`（旧 24-bit ビルドのまま未同期）。

### プロファイリングで判明した構造的根本原因
1. **未参照トップレベル関数の残留**: Scheme トップレベル定義が `__proteus_user_entry` および `proteus.ginits` から全グローバル変数へクロージャ登録されるため、`--wasm-ld --gc-sections` では未参照トップレベル関数がほぼ除去されない。
2. **Wasm32 命令選択（`170b_wasm_isel.scm` / `170a_wasm_stackifier.scm`）の冗長コード**: バイトコード内訳の解析により、以下の純粋・安全な Wasm32 isel 改善余地が判明した:
   - 非負メモリオフセット（`0 <= offset <= 65535`）が毎回 `i32.const off; i32.add` で計算されていた（`memarg.offset` 未活用）。
   - `%cmp` / `%raw-cmp` が不要なローカル変数 `t0`/`t1` スピル（8 命令）を経由していた。
   - 隣接する `%cmp` + 条件分岐/セット（`%jump-cond` / `%jump-if-zero` / `%set-boolean` / 2 引数 `%setb` 系）が `*wasm-g-cmp-s1*` / `*wasm-g-cmp-s2*` を経由していた。
   - `%wasm-emit-gc-precheck!` が 4 KiB 以下の静的確保でも 1 MiB ヘッドルーム下に関わらず `+ need` を発行していた。

### セキュリティ・境界要件
- `imports=4`（`proteus_host_write`, `proteus_host_read`, `proteus_host_clock_ns`, `proteus_host_io`）および CWE-20（target/mode/gc バリデーション）・CWE-400（32 KiB 入力 / 256 KiB 出力上限）を維持すること。
- 除外する `%call-foreign`（`src/lir/124b_lir_foreign_call.scm`）は `POLYGLOT-001` Fail-Closed スタブで保護し、`verify_wasm_stubs_parity.py` による実定義とのアリティ一致を強制すること。
- `site/playground-assets/` 再同期は [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh) による決定論的再生成と `manifest.json` 整合（`verify_pages_site` / `test_playground_site_e2e`）を満たすこと。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1287 (Scheme Backend Phase S3: --target=scheme-high ＆ Playground プレビュー)](./1287-scheme-backend-s3-high-level-mode-and-playground-preview.md)
  - [Issue #1291 (Polyglot Phase F1+F2: define-foreign / import-c / 外部 .sld FFI)](./1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md)
  - [Issue #1302 (47-bit 素数多項式ハッシュ＆4 層衝突ゲート)](./1302-fix-symbol-hash-collision-wide-hash-and-static-symtab-gate.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [sources.mk](../../../../mk/sources.mk)
- [x] [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm)
- [x] [wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm)
- [x] [142_backend_x86_freestanding.scm](../../../../src/backends/x86_64/142_backend_x86_freestanding.scm)
- [x] [124_lir_call_abi.scm](../../../../src/lir/124_lir_call_abi.scm) / [124b_lir_foreign_call.scm](../../../../src/lir/124b_lir_foreign_call.scm)
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) / [lir_program_accessors.scm](../../../../src/lir/lir_program_accessors.scm)
- [x] [nanopass_meta.scm](../../../../src/core/nanopass_meta.scm) / [nanopass_meta_extra.scm](../../../../src/core/nanopass_meta_extra.scm)
- [x] [170a_wasm_stackifier.scm](../../../../src/backends/wasm/170a_wasm_stackifier.scm)
- [x] [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)
- [x] [test_wasm_pipeline_parity_e2e.sh](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh)
- [x] [proteus-codegen-preview.wasm](../../../../site/playground-assets/proteus-codegen-preview.wasm) / [manifest.json](../../../../site/playground-assets/manifest.json)

---

## 4. 実装内容 / Implementation Summary
Branch: `perf/1303-wasm-codegen-preview-size-diet`

1. **モジュール分割・blob 圧縮（`-135,570 B`: `7,844,504 B` → `7,708,934 B`）**
   - `142_backend_x86_freestanding.scm`: 連続 `(emit ...)` 列を `%x86-emit-blob!` へ圧縮（`1,048` → `203` 行）。
   - `124_lir_call_abi.scm` → `124b_lir_foreign_call.scm` 分離: `WASM_COMPILER_LIR_SRCS` から除外し、`wasm_codegen_preview_stubs.scm` / `wasm_compiler_stubs.scm` に `POLYGLOT-001` Fail-Closed スタブを追加（`test_wasm_pipeline_parity_e2e.sh` のスタブ数予算を `#1291`+`#1303` に合わせ `20` → `23` へ更新）。
   - `lir_semantics.scm` → `lir_program_accessors.scm` 分離: 純粋アクセサ群のみ `COMPILER_BASE_CORE` / `WASM_CC_SRCS` に共有し、実行意味論本体を `WASM_COMPILER_BASE_SRCS` から除外。
   - `nanopass_meta.scm` → `nanopass_meta_extra.scm` 分離（906 行 / 65 定義）: `WASM_COMPILER_BASE_SRCS` から除外。
2. **Wasm32 命令選択・Stackifier 最適化（`-552,009 B`: `7,708,934 B` → `7,156,925 B`）**
   - [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm):
     - `%wasm-inline-memarg-offset?` / `%wasm-emit-memop!` / `%wasm-emit-addr-base-i32!` を追加し、非負オフセット（`0..65535`）を Wasm `memarg.offset` へインライン化。
     - `%cmp` / `%raw-cmp` の冗長な `t0`/`t1` スピルを削除し `*wasm-g-cmp-s1*`/`*wasm-g-cmp-s2*` へ直接格納。
     - `%wasm-cc-cmp-opcode` / `%wasm-emit-fused-cmp!` を追加。
   - [170a_wasm_stackifier.scm](../../../../src/backends/wasm/170a_wasm_stackifier.scm):
     - `%wasm-emit-gc-precheck!` で `<= 4096 B` の静的確保の `+ need` 加算を省略（1 MiB ヘッドルーム活用）。
     - `%wasm-any-block-reads-flags-at-entry?` / `%wasm-flags-dead-after?` / `%wasm-can-fuse-cmp?` による健全な隣接 `%cmp` + 条件分岐/セット融合を導入（条件分岐ターゲットにフラグ読取ブロックがある場合は融合抑止）。
3. **3-stage ブートストラップ ＆ Playground アセット再同期**
   - `JOBS=2 ./bootstrap.sh` により `bin/proteus-modular` / `bin/proteus-boot` を更新し、`stage2-modular == stage3-modular` ビット完全一致を確認（SHA-256: `cfc57a28e13ba25c9e25a9adbcfa7c8c629bad7d17a1b7199af62ff66e89a541`）。
   - `bash scripts/build_playground_assets.sh` および `python3 scripts/verify_public_claims.py --sync` で全アセットと公開マニフェストを再同期。

---

## 5. 実測結果 / Measured Results

| アーティファクト | 旧サイズ (`#1302` / 旧 site) | 更新後サイズ | 差分 | 上限・余裕 / imports |
|---|---:|---:|---:|---|
| `build/proteus-codegen-preview.wasm` | `7,844,504 B` (`7.48 MiB`) | **`7,156,925 B` (`6.83 MiB`)** | **`-687,579 B` (`-8.77%`)** | 上限 `7.50 MiB` に対し余裕 **`690.8 KiB`** / `imports=4` |
| `build/proteus-compiler.wasm` | `9,915,218 B` (`9.46 MiB`) | **`8,940,185 B` (`8.53 MiB`)** | **`-975,033 B` (`-9.83%`)** | 上限 `10.00 MiB` に対し余裕 **`1.47 MiB`** / `imports=4` |
| `build/proteus-cc.wasm` | `6,672,570 B` (`6.36 MiB`) | **`6,088,756 B` (`5.81 MiB`)** | **`-583,814 B` (`-8.75%`)** | `imports=4` |
| `build/proteus-vm.wasm` | `7,800,273 B` (`7.44 MiB`, 旧 site) | **`6,989,544 B` (`6.67 MiB`)** | **`-810,729 B`** | `imports=4` |
| `build/proteus-net-vm.wasm` | `4,470,044 B` (`4.26 MiB`, 旧 site) | **`4,119,245 B` (`3.93 MiB`)** | **`-350,799 B`** | `imports=4` |
| `site/playground-assets/rules_eval.wasm` | `87,048 B` | **`81,437 B`** | `-5,611 B` | 同期済み |
| `site/playground-assets/mini_rules.wasm` | `7,145 B` | **`7,006 B`** | `-139 B` | `imports=4` / 同期済み |
| `site/playground-assets/discount_rules.wasm` | `5,955 B` | **`5,578 B`** | `-377 B` | `imports=0` / 同期済み |
| `bin/proteus-boot` | `12,052,520 B` | **`12,037,384 B`** | `-15,136 B` | SHA-256 `cfc57a28e13ba25c...` |

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `build/proteus-codegen-preview.wasm` が **`7.10 MiB`（`7,444,889 B`）以下**となり、`7.50 MiB` 上限に対し **400 KiB 以上**の余白確保（実測 **`6.83 MiB` / 余白 `690.8 KiB`**、`imports=4`）
- [x] `build/proteus-compiler.wasm` が `10.00 MiB` 未満を維持（実測 **`8.53 MiB` / `-975,033 B`**、`imports=4`）
- [x] `site/playground-assets/` 全 5 Wasm アセットおよび `manifest.json` が最新ビルドとバイト完全一致・同期済み（`cmp -s` 全 OK）
- [x] `test_proteus_codegen_preview_wasm_e2e`（`5/5`）、`test_proteus_compiler_wasm_e2e`（`12/12`）、`test_proteus_cc_wasm_e2e`（`6/6`）、`test_proteus_vm_wasm_e2e`（`12/12`）、`test_proteus_net_vm_wasm_e2e`（`5/5`）、`test_wasm_native_e2e`（`4/4`）、`test_wasm_js_e2e`（`4/4`）、`test_wasm_pipeline_parity_e2e`（`4/4`）、`test_playground_site_e2e`（`4/4`）、`verify_wasm_stubs_parity`、`verify_pages_site.py`、`verify_public_claims.py` PASS
- [x] `check_scheme_no_diff`（**0 diff**）、`test_polyglot_f1_f2`（`16/16` + E2E）、`test_dual_mode_sld`、`test_lir_semantics`、`test_nanopass`、`test_backend_opcode_conformance`、`verify_symtab_collisions`（`0/0/0/0`）、`test_symbol_hash_collision`（`34/34` + `13/13`）PASS
- [x] `JOBS=2 ./bootstrap.sh`（`stage2-modular == stage3-modular` ビット完全一致・新規 `SAST-SELFHOST-*` 警告 `0`）、`verify_zero_gauche`、`lint_sexpr`（`698` files）、`test_lint_sexpr`（`27`）、`test_r7rs_traceability`（`200 .sld` + `86 .scm`）、`test_verify_regression`（`73`）、`bash .githooks/pre-commit` PASS
