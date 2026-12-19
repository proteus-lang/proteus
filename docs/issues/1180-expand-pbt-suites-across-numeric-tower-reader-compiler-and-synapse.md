---
ID: 1180
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 数値タワー・Reader/Printer・Nanopass/LIR・Synapse 横断プロパティベーステストスイートの本格展開 (ID: 1180)

## 1. 概要 / Summary

Phase P2b として、`(srfi 252)`（[Issue #1178](1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)）および `(proteus property)`（[Issue #1179](1179-implement-proteus-property-extensions-and-shrinker-integration.md)）を活用し、ROI の高い Proteus コアサブシステム横断でプロパティベーステスト（PBT）スイートを本格展開する。

CI 肥大化を防ぐため、**2 段階実行モデル**（通常 PR: 固定シード決定論スモーク `< 3s` / 夜間・Deep: `PROTEUS_PBT_DEEP=1` で高試行数 `1000〜5000`＋マルチエンジン差分比較）を採用する。

1. **数値タワー PBT**:
   - 62-bit Fixnum 境界（$\pm 2^{61}$）、Bignum 30-bit limb 繰上り/借用/正規化、IEEE 754 特殊値（`-0.0`, `+inf.0`, `-inf.0`, `+nan.0`, 非正規化数, `DBL_MAX`）、正確有理数/有理複素数の代数的法則・`exact`/`inexact` 伝播・`floor/` 恒等式・`number->string`↔`string->number` ラウンドトリップ。
2. **Reader / Printer / Unicode PBT**:
   - `#\null`・制御文字・エスケープ・UTF-8 マルチバイト・空シンボル `||`・長大文字列/バイトベクタ（> 32B / > 4KB）・ドット対・循環/共有構造（`write-shared`）を含む `read`↔`write` ラウンドトリップ。
3. **Nanopass / LIR 意味保存差分 PBT**:
   - スコープ整合 AST 生成＋構造対応自動 Shrinking による `eval-core-anf` vs LIR VM vs AOT の 3 系統差分検証。
4. **Synapse 並行ランタイム状態遷移 PBT**:
   - タスクローカル `current-random-source` 隔離下でのキュー/チャネル/スケジューラ操作列生成・決定論的リプレイ・`ddmin` 最小化。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [テストおよび検証ガイド](../guide_testing.md)
  - [Issue #1178: SRFI 252 公式全 31 エクスポート完全準拠化](1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)
  - [Issue #1179: (proteus property) 実戦 PBT 拡張・Shrinker 統合](1179-implement-proteus-property-extensions-and-shrinker-integration.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `tests/runtime/test_numeric_tower_pbt.scm`（新規）
- [ ] `tests/r7rs/test_reader_printer_pbt.scm`（新規）
- [ ] `tests/compiler/test_nanopass_pbt.scm`（新規）
- [ ] `tests/concurrency/test_synapse_state_pbt.scm`（新規）
- [ ] [`mk/test_runtime.mk`](../../mk/test_runtime.mk)
- [ ] [`mk/test_compiler.mk`](../../mk/test_compiler.mk)
- [ ] [`mk/test_suites.mk`](../../mk/test_suites.mk)
- [ ] [`docs/guide_testing.md`](../guide_testing.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse`

1. （`/polish-issue` フェーズで各領域の不変条件・試行数・実行エンジン配分・`PROTEUS_PBT_DEEP=1` 運用基準を策定）
2. 高 ROI の数値タワー PBT・Reader/Printer PBT を先行導入し、通常 PR スモークで `< 3s` に収まることを確認する。
3. Nanopass/LIR 差分 PBT および Synapse 状態遷移 PBT を Shrinker 統合付きで追加する。
4. [`mk/test_suites.mk`](../../mk/test_suites.mk) へ登録し、[`docs/guide_testing.md`](../guide_testing.md) の利用手順・再現コマンドを更新する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 数値タワー・Reader/Printer・Nanopass/LIR・Synapse の 4 領域 PBT スイートが固定シードで決定論的に 100% PASS すること
- [ ] 通常 PR モードでの追加実行時間が `< 3s` に収まり、`PROTEUS_PBT_DEEP=1` で高試行数・探索シード実行に切り替えられること
- [ ] 検出された既存バグがある場合は個別 Bug Issue として起票・トレーサビリティ連携されていること
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
