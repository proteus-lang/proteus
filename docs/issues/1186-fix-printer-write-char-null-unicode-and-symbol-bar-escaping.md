---
ID: 1186
種別: Bug
優先度: Medium
ステータス: New
---

# [BUG] `lib/core/printer.scm` の `write` が `#\null` / 補助平面 Unicode 文字および要エスケープシンボル（`||`, `|123|`, `|a b|`）を R7RS 準拠で出力しない (ID: 1186)

## 1. 概要 / Summary

[Issue #1180](closed/1000-1499/1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse.md) の `tests/r7rs/test_reader_printer_pbt.scm`（再現シード `PROTEUS_PBT_SEED=118002`）により、[`lib/core/printer.scm`](../../lib/core/printer.scm) の `write` 出力において以下 2 件の R7RS §6.13.3 / §7.1.1 ラウンドトリップ不適合が検出された。

1. **文字 `write` の下位 8bit 切り詰め & `#\null` 出力**: [`lib/core/printer.scm`](../../lib/core/printer.scm) の文字出力が `code >= 256` の Unicode コードポイントを下位 8bit (`code & #xFF`) へ切り詰めるため、`#\x03BB` (`λ`)→`#\xBB`、`#\x3042` (`あ`)→`#\B`、`#\x6F22` (`漢`)→`#\"`、`#\x1F600`→`0x00` (`"#\\"`, `unexpected EOF in character literal`) へ化ける（`#\null` も同じく `"#\\"` で EOF になる）。
2. **シンボル `|...|` エスケープ未実装**: 空シンボル `""`・数値様シンボル `"123"` / `"+1"` / `"-0.5"`・特殊文字／空白／改行入りシンボル `"a|b\\c"` / `"space inside"` / `"a\nb"` が縦棒クォート `|...|` なしでそのまま出力されるため、`read` で EOF・数値・別シンボルへ誤解釈される。

---

## 2. 最小再現手順 / Minimal Reproducer

シード `PROTEUS_PBT_SEED=118002 PROTEUS_PBT_RUNS=50` で検出。最小再現コマンド:

```scheme
;; ./bin/proteus-cng -e '<below>'
(import (scheme base) (scheme read) (scheme write))
(define (rt x)
  (let ((p (open-output-string)))
    (write x p)
    (let* ((s (get-output-string p))
           (r (guard (ex (else (list 'ERR ex))) (read (open-input-string s)))))
      (write (list x s r (equal? x r))) (newline))))

(rt #\null)
;; => (#\null "#\\" (ERR (error-object "read: unexpected EOF in character literal" "")) #f)

(rt (integer->char #x1F600))
;; => (#\x1f600 "#\\" (ERR (error-object "read: unexpected EOF in character literal" "")) #f)

(rt (string->symbol ""))
;; => (|| "" #<eof> #f)

(rt (string->symbol "123"))
;; => (|123| "123" 123 #f)

(rt (string->symbol "+1"))
;; => (|+1| "+1" 1 #f)

(rt (string->symbol "-0.5"))
;; => (|-0.5| "-0.5" -0.5 #f)

(rt (string->symbol "a|b\\c"))
;; => (|a\|b\\c| "a|b\\c" a #f)

(rt (string->symbol "space inside"))
;; => (|space inside| "space inside" space #f)

(rt (string->symbol "a\nb"))
;; => (|a\nb| "a\nb" a #f)
```

---

## 3. 関連箇所 / Related Files

- [`lib/core/printer.scm`](../../lib/core/printer.scm)
- [`lib/core/reader.scm`](../../lib/core/reader.scm)
- 発見元: [Issue #1180: 数値タワー・Reader/Printer・Nanopass/LIR・Synapse 横断プロパティベーステストスイートの本格展開](closed/1000-1499/1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse.md)

---

## 4. 完了条件 / Success Criteria (DoD)

- [ ] `write` が `#\null` を `#\null`（または `#\x0;`）として、補助平面 Unicode 文字を UTF-8 または `#\x<hex>;` として往復可能に出力し、`read` が同一文字を復元すること。
- [ ] `write` が R7RS §7.1.1 に従い、空シンボル・数値様シンボル・特殊文字／空白／改行入りシンボルを `|...|` で正しくエスケープ出力し、`read` が同一シンボルを復元すること。
- [ ] `tests/r7rs/test_reader_printer_pbt.scm` の `#1186` 関連 `test-expect-fail` を通常の `test-property/shrink` / `test-assert` に昇格させ、100% PASS すること。
