---
ID: 1345
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom typed_lir 依存長スライス契約（bytes[len_reg]）＆ C11 _Atomic / Synapse 並行チャネル向けデータ競合フリー Meets 拡張 (ID: 1345)

## 1. 概要 / Summary
[typed_lir.scm](../../src/axiom/typed_lir.scm)（[Issue #1044](./closed/1000-1499/1044-implement-typed-lir-capability-contracts-and-meets-verifier.md) / [Issue #1045](./closed/1000-1499/1045-connect-capability-unary-facts-to-dag-symexec-and-strict-equiv-of-meets.md)）により、`define-lir-contract` の `:borrow` ケイパビリティ検査と `equiv_of_meets` 厳密合成が稼働している。

しかし現状の [typed_lir.scm](../../src/axiom/typed_lir.scm)（L64）には実運用上の大きな制約が 2 つ残っている。
1. **定数長ボローのみ対応**: `%tl-valid-borrow-entry?` が `(integer? (cadr nb))` を要求しているため、`bytes[N]`（コンパイル時定数サイズ）しか記述できず、実コード（C99 配列処理・FFI `bytes-slice`・LZ4/JSON/SHA-256 コーデック・Safe Rust 輸出）の大部分を占める **レジスタ依存の動的长スライス `bytes[len_reg]`** を契約化できない。
2. **並行メモリ契約の欠如**: C11 `_Atomic` 演算（`%c-atomic-load` / `store` / `cmpxchg` / `fetch-op`）および Synapse 並行チャネルの所有権移動（送信後の再アクセス禁止）に対する `:atomic` / `:owned` ケイパビリティとデータ競合フリー `Meets` 検証が未対応。

本 Issue ではこれらを拡張し、可変長バッファ処理および並行・マルチスレッドコードまで `Meets` + `TotalEquiv` の保証対象へ取り込む。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [Issue #1044 (Typed LIR Capability Contracts & Meets Verifier)](./closed/1000-1499/1044-implement-typed-lir-capability-contracts-and-meets-verifier.md)
  - [Issue #1045 (Capability Unary Facts to DAG Symexec & Strict equiv_of_meets)](./closed/1000-1499/1045-connect-capability-unary-facts-to-dag-symexec-and-strict-equiv-of-meets.md)
- 連携 Issue:
  - [Issue #1333 (Proof-Carrying Safe Rust ソース輸出バックエンド)](./closed/1000-1499/1333-proof-carrying-safe-rust-source-export-backend.md)
  - [Issue #1339 (define/verified 篩型契約 DSL)](./closed/1000-1499/1339-axiom-define-verified-refinement-types-and-hybrid-bce.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [typed_lir.scm](../../src/axiom/typed_lir.scm)
- [ ] [normalize.scm](../../src/axiom/equiv/normalize.scm)
- [ ] [simulation.scm](../../src/axiom/equiv/simulation.scm)
- [ ] [diff_logic.scm](../../lib/proteus/axiom/diff_logic.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] `tests/axiom/test_axiom_typed_lir.scm`（拡充）
- [ ] `tests/axiom/test_axiom_equiv_of_meets.scm`（拡充）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1345-axiom-typed-lir-dynamic-slice-and-concurrent-meets`

> （`polish-issue` フェーズで詳細化予定）

1. [typed_lir.scm](../../src/axiom/typed_lir.scm) の `:borrow` 構文を拡張し、`(borrow base len-reg ro|rw)`（象徴長スライス、`len-reg >= 0`・アドレス加算オーバーフロー防止前提付き）を受理し、ループ添字 `0 <= i < len-reg` に対する境界証明を [diff_logic.scm](../../lib/proteus/axiom/diff_logic.scm) と連携して検証する。
2. 依存長ボローの非重複事実（`[p, p + len_p) ∩ [q, q + len_q) = ∅`）を [normalize.scm](../../src/axiom/equiv/normalize.scm) の Read-over-Write 簡約へ自動供給し、厳密 `equiv_of_meets` 合成へ接続する。
3. C11 `_Atomic` のメモリ順序（Acquire/Release/SeqCst）と非アトミック競合アクセス検出、および Synapse チャネル所有権転送後の use-after-send 拒否ルール（`AXIOM-MEETS-004`）を `Meets` 検査へ追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 可変長スライス（`bytes[len_reg]`）を用いたループ処理（例：バッファコピー・ハッシュ・パーサ走査）が `Meets` および `equiv_of_meets` を PASS し、境界外アクセス（`len_reg` 超過・負インデックス）が `AXIOM-MEETS-001` で拒否されること
- [ ] 共有データへの非アトミック競合書込みおよびチャネル送信後の再アクセスが `AXIOM-MEETS-004` で Fail-Closed 拒否されること
- [ ] `make test_axiom_typed_lir`、`make test_axiom_equiv_of_meets`、`make verify_kernel_boundary`、`./bootstrap.sh` がすべて PASS すること
