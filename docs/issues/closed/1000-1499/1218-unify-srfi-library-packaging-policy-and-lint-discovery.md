---
ID: 1218
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-24
---

# [FEAT/ENH] SRFI 実装配置ポリシー（外部 .sld 方式 vs PROTEUS_LARGE_LIBS 常駐）の統一と lint_sexpr 対象の自動収集化 (ID: 1218)

## 1. 概要 / Summary

新規追加 SRFI 群のモジュール配置と `lint_sexpr` 監視リストを棚卸しした結果、以下の乖離・重複が残っている。

### 事前調査で確認済みの現状（現 HEAD）

1. **5 つの SRFI コアモジュールの不要な二重常駐**
   - 対象: `lib/core/show_srfi166.scm`（`(srfi 166 base)`）、`lib/core/array.scm`（`(srfi 179)`）、`lib/core/mv_srfi210.scm`（`(srfi 210)`）、`lib/core/id_props.scm`（`(srfi 213)`）、`lib/core/bitvector.scm`（`(srfi 178)`）。
   - 全 5 本の `.sld` は既に `(include "../core/...")` / `(include "../../core/show_srfi166.scm")` を保持済み（`lib/srfi/179.sld` は #1211 で修正済み）。
   - 上記 5 本はいずれも `src/driver/interpreter_large_libs.scm` および `aot-stdlib-baked-library-name?`（`src/frontends/scheme/010_library.scm`）に未登録であり、他の `src/` / `lib/` / `tests/` からも直接参照されていない。
   - それにもかかわらず `mk/sources.mk` の `PROTEUS_LARGE_LIBS`（21 行目）および `INTERP_LARGE_LIBS`（38 行目）に残留しており、`build/interp_large_gc.o`・`bin/proteus`・`bin/proteus-vm`・`build/meta/interp_large_env.sbi` の不要な肥大化と `(import ...)` 時の二重取込を起こしている。
2. **`mk/test_compiler.mk` の `lint_sexpr` 手動列挙**
   - `lib/core/*.scm`・`lib/srfi/**/*.sld`・`lib/scheme/**/*.sld`・`tests/srfi/*.scm` を個別ファイル名で手書き列挙しているため、重複や新規追加時の監視漏れが繰り返し発生している。
   - 実測ワイルドカード対象数（**計 312 ファイル**、全件 `./build/lint_sexpr` rc=0 検証済み）:
     - `lib/core/*.scm`: 84 ファイル
     - `lib/srfi/*.sld`: 72 ファイル
     - `lib/srfi/*.scm`: 1 ファイル（`lib/srfi/133.scm`）
     - `lib/srfi/*/*.sld`: 25 ファイル
     - `lib/scheme/*.sld`: 45 ファイル
     - `lib/scheme/*/*.sld`: 18 ファイル
     - `tests/srfi/*.scm`: 67 ファイル

