---
ID: 1358
種別: Feature
優先度: High
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] Axiom equiv 事前条件付き書き換え補題 DSL (define-rewrite-lemma ...) ＆ bv_solver / LRAT による補題健全性自動証明ゲート (ID: 1358)

## 1. 概要 / Summary
現行の [normalize.scm](../../../../src/axiom/equiv/normalize.scm)（L50）には無条件の 3 引数登録関数 `(proof-register-rewrite-lemma! name lhs rhs)` のみが存在し、以下の重要な課題がある。

1. **事前条件付き補題が記述できない**: 実用的なビット演算・飽和演算・整数変換の最適化（例：`0 <= x < 2^16` のときだけ成り立つ変形や、非負整数でのシフトと除算の等価性）に必要な `#:when <precondition>` ガード付き補題を表現・適用できない。
2. **補題自体の健全性（Soundness）が自動検査されていない**: ユーザーや AI エージェントが誤った書き換え補題を登録した場合、そのまま正規化へ適用されると偽の等価性証明（健全性崩壊）を引き起こすリスクがある。

本 Issue では、事前条件付き **`(define-rewrite-lemma name (forall (x ...) #:when pre (= lhs rhs)))`** DSL を実装し、登録時に必ず内蔵 [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm) ＋ [lrat_checker.scm](../../../../src/axiom/equiv/lrat_checker.scm) で `pre => (lhs = rhs)` の妥当性を自動証明（失敗時は反例付き拒否）する健全性ゲートを構築する。

