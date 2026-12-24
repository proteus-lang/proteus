---
ID: 1221
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-24
---

# [FEAT/ENH] SRFI 128 default-comparator の新規 SRFI 型（SRFI 88/209/222 等）対応拡張 (ID: 1221)

## 1. 概要 / Summary

現 HEAD における実測調査の結果、`lib/core/comparator.scm` の `default-comparator` および `lib/core/hashtable.scm` のハッシュ処理に関して、以下の 3 点の不具合・未対応が確認された（#1213 後の実態へ修正済み）。

1. **SRFI 88 キーワードオブジェクト（`keyword?`）の順序破綻**:
   #1213 によりキーワードはベクタとは完全ディスジョイントな 64-bit 即値タグ `0x0A` へ移行済みだが、`lib/core/comparator.scm` の `%default-type-rank` に `keyword?` 分岐が存在しないためフォールバックランク `1000` に落ち、`%default-less?` が常に `#f` を返す。その結果、`(comparator-compare default-comparator a: b:)` も `(comparator-compare default-comparator b: a:)` も `1` を返し反対称性・全順序が破綻している。また `lib/core/hashtable.scm` の `hash-by-identity` も `keyword?` 未対応（定数 `1013`）である。
2. **`%default-type-rank` の `vector?` 先行評価による全登録済みレコード比較器のシャドウイング＆循環クラッシュ（重大不具合）**:
   Proteus の `define-record-type` レコードは内部的にベクタ表現であり、`%default-type-rank` で `((vector? obj) 7)` が `(%find-registered-comparator obj)` より先に評価されるため、`comparator-register-default!` で登録したレコード比較器が一切呼ばれずランク `7` の汎用ベクタ比較へフォールバックしていた。特に SRFI 209 `<enum>` は `<enum-type>` 経由で循環参照を持つため、`(comparator-compare default-comparator (color red) (color green))` が無限再帰スタックオーバーフローで **SIGSEGV (exit 139)** する。SRFI 222 `<compound>` も通常ベクタのランク `7` と衝突している。
3. **ネスト構造内のカスタム型ハッシュ不整合**:
   `%default-hash-dispatch` がペア（ランク `1`）・通常ベクタ（ランク `7`）を直接 `default-hash`（`hashtable.scm` の `%deep-hash`）へ委譲しているため、リストやベクタ内部に含まれる登録済み型（`<enum>`・`<compound>` 等）に対して登録済みハッシュ関数が使われない。

### 設計方針

