---
ID: 1459
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] ./bootstrap.sh --no-overwrite-seed 導入による検証ビルドとシード更新／VERIFIED_MANIFEST.md 同期の分離運用 (ID: 1459)

## 1. 概要 / Summary
現行の [bootstrap.sh](../../bootstrap.sh) は実行のたびに追跡対象ファイル `bin/proteus-boot` を上書きするため、検証のみの実行や Issue ごとのコミット後に未ステージ差分が残りやすく、また `verify_public_claims` 用に `README.md` / `SECURITY.md` / `benchmarks/VERIFIED_MANIFEST.md` / `site/index.html` の SHA-256 を手動同期する運用負荷がある。

本 Issue では、`./bootstrap.sh --no-overwrite-seed`（または明示的な `--update-seed`＋`make sync_public_claims` 一括更新）を導入し、「検証用ブートストラップ」と「シード更新コミット」を安全に分離できるようにする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [bootstrap.sh](../../bootstrap.sh)
  - [verify_public_claims.scm](../../scripts/verify_public_claims.scm)
  - [VERIFIED_MANIFEST.md](../../benchmarks/VERIFIED_MANIFEST.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [bootstrap.sh](../../bootstrap.sh)
- [ ] [Makefile](../../Makefile)
- [ ] [bootstrap.mk](../../mk/bootstrap.mk)
- [ ] `docs/`（運用手順ドキュメント）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1459-bootstrap-seed-update-separation`

1. <!-- polish-issue フェーズで具体化 -->

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] <!-- polish-issue フェーズで具体化 -->
