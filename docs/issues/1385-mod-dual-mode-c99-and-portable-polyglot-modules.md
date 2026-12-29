---
ID: 1385
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Dual-Mode（C99 ネイティブ＋Pure Scheme ポータブル）モジュールの proteus.mod 統合 ＆ C99 SAST 検証付き Polyglot 依存ビルド (ID: 1385)

## 1. 概要 / Summary
Proteus はすでに [Issue #1305](./closed/1000-1499/1305-dual-mode-sld-facade-codegen-and-lz4-json-rollout.md) により、単一ライブラリが「ネイティブ高速 C99 FFI 実装」と「Wasm32 / インタプリタ / 他 R7RS 処理系向け Pure Scheme ポータブル実装」を `cond-expand (proteus-native-ffi)` で切り替える **Dual-Mode `.sld` 工場**（[sha256.sld](../../lib/proteus/contrib/sha256.sld), [lz4.sld](../../lib/proteus/contrib/lz4.sld), [json.sld](../../lib/proteus/contrib/json.sld)）を確立している。

しかし、`proteus.mod` を通じて外部モジュールが C99 ソース同梱の Dual-Mode ライブラリ（例：圧縮・暗号・パーサの C99 実装＋Pure Scheme フォールバック）を安全に配布・ビルド・Wasm 移植する仕様はまだ定義されていない。

本 Issue では、`proteus.mod` にオプショナルな `(c-sources ...)` / `(dual-mode ...)` 宣言を導入し、**ネイティブ AOT 時は内蔵 `proteus-cc`（外部 GCC/Clang 不要＋C99 セキュリティ SAST ルールパック `#1317` 強制通過）で自動コンパイル・リンクし、Wasm32 / Playground / `-F no-native-ffi` 時は自動的にポータブル `.sld` へフォールバック**する Polyglot モジュール配布基盤を完成させる。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1305 (Dual-Mode .sld Facade Codegen & lz4/json Rollout)](./closed/1000-1499/1305-dual-mode-sld-facade-codegen-and-lz4-json-rollout.md)
  - [Issue #1306 (Polyglot Driver Unification & Wasm32 Dual-Mode)](./closed/1000-1499/1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md)
  - [Issue #1317 (C99 Security SAST Rule Pack)](./closed/1000-1499/1317-c99-security-sast-rule-pack-memory-null-uaf-and-injection.md)
  - [lz4.sld](../../lib/proteus/contrib/lz4.sld)
  - [json.sld](../../lib/proteus/contrib/json.sld)
- 前提・連携 Issue:
  - [Issue #1379 (proteus.mod / proteus.sum スキーマ・MVS)](./1379-proteus-mod-manifest-sum-mvs-and-unified-sld-resolver.md)
  - [Issue #1383 (モジュールケイパビリティ権限 ＆ Self-SAST ゲート)](./1383-mod-capability-permissions-and-sast-supply-chain-gate.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/core/mod_polyglot.scm`（新規：Dual-Mode モジュール C99 ソース解決・SAST ゲート・`proteus-cc` 自動キャッシュビルド）
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [ucng_cache.scm](../../src/driver/ucng_cache.scm)
- [ ] `tests/c99/test_mod_dual_mode_polyglot.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1385-mod-dual-mode-polyglot-modules`

> （`polish-issue` フェーズで詳細化予定）

1. `proteus.mod` に `(c-sources (file "csrc/foo.c" (sha256 "...")))` および `(dual-mode-portable "lib/.../portable.sld")` の宣言スキーマを追加する（`(allow ffi)` ケイパビリティ必須、任意コンパイラフラグやビルドスクリプト実行は禁止）。
2. ネイティブ AOT ビルド時は内蔵 `proteus-cc` が C99 セキュリティ SAST ルールパック（`#1317`）を強制実行したうえで `.o` を生成・キャッシュリンクし、Wasm32 / VM / 制限環境ではポータブル `.sld` を自動選択して同一 API・同一結果を保証する。
3. C99 ソース内に脆弱性（バッファオーバーフロー・UAF 等）を含む悪性モジュールが SAST ゲートで拒否される負例テスト、およびネイティブ vs ポータブル（Wasm32 含む）の結果完全一致 E2E テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Dual-Mode 外部モジュールがネイティブ AOT では外部 C コンパイラ不要で `proteus-cc` 自動ビルド・リンクされ、Wasm32 / VM では無変更でポータブル `.sld` 経路へ自動フォールバックすること
- [ ] `(allow ffi)` 未付与または C99 セキュリティ SAST 違反を含むモジュールが Fail-Closed で拒否されること
- [ ] ネイティブ・VM・Wasm32 全モードで同一モジュール API の出力が 100% 一致すること
- [ ] `make test_dual_mode_sld`、`make test_c99_sast_pack`、`make verify_zero_gauche`、`./bootstrap.sh` がすべて PASS すること
