---
ID: 1222
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-24
---

# [FEAT/ENH] SRFI 225 汎用辞書インターフェースへの SRFI 146 マッピング DTO アダプタ追加 (ID: 1222)

## 1. 概要 / Summary

現 HEAD の実測調査により、SRFI 225 汎用辞書（`lib/core/dictionary.scm` / `lib/srfi/225.sld`）へ SRFI 146 アダプタを追加する上で、以下の前提課題・設計要点が確認された。

1. **DTO アダプタ未整備**: `lib/core/dictionary.scm` および `lib/srfi/225.sld` は現在 `alist` 系・`hash-table-dto`（SRFI 125）・`fxmapping-dto`（SRFI 224）のみを提供しており、SRFI 146 向けの `mapping-dto`（順序付きイミュータブルマッピング）および `hashmap-dto`（ハッシュベースイミュータブルマッピング）が未実装である。
2. **前提ライブラリ `.sld` が空 `(begin)` のまま**: `lib/scheme/mapping.sld` および `lib/scheme/mapping/hash.sld` が `lib/core/mapping.scm` を `(include ...)` しておらず、`(import (srfi 146))` / `(import (srfi 146 hash))` 実行時に `define-library: exported identifier is not defined` で失敗する。重複ロード・GC アロケーション倍増を避けるため、SSOT 内部ライブラリ `lib/scheme/mapping/core.sld`（`(scheme mapping core)`）を新設し、`(scheme mapping)` / `(scheme mapping hash)` から再輸出する構成とした。
3. **`mapping-split` の手続き化**: 非第一級マクロ（引数多重評価）から第一級手続きへ変更。
4. **プロトコル適合**: `mapping-search` / `hashmap-search` は `dict-find-update!` と 1:1 の CPS 互換を持ち、`mapping-map` / `hashmap-map` は `(lambda (k v) (values k (proc k v)))` ラッパで適合。
5. **VM ネストクロージャ束縛の修正**: `src/vm/bytecode_vm.scm` の `vm-bind-env-closures!` がトップレベル `vm-closure?` のみ束縛し、`<dto>` テーブル内にネストしたクロージャ（`%dict-check-mapping` 参照等）を見落としていたため、ゼロアロケーション・3 引数・反復スパインの `%vm-bind-value-closures!`（`procedure?`/`number?`/`string?`/`bytevector?` 先行ガード付き、`depth=4`・`steps<256`・`vector-length<=16`）を追加。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)
  - [709-implement-srfi-146-immutable-mappings.md](../0500-0999/709-implement-srfi-146-immutable-mappings.md)
  - [1170-implement-srfi-225-generic-dictionary-operations.md](1170-implement-srfi-225-generic-dictionary-operations.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [core.sld](../../../../lib/scheme/mapping/core.sld)（SSOT 新設）
- [x] [mapping.sld](../../../../lib/scheme/mapping.sld)
- [x] [hash.sld](../../../../lib/scheme/mapping/hash.sld)
- [x] [mapping.scm](../../../../lib/core/mapping.scm)
- [x] [225.sld](../../../../lib/srfi/225.sld)
- [x] [dictionary.scm](../../../../lib/core/dictionary.scm)
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)
- [x] [test_srfi_225.scm](../../../../tests/srfi/test_srfi_225.scm)
- [x] [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)

> [!NOTE]
> [146.sld](../../../../lib/srfi/146.sld) および [hash.sld](../../../../lib/srfi/146/hash.sld) は変更不要。[test_mapping.scm](../../../../tests/srfi/test_mapping.scm) は既存回帰なし検証対象として実行済み（57/57 PASS）。

---

## 4. セキュリティ・リスク分析 / Security & Risk Analysis

1. **CWE-20 / CWE-755（異種マッピング混入・Fail-Closed 例外）**:
   `%dict-check-mapping` / `%dict-check-hashmap` で型不一致を即座に捕捉し `dictionary-error?` を送出。空辞書の `dict-pop!` も failure thunk 経由で `dictionary-error?` を送出。
2. **永続データ構造の不変性（`dict-pure? => #t`）**:
   全更新操作で元オブジェクトが不変であることをテストで検証済み。
3. **VM クロージャ束縛の安全性（CWE-674 / CWE-843 / GC 安全）**:
   `%vm-bind-value-closures!` はゼロアロケーション（GC 未誘発）、`procedure?`/`number?`/`string?`/`bytevector?` 先行ガード（Proteus AOT で `procedure?` や `flonum?` が `vector? => #t` となるための必須保護）、反復リストスパイン（`steps < 256`）、`depth = 4`、`vector-length <= 16` により、循環レコードや AOT クロージャ上で安全に動作。
4. **パッケージング規約・コード生成不変性**:
   純外部 `.sld` 方式（#1218）を維持し、コンパイラパス未変更（`check_scheme_no_diff` 0 diff）。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1222-add-srfi-146-dto-adapters-to-srfi-225`

