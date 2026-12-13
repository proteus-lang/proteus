---
ID: 1091
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Suite 2 ベースライン固定と Tier-1 昇格拒否理由の診断出力 (ID: 1091)

## 1. 概要 / Summary
Issue #1083（呼び戻しスタブ）や #1092（極小関数の昇格条件）の効果を数値で判断するため、(1) Suite 2（`compiler_driver_in.scm` → x86-64 アセンブリ）の再現可能な計測手順とベースライン、(2) `%cng-promote-vm-proto!` が `tier1-disabled` を返した理由を `--stats` に出す診断、の 2 点を先に整備する。コード変更は診断出力のみで、挙動は変えない。

---

## 2. トレーサビリティ / Traceability
- 関連: [Issue #1083](1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits.md) / [Issue #1092](1092-review-tier1-promotion-minimum-size-condition.md)
- 前提調査: #1083 の調査メモ（Suite 2 の単体実行は `define-language` 未束縛で失敗）。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [bootstrap.sh](../../bootstrap.sh)（`STAGE1_COMPILE_CMD`、L647-667）
- [ ] [Makefile](../../Makefile)（L2116 `$(STAGE1_COMPILE_CMD) < in > out`）
- [ ] [compile_and_go.scm](../../src/driver/compile_and_go.scm)（`%cng-promote-vm-proto!` / `%cng-collect-tier1-closure`）
- [ ] [bytecode_vm.scm](../../src/vm/bytecode_vm.scm)（`%vm-try-tier1-call`）
- [ ] [BASELINE.md](../../benchmarks/BASELINE.md)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1091-establish-suite2-baseline-and-tier1-promotion-diagnostics`

1. Makefile の `STAGE1_COMPILE_CMD` 経路をたどり、Suite 2 を単体再現するスクリプト（入力連結・環境変数込み）を `proteus/benchmarks/` に追加する。Gauche との比較も同スクリプトで取れるようにする。
2. 5 回中央値のベースラインを `BASELINE.md` に記録する（`--mode=tiered` / `cng` / Gauche）。
3. `%cng-promote-vm-proto!` の各 `'tier1-disabled` 分岐に理由コード（例: `meta-missing` / `cache-full` / `arity` / `closure-limit` / `compile-error`）を付け、`--stats` に集計を出す（挙動は不変）。
4. 診断出力のテストを `test_bootstrap_diagnostics.sh` に追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Suite 2 の計測スクリプトが 1 コマンドで動き、ベースラインが `BASELINE.md` に記録されている。
- [ ] `--stats` に `tier1-disabled` の理由別件数が出る。
- [ ] 診断追加の前後で `make test` の結果が不変（R7RS 848/923 以上）。
- [ ] `make format`・`make static_analysis`・`verify-quality-gates` が全 PASS。
