---
ID: 1316
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] 宣言的 S 式 SAST ルールベースエンジン基盤（ゼロ eval・head-tag 単一走査融合・外部ルールパック対応） (ID: 1316)

## 1. 概要 / Summary
現在の [sast.scm](../../../../src/core/sast.scm)（1,086 行）は検出ロジックを `define-attopass` 内に手続きとして直書きしており、ルール拡充に伴って肥大化・保守コスト増大を招きやすい。一方で Proteus はすでに `head-tag` ディスパッチ融合（`define-attopass-suite`）、`sema` 型付き AST（`c-typed-unit`）、[dataflow.scm](../../../../src/core/dataflow.scm) のデータフロー／テイント解析基盤（`sast-analyze-mir-taint`、`make-dataflow-problem` / `dataflow-analyze`）、[diagnostic.scm](../../../../src/core/diagnostic.scm) のルール台帳／SARIF 2.1.0 出力、および `*proof-seal-cap*`（[proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)）による証明事実を備えている。

これらコンパイラ事実（Fact）に対して **ゼロ `eval`・CWE-400 Fuel 上限・CWE-22 パス検証付き** の宣言的 S 式ルールエンジン（新規 [sast_rule_engine.scm](../../../../src/core/sast_rule_engine.scm)：`(sast-rule ...)` / `(define-sast-rule ...)`・外部ルールパック読込・Proof-Guided Suppression・SARIF 2.1.0 / `fix-hint` 統合）を構築し、コンパイラ本体とセキュリティ／品質ルールパックを疎結合化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10.2, §10.5.1）
  - [Issue #1295 (IR 検証 Phase V3: C99 sema 型付き AST / Self-SAST 監査)](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR 直接ミューテーション DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
- 後続ルールパック:
  - [Issue #1315 (C99 sema 後 Self-SAST バッファ境界検査拡充)](../../1315-c99-sema-sast-struct-array-memcpy-and-loop-bound-audit.md)
  - [Issue #1317 (C99 セキュリティ SAST ルールパック)](../../1317-c99-security-sast-rule-pack-memory-null-uaf-and-injection.md)
  - [Issue #1318 (Polyglot FFI / Wasm / ネットワーク境界 SAST ルールパック)](../../1318-polyglot-ffi-wasm-and-network-boundary-sast-rule-pack.md)
  - [Issue #1319 (MIR / LIR テイント・定数時間性 SAST ルールパック)](../../1319-mir-lir-taint-dataflow-and-constant-time-sast-rule-pack.md)
  - [Issue #1320 (コンパイラ自己健全性・PEG ReDoS SAST ルールパック)](../../1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [sast_rule_engine.scm](../../../../src/core/sast_rule_engine.scm)（新規）: 宣言的 S 式ルールスキーマ検証・`head-tag` インデックス・パターンマッチャ・固定述語評価器・Fuel 制限・Proof-Guided Suppression・外部ルールパック読込器
- [x] [sast.scm](../../../../src/core/sast.scm): 既存監査入口（`sast-audit-c99-ast` / `sast-audit-lir-program` / `sast-audit-scheme-forms`）からの単一走査ディスパッチ接続
- [x] [diagnostic.scm](../../../../src/core/diagnostic.scm): 宣言的ルールの `register-sast-rule!` 自動登録、`diagnostic-set-ast-path!` / `diagnostic-set-fix-hint!` / `format-diagnostics-sarif-json` 統一出力（`properties.astPath` / `properties.fixHint` 追加）
- [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm): `*proof-seal-cap*` 検証ヘルパ（`proof-valid-seal?` / `proof-seal-has-attr?` / `proof-seal-inner`）の参照接続（カーネル境界・Wasm スタブ整合維持、ファイル変更なし）
- [x] [driver.scm](../../../../src/driver/driver.scm): `--sast-rules=<path>` / `--sast-rules <path>` / `--sast-only` CLI オプション追加（CWE-22 パス検証・Fail-Closed）
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm): 同上 CLI オプション追加および `sast-audit-c99-ast`・`sast-audit-lir-program` 連携、`--sast-only` 時の早期終了
- [x] [jit.scm](../../../../src/driver/jit.scm): 統合 CLI `bin/proteus` からの `--sast-only` / `--sast-rules` 委譲転送（`%proteus-has-target-flag?` / `%proteus-has-verify-flag?`）
- [x] [module_header.scm](../../../../src/core/module_header.scm): 新規公開シンボルの export テーブル登録
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm): 新規公開シンボルの export テーブル登録
- [x] [sources.mk](../../../../mk/sources.mk): `COMPILER_BASE_CORE` へ `src/core/sast_rule_engine.scm` 追加、`WASM_COMPILER_BASE_SRCS` の `$(filter-out ...)` へ追加（ブラウザ Wasm サイズ影響 `+0 B` を維持）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk): `test_self_sast` の `LINT_SEXPR_CHECK` 対象へ `src/core/sast_rule_engine.scm` 追加
- [x] [test_self_sast.scm](../../../../tests/compiler/test_self_sast.scm): スキーマ検証・ゼロ `eval`・Fuel 超過・偽造封印・`head-tag` 融合・外部ルールパック読込の単体テスト追加（Section 8）
- [x] [test_c99_sema_sast_v3.sh](../../../../tests/c99/test_c99_sema_sast_v3.sh): `--sast-rules` / `--sast-only` / SARIF 2.1.0 出力 / CWE-22 パス拒否・CWE-94 拒否の E2E テスト追加（Group 4）

> [!NOTE]
> `src/core/sast.scm` および `src/core/sast_rule_engine.scm` は `COMPILER_BASE_CORE`（[sources.mk](../../../../mk/sources.mk)）に含まれ、`WASM_COMPILER_BASE_SRCS` で除外されているため、`proteus-codegen-preview.wasm` / `proteus-compiler.wasm` のサイズ増加は `+0 B`。

---

## 4. セキュリティ／脅威分析（Threat Analysis）
本 Issue は **外部ルールパック読込（新規外部入力経路）** および **証明ベースの警告抑止（`:suppress-if-sealed`）** を導入するため、以下を Fail-Closed で防御する。

| 脅威 (CWE) | 攻撃・誤設定ベクタ | 対策（必須要件） | 診断コード |
| :--- | :--- | :--- | :--- |
| **CWE-94**（コードインジェクション） | 外部ルールパック内の任意 Scheme 式（`(system ...)`・`(lambda ...)`・`(eval ...)` 等）を評価させられる | `eval` / `load` を一切使用しない。`read` で純粋データ S 式として読み込んだ後、固定スキーマ検証＋固定述語 allowlist のみで解釈する。未知キーワード・未知述語・非リテラル構文は Fail-Closed 拒否 | `SAST-RULE-001` |
| **CWE-400**（リソース枯渇 / DoS） | 深すぎるネスト、`...` 反復の指数バックトラック、巨大ルールパックによるコンパイル停止・OOM | 評価ステップ Fuel `*sast-rule-eval-fuel*`（既定 `50000`）、S 式ネスト上限（`<= 16`）、ルールパックファイルサイズ上限（`<= 256 KiB`）、登録ルール数上限（`<= 256`）を強制し超過時は Fail-Closed 停止 | `SAST-RULE-002` |
| **CWE-22**（パストラバーサル） | `--sast-rules=../../etc/passwd` や NUL バイト、想定外拡張子ファイルの読込 | `diagnostic-safe-output-path?` に準じた安全パス検証を実施。`..` セグメント、NUL バイト、`.scm` / `.sast` 以外の拡張子を拒否（読込不能時も Fail-Closed） | `SAST-RULE-003` |
| **CWE-807 / CWE-345**（信頼境界違反・偽造証明） | ユーザコードや未検証パスが偽の `(%proof-seal ...)` 構造を埋め込み `:suppress-if-sealed` で警告を不正抑止する | 封印の有効性は `*proof-seal-cap*` ケイパビリティ経由で `proof-valid-seal?` および `proof-seal-has-attr?` を検査する。構造だけ模倣した偽造封印は抑止を拒否し、`PROOF-CWE-807` として Fail-Closed 診断を発行 | `PROOF-CWE-807` |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1316-declarative-sast-rule-engine`

### 5.1 宣言的 S 式ルールスキーマ（`src/core/sast_rule_engine.scm`）
外部ルールファイルはトップレベルに `(sast-rule ...)` フォームの並びのみを許容する（組込ルール登録には同一データ構造を返すマクロ／手続き `define-sast-rule` と `sast-register-declarative-rule!` を提供）。

```scheme
(sast-rule
  (id "SAST-EXAMPLE-001")
  (cwe "CWE-120")
  (severity warning)            ; error | warning | note
  (target-ir c99-typed)         ; c99-typed | lir | mir | scheme
  (head-tags (c-call))          ; 単一走査ディスパッチ用インデックスキー
  (:match (c-call (c-fn-ref (or memcpy memmove)) ?dst ?src ?len))
  (:where (and (const-int? ?len) (const-< ?len 0)))
  (:suppress-if-sealed :bounds-checked) ; 任意。proof-valid-seal? 通過時のみ抑止
  (message "negative length ?len passed to copy")
  (fix-hint "Validate length ?len >= 0 before copy"))
```

### 5.2 ステップバイステップ実装内容
1. [sast_rule_engine.scm](../../../../src/core/sast_rule_engine.scm) 新規作成（Proteus self-hosting Scheme サブセット準拠・ゼロ `set!`・2 引数 `+`/`*`・ゼロ `eval`/`load`・原子的一括バリデーション後の登録）。
2. [sast.scm](../../../../src/core/sast.scm) 単一走査融合接続（`c99-typed`・`lir`/`mir`［`atto-sast-declarative-lir`］・`scheme`、`:suppress-if-sealed` / `PROOF-CWE-807` 統合）。
3. [diagnostic.scm](../../../../src/core/diagnostic.scm) SARIF 2.1.0 出力へ `properties.cwe` / `properties.astPath` / `properties.fixHint` を追加。
4. [sources.mk](../../../../mk/sources.mk)・[test_compiler.mk](../../../../mk/test_compiler.mk)・[module_header.scm](../../../../src/core/module_header.scm)・[c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)・[driver.scm](../../../../src/driver/driver.scm)・[c_driver.scm](../../../../src/driver/c_driver.scm)・[jit.scm](../../../../src/driver/jit.scm) を統合。
5. [test_self_sast.scm](../../../../tests/compiler/test_self_sast.scm) Section 8 および [test_c99_sema_sast_v3.sh](../../../../tests/c99/test_c99_sema_sast_v3.sh) Group 4 のテストを追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `src/core/sast_rule_engine.scm` が新規実装され、ゼロ `eval`（CWE-94 / `SAST-RULE-001`）・Fuel/深度/件数/サイズ上限（CWE-400 / `SAST-RULE-002`）・パス検証（CWE-22 / `SAST-RULE-003`）がすべて Fail-Closed で機能すること
- [x] 登録ルールが `head-tag` インデックスにより単一走査に融合され、SARIF 2.1.0 および `(ast-path / fix-hint)` 出力へ統一接続されていること
- [x] `:suppress-if-sealed` が `*proof-seal-cap*` 経由の `proof-valid-seal?` / `proof-seal-has-attr?` のみを受け入れ、偽造封印を `PROOF-CWE-807` で拒否すること
- [x] `--sast-rules` / `--sast-only` の正例/負例テストが [test_self_sast.scm](../../../../tests/compiler/test_self_sast.scm) および [test_c99_sema_sast_v3.sh](../../../../tests/c99/test_c99_sema_sast_v3.sh) で 100% PASS すること
- [x] 以下の品質ゲートがすべて PASS すること:
  - `make test_self_sast`
  - `make self_sast`（`0 violation(s)`）
  - `make test_c99_sema_sast_v3`
  - `make test_c99_large_tu_budget`
  - `make verify_kernel_boundary` / `make verify_wasm_stubs_parity`
  - `make check_scheme_no_diff`（`0 diff`）
  - `make lint_sexpr` / `make test_lint_sexpr`
  - `BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3` 不動点一致）
  - `bash .githooks/pre-commit`

---

## 7. 検証結果 / Verification Results
- `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（703 files balanced, `29/29` unit tests）
- `make test_r7rs_traceability`: **PASS**（202 `.sld`, 86 `.scm`）
- `make verify_wasm_stubs_parity`: **PASS**（21 / 30 / 3 stubs + 11 slim passes）
- `make test_self_sast`: **PASS**（**`81/81`**, 0 failed）
- `make self_sast`: **PASS**（**`0 violation(s)`**）
- `make test_sast_dast_advanced`: **PASS**（**`49/49`**, 0 failed）
- `make test_c99_sema_sast_v3`: **PASS**（**`30/30`**, 0 failed — Group 4 `--sast-rules`/`--sast-only`/SARIF `cwe`+`astPath`+`fixHint`/CWE-22/CWE-94 含む）
- `make test_c99_large_tu_budget`: **PASS**（single `-O`: `329MB`/`3304ms`, 4-way: `1316MB`, CWE-400: `320ms`/`158MB`, `string-length`: `20ms`）
- `make verify_kernel_boundary`: **PASS**（`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`, 0 upward refs）
- `make check_scheme_no_diff`: **PASS**（**`0 diff`** across 2 suites, baseline `44546ae`）
- 統合 CLI スモークテスト（`bin/proteus`・`bin/proteus-modular`・`bin/proteus-boot` `--sast-rules` / `--sast-only` / CWE-22 `SAST-RULE-003`）: **PASS**
- `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **PASS**（Stage 0a `0 violation(s)`・Stage 0b Proof PASS・Stage 0c `49/49`・全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` + ELF `stage2 == stage3` 完全一致 SHA-256 `c1d1109f05c9929abf7d54dcbdeefb6a4c76c53b09170dd38f543de1e8cbf78d`, `bin/proteus-boot` `12,622,256 B`）
- `python3 scripts/verify_public_claims.py --sync` + `bash .githooks/pre-commit`: **PASS**（コミット直前再実行で確認）
