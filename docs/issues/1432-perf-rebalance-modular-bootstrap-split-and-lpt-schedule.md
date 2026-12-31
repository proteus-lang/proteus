---
ID: 1432
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Rebalance Modular Bootstrap Module Split and LPT Schedule (ID: 1432)

## 1. 概要 / Summary
並列モジュラービルド（Stage 1/2/3）において、モジュール粒度の極端な偏りと `MODULAR_MODULES_SCHED` のスケジュール劣化により、クリティカルパスが不要に長くなっている。

### 実測ベースライン（Stage 1 モジュール別所要時間・サイズ）

| モジュール | Compile | 内蔵 `--as` | GNU `as` | Total (Builtin) | 入力 (KB) | Asm (KB) |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| `backend_multi_tools` | 23.01s | 7.98s | 0.83s | **31.00s** | 1,733.9 | 15,423.3 |
| `compiler_base_runtime` | 17.52s | 5.76s | 0.38s | **23.28s** | 1,062.6 | 6,378.4 |
| `frontend_desugar_passes` | 18.50s | 3.30s | 0.51s | **21.80s** | 407.2 | 8,035.7 |
| `backend_x86_peephole` | 16.14s | 3.12s | 0.43s | **19.26s** | 657.1 | 7,828.2 |
| `compiler_base_core` | 12.79s | 3.27s | 0.47s | **16.06s** | 867.1 | 8,292.7 |
| `backend_x86_codegen` | 10.87s | 2.00s | 0.24s | 12.88s | 527.4 | 4,132.9 |
| `proteus_kernel_stdlib` | 8.12s | 3.82s | 0.31s | 11.95s | 1.2 | 5,423.9 |
| `lir_passes` | 9.57s | 2.26s | 0.32s | 11.83s | 556.0 | 5,488.2 |
| `backend_x86_elf` | 9.40s | 2.09s | 0.32s | 11.49s | 797.0 | 5,676.0 |
| `lir_c99_opt_passes` | 8.64s | 2.15s | 0.31s | 10.79s | 463.8 | 4,938.5 |
| `lir_ssa_passes` | 6.93s | 1.90s | 0.26s | 8.82s | 575.6 | 4,450.1 |
| `compiler_base_proof` | 6.41s | 1.89s | 0.27s | 8.30s | 565.1 | 4,527.3 |
| `frontend_opt_passes` | 6.14s | 1.82s | 0.24s | 7.96s | 500.9 | 4,390.8 |
| `lir_peep_passes` | 3.87s | 0.73s | 0.20s | 4.61s | 336.5 | 2,288.5 |
| `compiler_driver` | 1.55s | 0.57s | 0.08s | 2.12s | 231.6 | 1,549.5 |

- 最重モジュール `backend_multi_tools`（**31.00s**, Asm **15.4 MB**）は最軽 `compiler_driver`（**2.12s**）の **14.6 倍**。
- `mk/bootstrap.mk` の `MODULAR_MODULES_SCHED` で最重の `backend_multi_tools`（31.00s）が **9 番目**、3 番目に重い `frontend_desugar_passes`（21.80s）が **11 番目** に配置されており、LPT（Longest Processing Time first）スケジュールから大きく乖離している。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [mk/sources.mk](../../mk/sources.mk)
  - [mk/bootstrap.mk](../../mk/bootstrap.mk)
  - [mk/build.mk](../../mk/build.mk)
  - [bootstrap.sh](../../bootstrap.sh)
  - [scripts/build_manifest.sexp](../../scripts/build_manifest.sexp)
  - [scripts/proteus_build_core.scm](../../scripts/proteus_build_core.scm)
  - [src/core/module_header.scm](../../src/core/module_header.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/bootstrap.mk](../../mk/bootstrap.mk)
- [ ] [bootstrap.sh](../../bootstrap.sh)
- [ ] [scripts/build_manifest.sexp](../../scripts/build_manifest.sexp)
- [ ] [scripts/proteus_build_core.scm](../../scripts/proteus_build_core.scm)
- [ ] [src/core/module_header.scm](../../src/core/module_header.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1432-perf-rebalance-modular-bootstrap-lpt`

1. `polish-issue` フェーズにて、`backend_multi_tools`・`compiler_base_runtime`・`frontend_desugar_passes` などの重量モジュールの分割設計（依存方向・ABI 互換・`build_manifest.sexp` 同期）を検討する。
2. 実測時間降順に基づく `MODULAR_MODULES_SCHED` の LPT 再配列（および `proteus_build_core.scm` への同期）を定義する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `MODULAR_MODULES_SCHED` が実測 LPT 順へ再配列され、重量モジュール分割により並列ブートストラップのクリティカルパス（tail latency）が短縮される。
- [ ] `mk/sources.mk` と `scripts/build_manifest.sexp` のドリフトが 0 件を維持する。
- [ ] 3 段階 `./bootstrap.sh`（`stage2 == stage3`）、`test_proteus_build_orchestrator`、`pre-commit`、`SKIP_STATIC_GATES=1 make test_fast` が 100% PASS する。
