# Issue #1112: GitHub Pages (`site/`) の公開コマンド実機検証・複数エージェントレビューによる表現改善・モバイルバッジ表示崩れ修正

- **ID**: 1112
- **ステータス**: Closed
- **タイプ**: Fix / Documentation / UI-UX
- **担当**: UI/UX Designer / Education Specialist / IT Specialist (PLC) / Application Specialist / Project Manager
- **対象ファイル**:
  - `site/index.html`
  - `site/404.html`
  - `site/styles.css`
  - `site/app.js`
- **ブランチ**: `develop`

## 1. 背景と目的

1. **公開コマンド・ドキュメントリンクの不具合解消**:
   - `site/index.html` に掲載されていた `./bin/proteus tests/r7rs/test_r7rs_01_base.scm`、`./bin/proteus-cng --pure-aot -o fib_aot benchmarks/scheme/fib.scm && ./fib_aot`、`./bin/proteus-cng -o app.c app.scm && gcc -O2 app.c -o app`、`./bin/proteus-vm tests/r7rs/test_r7rs_01_base.scm`、`make test_r7rs` が存在しないパス／未対応オプション／未定義ターゲットにより動作しない問題を実機検証の上で修正する。
   - 存在しない `docs/SPECIFICATION.md`・`docs/BENCHMARK_REPORT.md` への外部リンクを、実在する `docs/README.md`・`docs/ref_benchmarks.md` へ修正する。
2. **複数エージェントによる全体レビューと表現・技術的正確性の刷新**:
   - UI/UX Designer、Education Specialist、IT Specialist (PLC)、Application Specialist の 4 専門家レビューに基づき、「自己ホスティング」→「セルフホスティング」等の自然な日本語・英語表現統一、および VM 方式（スタックベース）・GC 方式（Cheney 2-Space コピー GC）・JIT 対応アーキテクチャ（x86-64）・Axiom 形式検証カーネル等の技術的正確性を改善する。
3. **モバイル表示時の「MIT · R7RS-small」バッジ崩れ修正**:
   - `.brand-badge` に `white-space: nowrap; flex-shrink: 0;` を適用し、狭幅モバイルでのヘッダー折り返しレイアウトおよびタブレット幅での `.main-nav` 競合を解消し、あわせて WCAG 2.1 AA コントラストとレスポンシブ表示を改善する。

## 2. 実装計画

1. `site/index.html` の公開コマンド、タブ構成、ドキュメントリンク、表現、アクセシビリティ属性を全面改訂する。
2. `site/404.html` にスキップリンクを追加し、トグルボタンのアクセシビリティ属性および英文表現を整える。
3. `site/styles.css` で `.brand-badge` のモバイル／タブレット表示崩れ修正、タブ／ベンチマークバーのモバイル最適化、WCAG AA コントラスト改善、未使用クラス整理を行う。
4. `site/app.js` で日英トグル／テーマトグルのローカライズ・`aria-label` 同期およびクリップボードフォールバックタイマーを改善する。

## 3. 完了条件 (Definition of Done)

- [x] `site/` に公開するすべての実行コマンドを実機検証し、正常動作を確認すること (`./bin/proteus -p ...` PASS, `./bin/proteus-boot --target-elf ...` 832040, `./bin/proteus-boot --target=c ...` 42, `make -n proteus-cc compile_musl compile_lua test_lua_e2e` OK, `./bin/proteus-vm -p ...` PASS)
- [x] `make verify_pages` PASS (2 HTML files, 6 required assets)
- [x] `make test_r7rs_jit_cng` PASS (923/923 × 4 engines + Issue #1063 regression 4/4)
- [x] `make verify_zero_gauche` & `make lint_sexpr` PASS (393 files)
- [x] `docs/issues/closed/1000-1499/` への移動および `docs/issues/README.md` 更新
