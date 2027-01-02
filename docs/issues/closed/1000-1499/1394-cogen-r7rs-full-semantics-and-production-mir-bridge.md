---
ID: 1394
種別: Feature
優先度: High
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] Direct Cogen（第2二村射影）の R7RS 実用意味論拡張（クロージャ・末尾再帰・多値・継続・可変束縛）＆ 既存本番 MIR/LIR パイプライン直結 (ID: 1394)

## 1. 概要 ＆ 現状コードベース調査結果 / Summary & Codebase Gap Analysis
現行の Direct Cogen エンジン（[cogen.scm](../../../../src/workbench/cogen.scm) の `cogen-lower-ast` および [scheme_interp.scm](../../../../src/workbench/scheme_interp.scm)）は、主として小規模な式木（`LIR-CONST` / `LIR-BINOP` / `LIR-IF` / `LIR-SLOT-*` 等）を独自小 LIR へ降格して `lir-eval` で評価する構成に留まっており、R7RS-small の実用機能と既存の本番 AOT/JIT パイプラインの接続に以下の具体的なギャップがあった:

1. **`src/core/eval_in_language.scm`（`proteus-codegen-preview.wasm` 除外対象）**:
   - `eval-in-stage` はすでに `lambda` / `let` / `let*` / `letrec` / named `let` / `set!` / `values`・`%values` / `call-with-values`・`%call-with-values` / `call/cc`・`%raw-call/cc` / `stage-*` をサポートしていたが、**例外処理（`guard` / `with-exception-handler` / `%with-handler` / `raise` / `raise-continuable` / `error`）および `let-values` / `let*-values`** が未実装だった。
   - `stage-normalize-to-residual-anf` は非プリミティブ形式（`lambda` / `begin` / `set!` / `%values` / `%call-with-values` / `%with-handler` / `%raw-call/cc` / `raise`）を誤って `(let-call ((app$ ...)))` でラップしていた。
2. **IR インピーダンス不一致（`L-Residual-ANF` vs 本番 `L_anf`）**:
   - `stage-poly-lower` は `L-Residual-ANF`（`atom-value`, `let-anf`, `let-call`, `if-anf`, `call-anf`）を出力する一方、既存の本番 Scheme AOT/JIT パイプラインは正規 `L_anf`（`let`, `letrec`, `lambda`, `if`, `begin`, `quote`, ボックス化 `set!`, `%values`, `%call-with-values`, `%with-handler`, `%raw-call/cc`, `raise`）を前提とする。
   - `lower-residual-anf-to-lir`（[130_lir.scm](../../../../src/lir/130_lir.scm)）は `100_contify` / `110_closure_convert` / `120_alias_escape` / `132_lir_braun_ssa` をバイパスしていたため、クロージャ・相互 `letrec`・可変捕獲ボックス化・多値・例外・継続をネイティブバックエンドへ降格できなかった。
3. **`src/workbench/cogen.scm`（`proteus-codegen-preview.wasm` 含有）**:
   - `derive-cogen-compiler` の 3 引数モードは独自小 LIR（`'tagging` / `'nanbox`）と `'stream-cps` のみで、本番 `L_anf` / `L_mir_ssa` 出力モードを持たなかった。
   - **`proteus-codegen-preview.wasm` の上限 `7.5 MiB`（`7,864,320 B`）** を厳守するため、重量級の R7RS 降格ロジックは [eval_in_language.scm](../../../../src/core/eval_in_language.scm) および [132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm) 側のフック登録に置き、`cogen.scm` には薄いディスパッチャのみを配置した。
4. **`src/workbench/scheme_interp.scm` ＆ `lib/proteus/workbench/`**:
   - `make-scheme-cogen-interp-spec`・`case-c-offline-futamura-cogen-eval-with-stats`・`stage_impl.scm`・`workbench_impl.scm` に R7RS 残余化ビルダーと本番ブリッジ連携が不足していた。