1. `lib/scheme/mapping/core.sld` を SSOT として新設し、`lib/scheme/mapping.sld` および `lib/scheme/mapping/hash.sld` から再輸出。`lib/core/mapping.scm` の `mapping-split` を第一級手続き化。
2. `lib/srfi/225.sld` に `(srfi 146)` / `(srfi 146 hash)` インポートおよび `mapping-dto` / `hashmap-dto` エクスポートを追加（公開 42 → 44 シンボル）。
3. `lib/core/dictionary.scm` に `§6` として `mapping-dto` / `hashmap-dto` と `%dict-check-mapping` / `%dict-check-hashmap` を実装。
4. `src/vm/bytecode_vm.scm` に `%vm-bind-value-closures!` を追加し、`<dto>` テーブル内のネストした `vm-closure?` のグローバル束縛漏れを解消。
5. `tests/srfi/test_srfi_225.scm` 拡充および `docs/ref_r7rs_compliance.md` 更新。

### 検証中に確認した既存スコープ外事項
- CNG / AOT ELF における 7 引数以上の可変長手続き呼び出し（`(mapping symbol-comparator 'b 2 'c 3 'a 1)` 等で第 7 引数が第 6 引数で上書きされる現象）→ テストでは `alist->mapping` / `alist->hashmap` を使用。
- `eval` / CNG / AOT における 5 値 `values` ABI 制限（現行ランタイムは 4 値まで安定、5 値 `mapping-split` 消費側は `test_mapping` 57/57 で検証済み）→ `test_srfi_225.scm` では `(procedure? mapping-split)` を検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `(scheme mapping)`・`(scheme mapping hash)`・`(srfi 146)`・`(srfi 146 hash)` がインポート可能となり、`mapping-split` が第一級手続きとして動作すること
- [x] `mapping-dto` および `hashmap-dto` が SRFI 225 の全汎用辞書 API（`run-dict-suite`、`dict-pure?` `#t`、`dict-comparator`、`dict=?`、`dict-intern!`、永続不変性、`mapping-dto` キー昇順）で動作すること
- [x] 異種渡し（`mapping-dto` への `hashmap` 等）および空辞書の `dict-pop!` が Fail-Closed で `dictionary-error?` を送出すること
- [x] `env -u PROTEUS_GC_PROFILE ./bin/proteus` および `proteus-vm`（デフォルト GC プロファイル）で `tests/srfi/test_srfi_225.scm` が `167 passed, 0 failed` で PASS すること
- [x] `make verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` / `verify_wasm_stubs_parity`、`make test_mapping test_srfi_225`、`make -j4 test_srfi_extended`、`make test_r7rs_aot`、`make check_scheme_no_diff`（0 diff）、`./bootstrap.sh`（`stage2 == stage3`）、`make test_fast`、`make verify_public_claims`、`make verify_pages`、および `bash .githooks/pre-commit` が PASS すること

---

## 7. 検証結果 / Verification Results

1. **静的・トレーサビリティ検証**:
   - `make verify_zero_gauche`: **PASS**
   - `make lint_sexpr`: **659 ファイル PASS**（`mapping/core.sld` 自動捕捉 +1）
   - `make test_lint_sexpr`: **27/27 PASS**
   - `make test_r7rs_traceability`: **100% PASS**（`196 .sld` + `84 .scm` + 診断タグ + `docs/ref_r7rs_compliance.md` カバレッジ）
   - `make verify_wasm_stubs_parity`: **PASS**（17 stubs / 10 slim passes）
2. **セルフホスティング・ブートストラップ**:
   - `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular` ビット完全一致、SHA-256: `62d257c2ac25f902ce5d43fc6e0fe14409f978eaf76204038a8da54879d16705`、`bin/proteus-boot`: `10,804,208 B`、変化なし）
   - `make -j4 jit cng vm` / `make verify_public_claims` / `make verify_pages`: **PASS**
3. **テスト・回帰検証**:
   - `env -u PROTEUS_GC_PROFILE ./bin/proteus tests/srfi/test_srfi_225.scm`: **167 passed, 0 failed**（デフォルト GC プロファイル）
   - `env -u PROTEUS_GC_PROFILE ./bin/proteus-vm tests/srfi/test_srfi_225.scm`: **167 passed, 0 failed**（デフォルト GC プロファイル）
   - `make test_mapping`: **57/57 PASS**
   - `make test_srfi_225`: **PASS**（6 インタプリタ経路 + AOT ELF）
   - `make -j4 test_srfi_extended`: **21/21 PASS**（各 6 インタプリタ経路 + AOT ELF）
   - `make test_r7rs_aot`: **923/923 PASS**（`15.30s`、0 FAIL / 0 ERROR / 0 TIMEOUT）
   - `make check_scheme_no_diff`: **0 diff lines**（`baseline=1daca33`）
   - `make test_fast`: **PASS**
   - `bash .githooks/pre-commit`: **PASS**
