---
ID: 1272
種別: Bug
優先度: High
ステータス: Open (New)
---

# [BUG/SEC] Backend Phase B0: `make test_c` の `remainder` 未定義破損修正 ＆ LIR オペコード網羅契約ゲート導入 (ID: 1272)

## 1. 概要 / Summary
[DSN-33-13](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5・§6.2・§7）のバックエンド成熟化ロードマップ Phase B0 として、以下 2 点を解消する。

1. **既存 CI ブロッカー破損（`make test_c`）**: コミット `0fcbe05`（[Issue #1271](closed/1000-1499/1271-fix-playground-r7rs-full-vm-test-failures.md)）で [string.scm](../../lib/core/string.scm) の `%utf8-push-cp` に追加された `remainder` が、AOT コンパイル経路（Portable C バックエンド等）で `Unbound variable in LIR: remainder` となり `make test_c` が失敗している。
2. **LIR オペコード網羅の非対称性**: x86-64（`121/127`）へ先行追加された命令が AArch64（`106/127`）や Portable C（`117/127`）で未実装のまま放置されても自動検知できないため、`lir_lang.scm` / `lir_semantics.scm` を SSOT とする Fail-Closed 網羅性契約テストを導入する。

### 再現手順 / Steps to Reproduce
1. `make test_c` を実行する。
2. Step 10 の `(list->string '(#\w #\o #\r #\l #\d))` コンパイル時に `proteus_fn__pctutf8_push_cp` 内で `Unbound variable in LIR: remainder` により失敗する。

### 再現環境 / Environment
- OS / Env: Linux x86-64（`gcc -Wall -Wextra -Werror -Wno-unused-label -O2`）
- File: [string.scm](../../lib/core/string.scm)（`%utf8-push-cp` L1397–1422）、[lir_lang.scm](../../src/lir/lir_lang.scm)、[lir_semantics.scm](../../src/lir/lir_semantics.scm)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [string.scm](../../lib/core/string.scm)
- [ ] [lir_lang.scm](../../src/lir/lir_lang.scm)
- [ ] [lir_semantics.scm](../../src/lir/lir_semantics.scm)
- [ ] [src/backends/x86_64/](../../src/backends/x86_64/)
- [ ] [src/backends/aarch64/](../../src/backends/aarch64/)
- [ ] [src/backends/c/](../../src/backends/c/)
- [ ] [src/backends/wasm/](../../src/backends/wasm/)
- [ ] [tests/backend/](../../tests/backend/)（`test_backend_opcode_conformance.scm` 新設）
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [Makefile](../../Makefile)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- （`polish-issue` で詳細調査・確定する）

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: （`polish-issue` で記載）
* **恒久対策 (Permanent Fix)**: （`polish-issue` で記載）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1272-backend-b0-fix-test-c-and-opcode-conformance`

1. （`polish-issue` で詳細化）`lib/core/string.scm` `%utf8-push-cp` の `remainder` 未定義エラーを解消し、`make test_c` を 100% PASS へ復旧する。
2. （`polish-issue` で詳細化）`lir_lang.scm` / `lir_semantics.scm` を SSOT とした各バックエンド（x86-64 / AArch64 / Portable C / Wasm32）向け Fail-Closed LIR オペコード網羅契約テスト `test_backend_opcode_conformance` を追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で詳細な完了条件を確定し、全項目を検証・PASS させること
- [ ] `make test_c` が全テスト 100% PASS すること
- [ ] LIR オペコード網羅契約テスト（明示的非対応リスト以外は FAIL）が PASS すること
