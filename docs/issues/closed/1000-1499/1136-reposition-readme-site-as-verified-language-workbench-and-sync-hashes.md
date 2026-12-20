---
ID: 1136
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] README.md・site/index.html の「検証付き言語ワークベンチ」ポジショニング刷新 ＆ 再現可能検証マニフェスト・ハッシュ自動同期基盤導入 (ID: 1136)

## 1. 概要 / Summary
現在の [`README.md`](../../../README.md) および [`site/index.html`](../../../site/index.html) は「R7RS Scheme & C99 コンパイラスイート」を前面に出して個別バイナリ群を並列列挙しており、ワークベンチとしての核心価値が見えにくい。さらに旧 `bin/proteus-boot` の SHA-256 ハッシュ（`8544465a3b45f1f275fdf8220baf8867a7c2fc458820bf159ed16e5a7a4d3b40`）が [`README.md`](../../../README.md)・[`SECURITY.md`](../../../SECURITY.md)・[`site/index.html`](../../../site/index.html) の 3 箇所に残存しており、現行検証済みシード（`62c460fe45ff426853f5523a101ce67552d84edadd7d338bf865f6153da25f0e`）と乖離していた。

本 Issue では両ドキュメントを `DSN-33-25` に基づく「**検証付きメタコンパイラ＆言語ワークベンチ**」主軸へ刷新し、R7RS・3-Stage・Lua 5.4.7 実績を **Proven Foundation（客観的エビデンス）** セクションへ整理するとともに、ベンチマーク数値・ELF サイズ・SHA-256 ハッシュを再現コマンド付きで自動生成・照合する検証マニフェスト基盤（[`scripts/verify_public_claims.py`](../../../scripts/verify_public_claims.py) + [`benchmarks/VERIFIED_MANIFEST.md`](../../../benchmarks/VERIFIED_MANIFEST.md)）を導入した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-25 §1 / §5.3 (ドキュメント／Web サイト刷新 ＆ 第三者再現可能検証マニフェスト)](../../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#53-ドキュメントweb-サイト刷新--第三者再現可能検証マニフェスト)
  - [DSN-33-41 (継続的性能評価・ベンチマーク基盤)](../../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
  - [MNG-01-document_ledger.md](../../processes/MNG-01-document_ledger.md)
  - 前提完了 Issue:
    - [Issue #1134 (Zero-Gauche Direct Cogen ＆ `(proteus workbench)` 整備)](1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)
    - [Issue #1135 (`examples/dsl/mini_rules/` 30 分 DSL チュートリアル ＆ 統一 `proteus` サブコマンド)](1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [README.md](../../../README.md), [SECURITY.md](../../../SECURITY.md)
- [x] [site/index.html](../../../site/index.html)
- [x] [scripts/verify_public_claims.py](../../../scripts/verify_public_claims.py)（新設）
- [x] [benchmarks/VERIFIED_MANIFEST.md](../../../benchmarks/VERIFIED_MANIFEST.md)（新設）
- [x] [docs/processes/MNG-01-document_ledger.md](../../processes/MNG-01-document_ledger.md)
- [x] [.github/workflows/pages.yml](../../../.github/workflows/pages.yml), [.github/workflows/ci.yml](../../../.github/workflows/ci.yml)
- [x] [Makefile](../../../Makefile), [mk/test_compiler.mk](../../../mk/test_compiler.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes`

### 4.1 `README.md` ＆ `SECURITY.md` ポジショニング刷新
- 冒頭リードコピーを **Verified Meta-Compiler & Language Workbench**（`PEG + Staged Evaluator → Direct Cogen → Nanopass + Axiom → Zero-libc ELF / C99 / Synapse`）へ刷新。
- `examples/dsl/mini_rules/` の 60 秒デモ、統一サブコマンド表 `proteus <run|build|cogen|verify|cc|export>`（個別バイナリ互換維持）、**Proven Foundation** セクションを追加し、`bin/proteus-boot` SHA-256 を同期。

### 4.2 `site/index.html` 刷新
- 既存 UX（日英切替・テーマ切替・タブ・コピー・モバイル）および厳格 CSP（`verify_pages_site.py` 全不変条件）を維持したまま、Hero・4 段ワークベンチパイプライン・実行モードタブ・Proven Foundation・Quick Start（`mini_rules` 60 秒デモ）・Docs カード・フッター SHA-256 を刷新。

### 4.3 検証マニフェスト自動生成・照合基盤
- `scripts/verify_public_claims.py`（`--check` Fail-Closed / `--sync` 自動生成・同期、CWE-22/78/345 防御）と `benchmarks/VERIFIED_MANIFEST.md` を新設。

### 4.4 Makefile・CI・台帳統合
- `Makefile` / `mk/test_compiler.mk` に `verify_public_claims` / `sync_public_claims` を追加。
- `.github/workflows/pages.yml` / `.github/workflows/ci.yml` に `python3 scripts/verify_public_claims.py --check`（および CI 側 `verify_pages_site.py`）を組み込み、`MNG-01-document_ledger.md` §2.5 に `benchmarks/VERIFIED_MANIFEST.md` を登録。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] [`README.md`](../../../README.md) および [`SECURITY.md`](../../../SECURITY.md) が「検証付き言語ワークベンチ」主軸・統一 CLI 表・`mini_rules` 60 秒デモ・Proven Foundation 構成へ刷新され、`bin/proteus-boot` SHA-256 が実物と一致していること。
- [x] [`site/index.html`](../../../site/index.html) が 4 段ワークベンチパイプライン図・Proven Foundation 構成へ刷新され、日英切替・テーマ切替・モバイル表示・厳格 CSP が維持されていること。
- [x] [`scripts/verify_public_claims.py`](../../../scripts/verify_public_claims.py) および [`benchmarks/VERIFIED_MANIFEST.md`](../../../benchmarks/VERIFIED_MANIFEST.md) が新設され、`python3 scripts/verify_public_claims.py --check` が終了コード `0` で PASS すること（`README.md`, `SECURITY.md`, `site/index.html`, `VERIFIED_MANIFEST.md` 間でハッシュ `62c460fe45ff426853f5523a101ce67552d84edadd7d338bf865f6153da25f0e` 完全一致）。
- [x] `python3 scripts/verify_pages_site.py` が PASS（2 HTML files, 6 required assets）し、ローカル HTTP 配信スモークテスト（`/`, `/styles.css`, `/app.js`, `/favicon.svg`, `/404.html` → HTTP 200）が PASS すること。
- [x] [Makefile](../../../Makefile), [mk/test_compiler.mk](../../../mk/test_compiler.mk), [.github/workflows/pages.yml](../../../.github/workflows/pages.yml), [.github/workflows/ci.yml](../../../.github/workflows/ci.yml), [MNG-01-document_ledger.md](../../processes/MNG-01-document_ledger.md) が同期更新されていること。
- [x] リンク切れ・絶対パス混入が 0 件であり、`make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`（523 ファイル, 27/27, 168 `.sld` + 67 `.scm`）および `bash .githooks/pre-commit` を PASS すること。
