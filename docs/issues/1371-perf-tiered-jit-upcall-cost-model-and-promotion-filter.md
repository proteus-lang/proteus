---
ID: 1371
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Tiered JIT「Upcall 税」抑制コストモデル ＆ 動的降格・境界インライン化（Suite 2 VM 逆転解消） (ID: 1371)

## 1. 概要 / Summary
大規模ワークロード（Suite 2）のベンチマーク計測において、`tiered` モード（10.72 s）が純粋 `vm` モード（8.01 s）より遅くなる逆転現象が確認されている。主因は、Tier-1 ネイティブへ昇格された関数内部から約 **818 万回の Tier-1 → VM Upcall（`%vm-tier1-upcall-*`）** が発生し、ネイティブ実行の利得を境界往復コスト（「Upcall 税」）が上回っているためである。

現行の [jit.scm](../../src/driver/jit.scm) は `*vm-tier1-upcalls*` を統計計上するのみで、**昇格判定時の静的 Upcall 密度フィルタ**や**実行時の高 Upcall 比率に基づく自動降格（de-promotion）**を持たない。

本 Issue では、Tiered JIT に Upcall コストモデルを導入し、Upcall 多発関数を昇格除外／動的降格させつつ頻出 VM プリミティブ呼出しをネイティブ直接化することで、全ワークロードで `tiered <= vm` の単調高速化を達成する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-23 内生メタトレーシング JIT アーキテクチャ](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
  - [Issue #1088 (Fast Baseline Codegen Tier)](./closed/1000-1499/1088-add-fast-baseline-codegen-tier-for-proteus-cng-and-jit.md)
  - [jit.scm](../../src/driver/jit.scm)
  - [compile_and_go.scm](../../src/driver/compile_and_go.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [jit.scm](../../src/driver/jit.scm)
- [ ] [compile_and_go.scm](../../src/driver/compile_and_go.scm)
- [ ] `tests/jit/test_tiered_jit_upcall_cost_model.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1371-tiered-jit-upcall-cost-model`

> （`polish-issue` フェーズで詳細化予定）

1. **静的昇格前フィルタ**: プロトタイプ昇格時にバイトコード内の Upcall 要因命令数／全体命令数比を算出し、ループを含まない高 Upcall 密度関数を Tier-1 昇格対象外として拒否理由カウンタ（`upcall-heavy`）へ記録する。
2. **実行時 Upcall 比率監視＆自動降格**: 昇格済み関数ごとの `dispatches` 対 `upcalls` 比率を軽量監視し、閾値を超過した関数を VM 実行へ自動降格（クールダウン付き）して 818 万回規模の境界往復を遮断する。
3. **頻出 Upcall 要因のネイティブ化**: プロファイル上位の VM プリミティブ呼出し（算術・ペア/ベクタ操作・既知グローバル直接呼出し）を Tier-1 ネイティブ直接呼出しへ昇格し、Upcall 総数自体を削減する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Suite 2 相当の Upcall 多発ワークロードで `tiered` の Upcall 回数が激減し、`tiered` 実行時間が `vm` を上回る（高速化する）こと
- [ ] 純粋数値・再帰ホットループ（fib / tak 等）の Tier-1/Tier-2/OSR 性能に退行がないこと
- [ ] `--jit-stats` で新規拒否理由（`upcall-heavy`）および降格件数が観測できること
- [ ] `make test_r7rs_jit_cng`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
