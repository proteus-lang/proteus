---
ID: 1277
種別: Bug
優先度: Medium
ステータス: Open (New)
---

# [BUG/SEC] Playground の Scheme 括弧バランス判定・構文ハイライトが R7RS パイプ記号 `|...|`・`#|...|#` ブロックコメント・文字リテラルを誤認識する不具合 (ID: 1277)

## 1. 概要 / Summary
Playground のサンプル「Scheme / R7RS 公式フルテスト (`r7rs_tests.scm` / VM)」を読み込むと、正当な R7RS Scheme コード（`lint_sexpr` 均衡確認済み・VM 実行 `1014/0`）であるにもかかわらず、エディタ下部のステータスバーに `未閉鎖 '(' (Ln 2013)`（英語 UI: `Unclosed '(' (Ln 2013)`）と誤表示される。

### 再現手順 / Steps to Reproduce
1. Playground（[playground.html](../../site/playground.html)）を開き、モード `Scheme`・サンプル「R7RS 公式フルテスト (`r7rs_tests.scm` / VM)」（[r7rs_full_sample.scm](../../site/playground-assets/r7rs_full_sample.scm)）を選択する。
2. ステータスバーに `未閉鎖 '(' (Ln 2013)`（英語 UI: `Unclosed '(' (Ln 2013)`）が表示されることを確認する。

### 再現環境 / Environment
- OS / Env: Browser Playground（[playground.js](../../site/playground.js) の `analyzeParens` L2268–2338 および `renderSyntaxHighlight` L2198–2254）
- File: [r7rs_full_sample.scm](../../site/playground-assets/r7rs_full_sample.scm) L2013: `(test-write-syntax "|\"|" '|\"|)`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [playground.js](../../site/playground.js)（`analyzeParens` L2268–2338、`renderSyntaxHighlight` L2198–2254）
- [ ] [r7rs_full_sample.scm](../../site/playground-assets/r7rs_full_sample.scm)（再現テスト対象 L2013 ほか）
- [ ] [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)（回帰テスト追加）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
調査で確認した原因（`polish-issue` で最終精査）:
1. **`analyzeParens`（[playground.js](../../site/playground.js) L2268–2338）が R7RS §2.1 / §7.1.1 のパイプ記号 `|...|`（`\|`, `\\`, `\"` エスケープ含む）を認識しない**:
   - L2013 の `(test-write-syntax "|\"|" '|\"|)` で `|` を無視し、`'|\"|` 内の `"` を文字列リテラルの開始と誤認する。
   - その結果、直後の閉じ `)` を文字列内として飲み込み、L2014 の次の `"` まで状態がズレて `未閉鎖 '(' (Ln 2013)` を誤報告する。
2. **`analyzeParens` が R7RS §2.2 の入れ子ブロックコメント `#| ... |#` に未対応**（C99 の `/* ... */` のみ実装）。
3. **`renderSyntaxHighlight`（[playground.js](../../site/playground.js) L2198–2254）も `|...|`・入れ子 `#| ... |#`・文字リテラル `#\...` に未対応**であり、`'|\"|` や `#\"` 以降でハイライトが同様に破綻する。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: （`polish-issue` で記載）
* **恒久対策 (Permanent Fix)**: （`polish-issue` で記載）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1277-fix-playground-scheme-paren-pipe-symbol`

1. （`polish-issue` で詳細化）`analyzeParens` および `renderSyntaxHighlight` に R7RS の `|...|`（エスケープ含む）・入れ子 `#| ... |#`・`#\...` 文字リテラル対応を追加する。
2. （`polish-issue` で詳細化）`test_playground_site_e2e.sh` に `r7rs_full_sample.scm` およびエッジケースの回帰テストを追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で詳細な完了条件を確定し、全項目を検証・PASS させること
- [ ] `r7rs_full_sample.scm` 読み込み時に `括弧 OK` / `Parens OK` が表示され、構文ハイライトも破綻しないこと
- [ ] `test_playground_site_e2e.sh` の回帰テストが PASS すること
