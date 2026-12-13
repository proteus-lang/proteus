---
name: git-workflow
description: proteus リポジトリにおけるブランチ命名規則、Conventional Commitメッセージ、Issueクローズ標準フローを規定するGit運用スキル。
---
# git-workflow

本スキルは、`proteus` リポジトリにおける Git ブランチの作成、コミットメッセージ、および Issue 完了・クローズ処理の標準化を規定します。

## Instructions

1. **Branch Naming (ブランチ命名規則)**:
   - 全ての実装・修正作業はタスク専用のフィーチャーブランチを作成して行ってください。
   - フォーマット: `<type>/<issue-id>-<lowercase-hyphenated-description>`
   - 利用可能な type:
     - `feat`: 新機能（コンパイラパス、R7RS/SRFI拡張、JIT/VM、C99対応、ベンチマーク機能等）
     - `fix`: コンパイラ・ランタイム・ビルド・テストのバグ修正
     - `docs`: 仕様書・ガイド・設計書・Issue 台帳更新のみ
     - `refactor`: コンパイラ基盤、IR パス、ディレクトリ構成等のリファクタリング
     - `perf`: 実行性能・メモリ・コンパイル速度の最適化
     - `test`: 品質ゲート・テストスイートの追加・更新
   - 例: `feat/1094-port-r7rs-traceability`, `refactor/1093-reorganize-repository-directory-structure`

2. **Commit Message Format (コミットメッセージ)**:
   - Conventional Commits フォーマットを使用してください。
   - フォーマット: `<type>(<optional-scope>): <summary> (ID: <issue-id>)`
   - 例:
     ```
     refactor(repo): reorganize repository directory structure through Phase 3 (ID: 1093)

     - Consolidate compiler, frontends, LIR, backends, and runtime under src/
     - Verify 3-stage self-hosting bootstrap fixed point (stage2 == stage3)
     ```

3. **Issue Completion / Close Workflow (Issueクローズ標準フロー)**:
   1. **ドキュメント整合性検証**: `docs/` 配下の仕様書・設計書と実装コード、および `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` を確認。
   2. **Issue ステータス更新**: `docs/issues/` 配下の該当 Issue ファイルを開き、ヘッダーの `ステータス` を `In Progress` から `Closed` に更新し、`完了日` を追記。
   3. **アーカイブ移動**: `docs/issues/closed/<bucket>/<issue-id>-<title>.md` へ移動（バケット: `0001-0499/`, `0500-0999/`, `1000-1499/`）。
   4. **Issue 台帳更新**: [docs/issues/README.md](../../../docs/issues/README.md) の「完了・クローズ済み Issue 一覧」へ追加（Active テーブルから削除）し、リンクを `closed/<bucket>/<issue-id>-<title>.md` に設定。
