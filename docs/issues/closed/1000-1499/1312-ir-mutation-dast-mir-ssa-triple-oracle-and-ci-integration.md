---
ID: 1312
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] IR 直接ミューテーション DAST の MIR SSA 対応・3 重オラクル化および CI 常設化 (ID: 1312)

## 1. 概要 / Summary
[Issue #1296](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md) で新設した [test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm) を拡張し、以下を完了した。

1. **3 重オラクル化（`<lir-vm>` × x86-64 × C99 `gcc -O2`）**: [test_compiler.mk](../../../../mk/test_compiler.mk) の `test_ir_mutation_dast_smoke` に `native_check.c` / `mir_ssa_check.c` の厳格 C99 コンパイル・実行（`gcc -std=c99 -O2 -Wall -Wextra -Werror -pedantic`）と `mir_ssa_check.s` ネイティブ突合を追加。
2. **`%block`＋ブロック引数 MIR SSA 直接ミューテータ・`132c` 5 パス差動検証・DDMin 縮約**: [test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm) に Groups 4–6（4 シード・4 ミューテータ・`eval-lir-program-with-block-profile`・`verify-mir-ssa`・`16` 反復 `132c` 5 パス＋`lower-mir-ssa-to-mach-lir` 差動・`mir-delta-shrink` 故障注入自己テスト）を実装。
3. **CI 必須ゲート常設化**: [ci.yml](../../../../.github/workflows/ci.yml) の `IR Verification Gates` ステップへ `test_ir_mutation_dast_smoke` を組み込み。
4. **副産物として検出・修正した実コンパイラバグ 4 件**:
   - [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm)（LICM）: `%mir-phys-reg-opnd?` を追加し、`%set-boolean`（フラグ依存）および物理レジスタ読取（例: `(%mov (%reg i64 go) %ret)`）がループ外へ巻上げられる無限ループバグを修正。GVN にも同様の物理レジスタ保護を追加。
   - [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm)（SCCP）: 単一代入命令のブロック間格子伝播（`global-lat-box`）・未定義/複数定義 vreg の `'bottom` 初期化（`non-single-base`）・未畳み込み終端命令からの Fail-Closed 到達性閉包を追加し、`'top` 条件で両分岐ブロックを誤削除して `undefined-target` となるバグを修正。
   - [160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm)（C99 バックエンド）: `c-reg->str` / `c-base-ptr-str` に `%rsp`/`rsp` → `reg_sp` を追加（`_pctrsp` 未宣言エラー解消）し、`%return` が `*c-in-scheme-entry*` 時は `return reg_ret;` を出力するよう修正。
   - [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)（x86-64 バックエンド）: `scheme_entry`（非 `c-tu`）内の `%block` に含まれる `%return` へエピローグ（`add rsp, 8; pop r12; ret` 等）を展開し、`SIGSEGV` を修正。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #973 (SSA SCCP / GVN / ADCE)](../0500-0999/973-implement-ssa-sccp-gvn-adce-and-decompose-lir-peephole.md)
  - [Issue #976 (SSA ループ解析 ＆ LICM)](../0500-0999/976-implement-ssa-loop-analysis-and-licm-pass.md)
  - [Issue #1293 (IR 検証 Phase V1: CI 統合＆ゼロ Gauche DAST)](./1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR 直接ミューテーション DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)

---

## 3. 変更ファイル / Changed Files
- [tests/lir/test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm): Groups 4–6（MIR SSA シード 4 種・ミューテータ 4 種・16 反復 `132c` 5 パス差動・`mir-delta-shrink`・`minimal_mir_repro.scm` 出力・`mir_ssa_check.{s,c,expected.txt}` 出力）
- [mk/test_compiler.mk](../../../../mk/test_compiler.mk): `test_ir_mutation_dast_smoke` に `native_check.{s,c}` および `mir_ssa_check.{s,c}` の 3 重オラクル検証（`gcc -std=c99 -O2 -Wall -Wextra -Werror -pedantic`）を追加
- [.github/workflows/ci.yml](../../../../.github/workflows/ci.yml): `test_ir_mutation_dast_smoke` を CI 必須ゲートへ常設化
- [src/lir/132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm): LICM/GVN の `%set-boolean`/物理レジスタ読取保護および SCCP のブロック間格子伝播・Fail-Closed 到達性閉包
- [src/backends/c/160b_c_isel.scm](../../../../src/backends/c/160b_c_isel.scm): `%rsp`/`rsp` 対応および `scheme_entry` 内 `%return` の戻り値出力修正
- [src/backends/x86_64/140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm): `scheme_entry`（非 `c-tu`）内 `%block` の `%return` エピローグ展開修正
- [README.md](../../../../README.md), [SECURITY.md](../../../../SECURITY.md), [VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md), [site/index.html](../../../../site/index.html), [bin/proteus-boot](../../../../bin/proteus-boot): `verify_public_claims.py --sync` および 3 段ブートストラップ成果物同期

---

## 4. セキュリティ対策 / Security Controls
| 脅威 / CWE | 対策（Fail-Closed） |
| :--- | :--- |
| **CWE-22** | 全出力先を固定ディレクトリ `build/ir_mutation_dast/` に限定 |
| **CWE-78** | [test_compiler.mk](../../../../mk/test_compiler.mk) のシェル変数をダブルクォート化し固定パスのみ使用 |
| **CWE-400** | 決定論シード・反復上限（LIR `24` / MIR SSA `16`）・Fuel `50000`・DDMin ステップ上限 `200`・実測 **`8.805s` (< 15s)** |
| **CWE-674** | CFG 到達性閉包（`64` 回）・フォールスルー畳み込み（`16` 回）・DDMin ステップ上限で有界化 |
| **CWE-758** | strict-UB `<lir-vm>`・`verify-mir-ssa`・`gcc -std=c99 -O2 -Wall -Wextra -Werror -pedantic` を全件通過 |

---

## 5. 検証結果 / Verification Results
- `time make test_ir_mutation_dast_smoke`: **`179 passed (Total: 179)` / `8.805s` (< 15s)**
  - `[TRIPLE-LIR] vm=42 x86-64=42 c99=42`
  - `[TRIPLE-MIR] vm=42 x86-64=42 c99=42`（`mir_ssa_check.s` に `..L_ut_hdr__124` / `..L_uf_hdr__129` 出力を確認）
  - `minimal_mir_repro.scm` 自動縮約（`<= 12` 命令）＆再読込検証 PASS
- `ci.yml` YAML 検証: **`ci.yml YAML OK`**
- `make test_braun_ssa_arbitrary_cfg test_loop_unswitch_bce test_axiom_typed_lir`: **`74/74`** / **`10/10`** / **`78/78`**
- `make verify_zero_gauche lint_sexpr test_lint_sexpr verify_module_headers test_verify_module_headers test_r7rs_traceability verify_wasm_stubs_parity`: **PASS**（`lint_sexpr`: `710 file(s)`、`test_lint_sexpr`: `29` tests、`verify_module_headers`: `0 errors`、`test_verify_module_headers`: `17/17`、`test_r7rs_traceability`: 202 `.sld` / 86 `.scm`）
- `make test_self_sast self_sast`: **`148/148 PASSED`** / **`0 violation(s)`**
- `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **`stage2-modular == stage3-modular`**（SHA-256: `f68a36798607137a93cb64453ac02583944334c4b476bbfb5de0d4b139a6e0d6`、`12,762,640 B`）
- `make -j4 proteus-cc && make test_c99_sast_pack verify_kernel_boundary check_scheme_no_diff`: **`proteus-cc` リンク成功**・`test_c99_sast_pack` **`68/68`**・`verify_kernel_boundary` **`nm zero-embed: 0`**・`check_scheme_no_diff` **`0 diff`**
- `python3 scripts/verify_public_claims.py --sync` ＆ `bash .githooks/pre-commit`: 同期・全 3 ゲート PASS
