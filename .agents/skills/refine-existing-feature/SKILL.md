---
name: refine-existing-feature
description: Proteus の Nanopass 最適化パス、LIR、x86-64/AArch64/C バックエンド、JIT/VM/CNG 実行系、Synapse 並行ランタイム、およびベンチマーク検証基盤の完成度・堅牢性・性能を継続的に研ぎ澄ます標準改善プロシージャスキル。
---
# refine-existing-feature

本スキルは、**「Proteus のコアサブシステム（フロントエンド・Nanopass パス・LIR・各バックエンド・JIT/VM/CNG・Synapse 並行基盤・Axiom 検証器・ベンチマーク群）のコード品質・性能・耐障害性を極限まで研ぎ澄ます」** ための標準改善プロシージャスキルです。

全 16 大専門エージェント（特に PM, SA, PLC, SWD, QA, SEC, STR）の協調のもと、ボトルネック・技術的負債・再現性リスクを排除します。

---

## 改善対象 5 大ピラー (5 Pillars of Proteus Refinement)

```
[Pillar 1] セルフホスティング最適化 ＆ Nanopass / LIR 精緻化 (PLC / SA)
       ├── src/core/・src/frontends/・src/lir/ の冗長計算排除・静的型特化・SSA 品質向上
       └── check_scheme_no_diff（Scheme コード生成不変条件）および ./bootstrap.sh 固定点維持
       ↓
[Pillar 2] バックエンドコード生成 ＆ AOT/JIT/VM 性能向上 (SWD / STR / EMB)
       ├── src/backends/{x86_64,aarch64,c}/・src/jit/・src/vm/ の命令選択・レジスタ割当最適化
       └── Welch's t-test による統計的性能評価 (benchmarks/verify_regression.scm)
       ↓
[Pillar 3] セキュリティ・安全性・決定性検証 (SEC / AUD)
       ├── src/axiom/・Self-SAST/DAST・CWE 防御ガード（CWE-22/369/400 等）の強化
       └── ビット同一決定性・境界チェック・サンドボックス制約の厳守
       ↓
[Pillar 4] テスト高速化 ＆ ツールチェーン自己完結化 (SM / QA)
       ├── tests/ ドメイン別スイートの網羅性・並列安全性向上
       └── 外部レガシー依存（旧 python3 -m ilisp 等）の bin/proteus* / gosh への置換
       ↓
[Pillar 5] 統合品質検証ゲート (`verify-quality-gates`) による 100% PASS アサート
```

---

## 実行手順 (Execution Instructions)

### Step 1: ボトルネック・課題特定
1. 改善対象サブシステム（例: `src/jit/`, `src/lir/`, `src/backends/`, `benchmarks/`, `tests/`）を特定し、現状ベンチマーク・テスト・静的解析結果を取得する。
2. コンパイル時間・実行レイテンシ・バイナリサイズ・自己ホスティング制約違反の有無を評価する。

### Step 2: Issue 起票 ＆ 精緻化
1. `.agents/skills/create-issue/SKILL.md` に従い `docs/issues/` 配下に Issue を起票し、`docs/issues/README.md` へ登録する。
2. `.agents/skills/polish-issue/SKILL.md` で対象ファイル・実装方針・ブランチ名・DoD を具体化する。

### Step 3: 実装・リファクタリング
1. `docs/issues/` の設計に基づき実装を行う。コンパイラソース変更時は `scripts/lint_sexpr.scm` (`make lint_sexpr`) の制約（二項 `+`/`*`、一級 `car`/`cdr` 回避等）を遵守する。
2. ベンチマーク・テスト変更時は生成物を `build/` 配下へ出力し、リポジトリルートや `outputs/` を作らない。

### Step 4: 品質ゲート一括検証 (`verify-quality-gates`)
1. `.agents/skills/verify-quality-gates/SKILL.md` に従い `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`・`bash .githooks/pre-commit`・関連 `make test_*`・必要に応じ `./bootstrap.sh` を実行し 100% PASS を確認する。

### Step 5: Issue クローズ ＆ コミット
1. Issue のステータスを `Closed` に更新して `docs/issues/closed/<bucket>/` へ移動し、`docs/issues/README.md` を更新する。
2. `.agents/skills/git-workflow/SKILL.md` に従い Conventional Commit（`(ID: <issue-id>)`）を作成する。
