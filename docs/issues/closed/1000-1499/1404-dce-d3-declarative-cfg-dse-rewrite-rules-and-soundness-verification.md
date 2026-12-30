---
ID: 1404
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] DCE 次世代基盤 Phase D3: CFG 簡約・局所 DSE・スローパス剪定の宣言的パターン書換えルール化 ＆ Peephole / Axiom 健全性検証接続 (ID: 1404)

## 1. 概要 / Summary
[DSN-33-15](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md) §6 で定義した「3 層複合 DCE アーキテクチャ」の第 3 層（Layer 3）として、[135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)（Phase A0 定数・区間・タグ分岐畳み込み／オーバーフロー畳み込み、Phase A1b B1〜B4 CFG 簡約、Phase A1c オーバーフロー降格・死局所スタックストア除去・死純粋命令除去）および [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) の局所／CFG 書換え規則を、検査可能な宣言的ルール表へ抽出した。

抽出した全 20 ルールを [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)（[DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)）および Axiom 64-bit BV + LRAT 証明器 `verify-all-registered-peephole-rules-axiom`（[DSN-33-46](../../../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)）へ接続し、**未検証ルール 0 件・不健全反例 0 件**を機械的に保証した。

### Wasm スリム互換アーキテクチャ
- [mk/sources.mk](../../../../mk/sources.mk) の `WASM_CODEGEN_PREVIEW_SRCS`（332 行目）は `src/lir/135_lir_dce.scm` を**同梱**する一方、`lir_semantics.scm`・`nanopass.scm`・`peephole_exhaustive_verifier.scm` を**除外**している（302 行目）。
- そのため、`135_lir_dce.scm` / `133a_lir_window_dse.scm` に置く宣言的ルール表と実行トグル（`all-lir-dce-rewrite-rules`, `all-lir-window-dse-rules`, `lir-dce-rule-enabled?`, `set-lir-dce-disabled-rules!`）は**軽量・ゼロマクロ・純データ表**として実装し、`W=4/W=8` 網羅検証・Axiom BV64+LRAT 証明・CFG/DSE 契約検証は [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm) 側へ配置した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)（§2, §6.2 Layer 3, §6.3 Phase D3）
  - [DSN-33-12 階層型最適化パイプライン設計書](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-42 LIR 実行可能意味論・参照 VM（`<lir-vm>`）＆ 翻訳検証（TV）設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-46 Axiom 形式検証カーネル・宣言的証明 DSL ＆ 翻訳検証（equiv / Superopt）設計書](../../../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1349 (定数・範囲スローパス除去)](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md), [Issue #1350 (CFG 簡約)](./1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md), [Issue #1354 (不動点反復 DCE)](./1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md), [Issue #1355 (全 5 バックエンド出力ラチェット)](./1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
- 前提 Issue:
  - [Issue #1402 (DCE Phase D1: `lir_op_meta.scm` SSOT ＆ Mark-and-Sweep 統一)](./1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep.md)
  - [Issue #1403 (DCE Phase D2: 統一 `ProgramFacts` ＆ 依存グラフ)](./1403-dce-d2-unified-program-facts-and-declarative-runtime-dep-graph.md)
- 連携 Issue:
  - [Issue #1396 (工学的第3二村射影・中下位 LIR Picopass 全面展開)](../../1396-engineering-third-futamura-picopass-synthesis-for-lir-and-backends.md)
  - [Issue #1346 (Axiom PCO / Peephole 網羅 LRAT 検証接続)](../../1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)
  - [Issue #1405 (`proteus-codegen-preview.wasm` `7.5 MiB` 予算回復ダイエット)](../../1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security, Threat Model & Constraints
- **CWE-704 / CWE-758（変換健全性 ＆ Fail-Closed 保護）**:
  - オーバーフロー境界を超えた畳み込み、ライブレジスタ破壊を伴う降格（`dv == s2` の非可換 `%sub-overflow` 等）、pinned／opaque ラベルを跨ぐ B1〜B4 簡約、エスケープ済み `%sp` フレームへの死ストア除去を絶対に許可しない。検証スイートに意図的な不健全ルール（負例）を含め、確実に `'counterexample` で Fail-Closed 拒否することを確認した。
- **CWE-400（有界不動点・組合せ爆発ガード）**:
  - `*lir-dce-max-fixpoint-iters* = 8`、CFG 簡約ラウンド上限 `4`、および `peephole_exhaustive_verifier.scm` の組合せ上限 `65536` タプルガードを維持した。
- **Scheme コード生成不変性・セルフホスト制約・Wasm スリム予算**:
  - 固定アリティ定義、二項 `+` / `*`、レキシカル `set!` ゼロ、内部 `define` ゼロ、第一級 `car` / `cdr` ゼロ、ゼロ Gauche / `(scheme bitwise)` 依存（`make lint_sexpr`, `make verify_zero_gauche`）。
  - `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）を維持した。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)（軽量宣言的ルール表 `*lir-dce-rewrite-rules*` 全 16 ルール・`all-lir-dce-rewrite-rules`・`lir-dce-rule-enabled?`・`set-lir-dce-disabled-rules!`・全 16 箇所のガード接続・`%lir-dce-rebuild-prog` 共通化）
- [x] [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm)（スタック DSE 宣言的ルール表 `*lir-window-dse-rules*` 全 4 ルール ＆ `all-lir-window-dse-rules`）
- [x] [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm)（Pass 135 A0/A1c・死上書きの 9 ルールを `register-peephole-verif-rule!` へ拡張登録）
- [x] [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)（`%pev-bv64-comm-equal?` 可換演算正規化・`*dce-rule-verifier-map*` 20/20 バイジェクション・`verify-dce-rule-registry-coverage-for`・`verify-dce-rule-registry-coverage`・`verify-dce-cfg-and-dse-rules`）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（新規公開 7 シンボルエクスポート）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) ＆ [test_dce_rewrite_rules_soundness.scm](../../../../tests/lir/test_dce_rewrite_rules_soundness.scm)（新規単体・健全性テスト 15 アサーション）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1404-dce-d3-declarative-cfg-dse-rewrite-rules-and-soundness-verification`

1. **軽量宣言的 DCE ルール表の定義（[135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)）**:
   - A0（6 ルール）・A1b（5 ルール）・A1c（5 ルール）の計 16 ルールを `*lir-dce-rewrite-rules*` に登録し、各変換サイトを `(lir-dce-rule-enabled? '<id>)` で制御可能化。
   - `lir-dce-program` の重複プログラム再構築処理を `%lir-dce-rebuild-prog` へ抽出。
2. **Pass 133a スタック DSE ルール表の抽出（[133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm)）**:
   - `*lir-window-dse-rules*`（4 ルール）と `all-lir-window-dse-rules` を公開。
3. **Peephole / Axiom BV64+LRAT 健全性検証への接続（[133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm), [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)）**:
   - `register-peephole-verif-rule!` を 9 ルール拡張（計 24 ルール以上）し、64-bit 乗算可換ビットブラストの `conflict-budget-exceeded` を可換同値正規化 `%pev-bv64-comm-equal?`（`sym-add`/`sym-mul`/`sym-and`/`sym-or`/`sym-xor`、非可換 `sym-sub` 等は除外）で厳密解決。
   - `verify-dce-rule-registry-coverage` で 20/20 の 1:1 バイジェクション、`verify-dce-cfg-and-dse-rules` で実 `135` / `133a` の健全性・Fail-Closed・トグル隔離を検証。
4. **テスト追加と Makefile 登録**:
   - [test_dce_rewrite_rules_soundness.scm](../../../../tests/lir/test_dce_rewrite_rules_soundness.scm) を新設し、[test_compiler.mk](../../../../mk/test_compiler.mk) の `test_dce_rewrite_rules_soundness` ＆ `lint_sexpr` に登録。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `all-lir-dce-rewrite-rules`（A0/A1b/A1c 全 16 ルール）および `all-lir-window-dse-rules`（`133a` 4 ルール）が軽量・Wasm スリム互換の宣言的ルール表として定義され、`module_header.scm` に公開されていること
- [x] `verify-dce-rule-registry-coverage` により全 20 ルールが 100% 検証接続（未登録 0 件）され、`verify-all-registered-peephole-rules-axiom`（`W=4/W=8` ＋ 64-bit Axiom BV+LRAT）および `verify-dce-cfg-and-dse-rules` の不健全反例が 0 件であること
- [x] [test_dce_rewrite_rules_soundness.scm](../../../../tests/lir/test_dce_rewrite_rules_soundness.scm)（15/15・負例 Fail-Closed 含む）および `make test_peephole_exhaustive`（24/24）が 100% PASS すること
- [x] `make test_backend_dce_ratchet`（24/24 matrix + 5/5 preview + 13/13 semantic + 5/5 `--self-test`）が 100% PASS すること（`build/proteus-codegen-preview.wasm` は `8,552,949 B`、対 `#1403` `+3,225 B / +0.038%`、`7.5 MiB` 予算回復は [`#1405`](../../1405-wasm-codegen-preview-size-diet-post-dce-phase3.md) で継続管理）
- [x] `bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff = 0 diff`）・`make test_backend_5way_diff`・`make test_verify_regression`（73/73）・`./bootstrap.sh`（`stage2 == stage3`）+ `make -j4 jit cng vm` がすべて PASS すること

---

## 7. 検証結果 / Verification Summary
- **3-Stage セルフホスト不動点 (`./bootstrap.sh && make -j4 jit cng vm`)**: PASS (`stage2 == stage3` ビット完全一致)
  - `bin/proteus-boot`: `14,331,240 B` / SHA-256 `34dcd1d121ecc25a9fa6842c8b1884e369228bc51aa0476f5692e9eb9707be89`（`verify_public_claims.py --sync` 同期済み）
- **Pre-Commit ゲート (`bash .githooks/pre-commit`)**: PASS（`lint_sexpr` 754/754、`verify_module_headers` 0 errors、`verify_zero_gauche` PASS、`verify_md_links` 0 errors、`verify_public_claims` PASS）
- **宣言的ルール・形式検証スイート**:
  - `make test_dce_rewrite_rules_soundness`: **15/15 PASS**（16+4=20 ルール 1:1 バイジェクション、missing/stale Fail-Closed 負例、`verify-all-registered-peephole-rules-axiom` 24+ ルール証明、非可換 `%sub-overflow` `dv==s2` 反例拒否、実 CFG/A0/A1c/DSE/トグル検証）
  - `make test_peephole_exhaustive`: **24/24 PASS**
  - `make test_lir_op_meta_dce`: **32/32 PASS**
  - `make test_program_facts_and_dep_graph`: **41/41 PASS**
  - `make test_backend_opcode_conformance`: **11/11 PASS**（158/158 SSOT バイジェクション）
- **回帰・DCE ラチェット**:
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff: 0 diff lines across 2 Scheme suites (baseline=cbc4372)`、Pass 133 79/79、1,101 passed）
  - `make test_backend_dce_phase1`: **PASS=62 FAIL=0** / `make test_backend_dce_phase2`: **59/59 PASS**
  - `make test_backend_dce_ratchet`: **24/24 matrix + 5/5 preview + 13/13 semantic + 5/5 self-test PASS**（`preview/scheme` `13,870 → 1,543 B (-88.9%)`, `preview/scheme-high` `5,734 → 1,485 B (-74.1%)`, `preview/c` `45,299 → 5,798 B (-87.2%)`, `preview/x86-64` `126,912 → 29,140 B (-77.0%)`, `preview/aarch64` `17,553 → 1,829 B (-89.6%)`）
  - `make test_backend_5way_diff`: **27 cases + self-test 5/5 PASS**
  - `make test_verify_regression`: **73/73 PASS**
- **Wasm プレビューサイズ (`make wasm-codegen-preview`)**:
  - `build/proteus-codegen-preview.wasm`: `8,552,949 B`（対 `#1403` `8,549,724 B`: `+3,225 B / +0.038%`；`7.5 MiB` 予算回復ダイエットは [Issue #1405](../../1405-wasm-codegen-preview-size-diet-post-dce-phase3.md) で継続）
