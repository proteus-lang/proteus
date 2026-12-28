---
ID: 1313
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] Markdown 相対リンク実在・絶対パス禁止チェックの pre-commit 組み込みと DSN-33-42 既存リンク修復 (ID: 1313)

## 1. 概要 / Summary
Issue アーカイブ時の参照リンク更新漏れおよび絶対パス混入をコミット前に Fail-Closed で検出するため、以下を完了した。

1. **高速・ゼロ依存 Markdown リンク監査ツール** [verify_markdown_links.py](../../../../scripts/verify_markdown_links.py)（現役 `86` `.md` ファイルに対し **`0.161s` < `0.2s`**）および単体テスト [test_verify_markdown_links.py](../../../../tests/compiler/test_verify_markdown_links.py)（`7/7 PASS`）を実装。
2. **現役ドキュメントの全 `61` 件のリンク切れを一括修復**（`59` 実リンクを `docs/issues/closed/1000-1499/` または `docs/issues/README.md` の正しい相対パスへ更新、テンプレート 2 箇所へ `<!-- link-audit-ignore -->` を付与）。[DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) L683 の `#1137` リンク切れも解消済み。
3. [Makefile](../../../../Makefile)・[test_compiler.mk](../../../../mk/test_compiler.mk)・[pre-commit](../../../../.githooks/pre-commit)（`--check --staged-closed`）・[ci.yml](../../../../.github/workflows/ci.yml) へ常設統合。

### 変更前後メトリクス（実測）
| 指標 | 変更前 | 変更後 |
| :--- | ---: | ---: |
| 現役 `.md` リンク切れ（`86` ファイル） | `61` | **`0`** |
| 現役 `.md` 禁止絶対パス（コードスパン外） | `0` | **`0`** |
| `scripts/verify_markdown_links.py --check` 実行時間 | — | **`0.161s` (< `0.2s`)** |
| 単体テスト（`test_verify_md_links`） | — | **`7/7 PASS`** |

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [AGENTS.md §5 (Relative Link & Documentation Rules)](../../../../.agents/AGENTS.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1137 (Axiom × AI 自律修復プロトコル統一)](./1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [verify_public_claims.py](../../../../scripts/verify_public_claims.py)

---

## 3. 変更ファイル / Changed Files
- [scripts/verify_markdown_links.py](../../../../scripts/verify_markdown_links.py)（新規）: `--check` / `--staged-closed` / `--include-closed` / `--paths` 対応、CWE-22/59/400/1333 対策、解決キャッシュによる高速監査（`0.161s`）
- [tests/compiler/test_verify_markdown_links.py](../../../../tests/compiler/test_verify_markdown_links.py)（新規）: 正常リンク・リンク切れ・絶対パス・コードブロック除外・無視マーカー・CWE-22 脱出・`--paths` の 7 テスト
- 現役ドキュメント修復（`19` ファイル、`61` 箇所）:
  - `docs/designs/`: `DSN-33-11`, `DSN-33-13`, `DSN-33-14`, `DSN-33-22`, `DSN-33-42`（`#1137`）, `DSN-37`, `DSN-38`
  - `docs/case_studies/`: `CS-03`
  - `docs/guide_testing.md`
  - `docs/issues/`: `1260`, `1262`, `1297`–`1301`
  - `.agents/skills/`: `create-issue/SKILL.md`, `polish-issue/SKILL.md`, `create-issue/resources/template_{bug,feature}.md`
- [Makefile](../../../../Makefile), [mk/test_compiler.mk](../../../../mk/test_compiler.mk), [.githooks/pre-commit](../../../../.githooks/pre-commit), [.github/workflows/ci.yml](../../../../.github/workflows/ci.yml)

---

## 4. セキュリティ対策 / Security Controls
| 脅威 / CWE | 対策（Fail-Closed） |
| :--- | :--- |
| **CWE-22** | `dest.resolve().is_relative_to(repo_root)` でリポジトリ外参照を `MD-CWE-22` として拒否 |
| **CWE-59** | `os.walk(..., followlinks=False)` でシンボリックリンク非追従 |
| **CWE-400** | 単一ファイル `8 MiB` 上限・解決結果キャッシュで `0.161s` 完了 |
| **CWE-1333** | 線形・非バックトラック正規表現＋フェンス／インラインコード事前除外 |

---

## 5. 検証結果 / Verification Results
- `make verify_md_links`: **`[PASS] Markdown link audit passed (86 files, 0 errors, 0.161s).`**
- `make test_verify_md_links`: **`Ran 7 tests — OK`**
- `python3 scripts/verify_markdown_links.py --check --staged-closed`: **PASS**（新規アーカイブ済み `#1313` をステージした状態で検証）
- `ci.yml` YAML 検証: **`ci.yml YAML OK`**
- `bash .githooks/pre-commit`: **全 3 ゲート PASS**
