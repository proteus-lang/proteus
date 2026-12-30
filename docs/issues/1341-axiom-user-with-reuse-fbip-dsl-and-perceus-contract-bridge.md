---
ID: 1341
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom ユーザー向け (with-reuse ...) FBIP DSL と Phase O3 一意性解析・define-lir-contract の直結 (ID: 1341)

## 1. 概要 / Summary
Phase O3（[Issue #1299](./closed/1000-1499/1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)）で静的一意性解析（[120c_uniqueness_region.scm](../../src/frontends/scheme/120c_uniqueness_region.scm)）および GC 互換限定 FBIP 変換（[122_fbip_reuse.scm](../../src/frontends/scheme/122_fbip_reuse.scm)）が着地したものの、これらはコンパイラ内部の自動最適化パスに留まっており、ユーザーやライブラリ作者が「このデータ更新は必ずゼロ割付・インプレース再利用（FBIP）されるべき」と明示宣言・検証できる **`(with-reuse ...)`** DSL が未実装である。

本 Issue では、Perceus 型の **`(with-reuse (binding expr) [:mode strict|fallback] body ...)`** DSL を実装し、Phase O3 の静的一意性解析と Axiom の [typed_lir.scm](../../src/axiom/typed_lir.scm)（`define-lir-contract` の排他 `:borrow rw`）へ直結することで、ゼロ割付データ構造更新の静的保証と性能退行の自動検知を可能にする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1299 (Phase O3: 静的一意性解析・GC 互換限定 FBIP・リージョン推論)](./closed/1000-1499/1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)
  - [120c_uniqueness_region.scm](../../src/frontends/scheme/120c_uniqueness_region.scm)
  - [122_fbip_reuse.scm](../../src/frontends/scheme/122_fbip_reuse.scm)
  - [typed_lir.scm](../../src/axiom/typed_lir.scm)
- 関連 Issue:
  - [Issue #1333 (Proof-Carrying Safe Rust ソース輸出バックエンド)](./closed/1000-1499/1333-proof-carrying-safe-rust-source-export-backend.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [015_dsl_expander.scm](../../src/frontends/scheme/015_dsl_expander.scm)
- [ ] [120c_uniqueness_region.scm](../../src/frontends/scheme/120c_uniqueness_region.scm)
- [ ] [122_fbip_reuse.scm](../../src/frontends/scheme/122_fbip_reuse.scm)
- [ ] [typed_lir.scm](../../src/axiom/typed_lir.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] [proof.sld](../../lib/proteus/axiom/proof.sld)
- [ ] `tests/axiom/test_with_reuse_fbip_dsl.scm`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1341-axiom-with-reuse-fbip-dsl`

> （`polish-issue` フェーズで詳細化予定）

1. `(with-reuse ...)` 構文をフロントエンドへ追加し、対象束縛に対して [120c_uniqueness_region.scm](../../src/frontends/scheme/120c_uniqueness_region.scm) の一意性・非エスケープ検証および [122_fbip_reuse.scm](../../src/frontends/scheme/122_fbip_reuse.scm) の再利用トークン生成を強制要求する。
2. `strict` モードでは共有・エスケープ・サイズ不一致によりインプレース再利用が証明できない場合に S 式 `(diagnostic 'AXIOM-FBIP-001 ...)`（エスケープ箇所・修復ヒント付き）でコンパイルエラーとし、`fallback` モードでは警告のみ出して通常ヒープ割付へ安全に降格する。
3. 証明成功時は `define-lir-contract` の排他 `:borrow rw` と `:meets-verified` 契約を自動連動させ、`PROTEUS_GC_STRESS=1` 下での安全性とワークロード純増割付 0 を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(with-reuse ...)` によるリスト・ペア・レコード・木構造更新で、証明成功時にワークロード純増ヒープ割付 0（インプレース再利用）が達成されること
- [ ] 共有参照・エスケープが存在する負例で `strict` モードが `AXIOM-FBIP-001` により Fail-Closed 拒否し、`fallback` モードが安全に通常割付へ降格すること
- [ ] `PROTEUS_GC_STRESS=1`（x86-64 / Portable C）で GC クラッシュ・参照破壊が 0 件であること
- [ ] `make test_opt_o3`、`make check_scheme_no_diff`、`make verify_kernel_boundary`、`./bootstrap.sh` がすべて PASS すること
