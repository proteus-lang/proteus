---
ID: 1375
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] コンパイル時 Peak RSS 削減（cp0 / 0-CFA / cogen 特殊化共通予算・メモ表一本化 ＆ ソース文字列ピン留め・検証前コピー監査） (ID: 1375)

## 1. 概要 / Summary
大規模スクリプト（`compiler_r7rs_expanded.scm` で 2.35 GB 規模）のコールドコンパイル時における Peak RSS 膨張について、以下の 2 つの構造的要因が残っている。

1. **特殊化・インライン予算とメモ表の分散**: [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)・[080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)（0-CFA / 1-CFA）・[cogen.scm](../../src/workbench/cogen.scm) がそれぞれ独立した複製予算とキャッシュを持つため、同一関数・同一静的引数パターンが多重複製され AST / LIR ノード数が膨張しやすい。
2. **巨大親ソースのピン留めと検証前コピー**: 小さなクロージャ環境・空スライス・ソース位置（span）が巨大な親入力文字列の GC 回収を阻害していないか、また構文エラーで即座に拒否すべき入力に対して検証前に全文コピーや過大バッファ確保を行っていないかの体系的監査が未実施である。

本 Issue では、コンパイル単位ごとの共通特殊化予算＆共通メモ表（`関数 × 抽象静的引数`）を導入し、あわせてソース文字列ピン留め・検証前コピーの監査＆修正を実施してコンパイル時 Peak RSS を削減する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 コンパイラ最適化・パス分割アーキテクチャ](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)
  - [080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)
  - [cogen.scm](../../src/workbench/cogen.scm)
- 連携 Issue:
  - [Issue #1372 (コンパイラ内部 O(1) ハッシュ化 ＆ ポート直接書出し)](./1372-perf-compiler-o1-hash-tables-and-zero-alloc-asm-port-emit.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)
- [ ] [080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)
- [ ] [cogen.scm](../../src/workbench/cogen.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/compiler/test_compile_peak_rss_and_spec_budget.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1375-compile-rss-spec-budget-and-pinning`

> （`polish-issue` フェーズで詳細化予定）

1. コンパイル単位ごとに共有される特殊化予算（総複製 AST ノード上限）および `(fn-sym × abstract-static-args)` キーの共通メモ表を設け、`cp0`・`0-CFA/1-CFA`・`cogen` 間の重複特殊化とノード爆発を防止する（CWE-400 堅牢化）。
2. フロントエンドのリーダー・PEG・ソース span 保持箇所を監査し、ファイル名インターン化＋部分文字列の必要最小切り出し・パース完了後の親ソース文字列参照解放、および構文検証前コピーの除去を行う。
3. 大規模 Scheme / C99 入力での Peak RSS（`/usr/bin/time -v`）を計測し、回帰上限ゲートを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 共通特殊化予算とメモ表により、再帰的・多重インラインケースでもノード数が上限内に収まり過剰複製が発生しないこと
- [ ] パース完了後の親ソース文字列ピン留めおよび検証前全文コピーが解消され、大規模入力の Peak RSS が有意に削減されること
- [ ] `make test_c99_large_tu_budget`、`make test_workbench_cogen`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
