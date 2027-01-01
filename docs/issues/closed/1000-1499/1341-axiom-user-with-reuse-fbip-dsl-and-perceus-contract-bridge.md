---
ID: 1341
種別: Feature
優先度: P1 (High)
カテゴリ: Axiom / FBIP / Uniqueness
ステータス: Closed
完了日: 2027-01-01
---

# [FEAT/ENH] Axiom ユーザー向け (with-reuse ...) FBIP DSL と Phase O3 一意性解析・define-lir-contract の直結 (ID: 1341)

## 1. 概要 / Summary
Perceus 型の **`(with-reuse (binding expr) [:mode strict|fallback] body ...)`** DSL を実装し、静的一意性・非エスケープ検証、ゼロ割付インプレース再利用変換（`eq?` セル同一性維持）、および Axiom `:borrow rw` 排他契約レジストリ連携を完成させた。証明不能時は `:mode strict`（既定）で `AXIOM-FBIP-001` により Fail-Closed 拒否し、`:mode fallback` では安全な通常 `let` ヒープ割付へ降格する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1299 (Phase O3: 静的一意性解析・GC 互換限定 FBIP・リージョン推論)](./1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)
  - [120c_uniqueness_region.scm](../../../../src/frontends/scheme/120c_uniqueness_region.scm)
  - [122_fbip_reuse.scm](../../../../src/frontends/scheme/122_fbip_reuse.scm)
  - [typed_lir.scm](../../../../src/axiom/typed_lir.scm)
  - [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)
  - [015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm)
  - [test_with_reuse_fbip_dsl.scm](../../../../tests/axiom/test_with_reuse_fbip_dsl.scm)
- 関連 Issue:
  - [Issue #1333 (Proof-Carrying Safe Rust ソース輸出バックエンド)](./1333-proof-carrying-safe-rust-source-export-backend.md)

---

## 3. 実装内容 / Implementation Summary
- **Branch**: `feat/1341-axiom-with-reuse-fbip-dsl`
- **[proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)**（`*proof-stats*` 10 スロット・12 PCO JSON 不変）:
  - `*proof-fbip-reuse-contracts*` / `*proof-fbip-reuse-count*` / `*proof-fbip-fallback-count*` およびアクセサ（`reset-proof-state!` で初期化）
  - `proof-parse-with-reuse`: `(with-reuse (binding init-expr) [:mode strict|fallback] body ...)` パーサ（不正構文は `AXIOM-FBIP-001`）
  - `%proof-fbip-check-escape`: クロージャ捕捉（`closure-escape`）・ヒープ格納（`heap-store-escape`）・別名共有（`alias-sharing`）・再代入（`mutated-binding`）を静的検出
  - `%proof-fbip-rewrite-pair-reuse`: 末尾位置 `(cons new-a new-d)` を `set-car!` / `set-cdr!` + セル返却のゼロ割付インプレース再利用へ変換（引数先行評価で `(cons (cdr p) (car p))` 等のスワップも安全）
  - `proof-expand-with-reuse` / `proof-expand-with-reuse-in-form`: 証明成功時に `(:borrow rw fbip-reuse)` 契約を登録、失敗時は `strict` で `AXIOM-FBIP-001` Fail-Closed、`fallback` で通常 `let` 降格、偽造 `%proof-seal` は `PROOF-CWE-807` 拒否
- **[015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm)**: トップレベル＆ネスト `with-reuse` 展開ディスパッチ（`%proof-form-has-with-reuse?` ガードで非該当フォームのオーバーヘッド 0）
- **[module_header.scm](../../../../src/core/module_header.scm)**・**[mk/test_compiler.mk](../../../../mk/test_compiler.mk)**（`test_with_reuse_fbip_dsl` & `LINT_SEXPR` 配線）
- **[test_with_reuse_fbip_dsl.scm](../../../../tests/axiom/test_with_reuse_fbip_dsl.scm)**（新規 5 グループ単体テスト）

---

## 4. 検証結果 / Verification Results
- `make test_with_reuse_fbip_dsl`: **17/17 PASS**
  - Test 1: ゼロ割付インプレースペア再利用（`eq?` セル同一性保持、`(11 . 20)` 更新、`reuse > 0`、`(:borrow rw fbip-reuse)` 契約登録）
  - Test 2: クロージャエスケープ（`closure-escape`）を `:mode strict` が `AXIOM-FBIP-001` で Fail-Closed 拒否
  - Test 3: ヒープ格納エスケープ（`heap-store-escape`）を `:mode strict` が `AXIOM-FBIP-001` で Fail-Closed 拒否
  - Test 4: `:mode fallback` が安全に通常割付へ降格（`fallback > 0`, 0 errors, `(3 . 2)` 返却）
  - Test 5: 偽造 `%proof-seal` を `PROOF-CWE-807` で Fail-Closed 拒否
- `make test_proof_dsl`: **28/28 PASS**
- `make test_opt_o3`: **50/50 + E2E ALL PASSED**（FBIP ワークロード純増割付 `1,200,024 B → 24 B` **99.998% 削減**、Region-rewind `612,000 B → 0 B` **100.000% 削減**、`PROTEUS_GC_STRESS=1` x86-64 / Portable C パリティ & 敵対的 `call/cc` / `dynamic-wind` / 例外テスト全 PASS）
- フル 3 段階 `./bootstrap.sh` + `make -j4 jit cng vm`: **PASS**
  - Stage 0a Self-SAST: `0 violation(s)`
  - Stage 0b Proof Contracts & 0-Byte Erasure: PASS
  - Stage 0c Self-DAST & 4-Way Oracle: **83/83 PASS**
  - 全 18 モジュール + `proteus_kernel_stdlib` + 最終 ELF 不動点 `stage2-modular == stage3-modular`（`bin/proteus-boot` SHA-256: `900c45cf9ad6ba3526145e2c1fcb004430eadadab7ed7da3d57bb6509086d258`, `15,746,760 B`）
- `make verify_kernel_boundary`: **PASS**（0 Layer 1 symbols、`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`、0 upward refs）
- `make sync_public_claims` + `bash .githooks/pre-commit`: **PASS**（`lint_sexpr` 799 ファイル 29/29、ゼロ Gauche、`verify_module_headers` 17/17、R7RS トレーサビリティ、`test_lint_dockerfile` 11/11、Wasm stub 署名一致、Public claims PASS、Markdown link audit 117 ファイル 0 エラー、Pages static PASS）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff lines across 2 Scheme suites）
- `make test_verify_regression`: **73/73 assertions PASS**

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `(with-reuse ...)` によるペア／リスト更新で、証明成功時に `eq?` セル同一性が維持されワークロード純増ヒープ割付 0（インプレース再利用）が達成される
- [x] 共有参照・クロージャエスケープ・ヒープ格納が存在する負例で `:mode strict` が `AXIOM-FBIP-001` により Fail-Closed 拒否し、`:mode fallback` が安全に通常割付へ降格する
- [x] 偽造 `%proof-seal` 混入が `PROOF-CWE-807` で Fail-Closed 拒否される
- [x] 証明成功時に `:borrow rw` 契約ブリッジメタデータが記録される
- [x] `make test_with_reuse_fbip_dsl`、`make test_opt_o3`、`make verify_kernel_boundary`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`./bootstrap.sh`（3 段階不動点 `stage2 == stage3`）、`make -j4 jit cng vm` がすべて PASS する