- **SRFI 88 キーワード**: `%default-type-rank` に組込みランク **9** を割り当て（`eq?` 等価・`keyword->string` に対する `string<?` 全順序）、`lib/core/hashtable.scm` の `hash-by-identity` も `keyword?` 対応とする。
- **登録済みレコード比較器の優先判定とネストハッシュ**: `vector?` 判定時に先に `%find-registered-comparator` を検査し、一致すれば登録ランク `(+ 10 idx)`、非一致なら通常ベクタのランク `7` を返す（標準型順序 `0:null < 1:pair < 2:boolean < 3:char < 4:string < 5:symbol < 6:number < 7:vector < 8:bytevector < 9:keyword < 10+idx:registered < 1000:fallback` を維持）。また深さ上限 `8` の `%default-hash-depth` を追加してペア・ベクタ内の登録済み型にもカスタムハッシュを適用する。
- **SRFI 209 `<enum>` / `<enum-set>` 登録**: `<enum-type>` に単調整数 `id` フィールド（`%enum-type-id`）を追加し、O(1)・非循環のクロス型全順序・ハッシュ比較器を `comparator-register-default!` で登録する。
- **SRFI 222 `<compound>` 登録**: `lib/srfi/222.sld` に `(srfi 128)` をインポートし、長さ優先→要素ごとの `default-comparator` 辞書順比較・再帰ハッシュを持つ比較器を `comparator-register-default!` で登録する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [1213-make-srfi-88-keywords-disjoint-from-vectors.md](1213-make-srfi-88-keywords-disjoint-from-vectors.md)
  - [1165-implement-srfi-209-enums-and-enum-sets.md](1165-implement-srfi-209-enums-and-enum-sets.md)
  - [1167-implement-srfi-222-compound-objects.md](1167-implement-srfi-222-compound-objects.md)
  - [1171-implement-srfi-228-composing-comparators.md](1171-implement-srfi-228-composing-comparators.md)
  - [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [comparator.scm](../../../../lib/core/comparator.scm)
- [x] [hashtable.scm](../../../../lib/core/hashtable.scm)
- [x] [enum.scm](../../../../lib/core/enum.scm)
- [x] [compound.scm](../../../../lib/core/compound.scm)
- [x] [222.sld](../../../../lib/srfi/222.sld)
- [x] [test_comparator.scm](../../../../tests/srfi/test_comparator.scm)
- [x] [test_srfi_228.scm](../../../../tests/srfi/test_srfi_228.scm)
- [x] [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)

> [!NOTE]
> [keyword.scm](../../../../lib/core/keyword.scm)（#1213 で即値タグ `0x0A` 化済）および [comparator_srfi228.scm](../../../../lib/core/comparator_srfi228.scm)（汎用合成比較器）はコード変更不要であり、統合テスト対象として検証済み。

---

## 4. セキュリティ・リスク分析 / Security & Risk Analysis

1. **CWE-674（循環レコードによる無限再帰・SIGSEGV 防止）**:
   `%default-type-rank` で登録済み比較器を `vector?` より優先し、`<enum-type>` に単調整数 ID を付与することで `<enum>` 比較時の循環参照クラッシュ（SIGSEGV）を根本解消。`%default-hash-depth` に深さ上限 `8` を設定。
2. **CWE-400（登録比較器リストの無制限増加）**:
   `comparator-register-default!` に `memq` 重複抑止および上限 **128 エントリ** の Fail-Closed ガードを追加。
3. **SRFI 128 互換性・コード生成不変性**:
   `lib/srfi/128.sld` / `lib/scheme/comparator.sld` の公開エクスポートは変更せず、`0..8` の標準型順序を維持。コンパイラパス未変更のため `check_scheme_no_diff` 0 diff。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1221-extend-default-comparator-for-new-srfi-types`

1. `lib/core/comparator.scm`・`lib/core/hashtable.scm`: SRFI 88 キーワード組込みランク `9`、`hash-by-identity` 対応、`vector?` 時の登録比較器優先、`%default-hash-depth`（深さ上限 `8`）、`comparator-register-default!` 重複抑止・上限 `128` ガード。
2. `lib/core/enum.scm`: `<enum-type>` に単調整数 `id`（`%enum-type-id`）を追加し、`%enum-default-comparator` および `%enum-set-default-comparator` を登録（純 `(scheme base)` bytevector ループ使用）。
3. `lib/srfi/222.sld`・`lib/core/compound.scm`: `(srfi 128)` インポート追加および `%compound-default-comparator` を登録。
4. `tests/srfi/test_comparator.scm`（Test 6/7）・`tests/srfi/test_srfi_228.scm`（§5a〜§5d）・`docs/ref_r7rs_compliance.md` 更新。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] SRFI 88 キーワードが `default-comparator` 組込みランク `9`（`bytevector < keyword < registered`）で反対称な全順序・等価性・ハッシュ（`default-hash` / `hash-by-identity`）を提供すること
- [x] `%default-type-rank` が登録済みレコード比較器を `vector?` より優先し、カスタムレコード比較器（逆順・独自ハッシュ含む）が確実に呼び出され、`comparator-register-default!` が重複抑止および上限 `128` 件ガードを持つこと
- [x] SRFI 209 `<enum>` および `<enum-set>` が非循環な単調整数 ID による全順序・ハッシュを提供し、`comparator-compare default-comparator` で SIGSEGV せず同型・異型比較が PASS すること
- [x] SRFI 222 `<compound>` が通常ベクタと分離された全順序・等価性・ネスト（リスト／ベクタ内含む）ハッシュを提供し、SRFI 228 合成比較器と統合動作すること
- [x] `./bootstrap.sh`（`stage2-modular == stage3-modular`）、`make -j4 jit cng vm`、`make verify_public_claims`、`make verify_pages`、`make test_comparator test_srfi_88 test_srfi_209 test_srfi_222 test_srfi_228`、`make -j4 test_srfi_extended`、`make test_r7rs_aot`（`923/923`）、`make check_scheme_no_diff`（0 diff）、`make test_fast`、および `bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results

1. **静的・トレーサビリティ検証**:
   - `make verify_zero_gauche`: **PASS**
   - `make lint_sexpr`: **658 ファイル PASS**
   - `make test_lint_sexpr`: **27/27 PASS**
   - `make test_r7rs_traceability`: **100% PASS**（`195 .sld` + `84 .scm` + 診断タグ + `docs/ref_r7rs_compliance.md` カバレッジ）
   - `make verify_wasm_stubs_parity`: **PASS**（17 stubs / 10 slim passes）
2. **セルフホスティング・ブートストラップ**:
   - `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular` ビット完全一致、SHA-256: `62d257c2ac25f902ce5d43fc6e0fe14409f978eaf76204038a8da54879d16705`、`bin/proteus-boot`: `10,804,208 B`、変化なし）
   - `make -j4 jit cng vm`: **PASS**
   - `make verify_public_claims` / `make verify_pages`: **PASS**
3. **テスト・回帰検証**:
   - `make test_comparator`: **PASS**（Tests 1〜7 全 PASS）
   - `make test_srfi_88` / `test_srfi_209` / `test_srfi_222` / `test_srfi_228`: **PASS**（各 6 インタプリタ経路 + AOT ELF、`test_srfi_228`: **77 passed, 0 failed**）
   - `make -j4 test_srfi_extended`: **21/21 PASS**（各 6 インタプリタ経路 + AOT ELF）
   - `make test_r7rs_aot`: **923/923 PASS**（`13.74s`、0 FAIL / 0 ERROR / 0 TIMEOUT）
   - `make check_scheme_no_diff`: **0 diff lines**（`baseline=8324e89`）
   - `make test_fast`: **PASS**
   - `bash .githooks/pre-commit`: **PASS**
