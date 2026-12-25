---
ID: 1249
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Playground LIR タブへの pprint 表示切替トグル追加（デフォルト ON） (ID: 1249)

## 1. 概要 / Summary
Browser Playground の `LIR` タブ（`#pg-panel-lir` / `#pg-preview-lir`）では、`proteus-vm.lir.txt`・`discount_rules.lir.txt`・ライブ Wasm コンパイル・C99 LIR VM 実行の出力が 1 行の `%lir-program` S 式として表示されることが多く可読性が低い。
非再帰の軽量 S 式プリティプリンタ（`formatLirPretty`）と `pprint: ON / OFF` トグルボタン（デフォルト ON）を LIR パネルのツールバーに追加する。

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [playground.html](../../../../site/playground.html)
- [ ] [styles.css](../../../../site/styles.css)
- [ ] [playground.js](../../../../site/playground.js)
- [ ] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)

---

## 3. 設計 / Design
- **UI**: `#pg-panel-lir .pg-panel-bar` に `#pg-lir-pprint` ボタン（`aria-pressed="true"`, `data-tip-key="lirPprint"`, 初期表示 `pprint: ON`）を追加し、ON 状態を視覚的に識別できるコンパクトなアクセントスタイルを付与する。
- **整形ロジック**: 反復スタック方式（非再帰）で S 式をトークナイズ・パースし、`%lir-program` / `%lir-functions` / `%lir-function` / `%lir-main` / `body` / `strings` / `data` / `stackmaps` 等を 2 スペースインデントで改行整形する。短いリーフ式（100 文字以下かつブロックヘッドなし）は 1 行に保つ。
- **耐障害性**: 40,000 文字 / 64 KiB で切り詰められた未閉鎖括弧や `;; ... truncated ...` コメントを含んでも例外を出さず整形する。`=== Lowered LIR ===\n` を含む混合出力は接頭辞（Residual Scheme 等）を保持し、LIR 部分のみ整形する。非 LIR テキストはそのまま返す。
- **コピー動作**: 表示中のテキスト（`lirPre.textContent`）がそのままコピーされる。

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1249-add-playground-lir-pprint-toggle`

1. `site/playground.html`: `#pg-lir-pprint` トグルボタンを追加。
2. `site/styles.css`: `.pg-panel-bar` に `gap: 6px; align-items: center;`、`.pg-toggle-btn[aria-pressed="true"]` のスタイルを追加。
3. `site/playground.js`: I18N キー、`tokenizeSexpr` / `parseSexprNodes` / `formatLirSexpr` / `formatLirPretty`、`setLirContent` / `renderLirView`、クリックハンドラを実装し、全 `lirPre.textContent` 更新箇所を `setLirContent()` 経由に統一。
4. `tests/backend/test_playground_site_e2e.sh`: `#1249` の HTML/I18N/整形挙動テストを追加。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `python3 scripts/verify_pages_site.py` PASS
- [x] `bash tests/backend/test_playground_site_e2e.sh` PASS（#1249 `discount_rules.lir.txt` → 258 行, `proteus-vm.lir.txt` → 3,326 行, 切り詰め・混合出力・非 LIR・raw トグル検証含む）
- [x] `python3 scripts/verify_public_claims.py --check` PASS
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr` PASS（669 files, 27/27）