### 今後の統一配置ポリシー（Pure External `.sld` Policy）
- 任意・新規 SRFI ライブラリは `lib/srfi/*.sld`（または `lib/srfi/*/*.sld`）から `(include ...)` で `lib/core/*.scm` を取り込む**純外部 `.sld` 方式**を標準とする（実行系では `.ubc` / `.ucng` キャッシュ、AOT ではオンデマンド展開）。
- `PROTEUS_LARGE_LIBS` / `INTERP_LARGE_LIBS` への常駐は `src/driver/interpreter_large_libs.scm` で明示登録される基盤ライブラリのみとし、リーダー・構文レベルで必要な組込み（例: SRFI 88/89）のみ `PROTEUS_KERNEL_LIBS` に配置する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [1211-fix-srfi-179-library-import-and-cng-aot-segfault.md](1211-fix-srfi-179-library-import-and-cng-aot-segfault.md)
  - [1216-wire-new-srfi-tests-wasm-e2e-and-parity-checks-into-ci-and-gates.md](1216-wire-new-srfi-tests-wasm-e2e-and-parity-checks-into-ci-and-gates.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [sources.mk](../../../../mk/sources.mk)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [base.sld](../../../../lib/srfi/166/base.sld)（読取・動作検証のみ、既に `(include ...)` 済み）
- [x] [178.sld](../../../../lib/srfi/178.sld)（読取・動作検証のみ、既に `(include ...)` 済み）
- [x] [179.sld](../../../../lib/srfi/179.sld)（読取・動作検証のみ、既に `(include ...)` 済み）
- [x] [210.sld](../../../../lib/srfi/210.sld)（読取・動作検証のみ、既に `(include ...)` 済み）
- [x] [213.sld](../../../../lib/srfi/213.sld)（読取・動作検証のみ、既に `(include ...)` 済み）

---

## 4. セキュリティ・リスク分析 / Security & Risk Analysis

1. **`$(wildcard ...)` スコープの安全性**
   - 自動収集対象をリポジトリ相対の静的ディレクトリ（`lib/core/*.scm`, `lib/srfi/*.sld`, `lib/srfi/*.scm`, `lib/srfi/*/*.sld`, `lib/scheme/*.sld`, `lib/scheme/*/*.sld`, `tests/srfi/*.scm`）のみに限定し、`build/` や `/tmp` を走査しない。
   - `$(sort ...)` で重複除去・決定論的ソートを行い、ビルド環境依存の順序揺らぎを排除する。
2. **暗黙トップレベル束縛漏れのリスク**
   - 5 ファイルを `INTERP_LARGE_LIBS` / `PROTEUS_LARGE_LIBS` から除外後、`build/meta/interp_large_env.sbi`・`build/interp_large_gc.o`・`bin/proteus`・`bin/proteus-vm` をクリーン再ビルドし、`test_srfi_extended`（21 本 × 6 インタプリタ経路 + AOT ELF）・`test_srfi_159`・`test_library_search_path`・`test_fast` 全 PASS で依存漏れゼロを確認済み。
3. **カーネル / ブートストラップへの非影響**
   - 5 ファイルはいずれも `PROTEUS_KERNEL_LIBS` 外であるため、`bin/proteus-boot` および `check_scheme_no_diff` への影響なし（0 diff lines）。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `refactor/1218-unify-srfi-packaging-policy-and-lint-discovery`

1. **`mk/sources.mk`**: `PROTEUS_LARGE_LIBS` および `INTERP_LARGE_LIBS` の双方から `show_srfi166.scm`, `array.scm`, `mv_srfi210.scm`, `id_props.scm`, `bitvector.scm` を削除。
2. **`mk/test_compiler.mk`**: `LINT_SEXPR_AUTO_LIBS`（7 ディレクトリ glob + `$(sort ...)`）を定義し、個別列挙 182 件を削除、`lint_sexpr` 全体を `$(sort ... $(LINT_SEXPR_AUTO_LIBS))` で重複除去・決定論化。
3. **クリーン再ビルド & サイズ差分計測**: `build/meta/interp_large_env.sbi`・`build/interp_large_gc.o`・`bin/proteus`・`bin/proteus-vm` をクリーン再生成し実測削減量を記録。
4. **検証ゲート実行**: 全 SRFI・ライブラリ検索・静的・回帰・`pre-commit` ゲートを実行。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `lib/core/show_srfi166.scm`・`lib/core/array.scm`・`lib/core/mv_srfi210.scm`・`lib/core/id_props.scm`・`lib/core/bitvector.scm` の 5 ファイルが `mk/sources.mk` の `PROTEUS_LARGE_LIBS` および `INTERP_LARGE_LIBS` から完全に除去されていること
- [x] `build/interp_large_gc.o` / `bin/proteus-vm` が上記 5 ファイル無しでクリーン再ビルドされ、サイズ削減が記録されていること
- [x] `mk/test_compiler.mk` の `lint_sexpr` 対象が `LINT_SEXPR_AUTO_LIBS`（`$(sort $(wildcard ...))`）により `lib/core/*.scm` / `lib/srfi/*.sld` / `lib/srfi/*.scm` / `lib/srfi/*/*.sld` / `lib/scheme/*.sld` / `lib/scheme/*/*.sld` / `tests/srfi/*.scm` の全ファイルを漏れ・重複なく自動収集していること
- [x] `make -j4 test_srfi_extended`・`make test_srfi_159`・`make test_library_search_path`・`make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity`・`make check_scheme_no_diff`・`make test_fast`・`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results
- **クリーン再ビルド後のサイズ削減**（5 モジュール除外後）:
  - `build/interp_large_gc.o`: `10,444,432 B` → `9,001,744 B`（**-1,442,688 B / -13.8%**）
  - `bin/proteus-vm`: `10,145,688 B` → `9,338,072 B`（**-807,616 B / -8.0%**）
  - `bin/proteus`: `24,819,952 B` → `24,011,624 B`（**-808,328 B / -3.3%**）
- **`LINT_SEXPR_AUTO_LIBS` 自動収集検証**:
  - 個別列挙 **182** 件削除、重複 **0** 件、リグレッション **0** 件、glob 漏れ **0** 件
  - 監視対象: `614` → **658** ファイル（新たに **+70** ファイル [`lib/core/stdlib_macros.scm`, `lib/scheme/` 28 `.sld`, `lib/srfi/` 23 `.sld`, `tests/srfi/` 18 `.scm`] を自動捕捉、既存重複 26 件解消）
- **テスト・品質ゲート**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity`: **PASS**（658 files, 27/27 unit tests, R7RS Traceability 100%, 17 stubs + 10 slim passes）
  - `make -j4 test_srfi_extended`: **21/21 PASS**（SRFI 166/178/179/210/213 含む × 6 インタプリタ経路 + AOT ELF）
  - `make test_srfi_159`: **PASS**（77/77 + 5 interpreter modes + AOT ELF）
  - `make test_library_search_path`: **PASS**（all 6 sections）
  - `make check_scheme_no_diff`: **0 diff lines**（`baseline=bc5e380`）
  - `make test_fast`: **PASS**（C99 PCH 18/18, runtime 27/27, in-memory 6/6）
  - `python3 scripts/verify_public_claims.py --check` / `python3 scripts/verify_pages_site.py` / `bash .githooks/pre-commit`: **PASS**
