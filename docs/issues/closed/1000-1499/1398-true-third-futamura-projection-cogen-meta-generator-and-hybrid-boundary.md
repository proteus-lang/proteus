---
ID: 1398
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] 第3二村射影（`futamura-third-projection`）のカリー化脱却：宣言的言語仕様から専用 Direct Cogen を合成するメタ生成器 ＆ 既存バックエンドとのハイブリッド境界固定 (ID: 1398)

## 1. 概要 / Summary
現行の `futamura-third-projection`（[eval_in_language.scm](../../../../src/core/eval_in_language.scm) L5433–5439）は、`runtime-model` 引数をカリー化して `(lambda (spec) (futamura-second-projection spec runtime-model))` を返すだけの薄いクロージャラッパーに留まっていた。

本 Issue では、古典的自己適用 $\mathrm{mix}(\mathrm{mix}, \mathrm{mix})$ の停止性爆発を避けつつ、**「値表現（Tagging / NaN-Boxing / Raw C ABI）・BTA 束・ターゲット IR 契約・LIR/AST 降格 Picopass 群の宣言的メタ仕様」から特化済み Direct Cogen モジュール自体を生成・融合出力する実質的な第3二村射影エンジン**（[cogen_meta_gen.scm](../../../../src/workbench/cogen_meta_gen.scm)）へ `futamura-third-projection` を刷新し、**「Direct Cogen 層（フロントエンド＋ステージ特殊化）」と「共通ネイティブ基盤層（LIR 組合せ最適化＋多ターゲットバックエンド）」のハイブリッド境界契約・停止性／3-Stage 不動点ゲート**を [DSN-33-21](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) と自動テストに固定した。

### 現状コードベース調査とギャップ分析（解決済み）
1. **カリー化ラッパーに留まる `futamura-third-projection`**:
   - [eval_in_language.scm](../../../../src/core/eval_in_language.scm) の `futamura-third-projection` を `cogen-meta-build-specialized-cogen` 駆動へ刷新し、既定 `'tagging` / 値表現シンボル / `<cogen-meta-spec>` のすべてを受け取れるようにした。
2. **実行時モデル分岐の未蒸発 ＆ 値表現 SSOT 未直結**:
   - [value_repr.scm](../../../../src/core/value_repr.scm) の SSOT（`repr:guest-3bit-tagged` / `repr:nan-boxing-64bit`）および Raw C ABI パラメータを `cogen-meta-resolve-value-repr` で検証・抽出し、`futamura-third-projection-synthesize-source` により非選択モデル分岐および `runtime-model` ディスパッチを完全蒸発させたスタンドアロン Scheme モジュールを合成した。
3. **ハイブリッド境界契約 ＆ `verify-mir-ssa` バイパス罠の回避**:
   - [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) L1989 の `verify-mir-ssa` は `(not (verifier-enabled?))` 時に `#t` を素通りするため、`cogen-meta-verify-hybrid-boundary` は `validate-lir-general` + `lir-verify-lowered-core-purity` + `lir-verify-no-x86-physical-regs` + `verify-mir-ssa-strict-types`（および `production-anf` での `verify-residual-anf-conformance` + `verify-anf-ast`）を直接・常時 Fail-Closed で呼び出し、`guard` で例外を `COGEN-META-BOUNDARY-001` へ正規化する構成とした。
4. **モジュール隔離・Slim Wasm 予算（`+0 B`・追加スタブ 0 本）**:
   - [cogen_meta_gen.scm](../../../../src/workbench/cogen_meta_gen.scm) を `COMPILER_BASE_EVAL` 末尾（[sources.mk](../../../../mk/sources.mk)）へ配置し、`WASM_COMPILER_BASE_SRCS` から除外することで、`build/proteus-codegen-preview.wasm` **`7,731,148 B`（完全 `+0 B`）**・追加 Wasm スタブ 0 本を達成した。
5. **分割モジュールエクスポート・Self-SAST 準拠**:
   - [module_header.scm](../../../../src/core/module_header.scm) に公開 API 一式と `verify-anf-ast` / `validate-lir-general` / `lir-verify-lowered-core-purity` / `*compiler-suppress-diagnostics*` をエクスポート登録（[c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) の重複宣言を整理）。
   - `make-cogen-meta-spec` を 5/6 引数 `case-lambda`（`limits` パック）＋固定 8 引数 `make-cogen-meta-spec-with-limits` とすることで、`SAST-SELFHOST-002` をゼロ化（Self-SAST 違反 `13 → 12`）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-22 言語ワークベンチ・Direct Cogen 設計書](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-13 型付き機械語 LIR ＆ 多重バックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1026 (Core ANF ステージ多相評価器 ＆ 二村射影統合)](./1026-unify-core-anf-stage-poly-evaluator-and-futamura-projections.md)
