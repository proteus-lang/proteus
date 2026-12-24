---
ID: 1219
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-24
---

# [FEAT/ENH] Issue 台帳の Closed 行のセクション移設と R7RS 準拠表リンク記法の統一 (ID: 1219)

## 1. 概要 / Summary

`docs/issues/README.md` と `docs/ref_r7rs_compliance.md` を実測監査した結果、以下の台帳不整合・リンク記法不統一・Markdown テーブル列ズレが確認された。

### 事前調査で確認済みの不整合インベントリ（現 HEAD 実測）

1. **`docs/issues/README.md` の `## 1. 進行中・未着手 Issue 一覧` に残留する `Closed` 行（計 35 行）**
   - 既存クローズ行 **14 行**: `1088, 1111, 1138, 1139, 1140, 1141, 1142, 1143, 1144, 1145, 1146, 1152, 1153, 1154`
   - 直近 SRFI クローズ行 **21 行**: `1155, 1156, 1157, 1158, 1159, 1160, 1161, 1162, 1163, 1164, 1165, 1166, 1167, 1168, 1169, 1170, 1171, 1172, 1173, 1174, 1176`
   - いずれも `## 2. 完了・クローズ済み Issue 一覧` には未登録（重複 0 件）。
   - 28 行はアーカイブ済み Markdown のフロントマターに `完了日:` が未記載のため、Git 履歴（`git log -1 --format=%cs -- <path>`）から完了日を取得して補完する。
   - **リンク切れ 2 件**: `1185-fix-vm-export-arg-nested-vm-closure-in-aot-host-calls.md` および `1186-fix-printer-write-char-null-unicode-and-symbol-bar-escaping.md`（実体は `closed/1000-1499/` 配下に移動済み）。
