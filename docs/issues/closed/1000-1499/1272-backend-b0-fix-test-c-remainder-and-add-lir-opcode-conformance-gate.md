---
ID: 1272
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [BUG/SEC] Backend Phase B0: `make test_c` の `remainder` 未定義破損修正 ＆ LIR オペコード網羅契約ゲート導入 (ID: 1272)

## 1. 概要 / Summary
[DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5・§6.2・§7）のバックエンド成熟化ロードマップ Phase B0 として、以下 2 点を解消した。

1. **既存 CI ブロッカー破損（`make test_c`）**:
   - コミット `0fcbe05`（[Issue #1271](1271-fix-playground-r7rs-full-vm-test-failures.md)）で [string.scm](../../../../lib/core/string.scm) の `%utf8-push-cp`（L1402–1418）に追加された 6 箇所の `(remainder ...)` が、AOT コンパイル経路（Portable C バックエンド等）で `Unbound variable in LIR: remainder` となっていた。同様に [char.scm](../../../../lib/core/char.scm)（L13–23, L104–108, L132–136）にも潜在的な 12 箇所の `(remainder code 2)` が存在した。
   - さらに同コミット `0fcbe05` で `%utf8-resolve-str` と `%utf8-string-set!` に追加された 2 箇所の `(assq ...)` が、[list.scm](../../../../lib/core/list.scm) をロードしない `test_c.sh` の文字列テストで `Unbound variable in LIR: assq` となっていた。
   - また Step 14 の [test_stdlib_r7rs.scm](../../../../tests/r7rs/test_stdlib_r7rs.scm) 実行において、[bignum.scm](../../../../lib/core/bignum.scm) が参照する `*proteus-fuel-limit*` / `%r7rs-raise`（[exception.scm](../../../../lib/core/exception.scm) 定義、コミット `ed4d965` 由来）が [test_c.sh](../../../../tests/runners/test_c.sh) L357 の `stdlib` リストから欠落していた。
2. **LIR オペコード網羅の非対称性（実測 117 命令ベースライン）**: [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) の `define-lir-op` 117 命令に対する現行カバレッジを SSOT として固定し、Fail-Closed 双方向ラチェット契約検証ゲートを導入した。
   - `x86_64`: **112/117**（deferred 5）
   - `c`: **108/117**（deferred 9）
   - `wasm`: **100/117**（deferred 17）
   - `aarch64`: **96/117**（deferred 21）

### 再現手順 / Steps to Reproduce
1. `make test_c` を実行する。
2. Step 10 の `(list->string '(#\w #\o #\r #\l #\d))` で `Unbound variable in LIR: remainder`、続いて `(string<? "abc" "abd")` で `Unbound variable in LIR: assq`、さらに Step 14 の `tests/r7rs/test_stdlib_r7rs.scm` で `Unbound variable in LIR: *proteus-fuel-limit*` により失敗していた。

### 再現環境 / Environment
- OS / Env: Linux x86-64（`gcc -Wall -Wextra -Werror -Wno-unused-label -O2`）
- File: [string.scm](../../../../lib/core/string.scm)、[char.scm](../../../../lib/core/char.scm)、[test_c.sh](../../../../tests/runners/test_c.sh)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [string.scm](../../../../lib/core/string.scm)（`%utf8-push-cp` の `remainder` 6 箇所 → `modulo`、およびローカル `%utf8-assq` 追加で `assq` 2 箇所を自己完結化）
- [x] [char.scm](../../../../lib/core/char.scm)（L13–23, L104–108, L132–136 の `remainder` 12 箇所 → `modulo`）
- [x] [test_c.sh](../../../../tests/runners/test_c.sh)（L357 `test_stdlib_r7rs.scm` の `stdlib` へ `lib/core/continuation.scm lib/core/exception.scm` を追加し、`tests/runners/test.sh` と整合）
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm)（SSOT `define-lir-op` 117 命令・参照のみ）
- [x] [lir_lang.scm](../../../../src/lir/lir_lang.scm)（SSOT LIR 言語定義・参照のみ）
- [x] [verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py)（新設: Fail-Closed 双方向ラチェット契約検証＋`--self-test` 負例 3 件）
- [x] [test_backend_opcode_conformance.scm](../../../../tests/backend/test_backend_opcode_conformance.scm)（新設: レジストリ整合＋4 バックエンドスモーク生成）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) & [Makefile](../../../../Makefile)（`test_backend_opcode_conformance` ターゲット & `.PHONY` 追加）
- [x] [README.md](../../../../README.md), [SECURITY.md](../../../../SECURITY.md), [index.html](../../../../site/index.html), [VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md), `bin/proteus-boot`（`verify_public_claims.py --sync` 同期）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **`make test_c` `Unbound variable in LIR: remainder` / `assq`**:
   - [test_c.sh](../../../../tests/runners/test_c.sh) L73 は文字列テストを `(include "lib/core/char.scm") (include "lib/core/string.scm")` のみでコンパイルし、`remainder` を定義する [math.scm](../../../../lib/core/math.scm) や `assq` を定義する [list.scm](../../../../lib/core/list.scm) を含めない。
   - 対象オペランドはいずれも非負整数（Unicode コードポイント `cp >= 0`、Latin Extended-A `code >= #x0100`）であるため、`modulo` は `remainder` と数学的に完全等価かつコンパイラプリミティブとして直接解決される。
   - `%utf8-resolve-str` / `%utf8-string-set!` 内の `assq` は `car`/`cdr`/`eq?`/`null?` のみを使うローカル `%utf8-assq` へ置換し、`string.scm` の自己完結性を回復した（`caar` は `list.scm` 定義のため不使用）。
