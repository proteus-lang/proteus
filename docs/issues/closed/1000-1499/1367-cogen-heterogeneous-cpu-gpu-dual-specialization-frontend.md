---
ID: 1367
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] Direct Cogen 異種混合（CPU ホスト＋GPU デバイス）同時特化フロントエンド（L_gpu_kernel / PTX / CUDA C 向け構造体レイアウト SSOT 連携） (ID: 1367)

## 1. 概要 / Summary
GPU バックエンド本体（`L_gpu_kernel` 方言 → PTX / WGSL 出力）は [Issue #1335](./1335-gpu-kernel-dialect-ptx-cuda-and-wgsl-webgpu-backend.md) で構築する一方、数値計算・配列処理・テンソル演算向けの独自 DSL を書くユーザーにとっては「ホスト側（CPU / Synapse バッファ管理・カーネル起動引数）とデバイス側（GPU カーネル）の双方を別々に書くと構造体レイアウトや型・次元がズレる」ことが最大の実務課題となる。

本 Issue では、Direct Cogen（[cogen.scm](../../../../src/workbench/cogen.scm) / `(proteus workbench stage)`）を異種混合（CPU＋GPU）同時特化フロントエンドへ拡張し、単一の S 式 DSL 評価器から **`Now` ステージでループ境界・形状・型タグ・静的パラメータを完全に蒸発させたうえで、ホスト起動コード（CPU / Synapse）とデバイスカーネル（`L_gpu_kernel` → PTX / CUDA C / WGSL）を同一のメモリレイアウト SSOT から同時生成**できるようにする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-37 Synapse Dual-Plane 並行ランタイムアーキテクチャ](../../../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
  - [cogen.scm](../../../../src/workbench/cogen.scm)
- 前提・連携 Issue:
  - [Issue #1335 (データ並列 GPU カーネル方言 L_gpu_kernel と PTX / WGSL バックエンド)](./1335-gpu-kernel-dialect-ptx-cuda-and-wgsl-webgpu-backend.md)
  - [Issue #1363 (Direct Cogen PSDS フィールド粒度 BTA)](./1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [stage.sld](../../../../lib/proteus/workbench/stage.sld)
- [ ] [stage_impl.scm](../../../../lib/proteus/workbench/stage_impl.scm)
- [ ] [workbench.sld](../../../../lib/proteus/workbench.sld)
- [ ] [cogen.scm](../../../../src/workbench/cogen.scm)
- [ ] [module_header.scm](../../../../src/core/module_header.scm)
- [ ] [sources.mk](../../../../mk/sources.mk)
- [ ] [build_manifest.sexp](../../../../scripts/build_manifest.sexp)
- [ ] [gpu_kernel_ir.scm](../../../../src/lir/gpu_kernel_ir.scm)（既存検証器・CPU シミュレータ再利用）
- [ ] [195_backend_ptx.scm](../../../../src/backends/gpu/195_backend_ptx.scm)（既存 PTX 出力再利用）
- [ ] [196_backend_wgsl.scm](../../../../src/backends/gpu/196_backend_wgsl.scm)（既存 WGSL 出力再利用）
- [ ] `src/workbench/cogen_gpu.scm`（新規：`BACKEND_GPU_PASSES` 末尾に配置し `proteus-codegen-preview.wasm` 増分 `+0 B`）
- [ ] `examples/dsl/tensor_kernel/`（新規：`tensor.peg`, `tensor_interp.scm`, `saxpy.tensor`, `README.md`）
- [ ] `tests/workbench/test_cogen_heterogeneous_gpu.scm`（新規）
- [ ] `tests/workbench/test_cogen_heterogeneous_gpu.sh`（新規）
- [ ] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [ ] [Makefile](../../../../Makefile)

---

## 4. 脅威モデルと設計制約 / Threat Model & Constraints
- **CWE-400 (Resource Exhaustion)**: 静的テンソル次元数 `<= 8`、総要素数上限 `<= 16777216`、カーネル引数上限 `<= 32`、式深度上限 `<= 128` を超過した場合は Fail-Closed 診断（`COGEN-GPU-LIMIT`）で拒否する。
- **CWE-190 (Integer Overflow)**: 構造体・テンソルストライドおよび総バイト長計算はオーバーフロー検査付き整数乗算で算出し、アライメント（4 / 8 / 16 B）をホスト・デバイス共通テーブル（SSOT）から単一計算する。
- **GPU 非適格構文の Fail-Closed 拒否 (`COGEN-GPU-INELIGIBLE`)**: 動的ヒープ割付（`cons` / `list` / `vector` / `lambda` / クロージャ生成）、再帰・未解決動的エスケープ、浮動小数点／整数以外の非スカラー型を検出した場合、`DualSourceSpan` 付き `(diagnostic ...)`（`--diag-format=sexpr` 対応）で即座に拒否し、壊れたカーネルを出力しない。
- **Wasm 予算・Scheme 不変性**: `src/workbench/cogen_gpu.scm` は `BACKEND_GPU_PASSES`（`BACKEND_MULTI_TOOLS_PASSES` 配下）に配置して `proteus-codegen-preview.wasm` 増分 `+0 B`（`< 7.5 MiB` 厳守）とし、`make check_scheme_no_diff` 差分 `0` を維持する。
- **Self-Hosting 規約**: `scripts/lint_sexpr.scm` 準拠（2 引数 `+`/`*`、非 first-class `car`/`cdr` 等）、ゼロ Gauche 依存、`scripts/build_manifest.sexp` 同期を徹底する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1367-cogen-heterogeneous-cpu-gpu-frontend`

1. **Phase 1: `(proteus workbench stage)` 静的テンソル記述子・データ並列注釈追加**
   - [stage_impl.scm](../../../../lib/proteus/workbench/stage_impl.scm)・[stage.sld](../../../../lib/proteus/workbench/stage.sld)・[workbench.sld](../../../../lib/proteus/workbench.sld) に静的テンソル記述子（`make-stage-tensor-layout`, `stage-tensor-layout?`, `stage-tensor-shape`, `stage-tensor-strides`, `stage-tensor-byte-size`, `stage-tensor-dtype`）とデータ並列注釈（`stage-gpu-map`, `stage-gpu-reduce`）を追加する。
   - `Now` 評価ではそのまま CPU 参照値を返し、`Later` 評価では静的形状・ストライド・型タグが完全蒸発した `L_gpu_kernel` 候補ノードを生成する。
2. **Phase 2: `src/workbench/cogen_gpu.scm` 新規実装（単一レイアウト SSOT）**
   - `src/workbench/cogen_gpu.scm` を新規実装し、[sources.mk](../../../../mk/sources.mk) の `BACKEND_GPU_PASSES` 末尾・[build_manifest.sexp](../../../../scripts/build_manifest.sexp)・[module_header.scm](../../../../src/core/module_header.scm) へ登録する。
   - 単一の `cogen-gpu-layout-table`（SSOT）から以下を同時生成する：
     - ホスト側 C99 構造体・オフセット／サイズ定義ヘッダ（`<name>_host_abi.h`）＋ Scheme ホストディスパッチ記述子（`<name>_host.scm`、Synapse バッファサイズ／カーネル引数テーブル付き）
     - デバイス側 `(define-gpu-kernel ...)` 形式 → 既存 [gpu_kernel_ir.scm](../../../../src/lir/gpu_kernel_ir.scm) の `verify-gpu-kernel-ir`（`GPU-KERNEL-001`）で検証後、[195_backend_ptx.scm](../../../../src/backends/gpu/195_backend_ptx.scm) の `emit-gpu-ptx-module`（PTX）・[196_backend_wgsl.scm](../../../../src/backends/gpu/196_backend_wgsl.scm) の `emit-gpu-wgsl-module`（WGSL）・軽量 CUDA C スタブ（`cogen-emit-cuda-c-module`）を出力する。
     - 非適格演算・上限超過の検査と `COGEN-GPU-INELIGIBLE` / `COGEN-GPU-LIMIT` + `DualSourceSpan` 診断出力を実装する。
3. **Phase 3: `cogen.scm` 統合・CLI 連携**
   - [cogen.scm](../../../../src/workbench/cogen.scm) に `cogen-specialize-heterogeneous-gpu` および CLI / ドライバ連携（`--emit-gpu=ptx,wgsl,cuda` 等）を最小フットプリントで接続し、`proteus-codegen-preview.wasm` への影響をゼロまたは極小に抑える。
4. **Phase 4: `examples/dsl/tensor_kernel/` サンプル整備**
   - `examples/dsl/tensor_kernel/`（`tensor.peg`, `tensor_interp.scm`, `saxpy.tensor`, `README.md`）を整備し、SAXPY / ベクトル加算 / 縮約カーネルを単一評価器から CPU ホスト ABI＋PTX / WGSL / CUDA C へ同時特化するデモを構築する。
5. **Phase 5: テスト作成・登録**
   - `tests/workbench/test_cogen_heterogeneous_gpu.scm` および `tests/workbench/test_cogen_heterogeneous_gpu.sh` を作成し、[test_compiler.mk](../../../../mk/test_compiler.mk)・[Makefile](../../../../Makefile) へ `test_cogen_heterogeneous_gpu` を登録する。
   - GPU 非搭載環境で、`Now` 評価 == `gpu-kernel-simulate` CPU エミュレーション完全一致、ホスト C99 ヘッダ vs デバイスカーネル引数・オフセット SSOT 一致、`verify-ptx-text-structure` / `verify-wgsl-text-structure` PASS、`COGEN-GPU-INELIGIBLE` / `COGEN-GPU-LIMIT` Fail-Closed 拒否を検証する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 単一のテンソル／配列 DSL 評価器から、静的形状・型タグが蒸発した GPU カーネル（PTX / CUDA C / WGSL）と整合するホスト側ディスパッチ定義（`<name>_host_abi.h` / `<name>_host.scm`）が同時生成されること
- [x] ホスト側・デバイス側の構造体オフセットおよび引数 ABI が単一レイアウト表（`cogen-gpu-layout-table`）から一致生成されることが自動検証されること
- [x] GPU 非適格な DSL 構文（動的ヒープ割付・クロージャ・未解決エスケープ）が `COGEN-GPU-INELIGIBLE` + `DualSourceSpan` 付きで Fail-Closed 診断され、上限超過（CWE-400 / CWE-190）が `COGEN-GPU-LIMIT` で拒否されること
- [x] `Now` 評価と `gpu-kernel-simulate` の結果が一致し、`verify-ptx-text-structure` / `verify-wgsl-text-structure` が PASS すること
- [x] `make test_cogen_heterogeneous_gpu`、`make test_gpu_kernel_backend`、`make test_workbench_cogen`、`make test_proteus_workbench_libs` がすべて PASS すること
- [x] `make test_proteus_codegen_preview_wasm_e2e`（`< 7.5 MiB`）、`check-manifest`、`make verify_zero_gauche`、`make lint_sexpr`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression`、3 段階 `./bootstrap.sh`、`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results
- **3 段階ブートストラップ**: `./bootstrap.sh` + `make -j4 jit cng vm` — Stage 0a Self-SAST **0 violation(s)**、Stage 0b **PASS**、Stage 0c **83/83 PASS**、`stage2-modular == stage3-modular`（SHA-256: `b0a660e6d844aa1caa3eeb39eee89747aac7d80fe007b8bd9b12aa4adcac3232`, `16,293,672 B`）
- **Wasm Preview 予算**: `proteus-codegen-preview.wasm = 7,656,324 B`（`7.30 MiB < 7.5 MiB`, headroom `+207,996 B / 203.1 KiB`, **+0 B** 増分）
- **新規・関連テスト**:
  - `make test_cogen_heterogeneous_gpu`: **45/45** 単体 + **5/5** E2E（6 成果物バイト完全一致、GCC C11 `-Wall -Wextra -Werror` `_Static_assert`、`Now` == `gpu-kernel-simulate`、2D ストライド SSOT ＆ `sum_reduce` = `#(36.0)`、CWE-20/22/400 `DualSourceSpan` 拒否）
  - `bash tests/backend/test_gpu_ptx_wgsl_backend.sh`: **5/5 PASS**
  - `make test_proteus_workbench_libs`: 全 5 モード + AOT ELF + zero-embed `nm=0` + hot-reload + Group 8 **PASS**
  - `make test_workbench_cogen`: 全 7 グループ + E2E CLI 生成 **PASS**
  - `make test_proteus_codegen_preview_wasm_e2e`: **8/8 PASS**
  - `make test_r7rs_traceability`: **203 `.sld` / 86 `.scm` PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff）
  - `make test_verify_regression`: **73/73 PASS**
  - `bash .githooks/pre-commit`: **PASS**（Gates 1/3・2/3・3/3、0 errors）
  - `build/proteus-build check-manifest`: `backend_multi_tools` ドリフト 0（`compiler_base_proof` の既存ドリフトは本 Issue 範囲外）