2. **`docs/ref_r7rs_compliance.md` の SRFI 実装リンク不統一・列数ズレ**
   - **プレーンテキスト表記 `(srfi N)` の 18 行**: `SRFI 179` (L360), `SRFI 139/188/210/212/213` (L374–378), `SRFI 166/178/190/196/209/217/222/223/224/225/228` (L391–406), `SRFI 35` (L426)。
   - **Markdown テーブル列数ズレ（Sections 2.3 / 2.5）**:
     - `SRFI 8/26/31/61` (L370–373) および `SRFI 2` (L415): 5 列テーブル内に余分な 2 列目 `` `(srfi N)` `` が混入し 6 列化している。
     - `SRFI 88` (L434): 備考欄 `` `\|foo:\|` `` 内のパイプ文字がテーブル区切りとして誤解釈され 7 列化している。
   - なお既存リンク切れは **0 件**。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [README.md](../../README.md)
  - [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)
  - [1209-fix-r7rs-traceability-headers-and-section-comments-for-new-srfis.md](1209-fix-r7rs-traceability-headers-and-section-comments-for-new-srfis.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [README.md](../../README.md)
- [x] [ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)

---

## 4. セキュリティ・リスク分析 / Security & Risk Analysis

1. **ランタイム・コードへの非影響**: ドキュメントのみの修正であり、実行時・コンパイラへの影響および攻撃面の変化はない。
2. **トレーサビリティ検証器破損リスク**: `docs/ref_r7rs_compliance.md` の見出し・Issue 参照・相対リンク形式を誤ると `scripts/verify_r7rs_traceability_core.scm`（`make test_r7rs_traceability`）が失敗する可能性がある。
   - 対策: Python 監査スクリプト（Section 1 残留 0 件・重複 ID 0 件・リンク切れ 0 件・絶対パス 0 件・プレーンテキスト `(srfi N)` 0 件・列数一致）＋ `make test_r7rs_traceability` ＋ `bash .githooks/pre-commit` で検証する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `docs/1219-reconcile-issue-ledger-and-compliance-links`

1. **`docs/issues/README.md`**:
   - Section 1（`Open Issues`）から残留している **35 行の `Closed` 行**をすべて抽出・削除し、各アーカイブ済み Issue のフロントマター `完了日:`（未記載 28 件は `git log -1 --format=%cs -- <archived-path>`）を付与し、リンク表示名を `[<filename>.md](closed/1000-1499/<filename>.md)` へ統一して Section 2（`Closed Issues`）へ移設する（完了日降順・同日 ID 降順・重複 0 件）。
   - Issue #1185 / #1186 のリンク切れ 2 件を `closed/1000-1499/1185-...md` / `closed/1000-1499/1186-...md` へ修正する。
2. **`docs/ref_r7rs_compliance.md`**:
   - 18 行のプレーンテキスト `(srfi N)`（`179`, `139`, `188`, `210`, `212`, `213`, `166`, `178`, `190`, `196`, `209`, `217`, `222`, `223`, `224`, `225`, `228`, `35`）の `内部実装ファイル` 列を相対 Markdown ファイルリンク（`../lib/core/...`, `../lib/srfi/...`, `../src/frontends/scheme/...`）へ統一し、備考欄へ該当 Issue リンク（`issues/closed/1000-1499/1155-...md`〜`1172-...md`, `1211`, `1212`, `1214`）を付与する。
   - Section 2.3（`SRFI 8/26/31/61`, L370–373）および Section 2.5（`SRFI 2`, L415）の余分な 2 列目 `` `(srfi N)` `` を名称列または備考列へ統合し 5 列に揃える。
   - Section 2.5 `SRFI 88`（L434）の `` `\|foo:\|` `` を Markdown テーブルで崩れない表記（`<code>&#124;foo:&#124;</code>`）に修正し 5 列に揃える。
3. **検証**:
   - Python 監査スクリプトで以下すべてが 0 件であることを確認する:
     - `docs/issues/README.md` Section 1 の `Closed` / `closed/` 行: **0 件**
     - `docs/issues/README.md` の重複 Issue ID: **0 件**
     - `docs/issues/README.md` および `docs/ref_r7rs_compliance.md` のリンク切れ・絶対パス: **0 件**
     - `docs/ref_r7rs_compliance.md` の SRFI 実装列プレーンテキスト `(srfi N)`: **0 件**
     - `docs/ref_r7rs_compliance.md` Sections 2.3 / 2.5 の列数不一致（`SRFI 8/26/31/61`, `SRFI 2`, `SRFI 88`）: **0 件**
   - `make test_r7rs_traceability` および `bash .githooks/pre-commit` を実行して PASS を確認する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `docs/issues/README.md` の `## 1. 進行中・未着手 Issue 一覧` に `Closed` / `closed/` 行が **0 件** であり、移設された 35 行すべてが `## 2. 完了・クローズ済み Issue 一覧` に妥当な `YYYY-MM-DD` 完了日・重複 0 件で収録されていること
- [x] `docs/issues/README.md`（#1185 / #1186 修正含む）および `docs/ref_r7rs_compliance.md` において、リンク切れ・絶対パスが **0 件** であること
- [x] `docs/ref_r7rs_compliance.md` の新規 21 SRFI 行すべて（プレーンテキスト 18 行解消）の実装リンクが相対ファイルリンク記法で統一されていること
- [x] `docs/ref_r7rs_compliance.md` の `SRFI 8/26/31/61`・`SRFI 2`・`SRFI 88` の列数ズレが解消されていること
- [x] `make test_r7rs_traceability` および `bash .githooks/pre-commit` が PASS すること

---

## 7. 検証結果 / Verification Results

1. **`docs/issues/README.md` 監査**:
   - Section 1 残留 ID: `1022, 1066, 1220, 1221, 1222, 1223`（`Closed` / `closed/` 行: **0 件**）
   - Section 2 移設確認: **35 行 + #1219 = 36 / 36 件**、`完了日` 形式不正 **0 件**、重複 **0 件**（総数 `801 → 837`、Section 1/2 重複 **0 件**、日付逆転 **0 件**）
   - リンク切れ修正: `#1185`, `#1186` を `closed/1000-1499/` 配下へ修正（リンク切れ **0 件**・絶対パス **0 件**）
2. **`docs/ref_r7rs_compliance.md` 監査**:
   - プレーンテキスト `` `(srfi N)` `` 実装列: **18 → 0 件**（相対ファイルリンク + Issue #1155〜#1172 / #1211 / #1212 / #1214 リンク付与）
   - テーブル列数整合: Sections 2.1（6 列 × 19 行）/ 2.2（6 列 × 15 行）/ 2.3（5 列 × 13 行）/ 2.4（5 列 × 19 行）/ 2.5（5 列 × 33 行）、列数不一致 **0 件**
   - リンク切れ **0 件**・絶対パス **0 件**
3. **ゲート検証**:
   - `make test_r7rs_traceability`: **100% PASS**（`195 .sld` + `84 .scm` + diagnostic tags + `docs/ref_r7rs_compliance.md` coverage）
   - `bash .githooks/pre-commit`: **PASS**
