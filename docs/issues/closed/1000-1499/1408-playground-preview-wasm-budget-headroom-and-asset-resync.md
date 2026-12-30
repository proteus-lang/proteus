---
ID: 1408
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] `proteus-codegen-preview.wasm` の 7.5 MiB 予算余裕確保（非ブラウザバックエンド経路分離）＆ `site/playground-assets` 再同期 (ID: 1408)

## 1. 概要 / Summary
[Issue #1405](./1405-wasm-codegen-preview-size-diet-post-dce-phase3.md) で `7,453,374 B`（`7.11 MiB`）まで削減し再同期した直後、`#1325`–`#1331` のバックエンド拡張（Mode 2 共有ランタイム API・AArch64 パリティ・Portable C マルチ OS `%osal-*` 等）により、ローカルの `build/proteus-codegen-preview.wasm` が **`7,700,586 B`（`7.34 MiB`）** まで再膨張した。

[test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh) の `MAX_BYTES = 7,864,320 B`（`7.50 MiB`）上限までの余白が **`163,734 B`（`159.9 KiB`）** しかなく、`site/playground-assets/proteus-codegen-preview.wasm` も `247,212 B` の同期ドリフト状態となっている。本 Issue ではブラウザプレビューに不要なネイティブ専用バックエンド経路を切り離して予算余裕（`>= 512 KiB`、`<= 7.00 MiB`）を回復し、`site/playground-assets/*` を再同期する。

### 実測ベースラインと増加内訳
| 指標 | `#1405` 時点 (`site/`) | 現在 HEAD (`build/`) | 差分 |
|---|---:|---:|---:|
| 総サイズ | `7,453,374 B` (`7.11 MiB`) | `7,700,586 B` (`7.34 MiB`) | **`+247,212 B` (`+241.4 KiB`)** |
| 関数数 | `1,802` | `1,818` | `+16` |
| Code セクション | `6,829,836 B` | `7,031,225 B` | `+201,389 B` |
| Data セクション | `616,506 B` | `662,250 B` | `+45,744 B` |
| `7.50 MiB` 上限余白 | `+410,946 B` (`+401.3 KiB`) | **`+163,734 B` (`+159.9 KiB`)** | `-247,212 B` |

#### `git diff 7c005ba..HEAD` ＆ `proteus_codegen_preview.wasm.o` シンボル寄与分析
- `proteus_fn_lower_lir_instruction`（[140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)）: **`455,543 B`**（`#1325` Mode 2 ＋ `#1331` `%osal-*` `+188` 行）
- `proteus_fn_select_arm_lir_instruction`（[150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)）: **`393,409 B`**（`#1325` ＋ `#1330` `-fPIC`/ELF TLS/NEON `+257` 行 ＋ `#1331` `%osal-*` `+223` 行）
- `proteus_fn_emit_c_instruction`（[160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)）: **`154,105 B`**（`#1331` `%osal-*` 追加）
- [160c_c_export.scm](../../../../src/backends/c/160c_c_export.scm): コード `18,746 B` ＋ 文字列リテラル `7,212 B` — `wasm_codegen_preview_main.scm` は常に `(disable-c-lib-mode!)` ＆ `(set-c-export-header-path! #f)` のため **100% 到達不能**
- [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm): ソース `121,758 B` / 文字列リテラル **`86,295 B`** — 非プレビューの Wasm-via-C 例外巻戻し（`c-wasm-mode?`）、`libfuzzer`、`hardened`、およびマルチ OS `kqueue`/`Winsock2` `%osal-*` ランタイム（`#1331`）を内包
- [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm): ソース `77,580 B` / 文字列リテラル **`66,730 B`** — プレビュー非対象の GC モード（`copy`/`mark`/`stress`/MT-STW-GC）を内包（プレビュー許可は `hybrid`/`c-tu`/`none` のみ）
- **除外不可の注意**: [142_backend_x86_freestanding.scm](../../../../src/backends/x86_64/142_backend_x86_freestanding.scm)（`31,648 B`）は通常 x86-64 `hybrid` 出力で使用されるため、プレビューの x86-64 アセンブリ互換性を壊す削除は行わない。

---

## 2. トレーサビリティ / Traceability
- 推奨実装順: **`#1408` → `#1406` → `#1407` → `#1409`**（最優先で実施し、`#1407` の `scheme-lib` と `#1409` の `050_cp0.scm` に予算余裕を供給する）
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [DSN-33-41 継続的性能評価・ベンチマーク ＆ サイズ／RSS 回帰監視基盤設計書](../../../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
  - [Issue #1303 (`proteus-codegen-preview.wasm` サイズダイエット)](./1303-wasm-codegen-preview-size-diet-and-site-resync.md)
  - [Issue #1325 (Mode 2 共有ランタイム API)](./1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)
  - [Issue #1330 (AArch64 バックエンド機能パリティ)](./1330-aarch64-backend-parity-fpic-tls-peephole-and-neon.md)
  - [Issue #1331 (Portable C マルチ OS `%osal-*`)](./1331-portable-c-backend-multi-os-typed-osal-kqueue-winsock2.md)
  - [Issue #1405 (`proteus-codegen-preview.wasm` ダイエット post-DCE Phase 3)](./1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)
- 連携 Issue:
  - [Issue #1406 (Playground ライブ Wasm コンパイル `--dce-output` 対応)](./1406-playground-wasm-compiler-dce-and-precompiled-assets.md)
  - [Issue #1407 (Playground DCE UX 強化 / `scheme-lib`)](./1407-playground-dce-ux-default-on-metrics-share-url-and-targets.md)
  - [Issue #1409 (Playground スリム経路最適化ギャップ縮小 / `050_cp0.scm`)](../../1409-playground-slim-pipeline-opt-parity-and-ui-disclosure.md)
- 対象スクリプト・テスト:
  - [verify_wasm_stubs_parity.py](../../../../scripts/verify_wasm_stubs_parity.py)
  - [test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)
  - [test_backend_dce_ratchet.sh](../../../../tests/backend/test_backend_dce_ratchet.sh)
  - [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants
- **`MAX_BYTES` 非緩和**: [test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh) の `MAX_BYTES = 7,864,320 B`（`7.50 MiB`）は**一切引き上げない**。
- **CLI フルバックエンド回帰ゼロ**: 分離したネイティブ拡張モジュールはすべて `BACKEND_C_PASSES` / `BACKEND_AARCH64_PASSES` / `BACKEND_X86_CODEGEN_PASSES` および [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) に 100% 維持する（`check_scheme_no_diff`: `0 diff`、`test_c_backend_multi_os_osal` / `test_aarch64_parity` / `test_native_obj_export_mode2` / `test_backend_5way_diff` 100% PASS）。
- **スタブ Fail-Closed ＆ アリティ完全一致**: [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm) に追加するスタブはすべて実定義と完全一致するアリティを持ち、万一呼ばれた場合は明示エラーで Fail-Closed 停止させる（[verify_wasm_stubs_parity.py](../../../../scripts/verify_wasm_stubs_parity.py) 100% PASS）。
- **サンドボックス境界不変**: `imports == 4`、ゼロホスト FS、CWE-20 ヘッダ検証、CWE-400 各種サイズ上限を維持する。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [mk/sources.mk](../../../../mk/sources.mk)（`BACKEND_*_PASSES` と `WASM_CODEGEN_PREVIEW_SRCS` のフィルタ更新）
- [x] [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm)（新規分離モジュールの CLI 読み込み追加）
- [x] [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm)（Fail-Closed スタブ追加）
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) / [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm) / [160c_c_export.scm](../../../../src/backends/c/160c_c_export.scm)（新規分離予定: `src/backends/c/160d_c_native_ext.scm`）
- [x] [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)（新規分離予定: `src/backends/aarch64/150d_aarch64_native_ext.scm`）
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)（新規分離予定: `src/backends/x86_64/140f_x86_native_ext.scm`）
- [x] [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm)（4 モジュール分離のみで目標達成のため追加分離不要）
- [x] [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)
- [x] [manifest.json](../../../../site/playground-assets/manifest.json)
- [x] [test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)（余白レポート・任意 `MIN_HEADROOM_BYTES`・`CHECK_SITE_SYNC=1` ドリフト検知）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1408-playground-preview-wasm-budget-headroom-and-asset-resync`

1. **Phase 1: C バックエンド非プレビュー経路分離**
   - [mk/sources.mk](../../../../mk/sources.mk) の `WASM_CODEGEN_PREVIEW_SRCS` から `src/backends/c/160c_c_export.scm` を除外し、`wasm_codegen_preview_stubs.scm` へ `%c-export-emit-runtime-and-wrappers!` / `emit-c-export-header-string` の Fail-Closed スタブを追加する。
   - [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)（および必要に応じ [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm) の `%osal-*` 降格）から、マルチ OS `%osal-*`（`epoll`/`kqueue`/`Winsock2`）、Wasm-via-C 例外巻戻し、`libfuzzer`、`hardened` ランタイム生成処理を新規 SSOT `src/backends/c/160d_c_native_ext.scm` へ分離する。
   - `src/backends/c/160d_c_native_ext.scm` を `BACKEND_C_PASSES` と [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) に追加し、`WASM_CODEGEN_PREVIEW_SRCS` からのみフィルタ除外してスタブ化する。

2. **Phase 2: AArch64 / x86-64 ネイティブ専用経路分離**
   - [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm) から `%osal-*`・NEON SIMD・`-fPIC`・ELF TLS・Mode 2 共有ランタイム降格を `src/backends/aarch64/150d_aarch64_native_ext.scm` へ分離する。
   - [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) から `%osal-*`・AVX2/SIMD・`-fPIC`・ELF TLS・Mode 2 降格を `src/backends/x86_64/140f_x86_native_ext.scm` へ分離する。
   - 両モジュールを CLI の `BACKEND_AARCH64_PASSES` / `BACKEND_X86_CODEGEN_PASSES` ＆ [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) に維持し、`WASM_CODEGEN_PREVIEW_SRCS` からのみ除外して同アリティの Fail-Closed スタブを追加する。
   - 上記で目標サイズ **`<= 7,340,032 B`（`<= 7.00 MiB`、余裕 `>= 512 KiB`）** に届かない場合のみ、[141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm) の非プレビュー GC モード（`copy`/`mark`/`stress`/MT-STW-GC）を `src/backends/x86_64/141b_backend_x86_gc_extra.scm` へ分離する。

3. **Phase 3: `site/playground-assets/*` 再同期 ＆ ドリフト／余裕検知ガード**
   - [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh) を実行して全 8 Wasm バイナリ、`.wat` / `.lir.txt`、および [manifest.json](../../../../site/playground-assets/manifest.json) を再同期する。
   - [test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh) Group 1 に以下を追加する:
     - 正確な余白（`MAX_BYTES - bytes`）のログ出力。
     - 任意環境変数 `MIN_HEADROOM_BYTES` による余白下限アサーション。
     - `CHECK_SITE_SYNC=1` 指定時の `cmp -s` バイト完全一致チェック（対 `site/playground-assets/proteus-codegen-preview.wasm`）。

4. **Phase 4: 回帰検証**
   - `python3 scripts/verify_wasm_stubs_parity.py`、`test_proteus_codegen_preview_wasm_e2e`、`test_c_backend_multi_os_osal`、`test_aarch64_parity`、`test_native_obj_export_mode2`、`test_backend_dce_ratchet`、`test_backend_5way_diff`、`test_playground_site_e2e` および最終フル品質ゲートを実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `build/proteus-codegen-preview.wasm` が **`<= 7,340,032 B`（`<= 7.00 MiB`、`7.50 MiB` 上限に対し余白 `>= 512 KiB`）** かつ `imports == 4` であること
- [x] `MAX_BYTES`（`7,864,320 B`）を一切変更せずに `MIN_HEADROOM_BYTES=524288 CHECK_SITE_SYNC=1` 付きで `test_proteus_codegen_preview_wasm_e2e` が 100% PASS すること
- [x] `site/playground-assets/*`（全 Wasm / `.wat` / `.lir.txt` / `manifest.json`）が最新ビルドと `cmp -s` バイト完全一致で同期済みであること
- [x] `python3 scripts/verify_wasm_stubs_parity.py` が 100% PASS すること
- [x] CLI フルバックエンド回帰（`test_c_backend_multi_os_osal` / `test_aarch64_parity` / `test_native_obj_export_mode2` / `test_backend_5way_diff` / `test_backend_dce_ratchet`）および `test_playground_site_e2e` が 100% PASS すること
- [x] `./bootstrap.sh`（`stage2 == stage3`）、`make -j4 jit cng vm`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff` 0 diff）、`make test_verify_regression` がすべて 100% PASS すること


---

## 7. 実測結果 / Verification Results (2026-12-30)

### 分離モジュール（SSOT・同一コンパイル単位維持）
- [180e_scheme_lib_c_facade.scm](../../../../src/backends/scheme/180e_scheme_lib_c_facade.scm)（`37,677 B` / `599` 行）← [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)
- [160d_c_native_ext.scm](../../../../src/backends/c/160d_c_native_ext.scm)（`73,732 B` / `663` 行）← [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) ＋ [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)
- [140f_x86_native_ext.scm](../../../../src/backends/x86_64/140f_x86_native_ext.scm)（`58,917 B` / `1,138` 行）← [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)
- [150d_aarch64_native_ext.scm](../../../../src/backends/aarch64/150d_aarch64_native_ext.scm)（`41,732 B` / `851` 行）← [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)
  - 備考: `150b_aarch64_emit.scm` から参照される `arm-security-error` / `arm-str-has-nul?` の 2 関数は `150a_aarch64_isel.scm` に維持。`141_backend_x86_gc.scm` の追加分離は不要。

### `proteus-codegen-preview.wasm` サイズ実測（`MAX_BYTES = 7,864,320 B` 非緩和）
| 指標 | 改修前 (`#1407` 直後) | 改修後 (`#1408`) | 差分 |
|---|---:|---:|---:|
| 総サイズ | `7,856,574 B` (`7.49 MiB`) | **`7,255,832 B` (`6.92 MiB`)** | **`-600,742 B` (`-586.7 KiB`)** |
| 関数数 | `1,818` | **`1,771`** | **`-47`** |
| Code セクション | — | `6,633,101 B` | — |
| Data セクション | — | `615,698 B` | — |
| `imports` | `4` | **`4`** | `0` |
| `7.50 MiB` 上限余白 | `+7,746 B` (`+7.6 KiB`) | **`+608,488 B` (`+594.2 KiB`)** | **`+600,742 B`** |

### ブートストラップ・アセット同期・品質ゲート結果
- `./bootstrap.sh`（3-stage `stage2 == stage3` ビット完全一致）: PASS — `bin/proteus-boot` `15,013,912 B`、SHA-256 `d495239b2945b810231a7c1bdd2a0c4160a8abde54ebb2539ed2998f2eea5f2e`
- `make -j4 jit cng vm` ＋ `scripts/build_playground_assets.sh` ＋ `verify_public_claims.py --sync`: PASS（全 5 大型 Wasm バイナリ `cmp -s` バイト完全一致）
- `python3 scripts/verify_wasm_stubs_parity.py`: PASS（`29` / `52` / `7` + `11`）
- `MIN_HEADROOM_BYTES=524288 CHECK_SITE_SYNC=1 bash tests/backend/test_proteus_codegen_preview_wasm_e2e.sh`: PASS（全 7 グループ / 全 6 ターゲット）
- `bash tests/backend/test_playground_site_e2e.sh`: PASS（4/4）
- `make test_backend_dce_ratchet`: PASS（24 matrix + 5 preview + 13 semantic + 5 self-test）
- `make test_c_backend_multi_os_osal`: PASS（11/11）
- `make test_aarch64_parity`: PASS（20/20: `-fPIC` GOT/TLSDESC, computed goto, NEON 128-bit SIMD, peephole/DAG, CWE-125）
- `make test_native_obj_export_mode2`: PASS（x86-64 / AArch64）
- `make test_scheme_backend_s15`: PASS
- `make test_backend_5way_diff`: PASS（27/27 + 5/5）
- `bash .githooks/pre-commit`: PASS（`lint_sexpr` 763 ファイル、`verify_zero_gauche`、`verify_r7rs_traceability` 202 `.sld`、`verify_module_headers`、`verify_public_claims`、`verify_markdown_links` 126 ファイル、`verify_pages_site`）
- `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff: 0 diff lines`）
- `make test_verify_regression`: PASS（73/73）
