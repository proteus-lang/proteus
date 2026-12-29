---
ID: 1383
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] モジュール単位の宣言的ケイパビリティ権限（allow pure|fs-read|net|ffi）＆ Self-SAST サプライチェーン監査ゲート（ゼロ postinstall・未許可 syscall/FFI ロード拒否） (ID: 1383)

## 1. 概要 / Summary
既存のパッケージマネージャ（npm / PyPI / Go Modules 等）における最大の脅威は、軽量ユーティリティ等の推移的依存が密かにファイル読取・外部通信・シェル実行を行うサプライチェーン攻撃である。

Proteus はすべてのモジュールが同図像な R7RS `.sld` であり、内蔵の **Self-SAST ルールエンジン＋境界ルールパック（`#1316`〜`#1320`）** を備えているため、他の言語エコシステムにはない **「デフォルト純粋（Zero-Capability）・明示許可制サプライチェーン防壁」** を構造的に実現できる。

本 Issue では以下を実装する。
1. **インストール時スクリプトの完全禁止（ゼロ `postinstall`）**: `proteus mod get` はアーカイブ検証・展開のみを行い、依存モジュール側の任意コードを実行しない。
2. **依存ごとの宣言的ケイパビリティ権限（`proteus.mod`）**:
   - 既定は `(allow pure)`（純粋計算のみ・I/O・ネットワーク・プロセス・FFI・`%raw-syscall`・`eval` 一切禁止）。
   - 必要な権限のみ `(allow fs-read net-connect)` のように明示宣言（推移的依存が親の許可を超えて昇格することも禁止）。
3. **ロード時 / `proteus mod verify` 時 Self-SAST 強制ゲート**: 未許可の `%raw-syscall`・`process-exec`・`define-foreign`・`eval`・ファイル/ソケット操作を含む外部 `.sld` を **`MOD-CAP-001`（CWE-250 / CWE-829）** で Fail-Closed 拒否する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [sast.scm](../../src/core/sast.scm)
  - [Issue #1316 (Declarative SAST Rule Engine)](./closed/1000-1499/1316-declarative-sast-rule-engine-and-external-rule-packs.md)
  - [Issue #1318 (Polyglot FFI / Wasm / Network Boundary SAST Pack)](./closed/1000-1499/1318-polyglot-ffi-wasm-and-network-boundary-sast-rule-pack.md)
- 前提・連携 Issue:
  - [Issue #1379 (proteus.mod / proteus.sum スキーマ・MVS)](./1379-proteus-mod-manifest-sum-mvs-and-unified-sld-resolver.md)
  - [Issue #1382 (統合ドライバ proteus mod CLI)](./1382-proteus-mod-cli-init-get-tidy-verify-vendor-and-offline.md)
  - [Issue #1384 (proteus mod bundle 再現性・SBOM・証跡バンドル)](./1384-proteus-mod-bundle-sbom-attestation-and-workspace.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/core/mod_capability_audit.scm`（新規：モジュールケイパビリティ分類＆静的 SAST 監査器）
- [ ] [sast.scm](../../src/core/sast.scm)
- [ ] [010_library.scm](../../src/frontends/scheme/010_library.scm)
- [ ] [eval.scm](../../lib/core/eval.scm)
- [ ] `tests/compiler/test_mod_capability_supply_chain_gate.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1383-mod-capability-supply-chain-gate`

> （`polish-issue` フェーズで詳細化予定）

1. ケイパビリティ階層（`pure` / `fs-read` / `fs-write` / `net-connect` / `net-listen` / `process` / `ffi` / `raw-syscall` / `dynamic-eval`）と各プリミティブ・標準ライブラリインポートへの対応表を定義する。
2. `proteus mod get` / `verify` および外部 `.sld` ロード時に Self-SAST で依存モジュールの全 `.sld` / `include` ファイルの必要ケイパビリティ集合を静的算出し、`proteus.mod` で付与された上限を超える場合は `MOD-CAP-001`（問題シンボル・ファイル行・不足権限を含む `(diagnostic ...)` S 式）で即座に拒否する。
3. 悪意ある依存（純粋パーサを装い裏で `%raw-syscall` / `process-exec` / `open-output-file` を呼ぶモジュール、および推移的依存経由の権限昇格）を確実に遮断する負例テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `(allow pure)` の外部依存が `%raw-syscall`・`process-exec`・ファイル書込・ソケット・FFI・`eval` を含む場合、`proteus mod verify` およびビルド/実行ロード時の双方で `MOD-CAP-001` により Fail-Closed 拒否されること
- [ ] 推移的依存が直接依存の権限上限をすり抜ける権限昇格試行が確実に遮断されること
- [ ] 明示許可された正当モジュール（例：`net-connect` 許可の HTTP クライアント）は正常にロード・実行できること
- [ ] `make test_self_sast`、`make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
