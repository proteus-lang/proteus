---
ID: 1384
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] proteus mod bundle（決定論的 SBOM / SPDX・依存ハッシュ・ケイパビリティ・Axiom 証跡バンドル出力）＆ マルチモジュール proteus.work ワークスペース対応 (ID: 1384)

## 1. 概要 / Summary
エンタープライズ監査・規制産業・AI エージェント主導の複数 DSL 開発に向けて、`proteus mod` の運用・ガバナンス層を強化する以下の 2 機能を実装する。

1. **`proteus mod bundle`（決定論的サプライチェーン＆形式検証証跡バンドル）**:
   - 全推移的モジュールの `proteus.sum` ハッシュ・SPDX ライセンス一覧・要求 `proteus-abi`・静的算出されたケイパビリティ権限・Self-SAST 0 違反記録・Axiom PCO / 輸出証明書（[Issue #1328](./closed/1000-1499/1328-proof-carrying-abi-attestation-manifest-export.md) 連携）を、決定論的な S 式バンドルおよび標準 **SPDX / CycloneDX JSON SBOM** として一括出力する。
2. **マルチモジュール開発向け `proteus.work`（Go Workspace 相当・純粋 S 式）**:
   - モノレポや複数 DSL モジュールを同時開発する際、個々の `proteus.mod` を汚さずに `(workspace (use "./dsl-core" "./net-client" "./app"))` でローカルモジュール群を横断解決できるようにする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [lib/proteus/contrib/sha256.sld](../../lib/proteus/contrib/sha256.sld)
  - [lib/proteus/contrib/json.sld](../../lib/proteus/contrib/json.sld)
- 前提・連携 Issue:
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./closed/1000-1499/1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1379 (proteus.mod / proteus.sum スキーマ・MVS)](./1379-proteus-mod-manifest-sum-mvs-and-unified-sld-resolver.md)
  - [Issue #1382 (統合ドライバ proteus mod CLI)](./1382-proteus-mod-cli-init-get-tidy-verify-vendor-and-offline.md)
  - [Issue #1383 (モジュールケイパビリティ権限 ＆ Self-SAST ゲート)](./1383-mod-capability-permissions-and-sast-supply-chain-gate.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/driver/mod_bundle.scm`（新規：SBOM / SPDX / CycloneDX・再現性証跡バンドル生成器）
- [ ] `src/core/mod_workspace.scm`（新規：`proteus.work` パーサ＆ワークスペース解決オーバーレイ）
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/compiler/test_mod_bundle_and_workspace.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1384-proteus-mod-bundle-sbom-and-workspace`

> （`polish-issue` フェーズで詳細化予定）

1. `proteus mod bundle --format=sexpr|spdx|cyclonedx -o <path>` を実装し、タイムスタンプ等の非決定要素を排した再現可能な SBOM＋検証証跡バンドル（`proteus mod bundle --verify` でオフライン再検証可能）を出力する。
2. `proteus.work`（親ディレクトリ探索・`PROTEUS_WORK=off` で明示無効化可能）をモジュールリゾルバへ統合し、ワークスペース内モジュール間の即時編集・テストと、出荷時（`PROTEUS_WORK=off`）の厳格ロック検証を両立する。
3. 複数モジュール構成のサンプルで `proteus.work` 開発→`proteus mod bundle` 出力→再現性・改ざん検知テストを実行する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `proteus mod bundle` が S 式・SPDX・CycloneDX 形式で全推移的依存・ライセンス・ケイパビリティ・検証ログを決定論的（2 回実行バイト完全一致）に出力できること
- [ ] `proteus.work` により複数ローカルモジュールを `proteus.mod` 無改変で横断ビルドでき、`PROTEUS_WORK=off` で厳格ロックモードへ切り替えられること
- [ ] 証跡バンドル内のハッシュ 1 バイト改ざんが `--verify` で Fail-Closed 検出されること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