2. **`make test_c` `Unbound variable in LIR: *proteus-fuel-limit*`**:
   - [bignum.scm](../../../../lib/core/bignum.scm) は共有実行燃料セル `*proteus-fuel-limit*` / `%r7rs-raise`（[exception.scm](../../../../lib/core/exception.scm) SSOT、`with-fuel-limit` は [continuation.scm](../../../../lib/core/continuation.scm) の `dynamic-wind` を使用）を参照する（コミット `ed4d965` 由来）。
   - `test_c.sh` L357 の `test_stdlib_r7rs.scm` ランナーには `continuation.scm` / `exception.scm` が不足していたため、[test.sh](../../../../tests/runners/test.sh) L107 と同様に明示的に追加した。
3. **バックエンド間の暗黙の命令ドリフト**:
   - `src/lir/lir_semantics.scm` が 117 命令の SSOT を保持しているが、4 バックエンド（`x86_64`, `aarch64`, `c`, `wasm`）との突合ゲートが存在しなかった。

---

## 4. セキュリティ・品質不変条件 ＆ 恒久対策 / Invariants & Permanent Fix
* **恒久対策 (Permanent Fix)**:
  1. `lib/core/string.scm`（`remainder` 6 箇所 → `modulo`、`assq` 2 箇所 → ローカル `%utf8-assq`）および `lib/core/char.scm`（`remainder` 12 箇所 → `modulo`）により Layer-0 自己完結性を回復した。
  2. `tests/runners/test_c.sh` L357 の `stdlib` リストへ `lib/core/continuation.scm lib/core/exception.scm` を追加し、`*proteus-fuel-limit*` の SSOT を維持（重複定義・燃料制限弱体化なし）した。
  3. Fail-Closed ラチェット契約検証 [verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py) を導入し、以下を強制した:
     - いずれかのバックエンドで **allowlist 外の未実装命令** が 1 件でも発生 → **FAIL**。
     - allowlist に記載された命令が **実装済みになったまま残留（陳腐化）** → **FAIL**（Phase B3 `#1275` 等での片方向ラチェット保証）。
     - 全 allowlist エントリに分類理由の明記を必須化（空理由は **FAIL**）。

---

## 5. 実装内容 / Implemented Changes
Target Branch: `fix/1272-backend-b0-fix-test-c-and-opcode-conformance`

