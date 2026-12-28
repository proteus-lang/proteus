---
ID: 1311
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] PCO（%proof-seal / define-lir-contract）の自動発行↔消費 E2E パイプライン接続 (ID: 1311)

## 1. 概要 / Summary
[Issue #1296](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md) により [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) および [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm) 側の PCO 消費フックと `[proof-stats]` カウンタ（`pco-bce`/`pco-alias`/`pco-fuel`/`pco-meets`）が整備されたが、`make proof_check` の実測値はすべて `0` に留まっていた。

本 Issue では調査で特定した 5 つの断絶箇所をすべて解消し、Scheme（`define/total`・`vector-ref/checked` 等）および C99（`restrict`/`__restrict__` ポインタ引数・`--sanitize-bounds` 証明済みローカル配列）からの自動封印発行↔MIR/LIR 消費を E2E 接続した。

- **`make proof_check` 改善**:
  - 改善前: `[proof-stats] total-proved=5 theorem-proved=4 theorem-erased=4 scheme-bce=3 c99-bce=0 fuel-elided=0 pco-bce=0 pco-alias=0 pco-fuel=0 pco-meets=0`
  - 改善後: `[proof-stats] total-proved=6 theorem-proved=4 theorem-erased=4 scheme-bce=3 c99-bce=0 fuel-elided=6 pco-bce=3 pco-alias=0 pco-fuel=6 pco-meets=0`
- **`proteus-cc -O2 --proof-stats`（[test_c99_pco_e2e.sh](../../../../tests/c99/test_c99_pco_e2e.sh)）**:
  - `restrict`（`t1_restrict`）: **`pco-alias=1`**（`o2=61 o0=61 gcc=61`）
  - `__restrict__`（`t2_restrict_kw`）: **`pco-alias > 0`**（`o2=48 gcc=48`）
  - 非 `restrict`（`t3_aliased`）: **`pco-alias=0`**（`o2=27 gcc=27`）
  - `--sanitize-bounds`（`t4_bce`）: **`c99-bce=2 pco-bce=2`**（`-O2`/`-O0` ともに `sum=36`）
  - クロス TU `static` 分離（`t5`）: **`result=43`**

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR 直接ミューテーション DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)

---

## 3. 変更ファイル / Changed Files
- [src/axiom/proof_verifier.scm](../../../../src/axiom/proof_verifier.scm):
  - `proof-record-verified-fn!` で非マングル名＋マングル済み LIR ラベル（`(mangle-fn-label fn-name)`）の双方を登録
  - `*proof-seal-cap*` 認証付き BCE サイトトークン（`proof-mint-bce-site-token!` / `proof-valid-bce-site-token?`）と `proof-forged-declare-item?` / `proof-scan-for-forged-seal!` での `%pco-bce-site` 偽造拒否（`PROOF-CWE-807`）
  - `*proof-seal-cap*` 認証付き関数別非重複ベースペア台帳（`proof-reset-fn-disjoint-bases!` / `proof-record-fn-disjoint-bases!` / `proof-fn-has-disjoint-bases?`）とエントリプロローグ単一定義コピー閉包（`%pco-expand-prologue-disjoint-pairs`）
- Scheme BCE / Fuel PCO E2E:
  - [src/core/primitives.scm](../../../../src/core/primitives.scm): `%pco-bce-site` を `unary-prim?` へ追加（`pure-prim?` には含めない）
  - [src/frontends/scheme/090_rtyper.scm](../../../../src/frontends/scheme/090_rtyper.scm): 認証済み BCE サイトトークンを `(begin (%pco-bce-site tok) lowered)` として伝播
  - [src/lir/129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm): `%pco-bce-site` を検証して `(proof-make-seal '(:bounds-checked) '(%bounds-check %ret %tmp0 0))` を発行（不正トークンは `PROOF-CWE-807`）
  - [src/lir/130_lir.scm](../../../../src/lir/130_lir.scm): REPL-fast フォールバックでも封印済み `%bounds-check` を発行
  - [src/lir/132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm): `*pco-fuel-check-ops*` に `'%safepoint-poll` を追加、`%mir-ir-has-pco-hooks?` に `proof-fn-has-disjoint-bases?` 追加、`mir-pco-optimize` をフラット LIR 関数本体にも対応（PCO フック不在時は `O(1)` 短絡）
- C99 `restrict` / BCE / `--proof-stats` PCO E2E:
  - [src/frontends/c99/sema.scm](../../../../src/frontends/c99/sema.scm): 最上位ポインタ引数の `restrict`/`__restrict`/`__restrict__` を `*c99-sema-restrict-params*` に記録（`c99-sema-fn-restrict-params`、`%c99-sema-reset-attr-state!` でリセット）
  - [src/frontends/c99/c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm): 未変更・非エスケープ・非エイリアスコピーの `restrict` ポインタ引数ペアのみ `proof-record-fn-disjoint-bases!` へ登録（`%c99-restrict-param-unsafe?`）
  - [src/frontends/c99/c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm): `%c99-proof-can-elide-array-check?` 成功時に封印済み `:bounds-checked` `%bounds-check` を発行
  - [src/lir/133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm): `lir-ebb-heap-cse-body-for-fn` の `has-pco?` に `proof-fn-has-disjoint-bases?` 追加
  - [src/driver/c_driver.scm](../../../../src/driver/c_driver.scm): `--proof-stats` CLI 追加、TU ごとの `proof-reset-fn-disjoint-bases!` / `axiom-reset-lir-contracts!` 分離、`%c-drv-optimize-lir` 入口での `pco-form-has-any-marker?` → `lir-pco-optimize` 実行（`-O0`/`-O1`/`-O2` 全レベルで封印漏洩ゼロ）
