---
ID: 1395
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Proteus Scheme フロントエンドの第2二村射影導出化（ステージ多相評価器 SSOT → `--frontend=cogen` 切替 ＆ 3-Stage セルフホスト不動点実証） (ID: 1395)

## 1. 概要 / Summary
現在の Proteus 本番コンパイラ（`bin/proteus` / `bin/proteus-modular`）は、R7RS Scheme の脱糖・スコープ解決・最適化・ANF 変換（`src/core/pass_manager.scm` 内の `pass-025-top-level` 〜 `pass-070-anf`、および CNG/JIT/eval 向けの `src/frontends/scheme/072_r7rs_frontend_ssot.scm` 内の `r7rs-frontend-compile-to-core-anf`）を手書きのマルチパスコンパイラとして実装しており、[scheme_interp.scm](../../../../src/workbench/scheme_interp.scm) / [eval_in_language.scm](../../../../src/core/eval_in_language.scm) のステージ多相評価器とは二重管理（意味論ドリフトのリスク）になっていた。

本 Issue では、[Issue #1394](./1394-cogen-r7rs-full-semantics-and-production-mir-bridge.md) および [Issue #1363](./1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)（PSDS BTA）を基盤に、**単一のステージ多相 Scheme 評価器（SSOT）へ第2二村射影（`futamura-second-projection` / Direct Cogen）を適用して Proteus 自身の Scheme フロントエンドコンパイラ（`L_src -> L_core -> L_anf`）を自動導出**し、`driver.scm` / `cli_common.scm` に `--frontend=handwritten|cogen` 切替経路と手書きフロントエンドとの差分検証を導入。最終的に、第2射影導出フロントエンドを経由した Proteus 自身（全 19 モジュール）の 3-Stage セルフホスト不動点（`stage2 == stage3` ビット完全一致）を実証した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-11 多言語フロントエンド共通基盤設計書](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
- 前提・連携 Issue:
  - [Issue #1363 (PSDS フィールド粒度 BTA ＆ Fast/Opt プロファイル)](./1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)
  - [Issue #1369 (Direct Cogen 自己再生固定点 ＆ CI 必須ゲート化)](./1369-cogen-multilang-fixpoint-and-quadruple-oracle-ci-gate.md)
  - [Issue #1394 (Direct Cogen の R7RS 実用意味論拡張 ＆ 本番 MIR/LIR 直結)](./1394-cogen-r7rs-full-semantics-and-production-mir-bridge.md)

---

## 3. 脅威モデル・セキュリティ要件・不変条件 / Threat Model & Security Requirements

| ID / 分類 | 脅威・リスク | 必須要件・緩和策 |
| :--- | :--- | :--- |
| **CWE-20** (入力検証不備) | 不正な `--frontend=` / `PROTEUS_FRONTEND` 値による未定義モード遷移やフォールバック誤動作 | `--frontend=handwritten\|cogen`、`--frontend <mode>`、および `PROTEUS_FRONTEND` は `"handwritten"` / `"cogen"` のみを受理（CLI が環境変数より優先）。空文字・未知の値は `DRV-FRONTEND-001` を出力し **Fail-Closed（exit 1）** で拒否。 |
| **CWE-94 / CWE-95** (CSP・Tower Collapse 違反) | 残余 `L_anf` へのメタステージ構文漏洩、またはホストクロージャ／mutable box の不正リフト | 導出フロントエンド出力に対して `verify-residual-anf-conformance` を必須適用し、unsafe CSP は **Fail-Closed** で拒否。 |
| **CWE-400** (リソース枯渇 / DoS) | 50k+ LOC のセルフホストコンパイラ群に対する二乗時間 CTFE、無限再帰、メモリ爆発 | PSDS/BTA による線形時間残余化＋明示的深さ上限（`*scheme-fe-max-depth* = 4096`）・燃料上限（`*scheme-fe-def-fuel* = 500000`）を強制し、超過時は `COGEN-FE-001` / `ctfe-depth-overflow` / `ctfe-fuel-exhausted` で Fail-Closed。 |
| **決定論的セルフホスト不動点** (`stage2 == stage3`) | gensym / 残余化カウンタの持ち越しによる非決定的出力 | コンパイル単位ごとに `*stage-poly-lower-counter*` を `0` へ決定論的にリセット。 |
| **既定経路不変性 ＆ Slim Wasm 予算** | `--frontend=cogen` 導入による既定コード生成回帰・Wasm サイズ上限超過 | 既定 `--frontend=handwritten` で `check_scheme_no_diff = 0 diff`、軽量フック分離により `build/proteus-codegen-preview.wasm = 7,730,038 B`（増加 `0 B`、上限 `7,864,320 B` 未満）。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [eval_in_language.scm](../../../../src/core/eval_in_language.scm)
- [x] [cogen.scm](../../../../src/workbench/cogen.scm)
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [pass_manager.scm](../../../../src/core/pass_manager.scm)
- [x] [028_desugar_bindings.scm](../../../../src/frontends/scheme/028_desugar_bindings.scm)
- [x] [029b_desugar_boxing.scm](../../../../src/frontends/scheme/029b_desugar_boxing.scm)
- [x] [072_r7rs_frontend_ssot.scm](../../../../src/frontends/scheme/072_r7rs_frontend_ssot.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [cli_common.scm](../../../../src/driver/cli_common.scm)
- [x] [bootstrap.sh](../../../../bootstrap.sh)
- [x] [bootstrap.mk](../../../../mk/bootstrap.mk)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [test_scheme_frontend_cogen_parity.scm](../../../../tests/workbench/test_scheme_frontend_cogen_parity.scm)（新規）
- [x] [test_scheme_frontend_cogen_parity.sh](../../../../tests/workbench/test_scheme_frontend_cogen_parity.sh)（新規）

---

## 5. 実装内容 / Implementation Summary
Target Branch: `feat/1395-scheme-frontend-second-futamura-derivation`

1. **パイプライン切替・フック基盤**（[pass_manager.scm](../../../../src/core/pass_manager.scm) / [module_header.scm](../../../../src/core/module_header.scm)）:
   - `*frontend-mode*`、`frontend-mode`、`parse-frontend-mode-str`、`set-frontend-mode!`、および軽量フック（`*cogen-scheme-frontend-hook*` / `*scheme-fe-syntax-step-hook*`）を追加。
   - `pass-025-cogen-frontend` を登録し、`build-pipeline` で `--frontend=cogen` 時に手書き `pass-025..070` を置換（`%pm-prereq-satisfied?` で `pass-025-top-level` / `pass-030-desugar` / `pass-035-scope-resolve` / `pass-040-analysis` / `pass-070-anf` 依存を満たす）。
2. **単一ステップ構文拡張フック（SSOT）**（[028_desugar_bindings.scm](../../../../src/frontends/scheme/028_desugar_bindings.scm) / [029b_desugar_boxing.scm](../../../../src/frontends/scheme/029b_desugar_boxing.scm)）:
   - 既存 `026..029` 脱糖ヘルパーをそのまま再利用する `scheme-fe-expand-core-sugar-head` / `scheme-fe-expand-extended-head` を追加（1 引数 `string-copy` / `string->list` / `vector->list` を含む）。
3. **ステージ多相 Scheme フロントエンド SSOT ＆ 第2二村射影導出**（[eval_in_language.scm](../../../../src/core/eval_in_language.scm) / [072_r7rs_frontend_ssot.scm](../../../../src/frontends/scheme/072_r7rs_frontend_ssot.scm) / [cogen.scm](../../../../src/workbench/cogen.scm)）:
   - `futamura-second-projection` に `'scheme-frontend` モードを追加し、`derive-scheme-frontend-compiler` / `cogen-scheme-frontend-compile-unit` を実装。
   - R7RS 並列 `let` 修正（`eval-in-stage-let` / `eval-in-stage-let-env-boxed`）、衛生的 `stage-desugar-cond`（`=>` 対応）/ `or` / `case`、`when`/`unless`、内部 `define` の R7RS 逐次グループ化（連続手続き→`letrec`、変数→逐次 `let`）、O(N) `eval-in-stage-letrec`（可変長仮引数対応）、`if` / `let*` 残余値での `stage-sv->residual-expr` 徹底、低レベル形式（`%proof-seal` / `%call-foreign` / `%raw-asm` / `%inline-asm` / `%make-closure` / `declare`）保全、およびホスト文字コード依存（`string-length` / `string-ref`）・アロケート系プリミティブの非畳み込み化を実装。
   - ローカル変数シャドーイング（`list` / `vector` / `format` 等）時の誤展開防止、`verify-residual-anf-conformance`、およびコンパイル単位ごとの `*stage-poly-lower-counter*` リセットを適用。
4. **ドライバ・統合 CLI・3-Stage ブートストラップ配線**（[driver.scm](../../../../src/driver/driver.scm) / [cli_common.scm](../../../../src/driver/cli_common.scm) / [bootstrap.sh](../../../../bootstrap.sh) / [bootstrap.mk](../../../../mk/bootstrap.mk)）:
   - `--frontend=handwritten|cogen`、`--frontend <mode>`、`PROTEUS_FRONTEND` を CWE-20 厳格検証（`DRV-FRONTEND-001`）付きで実装。
   - `bootstrap.sh` / `mk/bootstrap.mk` に `--frontend=cogen` / `BOOTSTRAP_FRONTEND` を追加し、Stage 2/3 モジュラーコンパイルへ透過的に伝播。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `derive-scheme-frontend-compiler`（`futamura-second-projection` `'scheme-frontend` モード）が R7RS-small＋Proteus セルフホスト `L_src` フォームを受理し、`verify-residual-anf-conformance` / Tower Collapse 検査を 100% 通過すること
- [x] `--frontend=cogen` 経路が R7RS コア・SRFI・UTF-8 文字列長テスト群および `test_scheme_frontend_cogen_parity` において `--frontend=handwritten` と 100% 同一の実行結果を返すこと
- [x] `--frontend=cogen` / `PROTEUS_FRONTEND=cogen` の CWE-20 不正値拒否、CWE-94 CSP 拒否、CWE-400 深さ・燃料制限拒否がすべて Fail-Closed で動作すること
- [x] 第2二村射影導出フロントエンド（`--frontend=cogen`）を用いて Proteus コンパイラ自身（全 19 モジュール）をセルフコンパイルし、`stage2 == stage3` のビット完全一致不動点（SHA-256 一致）に到達すること
- [x] CWE-400 リソースバウンド（コンパイル時間 ≤ 手書き比 2.5x、Peak RSS ≤ 手書き比 1.5x）および Slim Wasm 上限（`build/proteus-codegen-preview.wasm < 7,864,320 B`、`verify_wasm_stubs_parity` PASS）を満たすこと
- [x] 既定経路回帰（`check_scheme_no_diff = 0 diff`）、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_cogen_fixpoint`、`make test_cogen_r7rs_production_bridge`、`make test_verify_regression`、および標準 `./bootstrap.sh` の Proteus 品質ゲートを全通過すること

---

## 7. 検証結果 / Verification Results
- **`make test_scheme_frontend_cogen_parity`**: **PASS**
  - Unit & Property Suite（Groups 1–5）: **45 passed, 0 failed**（Tower Collapse、`Now == Later`、決定論性、CWE-20/94/400、Pass Manager ディスパッチ）
  - CWE-20 CLI/env Fail-Closed: `--frontend=bogus` / `--frontend=` / `--frontend` / `PROTEUS_FRONTEND=bogus` 拒否＆CLI 優先上書き **PASS**
  - Native ELF64 E2E Differential Parity（`handwritten` vs `cogen`）: **9/9 100% 一致**（`09_utf8_string_length -> (2 3 194)` 含む）
  - `compiler_base_core_in.scm` CWE-400 計測: handwritten `10.59s / 860,684 KB` vs cogen **`8.95s (0.85x ≤ 2.50x) / 792,908 KB (0.92x ≤ 1.50x)`**
- **`--frontend=cogen` 3-Stage Modular Self-Host 不動点**: **19/19 `.s`・19/19 `.o`・ELF64 ビット完全一致**
  - SHA-256: `bdaed2641657b243c42f77b7605b41c5a68ec8384930150a20f4e35e82141e28`（`16,046,368 B`）
  - Stage 2 + Stage 3 合計時間: `120.26s` / Peak RSS `1,817,200 KB`
  - `build/stage3-modular --frontend=cogen` UTF-8 確認: `(string-length "§") / (string-length "あ") -> (2 3)`
- **既定（`--frontend=handwritten`）3-Stage Modular Self-Host 不動点**: **19/19 `.s`・19/19 `.o`・ELF64 ビット完全一致**
  - SHA-256: `0ac85ed8718b456c87fa0b0a043fe31c32913fa0ceb26771fc0277d8faad776c`
- **Slim Wasm ＆ 品質ゲート**:
  - `build/proteus-codegen-preview.wasm`: **`7,730,038 B`**（上限 `7,864,320 B`、増加 `0 B`）
  - `make verify_wasm_stubs_parity`: **PASS**（32 + 57 + 7 stubs + 13 slim passes）
  - `make test_cogen_r7rs_production_bridge`: **11/11 3-Way Parity E2E PASS**
  - `USE_GOSH=0 make test_cogen_fixpoint`: **PASS**（`20,984 ms`）
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff: 0 diff`）
  - `make test_verify_regression`: **73/73 PASS**
