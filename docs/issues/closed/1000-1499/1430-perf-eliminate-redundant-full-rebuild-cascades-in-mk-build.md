---
ID: 1430
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] Eliminate Redundant Full Rebuild Cascades in `mk/build.mk` (ID: 1430)

## 1. 概要 / Summary
`src/` 配下の単一ファイル更新、`bin/proteus-boot` の mtime 更新（`git checkout` / `git merge` / `bootstrap.sh` 後）、または `lib/proteus/net/` 等のライブラリ更新により、`make jit` / `make vm` / `make proteus-cc` / `pre-commit` が本来不要な大量の再ビルド連鎖を起こし、開発・検証イテレーションを大きく遅延させていた。

### 実測ベースライン vs 改善後結果

| シナリオ | 改善前 | 改善後（実測） |
| :--- | :--- | :--- |
| 1 ファイル更新（`src/backends/wasm/170_backend_wasm.scm`）→ `make jit` | **26 ステップ**（GC/コンパイラ 19 本 + `build/compiler.scm` + `build/proteus-modular` + `gen_lib_registry` + `gen_interp_sbi`）、**3m10s〜3m18s** | **1 モジュール**（`gc_backend_multi_tools`）+ リンク（`build/compiler.scm` / `build/proteus-modular` / `gen_lib_registry` / `gen_interp_sbi` 再実行 0） |
| 1 ファイル更新（`src/frontends/scheme/050_cp0.scm`）→ 実測 `make -j4 jit` | 19 モジュール全再ビルド連鎖 | **10,839 ms**（`gc_frontend_opt_passes` 1 モジュールのみ、2 回目 0 作業） |
| 1 ファイル更新（`src/backends/wasm/170_backend_wasm.scm`）→ `make vm` | **13 ステップ** | **0 ステップ** |
| 1 ファイル更新（`src/backends/wasm/170_backend_wasm.scm`）→ `make proteus-cc` | **23 ステップ** | **1 モジュール**（`gc_backend_multi_tools`）+ リンク |
| `bin/proteus-boot` mtime 更新 → `pre-commit` AOT ツール 7 本 | **7 ツール全再ビルド** | **0 ツール再ビルド**（`STRICT_COMPILER_DEP=1` 時のみ 7 ツール再ビルド） |
| `bin/proteus-boot` mtime 更新 → `make jit` | `gen_interp_sbi` + `gen_lib_registry` + `gen_stdlib_bundle` → 下流 GC 16 モジュール全再ビルド | **0 ステップ** |
| `lib/proteus/net/http_impl.scm` 更新 → `make jit` | `gen_lib_registry` 無限再実行 | **0 ステップ** |
| `lib/core/string.scm`（エクスポート不変）更新 → `make jit` | `.sbi` mtime 更新 → 下流全再ビルド | `interp_stdlib_env.sbi` mtime 保持、`interp_stdlib_gc` **1 モジュールのみ**再ビルド |

