---
ID: 1217
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-24
---

# [FEAT/ENH] 新規実装 21 SRFI の cond-expand および (features) フィーチャ識別子登録 (ID: 1217)

## 1. 概要 / Summary

`src/core/helpers.scm` と `lib/core/posix.scm` のフィーチャ一覧が `srfi-194` / `srfi-252` 止まりであり、既に実装・ゲート編入済みの 21 本の SRFI のフィーチャ識別子が未登録となっている。

### 事前調査で確認済みのフィーチャ判定アーキテクチャ（現 HEAD）

1. **`src/core/helpers.scm:2488-2501`（`proteus-supported-feature?`、2499 行目）**
   - `*helpers-feature-hook*` が `#f` のときに使用される AOT コンパイラのフォールバック一覧（`bin/proteus-boot`・`build/proteus-modular`・`proteus-compiler.wasm`）。
2. **`lib/core/posix.scm:700-707`（`*proteus-features-box*`）**
   - 実行時 `(features)` の SSOT。`aarch64`/`arm64` 分岐（703 行目）と `else`/`x86-64` 分岐（706 行目）の **2 箇所** に一覧が保持される。
   - 参照元: `lib/core/eval.scm`（`%eval-cond-expand-req?`）、`src/vm/bytecode_compiler.scm`、`src/driver/ucng_cache.scm`、`src/driver/jit.scm`（`set-helpers-feature-hook!`）、`proteus-vm.wasm`。

### 追加対象の 21 SRFI フィーチャ識別子（数値順）
`srfi-35`, `srfi-88`, `srfi-89`, `srfi-139`, `srfi-166`, `srfi-178`, `srfi-179`, `srfi-188`, `srfi-190`, `srfi-196`, `srfi-209`, `srfi-210`, `srfi-212`, `srfi-213`, `srfi-216`, `srfi-217`, `srfi-222`, `srfi-223`, `srfi-224`, `srfi-225`, `srfi-228`

