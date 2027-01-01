---
ID: 1345
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Axiom typed_lir 依存長スライス契約（bytes[len_reg]）＆ C11 _Atomic / Synapse 並行チャネル向けデータ競合フリー Meets 拡張 (ID: 1345)

## 1. 概要 / Summary
[typed_lir.scm](../../../../src/axiom/typed_lir.scm)（[Issue #1044](./1044-implement-typed-lir-capability-contracts-and-meets-verifier.md) / [Issue #1045](./1045-connect-capability-unary-facts-to-dag-symexec-and-strict-equiv-of-meets.md)）を拡張し、レジスタ依存の動的长スライス `bytes[len_reg]` および C11 `_Atomic` / Synapse 並行チャネル所有権移動（`:atomic` / `:owned`）のデータ競合フリー `Meets` 検証（`AXIOM-MEETS-001` / `AXIOM-MEETS-004`）を実装した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../../../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [Issue #1044 (Typed LIR Capability Contracts & Meets Verifier)](./1044-implement-typed-lir-capability-contracts-and-meets-verifier.md)
  - [Issue #1045 (Capability Unary Facts to DAG Symexec & Strict equiv_of_meets)](./1045-connect-capability-unary-facts-to-dag-symexec-and-strict-equiv-of-meets.md)
- 連携 Issue:
  - [Issue #1333 (Proof-Carrying Safe Rust ソース輸出バックエンド)](./1333-proof-carrying-safe-rust-source-export-backend.md)
  - [Issue #1339 (define/verified 篩型契約 DSL)](./1339-axiom-define-verified-refinement-types-and-hybrid-bce.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [typed_lir.scm](../../../../src/axiom/typed_lir.scm) — `%tl-valid-borrow-entry?`（象徴長 `len_reg` ＆ `atomic`/`owned`）、`%tl-check-borrow-exclusivity`（`rw`/`owned` 排他）、`%tl-check-mem-accesses`（`proof-dl-entails?` 連携、`AXIOM-MEETS-001`）、`%tl-check-concurrent-meets`（非アトミック競合・メモリ順序不正・チャネル送信後 use-after-send 拒否、`AXIOM-MEETS-004`）、`axiom-contract->unary-facts`（`rw`/`owned` 象徴長非重複事実出力）
- [x] [test_axiom_typed_lir.scm](../../../../tests/axiom/test_axiom_typed_lir.scm) — Group 10 追加（**113/113 PASS**）
- [x] [test_axiom_equiv_of_meets.scm](../../../../tests/axiom/test_axiom_equiv_of_meets.scm) — Group 4 追加（**19/19 PASS**）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1345-axiom-typed-lir-dynamic-slice-and-concurrent-meets`

### 4.1 セキュリティ・健全性不変条件（CWE-125 / CWE-190 / CWE-362 / CWE-416）
- 象徴長 `(borrow base len-reg ro|rw|owned)` の境界制約 `0 <= off` かつ `off + width <= len-reg` を `len-reg >= 0` ＋ `:pre` の下で `proof-dl-entails?` 証明できない場合、`AXIOM-MEETS-001` で Fail-Closed 拒否。
- `:atomic` ベースへの非アトミック load/store、不正メモリ順序、および `:owned` ベースの `%channel-send` 後の再アクセス/二重送信を `AXIOM-MEETS-004` で Fail-Closed 拒否。
- TCB カーネル（`kernel.scm`）無変更、`make verify_kernel_boundary` 不変。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] 可変長スライス（`bytes[len_reg]`）が `Meets` / `equiv_of_meets` を PASS し、境界外/負オフセットが `AXIOM-MEETS-001` で Fail-Closed 拒否（`test_axiom_typed_lir` **113/113 PASS**, `test_axiom_equiv_of_meets` **19/19 PASS**）
- [x] 共有 `:atomic` への非アトミック競合アクセス・不正メモリ順序および `:owned` チャネル送信後の再アクセス/二重送信が `AXIOM-MEETS-004` で Fail-Closed 拒否
- [x] `make verify_kernel_boundary`・`make lint_sexpr`・3 段階 `./bootstrap.sh`（Stage 0a 0 violations, 0c **83/83**, `stage2-modular == stage3-modular` SHA-256: `b856cb806ba8ee4b2e2c9ff8d2ba525396020209648f79e5fb6dc1d151afd73c`, `15,870,680 B`）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）・`make test_verify_regression`（**73/73 PASS**）がすべて PASS

---

## 6. 完了記録 / Verification Results (2027-01-01)
- `make test_axiom_typed_lir`: **113/113 PASS**
- `make test_axiom_equiv_of_meets`: **19/19 PASS**
- `./bootstrap.sh && make -j4 jit cng vm && make sync_public_claims`: **PASS**（`bin/proteus-boot` SHA-256: `b856cb806ba8ee4b2e2c9ff8d2ba525396020209648f79e5fb6dc1d151afd73c`）
- `make verify_kernel_boundary`: **PASS**
- `bash .githooks/pre-commit`: **PASS**（S 式 804 ファイル, R7RS 202 `.sld` / 86 `.scm`, markdown links 110 ファイル 0 errors）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff）
- `make test_verify_regression`: **73/73 PASS**
