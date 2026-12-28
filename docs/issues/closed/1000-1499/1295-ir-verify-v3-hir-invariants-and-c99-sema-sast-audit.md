---
ID: 1295
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] IR 検証 Phase V3: HIR 盲点の解消（Scheme 040〜120 不変条件＆前後評価オラクル・C99 sema 型付き AST / Self-SAST 監査） (ID: 1295)

## 1. 概要 / Summary
Scheme フロントエンド（`040_analysis`〜`120_alias_escape`）および C99 フロントエンド（`sema.scm` 型付き AST）に残っていた **HIR 層の検証盲点** を解消した（IR 検証 **Phase V3**）。

コードベース実態調査で確認されたギャップを以下のとおり解決した。
- **Scheme HIR 検証ギャップ解消**: [verifier.scm](../../../../src/core/verifier.scm) に 5 つの O(N) 不変条件チェッカー（`verify-cp0-ast`・`verify-lvn-ast`・`verify-rtyper-ast`・`verify-contify-ast`・`verify-alias-escape-ast`）を追加し、[pass_manager.scm](../../../../src/core/pass_manager.scm)（`pass-050-cp0` / `060-lvn` / `090-rtyper` / `100-contify` / `120-alias-escape`）および [module_header.scm](../../../../src/core/module_header.scm) に接続。さらに燃料制限付き HIR 参照評価器と SRFI 252 PBT（[test_hir_verify_v3.scm](../../../../tests/compiler/test_hir_verify_v3.scm)）で `030 → 050 → 060 → 070 → 090 → 100 → 110 → 120` の値・副作用トレース等価性と 5 種故障注入負例を検証した。
- **C99 HIR 型付き AST ＆ SAST ギャップ解消**: [c_lang.scm](../../../../src/frontends/c99/c_lang.scm) の `verify-c99-ast` を `*c99-verify-typed-unit-hook*` 経由で拡張し、[sema.scm](../../../../src/frontends/c99/sema.scm) に `verify-c99-typed-unit`（解決済み型・`lvalue`・構造体／共用体サイズ＆2 冪整列＆フィールド境界・SysV ABI 分類）を実装・登録（[c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) 公開）。さらに [sast.scm](../../../../src/core/sast.scm) の `sast-audit-c99-ast` を `c-typed-unit` 対応（`c-fn-ref`・`c-str-val`・`c-unop neg`・末尾 `<source-span>` 除去・負サイズ／定数配列 OOB 検査）へ強化し、[c_driver.scm](../../../../src/driver/c_driver.scm) の `sema` 直後へ配線した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-11 多言語フロントエンド（C99/Scheme）共通基盤 ＆ 構文・意味解析・CTFE 設計書](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提 Issue:
  - [Issue #1293 (Phase V1: 既存 SAST/DAST/Axiom の CI 統合・ゼロ Gauche 化・--verify-ir CLI)](./1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md)
  - [Issue #1294 (Phase V2: MIR/LIR O(V+E) 事後チェッカー＆実パス→Axiom 自動検証ブリッジ)](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
- 後続 Issue:
  - [Issue #1296 (Phase V4: Axiom Proof-Carrying 最適化＆IR 直接ミューテーション DAST)](../../1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)

---

## 3. セキュリティ・脅威モデル・制約 / Security, Threat Model & Constraints

| 脅威ベクトル / CWE | 対象 | 必須防御策 / Fail-Closed 規約 |
| :--- | :--- | :--- |
| **CWE-134 / 190 / 195 / 20** | C99 `sema` 型付き AST + `sast-audit-c99-ast` | 型解決済み AST を対象にフォーマット文字列注入（`SAST-CWE-134`）、整数オーバーフロー（`SAST-CWE-190`）、符号有無混同（`SAST-CWE-195`）、負サイズ引数・定数 OOB 配列添字（`SAST-CWE-20`）、危険関数（`SAST-MACRO-001`）を検出し、OASIS SARIF 2.1.0 形式で決定論出力＆Fail-Closed 拒否。 |
| **CWE-758**（変数捕捉・エスケープ解析誤り） | Scheme `050`/`060`/`090`/`100`/`120` | 重複束縛・LVN 一時変数スコープ/副作用バリア・fixnum/flonum 表現混同・継続化後の非エスケープ/局所末尾位置整合・スタック割当変数のエスケープを O(N) で検証。 |
| **CWE-400**（無限再帰・AST 膨張） | HIR 参照評価器・SRFI 252 PBT | 参照評価器に厳格な Fuel カウンタ（ステップ上限 5000 / 試験 200）と決定論 PRNG シード（`1295, 2026`）を持たせ、無限再帰時に `(fuel-exhausted)` で安全停止。 |
| **カーネル境界・Wasm・自己ホスティング制約** | 全変更ファイル | `nm zero-embed: 0`、`proteus-codegen-preview.wasm < 7.50 MiB`、`proteus-compiler.wasm < 10.00 MiB`（`+0 B`）、`verify_wasm_stubs_parity`、`check_scheme_no_diff`（`0 diff`）、`lint_sexpr`、`verify_zero_gauche`、`BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3`）を達成。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [verifier.scm](../../../../src/core/verifier.scm)
- [x] [pass_manager.scm](../../../../src/core/pass_manager.scm)
- [x] [sast.scm](../../../../src/core/sast.scm)
- [x] [c_lang.scm](../../../../src/frontends/c99/c_lang.scm)
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm)
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [Makefile](../../../../Makefile)
- [x] [test_hir_verify_v3.scm](../../../../tests/compiler/test_hir_verify_v3.scm)（新規：HIR 参照評価器＆SRFI 252 PBT＆故障注入負例）
- [x] [test_c99_sema_sast_v3.sh](../../../../tests/c99/test_c99_sema_sast_v3.sh)（新規：型付き AST 監査＆SARIF 2.1.0 スキーマ検証）

---

## 5. 詳細実装内容 / Implementation Summary
### Step 5.1: Scheme HIR 5 大不変条件チェッカー追加
- [verifier.scm](../../../../src/core/verifier.scm) に以下の O(N) 不変条件チェッカーを追加し、`verify-pass-output` および [pass_manager.scm](../../../../src/core/pass_manager.scm) から `--verify-ir=fast|full` 時に自動ディスパッチ：
  1. `verify-cp0-ast`（`pass-050-cp0`）：糖衣構文残存禁止・`let`/`letrec` 同一 rib 重複束縛禁止・`lambda` 仮引数妥当性・`set!`/`if`/空 `(begin)` 検証。
  2. `verify-lvn-ast`（`pass-060-lvn`）：LVN 一時変数（`%lvn`/`lvn_`/`_lvn_`）の定義支配・`set!` 禁止・副作用ミューテータ束縛禁止（バリア整合）。
  3. `verify-rtyper-ast`（`pass-090-rtyper`）：二重ボックス／アンボックス禁止・`%raw-*` と `%f*` の fixnum/flonum 表現混同検出・アリティ整合。
  4. `verify-contify-ast`（`pass-100-contify`）：`residual-fn-escapes?` を `%cont-call` 対応化し、非エスケープ・アリティ・継続ごとの局所末尾位置整合（`%ver-conts-mark-nontail` により [list.scm](../../../../lib/core/list.scm) `%apply-string-append-list` 等の `let` RHS `%cont-fun` を正確に許容）・トップレベルフォーム列対応を実装。
  5. `verify-alias-escape-ast`（`pass-120-alias-escape`）：`verify-closure-ast` 連携・スタック割当変数（`%stack-cons`/`%make-stack-closure`/`%stack-vector`/`:stack-alloc`）の末尾返却・グローバル代入・ヒープ書込・ヒープクロージャ捕捉を禁止。

### Step 5.2: HIR 参照評価器 ＆ SRFI 252 前後等価性 PBT
- 新規 [test_hir_verify_v3.scm](../../../../tests/compiler/test_hir_verify_v3.scm)（`make test_hir_verify_v3`）で、Fuel 上限付き HIR 参照評価器と SRFI 252 `test-property/shrink` を用い、決定論コーパス 7 本＋ランダム 24 試行の `030 → 050 → 060 → 070 → 090 → 100 → 110 → 120` 値・副作用トレース等価性、5 チェッカー計 17 件の故障注入負例、および無限再帰 `(fuel-exhausted)` 停止を確認（**26/26 PASS**）。

### Step 5.3: C99 `sema` 後 `verify-c99-ast` 拡張と配線
- [c_lang.scm](../../../../src/frontends/c99/c_lang.scm) に `*c99-verify-typed-unit-hook*` と `register-c99-typed-verifier!` を追加し、スタンドアロン `test_c99_parse_sema_standalone`（ELF 境界 `∅`）を保ったまま `verify-c99-ast` を `c-typed-unit` へ拡張。
- [sema.scm](../../../../src/frontends/c99/sema.scm) に `verify-c99-typed-unit`（構造体／共用体サイズ・2 冪整列・フィールド境界・SysV ABI 分類・解決済み `c-typed` 型・未解決 `c-typedef-name` 不在・`lvalue` 妥当性）を実装し、[c_driver.scm](../../../../src/driver/c_driver.scm) `%c99-fe-sema-lower-phase` の `sema` 直後で `--verify-ir=fast|full` 時に Fail-Closed（`C99-VERIFY-002`）実行。

### Step 5.4: 型付き AST `sast-audit-c99-ast` ＆ SARIF 2.1.0 検証
- [sast.scm](../../../../src/core/sast.scm) `sast-audit-c99-ast` を `c-typed-unit` 対応へ強化。実 `sema` 出力の AST 検証で判明した `c-fn-ref`（callee）・`c-str-val`（文字列リテラル）・`c-unop neg`（単項マイナス）・`c-call` 末尾 `<source-span>`・`c-implicit-cast` 越しの `c-array` 長さ取得に対応し、`SAST-CWE-134` / `SAST-MACRO-001` / `SAST-CWE-195` / `SAST-CWE-190` / `SAST-CWE-20`（負サイズ・定数配列 OOB）を精密検出。
- 新規 [test_c99_sema_sast_v3.sh](../../../../tests/c99/test_c99_sema_sast_v3.sh)（`make test_c99_sema_sast_v3`）で、正例 `clean.c`（`fast`/`full`＋空 SARIF 2.1.0）、全 5 ルール負例 6 件（Fail-Closed 拒否＋SARIF 2.1.0 妥当性）、および `verify-c99-typed-unit` 故障注入ユニットテストを検証（**17/17 PASS**）。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `src/core/verifier.scm` の 5 つの HIR 不変条件チェッカー（`verify-cp0-ast` / `verify-lvn-ast` / `verify-rtyper-ast` / `verify-contify-ast` / `verify-alias-escape-ast`）が実装され、`--verify-ir=fast|full` に接続されること
- [x] `make test_hir_verify_v3`（`030 -> 050 -> 060 -> 070 -> 090 -> 100 -> 110 -> 120` SRFI 252 等価性 PBT ＋ 5 種故障注入負例）が 100% PASS すること
- [x] `c_driver.scm` で `sema.scm` 後の拡張 `verify-c99-ast` および型付き `sast-audit-c99-ast` が接続され、`make test_c99_sema_sast_v3`（SARIF 2.1.0 検証含む）が 100% PASS すること
- [x] 必須品質ゲート一式がすべて PASS すること

---

## 7. 検証結果サマリー (Verification Summary)

| 検証ゲート / コマンド | 結果 | 観測メトリクス |
| :--- | :---: | :--- |
| `make test_hir_verify_v3` | PASS | **26 passed, 0 failed**（コーパス 7 本、SRFI 252 PBT 24 試行、故障注入 17/17、Fuel 停止） |
| `make test_c99_sema_sast_v3` | PASS | **PASS=17, FAIL=0**（正例 `fast\|full`＋SARIF 2.1.0、5 ルール負例 6 件、`verify-c99-typed-unit` 故障注入） |
| `make test_c99_parser test_c99_parse_sema_standalone` | PASS | **16/16**（ELF 境界 3/3 `∅`、`proteus-cc.wasm` `6.06 MiB`） |
| `make test_ir_verify_fast` | PASS | **PASS=25, FAIL=0**（Scheme / C99 -O2 `off\|fast\|full` 一致、asm 完全一致） |
| `make test_ir_verify_v2_bridge` | PASS | **38 passed, 0 failed** |
| `make test_post_pass_checkers` | PASS | **32 passed, 0 failed** |
| `make test_self_sast` / `make self_sast` | PASS | **37/37** / **0 violation(s)** |
| `make test_sast_dast_advanced` | PASS | **49 passed, 0 failed** |
| `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` | PASS | **701 file(s)** balanced / **27** lint tests / **202 `.sld`**, **86 `.scm`** |
| `BOOTSTRAP_JOBS=2 ./bootstrap.sh` | PASS | Stage 0a `0 violation(s)`, Stage 0b `total-proved=5`, Stage 0c `49/49`, 全 14 モジュール＆`stage2-modular == stage3-modular` **bit-exact** (`SHA-256: 17f7adf427b1f48969085dbe14f302e4d8743e24a361f4b20994b9b168038cb7`, `12,491,952 B`) |
| `make sync_public_claims && python3 scripts/verify_public_claims.py --check` | PASS | `fib_30=1.81 ms`, `loop_10m=0.31 ms`, `ELF=11,400 B` |
| `make verify_kernel_boundary verify_compiler_kernel_boundary` | PASS | `nm zero-embed: bin/proteus=0, bin/proteus-vm=0` |
| `make verify_wasm_stubs_parity` | PASS | `21 / 30 / 3` stubs, `11` slim passes |
| `make check_scheme_no_diff` | PASS | **0 diff lines** across 2 Scheme suites (`baseline=2560354`) |
| `make test_proteus_codegen_preview_wasm_e2e` | PASS | **7,531,550 B (7.18 MiB < 7.50 MiB)**, `imports=4`, 全 7 グループ PASS |
| `make test_proteus_compiler_wasm_e2e` | PASS | **9,313,712 B (8.88 MiB < 10.00 MiB)**, `imports=4`, 全 12 グループ PASS（`+0 B`） |
| `make test_c99_large_tu_budget` | PASS | `rss=328MB (cap 512MB)`, `time=3486ms (cap 15000ms)`, 4-way `sum_rss=1316MB`, `C99-PARSE-001 356ms`, `O(1) string-length 20ms` |
| `bash .githooks/pre-commit` | PASS | Static/lint/traceability/public-claims/pages/residual checks PASS |
