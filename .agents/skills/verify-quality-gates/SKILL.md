---
name: verify-quality-gates
description: Proteus コンパイラ・ランタイム・自己ホスティング全体の品質管理ゲート (Quality Gates) を一括自動検証するプロシージャスキル。ゼロ Gauche 依存、S式リント、R7RS トレーサビリティ、3段階ブートストラップ不動点一致、相対パス・残留記述チェック、および回帰テスト群の 100% PASS を保証する。
---
# verify-quality-gates

本スキルは、`proteus` リポジトリにおける最高水準のコンパイラ正当性・安全性・再現性を担保するため、変更完了時およびコミット・マージ前に必ず実行し全合格（100% PASS）を検証する統合品質管理ゲートプロシージャです。

---

## 統合品質管理ゲート一覧 (Proteus 5 Quality Gates)

```
[Quality Gate 1] Zero Gauche ＆ S式静的リントゲート
       ├── make verify_zero_gauche lint_sexpr test_lint_sexpr
       └── コンパイラ・LIR・バックエンドソースの自己ホスティング制約適合・括弧均衡・単体テスト PASS
       ↓
[Quality Gate 2] R7RS 仕様トレーサビリティ ＆ 診断タグゲート
       ├── make test_r7rs_traceability
       └── lib/**/*.sld・lib/core/*.scm・フロントエンド [R7RS §...] タグ・docs/ref_r7rs_compliance.md 全 PASS
       ↓
[Quality Gate 3] Pre-Commit ＆ 相対パスガバナンスゲート
       ├── bash .githooks/pre-commit
       └── docs/・benchmarks/・.agents/ 内 Markdown の絶対パス参照 0 件 ＆ 残留記述 0 件
       ↓
[Quality Gate 4] 3段階セルフホスティング固定点検証ゲート
       ├── ./bootstrap.sh
       └── stage2 == stage3 ビット完全一致固定点検証（SHA-256 一致）
       ↓
[Quality Gate 5] ビルド・コアテスト・ベンチマーク回帰検証ゲート
       ├── make -j4 jit cng vm
       ├── make test_fast (または変更領域の make test_*)
       └── make test_verify_regression (Welch's t-test 統計回帰単体テスト)
```

---

## 実行・検証手順 (Instructions)

### Gate 1: Zero Gauche ＆ S式静的リント
- **実行コマンド**: `make verify_zero_gauche lint_sexpr test_lint_sexpr`
- **判定基準**: 予期しない Gauche 依存 0 件、S式構文制約違反 0 件、リント単体テスト全 PASS。

### Gate 2: R7RS トレーサビリティ
- **実行コマンド**: `make test_r7rs_traceability`
- **判定基準**: 4 監査項目（`.sld` ヘッダ、`lib/core/*.scm` セクション表記、診断タグ、`docs/ref_r7rs_compliance.md`）が 100% PASS。

### Gate 3: Pre-Commit ＆ 相対パスガバナンス
- **実行コマンド**: `bash .githooks/pre-commit`
- **判定基準**: Exit Code 0、および Markdown 内絶対パスリンク（`/root/...`, `/workspace/...`, `file:///`）0 件。

### Gate 4: 3段階セルフホスティング固定点検証
- **実行コマンド**: `./bootstrap.sh`（または変更対象に応じた `--modular` 等）
- **判定基準**: Stage 2 と Stage 3 のアセンブリ／バイナリ差分ゼロ（完全固定点到達）。

### Gate 5: ビルド・テスト・統計回帰検証
- **実行コマンド**: `make -j4 jit cng vm && make test_fast && make test_verify_regression`
- **判定基準**: バイナリビルド成功、関連テストスイートおよびベンチマーク統計回帰テスト全 PASS。

---

## 検証結果出力ルール

全対象ゲートの実測コマンド出力を確認し、すべての判定が PASS の場合のみ Issue クローズ（`docs/issues/closed/<bucket>/`）・コミットへ移行します。
