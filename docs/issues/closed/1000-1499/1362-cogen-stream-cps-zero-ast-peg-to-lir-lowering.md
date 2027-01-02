---
ID: 1362
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Direct Cogen ストリーム / CPS 直結パース＆降格（PEG セマンティックアクション→Later 辞書直結による中間 AST 割付ゼロ化） (ID: 1362)

## 1. 概要 / Summary
現行の Direct Cogen ワークベンチ経路（[cogen.scm](../../../../src/workbench/cogen.scm) / [workbench_impl.scm](../../../../lib/proteus/workbench/workbench_impl.scm)）は、`%cogen-host-parse-guest-ex`（または合成 `<dsl>c` 内の `%cg-parse-guest`）でゲスト AST 木をヒープ上に構築してから、`%cogen-host-specialize` / `cogen-lower-ast` を走らせる 2 段階構成になっていた。大規模な DSL ソースを入力した場合、中間 AST の大量割付と GC 負荷がコンパイル速度・メモリ消費のボトルネックとなる。

本 Issue では、[DSN-33-22](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md) §3.3 の設計を Direct Cogen 生成物と `(proteus workbench)` ライブラリへ本接続し、二重 CPS（`(lambda (ctx pos sk fk) ...)`）で動作する PEG ランタイム（[runtime.scm](../../../../src/peg/runtime.scm)）にトランザクション巻き戻しフック付き LIR ストリームシンクを直結することで、構文一致と同時に畳み込み・LIR 生成を行い、中間 AST ヒープ割付を完全消去した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-22 言語ワークベンチ・インタプリタ生成アーキテクチャ](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)（§3.3）
  - [runtime.scm](../../../../src/peg/runtime.scm)（Double CPS PEG エンジン）
  - [test_workbench_cogen.scm](../../../../tests/workbench/test_workbench_cogen.scm)
  - [Issue #1134 (Zero-Gauche Direct Cogen & Workbench Library)](./1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
- 連携 Issue:
  - [Issue #1363 (PSDS フィールド粒度 BTA ＆ Fast/Opt コンパイルプロファイル)](../../1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [runtime.scm](../../../../src/peg/runtime.scm)
- [x] [frame.scm](../../../../src/workbench/frame.scm)
- [x] [cogen.scm](../../../../src/workbench/cogen.scm)
- [x] [workbench_impl.scm](../../../../lib/proteus/workbench/workbench_impl.scm)
- [x] [workbench.sld](../../../../lib/proteus/workbench.sld)
- [x] [stage_impl.scm](../../../../lib/proteus/workbench/stage_impl.scm)
- [x] [stage.sld](../../../../lib/proteus/workbench/stage.sld)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm)（合成 CLI コンパイル時に顕在化した既存バケット不整合 256/255 → 512/511 修正）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [test_proteus_workbench_libs.scm](../../../../tests/workbench/test_proteus_workbench_libs.scm)
- [x] [test_cogen_stream_cps_lowering.scm](../../../../tests/workbench/test_cogen_stream_cps_lowering.scm)（新規）

---

## 4. セキュリティ・脅威モデルと設計制約 / Security & Constraints
- **CWE-400（無制限バックトラック／LIR 出力肥大化 DoS）**:
  - トランザクション LIR ストリームシンクに操作数上限（`*cogen-stream-max-ops* = 65536`）、ロールバック回数上限（`*cogen-stream-max-rollbacks* = 100000`）、およびパーサ／特化器の再帰深度上限（`*cogen-max-recursion-depth* = 500`）を設定し、超過時は Fail-Closed で停止する。
- **バックトラック時の副作用隔離（選択 `/`・反復・先読み `&` / `!`）**:
  - 選択演算子（`peg:alt-list`）・省略（`peg:opt`）・反復（`peg:star`）の失敗分岐（`fk`）時に、暫定出力した LIR 命令と暫定確保した GFD / フィールドスロットを必ずマーク位置まで巻き戻す。
  - 肯定・否定先読み（`peg:and` / `peg:not`）では成功・失敗いずれの場合も先読み評価後に必ず巻き戻し、LIR 命令やスロットのリークをゼロに保証する。
- **Wasm Preview 予算 ＆ ゼロ埋込不変条件**:
  - `proteus-codegen-preview.wasm`: `7,653,398 B`（`7.30 MiB < 7.5 MiB`, 余白 `+210,922 B / 206.0 KiB`）。
  - `(proteus workbench)` のゼロ埋込・ホットリロード可能（`nm bin/proteus=0, bin/proteus-vm=0`）を維持。
- **セルフホスト Scheme 規約 ＆ 回帰不変性**:
  - `lint_sexpr` 準拠（`817` ファイル PASS）、`verify_module_headers`（0 errors）、`verify_zero_gauche` PASS、`check_scheme_no_diff`（0 diff）を厳守。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1362-cogen-stream-cps-zero-ast-lowering`

1. [runtime.scm](../../../../src/peg/runtime.scm): `<parse-context>` へオプションスロット `tx-hooks`（既定 `#f`、ゼロオーバーヘッド）を追加し、`parse-ctx-tx-mark` / `parse-ctx-tx-rewind!`、`peg:alt-list` / `peg:opt` / `peg:star` / `peg:and` / `peg:not` の巻き戻し、`peg:tx-action`、および `tx-hooks` 有効時の `peg:rule` / `peg:rule-simple` メモバイパスを実装。
2. [frame.scm](../../../../src/workbench/frame.scm): 暫定スロットと `escape-mask` を安全に切り戻す `gfd-truncate-slots!` を追加。
3. [cogen.scm](../../../../src/workbench/cogen.scm) / [driver.scm](../../../../src/driver/driver.scm) / [module_header.scm](../../../../src/core/module_header.scm):
   - `<lir-stream-sink>`（`make-lir-stream-sink` / `lir-stream-emit!` / `lir-stream-mark` / `lir-stream-rewind!` / `lir-stream-finalize` / `lir-stream-stats` / `lir-stream-make-tx-hooks`）を実装（CWE-400 上限 Fail-Closed）。
   - 1 パス・ゼロトークン・ゼロ AST 特化／降格器（`%cogen-stream-specialize-guest`、`cogen-stream-lower-infix`、`derive-cogen-compiler 'stream-cps`）および `--stream-cps` / `--no-stream-cps` CLI フラグを配線（Proteus リーダ互換のため `#\nul` → `#\null` を統一）。
   - `synthesize-compiler-cli-source` へ `%cg-stream-parse-and-specialize` と `--stream-cps` / `--no-stream-cps` を追加。
4. [stage_impl.scm](../../../../lib/proteus/workbench/stage_impl.scm) / [workbench_impl.scm](../../../../lib/proteus/workbench/workbench_impl.scm): 純粋 R7RS `make-stage-stream-sink` / `stage-stream-*` と `wb-stream-specialize`（三項条件 `0` 偽値パリティ対応）を実装し、[stage.sld](../../../../lib/proteus/workbench/stage.sld) / [workbench.sld](../../../../lib/proteus/workbench.sld) から公開。
5. [133c1_regalloc_liveness.scm](../../../../src/lir/133c1_regalloc_liveness.scm): 合成 `<dsl>c` コンパイルで顕在化した `lbl-blk-ht`（256 バケット / マスク 255 vs `%lir-ra-lbl-lookup` マスク 511）の既存バグを 512 / 511 へ修正。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Stream / CPS 直結モードで中間 AST ノード割付ゼロ（`ast-allocs == 0`）のまま PEG 入力から直接 LIR 命令列が生成されること
- [x] PEG 選択演算子 `/` のバックトラックおよび `&` / `!` 先読み発生時に未確定 LIR 命令・暫定スロットが完全に巻き戻され、2 段階 AST 経路と生成 LIR・実行結果が 100% 一致すること
- [x] `DualSourceSpan` の行・列・評価器ファイル情報が欠落なく伝播すること
- [x] CWE-400 上限（`*cogen-stream-max-ops*` / `*cogen-stream-max-rollbacks*` / `*cogen-max-recursion-depth*`）超過時に Fail-Closed で停止すること
- [x] 大規模 DSL 入力（400 項ヘッドトゥヘッド・1000 項 $O(1)$ スタック深度成功）で 2 段階 AST 経路に対するゼロ AST 割付と深度耐性が確認できること
- [x] `proteus-codegen-preview.wasm` が `< 7.5 MiB`（`7.30 MiB`, 余白 `206.0 KiB`）に収まり、`(proteus workbench)` のゼロ埋込・ホットリロードが維持されること
- [x] 全品質ゲート PASS（下記検証サマリ参照）

---

## 7. 検証サマリ / Verification Summary
- **`make test_cogen_stream_cps_lowering`**: 全 6 グループ PASS（Group 1–5 ゼロリーク/パリティ/DualSourceSpan/CWE-400、Group 6 400 項 ×5 `2-stage=1000 us` / `stream-cps=1000 us` 1ms 粒度一致・1000 項左結合を $O(1)$ スタック深度・`ast-allocs=0` で成功）
- **`make test_workbench_cogen`**: PASS（`--stream-cps` == `--no-stream-cps`、ELF64 `test_calc_compiler_cli` / `test_compiler_opt_cli` 出力 `42`）
- **`make test_proteus_workbench_libs`**: PASS（5 実行モード + AOT ELF + zero-embed `nm=0` + hot-reload）
- **`make test_peg_self_hosting`**: PASS（Stage 1 == Stage 2 不動点 `35,821 B`, 17/17 文法一致）
- **`make test_mini_rules_e2e`**: PASS（全 6 グループ, Stream/CPS ゼロ AST 降格有効）
- **`make test_proteus_codegen_preview_wasm_e2e`**: PASS（全 8 グループ, `7,653,398 B` / `7.30 MiB < 7.5 MiB`, 余白 `+210,922 B`）
- **3 段階 `./bootstrap.sh`**: PASS（Stage 0a `0 violations`, 0b PASS, 0c `83/83`, 全 18 モジュール + `proteus_kernel_stdlib` + ELF `stage2 == stage3` SHA-256 `e7abcf7f52f1a2cc2743dbfd5c0af89e7e395990d69ca1a92a4e32a85602c793`, `16,111,432 B`）
- **`SKIP_STATIC_GATES=1 make test_fast`**: PASS（`check_scheme_no_diff`: 0 diff）
- **`make test_verify_regression`**: PASS（`73/73`）
- **`make sync_public_claims` / `make verify_public_claims`**: PASS
- **`bash .githooks/pre-commit`**: PASS（コミット直前のクリーン #1362 ステージで確認）
