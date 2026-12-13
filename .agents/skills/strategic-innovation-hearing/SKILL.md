---
name: strategic-innovation-hearing
description: 全 16 大専門エージェントからの専門的聞き取り・現状分析を行い、最優先改善項目を選定。時折「突拍子もない革新的企画 (突然変異的アプローチ)」を戦略的に導入し局所最適を回避しつつ、SM/SA による変更管理 (Change Management) および品質ゲート (verify-quality-gates) を通して開発・マージを推進する標準プロシージャスキル。
---
# strategic-innovation-hearing

本スキルは、**全体管理（PM）** の統括のもと、**企画（STR）**、**設計・実装（SA および SA 指名スペシャリスト）**、**変更管理（SM）**、**品質管理・監査（QA / AUD）** の責任体制を敷き、全 16 専門エージェントからのヒアリング、`polish-issue` 適用、突然変異的革新アイデアの発案、変更影響アセスメント、および `verify-quality-gates` による品質保証を経て開発・マージを行う標準プロシージャです。

---

## 突然変異的企画 (Mutation-driven Wildcard Proposal) 理念

通常の開発サイクルでは漸進的改善に偏りがちとなり、アーキテクチャが局所最適に陥る危険性があります。
本プロシージャでは進化論における **「突然変異 (Mutation)」** の概念を取り入れ、以下を方針とします：

1. **非連続的アイデアの積極的発案**:
   - 定常改善に加えて、処理系理論・最適化・検証領域における抜本的な提案（例: 新規ステージ多相射影、LIR スーパーオプティマイザ拡張、Zero-libc 最適化、自動差分ファジング拡張等）を検討に含める。
2. **革新的提案と厳格な品質管理の両立**:
   - どれほど挑戦的な企画であっても、5 大変更影響アセスメントおよび `verify-quality-gates`（ゼロ Gauche・S式制約・R7RS トレーサビリティ・3段階固定点・テスト通過）をすべてクリアして安全性を担保する。

---

## 4 大品質ゲート ＆ フェーズ別責任体制

```
[Quality Gate 1] 企画・変更影響レビュー (STR / SM / SA / AUD)
       ├── 突然変異的ワイルドカード企画の評価・選択
       └── 5大変更影響アセスメント (ブートストラップ/固定点、IR/ABI/LIR、セキュリティ/Axiom、テスト/回帰、CLI/ドキュメントUX)
       ↓
[Quality Gate 2] アーキテクチャ・データフロー・相対パス設計レビュー (SA / PLC / SWD)
       ↓
[Quality Gate 3] 統合品質検証ゲート (`verify-quality-gates` スキル呼出し)
       ├── ① Zero Gauche ＆ S式静的リント (verify_zero_gauche / lint_sexpr)
       ├── ② R7RS 仕様トレーサビリティ (test_r7rs_traceability)
       ├── ③ Pre-commit ＆ 相対パスガバナンス (絶対パス違反 0 件)
       ├── ④ 3段階ブートストラップ固定点 (stage2 == stage3)
       └── ⑤ ビルド・テスト・統計回帰ゲート (test_fast / test_verify_regression)
       ↓
[Quality Gate 4] AUD 最終適合監査 ＆ PM 統合承認 (AUD / PM)
```

| フェーズ | 主担当エージェント | 役割と主な責務 |
|---|---|---|
| **全体管理** | **PM** (`project-manager`) | プロジェクト統括・WBS 管理・DoD 評価・統合承認 |
| **企画・提案選定** | **STR** (`it-strategist`) | 性能戦略分析・ベンチマーク優先度決定・**「突然変異的アイデア」の発案** |
| **変更管理** | **SM** (`it-service-manager`) + **SA** | **[Quality Gate 1] 5 大観点変更影響アセスメント**（CI・`mk/`・ブートストラップ運用含む） |
| **設計・実装** | **SA** (`systems-architect`) + 指名スペシャリスト | **[Quality Gate 2] Nanopass/LIR/バックエンド/ランタイム詳細設計と実装** |
| **コンパイラ・PEG評価** | **PLC** + **IR** | **PLC** は AST/マクロ/コード生成、**IR** は PEG 文法・類似シンボル診断を評価 |
| **品質検証実行** | **QA** + **AUD** | **[Quality Gate 3] `verify-quality-gates` スキルを呼び出し全ゲートを検証** |
| **最終監査 & 承認** | **AUD** (`systems-auditor`) + **PM** | **[Quality Gate 4] Axiom/トレーサビリティ/固定点の最終監査および統合承認** |

---

## 実行手順 (Instructions)

### Step 1: 全 16 エージェントへの聞き取り ＆ 課題抽出 (Hearing)
- **PM** 統括のもと、全 16 専門エージェント（PM, SEC, SA, QA, DBA, NET, IR, STR, SM, EMB, AUD, DES, EDU, SWD, APS, PLC）から現状課題・改善ニーズ・革新的アイデアを収集する。

### Step 2: 最重要課題の選定 ＆ [Quality Gate 1: 企画・変更影響レビュー]
1. **STR** 主導で最優先項目を選定する。
2. **SM & SA** 主導で 5 大変更影響アセスメントを実施する：
   - **① ブートストラップ・運用影響**: `./bootstrap.sh` 3段階固定点・`mk/` 並列ビルド・CI への影響。
   - **② IR / ABI / データフロー影響**: Nanopass DAG、LIR dialect、`check_scheme_no_diff` への影響。
   - **③ セキュリティ・Axiom 影響**: Self-SAST/DAST、Axiom TCB 検証、CWE 防御への影響。
   - **④ 品質・回帰テスト影響**: R7RS 準拠・C99/Lua/musl ビルド・Welch's t-test 性能ベースラインへの影響。
   - **⑤ 開発者・CLI UX 影響**: 診断表示・エラーメッセージ・`docs/` 可読性への影響。
3. **[Quality Gate 1 審査]**: PM / STR / SA / SM / AUD が結果を承認する。

### Step 3: Issue 起票・`polish-issue` ＆ [Quality Gate 2: 設計レビュー]
1. `create-issue` スキルで Issue を起票し、`docs/issues/README.md` に登録する。
2. `polish-issue` スキルを適用し、対象ファイル・実装方針・ブランチ・DoD を確定する。
3. **[Quality Gate 2 審査]**: SA・SM・指名スペシャリストが設計を承認する。

### Step 4: 実装・[Quality Gate 3: 統合品質検証] ＆ [Quality Gate 4: AUD 最終監査]
1. 機能ブランチで実装を行う。
2. `verify-quality-gates` スキルに従って全品質ゲートを実行し PASS を確認する。
3. AUD が最終監査を実施する。

### Step 5: Issue クローズ ＆ マージ統合
1. Issue のステータスを `Closed` に更新し、`docs/issues/closed/<bucket>/` へ移動して `docs/issues/README.md` を更新する。
2. `git-workflow` スキルに従って Conventional Commit を作成する。
