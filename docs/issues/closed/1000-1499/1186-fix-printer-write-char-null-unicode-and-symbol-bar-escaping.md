---
ID: 1186
種別: Bug
優先度: Medium
ステータス: Closed
完了日: 2026-12-21
---

# [BUG] `lib/core/printer.scm` の `write` が `#\null` / 補助平面 Unicode 文字および要エスケープシンボル（`||`, `|123|`, `|a b|`）を R7RS 準拠で出力しない (ID: 1186)

## 1. 概要 / Summary

[Issue #1180](1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse.md) の [`tests/r7rs/test_reader_printer_pbt.scm`](../../../../tests/r7rs/test_reader_printer_pbt.scm)（再現シード `PROTEUS_PBT_SEED=118002`）により、[`lib/core/printer.scm`](../../../../lib/core/printer.scm) の `write` 出力において以下 2 件の R7RS §6.13.3 / §7.1.1 ラウンドトリップ不適合が検出された。

1. **文字 `write` の下位 8bit 切り詰め & `#\null` 出力**: [`lib/core/printer.scm`](../../../../lib/core/printer.scm) の文字出力が `code >= 256` の Unicode コードポイントを下位 8bit (`code & #xFF`) へ切り詰めるため、`#\x03BB` (`λ`)→`#\xBB`、`#\x3042` (`あ`)→`#\B`、`#\x6F22` (`漢`)→`#\"`、`#\x1F600`→`0x00` (`"#\\"`, `unexpected EOF in character literal`) へ化ける（`#\null` も同じく `"#\\"` で EOF になる）。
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
(rt (integer->char #x03BB))
(rt (integer->char #x3042))
(rt (integer->char #x6F22))
(rt (integer->char #x1F600))
(rt (string->symbol ""))
(rt (string->symbol "123"))
(rt (string->symbol "+1"))
(rt (string->symbol "-0.5"))
(rt (string->symbol "a|b\\c"))
(rt (string->symbol "space inside"))
(rt (string->symbol "a\nb"))
```

修正後実測（全 12 件 `#t`）:

```text
(#\null "#\\null" #\null #t)
(#\x3bb "#\\x3bb" #\x3bb #t)
(#\x3042 "#\\x3042" #\x3042 #t)
(#\x6f22 "#\\x6f22" #\x6f22 #t)
(#\x1f600 "#\\x1f600" #\x1f600 #t)
(|| "||" || #t)
(|123| "|123|" |123| #t)
(|+1| "|+1|" |+1| #t)
(|-0.5| "|-0.5|" |-0.5| #t)
(|a\|b\\c| "|a\\|b\\\\c|" |a\|b\\c| #t)
(|space inside| "|space inside|" |space inside| #t)
(|a\nb| "|a\\nb|" |a\nb| #t)
```

---

## 3. 原因分析 / Root Cause

- **文字リテラル切り詰め**: [`lib/core/printer.scm`](../../../../lib/core/printer.scm) の `port-write-char-literal` が `newline` / `space` / `tab` 以外の文字を直接 `(port-write-char c p)` で出力しており、[`lib/core/port.scm`](../../../../lib/core/port.scm) の `string-output-port` が 1 バイト単位の `string-set!` を行うため `code >= 256` が下位 8bit に切り詰められ、`#\null`（0）および `#x1F600`（下位 8bit = 0）が NUL バイト化して EOF 扱いになっていた。
- **シンボル縦棒クォート未実装**: `port-write-simple` および `%port-write-shared-val` の双方がシンボルを `(port-display-string (symbol->string val) p)` で無加工出力していた。
- **Reader 側対応（確認済み）**: [`lib/core/reader.scm`](../../../../lib/core/reader.scm) は名前付き文字 9 種・`#\x<hex>`（末尾 `;` なし）・`|...|` シンボル内エスケープ（`\x<hex>;` 末尾 `;` あり含む）に既対応。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

### 変更対象ファイル
- [x] [`lib/core/printer.scm`](../../../../lib/core/printer.scm)（`%printer-int->hex-string`, `%printer-write-hex-escape`, `port-write-char-literal`, `port-write-escaped-string`, `%printer-symbol-needs-bars?`, `port-write-symbol` 実装・配線）
- [x] [`tests/r7rs/test_reader_printer_pbt.scm`](../../../../tests/r7rs/test_reader_printer_pbt.scm)（`make-unicode-char-gen` 追加、XFAIL 2 件撤去・昇格、`symbol-special-bar-roundtrip` 有効化）
- [x] [`tests/r7rs/test_printer.scm`](../../../../tests/r7rs/test_printer.scm)（Group 8: Unicode 文字・`|...|` シンボル・非クォート識別子・`display` 非エスケープ単体テスト追加）
- [x] `bin/proteus-boot` 更新に伴う公開ハッシュ同期: [`README.md`](../../../../README.md), [`SECURITY.md`](../../../../SECURITY.md), [`site/index.html`](../../../../site/index.html), [`benchmarks/VERIFIED_MANIFEST.md`](../../../../benchmarks/VERIFIED_MANIFEST.md)

### 参照対象ファイル
- [x] [`lib/core/reader.scm`](../../../../lib/core/reader.scm)
- [x] [`lib/core/port.scm`](../../../../lib/core/port.scm)
- [x] [`scripts/lint_sexpr.scm`](../../../../scripts/lint_sexpr.scm)
- 発見元: [Issue #1180: 数値タワー・Reader/Printer・Nanopass/LIR・Synapse 横断プロパティベーステストスイートの本格展開](1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse.md)

---

## 5. 実装内容・検証サマリー / Implementation & Verification Summary

Target Branch: `fix/1186-fix-printer-write-char-null-unicode-and-symbol-bar-escaping`

- **文字リテラル出力（R7RS §7.1.1）**: 名前付き文字 9 種（`null`, `alarm`, `backspace`, `tab`, `newline`, `return`, `escape`, `space`, `delete`）、印字可能 ASCII（`33..126`）、その他制御文字および非 ASCII Unicode 文字（`code >= 128`、BMP/補助平面）を **`#\x<lowercase-hex>`（末尾 `;` なし）** として出力。
- **文字列／縦棒シンボル内エスケープ**: ASCII 制御文字（`code < 32`, `code = 127`）のみを `\a`/`\b`/`\t`/`\n`/`\r`/`\x<hex>;`（末尾 `;` あり）でエスケープし、`code >= 128` の UTF-8 マルチバイト列は二重符号化せずそのまま出力。
- **シンボル `|...|` エスケープ**: `port-write-simple` / `%port-write-shared-val` を `port-write-symbol` へ切替（`display` は非エスケープ維持）。空文字列・単独 `"."`・先頭 `# ' \` ,`・区切り／空白／制御文字・`string->number-core` 数値様シンボルのみ縦棒クォートし、通常の R7RS／コンパイラ識別子は非クォート維持。
- **セキュリティ対策**: CWE-158（NUL 混入による切損・EOF 誤認識防止）、CWE-116（縦棒・制御文字・数値様シンボルの確実な出力エンコード）。
- **実測検証結果**:
  - 最小再現 12 ケース（`bin/proteus-cng`）: **12/12 `#t`**。
  - `make test_printer`: **63/63 PASS**。
  - `make test_reader_printer_pbt test_pbt_smoke`: **PASS**（`#1186` XFAIL 2 件解消、`symbol-special-bar-roundtrip` 含む）。
  - `make test_r7rs_aot`: **923/923 PASS**。
  - `make test_r7rs_jit_cng`: `bin/proteus` **923/923**, `bin/proteus-cng` **923/923**, `proteus --no-jit` **923/923**, `bin/proteus-vm` **923/923**。
  - `make test_fast`: **PASS**（全 3 Tier）、`make test_verify_regression`: **73/73 PASS**。
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: **PASS**（536 ファイル、27/27、168 `.sld` + 67 `.scm`）。
  - `./bootstrap.sh`: 全 14 モジュール + `proteus_kernel_stdlib.{s,o}` + `stage2-modular == stage3-modular` ビット完全一致（SHA-256: `82d3e199f62d23e2317b8e58b4ccabbd0d136ca3dc0fbd05b676711f5f891710`）。
  - `bash .githooks/pre-commit`: **PASS**。
  - `python3 scripts/verify_public_claims.py --sync` + `make verify_public_claims` + `python3 scripts/verify_pages_site.py`: **PASS**。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `write` / `write-simple` / `write-shared` が `#\null` を `#\null` として、非 ASCII／補助平面 Unicode 文字を `#\x<hex>`（末尾 `;` なし）として往復可能に出力し、`read` が同一文字を復元すること（リスト内 `(#\x3bb 1)` も破損しないこと）。
- [x] `write` / `write-simple` / `write-shared` が空シンボル・単独 `"."`・数値様シンボル・特殊文字／空白／改行／NUL 入りシンボルを `|...|` で正しくエスケープ出力し、`read` が `eq?` 同一シンボルを復元すること（`display` は非エスケープ維持）。
- [x] 通常の R7RS／コンパイラ識別子（`+`, `-`, `...`, `->`, `foo-bar?`, `set!`, `%ret`, `*foo*` 等）が `|...|` で囲まれないこと。
- [x] [`tests/r7rs/test_reader_printer_pbt.scm`](../../../../tests/r7rs/test_reader_printer_pbt.scm) の `#1186` 関連 XFAIL 2 件が通常テストへ昇格し、100% PASS すること。
- [x] 以下の必須品質ゲートがすべて PASS すること:
  - [x] `make verify_zero_gauche`
  - [x] `make lint_sexpr` & `make test_lint_sexpr`
  - [x] `./bootstrap.sh`（3-stage `stage2 == stage3` ビット完全一致）
  - [x] `make -j4 jit cng vm`
  - [x] `make test_pbt_smoke`
  - [x] `make test_r7rs_aot`（923/923）
  - [x] `make test_r7rs_jit_cng`（923/923×4）
  - [x] `make test_fast`
  - [x] `bash .githooks/pre-commit`
