---
ID: 1309
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] バックエンド出力デッドコード除去（--dce-output）Phase 2: C99 ランタイムヘッダ（160a）および x86-64 / AArch64 アセンブリスタブ（140e/150c）の細粒度 Tree-Shaking 横展開 (ID: 1309)

## 1. 概要 / Summary
[Issue #1308](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)（Phase 1）の後続として、`--dce-output` における細粒度ランタイム補助関数／スタブの依存グラフ Tree-Shaking を以下 3 バックエンドへ横展開する。

- **Portable C99 バックエンド**: [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm)（557 行）
- **x86-64 アセンブリバックエンド**: [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（460 行）
- **AArch64 アセンブリバックエンド**: [150c_aarch64_runtime_stubs.scm](../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm)（177 行）

これにより、C99 出力の可読性向上・`-O0`/組込み向け C 配布サイズ削減・GCC/Clang フロントエンドコンパイル時間短縮、および x86-64 / AArch64 `.s` の目視監査性向上と Playground コード生成プレビュー（256 KiB 上限）における未使用スタブ占有の解消を図る。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1308 (Phase 1: 共通 LIR 到達可能性 DCE ＆ R7RS Scheme ランタイム Tree-Shaking)](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1274 (Portable C バックエンド 4 分割)](./closed/1000-1499/1274-backend-b2-modularize-portable-c-backend-meta-clauses-and-ubsan-diff.md)
  - [Issue #1275 (AArch64 L_asm 5 分割パイプライン化)](./closed/1000-1499/1275-backend-b3-aarch64-structured-l-asm-pipeline-c99-opcodes-and-peephole.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [160a_c_runtime_header.scm](../../src/backends/c/160a_c_runtime_header.scm)
- [ ] [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
- [ ] [140_backend_x86_64.scm](../../src/backends/x86_64/140_backend_x86_64.scm)
- [ ] [150c_aarch64_runtime_stubs.scm](../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm)
- [ ] [150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm)
- [ ] [wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1309-backend-output-dce-phase2-c99-and-asm`

> （`polish-issue` フェーズで詳細化予定）

1. `160a_c_runtime_header.scm` を依存関係インデックス付きの細粒度ヘルパー／マクロ表へ整理し、`--dce-output` 有効時に `160_backend_c.scm` が実際に推移参照される C ヘルパーのみを出力するようにする（Wasm-via-C 隔離・`-Werror`・UBSan クリーンを維持）。
2. `140e_x86_runtime_stubs.scm` および `150c_aarch64_runtime_stubs.scm` をシンボルインデックス付きのスタブ依存表へ整理し、`--dce-output` 有効時に生成命令／リロケーションから参照されるスタブのみを `.s` へ出力する（間接参照・GC フック・ランタイムフックは Fail-Closed 保持）。
3. `wasm_codegen_preview_main.scm` で `c` / `x86_64` / `aarch64` ターゲットに対する `--dce-output` 連携を有効化し、Playground プレビュー出力サイズの削減を確認する。
4. `--dce-output` ON vs OFF の差動テスト（`test_c`, `UBSAN=1`, `test_aarch64`, `test_backend_5way_diff`, Playground E2E）および Fail-Closed 負例テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--dce-output` OFF 時に `make check_scheme_no_diff` が 0 diff であること
- [ ] `--target=c` / `x86_64` / `aarch64` で `--dce-output` 有効時の出力サイズ（`.c` / `.s`）が大幅に削減され、コンパイル・リンク・実行結果（`-Werror`・UBSan・`qemu-aarch64`・5-way diff を含む）が 100% 一致すること
- [ ] `--module-mode` / `-c`・GC フック・間接参照に対する Fail-Closed 負例テストが PASS すること
- [ ] `proteus-codegen-preview.wasm`（7.50 MiB 未満）・`./bootstrap.sh`（`stage2 == stage3`）・`verify_zero_gauche`/`lint_sexpr` が PASS すること