> **注記（リーダ仕様）**: Proteus リーダは `#:when` を `:when` として正規化するため（[semantics_dsl.scm](../../../../src/axiom/semantics_dsl.scm) と同規約）、パーサは `#:when` と `:when` の双方を受け付ける。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-46 埋込み証明検証器 ＆ 関係的等価性検証アーキテクチャ](../../../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [normalize.scm](../../../../src/axiom/equiv/normalize.scm)
  - [audit.scm](../../../../src/axiom/equiv/audit.scm)
  - [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm)
- 連携 Issue:
  - [Issue #1343 (bv_solver / symexec の演算カバレッジ拡張)](./1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)
  - [Issue #1356 ((proteus axiom equiv) R7RS 汎用ライブラリ化)](./1356-proteus-axiom-equiv-standalone-r7rs-library-api.md)
  - [Issue #1357 (O(1) Hash-Consing DAG ＆ キャリー伝播正規化)](./1357-axiom-equiv-o1-hash-consing-dag-and-carry-normalizer.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [normalize.scm](../../../../src/axiom/equiv/normalize.scm) — ガード付き補題レジストリ（`*proof-rewrite-lemmas*` を 4 要素 `(name lhs rhs guard)` 化）、`*axiom-formula-solver*` フック、DSL パーサ（`axiom-parse-rewrite-lemma`）、捕獲回避パターンマッチ・代入、ガード含意判定、`axiom-define-rewrite-lemma!` 健全性ゲート、3 引数 `proof-register-rewrite-lemma!` 後方互換、`equiv-norm-expr-with-assumptions`、循環・ステップ予算停止ガード（`*proof-equiv-max-lemma-steps*`・visited-set・対称自己ループ拒否）
- [x] [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm) — ロード時に `axiom-register-formula-solver!` 経由で `axiom-bv-check-formula` を `*axiom-formula-solver*` へ登録（既存の `axiom-register-implication-solver!` と同パターン）
- [x] [simulation.scm](../../../../src/axiom/equiv/simulation.scm) — `%sim-parse-lemmas` を拡張し、ガード付き `(name (forall (x ...) [#:when pre] (= lhs rhs)))` 形式を受理
- [x] [kernel.scm](../../../../src/axiom/equiv/kernel.scm) — `axiom-equiv-verify` の `ploop` に最小限（ネット 0 行増）のフックを追加し、分岐パス条件 `pc1` を `equiv-norm-expr-with-assumptions` 経由で渡す（360 行の TCB ラチェット上限を厳守。`lrat_checker.scm` / `obs_spec.scm` / `security_check.scm` は無変更）
- [x] [audit.scm](../../../../src/axiom/equiv/audit.scm) — `%audit-verify-single-lemma` を拡張し、`(define-rewrite-lemma name (forall (x ...) [#:when pre] (= lhs rhs)))` およびガード付き `forall` 形式に対して `axiom-check-precondition-sat` 非空虚性検査と `axiom-bv-check-formula` 健全性証明の双方を実行
- [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm) — SAST ルール `'AXIOM-LEMMA-UNSOUND`（`"CWE-345"`）と診断フックを登録し、非健全・空虚補題の登録時に具体反例付きの構造化診断 `AXIOM-LEMMA-UNSOUND` を出力
- [x] [equiv.sld](../../../../lib/proteus/axiom/equiv.sld) / [equiv_api.scm](../../../../lib/proteus/axiom/equiv_api.scm) — スタンドアロン `(proteus axiom equiv)` から `axiom-define-rewrite-lemma!`、`proof-register-guarded-rewrite-lemma!`、`proof-register-rewrite-lemma!`、`axiom-clear-rewrite-lemmas!`、`axiom-registered-rewrite-lemmas`、`equiv-norm-expr`、`equiv-norm-expr-with-assumptions` を公開（`*proof-seal-cap*` は非公開を維持）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk) — `test_axiom_rewrite_lemmas` ターゲットを追加し、`tests/axiom/test_axiom_rewrite_lemmas.scm` を `lint_sexpr` および `IR_VERIFY_CORE_18_TARGETS` / `test_fast` に登録
- [x] [test_axiom_rewrite_lemmas.scm](../../../../tests/axiom/test_axiom_rewrite_lemmas.scm)（新規）
- [x] [test_proteus_axiom_equiv_lib.scm](../../../../tests/axiom/test_proteus_axiom_equiv_lib.scm) — スタンドアロン `(proteus axiom equiv)` のガード付き補題スモーク検証を追加

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1358-axiom-guarded-rewrite-lemma-dsl`

### 4.1 脅威分析・セキュリティ要件 (Threat Model & Security Requirements)
| 脅威ベクトル | CWE | 対策・要件 |
| :--- | :---: | :--- |
| **Soundness Poisoning（非健全補題による偽証明）** | CWE-345 | 登録時に厳密な 64-bit `axiom-bv-check-formula` ＋ [lrat_checker.scm](../../../../src/axiom/equiv/lrat_checker.scm) で `pre => (lhs = rhs)` を自動証明。`'invalid`（具体 64-bit 反例付き）および `'unknown`（タイムアウト等）はいずれも `AXIOM-LEMMA-UNSOUND` で Fail-Closed 拒否する。 |
| **Vacuous Truth Bypass（矛盾事前条件による空虚真）** | CWE-345 | `#f`、`(and (<u x 5) (>u x 10))`、`(= x (+ x 1))` などの矛盾した `pre` は `pre => (lhs = rhs)` を空虚に真にしてしまう。登録前に `(pre => #f)` が `'valid` でないこと（充足可能性）を検査し、空虚な事前条件は `AXIOM-LEMMA-UNSOUND` / `AXIOM-VACUOUS-PRECOND` で拒否する。 |
| **Non-Termination / 無限書き換えループ** | CWE-400 / CWE-835 | 交換律（`(+ x y) -> (+ y x)`）・膨張規則・相互逆規則（`A -> B` かつ `B -> A`）による無限ループを防止するため、(a) 登録時の恒等・対称リネーミング自己ループ拒否（`cyclic-rewrite-lemma`）、(b) `%equiv-norm-core-d` の visited-term 循環検出、(c) `*proof-equiv-max-lemma-steps*`（32）＋ `lemma-depth`（8）＋ `fuel-box` 消費の三重ガードで Fail-Closed 停止する。 |
| **変数捕獲・禁止マーカー混入** | CWE-345 / CWE-20 | 自由シンボルやレジスタ名がパターン変数として誤捕獲されることや、`sorry` / `admit` / `:assume` の混入を防止する。全称束縛変数 `(x ...)` は正規化名 `?x` へ α 変換し、重複束縛、`rhs` / `pre` 内の未束縛メタ変数、禁止マーカーを登録時に拒否する。 |
| **TCB 肥大化・ケイパビリティ漏洩** | CWE-807 / CWE-269 | `verify_tcb_ratchet`（合計 `<= 1600` 行・禁止シンボル 0 件）を維持し、[equiv.sld](../../../../lib/proteus/axiom/equiv.sld) から `*proof-seal-cap*` 等を絶対にエクスポートしない。 |

### 4.2 ステップ別実装手順 (Step-by-Step Changes)
1. **フックとガード付き補題表現の導入（[normalize.scm](../../../../src/axiom/equiv/normalize.scm)・[bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm)）**: 完了
2. **DSL パーサ・捕獲回避マッチ・ガード評価（[normalize.scm](../../../../src/axiom/equiv/normalize.scm)・[kernel.scm](../../../../src/axiom/equiv/kernel.scm)）**: 完了
3. **登録時健全性ゲート（[normalize.scm](../../../../src/axiom/equiv/normalize.scm)）**: 完了
4. **停止性・循環書き換えガード（[normalize.scm](../../../../src/axiom/equiv/normalize.scm)）**: 完了
5. **監査・シミュレーション・SAST ルール・R7RS 公開 API 統合**: 完了
6. **単体・回帰テスト整備（[test_axiom_rewrite_lemmas.scm](../../../../tests/axiom/test_axiom_rewrite_lemmas.scm)・[mk/test_compiler.mk](../../../../mk/test_compiler.mk)）**: 完了

> **セルフホスト制約**: コンパイラソースは 2 引数 `+` / `*` のみ、ローカル `set!` 禁止、`car` / `cdr` の第一級使用禁止、ドット可変長引数禁止、ゼロ Gauche 依存（`make lint_sexpr` / `make verify_zero_gauche` 準拠）を厳守。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 事前条件付き補題（`#:when` / `:when` 両表記対応、例：`0 <= x < 65536` でのビットトリック・非負 `sar`/`shr` 等価）が `pre` 成立パスでのみ適用され、不成立パスでは適用されないこと
- [x] 誤った補題（ガード不足を含む）および矛盾事前条件（空虚真）を持つ補題が `AXIOM-LEMMA-UNSOUND` と具体 64-bit 反例（または `vacuous-precondition` 理由）で確実に Fail-Closed 拒否されること
- [x] 直接循環規則（交換律等）が登録時に拒否され、相互逆補題が `visited` 集合とステップ予算内でハングせず安全に停止すること
- [x] 既存 3 引数 `proof-register-rewrite-lemma!`・`--audit-axioms`・`(proteus axiom equiv)` スタンドアロンライブラリの後方互換性が保たれ、新規テスト `test_axiom_rewrite_lemmas` が 100% PASS すること
- [x] `make test_axiom_rewrite_lemmas test_axiom_audit test_proof_equiv_v2 test_axiom_kernel test_axiom_bv_solver test_axiom_hash_consing_dag test_axiom_simulation test_proteus_axiom_equiv_lib` がすべて PASS すること
- [x] `make verify_tcb_ratchet verify_kernel_boundary verify_zero_gauche lint_sexpr verify_md_links` がすべて PASS すること（TCB 合計 `<= 1600` 行・禁止シンボル 0 件）
- [x] `./bootstrap.sh && make -j4 jit cng vm`（3-stage `stage2 == stage3`）、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression` がすべて PASS すること

---

## 6. 実装・検証サマリー / Implementation & Verification Summary
- **主な修正点**:
  - `#:when` キーワード認識（`%equiv-kw-when?`）で Proteus リーダの `:when` と Gauche の非インターン化シンボル `"when"` の双方に対応（素の `'when` シンボルは誤認識しない）
  - `%equiv-norm-reg-in-pred` で `(pred <cc> <cmp>)` の条件コード `<cc>`（`%jb` 等）を `(sym-in %jb)` 化しないよう除外し、分岐パス条件 `pc1` を用いた `axiom-equiv-verify` のパス感度付き正規化を実現
  - `%equiv-collect-free-operands` を追加し、`rhs` / `pre` 内の `?` 接頭辞なしの未束縛自由変数（例：`(<u y 10)`）も `unbound-pattern-var` として拒否
  - `kernel.scm` はネット 0 行増で `verify_tcb_ratchet`（`1473/1600` 行・禁止シンボル 0 件）を維持
- **検証結果**:
  - `test_axiom_rewrite_lemmas`: **49 / 49 PASS**
  - `test_proteus_axiom_equiv_lib`: **8 / 8 PASS**（全 5 実行モード各 **13 / 13 PASS**、`*proof-seal-cap*` 非公開維持）
  - `test_proof_equiv_v2`: **20 / 20 PASS** / `test_axiom_audit`: **29 / 29 PASS** / `test_axiom_kernel`: **53 / 53 PASS** / `test_axiom_simulation`: **52 / 52 PASS** / `test_axiom_bv_solver`: **70 / 70 PASS** / `test_axiom_hash_consing_dag`: **PASS**
  - `verify_tcb_ratchet`: **PASS**（`total=1473/1600 lines, 0 forbidden symbols`） / `verify_kernel_boundary`: **PASS** / `lint_sexpr`: **810 file(s) PASS**
  - 3-stage `./bootstrap.sh && make -j4 jit cng vm`: **PASS**（全 18 モジュール・`proteus_kernel_stdlib`・ELF 完全一致、SHA-256: `e24497dc3dd3409d55423bfa134501680ed9775a2940fb1eb696d915f7ca6e35`、`15,922,808 B`）
  - `./build/verify_public_claims --sync`: 同期済み
  - `SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression`: **PASS**
