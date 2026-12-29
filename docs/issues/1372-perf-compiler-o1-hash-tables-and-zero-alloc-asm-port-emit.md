---
ID: 1372
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] コンパイラ内部データ構造の O(1) ハッシュ化 ＆ アセンブリ出力の string-append 撤廃・ポート直接書出し高速化 (ID: 1372)

## 1. 概要 / Summary
大規模ソース（`compiler_r7rs_expanded.scm` や大型 C99 TU）をコンパイルする際、コンパイラ内部の以下の 2 点が CPU 時間および一時文字列ヒープ割付（GC 負荷・Peak RSS）の大きな要因になっている。

1. **大域・パス内テーブルの線形連想リスト（`assq` / `assoc`）**: シンボル表・ラベル表・トップレベル関数表などで $O(N)$ 線形探索がループ内から呼ばれ、大規模 TU で $O(N^2)$ に劣化する箇所が残存している。
2. **アセンブリ出力時の `string-append` 多用**: 実コード監査で [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm) および [150b_aarch64_emit.scm](../../src/backends/aarch64/150b_aarch64_emit.scm) だけで **155 箇所の `string-append`** が確認されており、命令ごとに複数の一時文字列を生成・破棄している。

本 Issue では、ホットな大域／パス内テーブルを固定バケット $O(1)$ ハッシュテーブルへ置換し、アセンブリ／C エミッタの文字列連結をバッファ付きポート直接書出し（`display` / `write-string`）へ切り替えることで、出力バイト完全一致のままコンパイル速度とメモリ消費を同時に改善する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 コンパイラ最適化・パス分割アーキテクチャ](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)
  - [150b_aarch64_emit.scm](../../src/backends/aarch64/150b_aarch64_emit.scm)
- 連携 Issue:
  - [Issue #1375 (コンパイル時 Peak RSS 削減 ＆ 特殊化共通予算)](./1375-mem-compile-time-unified-spec-budget-and-source-pinning-audit.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)
- [ ] [150b_aarch64_emit.scm](../../src/backends/aarch64/150b_aarch64_emit.scm)
- [ ] [160b_c_isel.scm](../../src/backends/c/160b_c_isel.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] `tests/compiler/test_compiler_emit_perf_and_determinism.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1372-compiler-o1-hash-and-port-emit`

> （`polish-issue` フェーズで詳細化予定）

1. `--time-passes` プロファイルで大規模 TU（`compiler_r7rs_expanded.scm` および大型 C99 TU）のホットパスを特定し、`O(N)` 連想リスト検索箇所を既存の自己ホスティング準拠固定バケットハッシュテーブルへ置換する。
2. [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm) と [150b_aarch64_emit.scm](../../src/backends/aarch64/150b_aarch64_emit.scm) の命令出力ヘルパーを `emit-pieces`（`display` 連続書出しによるゼロ中間文字列割付）へ書き換える。
3. 変更前後で生成アセンブリ・ELF バイナリが **ビット完全一致（`check_scheme_no_diff` 0 diff）** であることを保証しつつ、コンパイル時間・Peak RSS の削減幅を実測する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] x86-64 / AArch64 エミッタのホット出力経路から不要な `string-append` が撤廃され、ゼロ挙動変更（生成出力ビット完全一致）が維持されること
- [ ] 大規模 TU（`test_c99_large_tu_budget` およびセルフホストコンパイル）のコンパイル時間・Peak RSS が改善すること
- [ ] `make check_scheme_no_diff`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh`（`stage2 == stage3`）がすべて PASS すること
