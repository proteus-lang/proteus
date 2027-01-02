---
ID: 1365
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] Direct Cogen 生成 <dsl>c の .rodata 辞書凍結（0ms 起動）＆ ウォームキャッシュ高速化（bitwise-arithmetic-shift インライン化・ネイティブ SHA-256 フック） (ID: 1365)

## 1. 概要 / Summary
現行コードベースを精査した結果、以下の 2 つの具体的ギャップが残っている:

1. **Direct Cogen 生成 `<dsl>c` への `.rodata` 凍結シリアライズ未配線**: コンパイラ本体には `freeze-serialize-to-rodata` / `freeze-serialized->bytevector`（[sbi.scm](../../../../src/core/sbi.scm)）および `assemble-and-build-elf-with-rodata`（[144_backend_x86_elf.scm](../../../../src/backends/x86_64/144_backend_x86_elf.scm): 読取専用 `.rodata` `PF_R` に `ULFRZDAT` + `__proteus_frozen_graph_root` を格納）がすでに存在するが、`emit-x86-64-elf` が凍結ペイロードを受け取る経路を持たず、Direct Cogen（`cogen-driver-prepare!`）が不変の PEG 文法・演算子テーブルを ELF `.rodata` へ凍結埋め込みできていない。
2. **シフト高速経路整合 ＆ プラガブル・ネイティブ SHA-256 フック未整備**: [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) はすでに定数・動的カウント `arithmetic-shift` / `bitwise-arithmetic-shift` を直接 `%shl` / `%sar` 展開しているが、[value_tagging.scm](../../../../src/workbench/value_tagging.scm) の定数シフト高速経路整合性・ゼロ `idiv` 検証が未固定であり、また [ucng_cache.scm](../../../../src/driver/ucng_cache.scm) は x86-64 accel slab または Pure-Scheme `sbi-sha256-bytevector-range` の 2 択のみで、Dual-Mode `(proteus contrib sha256)`（[sha256.sld](../../../../lib/proteus/contrib/sha256.sld)）を接続するプラガブルネイティブ SHA-256 フックと 3 経路ビット完全一致監査が未整備である。

