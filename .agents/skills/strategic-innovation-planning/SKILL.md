---
name: strategic-innovation-planning
description: 全 16 大専門エージェントの多角的審議を軸に、Proteus コンパイラ・ランタイムの大型改善計画を策定・検証・完遂する標準プランニング＆品質ゲート統合プロシージャスキル。
---

# strategic-innovation-planning

本スキルは、**全体管理（PM）** の統括のもと、全 16 大専門エージェントによる多角的審議、5 大変更影響アセスメント (Quality Gate 1)、詳細アーキテクチャ・相対パス設計 (Quality Gate 2)、統合自動検証スキル `verify-quality-gates` によるアサート (Quality Gate 3)、およびシステム監査人 (AUD) の最終適合判定 (Quality Gate 4) を経て、**Proteus の大型拡張・リファクタリング計画を策定・実装・検証完遂する** 標準プロシージャスキルです。

---

## 4 大品質ゲート ＆ 16 大エージェント審議体制 (Quality Gates & Architecture)

```
[Quality Gate 1] 企画・変更影響アセスメント (STR / SM / SA / AUD)
       ├── 16エージェントヒアリング ＆ 重点課題・革新案の採択
       └── 5大変更影響アセスメント (ブートストラップ、IR/ABI、セキュリティ、テスト/性能回帰、UX)
       ↓
[Quality Gate 2] 多段階設計・パス・相対リンクガバナンスレビュー (SA / PLC / SWD / APS)
       ↓
[Quality Gate 3] 統合品質検証ゲート (`verify-quality-gates` スキル適用)
       ├── ① Zero Gauche ＆ S式静的リント (verify_zero_gauche / lint_sexpr)
       ├── ② R7RS 仕様トレーサビリティ (test_r7rs_traceability)
       ├── ③ Pre-commit ＆ 相対パスガバナンス (絶対パス違反 0 件)
       ├── ④ 3段階セルフホスティング固定点検証 (stage2 == stage3)
       └── ⑤ ビルド・テスト・統計回帰ゲート (test_fast / test_verify_regression)
       ↓
[Quality Gate 4] AUD 最終適合監査 ＆ PM マージ統合承認 (AUD / PM)
```

| ID | エージェント名称 | 専門領域と審議ロール |
|:---:|---|---|
| **PM** | `project-manager` | プロジェクト統括・WBS・QCD・DoD 評価・マージ統合承認 |
| **SEC** | `information-security-specialist` | Self-SAST/DAST・Axiom セキュリティ・CWE 防御設計 |
| **SA** | `systems-architect` | Nanopass DAG・パイプライン全体構造・データフロー設計 |
| **QA** | `software-quality-assurance-specialist` | 品質目標・テスト網羅・統合検証ゲート実行 `[Quality Gate 3]` |
| **DBA** | `database-specialist` | SBI メタデータ・`.ubc`/`.ucng` 永続化キャッシュ・ベンチ記録管理 |
| **NET** | `network-specialist` | Synapse 並行ランタイム・非同期 I/O (`io_uring` / `kqueue`)・OSAL |
| **IR** | `it-specialist-information-retrieval` | PEG パーサジェネレータ・文法ファジング・類似シンボル診断支援 |
| **STR** | `it-strategist` | 性能戦略・Lua/Scheme ベンチベースライン・最適化優先度策定 |
| **SM** | `it-service-manager` | CI パイプライン・`mk/` 並列ビルド・3段階ブートストラップ運用 `[Quality Gate 1]` |
| **EMB** | `embedded-systems-specialist` | Zero-libc フリースタンディング実行・AArch64・低フットプリント GC |
| **AUD** | `systems-auditor` | R7RS トレーサビリティ・Axiom TCB・固定点最終監査 `[Quality Gate 4]` |
| **DES** | `ui-ux-designer` | CLI UX・診断メッセージ視認性・ドキュメント構成 |
| **EDU** | `education-specialist` | ITSS 用語統一・仕様書可読性・エージェント間知識伝達 |
| **SWD** | `software-development` | LIR・各ターゲットバックエンド・VM/JIT/ランタイム実装 |
| **APS** | `application-specialist` | Direct Cogen・言語ワークベンチ・CLI ドライバ・ゲスト DSL |
| **PLC** | `it-specialist-programming-languages-compilers` | AST・衛生的マクロ・AOT/JIT コード生成・セルフホスティング |

---

## 実行手順 (Execution Instructions)

### Step 1: 全 16 エージェント多角的要件聴取 ＆ 最優良施策選定
1. 16 大専門エージェントの視点から、現在のボトルネック（コンパイル速度、実行性能、R7RS/C99 カバレッジ、技術的負債）を抽出する。
2. プロジェクト価値に直結する重点施策を選定する。

### Step 2: [Quality Gate 1: 企画・5 大変更影響アセスメント]
1. **SM & SA** 主導で以下の 5 観点を評価する：
   - **① ビルド・ブートストラップ運用**: `./bootstrap.sh` 所要時間・メモリ・固定点一致への影響。
   - **② IR・ABI・データ構造**: S-式/LIR スキーマ、SBI/.ubc/.ucng キャッシュ互換性への影響。
   - **③ セキュリティ・安全性**: Self-SAST/DAST・Axiom TCB・CWE ガードへの影響。
   - **④ 品質・性能回帰**: `make test_*` 群および `benchmarks/verify_regression.scm` ベースラインへの影響。
   - **⑤ 開発者体験・ドキュメント**: CLI オプション一貫性および `docs/` 相対リンク整合性への影響。

### Step 3: Issue 起票・`polish-issue` ＆ [Quality Gate 2: 設計レビュー]
1. `create-issue` スキルで Issue ファイルを作成し、`docs/issues/README.md` に登録する。
2. `polish-issue` スキルで対象ファイル・ブランチ名・実装ステップ・DoD を明確化する。

### Step 4: 実装 ＆ [Quality Gate 3: 統合品質検証] ＆ [Quality Gate 4: AUD 監査]
1. 設計に従いコード・テスト・ドキュメントを更新する。
2. `verify-quality-gates` スキルを実行し、必要な全品質ゲートで 100% PASS を確認する。
3. AUD が DoD 達成とトレーサビリティを監査し最終適合判定を行う。

### Step 5: Issue クローズ ＆ コミット統合
1. Issue のステータスを `Closed` に更新し、`docs/issues/closed/<bucket>/` へ移動する。
2. `docs/issues/README.md` の完了台帳を更新する。
3. `git-workflow` スキルに従い Conventional Commit（`(ID: <issue-id>)`）を作成する。
