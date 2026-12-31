---
ID: 1419
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] bootstrap.sh ＆ Makefile / mk/*.mk の純粋 Scheme ビルドオーケストレータ化（脱 make / bash 検討・段階移行） (ID: 1419)

## 1. 概要 / Summary
現在のビルド・3 段階ブートストラップ・テスト実行は、`Makefile` + `mk/*.mk`（計約 5,821 行）、`bootstrap.sh`（926 行）、および `.githooks/pre-commit`（93 行）の Shell / GNU Make に依存している。

`(proteus process)` の並列プロセス実行（`process-run-parallel`）と既存の Scheme AOT ツール群を基盤に、依存グラフ解決・増分キャッシュ・並列ビルド・3 段階不動点検証・品質ゲートを純粋 Scheme で駆動するビルドオーケストレータ（例: `proteus build` / `tools/build.scm`）を設計・段階導入し、将来的な脱 `make` / `bash` を目指す。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1412](./closed/1000-1499/1412-port-gen-stdlib-bundle-to-pure-scheme-aot.md)（`gen_stdlib_bundle.py` Scheme 化）
  - [Issue #1413](./closed/1000-1499/1413-port-remaining-verify-and-gen-python-scripts-to-scheme-aot.md)（`scripts/*.py` 残り 7 本 Scheme 化）
  - [Issue #1414](./closed/1000-1499/1414-default-builtin-as-ld-and-self-hosted-elf-strip-ar.md)（内蔵 `--as`/`--ld` 既定化・自前 `strip`/`ar`）
  - [lib/proteus/process.sld](../../lib/proteus/process.sld)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [Makefile](../../Makefile)
- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/bootstrap.mk](../../mk/bootstrap.mk)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)
- [ ] [mk/test_runtime.mk](../../mk/test_runtime.mk)
- [ ] [mk/test_c99.mk](../../mk/test_c99.mk)
- [ ] [mk/test_suites.mk](../../mk/test_suites.mk)
- [ ] [mk/bench.mk](../../mk/bench.mk)
- [ ] [bootstrap.sh](../../bootstrap.sh)
- [ ] [.githooks/pre-commit](../../.githooks/pre-commit)
- [ ] [lib/proteus/process.sld](../../lib/proteus/process.sld)
- （新規作成予定: `tools/build.scm` 等、`/polish-issue` にて決定）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1419-pure-scheme-build-orchestrator-replacing-makefile-and-bootstrap-sh`

1. （`/polish-issue` にて S 式マニフェスト形式・DAG 並列スケジューラ・コンテンツハッシュ／mtime 増分判定・CWE-78 シェルインジェクション排除・既存 `Makefile` との互換移行戦略を詳細設計する。）
2. **Phase 1**: `bootstrap.sh`（3 段階ブートストラップ・不動点 SHA-256 検証）および `.githooks/pre-commit` 相当を純粋 Scheme オーケストレータへ移植し、既存 `bootstrap.sh` とビット完全一致（`stage2 == stage3`）を検証する。
3. **Phase 2 以降**: `mk/sources.mk` / `mk/build.mk` / `mk/test_*.mk` の宣言的ターゲット定義を順次統合し、既存 `Makefile` は薄い互換ラッパとして段階移行する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Phase 1 において、純粋 Scheme オーケストレータ単体で 3 段階ブートストラップ（`stage2 == stage3` ビット完全一致）および `pre-commit` 相当ゲートが PASS すること
- [ ] シェル経由（`sh -c`）のコマンド連結を使わず `(process-exec (list ...))` / `process-run-parallel` のみで動作すること（CWE-78 防御）
- [ ] 既存 `Makefile` / `bootstrap.sh` の挙動と後方互換・性能パリティが維持されていること
- [ ] `make lint_sexpr`、`make verify_zero_gauche`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）がすべて PASS すること
