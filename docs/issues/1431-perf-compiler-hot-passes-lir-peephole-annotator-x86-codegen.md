---
ID: 1431
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Optimize Compiler Hot Passes (`pass-133-lir-peephole`, `pass-140`, `pass-080`, `pass-130`) (ID: 1431)

## 1. 概要 / Summary
フルブートストラップおよびモジュール単体コンパイルの直列所要時間（15 モジュール合計 **159.47s**）の過半が特定の上位最適化パスに集中している。

### 実測ベースライン（`--time-passes` on `build/backend_multi_tools_in.scm`）
総コンパイル時間: **18,787.48 ms**（別測定: **19,909.83 ms**）

| パス | 実行回数 | 内訳 / 実測時間 | 比率 |
| :--- | :---: | ---: | ---: |
| `pass-133-lir-peephole` | 4 | 3,707.67 + 2,763.69 + 2,462.16 + 669.74 = **9,603.26 ms** | **51.1%** |
| `pass-128-lir-branch-fusion` | 4 | 221.16 + 159.78 + 143.56 + 59.96 = **584.46 ms** | **3.1%** |
| `pass-140-backend-x86-64` | 1 | **1,928.84 ms** | **10.2%** |
| `pass-080-annotator` | 1 | **1,857.59 ms** | **9.8%** |
| `pass-130-lir` | 1 | **936.63 ms** | **4.9%** |
| `pass-120-alias-escape` + `pass-121-sra` | 1 | 657.35 + 286.72 = **944.07 ms** | **4.9%** |
| `pass-030-desugar` | 1 | 371.19 ms | 1.9% |
| `pass-110-closure-convert` | 1 | 339.01 ms | 1.8% |
| `pass-132a5-mir-loop-unswitch-bce` | 1 | 246.66 ms | 1.3% |
| `pass-040-analysis` | 1 | 213.03 ms | 1.1% |

- `pass-133` と `pass-128` の 4 回反復ループだけで **54.2%** を占有している（別測定でも `pass-133` 単独で 3,909.26 + 2,884.36 + 2,382.97 + 700.05 = **9,876.64 ms**, 49.4%）。
- 15 モジュール直列コンパイル時間合計: **159.47s**（アセンブル除外）。

### 目標値
- 15 モジュール直列コンパイル合計: **159.47s → <80s**（実行コード生成の性能・意味論・Scheme 出力無差分を維持）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [src/core/pass_manager.scm](../../src/core/pass_manager.scm)
  - [src/lir/133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)
  - [src/lir/128_lir_branch_fusion.scm](../../src/lir/128_lir_branch_fusion.scm)
  - [src/frontends/scheme/080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)
  - [src/backends/x86_64/140_backend_x86_64.scm](../../src/backends/x86_64/140_backend_x86_64.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/core/pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [src/lir/133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)
- [ ] [src/lir/133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm)
- [ ] [src/lir/133b_lir_liveness_forward.scm](../../src/lir/133b_lir_liveness_forward.scm)
- [ ] [src/lir/133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)
- [ ] [src/lir/133c1_regalloc_liveness.scm](../../src/lir/133c1_regalloc_liveness.scm)
- [ ] [src/lir/133c2_regalloc_coloring.scm](../../src/lir/133c2_regalloc_coloring.scm)
- [ ] [src/lir/133c3_regalloc_folds.scm](../../src/lir/133c3_regalloc_folds.scm)
- [ ] [src/lir/128_lir_branch_fusion.scm](../../src/lir/128_lir_branch_fusion.scm)
- [ ] [src/frontends/scheme/080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)
- [ ] [src/backends/x86_64/140_backend_x86_64.scm](../../src/backends/x86_64/140_backend_x86_64.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1431-perf-compiler-hot-passes`

1. `polish-issue` フェーズにて、`pass-133-lir-peephole` + `pass-128-lir-branch-fusion` の 4 反復収束条件・関数単位キャッシュ/dirty フラグスキップ・O(N²) 走査箇所を計測特定する。
2. `pass-140-backend-x86-64`（10.2%）、`pass-080-annotator`（9.8%）、`pass-130-lir`（4.9%）、`pass-120`+`121`（4.9%）のボトルネック改善策およびベンチマーク回帰ゼロ確認手順を策定する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `backend_multi_tools_in.scm` の `--time-passes` 総時間および 15 モジュール直列コンパイル合計（目標 `<80s`）が大幅に短縮される。
- [ ] `check_scheme_no_diff`（0 diff）、3 段階 `./bootstrap.sh`（`stage2 == stage3`）、`test_verify_regression`（73/73・性能悪化ゼロ）および `pre-commit` が 100% PASS する。
