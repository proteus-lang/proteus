---
ID: 1212
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-23
---

# [BUG/SEC] SRFI 139 構文パラメータ（define-syntax-parameter / syntax-parameterize）の AOT コンパイラ対応および全実行系フォールバック登録 (ID: 1212)

## 1. 概要 / Summary
SRFI 139（`define-syntax-parameter` / `syntax-parameterize`）が `lib/core/eval.scm` にのみ実装されており、AOT マクロ展開器（`src/frontends/scheme/020_macro_expander.scm`）およびライブラリ展開器（`src/frontends/scheme/010_library.scm`）に未実装だった不具合、および全 4 実行系フォールバック判定・`eval.scm` 衛生/内部定義テーブル/外側マクロ捕捉の欠落を解消した。

### 再現手順 / Steps to Reproduce
1. `(import (scheme base) (scheme write) (srfi 139))` を含み `define-syntax-parameter` と `syntax-parameterize` を使用する `.scm` ファイルを作成する。
2. `./bin/proteus build -o /tmp/t139 /tmp/t139.scm` を実行する。
3. 修正前は `proteus --ld: error [C99-LNK-001]: undefined reference to 'proteus_fn__'` でリンク失敗していたが、修正後は全 4 実行系で正常動作する。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `fix/1211-fix-srfi-179-library-import-and-segfault` (`3b95568`) / `develop` (`b49a8ff`)
- File: `src/frontends/scheme/020_macro_expander.scm`, `src/frontends/scheme/010_library.scm`, `src/driver/jit.scm`, `src/vm/bytecode_compiler.scm`, `src/driver/compile_and_go.scm`, `src/core/eval_in_language.scm`, `lib/core/eval.scm`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files

### 変更対象（コンパイラ・フロントエンド・ランタイム・テスト）
- [x] [020_macro_expander.scm](../../../../src/frontends/scheme/020_macro_expander.scm)（`core-form-or-primitive?`, `macro-def?`, `parse-syntax-rules-def`, `%mac-hygiene-sensitive-sym?`, `%mac-alpha-rename`, `%mac-contains-define-syntax?`, `safe-macro-expand-body`, `macro-expand-all-lex`）
- [x] [010_library.scm](../../../../src/frontends/scheme/010_library.scm)（`define-library` での `define-syntax-parameter` 認識・リネーム・エクスポート: L620, L684, L710, L991, L1186, L1246, L1266）
- [x] [jit.scm](../../../../src/driver/jit.scm)（L1152 `%ssot-uses-dynamic-macro-or-record?`, L1707 `%tiered-uses-dynamic-macro?`）
- [x] [bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)（L2205 `%vm-uses-dynamic-macro?`）
- [x] [compile_and_go.scm](../../../../src/driver/compile_and_go.scm)（L89 `*cng-ssot-fallback-syms*`）
- [x] [eval_in_language.scm](../../../../src/core/eval_in_language.scm)（L4758 `%case-a-expr-has-dynamic-macro?`, L4781 トップレベル判定）
- [x] [eval.scm](../../../../lib/core/eval.scm)（衛生テーブル `%hyg-define-syntax-parameter` / `%hyg-syntax-parameterize`、`%eval-body` 内部定義判定、および `%eval-syntax-param-outer-env` による外側マクロ捕捉）
- [x] [test_srfi_139.scm](../../../../tests/srfi/test_srfi_139.scm)（`(import (scheme base) (scheme write) (scheme process-context) (srfi 139))` 追加＆6 → 13 チェックへ拡充）

### 同期対象（コンパイラパス変更に伴うセルフホスト再ビルド成果物）
- [x] [proteus-boot](../../../../bin/proteus-boot)（`10,793,480 B`, SHA-256 `644404a8e53f0904363458acc8c363612e7a54b3ea36eb17bb8efef0d459fb05`）
- [x] [README.md](../../../../README.md)
- [x] [SECURITY.md](../../../../SECURITY.md)
- [x] [index.html](../../../../site/index.html)
- [x] [VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md)

### 参照のみ（変更不要）
- [139.sld](../../../../lib/srfi/139.sld)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

1. **AOT マクロ展開器（`020_macro_expander.scm`）未実装**:
   Issue #1156 は `define-syntax-parameter` / `syntax-parameterize` を `lib/core/eval.scm`（L3414–L3438）のみに実装しており、AOT 経路では未展開のまま後段へ流出し `proteus_fn__` 未定義リンクエラーとなっていた。
2. **ライブラリ平坦化器（`010_library.scm`）未対応**:
   `extract-syntax-names-in-body` 等が `'define-syntax` のみを判定しており、AOT での `define-library` からの構文パラメータ公開・リネームができなかった。
3. **実行系フォールバック判定漏れ**:
   `jit.scm`・`bytecode_compiler.scm`・`compile_and_go.scm`・`eval_in_language.scm` に `define-syntax-parameter` / `syntax-parameterize` が未登録だった。
