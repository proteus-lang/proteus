---
ID: 1397
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] C99 フロントエンドのステージ多相評価器・CTFE 単一ソース化 ＆ Stream/CPS・PSDS 統合による C サブセット第2二村射影導出 (ID: 1397)

## 1. 概要 / Summary
現在の C99/C11 フロントエンド（[sema.scm](../../../../src/frontends/c99/sema.scm)・[c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)・[lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)）では、コンパイル時定数式評価（ICE / CTFE）と実行時 MIR/LIR 降格が別々の評価ロジックとして手書きされており、Direct Cogen（第2二村射影）の対象にもなっていなかった。

本 Issue では、[Issue #1362](./1362-cogen-stream-cps-zero-ast-peg-to-lir-lowering.md)（Stream/CPS ゼロ AST 降格）・[Issue #1363](./1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)（PSDS BTA）・[Issue #1388](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)（Strict Typed `L_mir_ssa`）を前提に、**C サブセットの式・文・型レイアウト評価をステージ多相評価器（`Now` = CTFE・参照オラクル / `Later` = Typed `L_mir_ssa` 残余化）として単一ソース化**し、Direct Cogen による第2二村射影コンパイラ導出および大規模 TU（Lua/CPython 3.12 級）での時間・RSS 予算適合性を実証した。

### 現状コードベース調査とギャップ分析
1. **CTFE と MIR/LIR 降格の二重管理**:
   - [sema.scm](../../../../src/frontends/c99/sema.scm) の `c99-eval-const-int-expr` / `%c99-cast-const-int` の整数定数評価を、単一ソース `c99-stage-cast-int` / `c99-stage-eval-ice-unop` / `c99-stage-eval-ice-binop`（[c99_stage_poly.scm](../../../../src/frontends/c99/c99_stage_poly.scm)）へ委譲・統一した。
2. **既存 Mini-C フィクスチャの限界**:
   - [minic_interp.scm](../../../../tests/fixtures/cogen_minic/minic_interp.scm) を超えて、本番の `L_c_typed`（[c_lang.scm](../../../../src/frontends/c99/c_lang.scm)）・`<c-layout-env>`（[type_layout.scm](../../../../src/frontends/c99/type_layout.scm)）・構造体／配列／ポインタ・共有 CTFE・Strict Typed `L_mir_ssa` を直接扱う `c99_stage_poly.scm` / `c99_subset_cogen.scm` を実装した。
3. **モジュール隔離・Slim Wasm 予算・非回帰制約**:
   - 新規の [c99_stage_poly.scm](../../../../src/frontends/c99/c99_stage_poly.scm) / [c99_subset_cogen.scm](../../../../src/frontends/c99/c99_subset_cogen.scm) を自己完結型（`WASM_CC_SRCS` 内に `eval_in_language.scm` 依存なし）とし、[eval_in_language.scm](../../../../src/core/eval_in_language.scm) にはオプションフック `register-c99-subset-cogen-hook!`（`futamura-second-projection` の `'c99-subset` 分岐）のみを追加した。その結果 `build/proteus-codegen-preview.wasm` は **完全 `+0 B`**（`7,731,148 B`）、`check_scheme_no_diff = 0 diff` を維持した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-11 多言語フロントエンド（C99/Scheme）共通基盤 ＆ CTFE アーキテクチャ設計書](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 型付き機械語 LIR ＆ 多重バックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
- 前提・連携 Issue:
  - [Issue #1362 (Stream / CPS 直結パース＆降格)](./1362-cogen-stream-cps-zero-ast-peg-to-lir-lowering.md)
  - [Issue #1363 (PSDS フィールド粒度 BTA ＆ Fast/Opt プロファイル)](./1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)
  - [Issue #1369 (Direct Cogen 自己再生固定点 ＆ 多言語拡張)](./1369-cogen-multilang-fixpoint-and-quadruple-oracle-ci-gate.md)
  - [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
  - [Issue #1395 (Scheme フロントエンドの第2二村射影導出 ＆ 3-Stage 不動点実証)](./1395-scheme-frontend-second-futamura-projection-derivation-and-self-host.md)
  - [Issue #1396 (工学的第3二村射影 Picopass 合成の中下位 LIR/バックエンド展開)](./1396-engineering-third-futamura-picopass-synthesis-for-lir-and-backends.md)

---

## 3. 脅威モデル・セキュリティ要件・不変条件 / Threat Model & Security Requirements

| ID / 分類 | 脅威・リスク | 必須要件・緩和策 |
| :--- | :--- | :--- |
| **CWE-190 / CWE-369** (整数オーバーフロー / ゼロ除算・不正シフト) | CTFE や `Now` 評価中のオーバーフロー、ゼロ除算・剰余、負または型幅以上のシフトによる未定義動作・誤定数畳み込み | `c99-checked-mul`（[type_layout.scm](../../../../src/frontends/c99/type_layout.scm)）および `c99-stage-eval-ice-binop` によりゼロ除算（`C99-STAGE-DIV0`）・範囲外シフト（`C99-STAGE-SHIFT`, `0..63`）を Fail-Closed 拒否。 |
| **CWE-400** (リソース枯渇 / 部分評価・再帰爆発) | 無限ループ、深い式・AST 再帰、巨大構造体 PSDS 展開、無制限バックトラックによる停止・OOM | `*c99-stage-max-steps* = 65536`、`*c99-stage-max-depth* = 256`、`*c99-psds-max-fields* = 256`、`*c99-psds-max-nodes* = 4096`、`*c99-stream-max-ops* = 65536`、`*c99-stream-max-rollbacks* = 100000` を強制し超過時は Fail-Closed 終了。 |
| **CWE-125 / CWE-787** (境界外読み書き / NULL 参照) | `Now` 参照メモリモデルや PSDS 静的オフセット畳み込みでの NULL・境界外配列／ポインタアクセス | アドレス `0` 固定 NULL・8 バイトガードギャップ付きバイトメモリで境界チェックを実施し、NULL（`C99-STAGE-NULL`）・範囲外（`C99-STAGE-OOB`）をトラップ。 |
| **CWE-20** (入力検証不備 / 不正ステージ・プロファイル指定) | 不正なステージ指定、未知コンパイルティア、破損した AST・トークン列による未定義動作 | ステージモード（`'now` \| `'later`）、ティア（`'fast` \| `'opt`）、および入力 AST をホワイトリスト検証し、`C99-STAGE-001` / `C99-STAGE-002` / `C99-STAGE-003` で拒否。 |
| **セルフホスト・Wasm・大規模 TU 不変条件** | ローカル `set!`・可変長 `+`/`*` 混入、Scheme 回帰、Wasm 上限超過、CPython 級 TU 悪化 | `lint_sexpr` 100% 準拠、ゼロ Gauche、`check_scheme_no_diff = 0 diff`、`build/proteus-codegen-preview.wasm` **`+0 B`**、`build/proteus-cc.wasm` ビルド成功、`test_c99_large_tu_budget` ＆ `test_cpython_tu_budget` 全 pass。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [c99_stage_poly.scm](../../../../src/frontends/c99/c99_stage_poly.scm)（新規）
- [x] [c99_subset_cogen.scm](../../../../src/frontends/c99/c99_subset_cogen.scm)（新規）
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm)
- [x] [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)
- [x] [eval_in_language.scm](../../../../src/core/eval_in_language.scm)
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) / [module_header.scm](../../../../src/core/module_header.scm)
- [x] [sources.mk](../../../../mk/sources.mk) / [test_c99.mk](../../../../mk/test_c99.mk)
- [x] [test_c99_stage_poly_ctfe_and_cogen.scm](../../../../tests/c99/test_c99_stage_poly_ctfe_and_cogen.scm) / [test_c99_stage_poly_ctfe_and_cogen.sh](../../../../tests/c99/test_c99_stage_poly_ctfe_and_cogen.sh)（新規）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1397-c99-stage-poly-ctfe-and-subset-cogen`

1. **Step 1: `src/frontends/c99/c99_stage_poly.scm` の新設** — `<c-stage-dict>`・`<c-psds-val>`・`c99-stage-cast-int` / `c99-stage-eval-ice-{unop,binop,op}`・境界検査付き `Now` 参照評価器（ポインタ演算スケーリング対応）・`Later` PSDS 特化器を自己完結で実装。
2. **Step 2: `sema.scm` CTFE ＆ `lower_to_lir.scm` 単一ソース統合** — `%c99-cast-const-int` と `c99-eval-const-int-expr` の単項・二項整数演算を `c99-stage-*` へ委譲し、`c99-lower-stage-specialized-to-{lir,mir-ssa}` を追加。
3. **Step 3: `src/frontends/c99/c99_subset_cogen.scm` の新設** — トランザクション巻き戻し付き `<c99-mir-stream-sink>`（`ast-allocs == 0`、定数三項演算の死分岐畳み込み安全化）・`derive-c99-subset-compiler`・`c99-verify-no-residual-type-dispatch`（Tower Collapse 検査）を実装。
4. **Step 4: Direct Cogen フック・モジュールヘッダ・ビルド配線** — `register-c99-subset-cogen-hook!` と `futamura-second-projection` の `'c99-subset` 分岐、[c_driver.scm](../../../../src/driver/c_driver.scm) での登録、ヘッダ公開、[sources.mk](../../../../mk/sources.mk) 登録。
5. **Step 5: 4 者差分オラクル・セキュリティ・Tower Collapse テスト追加** — [test_c99_stage_poly_ctfe_and_cogen.scm](../../../../tests/c99/test_c99_stage_poly_ctfe_and_cogen.scm) / `.sh`（`RUN_SCHEME` 駆動、ハードコード `gosh` ゼロ）を新設。
6. **Step 6: 大規模 TU 予算・Wasm・3-Stage 不動点 ＆ 品質ゲート検証** — 全検証完了後に本ファイルへ実測結果を記録・アーカイブ。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] C99 整数定数式（CTFE）と式降格の共通サブセットが `c99-stage-eval-ice-op` / `<c-stage-dict>` から単一ソース駆動され、`Now` 評価・第2射影導出コード・既存 `bin/proteus-cc`・ホスト `gcc` の 4 者結果が 100% 一致すること
- [x] 構造体・配列・ポインタ・制御構造・関数を持つ C サブセットに対して `derive-c99-subset-compiler` でコンパイラを導出でき、`c99-verify-no-residual-type-dispatch` により残余型ディスパッチ非残存（Tower Collapse）が確認できること
- [x] Stream/CPS `<c99-mir-stream-sink>` で `ast-allocs == 0` およびバックトラック時ゼロリークが成立し、`--cng-opt=fast|opt` 双方が同一結果を返すこと
- [x] CWE-20（`C99-STAGE-001/002/003`）、CWE-125/787（NULL・境界外参照トラップ）、CWE-190/369（オーバーフロー・ゼロ除算・不正シフト拒否）、CWE-400（Fuel・深度・PSDS・Stream 上限）の負例テストがすべて Fail-Closed で PASS すること
- [x] 既存 `test_c99_*` 群・`test_c99_large_tu_budget`・`test_cpython_tu_budget` にリグレッションがなく、`build/proteus-codegen-preview.wasm` が **`+0 B`**（`7,731,148 B < 7,864,320 B`）および `build/proteus-cc.wasm` ビルドが成功すること
- [x] 3-Stage `./bootstrap.sh`（`stage2 == stage3`）、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff = 0 diff`）、`make test_verify_regression`、および `bash .githooks/pre-commit` が全通過すること

---

## 7. 検証結果 / Verification Results
- **3-Stage セルフホスト不動点**（`./bootstrap.sh && make -j4 jit cng vm proteus-cc`, 3m53s）:
  - 18 モジュール + `proteus_kernel_stdlib`（`.s` / `.o`）+ 最終 ELF ビット完全一致: `stage2-modular == stage3-modular`（17/18 モジュールは #1396 とビット完全一致、`compiler_base_eval` のみ更新）
  - `bin/proteus-boot` SHA-256: `104a3b1e288d126a9efba1b8a0dc3fa25c85fcaae4c84cd36a89501f7139775c`（`17,042,960 B`）
  - ライブマニフェスト同期済: `README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`
- **Slim Wasm 予算 ＆ スタブ整合**:
  - `build/proteus-codegen-preview.wasm`: `7,731,148 B`（**完全 `+0 B`** vs #1396；上限 `7,864,320 B`、`133,172 B` 余裕）
  - `build/proteus-cc.wasm`: `6,153,421 B`（追加スタブゼロ）
  - `make verify_wasm_stubs_parity`: PASS（compiler 36 / preview 61 / cc 7 / slim passes 13）
- **単体・4 者差分オラクル・セキュリティ・C99 回帰テスト**:
  - `make test_c99_stage_poly_ctfe_and_cogen`: **31 passed, 0 failed**（Groups 1–5）+ 4-Way Native E2E **8 passed, 0 failed**（`now == 2nd == proteus-cc == gcc`: `60, 44, 91, 24, 89, 18, 131, 41`）
  - `make test_c99_int_lowering`: **72 / 72 PASS**
  - `make test_c99_struct_union_layout`: **89 / 89 + 6 / 6 E2E PASS**
  - `make test_c99_pointers_and_escape`: **39 / 39 + 6 / 6 E2E PASS**
  - `make test_c99_lua_idioms`: **20 / 20 PASS**
- **大規模 TU・CPython 3.12 予算ゲート**:
  - `make test_c99_large_tu_budget`: PASS（single `-O`: `291 MB / 3,276 ms`, `-j4 sum_rss=1,166 MB`, CWE-400: `195 ms / 71 MB`, O(1) `string-length`: `20 ms`）
  - `make test_cpython_tu_budget`（全 6/6 PASS）:
    - `Parser/parser.c`: `453 MB / 4,720 ms`（上限 `1,536 MB / 10,600 ms`）
    - `Objects/unicodeobject.c`: `419 MB / 4,589 ms`（上限 `1,536 MB / 8,800 ms`）
    - `Modules/posixmodule.c`: `308 MB / 3,182 ms`（上限 `1,536 MB / 5,200 ms`）
    - `Python/pylifecycle.c`: `322 MB / 2,993 ms`（上限 `1,536 MB / 3,900 ms`）
    - `Python/pystate.c`: `405 MB / 2,966 ms`（上限 `1,536 MB / 4,200 ms`）
    - `Python/ceval.c`: `266 MB / 2,469 ms`（上限 `1,536 MB / 4,000 ms`）
- **全体回帰ゲート**:
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff: 0 diff lines across 2 Scheme suites (baseline=90c946f, engine=gosh)`）
  - `make test_verify_regression`: **73 passed, 0 failed**
