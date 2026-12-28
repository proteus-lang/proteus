---
ID: 1293
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] IR 検証 Phase V1: 既存 Self-SAST / Self-DAST / Axiom スイートの CI 必須化・test_self_dast ゼロ Gauche 化および --verify-ir=fast|full 統合 CLI (ID: 1293)

## 1. 概要 / Summary
[DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) に基づく検証基盤の「孤立した高級検査器」状態を解消し、既存の Self-SAST / Self-DAST / Axiom 資産を **毎回確実に効く防波堤** へ統合する（IR 検証 **Phase V1**）。

コードベース実態調査で確認されたギャップは以下の 3 点である。
1. **CI カバレッジ不足**: [.github/workflows/ci.yml](../../../../.github/workflows/ci.yml) は現在 `test_axiom_kernel`（Axiom 11 スイートのうち 1 本のみ）しか実行しておらず、`test_self_sast`・`self_sast`・`test_pass_vm_tv`・`test_peephole_exhaustive`・`proof_check`・`test_post_pass_checkers`・`test_self_dast_smoke`・`test_emi_csmith_diff` が必須ゲートに含まれていない。
2. **`test_self_dast.scm` の Gauche 依存残存**: [test_self_dast.scm](../../../../tests/compiler/test_self_dast.scm) に 3 箇所の `(cond-expand (gauche ...))` ブロック（L24 `sys-getpid`、L60 `dast-run-elf-status` の `run-process`、L77 `dast-run-scheme-elf-value`［Proteus 側では `'unsupported-host` を返却］）および Gauche 固有キーワード `:if-exists :supersede`（L109 / L164）が残存している。
3. **検証プロファイル CLI の未統合**: 個別フラグ（`--verify-each-pass-vm`, `--self-sast` 等）は存在するが、大型 TU の RSS 予算（`#1278`）および `./bootstrap.sh` 速度と両立して段階運用する `--verify-ir=off|fast|full` 統合フラグが [pass_manager.scm](../../../../src/core/pass_manager.scm) / [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm) / [jit.scm](../../../../src/driver/jit.scm) に未整備である。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1278 (大型 TU RSS 予算 & 世代別 GC)](./1278-proteus-cc-arena-gc-o1-string-length-and-large-tu-budget.md)
- 後続 Issue:
  - [Issue #1294 (Phase V2: MIR/LIR 事後チェッカー＆実パス→Axiom 自動検証ブリッジ)](../../1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1295 (Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](../../1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1296 (Phase V4: Axiom Proof-Carrying 最適化＆IR 直接ミューテーション DAST)](../../1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)

---

## 3. セキュリティ・脅威モデル・制約 / Security, Threat Model & Constraints

| 脅威ベクトル / CWE | 対象 | 必須防御策 / Fail-Closed 規約 |
| :--- | :--- | :--- |
| **CWE-20**（不正検証プロファイル） | `--verify-ir=<mode>` CLI | 許可リスト `off` / `fast` / `full` のみ受理。未知値・欠損引数は即座に `DRV-VERIFY-001`（`driver.scm`）/ `C99-DRV-002`（`c_driver.scm`）で Fail-Closed 終了（exit 1）。 |
| **CWE-22**（パストラバーサル） | `test_self_dast.scm` 一時ファイル出力 | 既存の `%dast-safe-leaf-name?` ガードを維持し、`/`・`\`・NUL・`..` を含む一時ファイル名を拒否する。 |
| **CWE-78**（OS コマンド注入） | `test_self_dast.scm` のプロセス起動・stdout 捕捉 | `system()` やシェル経由を一切排除し、`process-exec`（argv 配列）および `sys-pipe` + `%posix-spawn-with-fds` + `sys-read-bv` + `sys-waitpid-status` + `sys-close` のみで捕捉する。 |
| **CWE-400**（リソース消費・CI 時間爆発） | `--verify-ir=fast`・CI 軽量 EMI | `fast` は O(N) 検査のみに限定し、`#1278` の大型 TU RSS 予算を超えないこと。CI の `test_emi_csmith_diff` は `EMI_COUNT=4 NUM_CASES=4 EMI_CASES=2` に上限制御し、`test_self_dast_smoke` には Fuel 上限を維持する。 |
| **カーネル境界・Wasm・自己ホスティング制約** | 全変更ファイル | `nm zero-embed: 0`（`verify_kernel_boundary` / `verify_compiler_kernel_boundary`）、`proteus-codegen-preview.wasm < 7.50 MiB`、`proteus-compiler.wasm < 10.00 MiB`、`verify_wasm_stubs_parity`、`check_scheme_no_diff`（`0 diff`）、`lint_sexpr`、`verify_zero_gauche`、`BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3`）を厳守。既定値 `--verify-ir=off` で既存コード生成を完全不変に保つ。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [ci.yml](../../../../.github/workflows/ci.yml)
- [x] [test_self_dast.scm](../../../../tests/compiler/test_self_dast.scm)
- [x] [common.scm](../../../../tests/passes/common.scm)（Gauche 固有 `flush` を R7RS `flush-output-port` へ統一）
- [x] [pass_manager.scm](../../../../src/core/pass_manager.scm)
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [jit.scm](../../../../src/driver/jit.scm)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)
- [x] [test_ir_verify_fast.sh](../../../../tests/compiler/test_ir_verify_fast.sh)（新規：CLI プロファイル正負例・意味非改変回帰テスト）
- [x] 実検証で検出・解消した既存スキーマ／検証器不整合:
  - [backend_lang.scm](../../../../src/backends/common/backend_lang.scm)（`L_asm_x86` / `L_asm_aarch64`: 文字列分岐ラベル、`str_pair`、TLS `tdata`/`tbss`、`%loc`/`%stack`/`%sib`、`%reg` 等）
  - [frontend_lang.scm](../../../../src/frontends/scheme/frontend_lang.scm)（`L_cst`/`L_src`/`L_core`: `case-lambda`・可変長 `lambda`/`define`・`cond`/`case` `=>`・`guard`・`do`・`let-values`/`define-values`）
  - [nanopass_meta.scm](../../../../src/core/nanopass_meta.scm)（`constant` 終端へ `bytevector?`/`vector?` 追加）
  - [lir_lang.scm](../../../../src/lir/lir_lang.scm) / [128_lir_branch_fusion.scm](../../../../src/lir/128_lir_branch_fusion.scm) / [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm)（`BlockParam` `x | lval`、`MemOffset` `moff`/`%sib`、`str_pair`、`(%jump reg)`、`(%set-boolean opnd str)`、`L_lir_managed` 宣言整合）
  - [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)（`verify-safepoint-stackmaps` 文字列ラベル、`verify-core-lir`/`verify-mir-ssa`/`verify-mach-lir` におけるバックエンド処理 6 命令の分離、`lir-sp-target-known?` の間接 `(%jump reg)` 許可）
  - [sast.scm](../../../../src/core/sast.scm)（`SAST-CWE-119` 8B 整列正オフセット引数、`SAST-CWE-400` ラベルインデックス追跡による偽陽性解消）
  - [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（`--verify-ir=full` の `PASS-VM-TV` が検出した `(%syscall si)` のスタック引数読取りバグ修正）
  - [frame.scm](../../../../src/workbench/frame.scm) / [pass_check_affine.scm](../../../../lib/proteus/synapse/passes/pass_check_affine.scm) / [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm) / [143d_x86_cfg_liveness.scm](../../../../src/backends/x86_64/143d_x86_cfg_liveness.scm)（既存 Self-SAST 23 違反解消 → `0 violation(s)`）
  - [test_axiom_bv_solver.scm](../../../../tests/axiom/test_axiom_bv_solver.scm) / [test_csmith_emi_diff.sh](../../../../tests/c99/test_csmith_emi_diff.sh)

---

## 5. 詳細実装計画 / Detailed Implementation Plan
Target Branch: `develop` (Issue #1293)

### Step 5.1: `test_self_dast.scm` のゼロ Gauche 化
- [test_self_dast.scm](../../../../tests/compiler/test_self_dast.scm) から全 3 箇所の `(cond-expand (gauche ...))` ブロックおよび全 4 箇所の `:if-exists :supersede` を除去。
- `sys-getpid`、`process-exec`、ゼロシェル `sys-pipe` + `%posix-spawn-with-fds` + `sys-read-bv` + `sys-waitpid-status` + `sys-close` を用いてネイティブ AOT バイナリ `build/test_self_dast_smoke_bin` として実行。

### Step 5.2: 3 階層統合検証プロファイル CLI（`--verify-ir=off|fast|full`）
- [pass_manager.scm](../../../../src/core/pass_manager.scm): `*verify-ir-profile*`、`verify-ir-profile`、`verify-ir-profile-active?`、`parse-verify-ir-profile-str`、`set-verify-ir-profile!`、`%verify-ir-inst-is-pure-core-leaf?`、`verify-ir-axiom-security-audit-lir!` を実装。
- [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm) / [jit.scm](../../../../src/driver/jit.scm): `--verify-ir=off|fast|full`・`--verify-ir <mode>` の解析、Polyglot 委譲転送、および CWE-20 Fail-Closed 拒否（`DRV-VERIFY-001` / `C99-DRV-002`）を実装。

### Step 5.3: `test_ir_verify_fast` 新設と `.github/workflows/ci.yml` 必須ゲート統合
- [test_compiler.mk](../../../../mk/test_compiler.mk) に `test_ir_verify_fast` を追加し、[test_ir_verify_fast.sh](../../../../tests/compiler/test_ir_verify_fast.sh) で Scheme/C99 の `off|fast|full` パリティ、意味非改変（`off` vs `fast` asm diff 0）、CWE-20 負例を検証。
- [.github/workflows/ci.yml](../../../../.github/workflows/ci.yml) に `IR Verification Phase V1 Gates` ステップを編入し YAML 構文を検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `tests/compiler/test_self_dast.scm` から全 `(cond-expand (gauche ...))` および `:if-exists :supersede` が除去され、`gosh` 非存在環境で `USE_GOSH=0 make test_self_dast_smoke` および `make verify_zero_gauche` が PASS すること
- [x] `bin/proteus` / `bin/proteus-boot` / `bin/proteus-cc` のすべてで `--verify-ir=off|fast|full` が動作し、不正モードが CWE-20 Fail-Closed（`DRV-VERIFY-001` / `C99-DRV-002`）で拒否されること
- [x] `make test_ir_verify_fast` が 100% PASS し、既定 `--verify-ir=off` で `make check_scheme_no_diff` が `0 diff` であること
- [x] `.github/workflows/ci.yml` に `test_self_sast`・`test_self_dast_smoke`・`test_pass_vm_tv`・`test_peephole_exhaustive`・`proof_check`・`test_post_pass_checkers`・`test_ir_verify_fast`・Axiom 全スイート・軽量 `test_emi_csmith_diff` が編入され YAML 妥当性および実行が PASS すること
- [x] 必須品質ゲート一式：`make verify_kernel_boundary` / `make verify_compiler_kernel_boundary`（`nm zero-embed: 0`）、`make verify_wasm_stubs_parity`、`make test_proteus_codegen_preview_wasm_e2e`（`< 7.50 MiB`）、`make test_proteus_compiler_wasm_e2e`（`< 10.00 MiB`）、`make lint_sexpr`、`make test_lint_sexpr`、`make test_r7rs_traceability`、`BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3` 不動点完全一致）および `#1278` 大型 TU RSS 予算が PASS すること

---

## 7. 検証結果サマリー (Verification Summary)

| 検証項目 / ゲート | 結果 | 備考・観測値 |
| :--- | :---: | :--- |
| `make verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` | **PASS** | 699 ファイル balanced、unit 27/27、202 `.sld` / 86 `.scm` |
| `BOOTSTRAP_JOBS=2 ./bootstrap.sh` | **PASS** | Stage 0a Self-SAST `0 violation(s)`、Stage 0b Proof Contracts、Stage 0c 49/49、14 モジュール + `proteus_kernel_stdlib` + ELF ビット完全一致 SHA-256 `dfa8efc06a8cfc3b8dc90e5d688205be36db58faca7b1cf724bbbdb62e8af1da` |
| `make sync_public_claims && python3 scripts/verify_public_claims.py --check` | **PASS** | `bin/proteus-boot` `12,408,728 B`, `fib_30=1.81 ms`, `loop_10m=0.31 ms`, `ELF=11,400 B` |
| `make test_ir_verify_fast` | **PASS (25/25)** | Scheme `off|fast|full`（`proteus`/`proteus-boot`/`proteus-cc`）、C99 `-O2` `off|fast|full`、`off` vs `fast` asm 0 diff、CWE-20 負例 `DRV-VERIFY-001` / `C99-DRV-002` |
| `PATH="$PATH_NO_GOSH" USE_GOSH=0 make test_self_dast_smoke` | **PASS (57/57)** | `gosh` を `PATH` から完全除外してネイティブ AOT 実行 |
| `make test_self_sast` / `self_sast` | **PASS (37/37, 0 violations)** | コンパイラ全体自己監査違反 0 |
| `make test_pass_vm_tv` / `test_peephole_exhaustive` / `proof_check` / `test_post_pass_checkers` | **PASS** | 12/12, 20/20, `PROOF_CONTRACTS_OK`（0-byte erasure）, 32/32 |
| Axiom 全 9 スイート | **PASS** | kernel 42/42, simulation 52/52, security_check 48/48, typed_lir 46/46, bv_solver 42/42, audit 29/29, equiv_of_meets 16/16, trace_refinement 33/33, superopt_pipeline 48/48 |
| `EMI_COUNT=4 NUM_CASES=4 EMI_CASES=2 make test_emi_csmith_diff` | **PASS** | 60/60 + 24/24 GCC `-O2` 一致、回帰 9、EMI twin 12、fault-injection 2/2 |
| `test_nanopass` / `test_lir_dialect_separation` / `test_pass_manager` / `test_polyglot_dispatch` / `test_143` / `test_aarch64_b3` | **PASS** | 48/48, ALL PASS, 197/197, 39/39, 49/49, 38/38（※ `test_140` の `inline_asm_fn` 1 件は本 Issue 変更外の既存失敗） |
| `verify_kernel_boundary` / `verify_compiler_kernel_boundary` / `verify_wasm_stubs_parity` / `check_scheme_no_diff` | **PASS** | `nm zero-embed: bin/proteus=0, bin/proteus-vm=0`, 21/30/3+11, `0 diff`（baseline `f0d37f7`） |
| `test_proteus_codegen_preview_wasm_e2e` | **PASS (7/7)** | `7,531,550 B`（`7.18 MiB < 7.50 MiB`）, `imports=4` |
| `test_proteus_compiler_wasm_e2e` | **PASS (12/12)** | `9,313,712 B`（`8.88 MiB < 10.00 MiB`）, `imports=4` |
| `test_c99_large_tu_budget` (#1278) | **PASS** | 10,322 行 TU: `-O` `rss=328MB`/`3522ms`, `-j4` `sum_rss=1315MB`, CWE-400 `324ms`/`158MB`, O(1) `string-length` `21ms` |