1. [string.scm](../../../../lib/core/string.scm): `%utf8-push-cp` 内 6 箇所の `remainder` → `modulo`、ローカル `%utf8-assq` 追加および `%utf8-resolve-str` / `%utf8-string-set!` 内 `assq` 2 箇所置換。
2. [char.scm](../../../../lib/core/char.scm): L13–23, L104–108, L132–136 の `remainder` 12 箇所 → `modulo`。
3. [test_c.sh](../../../../tests/runners/test_c.sh): L357 `test_stdlib_r7rs.scm` に `lib/core/continuation.scm lib/core/exception.scm` を追加。
4. [verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py): `lir_semantics.scm` の 117 命令 SSOT と 4 バックエンドの双方向ラチェット検証および `--self-test` 負例 3 件。
5. [test_backend_opcode_conformance.scm](../../../../tests/backend/test_backend_opcode_conformance.scm): Group 1 SSOT レジストリ整合（4 件）および Group 2 4 バックエンド Core Machine LIR スモーク生成（4 件）。
6. [test_compiler.mk](../../../../mk/test_compiler.mk)・[Makefile](../../../../Makefile): `test_backend_opcode_conformance` ターゲットおよび `.PHONY` 登録。

---

## 6. 検証結果 / Verification Results

| 検証ゲート | 結果 | 詳細 |
| :--- | :---: | :--- |
| `remainder` 残留確認（`string.scm` / `char.scm`） | **PASS** | 両ファイル **0 件** |
| `make test_c`（最終 `bin/proteus-boot` 使用） | **PASS** | **143/143** PASS（GCC `-Wall -Wextra -Werror -O2` 警告 0 件） |
| `make test_backend_opcode_conformance` | **PASS** | Scheme **8/8**・Matrix **4/4**（`x86_64 112/117`, `c 108/117`, `wasm 100/117`, `aarch64 96/117`）・`--self-test` **3/3** 負例 |
| `./bootstrap.sh` | **PASS** | `stage2-modular == stage3-modular`、Stage 0c **49/49**、`bin/proteus-boot` SHA-256 `208792274a274126128de2d637a770b15a268f6fda70e2b322e05f6b205a748a`（`11,113,592 B`） |
| `make -j4 jit cng vm` | **PASS** | `bin/proteus`・`bin/proteus-cng`・`bin/proteus-vm` 正常ビルド |
| `make test_r7rs_aot` | **PASS** | **923/923**（`19.57s`） |
| `make test_r7rs_jit_cng` | **PASS** | 全 4 エンジン **923/923**（`proteus 7.72s`, `proteus-cng 16.74s`, `--no-jit 8.08s`, `proteus-vm 4.31s`） |
| `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity` | **PASS** | Zero Gauche・`lint_sexpr` **672** ファイル・`test_lint_sexpr` **27** 件・Traceability **196 `.sld` / 86 `.scm`**・Wasm stubs **17/23/3** + 11 slim passes |
| `python3 scripts/verify_pages_site.py` | **PASS** | 3 HTML・5 JS・11 アセット・manifest 整合 |
| `python3 scripts/verify_public_claims.py --check` | **PASS** | `bin/proteus-boot` SHA-256 `208792274a27...`・`11,113,592 B` 同期済み |

---

## 7. 完了条件 / Success Criteria (DoD)
- [x] `lib/core/string.scm` および `lib/core/char.scm` に `remainder` 参照が **0 件** であること
- [x] `scripts/verify_backend_opcode_conformance.py`（正例＋負例 `--self-test`）が PASS し、4 バックエンドの欠落命令がすべて理由付き allowlist 管理されていること
- [x] `tests/backend/test_backend_opcode_conformance.scm` が `(all-lir-op-specs)` 整合性および 4 バックエンドスモーク生成を PASS すること
- [x] 以下の全品質ゲートが PASS すること:
  - [x] `make test_c`（全 143 テスト 100% PASS）
  - [x] `make test_backend_opcode_conformance`
  - [x] `make test_r7rs_aot test_r7rs_jit_cng`
  - [x] `./bootstrap.sh`（`stage2-modular == stage3-modular`）＆ `python3 scripts/verify_public_claims.py --check`
  - [x] `make -j4 jit cng vm`
  - [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity`
  - [x] `python3 scripts/verify_pages_site.py`
