---
ID: 1136
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] README.md・site/index.html の「検証付き言語ワークベンチ」ポジショニング刷新 ＆ 再現可能検証マニフェスト・ハッシュ自動同期基盤導入 (ID: 1136)

## 1. 概要 / Summary
現在の [`README.md`](../../README.md) および [`site/index.html`](../../site/index.html) は「R7RS Scheme & C99 コンパイラスイート」を前面に出して 7 バイナリを並列列挙しており、ワークベンチとしての核心価値が見えにくく、さらに `README.md` に旧 `bin/proteus-boot` の SHA-256 ハッシュが残存している。本 Issue では両ドキュメントを `DSN-33-25` に基づく「検証付きメタコンパイラ＆言語ワークベンチ」主軸へ刷新し、R7RS・3-Stage・Lua 5.4.7 実績を Proven Foundation（客観的エビデンス）セクションへ整理するとともに、ベンチマーク数値・ELF サイズ・SHA-256 ハッシュを再現コマンド付きで自動生成・照合する検証マニフェスト基盤を導入する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-25 §1 / §5.3 (ドキュメント／Web サイト刷新 ＆ 第三者再現可能検証マニフェスト)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#53-ドキュメントweb-サイト刷新--第三者再現可能検証マニフェスト)
  - [DSN-33-41 (継続的性能評価・ベンチマーク基盤)](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
  - [MNG-01-document_ledger.md](../processes/MNG-01-document_ledger.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [README.md](../../README.md)
- [ ] [site/index.html](../../site/index.html), [site/styles.css](../../site/styles.css), [site/app.js](../../site/app.js)
- [ ] `scripts/verify_public_claims.py`（または `.scm`、新設）
- [ ] `benchmarks/VERIFIED_MANIFEST.md`（新設）
- [ ] [docs/benchmarks/](../benchmarks/), [Makefile](../../Makefile)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes`

1. （`polish-issue` にて `README.md` / `site/index.html` 改訂構成、`verify_public_claims` 検証項目、CI 連携、DoD を確定する）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `README.md` および `site/index.html` が「検証付き言語ワークベンチ」主軸・4 段ワークベンチパイプライン図・Proven Foundation 構成へ刷新されていること（日英切替・モバイル表示維持）。
- [ ] `README.md` の `proteus-boot` SHA-256 等を含む全公開数値・ハッシュが自動検証スクリプトと一致し、`benchmarks/VERIFIED_MANIFEST.md` に再現手順付きで記録されていること。
- [ ] リンク切れ・絶対パス混入 0 件および既存ページ検証・プリコミットゲートを PASS すること。