既存の `srfi-14 srfi-64 srfi-78 srfi-116 srfi-117 srfi-127 srfi-134 srfi-146 srfi-193 srfi-194 srfi-252` と統合した数値昇順リスト（全 32 SRFI 識別子）を上記 3 箇所すべてに同一順序で反映する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)
  - [658-expand-r7rs-cond-expand-feature-identifiers.md](../0500-0999/658-expand-r7rs-cond-expand-feature-identifiers.md)
  - [705-implement-r7rs-base-remaining-procedures-and-features.md](../0500-0999/705-implement-r7rs-base-remaining-procedures-and-features.md)
  - [1065-implement-r7rs-cond-expand-in-proteus-vm.md](1065-implement-r7rs-cond-expand-in-proteus-vm.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [helpers.scm](../../../../src/core/helpers.scm)
- [x] [posix.scm](../../../../lib/core/posix.scm)
- [x] [test_r7rs_cond_expand.scm](../../../../tests/r7rs/test_r7rs_cond_expand.scm)
- [x] [test_r7rs_features_srfi.scm](../../../../tests/r7rs/test_r7rs_features_srfi.scm)（新規作成: R7RS `(import ...)` 形式による 6 インタプリタ経路 + AOT ELF 検証）
- [x] [test_runtime.mk](../../../../mk/test_runtime.mk)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`lint_sexpr` 登録）
- [x] [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)
- [x] `bin/proteus-boot` / `benchmarks/VERIFIED_MANIFEST.md` / `README.md` / `SECURITY.md` / `site/index.html`（`./bootstrap.sh` ＆ `make sync_public_claims` 同期）

---

## 4. セキュリティ・リスク分析 / Security & Risk Analysis

1. **CLI 動的フィーチャ操作の境界保護**
   - `-F <feat>` / `-F -<feat>` による動的変更は引き続き `lib/core/posix.scm` の `*proteus-max-feature-ops* = 64`（CWE-400）および `proteus-add-feature!` / `proteus-remove-feature!` のシンボル型チェック（CWE-20）で保護される。
2. **3 箇所リスト間のドリフト防止**
   - `helpers.scm:2499`、`posix.scm:703`、`posix.scm:706` の 3 箇所が同じ数値昇順リストを持つことをテスト（AOT `cond-expand` + 6 インタプリタ経路 `(features)` + 負例 `srfi-9999`）で継続的に保証する。
3. **コンパイラ / カーネル標準ライブラリ変更に伴う不動点・公開指標整合**
   - `src/core/helpers.scm` および `lib/core/posix.scm` はブートストラップ対象かつ `PROTEUS_KERNEL_LIBS` に含まれるため、`./bootstrap.sh` による 3 段階不動点検証（`stage2 == stage3`）、`make -j4 jit cng vm` 再ビルド、`make check_scheme_no_diff`（0 差分）を実施済み。
   - `bin/proteus-boot` の SHA-256・サイズが変化したため `make sync_public_claims` で公開ハッシュを同期済み。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1217-register-new-srfis-in-cond-expand-features`

1. **`src/core/helpers.scm`（2499 行目）**: `proteus-supported-feature?` へ 21 SRFI シンボルを追加（全 32 SRFI 数値昇順）。
2. **`lib/core/posix.scm`（703 行目・706 行目）**: `*proteus-features-box*` の両分岐（`aarch64`/`arm64`, `else`/`x86-64`）へ同一 32 SRFI リストを反映。
3. **`tests/r7rs/test_r7rs_cond_expand.scm`**: Test 8（21 識別子 `(features)` / `cond-expand`・複合 `(and ...)`・負例 `srfi-9999`）を追加。
4. **`tests/r7rs/test_r7rs_features_srfi.scm`（新規）・`mk/test_runtime.mk`・`mk/test_compiler.mk`**: R7RS ポータブルテストを 6 インタプリタ経路 + AOT ELF + `-F -srfi-88` 動的否定で `test_r7rs_cond_expand` に編入し、`lint_sexpr` へ登録。
5. **`docs/ref_r7rs_compliance.md`**: §4.2.1（`cond-expand`）および §6.14（`features`）へ Issue #1217 を追記。
6. **再ビルド & 検証**: `./bootstrap.sh`・`make -j4 jit cng vm`・`make sync_public_claims`・全回帰/静的ゲートを実行。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `src/core/helpers.scm:2499` および `lib/core/posix.scm:703,706` の 3 箇所すべてに新規 21 SRFI 識別子（全 32 SRFI 識別子）が同一数値昇順で登録されていること
- [x] `tests/r7rs/test_r7rs_cond_expand.scm`（AOT stdlib 結合）および新規 `tests/r7rs/test_r7rs_features_srfi.scm`（6 インタプリタ経路 + AOT ELF）が全 21 識別子と負例 `srfi-9999` を検証し PASS すること
- [x] `./bin/proteus -F -srfi-88` による動的否定が正しく動作すること
- [x] `./bootstrap.sh`（`stage2 == stage3` ビット完全一致）および `make -j4 jit cng vm` 再ビルドが PASS すること
- [x] `docs/ref_r7rs_compliance.md` の §4.2.1 / §6.14 が更新され、相対リンクのみで構成されていること
- [x] `make test_r7rs_aot`・`make -j4 test_srfi_extended`・`make check_scheme_no_diff`（0 差分）・`make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity`・`verify_public_claims`・`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results
- `./bootstrap.sh`: **3 段階ビット完全一致不動点 PASS**（14 モジュール + `proteus_kernel_stdlib.{s,o}` + 最終 ELF `stage2-modular == stage3-modular`、SHA-256: `54a2f8e678f279af79da8a8c543ba667983bfa361cfdbc3435b4f2ee865e38cd`、`10,802,520 B`）
- `make -j4 jit cng vm`: **PASS**（`bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm` 再ビルド完了）
- `make sync_public_claims` & `python3 scripts/verify_public_claims.py --check`: **PASS**
- `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML / 4 JS / 10 required assets）
- `make test_r7rs_cond_expand`: **PASS**
  - `tests/r7rs/test_r7rs_cond_expand.scm`（AOT stdlib、Test 1–8 全件 PASS）
  - `tests/r7rs/test_r7rs_features_srfi.scm`: 6 インタプリタ経路 + AOT ELF 全 **45/45 PASS**
  - CLI 動的否定 `-F -srfi-88`: **PASS**
- `make test_r7rs_aot`: **923/923 PASS**（0 fail / 0 error / 0 timeout、14.12 s）
- `make -j4 test_srfi_extended`: **21/21 PASS**（6 インタプリタ経路 + AOT ELF）
- `make check_scheme_no_diff`: **0 diff lines**（baseline=`6af1180`）
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity` & `bash .githooks/pre-commit`: **PASS**（`lint_sexpr` **614 ファイル** [`613→614`]、`test_lint_sexpr` 27/27、R7RS Traceability 100%、17 stubs + 10 slim passes）
