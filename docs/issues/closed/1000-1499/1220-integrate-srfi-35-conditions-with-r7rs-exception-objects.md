---
ID: 1220
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-24
---

# [FEAT/ENH] SRFI 35 コンディション階層と R7RS 例外・エラーオブジェクト（error / error-object? / guard）の統合 (ID: 1220)

## 1. 概要 / Summary

現在、Proteus の R7RS §6.11 例外・エラーオブジェクトと SRFI 35 コンディション階層は互いに独立した別系統の表現になっている。

- **R7RS 例外・エラーオブジェクト**: `lib/core/exception.scm`、`src/frontends/scheme/029_desugar_dynamic.scm`、`lib/core/port.scm`、`lib/core/reader.scm`、`lib/core/socket.scm`、`lib/core/json.scm`、`lib/core/eval.scm`、およびネイティブ／C バックエンド未捕捉例外ハンドラ（`src/backends/x86_64/142_backend_x86_freestanding.scm`、`src/backends/c/160_backend_c.scm`）において、`'(error-object msg irritants...)`、`'(read-error ...)`、`'(file-error ...)`、`'(json-error ...)` のタグ付きリストで表現されている。
- **SRFI 35 コンディション**: `lib/core/condition.scm`（#1218 の純外部 `.sld` 方式に従い `lib/srfi/35.sld` 経由でのみロード）において、ディスジョイントな `<simple-condition>` / `<compound-condition>` レコードで表現されている。

このため、`guard` や `with-exception-handler` で捕捉した R7RS エラーに対して SRFI 35 述語（`condition?` / `error?` / `serious-condition?` / `message-condition?` / `condition-message` 等）が使えず、逆に SRFI 35 `&error` コンディションに対しても R7RS `error-object?` 等が `#f` を返す。

### 設計方針（双方向・ゼロコード生成差分・純外部 `.sld` 維持）

1. **方向 1（R7RS Error Object → SRFI 35）**:
   `lib/core/condition.scm` において、正当な生 R7RS エラーオブジェクト（`%r7rs-raw-error-object?`）を `&error`（`&serious` → `&condition` 継承）と `&message`（`message = (error-object-message obj)`）から成る仮想複合コンディションとして扱う。これにより `error` / `read-error` / `file-error` / `json-error` に対して `condition?` / `error?` / `serious-condition?` / `message-condition?` / `condition-has-type?` / `condition-message` / `condition-ref` / `extract-condition` / `make-compound-condition` が一貫して機能する。
2. **方向 2（SRFI 35 `&error` Condition → R7RS `error-object?`）**:
   `lib/core/exception.scm` に軽量・任意のブリッジレジストリ（`*r7rs-condition-bridges*` + `%r7rs-register-condition-bridge!`）を追加し、`(srfi 35)` ロード時に登録する。これにより `condition.scm` をコア stdlib へ組み込むことなく、R7RS `error-object?` / `error-object-message` / `error-object-irritants`（および SRFI 64 `test-error`、`vm_wasm_main.scm`、`wasm_compiler_main.scm`、`panic.scm`）が SRFI 35 `&error` コンディション（サブタイプ・複合コンディション含む）を認識できる。
3. **厳格な非循環 DAG 保証**:
   生の R7RS タグ付きリスト判定（`%r7rs-raw-error-object?`）と公開 `error-object?` を分離し、SRFI 35 ネイティブレコード判定（`%srfi35-native-condition?` / `%srfi35-native-error?`）と公開 `condition?` / `error?` を分離することで、構造上いかなる相互再帰も発生させない。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)
  - [1172-implement-srfi-35-exception-conditions.md](1172-implement-srfi-35-exception-conditions.md)
  - [1218-unify-srfi-library-packaging-policy-and-lint-discovery.md](1218-unify-srfi-library-packaging-policy-and-lint-discovery.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [exception.scm](../../../../lib/core/exception.scm)
- [x] [condition.scm](../../../../lib/core/condition.scm)
- [x] [eval.scm](../../../../lib/core/eval.scm)
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)
- [x] [test_srfi_35.scm](../../../../tests/srfi/test_srfi_35.scm)
- [x] [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)（SRFI 35 行の備考へ R7RS §6.11 双方向統合と Issue #1220 参照を追記）

> [!NOTE]
> [35.sld](../../../../lib/srfi/35.sld) の公開エクスポート集合（SRFI 35 標準 18 シンボル＋内部マクロヘルパ 2）は変更不要。[test_exceptions.scm](../../../../tests/r7rs/test_exceptions.scm) は回帰なし検証対象として実行する。

