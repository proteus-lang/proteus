---
ID: 1283
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] C99 最適化レベル間差動ファジング（-O0/-O/-O2 vs GCC）拡充・最小再現回帰フロー整備およびオフラインテスト完結化 (ID: 1283)

## 1. 概要 / Summary
CPython 3.12 Phase P3（`#1259`）で発見された 2 件の x86-64 Peephole 誤コンパイル（三項演算子のフォールスルー誤変換、13-case `switch` ジャンプテーブルでの引数スピル削除）は、既存の Csmith/EMI 差動テストや Gauche 51 スイートをすり抜けていた。また `test_c99_bounds_sanitizer` の E2E テストは外部ネットワーク（`musl.libc.org`）からのダウンロードに依存しており、オフライン環境や SSL タイムアウト時に再現性が失われた。

本 Issue では、実世界で踏みやすいパターンを網羅する `-O0` / `-O` / `-O2` vs GCC 差動ファザーを拡充し、発見バグを最小再現ケース化して回帰登録するフローを整備するとともに、サードパーティ依存テストのオフライン完結性を改善する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1259 (CPython 3.12 Phase P3)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [gen_ubfree_c99.scm](../../scripts/gen_ubfree_c99.scm)
- [ ] [test_csmith_emi_diff.sh](../../tests/c99/test_csmith_emi_diff.sh)
- [ ] [test_c99_bounds_sanitizer.sh](../../tests/c99/test_c99_bounds_sanitizer.sh)
- [ ] [test_compile_musl.sh](../../tests/c99/test_compile_musl.sh)
- [ ] [mk/test_c99.mk](../../mk/test_c99.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1283-c99-opt-level-diff-fuzzing-and-offline-tests`

> （`polish-issue` フェーズで詳細化予定）

1. [gen_ubfree_c99.scm](../../scripts/gen_ubfree_c99.scm) を拡張し、大規模 `switch`（10+ case ジャンプテーブル）、三項演算子＋関数呼び出し、構造体値渡し、静的 FAM 初期化、`_Thread_local` を含む UB-free プログラムを生成可能にする。
2. [test_csmith_emi_diff.sh](../../tests/c99/test_csmith_emi_diff.sh) で `-O0`・`-O`・`-O2` の全最適化レベルと GCC の stdout / exit-code 差動検証を実行するように強化し、発見バグの最小 C 再現登録手順を整備する。
3. [test_c99_bounds_sanitizer.sh](../../tests/c99/test_c99_bounds_sanitizer.sh) / [test_compile_musl.sh](../../tests/c99/test_compile_musl.sh) の `musl-1.2.5.tar.gz` 依存について、ローカルキャッシュ優先・オフライン時の明確なフォールバック/事前フェッチ制御へ整理する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 拡張された差動ファザーが `-O0` / `-O` / `-O2` vs GCC で安定して全件一致 PASS すること
- [ ] 既知パターン（大規模 `switch` 引数スピル・三項演算子フォールスルー）を意図的に再発させた場合にファザーが検出できること
- [ ] オフライン環境下での `test_c99_bounds_sanitizer` 実行挙動が明確に定義・文書化されること
- [ ] 必須品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr`）が PASS すること