本 Issue では、Direct Cogen の残余ターゲットを既存の本番 `L_anf` / `L_mir_ssa` パイプラインへ直結し、R7RS 実用サブセット全体（クロージャ・末尾呼び出し・多値・可変束縛・例外・継続）を第2二村射影でネイティブ実行可能にした。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-22 言語ワークベンチ・Direct Cogen 設計書](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [Issue #1026 (Core ANF ステージ多相評価器 ＆ 二村射影統合)](./1026-unify-core-anf-stage-poly-evaluator-and-futamura-projections.md)
- 連携・後続 Issue:
  - [Issue #1363 (PSDS フィールド粒度 BTA ＆ Fast/Opt プロファイル)](./1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)
  - [Issue #1395 (Proteus Scheme フロントエンドの第2二村射影導出化)](../../1395-scheme-frontend-second-futamura-projection-derivation-and-self-host.md)

---

## 3. 脅威モデル・セキュリティ境界・不変条件 / Threat Model, Security Boundaries & Invariants

1. **CWE-94 / CWE-95（CSP 境界 / ステージ越境コードインジェクション）**: 生のホストクロージャ、ポート、およびリフト不可オブジェクトの `stage-lift` / 残余 `L_anf` 越境を `csp-classify-lift-violation` / `stage-csp-error?` で Fail-Closed 拒否。
2. **Tower Collapse 保証（メタ構文根絶）**: `verify-residual-anf-conformance` および `case-c-verify-tower-collapse` で `stage-now`/`stage-later`/`stage-lift`/`stage-quasiquote`/`eval-dispatch`/`gfd-lookup-slot`/`assq` 等の残骸 0 件を検証。
3. **CWE-400（無制限特殊化 / 継続・再帰 DoS）**: `eval-in-stage`, `residual-anf->production-anf`, `%wb-eval-ast`, `cogen-lower-ast` に燃料・再帰深度上限を強制し、超過時は `'depth-limit-exceeded` 等で Fail-Closed 停止。
4. **継続・例外・可変捕獲の健全性**: `100_contify` の `%raw-call/cc` / `%with-handler` 境界保護を維持し、`set!` 捕獲束縛は `eval-in-stage-let` / `let*` での非インライン化＋`desugar-box-mutated-locals`（`cons`/`car`/`set-car!`）で共有ボックス化。
5. **Wasm32 スリム予算 ＆ Scheme コード生成不変性**: `build/proteus-codegen-preview.wasm = 7,730,038 B`（`< 7,864,320 B`）、`verify_wasm_stubs_parity` PASS、`check_scheme_no_diff`（`0 diff lines`）維持。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [eval_in_language.scm](../../../../src/core/eval_in_language.scm)（`%stage-mutated-in?`・`eval-in-stage-let-env-boxed`・`guard`/`raise`/`with-exception-handler`/`error`/`let-values`/`let*-values`・`eval-in-stage-begin-prep` 副作用保持・`stage-normalize-to-residual-anf` 修正・`residual-anf->production-anf`・`cogen-compile-residual-to-mir-ssa`・`cogen-compile-residual-to-production-lir`）
- [x] [cogen.scm](../../../../src/workbench/cogen.scm)（フック登録・`cogen-lower-to-production-{anf,lir,mir}`・`derive-cogen-compiler` の `'production-{anf,lir,mir}` 薄いディスパッチャ）
- [x] [132_lir_braun_ssa.scm](../../../../src/lir/132_lir_braun_ssa.scm)（`cogen-register-production-hooks!` 登録 — スリム Wasm 除外対象）
- [x] [scheme_interp.scm](../../../../src/workbench/scheme_interp.scm)（`make-scheme-cogen-interp-spec` R7RS ルール、`case-c-compile-r7rs-to-production-{anf,lir}`、`case-c-offline-futamura-cogen-eval-with-stats` 連携）
- [x] [stage_impl.scm](../../../../lib/proteus/workbench/stage_impl.scm) / [stage.sld](../../../../lib/proteus/workbench/stage.sld)（`stage-lambda` / `stage-letrec` / `stage-values` / `stage-call-with-values` / `stage-with-handler` / `stage-raise` / `stage-call/cc` / `stage-box` / `stage-unbox` / `stage-set-box!`）
- [x] [workbench_impl.scm](../../../../lib/proteus/workbench/workbench_impl.scm) / [workbench.sld](../../../../lib/proteus/workbench.sld)（`%wb-eval-ast` R7RS 対応、`raise` の `'later` モード修正、`wb-specialize-to-anf`）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（新規公開シンボル 7 件のエクスポート）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_cogen_r7rs_production_bridge` ターゲット ＆ `LINT_SEXPR` 登録）
- [x] [test_cogen_r7rs_production_bridge.scm](../../../../tests/workbench/test_cogen_r7rs_production_bridge.scm)（新規：9 グループ・66 アサーション）
- [x] [test_cogen_r7rs_production_bridge.sh](../../../../tests/workbench/test_cogen_r7rs_production_bridge.sh)（新規：11 ケース 3 者パリティネイティブ ELF E2E）
- [x] [test_proteus_workbench_libs.scm](../../../../tests/workbench/test_proteus_workbench_libs.scm)（R7RS ステージビルダー検証追加）

---

## 5. 実装メモ / Implementation Notes
- `cogen-compile-residual-to-production-lir` では、C99 専用の `lir-finalize-frame-ir` および `%lir-main` 末尾の `.L_hot_exit_4` ジャンプを破壊する `lir-dce-program` を外し、本番 Scheme パイプライン（`pass_manager.scm`）と整合する `lir-to-mir-ssa` → `lower-mir-ssa-to-mach-lir` → `lir-peephole-optimize` に統一。これにより `11_callcc.cogen.elf` が `42` を返して正常終了することを確認。
- `08_guard` の手書き AOT 比較（`./bin/proteus build`）において、既存の `(+ 1 (raise 99))` の未到達コードパスが上流の `__safepoint_4` 未定義参照を起こしたため、3 者 ELF 比較ケースは `(guard (ex ((= ex 99) 42) (else 0)) (if (= 1 1) (raise 99) 0))` とし、`(+ 1 (raise 99))` 自体は `5.1b` で Direct Cogen 側テストとして独立保持。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Direct Cogen の `'production-anf` / `'production-lir` / `'production-mir` モードが、クロージャ・相互末尾再帰 `letrec`・多値（`values`/`call-with-values`/`let*-values`）・可変捕獲 `set!` ボックス化・例外（`guard`/`raise`/`with-exception-handler`）・`call/cc` を `070_anf` → `100_contify` → `110_closure_convert` → `120_alias_escape` → `130_lir` → `131` → `132_lir_braun_ssa` → `133` → ネイティブ x86-64 ELF へ降格できること
- [x] 残余 `L_anf` にメタ構文およびインタプリタ残骸が残存しないこと（`verify-residual-anf-conformance` ＆ `case-c-verify-tower-collapse` 全件 PASS）
- [x] `make test_cogen_r7rs_production_bridge`: **66/66 passed**、11/11 ネイティブ ELF 3 者パリティ（`Now == Direct Cogen ELF == Handwritten AOT`）PASS（`01_closure`: 42, `02_nested_closure`: 127, `03_mutual_letrec`: 11, `04_tail_sum`: 5050, `05_values`: 42, `06_let_values`: 43, `07_mutable_box`: 42, `08_guard`: 42, `09_nested_guard`: 42, `10_weh`: 42, `11_callcc`: 42）
- [x] CWE-94/95 CSP 境界違反（`stage-csp-error?`）および CWE-400 深度上限超過（`'depth-limit-exceeded`）が Fail-Closed で拒否されること
- [x] 既存ワークベンチ回帰 ＆ 自己再生固定点:
  - `test_workbench_cogen`: **PASS**
  - `test_case_c_offline_futamura_cogen`: **60/60 passed**
  - `test_quadruple_futamura_oracle`: **224/224 passed**
  - `test_residual_anf_to_lir`: **PASS**
  - `test_proteus_workbench_libs`: **PASS**（5 モード + AOT ELF + zero-embed + hot-reload）
  - `test_cogen_fixpoint`: **PASS**（21,012 ms、Scheme ＋ Mini-C 2-pass SHA-256）
- [x] Wasm32 スリム予算: `build/proteus-codegen-preview.wasm = 7,730,038 B`（`< 7,864,320 B`）、`make verify_wasm_stubs_parity` PASS
- [x] 3 段階 `./bootstrap.sh`（全 18 モジュール ＋ `proteus_kernel_stdlib` ＋ `stage2-modular == stage3-modular` SHA-256 `2338f83d8568dd7de70ae19e4cf7fa740ff994772b469cbf78f10b7cfe563779`）＋ `make -j4 jit cng vm` ＋ `make sync_public_claims && make verify_public_claims`: **PASS**
- [x] `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **0 diff lines**）、`make test_verify_regression`（**73/73 passed**）、`bash .githooks/pre-commit`: **PASS**
