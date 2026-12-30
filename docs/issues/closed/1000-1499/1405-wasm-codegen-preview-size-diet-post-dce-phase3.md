---
ID: 1405
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] `proteus-codegen-preview.wasm` サイズダイエット（DCE Phase 3 / x87 `f80` 導入後の `7.5 MiB` 予算回復）＆ `site/playground-assets` 再同期 (ID: 1405)

## 1. 概要 / Summary

[Issue #1324](./1324-fix-playground-wasm-vm-exit-unreachable-on-c99-scheme-tier1.md)（`44546ae`）時点の `site/playground-assets/proteus-codegen-preview.wasm` は **`7,531,813 B`（`7.18 MiB`）**（Code `6,968,659 B` [92.5%], Data `556,650 B` [7.4%]）であったが、その後の拡張（`#1349`–`#1354`, `#1386`, `#1402`–`#1404`）により、着手前の `build/proteus-codegen-preview.wasm` は **`8,552,949 B`（`8.16 MiB`）**（Code `7,938,544 B` [92.8%], Data `607,386 B` [7.1%]）となり、[test_proteus_codegen_preview_wasm_e2e.sh](../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh) の予算上限 **`MAX_BYTES = 7,864,320 B`（`7.50 MiB`）を `+688,629 B`（`+672.5 KiB`）超過**していた。

本 Issue では `MAX_BYTES`（`7.50 MiB`）を**一切緩和せず**、Wasm32 コード生成の構造最適化（Stackifier 改善・局所命令融合 Peephole）とモジュール衛生管理により **`7,453,374 B`（`7.11 MiB`、`-1,099,575 B` / 上限に対し `+401.3 KiB` の余白）** へ回復し、`site/playground-assets/` 全アセットを再同期した。副次効果として主要 5 Wasm バイナリ合計で **`-3,446,222 B`（`-3.29 MiB`）** を削減し、同時に `#1351` 以降顕在化していた `proteus-compiler.wasm` の未束縛シンボル `backend-dce-output?` を SSOT 移設で恒久修正した（前例：[Issue #1303](./1303-wasm-codegen-preview-size-diet-and-site-resync.md)）。

---

## 2. トレーサビリティ / Traceability

- 関連 Issue:
  - [Issue #1303 (`proteus-codegen-preview.wasm` サイズダイエット前例)](./1303-wasm-codegen-preview-size-diet-and-site-resync.md)
  - [Issue #1324 (`proteus-codegen-preview.wasm` `7,531,813 B` ベースライン)](./1324-fix-playground-wasm-vm-exit-unreachable-on-c99-scheme-tier1.md)
  - [Issue #1402 (DCE Phase D1: `lir_op_meta.scm` SSOT)](./1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep.md)
  - [Issue #1403 (DCE Phase D2: `ProgramFacts` 統合＆宣言的依存グラフ)](./1403-dce-d2-unified-program-facts-and-declarative-runtime-dep-graph.md)
  - [Issue #1404 (DCE Phase D3: 宣言的 CFG/DSE 書換え規則＆健全性検証)](./1404-dce-d3-declarative-cfg-dse-rewrite-rules-and-soundness-verification.md)
- 設計文書:
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
- 対象テスト・スクリプト:
  - [test_proteus_codegen_preview_wasm_e2e.sh](../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)
  - [test_wasm_pipeline_parity_e2e.sh](../../../tests/backend/test_wasm_pipeline_parity_e2e.sh)
  - [test_parallel_move_resolver.scm](../../../tests/lir/test_parallel_move_resolver.scm)
  - [build_playground_assets.sh](../../../scripts/build_playground_assets.sh)
  - [verify_wasm_stubs_parity.py](../../../scripts/verify_wasm_stubs_parity.py)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants

- `imports=4`（`proteus_host_write`, `proteus_host_read`, `proteus_host_clock_ns`, `proteus_host_io`）、ゼロホスト FS アクセス、CWE-20 ヘッダ検証、CWE-400 各種上限を維持。
- `*wasm-gc-headroom-bytes* = 1,048,576 B`（`1 MiB`）の下で直列静的確保の GC Precheck 統合上限を `4,096 B`（`1/256`）に制限し、呼出し・動的確保・`%raise`・`%syscall`・`%inline-asm`・非一致 `%hp` 書込で予算を即時リセット（CWE-787 安全性を維持）。
- 2 階層チャンク化 `br_table`（チャンクサイズ `64`）により、`n <= 4,096` ブロックでの最大制御ネスト深さを `<= 132` に抑え、V8 のネスト上限（`1,000`）に対して十分な余白を確保。
- `MAX_BYTES`（`7.50 MiB`）未変更、`check_scheme_no_diff`（`0 diff`）、`verify_wasm_stubs_parity.py` 100% PASS。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [170a_wasm_stackifier.scm](../../../src/backends/wasm/170a_wasm_stackifier.scm)（GC Precheck 統合、2 階層チャンク化 `br_table`、フォールスルー跳躍省略、局所命令融合 Peephole A–D）
- [x] [lir_parallel_move.scm](../../../src/lir/lir_parallel_move.scm)（3 つの巨大 `(case ...)` テーブルの定数リスト／連想リスト圧縮）
- [x] [nanopass_meta.scm](../../../src/core/nanopass_meta.scm) → 新規 [lir_inline_asm.scm](../../../src/lir/lir_inline_asm.scm) への分離、`lir-inst-terminates-block?` の [lir_program_accessors.scm](../../../src/lir/lir_program_accessors.scm) への移設
- [x] [backend_driver.scm](../../../src/backends/common/backend_driver.scm) / [135_lir_dce.scm](../../../src/lir/135_lir_dce.scm)（`*backend-dce-output*` / `backend-dce-output?` / `set-backend-dce-output!` の SSOT 移設）
- [x] [sources.mk](../../../mk/sources.mk) / [compiler_entry.scm](../../../src/driver/entries/compiler_entry.scm) / [test_c99.mk](../../../mk/test_c99.mk)
- [x] [test_wasm_pipeline_parity_e2e.sh](../../../tests/backend/test_wasm_pipeline_parity_e2e.sh)（`#1311`/`#1349` 実績に合わせた `wasm_compiler_stubs.scm` 上限同期: `<= 58` 行 / `<= 31` 定義）
- [x] `site/playground-assets/`（全 8 Wasm アセット & `manifest.json` 再同期） <!-- link-audit-ignore -->

---

## 5. 実装内容 / Implementation Summary

Branch: `feat/1405-wasm-codegen-preview-size-diet-post-dce-phase3`

1. **Phase 1a/1b: Stackifier 最適化（[170a_wasm_stackifier.scm](../../../src/backends/wasm/170a_wasm_stackifier.scm)）**
   - ブロック内直列静的確保の GC Precheck 統合（`4,096 B` 予算、`%wasm-inst-invalidates-gc-budget?` で即時リセット）。
   - `n > 64` 時の二分木ディスパッチ（`474,081 B`）をチャンクサイズ `64` の 2 階層チャンク化 `br_table`（`M > 64` 時のみチャンク二分木フォールバック）へ置換し、`%wasm-strip-fallthrough-jump` による `end` 抜けフォールスルー 0 B 化を実装。
2. **Phase 2: 並列ムーブ登録テーブル圧縮（[lir_parallel_move.scm](../../../src/lir/lir_parallel_move.scm)）**
   - `lir-pmov-phys-reg-sym?` / `lir-pmov-canon-exact-reg` / `lir-pmov-canon-gpr-family` の巨大 `(case ...)` を定数リスト／連想リスト（`memq` / `assq`）へ置換。
   - Phase 1a/1b + Phase 2 合計で `8,552,949 B` → **`7,768,757 B`**（`-784,192 B` / `-765.8 KiB`）。
3. **Phase 1c: Wasm32 局所命令融合 Peephole A–D（[170a_wasm_stackifier.scm](../../../src/backends/wasm/170a_wasm_stackifier.scm)）**
   - **Peephole A**: 静的 `%hp` アロケーション 3 命令列（`%mov dst %hp; %add dst tag; %add %hp aligned`）の直接発光。
   - **Peephole B**: 同一レジスタ連続ロードチェーン（`%load r b1 o1; %load r r o2; ...`）のスタック直接連鎖。
   - **Peephole C**: 同一レジスタ `%mov`/`%load` + ALU 二項演算のスタック直接融合。
   - **Peephole D**: 4 命令先読みによる死レジスタコピー伝搬（自己移動は 0 B 化）。
   - 動的 GC Precheck（`%wasm-match-dynamic-hp-alloc`）は Peephole B/C/D より高優先度で実行し安全性を保持。
   - Phase 1c 単独で `7,768,757 B` → **`7,453,374 B`**（**`-315,383 B` / `-308.0 KiB`**）。
4. **Phase 3: モジュール衛生管理 ＆ `proteus-compiler.wasm` ビルド修正**
   - [nanopass_meta.scm](../../../src/core/nanopass_meta.scm) の `lir-reg-aliases?` / `inline-asm-*` を新規 [lir_inline_asm.scm](../../../src/lir/lir_inline_asm.scm) へ、`lir-inst-terminates-block?` を [lir_program_accessors.scm](../../../src/lir/lir_program_accessors.scm) へ分離。
   - ※ `nanopass_meta.scm` 本体は `WASM_CODEGEN_PREVIEW_SRCS` 内の `define-language` / `define-pass` マクロ展開（`desugar-*`, `free-vars-acc` 等）が実行時呼出しを生成するため維持。
   - `170_backend_wasm.scm` が参照する `*backend-dce-output*` / `backend-dce-output?` / `set-backend-dce-output!` を [135_lir_dce.scm](../../../src/lir/135_lir_dce.scm) から [backend_driver.scm](../../../src/backends/common/backend_driver.scm) へ SSOT 移設し、`proteus-compiler.wasm` ビルドの未束縛シンボル（`#1351` 起因）をスタブ追加ゼロで恒久修正。
   - [test_wasm_pipeline_parity_e2e.sh](../../../tests/backend/test_wasm_pipeline_parity_e2e.sh) の `wasm_compiler_stubs.scm` 上限を `#1311`/`#1349` 実績（`55` 行 / `31` 定義）に同期。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `build/proteus-codegen-preview.wasm` が **`7,549,747 B`（`7.20 MiB`）以下**（実測 **`7,453,374 B` / `7.11 MiB`**、上限 `7.50 MiB` に対し **`+401.3 KiB` の余白**）かつ `imports=4` であること
- [x] `MAX_BYTES`（`7.5 MiB`）を一切変更せずに `make test_proteus_codegen_preview_wasm_e2e`（全 7 グループ）が 100% PASS すること
- [x] 全 Wasm・サイト・DCE・回帰テストが 100% PASS すること（下記 §7）
- [x] `site/playground-assets/` の全 Wasm アセットと `manifest.json` が最新ビルドと `cmp -s` バイト完全一致で同期済みであること
- [x] `./bootstrap.sh`（`stage2 == stage3` ビット完全一致）、`make -j4 jit cng vm`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff` 0 diff）、`make test_verify_regression` が 100% PASS すること

---

## 7. 実測結果 / Measured Results

| アーティファクト | 変更前 (`build/` / 旧 `site/`) | 変更後 | 差分 | 備考 |
|---|---:|---:|---:|---|
| `proteus-codegen-preview.wasm` | `8,552,949 B` (`build/`, site `7,531,813 B`) | **`7,453,374 B` (`7.11 MiB`)** | **`-1,099,575 B` (`-12.86%`)** | 上限 `7.50 MiB` に対し **`+401.3 KiB`** 余白 / `imports=4` / `[SYNC OK]` |
| `proteus-compiler.wasm` | `9,316,735 B` (`8.89 MiB`) | **`8,598,323 B` (`8.20 MiB`)** | **`-718,412 B` (`-7.71%`)** | `imports=4` / `[SYNC OK]` |
| `proteus-vm.wasm` | `7,451,527 B` (`7.11 MiB`) | **`6,559,572 B` (`6.26 MiB`)** | **`-891,955 B` (`-11.97%`)** | `imports=4` / `[SYNC OK]` |
| `proteus-net-vm.wasm` | `4,372,728 B` (`4.17 MiB`) | **`3,893,444 B` (`3.71 MiB`)** | **`-479,284 B` (`-10.96%`)** | `imports=4` / `[SYNC OK]` |
| `proteus-cc.wasm` | `6,355,623 B` (`6.06 MiB`) | **`6,098,627 B` (`5.82 MiB`)** | **`-256,996 B` (`-4.04%`)** | `imports=4` / `[SYNC OK]` |
| `rules_eval.wasm` | `81,469 B` | **`76,892 B`** | **`-4,577 B` (`-5.62%`)** | 同期済み |
| `mini_rules.wasm` | `7,006 B` | `7,066 B` | `+60 B` | `imports=4` / 同期済み |
| `discount_rules.wasm` | `5,578 B` | **`5,562 B`** | `-16 B` | `imports=0` / 同期済み |
| `bin/proteus-boot` | `14,331,240 B` | `14,360,032 B` | `+28,792 B` | SHA-256 `9eb7c7a92acf7652b10a1d73fb46817f4ee7a6a8aaff9f53e7808857193e1593` |

### 検証ゲート結果
- `./bootstrap.sh`: **PASS**（全 14 モジュール・`proteus_kernel_stdlib`・`stage2 == stage3` ビット完全一致、Stage 0a/0b/0c PASS）
- `bash .githooks/pre-commit`: **PASS**（Zero Gauche、`lint_sexpr` 755 ファイル、`verify_module_headers`、`test_verify_module_headers` 17/17、`test_r7rs_traceability` 202 `.sld` + 86 `.scm`、`verify_wasm_stubs_parity` 29/39/7/11、`verify_public_claims`、`verify_markdown_links` 132 files / 0 errors、`verify_pages_site`、残留 `ulisp` 0 件）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff**, 全 Tier 2/3 PASS）
- `test_proteus_codegen_preview_wasm_e2e`: **PASS**（全 7/7 グループ）
- `test_proteus_compiler_wasm_e2e`: **PASS**（全 12/12 グループ）
- `test_proteus_cc_wasm_e2e`: **PASS**（全 6/6 グループ）
- `test_proteus_vm_wasm_e2e`: **PASS**（全 13/13 グループ）
- `test_proteus_net_vm_wasm_e2e`: **PASS**
- `test_wasm_native_e2e` / `test_wasm_js_e2e`: **PASS**（全 4/4 + 4/4 グループ）
- `test_wasm_pipeline_parity_e2e`: **PASS**（全 4/4 グループ、`hof compile budget: 434.10 ms < 750 ms`）
- `test_playground_site_e2e`: **PASS**（全 4/4 グループ、HTTP 200 全 25 アセット）
- `test_backend_dce_ratchet`: **PASS**（24/24 マトリクス + 5/5 preview + 13/13 意味等価 + 5/5 セルフテスト）
- `test_parallel_move_resolver`: **PASS**（50/50）
- `test_verify_regression`: **PASS**（73/73）
