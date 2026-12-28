---
ID: 1294
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] IR 検証 Phase V2: MIR/LIR 最適化パス O(V+E) 事後チェッカー（SSA・mem2reg・Regalloc・Stackmap）および実パス→Axiom 自動検証ブリッジ (ID: 1294)

## 1. 概要 / Summary
直近の `#1259`・`#1279`・`#1280`・`#1282` でも実バグ密度が最も高かった **MIR / LIR 最適化・Peephole・レジスタ割付層** に対し、[DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§4・§5・§7）の O(V+E) 事後チェッカーと実パス→Axiom 自動検証ブリッジを接続した（IR 検証 **Phase V2**）。

コードベース実態調査で確認された既存資産とギャップを以下のとおり解消した。
- **ギャップ 1（未接続）**: [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm) の `--verify-ir=fast|full` 解析時に `register-post-pass-checkers-hook!` で `verify-post-pass-invariants` を明示登録し、`-O1` 経路にも `post-pass-checkers-verify-step!` を接続した（[module_header.scm](../../../../src/core/module_header.scm)・[c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) に必要エクスポートを追加）。`--verify-ir=off` 時はゼロオーバーヘッド不変。
- **ギャップ 2（不変条件漏れ）**: [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) に `verify-mem2reg-no-escaped-promotion` を追加して `pass-132-c99-mem2reg` / `pass-132-braun-ssa` へ接続し、`verify-ssa-dominance-and-phis` に `%jump` 引数と `%block` 仮引数のビット幅／型クラス整合検証（`ssa-phi-width-mismatch`）を追加した。
- **ギャップ 3（WB・`abi_info`・`cb-sync` 未検証）**: `verify-regalloc-equivalence` に `%store` GC ライトバリア破壊契約（`#989`：`regalloc-wb-clobber`）と C99 呼出 `abi_info` 生存引数レジスタ非干渉（`regalloc-abi-arg-clobber`、GPR/XMM 双方）を追加し、`verify-safepoint-stackmaps` に `%c-call` / `%call-foreign` の `(cb-sync . sp-lbl)`（`#1306`）スタックマップ存在・生存管理ルート包含検証（不正ラベルは Fail-Closed）を追加した。
- **ギャップ 4（実パス未接続）**: [pass_manager.scm](../../../../src/core/pass_manager.scm) に既定 `#f`・CWE-400 上限キャップ付き（既定 256、上限 2048）の `*peephole-trace-bridge*` 収集 API を追加し、[133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm)・[133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm)・[133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm)・[143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm)・[143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) の実書換え断片を [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm) の 3 段 Axiom ブリッジ（`verify-peephole-rule-w`・`axiom-security-check`・`axiom-equiv-verify`＋`bv_solver.scm`）へ接続した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§4, §5, §7）
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1293 (Phase V1: 既存 SAST/DAST/Axiom の CI 統合・ゼロ Gauche 化・--verify-ir CLI)](./1293-ir-verify-v1-ci-integration-zero-gauche-dast-and-verify-ir-cli.md)
- 後続 Issue:
  - [Issue #1295 (Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](../../1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1296 (Phase V4: Axiom Proof-Carrying 最適化＆IR 直接ミューテーション DAST)](../../1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)

---

## 3. セキュリティ・脅威モデル・制約 / Security, Threat Model & Constraints

| 脅威ベクトル / CWE | 対象 | 必須防御策 / Fail-Closed 規約 |
| :--- | :--- | :--- |
| **CWE-416 / CWE-843**（GC ルート漏れ・型混同） | `verify-safepoint-stackmaps`・`cb-sync`・`%store` WB | Moving GC サバイバルポイント（`%direct-call`・`%call-closure`・`%c-call` の `(cb-sync . sp-lbl)`）で全生存管理ポインタがビットマップに含まれること、および `%store` ライトバリア破壊レジスタが生存値と干渉しないことを Fail-Closed 検証。 |
| **CWE-758**（不健全な最適化変換） | 実パス→Axiom 検証ブリッジ | 4/8-bit 全数検証（`verify-peephole-rule-w`）・`axiom-security-check`（`AXIOM-SEC-001..003`）・64-bit 有界等価性（`axiom-equiv-verify` / `bv_solver.scm`）で反例（`%poison`/`%ub` 新規導入・フラグ乖離・値乖離）が出た場合、違反パス ID・書換え前後断片・反例入力を報告して即停止（`AXIOM-BRIDGE-001`）。 |
| **CWE-400**（リソース消費・通常ビルド劣化） | `*peephole-trace-bridge*`・事後チェッカー | 書換え捕捉ブリッジ `*peephole-trace-bridge*` は既定 `#f`（ゼロオーバーヘッド、上限件数キャップ既定 256 / 最大 2048）。事後チェッカーは O(V+E) 計算量を維持し、大型 TU（`#1278`）の RSS/時間予算内に収まることを確認。 |
| **カーネル境界・Wasm・自己ホスティング制約** | 全変更ファイル | `nm zero-embed: 0`、`proteus-codegen-preview.wasm < 7.50 MiB`、`proteus-compiler.wasm < 10.00 MiB`、`verify_wasm_stubs_parity`、`check_scheme_no_diff`（`0 diff`）、`lint_sexpr`、`verify_zero_gauche`、`BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3`）をすべて達成。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [pass_manager.scm](../../../../src/core/pass_manager.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)
- [x] [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm)
- [x] [133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm)
- [x] [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm)
- [x] [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm)
- [x] [143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)
- [x] [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [Makefile](../../../../Makefile)
- [x] [test_ir_verify_v2_bridge.scm](../../../../tests/lir/test_ir_verify_v2_bridge.scm)（新規：実パス→Axiom ブリッジ＆故障注入テスト）

---

## 5. 詳細実装内容 / Implementation Summary
### Step 5.1: `verify-post-pass-invariants` のデフォルト自動配線
- [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm) の `--verify-ir` / `--verify-ir=` 解析時に `mode` が `fast|full` の場合、`(register-post-pass-checkers-hook! verify-post-pass-invariants)` を自動実行。
- [c_driver.scm](../../../../src/driver/c_driver.scm) `%c-drv-optimize-lir` の `-O1` 分岐で `(post-pass-checkers-enabled?)` 時に `(post-pass-checkers-verify-step! 'pass-133-lir-peephole lir out)` を呼び出し。
- [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) に事後チェッカーおよびトレースブリッジの公開シンボルを追加。

### Step 5.2: MIR/LIR O(V+E) 事後チェッカーの堅牢化
- [lir_verifier.scm](../../../../src/lir/lir_verifier.scm):
  - `verify-mem2reg-no-escaped-promotion` を追加し、`%lea`・`(%mov r %sp; %sub/%add r imm)`・`(%stack/%disp/%mem)` 経由でエスケープした負の `%sp` スロットが `pass-132-c99-mem2reg` / `pass-132-braun-ssa` 後に昇格消失していないことを検査（`mem2reg-escaped-slot-promoted`）。
  - `verify-ssa-dominance-and-phis` に型追跡ハッシュテーブル（`type-tbl`）と `ppc-ssa-types-compatible?` を追加し、`%jump`/`%jump-if-false`/`%jump-if`/`%br`/`%switch` 引数と `%block` 仮引数のビット幅／型クラス不一致を検出（`ssa-phi-width-mismatch`）。
  - `verify-regalloc-equivalence` に管理モード `%store` ライトバリア破壊レジスタ（`#989`: `-1`/`7` → `%arg2`、`%arg3`/`(%sib ...)` → `%arg2 %ret` → `regalloc-wb-clobber`）および C99 呼出 `abi_info` ビットマスクの生存引数レジスタ非干渉（GPR/XMM → `regalloc-abi-arg-clobber`）を追加し、`%f0..%f15` を caller-saved として追跡。
  - `verify-safepoint-stackmaps` に `%c-call` / `%call-foreign` の `(cb-sync . sp-lbl)`（`#1306`）抽出（シンボル・文字列ラベル対応、空／不正ラベルは `__invalid_cb_sync_label__` として Fail-Closed）を追加。

### Step 5.3: 実最適化パス → Axiom 自動検証ブリッジ（opt-in）
- [pass_manager.scm](../../../../src/core/pass_manager.scm)（スリム Wasm 3 ビルド対象外、Wasm 増分 0 B）に `*peephole-trace-bridge*`・`*peephole-trace-cap*`（既定 256 / 最大 2048）・`peephole-trace-{enable!,disable!,reset!,set-cap!,entries,count,record!,record-meta!,diff-insts!,diff-lir-ir!,diff-x86-prog!}` を実装。`%peep-trace-extract-fn-bodies` は正規形 `(%lir-functions ...)` / `(%lir-main ...)` を走査。
- [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm)・[133b_lir_liveness_forward.scm](../../../../src/lir/133b_lir_liveness_forward.scm)・[133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm)・[143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm)・[143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) に `(if (car *peephole-trace-bridge*) ...)` ガード付きフックを追加（既定 `#f` でゼロオーバーヘッド）。
- [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm) に `peephole-bridge-normalize-window`・`peephole-bridge-bv-check`・`verify-peephole-trace-entry`・`verify-peephole-trace-bridge!`・`verify-peephole-trace-bridge-strict!` を追加し、3 段（`verify-peephole-rule-w`・`axiom-security-check`［生 LIR の `AXIOM-SEC-001/002` フォールバック付き］・`axiom-equiv-verify`＋`axiom-bv-check-formula` 64-bit LRAT 検証）で Fail-Closed 検証。

### Step 5.4: 回帰テスト・故障注入・`--verify-each-pass-vm=8` コーパス
- 新規 [test_ir_verify_v2_bridge.scm](../../../../tests/lir/test_ir_verify_v2_bridge.scm) と [test_compiler.mk](../../../../mk/test_compiler.mk) の `make test_ir_verify_v2_bridge`（および [Makefile](../../../../Makefile) `.PHONY`）を追加し、全 6 スイート **38/38 PASS** を確認。
- 付随観測メモ（別件・本 Issue スコープ外）: `src/axiom/equiv/security_check.scm` の `%sec-stack-reg-sym?` は `stack-reg` が `'%rsp` のとき `'%sp` を同一視していないため、別 Issue でのフォローアップ候補。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `--verify-ir=fast|full` 時に `verify-post-pass-invariants-impl` が `driver.scm` / `c_driver.scm` 双方で自動有効化されること
- [x] `mem2reg` 非エスケープ・ブロック引数幅・`%store` WB clobber・C99 `abi_info`・`cb-sync` stackmap の正常系および各故障注入負例テストが PASS すること
- [x] `*peephole-trace-bridge*` 経由で `133*` / `133d` / `143*` 実書換え断片を `verify-peephole-rule-w`・`axiom-security-check`・`axiom-equiv-verify`/`bv_solver.scm` へ流し、不健全反例 `0` 件であること
- [x] `make test_ir_verify_v2_bridge` および代表コーパスでの `--verify-each-pass-vm=8` が PASS すること
- [x] 必須品質ゲート一式がすべて PASS すること

---

## 7. 検証結果サマリー (Verification Summary)

| 検証ゲート / コマンド | 結果 | 観測メトリクス |
| :--- | :---: | :--- |
| `make test_ir_verify_v2_bridge` | PASS | **38 passed, 0 failed**（Suite 1〜6、実 C99 -O2＋全 3 段故障注入＋`pass-vm-tv=8` パス ID 特定） |
| `make test_post_pass_checkers` | PASS | **32 passed, 0 failed** |
| `make test_peephole_exhaustive` | PASS | **20 passed, 0 failed** |
| `make test_pass_vm_tv` | PASS | **12 passed, 0 failed** |
| `make test_ir_verify_fast` | PASS | **PASS=25, FAIL=0**（Scheme / C99 -O2 `off\|fast\|full` 一致、asm 完全一致） |
| `make test_self_sast` / `make self_sast` | PASS | **37/37** / **0 violation(s)** |
| `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` | PASS | **700 file(s)** balanced / **27** lint tests / **202 `.sld`**, **86 `.scm`** |
| `BOOTSTRAP_JOBS=2 ./bootstrap.sh` | PASS | Stage 0a `0 violation(s)`, Stage 0b `total-proved=5`, Stage 0c `49/49`, 全 14 モジュール＆`stage2-modular == stage3-modular` **bit-exact** (`SHA-256: f26912b503835f5ceb82d37d82087328140c387c4b0af5b4fb3077566f40a67a`, `12,455,736 B`) |
| `make sync_public_claims && python3 scripts/verify_public_claims.py --check` | PASS | `fib_30=1.81 ms`, `loop_10m=0.31 ms`, `ELF=11,400 B` |
| `make verify_kernel_boundary verify_compiler_kernel_boundary` | PASS | `nm zero-embed: bin/proteus=0, bin/proteus-vm=0` |
| `make verify_wasm_stubs_parity` | PASS | `21 / 30 / 3` stubs, `11` slim passes |
| `make check_scheme_no_diff` | PASS | **0 diff lines** across 2 Scheme suites |
| `make test_proteus_codegen_preview_wasm_e2e` | PASS | **7,531,550 B (7.18 MiB < 7.50 MiB)**, `imports=4`, 全 7 グループ PASS |
| `make test_proteus_compiler_wasm_e2e` | PASS | **9,313,712 B (8.88 MiB < 10.00 MiB)**, `imports=4`, 全 12 グループ PASS |
| `make test_c99_large_tu_budget` | PASS | `rss=328MB (cap 512MB)`, `time=3776ms (cap 15000ms)`, 4-way `sum_rss=1315MB`, `C99-PARSE-001 357ms`, `O(1) string-length 24ms` |
| `bash .githooks/pre-commit` | PASS | Static/lint/traceability/public-claims/pages/residual checks PASS |
