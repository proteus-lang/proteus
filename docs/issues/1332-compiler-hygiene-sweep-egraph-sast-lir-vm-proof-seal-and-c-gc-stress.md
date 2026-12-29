---
ID: 1332
種別: Bug
優先度: High
ステータス: Open (New)
---

# [BUG/SEC] コンパイラ・テスト基盤の小規模技術負債スイープ（132c0 Self-SAST アドバイザリ・<lir-vm> %proof-seal 未対応・C ターゲット test_gc_stress bignum.scm 欠落） (ID: 1332)

## 1. 概要 / Summary
Phase O2 / O3（`#1298` / `#1299`）および Phase V4（`#1296`）の検証過程で確認された、最適化・検証基盤まわりの 3 件の小規模な既知不具合・技術負債を一括解消し、Phase O4 / O5（`#1300` / `#1301`）および共有ライブラリ・クロスバックエンド拡充の検証ノイズをゼロにする。

1. **`132c0_mir_egraph.scm` の Stage 0a Self-SAST アドバイザリ 5 件**: 有界 e-graph パス内の内部ヘルパーにおけるループ・再帰ガード記述が Stage 0a Self-SAST のアドバイザリ警告を誘発している。
2. **`<lir-vm>`（`src/vm/lir_interpreter.scm`）の `%proof-seal` 命令未対応**: `test_self_dast_smoke` 等で `%proof-seal` メタ命令を含む LIR を `<lir-vm>` で直接評価する際に未認識命令として扱われるケースがある。
3. **`mk/test_runtime.mk` の C ターゲット `test_gc_stress` における `bignum.scm` 欠落**: Portable C バックエンド経由の GC ストレス回帰テストの入力リストに `lib/core/bignum.scm` が含まれておらず、スタンドアロン実行時に未定義シンボルで失敗する。

### 再現手順 / Steps to Reproduce
1. `make self_sast` 実行時の Stage 0a 出力で `src/lir/132c0_mir_egraph.scm` のアドバイザリを確認する。
2. `make test_self_dast_smoke` または `%proof-seal` を含む LIR を [lir_interpreter.scm](../../src/vm/lir_interpreter.scm) で評価する。
3. [test_runtime.mk](../../mk/test_runtime.mk) の C ターゲット `test_gc_stress` を実行する。

### 再現環境 / Environment
- OS / Env: Linux x86-64 (Proteus self-hosting build)
- File: [132c0_mir_egraph.scm](../../src/lir/132c0_mir_egraph.scm), [lir_interpreter.scm](../../src/vm/lir_interpreter.scm), [test_runtime.mk](../../mk/test_runtime.mk)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [132c0_mir_egraph.scm](../../src/lir/132c0_mir_egraph.scm)
- [ ] [lir_interpreter.scm](../../src/vm/lir_interpreter.scm)
- [ ] [test_runtime.mk](../../mk/test_runtime.mk)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
> （`polish-issue` フェーズで詳細化予定）

- `132c0_mir_egraph.scm`: O2 導入時の内部反復処理が Self-SAST Fuel/構造縮小パターン認識条件とわずかに乖離している。
- `lir_interpreter.scm`: PCO 導入（`#1296` / `#1311`）で追加された `%proof-seal` メタ命令の no-op ディスパッチが `<lir-vm>` 側に未反映。
- `mk/test_runtime.mk`: ランタイムモジュール追加後の C バックエンド用結合テストソース一覧の同期漏れ。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 個別テストで手動パッチや対象除外で回避している状態。
* **恒久対策 (Permanent Fix)**: 3 箇所すべてを根本修正し、それぞれ回帰テストで固定する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1332-compiler-hygiene-egraph-lir-vm-gc-stress`

> （`polish-issue` フェーズで詳細化予定）

1. [132c0_mir_egraph.scm](../../src/lir/132c0_mir_egraph.scm) のアドバイザリ 5 件を、挙動不変（`test_opt_o2` 全 PASS 維持）で Self-SAST 準拠の明示的カウンタガードへ書き換える。
2. [lir_interpreter.scm](../../src/vm/lir_interpreter.scm) に `%proof-seal` メタ命令の安全な no-op 処理を追加し、`test_self_dast_smoke` を全件 PASS させる。
3. [test_runtime.mk](../../mk/test_runtime.mk) の C ターゲット `test_gc_stress` に `lib/core/bignum.scm` を補完し、`PROTEUS_GC_STRESS=1` 下で x86-64 / Portable C 双方 PASS を確認する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `make self_sast` で `src/lir/132c0_mir_egraph.scm` のアドバイザリ／違反が 0 件であること
- [ ] `make test_self_dast_smoke` および `%proof-seal` を含む `<lir-vm>` 評価テストが 100% PASS すること
- [ ] Portable C バックエンドの `test_gc_stress` がエラーなく PASS すること
- [ ] `make test_opt_o2`、`make test_opt_o3`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