### 確認・解消した 5 大根本原因
1. **GC モジュールへの `build/compiler.scm`＋`$(INTERP_COMPILER_DEP)` 通常前提条件**: [mk/build.mk](../../../../mk/build.mk) の 7 ルール（`interp_*_gc.s`, `DEFINE_GC_PASS_MOD`）から `build/compiler.scm` を除去し、$(COMPILER_DEP_PIPE) $(INTERP_COMPILER_DEP) へ変更。さらに `STRICT_COMPILER_DEP=0` かつ `build/proteus-modular` 既存時は `INTERP_COMPILER_DEP` を空にして GNU Make の order-only 側効果による `build/proteus-modular` 自動再ビルドも抑止。
2. **C99 ドライバ 10 モジュール＆スタンドアロン AOT ツール 16 本への `$(COMPILER_DEP)` 通常前提条件**: `Makefile` の `STRICT_COMPILER_DEP ?= 0` / `COMPILER_DEP_PIPE` により既定 order-only 化（単一ステップ ELF ルールでは `build/proteus_stdlib_gc.o` を通常前提条件として維持）。
3. **`build/gen_proteus_*` の未使用前提条件と `gen-lib-write-if-changed!` の相互作用**: 未読の `$(PROTEUS_NET_LIBS)` / `$(PROTEUS_WORKBENCH_LIBS)` を除去し、`.stamp` でラップ。
4. **生成インタフェース・バンドルファイルの無条件上書き**: `UPDATE_FILE_IF_CHANGED`（`build/` 配下限定・CWE-377）＋ `.stamp` ＋ 欠損時自己修復で `stdlib_bundle.scm`, `c99_grammar_embedded.scm`, `compiler_env.sbi`, `c_driver_env.sbi`, `interp_*_env.sbi`, `gen_proteus_*` をラップ。
5. **`proteus-build` のツール鮮度判定漏れと過剰な DAG 辺**: [proteus_build_core.scm](../../../../scripts/proteus_build_core.scm) の `%pb-ensure-tool!` で `(%pb-any-newer? srcs out-path)` 判定を追加し、`pb-cmd-graph` の `stdlib_bundle` 依存を `compiler_base_runtime` のみへ限定。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Makefile](../../../../Makefile)
  - [mk/build.mk](../../../../mk/build.mk)
  - [mk/bootstrap.mk](../../../../mk/bootstrap.mk)
  - [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
  - [scripts/proteus_build_core.scm](../../../../scripts/proteus_build_core.scm)
  - [scripts/gen_lib_registry_core.scm](../../../../scripts/gen_lib_registry_core.scm)
  - [scripts/gen_interp_sbi.scm](../../../../scripts/gen_interp_sbi.scm)
  - [tests/compiler/test_quality_gates_parallel.sh](../../../../tests/compiler/test_quality_gates_parallel.sh)
  - [tests/compiler/test_incremental_build.sh](../../../../tests/compiler/test_incremental_build.sh)
  - [tests/compiler/test_rebuild_cascades.sh](../../../../tests/compiler/test_rebuild_cascades.sh)
  - [.githooks/pre-commit](../../../../.githooks/pre-commit)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [Makefile](../../../../Makefile)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [scripts/proteus_build_core.scm](../../../../scripts/proteus_build_core.scm)
- [x] [tests/compiler/test_rebuild_cascades.sh](../../../../tests/compiler/test_rebuild_cascades.sh)

---

## 4. セキュリティ・ビルド整合性の考慮 / Security & Build Integrity
- **一時ファイルの安全性（CWE-377）**: `UPDATE_FILE_IF_CHANGED` マクロが扱う一時ファイルはすべて `build/` 配下に限定し、`/tmp` を使用しない。
- **3 段階ブートストラップ不動点の完全性**: [mk/bootstrap.mk](../../../../mk/bootstrap.mk) の `stage2_*` / `stage3_*` ルールでは `build/stage1-modular` / `build/stage2-modular` を通常前提条件のまま維持。
- **ABI 変更時の決定論的フル再ビルド保証**: `STRICT_COMPILER_DEP=1` を指定することで、全モジュール・AOT ツール 7 本へコンパイラ更新が伝播することを確認。
- **非ネイティブ / フォールバック互換性**: `test_quality_gates_parallel.sh`（`^INTERP_COMPILER_DEP :=` および `$(INTERP_COMPILER_DEP)` 参照 7 箇所）は **61/61 PASS**。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1430-perf-eliminate-redundant-full-rebuild-cascades`

1. `Makefile` に `STRICT_COMPILER_DEP ?= 0` と `COMPILER_DEP_PIPE`、`.PHONY` へ `test_rebuild_cascades` を追加。
2. `mk/build.mk` の GC 7 ルール、C99 10 ルール、AOT ツール 16 本を精密化（`STRICT_COMPILER_DEP=0` かつ `build/proteus-modular` 既存時の `INTERP_COMPILER_DEP` 空化含む）。
3. `mk/build.mk` に `UPDATE_FILE_IF_CHANGED` と `.stamp` ラッパー＋欠損時自己修復を導入し、未読 `$(PROTEUS_NET_LIBS)` / `$(PROTEUS_WORKBENCH_LIBS)` を除去。
4. `scripts/proteus_build_core.scm` の `%pb-ensure-tool!` と `pb-cmd-graph` を更新。
5. `tests/compiler/test_rebuild_cascades.sh`（7 グループ 33 アサーション）を追加し `mk/test_compiler.mk` に登録。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make -n -W src/backends/wasm/170_backend_wasm.scm jit` が `gc_backend_multi_tools` + リンクのみ、`vm` が 0 ステップ、`proteus-cc` が `gc_backend_multi_tools` + リンクのみ。
- [x] `bin/proteus-boot` 更新時に `pre-commit` AOT ツール 7 本および `make jit` 下流 GC モジュールの不要再ビルドが発生せず、`STRICT_COMPILER_DEP=1` では全 7 ツールへ伝播。
- [x] `gen_lib_registry` が `http_impl.scm` 等の未読ライブラリ更新で無限再実行されない。
- [x] ウォーム状態での `050_cp0.scm` 1 ファイル更新 `make -j4 jit` が **10,839 ms**（`<20s`）で完了し、2 回目の `make jit` が 0 作業。
- [x] 検証結果:
  - `make test_rebuild_cascades`: **33/33 PASS**
  - `make test_quality_gates_parallel`: **61/61 PASS**
  - `make test_proteus_build_orchestrator`: **6/6 PASS**（45/45 ユニット、0 ドリフト、`make`/`bash` 遮断下 `pre-commit` & `bootstrap --quick --skip-stage0`）
  - `./bootstrap.sh --quick --skip-stage0`: **PASS**（`bin/proteus-boot` 保持）
  - `bash .githooks/pre-commit`: **PASS**（792 ファイル S 式リント、0 リンクエラー、Pages/公開主張/Zero-Gauche/Dockerfile 全 PASS）
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff lines）
  - `make test_verify_regression`: **73/73 PASS**
  - ※ `test_incremental` 既知メモ: 全 3 ステップとも **1 モジュールのみ再ビルド（連鎖ゼロ）** を確認。既存の `10,000 ms` 閾値超過のみ Issue #1431/#1432/#1433 の範囲（`lir_passes`: 内蔵 `--as`/`--ld` `13,581 ms` vs `BOOTSTRAP_HOST_TOOLS=1` `8,734 ms`、`frontend_opt_passes`: `7,003 ms`、`backend_x86_peephole`: コンパイル単体 `16,220 ms`）。本 Issue のスコープ外として閾値は維持。
