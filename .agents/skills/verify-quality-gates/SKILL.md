---
name: verify-quality-gates
description: Proteus コンパイラ・ランタイム・自己ホスティング全体の品質管理ゲート (Quality Gates) を並列・重複ゼロで一括自動検証するプロシージャスキル。ゼロ Gauche 依存、S式リント、R7RS トレーサビリティ、3段階ブートストラップ不動点一致、相対パス・残留記述チェック、および回帰テスト群の 100% PASS を保証する。
---
# verify-quality-gates

本スキルは、`proteus` リポジトリにおける最高水準のコンパイラ正当性・安全性・再現性を担保するため、変更完了時およびコミット・マージ前に必ず実行し全合格（100% PASS）を検証する統合品質管理ゲートプロシージャです。

同一静的ゲートの重複実行を避け、**`pre-commit`（静的＋ドキュメント＋残留一括並列）→ `SKIP_STATIC_GATES=1 make test_fast`（差分＋機能回帰一括並列）→ `make test_verify_regression`** の重複ゼロ構成で実行します。

---

## 開発イテレーション時の高速化ルール

1. **段階的ブートストラップ（Staged Bootstrap）**:
   - 実装・試行錯誤中は `./bootstrap.sh --quick --skip-stage0`＋対象バイナリ単体ビルド（例: `make -j4 vm`）のみを実行する（`bin/proteus-boot` は上書きせず `build/proteus-modular` を更新）。
   - フル 3-Stage `./bootstrap.sh`＋`make -j4 jit cng vm` は実装確定後の最終確認 **1 回** に限定する。
   - `tests/`・`docs/` のみ変更時は再ブートストラップ（Gate 4）をスキップできる。
2. **非同期オーバーラップ（Async Overlap）**:
   - `./bootstrap.sh` や重量テスト（`test_backend_5way_diff`, `test_fast` 等）はバックグラウンド実行し、完了待ちの間にテスト作成・性能スクリプト実装・Issue 更新を並行実施する。
3. **1 コマンド並列バンドル**:
   - 独立テストスイートは 1 ターンに 1 コマンドずつ直列実行せず、`make -j$(nproc)` または並列サブシェルに束ねて実行する。

---

## 統合品質管理ゲート一覧 (Proteus 5 Quality Gates — 重複ゼロ並列版)

```
[Quality Gate 1–3] 統合 Pre-Commit ゲート（並列・重複ゼロ）
       ├── bash .githooks/pre-commit
       ├── 1/3 (-j): verify_zero_gauche / lint_sexpr / test_lint_sexpr /
       │             verify_module_headers / test_verify_module_headers /
       │             test_r7rs_traceability / verify_wasm_stubs_parity
       ├── 2/3 (parallel): verify_public_claims / verify_markdown_links / verify_pages_site
       └── 3/3: residual ulisp check
       ↓
[Quality Gate 4] 3段階セルフホスティング固定点検証ゲート（コンパイラ／ランタイム変更時必須）
       ├── ./bootstrap.sh
       └── stage2 == stage3 ビット完全一致固定点検証（SHA-256 一致）
       ↓
[Quality Gate 5] ビルド・コア回帰（重複静的ゲート除外）・統計回帰ゲート
       ├── make -j4 jit cng vm
       ├── SKIP_STATIC_GATES=1 make test_fast  (check_scheme_no_diff + Tier 2/3 並列)
       └── make test_verify_regression         (Welch's t-test 統計回帰単体テスト)
```

---

## 実行・検証手順 (Instructions)

### Gate 1–3: Pre-Commit 統合静的・ドキュメント・残留チェック（並列）
- **実行コマンド**: `bash .githooks/pre-commit`
- **補足**: `PRECOMMIT_JOBS` で並列度を指定可能（既定は `min(nproc, 4)`、`[1, 16]` クランプ）。
- **判定基準**: Exit Code 0（Zero Gauche、S式リント、モジュールヘッダ、R7RS トレーサビリティ、Wasm スタブ整合、公開主張・Markdown 相対パス・Pages 検証、残留 `ulisp` 0 件）。

### Gate 4: 3段階セルフホスティング固定点検証
- **実行コマンド**: `./bootstrap.sh`（`tests/`・`docs/` のみ変更時はスキップ可）
- **判定基準**: Stage 2 と Stage 3 のアセンブリ／オブジェクト／バイナリ差分ゼロ（完全固定点到達）。
- **備考**: `bin/proteus-boot` を更新した場合は `python3 scripts/verify_public_claims.py --sync` 後に再度 `bash .githooks/pre-commit` を通す。

### Gate 5: ビルド・並列コアテスト・統計回帰検証
- **実行コマンド**:
  - `make -j4 jit cng vm && SKIP_STATIC_GATES=1 make test_fast && make test_verify_regression`
  - 変更領域の追加スイート（例: `make -j4 test_backend_5way_diff test_srfi151` 等）も同時に並列実行する。
- **備考**:
  - 既定の `make test_fast`（`SKIP_STATIC_GATES=0`）は静的ゲート（`lint_sexpr` 含む）も並列実行するため単体実行でも完全カバレッジを持つ。
  - Scheme コード生成に意図的な変更がある開発中・コミット前は `ALLOW_SCHEME_CODEGEN_DIFF=1 SKIP_STATIC_GATES=1 make test_fast` を使い、コミット後に `make check_scheme_no_diff` の `0 diff` を確認する。
- **判定基準**: 全バイナリビルド成功、関連テストスイート・`test_fast`・`test_verify_regression` 全 PASS。

---

## 検証結果出力ルール

全対象ゲートの実測コマンド出力を確認し、すべての判定が PASS の場合のみ Issue クローズ（`docs/issues/closed/<bucket>/`）・コミットへ移行します。
