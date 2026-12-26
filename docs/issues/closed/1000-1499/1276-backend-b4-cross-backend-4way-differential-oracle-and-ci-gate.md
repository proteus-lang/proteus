---
ID: 1276
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Backend Phase B4: 4 系統クロスバックエンド差動オラクル（LIR VM / x86-64 / C / AArch64）＆ CI 常設化 (ID: 1276)

## 1. 概要 / Summary
同一の Scheme（10 件）・C99（10 件）・混在 Polyglot LIR（4 件）の計 24 ケースを単一の Canonical `%lir-program` へコンパイルし、**LIR 参照 VM（`<lir-vm>`）/ x86-64 ELF64 / Portable C（GCC・Clang + UBSan）/ AArch64（`qemu-aarch64`）** の 4 系統（計 5 実行 = 120 実行）で一括実行・厳密突合する差動オラクルハーネスを構築し、`.github/workflows/ci.yml` へ常設統合した。

あわせて、本オラクル構築・実行過程で発見した 4 系統それぞれの実バグを最小限の修正で解消した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5, §6.4, §7）
  - [DSN-33-42 LIR 実行可能形式意味論・参照 VM ＆ 翻訳検証アーキテクチャ設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
- 前提 Issue（完了済み）:
  - [Issue #1268](1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)（F0-a）
  - [Issue #1269](1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)（F0-b）
  - [Issue #1272](1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md)（B0）
  - [Issue #1273](1273-backend-b1-extract-shared-common-driver-parallel-copy-and-data-stubs.md)（B1）
  - [Issue #1274](1274-backend-b2-modularize-portable-c-backend-meta-clauses-and-ubsan-diff.md)（B2）
  - [Issue #1275](1275-backend-b3-aarch64-structured-l-asm-pipeline-c99-opcodes-and-peephole.md)（B3）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/backends/aarch64/150a_aarch64_isel.scm](../../../../src/backends/aarch64/150a_aarch64_isel.scm)（`c-tu` 時の Scheme 固有 `x7` アリティ書換隔離、`%ret -> x6` / `%arg0 -> x0` 分離、`%return`/`%raise`/呼出/`%syscall`/`%atomic-cas!`/`%idiv`/`%udiv`/`%urem`/`%set-boolean`/`%store-values-buf`/`%apply-varargs`/`%capture-cc` 同期）
- [x] [src/backends/aarch64/150c_aarch64_runtime_stubs.scm](../../../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm)（`emit-aarch64-scheme-epilogue!` `mov x0, x6`、`proteus_continuation_invoke` `x6->x14` ＆ `mov x6, x0`、`__proteus_slow_neg`/`stub-a8`/`stub-a16` の `%ret=x6` 対応）
- [x] [src/backends/x86_64/140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)（`%c-atomic-fetch-op` `add`/`sub` の 3 引数 `append` を 2 引数 `cons`/`append` へ修正）
- [x] [src/backends/c/160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm)（`*c-fn-has-local-handler*` / `*c-fn-uses-fp*` 状態セル追加）
- [x] [src/backends/c/160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)（`c-tu` `%c-alloca`/`%fp` の `reg_fp` 保存・初期化・復元、非 Wasm `%raise` のローカルハンドラ有無ガード［Clang `goto *catch_target;` 解消］、`%c-call` 同一 TU 関数エイリアス解決）
- [x] [src/backends/c/160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)（関数エイリアスの `c99-fn-syms`/`fn-syms` 登録・前方宣言、`scheme_entry` での `reg_fp` 初期化）
- [x] [src/vm/lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（`%call-closure` 実装、ドット対 `(strings ...)` 対応、`%direct-jump` ブロック引数対応、`%jump` 間接レジスタ末尾ジャンプ対応、`%c-alloca` ＆ `%rbp` フレーム予約/保存/復元）
- [x] [tests/backend/test_backend_4way_diff_emit.scm](../../../../tests/backend/test_backend_4way_diff_emit.scm)（新規: Scheme 10 + C99 10 + Polyglot 4 単一 LIR 出力器、`lint_sexpr` 準拠・ゼロ Gauche）
- [x] [tests/backend/test_backend_4way_diff.sh](../../../../tests/backend/test_backend_4way_diff.sh)（新規: 4 系統実行・厳密突合・フリースタンディング AArch64 `_start`/`putchar`/`puts` シム・`--self-test` 負例 3 件）
- [x] [tests/backend/test_aarch64_elf_e2e.sh](../../../../tests/backend/test_aarch64_elf_e2e.sh)（`PROTEUS_REQUIRE_AARCH64_TOOLS=1` / `CI=true` 時の Fail-Closed 化）
- [x] [tests/backend/test_aarch64_b3_ir_c99_peephole.scm](../../../../tests/backend/test_aarch64_b3_ir_c99_peephole.scm)（2.4/2.5/2.6 の `%ret` = `x6` 更新）
- [x] [tests/backend/test_backend_common_shared.scm](../../../../tests/backend/test_backend_common_shared.scm)（6.2 の `(%ret %arg0) -> (x6 x0)` 更新）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)（`test_backend_4way_diff` ターゲット追加・`lint_sexpr` 登録）
- [x] [Makefile](../../../../Makefile)（`.PHONY` へ `test_backend_4way_diff` 追加）
- [x] [.github/workflows/ci.yml](../../../../.github/workflows/ci.yml)（`binutils-aarch64-linux-gnu`/`qemu-user-static` 導入、`proteus-cc` ビルド、クロスバックエンド／UBSan／AArch64／4 系統差動ゲート常設化）
- [x] [DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5.5・§7 完了更新）

---

## 4. 脅威分析とセキュリティ要件 / Threat Analysis & Security Requirements
- **CWE-22（パストラバーサル / 一時ディレクトリ汚染）**: `PROTEUS_4WAY_OUT_DIR` の非空・`..`・制御文字拒否、`mktemp -d "${TMPDIR:-/tmp}/proteus_4way_diff_1276.XXXXXX"` ＋ `trap 'rm -rf "$TMP_DIR"' EXIT`。
- **CWE-78（OS コマンドインジェクション）**: `manifest.txt` の全ケース ID を `^[a-z0-9_]+$` で検証し、全シェル引数をクォート。
- **CWE-400（無制限リソース消費）**: `<lir-vm>` fuel 上限 `2000000`、ネイティブ / QEMU 実行に `timeout 15s`〜`20s`。
- **CWE-755（サイレントスキップ / Fail-Open）**: `test_backend_4way_diff.sh` は必須ツール欠落時に必ず exit 1、`test_aarch64_elf_e2e.sh` は `PROTEUS_REQUIRE_AARCH64_TOOLS=1` / `CI=true` 時に Part A / QEMU スキップを禁止。
- **CWE-758 / CWE-190（未定義動作）**: Portable C 出力を GCC / Clang 双方で `-Wall -Wextra -Werror -Wno-unused-label -O2 -fsanitize=undefined -fno-sanitize-recover=all` 検証。
- **負例検証（`--self-test`）**: 終了コード乖離・stdout 乖離・`<lir-vm>` トラップの 3 種で Fail-Closed（非ゼロ終了）を確認。

---

## 5. 発見・修正した実バグと補足事項 / Real Bugs Caught & Notes
1. **AArch64 `c-tu` `x7` アリティ書換誤適用**: `select-arm-body` / `select-arm-function` の Scheme 規約書換が `c-tu` でも発火し `%ret` を `x7` へ退避していた不具合を `(not (car *arm-c-tu-mode*))` で隔離。
2. **AArch64 `%ret` と `%arg0` の `x0` 衝突**: `scm_fib_rec`、`scm_pairs_lists`、および全 10 件の C99 ケース（例: `b4_put_u64` の `strb w0, [x0]`）でクラッシュ・誤結果を生んでいたため、`%ret -> x6` / `%arg0 -> x0` へ分離し AAPCS64 呼出境界・スタブを完全同期。
3. **x86-64 `%c-atomic-fetch-op` 3 引数 `append`**: セルフホスティング 2 引数 `append` 違反を修正。
4. **Portable C 3 件**: `c-tu` `%c-alloca` 時の `reg_fp` 未初期化（Clang UBSan null pointer offset）、ローカル `%push-handler` なし関数の `goto *catch_target;`（Clang ビルドエラー）、および同一 TU 関数エイリアス呼出の未解決シンボル。
5. **`<lir-vm>` 4 件**: `%call-closure` 未実装、ドット対 `(strings ...)` の `cadr` 誤読、`%direct-jump` ブロック引数無視、`%jump` 間接レジスタ末尾ジャンプおよび `%c-alloca` / `%rbp` フレーム予約未対応。
6. **既存知見メモ（スコープ外・未改変）**: Scheme ループ展開器において `(let loop ((i 1) (acc 0)) (if (> i 10000) ...))` が `1 + 8k != 10000` となる既存の境界条件を確認したため、`scm_tco_loop` では `(i 0) (= i 10000)` を採用して `check_scheme_no_diff` 0 差分を維持（別 Issue で対応可能）。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `PROTEUS_REQUIRE_4WAY_TOOLS=1 make test_backend_4way_diff`: 全 **24/24** ケース（Scheme 10 + C99 10 + Polyglot 4）× 4 系統（5 実行 = **120/120** 実行、GCC/Clang UBSan クリーン）一致、`--self-test` 負例 **3/3** Fail-Closed PASS（17s）
- [x] `PROTEUS_REQUIRE_AARCH64_TOOLS=1 make test_aarch64 test_aarch64_b3 test_aarch64_elf_e2e test_aarch64_qemu`: `test_aarch64` **80/80**、`test_aarch64_b3` **38/38**、`test_aarch64_elf_e2e`（Part A **93/93** GNU `as` 一致、Part B **9/9**、Part C、Part D exit `42` ×3）、`test_aarch64_qemu` **206/206** PASS
- [x] `make test_backend_opcode_conformance`（**8/8 + 4/4 + 負例 3/3**、`x86_64 112/117`, `c 108/117`, `wasm 100/117`, `aarch64 108/117`）、`make test_backend_common_shared`（**51/51**）、`make test_polyglot_dispatch`（**35/35**）PASS
- [x] `make test_c_ubsan_diff`（**28/28 + 6/6**）、`make test_c`（**143/143**）、`UBSAN=1 make test_c`（**143/143**）PASS
- [x] `make test_c99_lir_vm_checked`（**43/43**）、`make test_lir_interpreter`（**65/65**）、`make test_lir_semantics`（**141/141**）PASS
- [x] `make check_scheme_no_diff`: **0 diff lines**（`baseline=a4a4716`）
- [x] `./bootstrap.sh`: 全 14 モジュール・`proteus_kernel_stdlib`・`stage2-modular == stage3-modular` ビット完全一致不動点（`11,290,200 B`, SHA-256 `490b25490e8131baf7d95f60e68a32bd65a31a8597e85ab81a45ea89d427f0f1`）＆ `make -j4 jit cng vm proteus-cc` PASS
- [x] `verify_zero_gauche` / `lint_sexpr`（**682 ファイル**）/ `test_lint_sexpr`（**27**）/ `test_r7rs_traceability`（**196 `.sld` + 86 `.scm`**）/ `verify_wasm_stubs_parity` / `verify_public_claims.py --sync`・`--check` / `verify_pages_site.py` / `test_proteus_codegen_preview_wasm_e2e`（**5/5**, `7.00 MiB < 7.5 MiB`, `4 imports`）/ `test_wasm_pipeline_parity_e2e`（**4/4**, `hof 642.41 ms`）/ `bash .githooks/pre-commit`（**3/3**）PASS
- [x] `.github/workflows/ci.yml` YAML 構文検証 PASS（**13 steps**）
- [x] `DSN-33-13` 更新・本 Issue の `docs/issues/closed/1000-1499/` 移動・`docs/issues/README.md` 更新（相対リンクのみ・絶対パス 0 件）