4. **評価器衛生テーブル・外側マクロ捕捉・テスト `import` 漏れ**:
   `lib/core/eval.scm` に `%hyg-define-syntax-parameter` / `%hyg-syntax-parameterize` および `%eval-body` 内部定義判定が欠落していた。さらに、拡充テストで追加した「外側束縛を参照する再束縛」（`(syntax-parameterize ((base-val (syntax-rules () ((_) (+ (base-val) 5))))) (base-val))`）において、`eval.scm` がトランスフォーマを `lex-env` のみでコンパイルしたため自己参照になり `macro-expansion-limit` を起こす不具合も検出し、`%eval-syntax-param-outer-env` で外側マクロ束縛を `%eval-hyg-macro-ref` 経由で捕捉するよう修正した。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 不要（全実行系で恒久対応済み）。
* **恒久対策 (Permanent Fix)**: `020_macro_expander.scm`・`010_library.scm`・全 4 実行系フォールバック判定・`eval.scm`（衛生テーブル・内部定義・`%eval-syntax-param-outer-env`）を統一実装し、3 段階セルフホスト不動点再検証・バイナリ再ビルド・公開ハッシュ台帳同期（`make sync_public_claims`）まで完了した。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1212-support-srfi-139-syntax-parameters-in-aot`

1. `src/frontends/scheme/020_macro_expander.scm`（9 編集箇所）にて `define-syntax-parameter` / `syntax-parameterize` を衛生的に展開（`[R7RS §5.4]` タグ保持）。
2. `src/frontends/scheme/010_library.scm`（8 編集箇所）にて `define-syntax-parameter` を `define-syntax` と同様に認識・リネーム・エクスポート。
3. `jit.scm` / `bytecode_compiler.scm` / `compile_and_go.scm` / `eval_in_language.scm` に両構文を登録。
4. `lib/core/eval.scm` に衛生マップ・`%eval-body` 内部定義判定・`%eval-syntax-param-outer-env`（外側マクロ捕捉）を追加。
5. `tests/srfi/test_srfi_139.scm` に `(import (scheme base) (scheme write) (scheme process-context) (srfi 139))` およびエッジケース 5 種（計 13 チェック）を追加。
6. **検証結果（2026-12-23）**:
   - `./bootstrap.sh`: `stage2-modular == stage3-modular` ビット完全一致 PASS（`bin/proteus-boot`: `10,793,480 B`, SHA-256 `644404a8e53f0904363458acc8c363612e7a54b3ea36eb17bb8efef0d459fb05`）
   - `make -j4 jit cng vm`: PASS
   - `tests/srfi/test_srfi_139.scm`:
     - VM (`./bin/proteus-vm`): `SRFI 139: 13 passed, 0 failed`
     - JIT (`./bin/proteus`): `SRFI 139: 13 passed, 0 failed`
     - CNG (`./bin/proteus-cng`): `SRFI 139: 13 passed, 0 failed`
     - AOT (`./bin/proteus build`): `SRFI 139: 13 passed, 0 failed`
   - `define-library` 経由エクスポート・上書きテスト（VM / AOT）: `(from-lib overridden from-lib)` PASS
   - `make test_r7rs_aot`: `cng --pure-aot 923/923 PASS`
   - `make test_passes`: `1048/1048 PASS`（39 Nanopass スイート）+ `159/159 PASS`（Pass 1–7）
   - `make check_scheme_no_diff`: `0 diff lines across 2 Scheme suites (baseline=3b95568)`
   - `make sync_public_claims` / `make verify_public_claims`: PASS
   - `python3 scripts/verify_pages_site.py`: PASS
   - `bash .githooks/pre-commit`: `[PASS] Pre-commit gates passed.`（`verify_zero_gauche` / `lint_sexpr` 552 / `test_lint_sexpr` 27/27 / `test_r7rs_traceability` 195 `.sld` + 84 `.scm` 100% PASS）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `./bin/proteus build` (AOT) で `(import (srfi 139))` および `define-syntax-parameter` / `syntax-parameterize` が正常にコンパイル・リンク・実行できること
- [x] `010_library.scm` で `define-syntax-parameter` が `define-syntax` と同様に認識・リネーム・エクスポートできること
- [x] `jit.scm` / `bytecode_compiler.scm` / `compile_and_go.scm` / `eval_in_language.scm` のフォールバック判定および `eval.scm` の衛生・内部定義テーブルに `define-syntax-parameter` / `syntax-parameterize` が登録されていること
- [x] `tests/srfi/test_srfi_139.scm`（`(import (srfi 139))` 経由・拡充ケース含む）が VM / JIT / CNG / AOT の全 4 実行系で `0 failed` で PASS すること（13/13 PASS）
- [x] `./bootstrap.sh` が `stage2-modular == stage3-modular` ビット完全一致で成功し、`make -j4 jit cng vm` および `make sync_public_claims` / `make verify_public_claims` / `python3 scripts/verify_pages_site.py` が PASS すること
- [x] `make test_r7rs_aot`（923/923）・`make test_passes`・`make check_scheme_no_diff`（0 差分）・`bash .githooks/pre-commit` が PASS すること