---

## 4. セキュリティ・リスク分析 / Security & Risk Analysis

1. **CWE-20（不正形式のタグ付きリスト）**:
   `'(error-object)` のような 1 要素リストが `error-object?` を通過すると `(cadr obj)` でクラッシュし得る。`%r7rs-raw-error-object?`・`file-error?`・`read-error?` で `(and (pair? obj) (pair? (cdr obj)) ...)` を必須化し、不正形は安全に `#f` を返す。
2. **CWE-674（無制限相互再帰）**:
   `error-object?` ↔ `condition?` / `error?` 間の相互再帰を防ぐため、内部述語を厳格に DAG 分離する（`%r7rs-raw-error-object?` はタグ付きリストのみ検査、`%srfi35-native-error?` はネイティブレコードのみ検査）。
3. **CWE-400（ブリッジレジストリの無制限増加）**:
   複数の新規 `environment` で `(srfi 35)` が繰り返しロードされるケースに備え、`*r7rs-condition-bridges*` は重複抑止および上限 **32 エントリ** を設ける（通常単一インポートでは 1 エントリ、未インポート時は 0 エントリ）。
4. **CWE-755（Fail-Closed 例外処理）**:
   `%r7rs-register-condition-bridge!` は 3 引数すべてが `procedure?` であることを検証し、不正登録時は `error-object` を送出する。非 `&error` コンディション（`&message` 単体、`&serious` 単体、`&condition` 単体）は `error-object?` で `#f` のまま維持する。
5. **パッケージング規約・コード生成不変性**:
   `lib/core/condition.scm` は純外部 `.sld`（`lib/srfi/35.sld`）のままとし、`src/frontends/scheme/029_desugar_dynamic.scm`（`desugar-error`）は変更しない。これにより `check_scheme_no_diff` 0 diff と `(srfi 35)` 未使用時のバイナリ肥大化ゼロを保つ。
6. **セルフホスティング・ブートストラップ影響**:
   `lib/core/exception.scm`、`lib/core/eval.scm`、`src/vm/bytecode_vm.scm` は `bin/proteus`・`bin/proteus-vm`・`bin/proteus-cng`・`bin/proteus-boot` に組み込まれるため、`./bootstrap.sh`（`stage2-modular == stage3-modular`）、`make -j4 jit cng vm`、および `make sync_public_claims` / `make verify_public_claims` の実行を必須とする。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1220-integrate-srfi-35-conditions-with-r7rs-exceptions`

1. **`lib/core/exception.scm`**:
   - `*r7rs-condition-bridges*`（`(cons '() '())`）、`%r7rs-register-condition-bridge!`（3 引数の `procedure?` 検証・上限 32 エントリ）、`%r7rs-find-condition-bridge`、および `%r7rs-raw-error-object?`（`(pair? obj)` かつ `(pair? (cdr obj))`、タグが `'error-object` / `'read-error` / `'file-error` / `'json-error`）を追加する。
   - `file-error?` および `read-error?` にも `(pair? (cdr obj))` 検証を追加する。
   - `error-object?`・`error-object-message`・`error-object-irritants` は最初に `%r7rs-raw-error-object?` の高速経路を判定し、非該当の場合のみ `%r7rs-find-condition-bridge` へ問い合わせる。
2. **`lib/core/eval.scm` および `src/vm/bytecode_vm.scm`**:
   - `lib/core/eval.scm` の `%build-scheme-base-control` および `src/vm/bytecode_vm.scm` の `%vm-make-global-env` に `%r7rs-raw-error-object?` と `%r7rs-register-condition-bridge!` を公開する。
3. **`lib/core/condition.scm`**:
   - `%srfi35-native-condition?` を追加し、`condition?` を `(or (%srfi35-native-condition? obj) (%r7rs-raw-error-object? obj))` へ更新する。
   - `%r7rs-error->components` を追加し、`%condition-components` を `%simple-cond?` / `%compound-cond?` / `%r7rs-raw-error-object?` の 3 分岐へ対応させる。
   - `%make-compound-condition-list` を常に `(%condition-components c)` で平坦化するように更新する。
   - 末尾に `%srfi35-native-error?` / `%srfi35-native-error-message` / `%srfi35-native-error-irritants` を定義し、`%r7rs-register-condition-bridge!` で登録する。
4. **`tests/srfi/test_srfi_35.scm` および `docs/ref_r7rs_compliance.md`**:
   - `tests/srfi/test_srfi_35.scm` にセクション 6〜10（R7RS `error` / `read-error` / `file-error` → SRFI 35、複合合成左優先、SRFI 35 `&error` → R7RS、不正形 CWE-20 / CWE-674 境界テスト）を追加する。
   - なお検証中に、既存の `lib/scheme/file.sld` が `#f` 返却版 `open-input-file` を直接エクスポートしている（`proteus-cng` / AOT ELF で `(srfi 35)`・`(srfi 179)`・`(srfi 217)` 等の外部 `.sld` インポート時に発生）ことが判明したため、`r7rs-file-err` の検証トリガは全モード共通で確実に `'file-error` を送出する `delete-file` を採用し、本 Issue のスコープを厳守した。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] **方向 1（R7RS → SRFI 35）**: `guard` 内で捕捉した R7RS `error` / `read-error` / `file-error` が SRFI 35 の `condition?` / `error?` / `serious-condition?` / `message-condition?` / `condition-has-type?` / `condition-message` / `condition-ref` / `extract-condition` で一貫して判定・参照でき、既存 R7RS `error-object?` / `error-object-message` / `error-object-irritants` の挙動が維持されること