- 連携 Issue:
  - [Issue #1394 (Direct Cogen の R7RS 実用意味論拡張 ＆ 本番 MIR/LIR 直結)](./1394-cogen-r7rs-full-semantics-and-production-mir-bridge.md)
  - [Issue #1395 (Proteus Scheme フロントエンドの第2二村射影導出化)](./1395-scheme-frontend-second-futamura-projection-derivation-and-self-host.md)
  - [Issue #1396 (工学的第3二村射影 Picopass 合成の中下位パス展開)](./1396-engineering-third-futamura-picopass-synthesis-for-lir-and-backends.md)
  - [Issue #1397 (C99 フロントエンドのステージ多相評価器・CTFE 単一ソース化 ＆ C サブセット第2二村射影導出)](./1397-c99-stage-polymorphic-evaluator-ctfe-ssot-and-subset-cogen.md)

---

## 3. 脅威モデル・セキュリティ要件・不変条件 / Threat Model & Security Requirements

| ID / 分類 | 脅威・リスク | 必須要件・緩和策 |
| :--- | :--- | :--- |
| **CWE-400** (リソース枯渇 / 自己適用停止性爆発・コード膨張) | 古典的 $\mathrm{mix}(\mathrm{mix}, \mathrm{mix})$ や循環規則・巨大メタ仕様による無限特殊化・OOM・コードサイズ爆発 | `*cogen-meta-max-fuel* = 16384`, `*cogen-meta-max-depth* = 128`, `*cogen-meta-max-rules* = 256`, `*cogen-meta-max-source-bytes* = 262144` を強制し、超過時は `COGEN-META-400` で Fail-Closed 終了。 |
| **CWE-20** (入力検証不備 / 不正メタ仕様) | 未定義の `value-repr`・`bta-lattice`・`target-ir`・不正 `picopass-rules` による未定義コード生成やクラッシュ | `validate-cogen-meta-spec` により全フィールドおよび Picopass 規則参照をホワイトリスト検証し、`COGEN-META-001/002/003` で Fail-Closed 拒否。 |
| **CWE-94** (コード生成インジェクション) | 合成されるスタンドアロン Direct Cogen Scheme ソースへの任意コード・括弧・文字列リテラル注入 | モジュール名・規則識別子を厳格識別子ホワイトリスト（ASCII 英字先頭・`[a-zA-Z0-9_-]`、長さ 1..64）で検証し、`COGEN-META-004` で拒否。生成ソースは括弧バランス検証済み。 |
| **CWE-843** (値表現タグ混同 ＆ ハイブリッド境界逸脱) | 誤ったビットマスク／シフト埋め込みによる型混同、または下位バックエンド固有命令・物理レジスタ・ELF 構造への越境 | [value_repr.scm](../../../../src/core/value_repr.scm) の `validate-value-repr` を通過した SSOT 定数のみを直埋めし、`cogen-meta-verify-hybrid-boundary` で常時 Fail-Closed 検査（`COGEN-META-BOUNDARY-001`）。抽象フレームポインタ `%sp` は許可し、実物理レジスタ（`%rax..%r15`, `%x0..%x30`, `%sp_el0`）を拒否。 |
| **セルフホスト・Wasm・非回帰不変条件** | 既存 `futamura-third-projection` 呼出互換の破壊、Self-SAST 違反、Wasm 上限超過、Scheme 回帰 | `((futamura-third-projection 'tagging) spec)` 完全互換、`lint_sexpr` 100% 準拠、ゼロ Gauche、Self-SAST 新規違反 0 件、`check_scheme_no_diff = 0 diff`、`build/proteus-codegen-preview.wasm` **`+0 B`**、3-Stage `./bootstrap.sh` 不動点（`stage2 == stage3`）。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [cogen_meta_gen.scm](../../../../src/workbench/cogen_meta_gen.scm)（新規: `<cogen-meta-spec>`・バリデータ・SSOT 解決・スタンドアロンソース合成・分岐蒸発検証・ハイブリッド境界検証・特化 Direct Cogen 構築）
- [x] [eval_in_language.scm](../../../../src/core/eval_in_language.scm)（`futamura-third-projection` 刷新）
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（公開 API・検証関数 3 本・`*compiler-suppress-diagnostics*` エクスポート整理）
- [x] [sources.mk](../../../../mk/sources.mk) / [test_compiler.mk](../../../../mk/test_compiler.mk)（`COMPILER_BASE_EVAL` 末尾追加・`WASM_COMPILER_BASE_SRCS` 除外・`lint_sexpr`・`test_third_futamura_cogen_synthesis` 登録）
- [x] [build_manifest.sexp](../../../../scripts/build_manifest.sexp) / [test_cogen_fixpoint.sh](../../../../tests/workbench/test_cogen_fixpoint.sh)（`cogen_meta_gen.scm` 登録同期）
- [x] [DSN-33-21](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)（§2.3 第3二村射影二層統合・ハイブリッド境界契約テーブル・3-Stage 不動点検証ルール・§11 SSOT 更新）
- [x] [test_third_futamura_cogen_synthesis.scm](../../../../tests/workbench/test_third_futamura_cogen_synthesis.scm)（新規: Groups 1–6、68 assertions）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1398-true-third-futamura-cogen-meta-generator`

1. **Step 1**: `src/workbench/cogen_meta_gen.scm` 新設（`<cogen-meta-spec>`・`make-cogen-meta-spec` 5/6 引数＋`make-cogen-meta-spec-with-limits`・`validate-cogen-meta-spec`・`cogen-meta-resolve-value-repr`）。
2. **Step 2**: `futamura-third-projection-synthesize-source`・`cogen-meta-verify-branch-evaporation` 実装。
3. **Step 3**: `eval_in_language.scm` の `futamura-third-projection` を `cogen-meta-build-specialized-cogen` へ刷新し、5-Way 等価性を維持。
4. **Step 4**: `cogen-meta-verify-hybrid-boundary`（常時 Fail-Closed）実装と `DSN-33-21` §2.3 / §11 固定。
5. **Step 5**: `module_header.scm` / `c_driver_module_header.scm` / `mk/sources.mk` / `mk/test_compiler.mk` / `scripts/build_manifest.sexp` / `tests/workbench/test_cogen_fixpoint.sh` 配線および `tests/workbench/test_third_futamura_cogen_synthesis.scm` 新設。
6. **Step 6**: Slim Wasm 予算（`+0 B`）・3-Stage 不動点・全品質ゲート検証およびライブマニフェスト同期。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `futamura-third-projection` が宣言的メタ仕様 `<cogen-meta-spec>` を受け取り、特化済み Direct Cogen 手続きおよびスタンドアロン Scheme ソースコードを決定論的に合成できること
- [x] 合成ソースが `cogen-meta-verify-branch-evaporation` を全 3 モデル（`tagging` / `nan-boxing` / `raw-c`）で PASS し、非選択モデル分岐および `runtime-model` ディスパッチが完全消去されていること
- [x] 5-Way 等価性検証（`verify-core-anf-five-way-equivalence`）、`test_quadruple_futamura_oracle`、`test_cogen_fixpoint` が 100% 一致・回帰ゼロであること
- [x] `cogen-meta-verify-hybrid-boundary` が `*verifier-level* = 0` でも常時 Fail-Closed で機能し、下位バックエンドリークを `COGEN-META-BOUNDARY-001` で拒否すること
- [x] CWE-20（`COGEN-META-001/002/003`）、CWE-94（`COGEN-META-004`）、CWE-400（`COGEN-META-400`）、CWE-843 の全負例テストが Fail-Closed で PASS すること
- [x] [DSN-33-21](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) に第3二村射影二層統合・ハイブリッド境界契約・3-Stage 不動点検証ルールが明記されていること
- [x] `build/proteus-codegen-preview.wasm` が **`+0 B`**（`7,731,148 B < 7,864,320 B`）、`make verify_wasm_stubs_parity` PASS、3-Stage `./bootstrap.sh` 不動点（`stage2 == stage3`）、および Proteus 品質ゲートを全通過すること

---

## 7. 検証結果 / Verification Results
- **3-Stage セルフホスト不動点**（`./bootstrap.sh && make -j4 jit cng vm`）:
  - 18 モジュール + `proteus_kernel_stdlib`（`.s` / `.o`）+ 最終 ELF ビット完全一致: `stage2-modular == stage3-modular`
  - `compiler_base_eval` SHA-256: `04d328a28e526663e4693c143c184cfe5c70e16193ab7592e4121b5703af2cb4`
  - `bin/proteus-boot` SHA-256: `1eb9775fb1a0b2143d86b56417f917690b0b97dc56a535fa3654a961761c4738`（`17,056,824 B`）
  - ライブマニフェスト同期済: `README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`
  - Stage 0a Self-SAST: 12 violations（`src/workbench/cogen_meta_gen.scm` **0 errors**）
- **Slim Wasm 予算 ＆ スタブ整合**:
  - `build/proteus-codegen-preview.wasm`: `7,731,148 B`（**完全 `+0 B`** vs #1397；上限 `7,864,320 B`、`133,172 B` 余裕）
  - `make verify_wasm_stubs_parity`: PASS（compiler 36 / preview 61 / cc 7 / slim passes 13）
- **単体・5-Way・Cogen 固定点・回帰テスト**:
  - `make test_third_futamura_cogen_synthesis`: **68 passed, 0 failed**（Groups 1–6）
  - `make test_quadruple_futamura_oracle`: **224 passed, 0 failed**
  - `make test_cogen_fixpoint`: **PASS**（29,543 ms, Zero-Gauche: oracle 224/224 + Case-C 60/60 + AOT parity 8/8 + Scheme 2-pass ELF64 SHA-256 `d9b46880...` + Mini-C 2-pass ELF64 SHA-256 `9c3dcfed...`）
  - `make test_cogen_r7rs_production_bridge`: **66 / 66 + 11 / 11 3-Way Parity E2E PASS**
  - `make test_scheme_frontend_cogen_parity`: **全 9 E2E ＆ CWE-400 PASS**
  - `make test_lir_picopass_synthesis`: **23 passed, 0 failed**
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**
  - `make test_verify_regression`: **73 passed, 0 failed**
- **静的ゲート**:
  - `make verify_zero_gauche`: PASS
  - `make lint_sexpr`: PASS（844 files balanced）
  - `make verify_module_headers`: PASS（0 errors）
