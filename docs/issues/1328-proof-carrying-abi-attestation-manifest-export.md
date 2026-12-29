---
ID: 1328
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Proof-Carrying ABI マニフェスト（SAST / Axiom PCO 検証証明書同梱輸出 .proteus-attestation.json） (ID: 1328)

## 1. 概要 / Summary
Proteus は Self-SAST ルールエンジンおよび各種セキュリティルールパック（`#1316`〜`#1320`）と Axiom Proof-Carrying Optimization 封印基盤（[Issue #1311](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)）を備えているが、共有ライブラリ（`.so` / `.dylib` / `.dll`）や Wasm モジュールを外部システムへ納品する際、それらの静的検証結果・不変条件・実行上限が機械可読な証跡として成果物に添付されていない。

本 Issue では、`proteus export --emit-attestation` により、輸出関数一覧・適用済み SAST ルールパック結果（0 violation 証明）・Axiom PCO 封印件数（境界チェック / fuel / 非重複）・隔離モデル（スレッドローカルアリーナ / ゼロホスト割付 / fuel 上限）・出力成果物の SHA-256 ダイジェストを含む **`<mod>.proteus-attestation.json`**（およびオフライン検証コマンド）を自動出力し、監査・金融・組込み現場での採用根拠を機械検証可能にする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-14 Zero-Friction FFI & Wasm 輸出工場アーキテクチャ](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1311 (PCO 自動発行↔消費 E2E パイプライン)](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [sast.scm](../../src/core/sast.scm)
  - [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- 関連 Issue:
  - [Issue #1325 (Mode 2 共有ランタイム API ＆ ネイティブ --target=obj 輸出)](./1325-c-host-mode2-shared-runtime-api-and-native-obj-export.md)
  - [Issue #1336 (Wasm Component Model WIT 輸出)](./1336-wasm-component-model-wit-export-target.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] `src/backends/common/export_attestation.scm`（新規：ABI マニフェスト＆検証証跡シリアライザ）
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] [sast.scm](../../src/core/sast.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/backend/test_export_attestation.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1328-proof-carrying-abi-attestation-manifest`

> （`polish-issue` フェーズで詳細化予定）

1. 輸出 ABI スキーマ・SAST 監査サマリー・Axiom `*proof-stats*` / `*proof-seal-cap*` 検証状態・成果物 SHA-256 ハッシュを収める JSON スキーマ（SLSA/in-toto 互換メタデータ構造）を定義する。
2. `proteus export --emit-attestation` で `<out>.proteus-attestation.json` を決定論的（タイムスタンプ非依存・再現ビルド互換）に出力し、SAST 違反や偽造封印（`PROOF-CWE-807`）がある場合は Fail-Closed で証跡生成を拒否する。
3. 成果物バイナリとマニフェストの整合性（ハッシュ一致・エクスポートシンボル一致・ポリシー検証）を検査する CLI サブコマンドまたは検証スクリプトを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `--target=c-lib` / `shared` / `obj` / `wasm-via-c` / `wasm` の各輸出経路で決定論的な `.proteus-attestation.json` が生成されること
- [ ] 改ざんされたバイナリ・SAST 違反ありソース・未認証封印に対して検証が Fail-Closed で失敗すること
- [ ] 同一入力の 2 回ビルドでバイト完全一致の証跡 JSON が生成されること（再現性保証）
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`./bootstrap.sh` がすべて PASS すること
