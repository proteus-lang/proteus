---
ID: 1280
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] 仮想フレームオブジェクト（FrameIndex）抽象化・単一パス Frame Finalization および LIR Verifier スタック不変条件検査 (ID: 1280)

## 1. 概要 / Summary
Gauche 0.9.15 Phase G4（[Issue #1243](./1243-gauche-phase-g4-boehm-gc-self-compilation.md)）では x86-64 レッドゾーン違反（`sub rsp` 前の負オフセット参照）が、CPython 3.12 Phase P3（[Issue #1259](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)）では [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) の `lir-compact-stack-slots` / `lir-color-stack-slots` による呼び出しフレームシフト（`shift`）とホットスロット配置の不整合（呼び出し先が `symtable_visit_stmt` のローカル変数を上書き）が発生した。

### 現状の定量インベントリ（2026-12-26 時点）
| ファイル | 行数 | スタックフレーム関連の責務 |
| :--- | ---: | :--- |
| [lir_lang.scm](../../../../src/lir/lir_lang.scm) | 427 | `%stack offset`・`%c-alloca`・`%c-sp-adjust`・`(frame-size N)` 定義 |
| [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) | 3,016 | `(frame-size N)` の 8 の倍数チェック（L1443/L1464）とスタックマップ範囲検査（L2953）のみ。**`shift` 重複・レッドゾーン・16B アライメント・`%c-sp-adjust` 収支の検査は未実装** |
| [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) | 1,830 | `lir-apply-slot-remap-and-shrink-calls`（L1228）・`lir-compact-stack-slots`（L1339）・`lir-color-stack-slots`（L1442）による生負オフセット再書換と `shift` のインプレース縮小 |
| [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) / [133b](../../../../src/lir/133b_lir_liveness_forward.scm) / [133c](../../../../src/lir/133c_lir_regalloc.scm) / [133d](../../../../src/lir/133d_lir_c99_opt.scm) / [132b](../../../../src/lir/132b_c99_mem2reg.scm) | 1,946 / 1,749 / — / 2,528 / 1,032 | 生負 `%sp` オフセットからの `escaped-ivs` / `arg-ivs` 逆推定 |
| [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm) / [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) / [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm) | 1,003 / 5,093 / 869 | `%c99-lower-alloc-bytes!`・`align-frame-shift`（L482–535 で `%direct-call`/`%c-call`/`%call-indirect` へ `shift` を焼込）・`has-alloca?` 用 `%c-sp-adjust` |
| [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm) / [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) | 1,305 / 2,505 | `c-tu-analyze-hoist-frame`（L601）・`c-tu-analyze-hoist-frame-body`（L395–600）・`x86-hoist-rsp-disp`/`mem-offset`/`opnd`（L630–671）・`x86-call-frame-adjustments`（L672–695）・`select-instructions-function`（L1066–1195） |
| [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm) / [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm) / [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm) / [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm) | 2,208 / 1,691 / 1,688 / 5,265 | `%stack`・`(frame-size N)` の多重バックエンド消費 |

### 過去の重大な不具合と構造的根本原因
- **Gauche G4 (`#1243`)**: x86-64 レッドゾーン違反（プロローグの `sub rsp, hoist-f` 未実施のまま `-128` 超過の負オフセット `[rsp - N]` や呼出・GC スタック走査をまたぐ参照が発生）。
- **CPython P3 (`#1259`)**: `lir-compact-stack-slots` / `lir-color-stack-slots` / `lir-apply-slot-remap-and-shrink-calls`（`133_lir_peephole.scm:1228–1645`）がローカルスロット再配置と呼出 `shift` 縮小を個別実施した結果、`symtable_visit_stmt` の生存ローカル変数を呼出先が上書き。
- **根本原因**: ローカル変数・スピル・呼出引数領域・動的 `alloca` の物理 `[%sp + offset]` 計算および `shift` 更新が **5 層（C99 Lower / 132b / 133 / 133a–d / 140c）に分散** しており、単一の正規フレームレイアウトと Fail-Closed なスタック不変条件検査器が存在しない。

本 Issue では仮想フレームオブジェクト（`FrameIndex`）抽象化、単一パス Frame Finalization（`src/lir/134_lir_frame_finalize.scm`）、および `lir_verifier.scm` でのスタック不変条件 Fail-Closed 検査（`LIR-FRAME-001..005`）を導入する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1243 (Gauche Phase G4)](./1243-gauche-phase-g4-boehm-gc-self-compilation.md)
  - [Issue #1259 (CPython 3.12 Phase P3)](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [Issue #1278 (proteus-cc 世代別 GC・O(1) 文字列長・大型 TU ゲート)](./1278-proteus-cc-arena-gc-o1-string-length-and-large-tu-budget.md)
  - [Issue #1279 (x86-64 Peephole 構造化・共通 CFG/Liveness・Fail-Closed 化)](./1279-x86-peephole-structured-asm-shared-cfg-allowlist-and-ssa-migration.md)
    - **スコープ境界**: `#1279` は x86-64 Peephole（`143*`）の構造化・共通 CFG/Liveness・Allow-List Fail-Closed 化を完了済み。本 Issue（`#1280`）は仮想 `FrameIndex`、単一パス Frame Finalization、および LIR スタック不変条件検査を担当する。
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 実行可能意味論 ＆ 変換検証設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- ビルド・テスト登録:
  - [mk/sources.mk](../../../../mk/sources.mk)
  - [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
  - [Makefile](../../../../Makefile)
- LIR コア ＆ 新規 Finalizer:
  - [lir_lang.scm](../../../../src/lir/lir_lang.scm)
  - [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)
  - [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm)
  - [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm)
  - [133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm)
  - [133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm)
  - [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm)
  - 新規追加予定: `src/lir/134_lir_frame_finalize.scm`
- C99 フロントエンド:
  - [c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)
  - [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm)
  - [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)
- バックエンド ＆ VM:
  - [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)
  - [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)
  - [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)
  - [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)
  - [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)
  - [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)
- テスト:
  - [test_lir_verifier.scm](../../../../tests/lir/test_lir_verifier.scm)
  - 新規追加予定: `tests/lir/test_lir_frame_verifier.scm`

---

## 4. セキュリティ・脅威モデル分析 / Threat Model & Security Requirements

| 脅威 / CWE | 発生経路 | セキュリティ要件・緩和策 |
| :--- | :--- | :--- |
| **CWE-121 / CWE-787**（スタックバッファ / フレーム上書き） | 呼出 `shift` が生存ローカル変数・スピルと重複（`#1259`）、または `%c-sp-adjust` の不均衡で呼出先フレームが破損 | 単一パス Region A/B/C 非重複配置（`134_lir_frame_finalize.scm`）と `LIR-FRAME-002`（呼出引数領域・生存スロット非重複）/ `LIR-FRAME-005`（`%c-sp-adjust` 収支一致）を Fail-Closed で強制 |
| **CWE-119 / CWE-824**（レッドゾーン / 未確保スタック領域破壊） | 非リーフ関数・`-128B` 超過・`%inline-asm`・`va_start` 環境で負 `[rsp - N]` 参照が発生（`#1243`） | `140c_x86_layout.scm` が確定 `(frame-layout ...)` を直接消費してプロローグ `sub rsp` を厳密確保し、`LIR-FRAME-004`（レッドゾーン非侵害）で検証 |
| **CWE-682 / ABI 障害**（16B スタックアライメント違反） | 不整列な `shift` または `%c-sp-adjust` により SSE `movaps` 等が `#GP` クラッシュ | `LIR-FRAME-003`（呼出時 16B アライメント不変条件：`shift % 16 == 8` 等）および `LIR-FRAME-005` を Fail-Closed で検査 |
| **CWE-400**（スロット彩色・検証器の計算量 DoS） | 大型 CPython TU（`Parser/parser.c`, `Objects/unicodeobject.c`）での彩色・検証の膨張 | O(N log N) 区間彩色およびスロット数・命令数上限（budget）を設け、超過時は安全側（非共有固定配置）へフォールバックし、`test_c99_large_tu_budget` / `test_cpython_tu_budget` 予算を維持 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1280-virtual-frame-index-and-stack-verifier`

### WP1: `L_lir` 仮想フレームスキーマ定義 ＆ 単一パス `src/lir/134_lir_frame_finalize.scm` 新設
1. **[lir_lang.scm](../../../../src/lir/lir_lang.scm) 拡張**:
   - 関数属性 `(frame-objects (obj ...))`（各オブジェクトは `(id kind size align escaped? live-hint)`：`kind` は `'local` / `'spill` / `'aggregate` / `'sret` / `'va-area` / `'out-arg`）および確定済み `(frame-layout (total-size N) (hoist-size H) (has-alloca? bool) (red-zone-safe? bool) (max-out-args M) (regions ...))` を追加。
   - オペランド形式 `(%fi id off)`（`id` は非負整数、`off` はオブジェクト内非負バイトオフセット）を正式文法へ追加し、`frame-finalize` 完了後はすべて物理 `(%stack off)` へ解決される不変条件を規定。
2. **新規パス `src/lir/134_lir_frame_finalize.scm`**（[mk/sources.mk](../../../../mk/sources.mk) 登録）:
   - 関数ボディの `%fi` / 仮想フレームオブジェクトを **3 つの互いに素な領域（Disjoint Regions）** へ単一パス確定する:
     - **Region A（固定・エスケープ領域）**: `escaped?` / `aggregate` / `sret` / `va-area` / `%inline-asm` 参照スロットを最大アライメント準拠で配置し再配置対象外に固定。
     - **Region B（彩色・再利用領域）**: 非エスケープ `local` / `spill` を O(N log N) 区間彩色（後退ジャンプ辺保守的拡張・予算上限付き）で圧縮し、呼出のある関数ではホットスロットを `[rsp + disp8]` 近傍へ優先配置。
     - **Region C（呼出送信引数領域）**: 全呼出サイトのうち最大の `stack-arg-bytes` を Region A/B より厳密に低アドレス側（非重複）へ配置。
   - 確定したフレーム深度から全 `%direct-call` / `%c-call` / `%call-indirect` / `%call-foreign` の `shift` および `(frame-size N)` / `(frame-layout ...)` を **単一パスで一括刻印** する。
   - Scheme AOT コード生成差分ゼロ（`make check_scheme_no_diff` == 0 diff）を維持するため、初期統合は C99 関数（`c99` / 非 Scheme LIR）限定ゲートとする。

### WP2: C99 フロントエンド移行 ＆ `133_lir_peephole.scm` 分散 `shift` 再書換の廃止
1. **[c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm) / [c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm) / [lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)**:
   - `%c99-lower-alloc-bytes!` および呼出引数スロット生成（`c99_lower_abi.scm:460–545`）から `(frame-objects ...)` メタデータと `dynamic-alloca` フラグを出力する。
   - `lower_to_lir.scm` の最終関数出力で `frame-objects` を付与し、`shift` はプレースホルダまたは初期整合値として `134_lir_frame_finalize.scm` の単一刻印へ委譲する。
2. **[133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) の整理**:
   - Pass 133c/133d 最適化・合体完了直後に `134_lir_frame_finalize.scm` を 1 回だけ呼び出す構造へ移行。
   - 分散して生負 `%sp` オフセットと `shift` を書き換えていた `lir-compact-stack-slots`（L1339）・`lir-color-stack-slots`（L1442）・`lir-apply-slot-remap-and-shrink-calls`（L1228）を廃止・置換する。

### WP3: バックエンド単一ソース消費（`140c_x86_layout.scm`）＆ 多重バックエンド整合確認
1. **[140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm) / [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)**:
   - `(frame-layout ...)` が存在する関数では、`c-tu-analyze-hoist-frame` での再逆算を行わず確定値を直接消費してプロローグ／エピローグ・`x86-hoist-rsp-disp`・`x86-call-frame-adjustments` を生成する。
   - 非リーフ関数・`frame-size > 128B`・`%inline-asm`・`va_start`・`%c-alloca` 関数でレッドゾーン非侵害（`sub rsp` 必須）を厳格保証する。
2. **多重バックエンド ＆ VM 整合確認**:
   - [150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)・[160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)・[170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)・[lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm) が確定後 LIR において未解決 `%fi` を 0 件で受け取り、`frame-layout` 属性があっても後方互換かつ無退行で動作することを検証する。

### WP4: `lir_verifier.scm` スタック不変条件検査（`LIR-FRAME-001..005`）＆ 負例テスト
1. **[lir_verifier.scm](../../../../src/lir/lir_verifier.scm) に `lir-verify-stack-frame-invariants` を実装**（Fail-Closed 診断コード付き）:
   - **`LIR-FRAME-001`**: 確定後 LIR に未解決 `(%fi ...)` オペランドが残存している、または不正な `(frame-objects ...)` / `(frame-layout ...)` 形式。
   - **`LIR-FRAME-002`**: 呼出引数領域（`[-shift, -shift + stack-arg-bytes)`）と生存ローカル/スピルスロットが重複、またはエスケープ固定領域（Region A）と再利用領域（Region B）が重複。
   - **`LIR-FRAME-003`**: 呼出サイトの `shift` または確定 `frame-size` が ABI の 16B アライメント不変条件（例: 非 alloca 関数で `shift > 0 && shift % 16 == 8`、`(frame-size) % 8 == 0`）に違反。
   - **`LIR-FRAME-004`**: x86-64 レッドゾーン違反（非リーフ関数・`%inline-asm` 混在・`128B` 超過で未確保の負 `%sp` 参照）。
   - **`LIR-FRAME-005`**: `%c-sp-adjust` の静的収支不均衡（分岐合流・関数出口で `delta != 0`）。
2. **新規テスト `tests/lir/test_lir_frame_verifier.scm`**（[mk/test_compiler.mk](../../../../mk/test_compiler.mk) の `test_lir_frame_verifier` ＆ `lint_sexpr` ターゲットおよび [Makefile](../../../../Makefile) `.PHONY` へ登録）:
   - `LIR-FRAME-001..005` の各 Fail-Closed 負例（`#1243` レッドゾーン違反再現、`#1259` `symtable_visit_stmt` 呼出 `shift` 上書き再現、未解決 `%fi`、非整列 `shift`、不均衡 `%c-sp-adjust`）。
   - 正常系: Region A/B/C 非重複・ホットスロット `disp8` 配置・動的 `alloca`・`va_list`・`sret`・大型 `frame-objects` 予算上限フォールバック。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `src/lir/134_lir_frame_finalize.scm` が Region A/B/C 非重複配置・全呼出 `shift` 刻印・`(frame-size N)`/`(frame-layout ...)` 確定を単一パスで担い、`133_lir_peephole.scm` の `lir-compact-stack-slots` / `lir-color-stack-slots` / `lir-apply-slot-remap-and-shrink-calls` による分散 `shift` 再書換が解消されていること
- [x] `lir_verifier.scm` が `LIR-FRAME-001..005`（未解決 `%fi`・スタック重複・16B アライメント・レッドゾーン違反・`%c-sp-adjust` 不均衡）を Fail-Closed で検出し、`test_lir_frame_verifier` および `test_lir_verifier` が 100% PASS すること
- [x] Scheme AOT コード生成に意図しない差分がないこと（`make check_scheme_no_diff` == 0 diff）
- [x] C99 / Lua / CPython / 4 系統差動 / 大型 TU 予算スイート（`test_c99_e2e`, `test_c99_stdarg`, `test_c99_setjmp_longjmp`, `test_c99_funcptr_and_switch_cfg`, `test_c99_tls_le`, `test_c99_struct_union_layout`, `test_c99_pointers_and_escape`, `test_c99_large_tu_budget`, `test_cpython_tu_budget`, `test_lua_e2e`, `test_cpython_p3`, `test_backend_4way_diff`, `test_c99_lir_vm_checked`）が 100% PASS すること
- [x] 必須 5 品質ゲート（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `verify_wasm_stubs_parity`, `./bootstrap.sh` 3 段階不動点 `stage2 == stage3`）がすべて PASS すること

---

## 7. リスクと緩和策 / Risks & Mitigations
- **Scheme AOT コード生成差分**: `134_lir_frame_finalize.scm` の初期適用は C99 関数（非 Scheme LIR）に限定し、各 WP 完了時に `make check_scheme_no_diff` == 0 diff を確認する。
- **`alloca` / VLA ＆ `%c-sp-adjust` の相互作用**: `has-alloca?` 関数は `%rbp` フレームポインタ基準で Region A/B と動的領域を分離し、`LIR-FRAME-005` で呼出前後の `%c-sp-adjust` 収支ゼロを検証する。
- **`%inline-asm` スタックオペランドの安全性**: `%inline-asm` を含む関数はレッドゾーン非安全とみなし、Region A 固定配置＋明示プロローグ `sub rsp` を必須化する。
- **大型 CPython TU での時間・RSS 膨張（CWE-400）**: 区間彩色と検証器にスロット数/反復上限を設け、`env -u PROTEUS_GC_PROFILE make test_c99_large_tu_budget test_cpython_tu_budget` で予算維持を確認する。
- **自己ホスティング制約**: 新規 `134_lir_frame_finalize.scm` を含む全変更ファイルで 2 引数 `+`/`*`、first-class `car`/`cdr` 回避、ローカル `set!` 回避（`cons` ボックス利用）を遵守し、`lint_sexpr` および `./bootstrap.sh` で検証する。

---

## 8. 実装・検証結果サマリー / Empirical Verification Summary

### コード規模・構造変化
| 対象 | Before (`a14f094`) | After (Issue #1280) | 差分 / 備考 |
| :--- | ---: | ---: | :--- |
| [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm) | 1,830 行 | 1,419 行 | **-411 行 (-22.5%)**。分散 `shift`/スロット書換を廃止し薄い委譲ラッパ化（`lir-floor8` は `133a`/`133c`/`module_header.scm` 互換のため維持） |
| [134_lir_frame_finalize.scm](../../../../src/lir/134_lir_frame_finalize.scm) | — | 627 行 | 新設。`%fi` 解決・Region A/B/C 非重複配置・単一パス `shift` 刻印・CWE-400 予算フォールバック。`SAST-SELFHOST-*` 警告 **0 件** |
| [test_lir_frame_verifier.scm](../../../../tests/lir/test_lir_frame_verifier.scm) | — | 368 行 | 新設。正常系・`LIR-FRAME-001..005` 負例・再利用スロット・ループ後退辺・分割 4B+4B ストア等 **32/32 PASS** |

### 検証中に発見・修正した不具合
1. **`140c_x86_layout.scm:1098` `hoist-f` 過大膨張**: `c-tu-analyze-hoist-frame` が確定した `raw-hoist-f = 1352` を 16B 丸め済み `fl-total = 1360` 由来で `1368` へ上書きし、`stdarg_oracle.c (-O2)` のスタック引数が `[rsp + 16]` へずれていた問題を `(= raw-hoist-f 0)` 条件に限定して解消。
2. **`lir_verifier.scm` `LIR-FRAME-002` 生存判定の精緻化**: 単調スカラー `min-neg` では再利用された死んだ送信引数スロットで偽陽性（`stdarg_oracle.c`）が、単一ストア被覆判定では `{float, float}` 等の分割 4B+4B ストアで偽陽性（`xmm_abi_e2e.c -O2`）が発生したため、自己完結した区間差分 `[lo, hi) \ [st-lo, st-hi)` 付き後向き CFG 生存解析（`%lir-frame-check-call-overlap`）へ高度化。

### 検証マトリクス結果（すべて 100% PASS）
| カテゴリ | 検証項目 | 結果 |
| :--- | :--- | :--- |
| 静的ゲート | `verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` / `verify_wasm_stubs_parity` | PASS（`686` ファイル / `27` 単体 / `196 .sld` + `86 .scm` / `17,23,3,11`） |
| Scheme 不変性 | `make check_scheme_no_diff` (`baseline=a14f094`) | **0 diff** |
| 3 段階不動点 | `./bootstrap.sh` (`stage2-modular == stage3-modular`) | **PASS**（全 14 モジュール + `proteus_kernel_stdlib` + ELF 一致、SHA-256: `02606118b3c74562b41ebb343400dbd22866a0e3b1517d1c90d0f161bf1b4d2e`、`bin/proteus-boot`: `11,493,528 B`） |
| LIR / x86 検証 | `test_lir_verifier` / `test_lir_frame_verifier` / `test_143` / `test_x86_peephole_cfg_failclosed` | **79/79** / **32/32** / **49/49** / **36/36** |
| C99 スイート | `test_c99_e2e` / `stdarg` / `setjmp_longjmp` / `funcptr_and_switch_cfg` / `tls_le` / `struct_union_layout` / `pointers_and_escape` / `floating_point` / `sse2_xmm_abi` / `c99_pch_opt` | **60/60+E2E** / **18/18+9/9** / **23/23+24/24** / **28/28+Oracle** / **15/15+Oracle** / **89/89+Oracle** / **39/39+Oracle** / **100/100+17/17** / **48/48+9/9** / **28/28+18/18** |
| 大型 TU 予算 | `test_c99_large_tu_budget` / `test_cpython_tu_budget` | 合成 TU 単体 `329MB / 3037ms`・4 並列 `1316MB`・CWE-400 `158MB / 303ms`・`string-length` `18ms`；CPython 6/6 TU `273–452MB / 2691–5324ms` |
| 大規模実プログラム | `test_lua_e2e` / `test_cpython_p3` | Lua 5.4.7 `all.lua` 26 モジュール + `big.lua` + 171 行一致；CPython 3.12.12 `155/155` obj + `b1–b4` ALL PASS |
| 差動 / VM / 回帰 | `test_backend_4way_diff` / `test_c99_lir_vm_checked` / `test_in_memory_pipeline` / `test_verify_regression` | **24/24+3/3** / **43/43** / **6/6** / **73/73** |

> 備考（本 Issue 外の既存事項）: `tests/backend/test_builtin_as.sh:132,136` の SIGPIPE（`exit=141`）、`test_axiom_bv_solver` `3.3d fix-hint`、`143d_x86_cfg_liveness.scm` の Stage 0a 監査警告（`#1279` 由来）、`test_gc_stress` Portable C 側の `bignum.scm` 欠落は本 Issue の変更対象外として未混在。