- モジュールヘッダ・Wasm スタブ整合:
  - [src/core/module_header.scm](../../../../src/core/module_header.scm): 新規 5 `proof-*` ＋ `axiom-reset-lir-contracts!` をエクスポート（SSOT）
  - [src/core/c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm): `c99-sema-fn-restrict-params` をエクスポート（重複ゼロ）
  - [src/driver/wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm), [src/driver/wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm), [src/driver/wasm_cc_stubs.scm](../../../../src/driver/wasm_cc_stubs.scm): 引数数完全一致スタブ追加
- テスト・Makefile:
  - [tests/axiom/test_proof_compiler_contracts.scm](../../../../tests/axiom/test_proof_compiler_contracts.scm)（`spin-total` 追加）
  - [mk/test_compiler.mk](../../../../mk/test_compiler.mk)（`proof_check` で `pco-bce >= 1` / `pco-fuel >= 1` 回帰アサート）
  - [tests/axiom/test_axiom_typed_lir.scm](../../../../tests/axiom/test_axiom_typed_lir.scm)（Group 8 +12 件 → **`90/90`**）
  - [tests/c99/test_c99_pco_e2e.sh](../../../../tests/c99/test_c99_pco_e2e.sh)（新規 `test_c99_pco_e2e`、`9/9`）
  - [mk/test_c99.mk](../../../../mk/test_c99.mk), [Makefile](../../../../Makefile)
- ブートストラップ更新: `bin/proteus-boot`（`12,788,176 B`、SHA-256 `3210ca88dc82fde2ad321877ff4aeaa29721e84fe42bdc7f8e1bb62293a19d14`）および `make sync_public_claims` 同期ファイル

---

## 4. セキュリティ・脅威分析 / Security & Threat Analysis

| 脅威 / CWE | リスク内容 | 対策（実装済み） |
| :--- | :--- | :--- |
| **CWE-807 / CWE-345** | 偽造 `%proof-seal` / 生 `%pco-bce-site` / 手動属性 | `*proof-seal-cap*` 同一性（`eq?`）のみで受理、偽造は `PROOF-CWE-807` / `AXIOM-MEETS-003` で Fail-Closed 拒否 |
| **不正エイリアシング**（C99 §6.7.3.1） | 変更・エスケープ・コピーされる `restrict` ポインタや通常ポインタの誤最適化 | `%c99-restrict-param-unsafe?` 合格の `restrict` 引数ペアのみ登録、非 `restrict` は `pco-alias=0` を維持 |
| **GC セーフポイント健全性** | ループ内 `%safepoint-poll` の過剰除去 | `*pco-non-leaf-ops*` 非含有の `:terminating` リーフループ内のみ除去 |
| **クロス TU 契約リーク** | 複数 TU 間の同名 `static` 関数への誤適用 | `c_driver.scm` で TU ごとに `proof-reset-fn-disjoint-bases!` / `axiom-reset-lir-contracts!` を実行 |
| **Scheme 非干渉・Wasm 肥大** | 通常 Scheme 生成コード差分や Wasm 増加 | `O(1)` 短絡により `check_scheme_no_diff` **`0 diff`**、`verify_wasm_stubs_parity` PASS |

---

## 5. 完了条件・検証結果 / Success Criteria (DoD)
- [x] `make proof_check`: **PASS**（`PROOF_CONTRACTS_OK`、0 バイト定理消去、`pco-bce=3`、`pco-fuel=6`、`fuel-elided=6`、`scheme-bce=3`）
- [x] `make test_c99_pco_e2e`: **`9/9 PASS`**（`pco-alias=1` / `__restrict__` / 非 `restrict` `pco-alias=0` / `c99-bce=2 pco-bce=2` / `-O0` クリーン / クロス TU 分離）
- [x] `make test_axiom_typed_lir`: **`90/90 PASS`**（Group 7 Fail-Closed `PROOF-CWE-807`/`AXIOM-MEETS-003` ＋ Group 8 新規 12 件）
- [x] `make test_axiom_kernel`: **`42/42 PASS`** / `make test_self_sast self_sast`: **`169/169 PASS`**, **`0 violation(s)`**
- [x] `make test_c99_bounds_sanitizer test_c99_e2e test_c99_sema_sast_v3 test_c99_sast_pack`: 全 PASS（`65/65`, `68/68` ゼロ FP）
- [x] `make test_lua_e2e`: **ALL PASS**（`all.lua` 26 モジュール `0.450s` vs GCC `0.460s` = `0.98×`、`big.lua` `0.97×`）
- [x] `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **`stage2-modular == stage3-modular`** ビット完全一致不動点（SHA-256 `3210ca88dc82fde2ad321877ff4aeaa29721e84fe42bdc7f8e1bb62293a19d14`、`bin/proteus-boot` `12,788,176 B`）
- [x] `make verify_kernel_boundary`: **`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`**
- [x] `make check_scheme_no_diff`: **`0 diff lines across 2 Scheme suites (baseline=9e9b36e)`**
- [x] `make verify_wasm_stubs_parity`: PASS（`26` / `35` / `7` + `11`）
- [x] `make test_c99_large_tu_budget`: PASS（`rss=304MB < 512MB`, `time=3318ms < 15000ms`, `-j4 sum_rss=1219MB < 2560MB`, `CWE-400 327ms`, `string-length 20ms`）
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr verify_module_headers test_verify_module_headers`: 全 PASS（`710` files, `29/29`, `0 errors`, `17/17`）