- [x] **方向 2（SRFI 35 → R7RS）**: SRFI 35 の `&error`（およびサブタイプ・複合コンディション）が R7RS の `error-object?` / `error-object-message` / `error-object-irritants` で認識でき、非 `&error`（`&message` / `&serious` / `&condition` 単体）は `error-object?` で `#f` を返すこと
- [x] **合成・境界安全性**: R7RS エラーと SRFI 35 コンディションの `make-compound-condition` 合成（左優先）が動作し、不正形 `'(error-object)` 等の CWE-20 入力がクラッシュせず `#f` を返し、相互再帰（CWE-674）が発生しないこと
- [x] **ブートストラップ・公開台帳**: `./bootstrap.sh` で `stage2-modular == stage3-modular` ビット完全一致を確認し、`make -j4 jit cng vm`・`make sync_public_claims`・`make verify_public_claims`・`make verify_pages` が PASS すること
- [x] **テスト・静的ゲート**: `make test_srfi_35`（6 インタプリタ経路 + AOT ELF）、`make test_exceptions`、`make test_r7rs_aot`（`923/923`）、`make -j4 test_srfi_extended`（`21/21`）、`make check_scheme_no_diff`（0 diff）、`make test_fast`、および `bash .githooks/pre-commit` が PASS すること

---

## 7. 検証結果 / Verification Results

1. **静的・トレーサビリティ検証**:
   - `make verify_zero_gauche`: **PASS**
   - `make lint_sexpr`: **658 ファイル PASS**
   - `make test_lint_sexpr`: **27/27 PASS**
   - `make test_r7rs_traceability`: **100% PASS**（`195 .sld` + `84 .scm` + 診断タグ + `docs/ref_r7rs_compliance.md` カバレッジ）
   - `make verify_wasm_stubs_parity`: **PASS**（17 stubs / 10 slim passes）
2. **セルフホスティング・ブートストラップ**:
   - `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular` ビット完全一致、SHA-256: `62d257c2ac25f902ce5d43fc6e0fe14409f978eaf76204038a8da54879d16705`、`bin/proteus-boot`: `10,804,208 B`）
   - `make -j4 jit cng vm`: **PASS**
   - `make sync_public_claims` / `make verify_public_claims`: **PASS**
3. **テスト・回帰検証**:
   - `make test_srfi_35`: **PASS**（6 インタプリタ経路 + AOT ELF、**114 passed, 0 failed**）
   - `make test_exceptions`: **11/11 PASS**
   - `make test_r7rs_aot`: **923/923 PASS**（`14.05s`、§6.11 Exceptions `20/20`）
   - `make -j4 test_srfi_extended`: **21/21 PASS**（各 6 インタプリタ経路 + AOT ELF）
   - `make check_scheme_no_diff`: **0 diff lines**（`baseline=ffb32ef`）
   - `make test_fast`: **PASS**（`pure-scheme-runtime` 27/27、In-Memory Pipeline 6/6、C99 PCH/-O2 28/28 & 18/18 含む）
   - `make verify_pages` / `bash .githooks/pre-commit`: **PASS**
