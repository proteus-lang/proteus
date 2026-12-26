---
ID: 1277
種別: Bug
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [BUG/SEC] Playground の Scheme 括弧バランス判定・構文ハイライトが R7RS パイプ記号 `|...|`・`#|...|#` ブロックコメント・文字リテラルを誤認識する不具合 (ID: 1277)

## 1. 概要 / Summary
Playground のサンプル「Scheme / R7RS 公式フルテスト (`r7rs_tests.scm` / VM)」を読み込むと、正当な R7RS Scheme コード（`lint_sexpr` 均衡確認済み・VM 実行 `1014/0`）であるにもかかわらず、エディタ下部のステータスバーに `未閉鎖 '(' (Ln 2013)`（英語 UI: `Unclosed '(' (Ln 2013)`）と誤表示されていた不具合を修正した。

### 再現手順 / Steps to Reproduce
1. Playground（[playground.html](../../../../site/playground.html)）を開き、モード `Scheme`・サンプル「R7RS 公式フルテスト (`r7rs_tests.scm` / VM)」（[r7rs_full_sample.scm](../../../../site/playground-assets/r7rs_full_sample.scm)）を選択する。
2. ステータスバーに `未閉鎖 '(' (Ln 2013)`（英語 UI: `Unclosed '(' (Ln 2013)`）が表示されることを確認する（修正後は `括弧 OK` / `Parens OK`）。

### 再現環境 / Environment
- OS / Env: Browser Playground（[playground.js](../../../../site/playground.js) の `analyzeParens` および `renderSyntaxHighlight`）
- File: [r7rs_full_sample.scm](../../../../site/playground-assets/r7rs_full_sample.scm) L670, L1949–1950, L2013（`(test-write-syntax "|\"|" '|\"|)`）

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [playground.js](../../../../site/playground.js)（`analyzeParens`・`renderSyntaxHighlight`）
- [x] [r7rs_full_sample.scm](../../../../site/playground-assets/r7rs_full_sample.scm)（検証対象・無改変）
- [x] [r7rs_aot_sample.scm](../../../../site/playground-assets/r7rs_aot_sample.scm)（検証対象・無改変）
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（全 36 スニペット＋`r7rs_full_sample.scm`/`r7rs_aot_sample.scm`＋エッジケース単体＋ハイライト検証追加）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
1. **`analyzeParens` が R7RS §2.1 / §7.1.1 のパイプ記号 `|...|`（`\|`, `\\`, `\"` エスケープ含む）に未対応**: L2013 の `'|\"|` 内の `"` を文字列リテラル開始と誤認し、閉じ `)` を飲み込んで `未閉鎖 '(' (Ln 2013)` を誤報告していた。
2. **`analyzeParens` が R7RS §2.2 の入れ子ブロックコメント `#| ... |#` に未対応**（C99 `/* ... */` のみ実装）。
3. **`analyzeParens` の文字リテラルスキップが `#\` + `\n` で `line` を加算していなかった**。
4. **`renderSyntaxHighlight` が `|...|`・入れ子 `#| ... |#`・`#\...` に未対応**であり、フォールバック停止正規表現 `/[;"()[\]0-9A-Za-z_?!+\-*/<>=#]/` に `|` が含まれていなかったため `'|` を一括消費していた。

---

## 4. セキュリティ要件・不変条件 ＆ 恒久対策 / Security Invariants & Permanent Fix
* **暫定対処 (Workaround)**: 不要。
* **恒久対策 (Permanent Fix)**: `analyzeParens` および `renderSyntaxHighlight` の Scheme モードに R7RS 準拠の単一パス字句状態（入れ子 `#|...|#`、`#\...`、`\|...\|` エスケープ対応）を導入し、フォールバック停止正規表現に `|` を追加した。

| 要件 / リスク | 不変条件 |
| :--- | :--- |
| **CWE-400（ReDoS / 計算量 DoS）** | 単一パス `O(N)` 走査を維持（`HIGHLIGHT_MAX_CHARS` ガード保持） |
| **CWE-79（XSS 安全性）** | `appendTokSpan`（`textContent` / `createTextNode`）のみ使用、`innerHTML` ゼロ |
| **E2E 自己完結契約** | `analyzeParens` は外部ヘルパー非依存のまま `{ ok, kind, ch, expected, line }` を返却 |
| **非 Scheme モード無回帰** | `inPipeSymbol` / `schemeBlockCommentDepth` は `isScheme` 限定、C99 `|` / `/* */` / `'...'` および Mini-Rules `#` 無変更 |

---

## 5. 検証結果サマリー / Verification Summary
- `bash tests/backend/test_playground_site_e2e.sh`: **all 4 groups PASS**
  - `analyzeParens` 単体テスト（パイプ記号 `|\"|` / `|\\||` / `|a(b"c|`、ブロックコメント・入れ子 `#|...|#`、文字リテラル `#\(` / `#\"` / `#\|` / `#\\` / `#\`+改行行番号、真の括弧エラー、C99 `a | b` 無回帰）: **PASS**
  - `renderSyntaxHighlight` トークン検証（`#| (a |#` → `tok-comment`、`#\"` → `tok-string`、パイプ記号後の `tok-string` リークなし、停止正規表現 `|` 含有）: **PASS**
  - 全 **36/36** スニペット・`r7rs_aot_sample.scm`・`r7rs_full_sample.scm`: `analyzeParens` **`{ ok: true }`**
  - DOM ID `207/207`、Tips `24/24`、zero-CLS CSS `398==398`、HTTP 200 × 25
- `python3 scripts/verify_pages_site.py`: **PASS**
- `python3 scripts/verify_public_claims.py --check`: **PASS**
- `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（672 files, 27 unit tests）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `analyzeParens` が `r7rs_full_sample.scm` および `r7rs_aot_sample.scm` を含む全 36 スニペットで `{ ok: true }`（`括弧 OK` / `Parens OK`）を返すこと
- [x] `analyzeParens` が `|...|`・入れ子 `#|...|#`・`#\...`・改行後行番号・真の括弧エラー・C99 `|` 無回帰の単体テストをすべて PASS すること（外部ヘルパー非依存のまま）
- [x] `renderSyntaxHighlight` が Scheme モードで `|...|`・入れ子 `#|...|#`・`#\...` を正しくトークン化し、停止正規表現に `|` が含まれていること
- [x] 全検証コマンド（`test_playground_site_e2e.sh`, `verify_pages_site.py`, `verify_public_claims.py --check`, `verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`）が PASS すること