本 Issue では、生成 `<dsl>c` への ELF `.rodata` 凍結埋め込み配線、`value_tagging.scm` / `129_lir_primitives.scm` のゼロ `idiv` シフト検証、および `ucng_cache.scm` へのネイティブ SHA-256 フック統合を実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [144_backend_x86_elf.scm](../../../../src/backends/x86_64/144_backend_x86_elf.scm)
  - [sbi.scm](../../../../src/core/sbi.scm)
  - [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)
  - [ucng_cache.scm](../../../../src/driver/ucng_cache.scm)
  - [sha256.sld](../../../../lib/proteus/contrib/sha256.sld)
  - [test_freeze_graph_rodata.scm](../../../../tests/workbench/test_freeze_graph_rodata.scm)
  - [Issue #883 (Freeze Graph Serialization & .rodata Guard)](../0500-0999/883-implement-freeze-graph-serialization-and-rodata-guard.md)
  - [Issue #890 (Integrate Freeze-Serialized .rodata into ELF Emitter)](../0500-0999/890-integrate-freeze-serialized-rodata-into-elf-emitter.md)
  - [Issue #1150 (Per-Library .ubc/.ucng Cache & AOT Split Object Linking)](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [cogen.scm](../../../../src/workbench/cogen.scm)
- [x] [144_backend_x86_elf.scm](../../../../src/backends/x86_64/144_backend_x86_elf.scm)
- [x] [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)（`link-elf64-relocatable-objects` への凍結 `.rodata` 配線）
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [value_tagging.scm](../../../../src/workbench/value_tagging.scm)
- [x] [ucng_cache.scm](../../../../src/driver/ucng_cache.scm)
- [x] [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)（既存 `%shl`/`%sar` 定数シフト高速経路を監査・整合確認）
- [x] [sha256.sld](../../../../lib/proteus/contrib/sha256.sld)（3 経路 SHA-256 ビット完全一致を検証）
- [x] [wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm) / [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm)
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)
- [x] [test_cogen_rodata_and_cache_perf.scm](../../../../tests/workbench/test_cogen_rodata_and_cache_perf.scm)（新規）
- [x] [test_cogen_rodata_and_cache_perf.sh](../../../../tests/workbench/test_cogen_rodata_and_cache_perf.sh)（新規）

---

## 4. セキュリティ・脅威モデルと設計制約 / Security & Constraints
- **CWE-400（`.rodata` 肥大化 DoS）**:
  - `freeze-serialize-to-rodata` の上限ガード（`*cogen-rodata-max-bytes* = 1048576` = 1 MiB、`E-RODATA-OVERFLOW`）を必ず通し、過大文法テーブルによる ELF 肥大化を Fail-Closed で拒否する。
- **ハードウェア書込保護（`PF_R`, 非書込）**:
  - 凍結 `.rodata`（`__proteus_frozen_graph_root` / `ULFRZDAT`）は書込権限 `PF_W` を持たない読取専用 ELF セクション（`A` フラグ、`PF_R`）に配置し、書込試行はハードウェア例外でトラップされることを保証する。
- **SHA-256 ダイジェスト完全性（CWE-345）**:
  - 登録されたネイティブ SHA-256 フックの返却値は厳密に 32 バイト `bytevector` であることを検証し、不正返却時は Fail-Closed で Pure-Scheme `sbi-sha256-bytevector-range` へフォールバック（または異常計上）し、ビット完全一致を保証する。
- **ゼロ差分 ＆ Wasm Preview 予算**:
  - `*elf-frozen-rodata-payload*` の既定値は `#f` とし、通常 Scheme コンパイル（`check_scheme_no_diff`: 0 diff）を完全不変に保つ。`cogen.scm` への追加は最小限にし、`proteus-codegen-preview.wasm < 7.5 MiB` を維持する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1365-cogen-rodata-freeze-and-fast-sha256-cache`

1. **Direct Cogen ELF `.rodata` 凍結ペイロード配線（[144_backend_x86_elf.scm](../../../../src/backends/x86_64/144_backend_x86_elf.scm)、[cogen.scm](../../../../src/workbench/cogen.scm)、[driver.scm](../../../../src/driver/driver.scm)、[module_header.scm](../../../../src/core/module_header.scm)）**:
   - [144_backend_x86_elf.scm](../../../../src/backends/x86_64/144_backend_x86_elf.scm) にボックス化 `*elf-frozen-rodata-payload*`（既定 `#f`）、`set-elf-frozen-rodata-payload!`、`elf-frozen-rodata-payload`、`clear-elf-frozen-rodata-payload!` を追加する。
   - `emit-x86-64-elf` を更新し、ペイロードが非 `#f` のときのみ `assemble-and-build-elf-with-rodata` を呼び出し（`guard`/cleanup で必ずクリア）、`#f` のときは従来経路を 100% 維持する。
   - [cogen.scm](../../../../src/workbench/cogen.scm) に `cogen-build-frozen-rodata-bv`（`*cogen-rodata-max-bytes*` 上限付き `freeze-serialize-to-rodata` → `freeze-serialized->bytevector`）を追加し、`cogen-driver-prepare!` から ELF 出力前に不変 `(list peg-rules interp-rules runtime-model entry-rule)` を凍結登録する。

2. **`bitwise-arithmetic-shift` 高速経路監査 ＆ `value_tagging.scm` 整合（[value_tagging.scm](../../../../src/workbench/value_tagging.scm)、[129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)）**:
   - [129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm) の定数・動的 `bitwise-arithmetic-shift` 展開を監査し、fixnum タグ／シフト経路に `idiv` や汎用スローコールが残っていないことを確認する。
   - [value_tagging.scm](../../../../src/workbench/value_tagging.scm) のタグ操作が常に定数シフト量（`2` / `-2`）で Pass 129 のゼロスピル `%shl` / `%sar` 高速経路に乗るよう整える。

3. **プラガブル・ネイティブ SHA-256 フック ＆ ウォームキャッシュパリティ（[ucng_cache.scm](../../../../src/driver/ucng_cache.scm)、[sha256.sld](../../../../lib/proteus/contrib/sha256.sld)）**:
   - [ucng_cache.scm](../../../../src/driver/ucng_cache.scm) に `*ucng-native-sha256-hook*`（既定 `#f`）、`ucng-register-native-sha256-hook!`、`ucng-clear-native-sha256-hook!`、`ucng-sha256-backend-kind`（`'x86-accel` / `'native-hook` / `'pure-scheme`）を追加する。
   - `ucng-sha256-bytevector-range` の優先順位を (1) x86-64 accel slab → (2) 検証済み 32 バイト `bytevector` を返す `*ucng-native-sha256-hook*`（不正返却時は Fail-Closed フォールバック）→ (3) `sbi-sha256-bytevector-range` に統一する。
   - Dual-Mode `(proteus contrib sha256)`（`sha256-digest`）をフック経由で接続し、空・単一ブロック・複数ブロック・大規模ソース入力で 3 経路ビット完全一致を確認する。

4. **検証スイート整備（`tests/workbench/test_cogen_rodata_and_cache_perf.scm`、`tests/workbench/test_cogen_rodata_and_cache_perf.sh`、[test_compiler.mk](../../../../mk/test_compiler.mk)）**:
   - 以下を検証する:
     - (a) 生成 `<dsl>c` ELF64 の読取専用 `.rodata` セクション（非書込 `A` フラグ）に `__proteus_frozen_graph_root` シンボルと `ULFRZDAT` マジックが存在すること
     - (b) 過大テーブルが `E-RODATA-OVERFLOW`（CWE-400）で拒否されること
     - (c) `value_tagging` / `bitwise-arithmetic-shift` 生成 x86-64 アセンブリに `shl`/`sar` が展開され `idiv` が 0 件であること
     - (d) 3 経路 SHA-256 ビット完全一致（`x86-accel` == Dual-Mode `sha256.sld` フック == Pure-Scheme `sbi-sha256`）・不正フック Fail-Closed・ウォーム `.ucng` キャッシュ検証レイテンシ計測
   - `test_cogen_rodata_and_cache_perf` を [test_compiler.mk](../../../../mk/test_compiler.mk) と `LINT_SEXPR_CMD` に登録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 生成 `<dsl>c` の不変文法テーブル・辞書が ELF 読取専用 `.rodata`（`__proteus_frozen_graph_root` / `ULFRZDAT`、非書込 `PF_R`）へ配置されること
- [x] CWE-400 `E-RODATA-OVERFLOW` ガードにより過大テーブルの `.rodata` 肥大化が拒否されること
- [x] `value_tagging.scm` / `bitwise-arithmetic-shift` 生成 x86-64 コードに `shl`/`sar` が展開され `idiv` が含まれないこと
- [x] SHA-256 3 経路（`x86-accel` / Dual-Mode `sha256.sld` ネイティブフック / Pure-Scheme）がビット完全一致し、不正フックの Fail-Closed とウォーム `.ucng` キャッシュ検証速度が確認できること
- [x] `proteus-codegen-preview.wasm < 7.5 MiB` が維持されること
- [x] 以下の全品質ゲートが PASS すること:
  - `make test_cogen_rodata_and_cache_perf`、`make test_freeze_graph_rodata`、`make test_workbench_cogen`、`make test_dual_mode_sld`
  - `make lint_sexpr`、`make verify_module_headers`、`make verify_zero_gauche`
  - `./bootstrap.sh`（`stage2 == stage3`）、`make -j4 jit cng vm`
  - `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression`

---

## 7. 検証サマリー / Verification Summary
- **3-Stage Bootstrap (`stage2 == stage3`)**: SHA-256 `8f218955982b71e42a916753f0082d2303724431c84b378293d3931927613e1b`（`bin/proteus-boot`: `16,168,736 B`、全 18 モジュール + `proteus_kernel_stdlib (.s/.o)` + 最終 ELF ビット完全一致）
- **Wasm Preview Size Budget**: `proteus-codegen-preview.wasm = 7,656,324 B`（`7.30 MiB < 7.5 MiB`、増分 `+28 B`、余裕 `+207,996 B / 203.1 KiB`、`test_proteus_codegen_preview_wasm_e2e` 全 8 グループ PASS）
- **テスト結果**:
  - `make test_cogen_rodata_and_cache_perf`: 32/32 単体（`ULFRZDAT` / `E-RODATA-OVERFLOW` CWE-400 / `guest-pack/unpack-fixnum` 定数シフト往復）＋ 4/4 E2E（生成 `<dsl>c` `PF_R` 非書込 `.rodata` + `__proteus_frozen_graph_root`、`shl`/`sar` 展開・`idiv` 0 件、Dual-Mode `sha256.sld` == `ucng_cache` == `hashlib.sha256` 0B/3B/200B/4KiB & 不正フック Fail-Closed、ウォーム `.ucng` キャッシュ 35–36 ms）PASS
  - `make test_ucng_cache`: 49/49 PASS（`x86-accel` == `hashlib.sha256` 含む）
  - `make test_freeze_graph_rodata` / `make test_workbench_cogen` / `make test_workbench_tagging`: PASS
  - `make test_dual_mode_sld`: 25/25 PASS
  - `make test_r7rs_traceability`: 203 `.sld` / 86 `.scm` 100% PASS
  - `make sync_public_claims && make verify_public_claims`: PASS
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff`: 0 diff）
  - `make test_verify_regression`: 73/73 PASS
  - `make -j4 lint_sexpr verify_module_headers verify_zero_gauche verify_wasm_stubs_parity`: PASS（820 ファイル、0 エラー、Wasm スタブ 32/57/7/13 一致）
