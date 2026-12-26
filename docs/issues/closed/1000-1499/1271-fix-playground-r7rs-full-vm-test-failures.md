---
ID: 1271
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-26
---

# [BUG/SEC] Playground Scheme の「R7RS 公式フルテスト (r7rs_tests.scm / VM)」で発生する 19 件の FAIL の修正 (ID: 1271)

## 1. 概要 / Summary
Playground の Scheme モードでサンプル「R7RS 公式フルテスト (`r7rs_tests.scm` / VM)」（`site/playground-assets/r7rs_full_sample.scm`）を `proteus-vm.wasm` 上で実行すると、`rc=0`（トラップなし）で終了するものの、6 セクションにわたって計 **19 件の FAIL**（`991 passed, 19 failed`）が発生する。各失敗の根本原因（および回帰検証で判明した `list->string` / `%eval-write-char` UTF-8 処理・`jit.scm` `call/cc` 迂回不具合）を解消し、同フルテスト全 19 セクションが **`1014 passed, 0 failed`（0 traps）**、ネイティブ `test_r7rs_jit_cng` 全 4 エンジン **`923/923`** となるよう修正した。

### 再現手順 / Steps to Reproduce
1. Playground を Scheme モードで開き、サンプル「R7RS 公式フルテスト (`r7rs_tests.scm` / VM)」（`r7rs-full`）を選択して「実行」する（または Node.js ハーネスで `site/playground-assets/r7rs_full_sample.scm` を `#!fuel=2000000` 付きで `site/playground-assets/proteus-vm.wasm` 上で実行する）。
2. 修正前は出力末尾が `991 passed, 19 failed` となり、以下の 6 セクションで計 19 件の `FAIL:` が発生していた。
   - **4.2 Derived expression types (1 件)**:
     - `b = (mean exp log)` over `'(8 5 99 1 22)`: `exp=9.728`, `got=9.727997`（真値 $87120^{1/5} \approx 9.72799714\dots$）
   - **4.3 Macros (2 件)**:
     - `(bar 1)`: `exp=x`, `got=1`（入れ子 `define-syntax` における内側パターン変数による外側置換識別子のキャプチャ）
     - `(m k)`: `exp=bound-identifier=?`, `got=free-identifier=?`（入れ子 `let-syntax` リテラル衛生性）
   - **6.7 Strings (1 件)**:
     - `(let ((s (string #\a #\b #\c))) (string-set! s 1 #\x1f700) s)`: `exp="a🜀c"`, `got="a"`（1 バイト ASCII 文字列への 4 バイト UTF-8 文字代入で切り詰め）
   - **Read syntax (6 件)**:
     - `#;` datum comment とドット対 `.` の不正構文 5 件がエラーを送出せず受理される:
       - `"( #;a . b)"` / `"(#;a . b)" => b`
       - `"(a #;. b)" => (a b)`
       - `"(#;x #;y . z)" => z`
       - `"(#; #;x #;y . z)" => (z)`
       - `"(#; #;x . z)" => (z)`
     - シンボル表記 `|+NaN.0abc|` の `write` 出力: `exp="|+NaN.0abc|"`, `got="+NaN.0abc"`
   - **Numeric syntax (7 件)**:
     - 混合 exact/inexact 複素数 3 件が強制的に inexact 化される:
       - `1.0+2i`: `exp=1.0+2i`, `got=1.0+2.0i`
       - `1+2.0i`: `exp=1+2.0i`, `got=1.0+2.0i`
       - `0.5+3/4i`: `exp=0.5+3/4i`, `got=0.5+0.75i`
     - `test-precision` 4 件:
       - `"-1.7976931348623157e+308"` → 指数表記なしの 309 桁小数（`"-1797693134862000...000.0"`）として出力
       - `"1.7976931348623157e+308"` → 指数表記なしの 309 桁小数（`"1797693134862000...000.0"`）として出力
       - `"1.4489974452386991"` → `"1.448997"`（`10^-6` 固定小数点丸め）
       - `"0.14285714285714282"` → `"0.142857"`（`10^-6` 固定小数点丸め）
   - **6.14 System interface (2 件)**:
     - `(string? (get-environment-variable "PATH"))`: `exp=#t`, `got=#f`
     - `(file-exists? ".")`: `exp=#t`, `got=#f`

### 再現環境 / Environment
- OS / Env: Browser Playground（`proteus-vm.wasm`）および Node.js ローカルハーネス（`examples/export/wasm/proteus-wasm-host.js`）
- File: [site/playground-assets/r7rs_full_sample.scm](../../../../site/playground-assets/r7rs_full_sample.scm), [site/playground-assets/proteus-vm.wasm](../../../../site/playground-assets/proteus-vm.wasm)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [gen_playground_r7rs_samples.py](../../../../scripts/gen_playground_r7rs_samples.py)
- [x] [bignum.scm](../../../../lib/core/bignum.scm)
- [x] [equality.scm](../../../../lib/core/equality.scm)
- [x] [eval.scm](../../../../lib/core/eval.scm)
- [x] [math.scm](../../../../lib/core/math.scm)
- [x] [port.scm](../../../../lib/core/port.scm)
- [x] [posix.scm](../../../../lib/core/posix.scm)
- [x] [predicates.scm](../../../../lib/core/predicates.scm)
- [x] [printer.scm](../../../../lib/core/printer.scm)
- [x] [reader.scm](../../../../lib/core/reader.scm)
- [x] [string.scm](../../../../lib/core/string.scm)
- [x] [jit.scm](../../../../src/driver/jit.scm)
- [x] [vm_wasm_main.scm](../../../../src/driver/vm_wasm_main.scm)
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)
- [x] [proteus-vm.wasm](../../../../site/playground-assets/proteus-vm.wasm)
- [x] [proteus-compiler.wasm](../../../../site/playground-assets/proteus-compiler.wasm)
- [x] [r7rs_aot_sample.scm](../../../../site/playground-assets/r7rs_aot_sample.scm)
- [x] [r7rs_full_sample.scm](../../../../site/playground-assets/r7rs_full_sample.scm)
- [x] [manifest.json](../../../../site/playground-assets/manifest.json)
- [x] [test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh)
- [x] [bin/proteus-boot](../../../../bin/proteus-boot) & public claim sync (`README.md`, `SECURITY.md`, `site/index.html`, `benchmarks/VERIFIED_MANIFEST.md`)

---

## 3. 根本原因分析 (RCA) ＆ セキュリティ脅威分析 / RCA & Security Threat Model
### 根本原因（6 カテゴリ ＋ 回帰検証で検出した 2 件）
1. **4.2 Derived expression types (1 件)**:
   - [gen_playground_r7rs_samples.py](../../../../scripts/gen_playground_r7rs_samples.py) の `HARNESS_CODE` および [test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh) の `test` マクロが `equal?` による完全一致のみを行っており、元の `(chibi test)` の有限 inexact 実数比較許容誤差（`1e-3`）と不整合だった。
2. **4.3 Macros (2 件)**:
   - [eval.scm](../../../../lib/core/eval.scm) の `%eval-syntax-rules-expand` において、入れ子 `syntax-rules` テンプレート展開時に内側パターン変数および内側リテラル識別子の衝突リネームが行われず、`(bar 1) => 1` と `(m k) => free-identifier=?` になっていた。
3. **6.7 Strings (1 件)**:
   - [eval.scm](../../../../lib/core/eval.scm) / [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) の `string-set!` が固定長バイトバッファ上へ UTF-8 4 バイト文字 `#\x1f700` をそのまま書き込んで切り詰めていた。
4. **Read syntax (6 件)**:
   - **datum comment `#;` と `.`（5 件）**: [reader.scm](../../../../lib/core/reader.scm) の `read-list` が `.` 出現前に有効要素を読んだか（`has-elem?`）を追跡せず、`#;` 直後の EOF / 単独 `.` を拒否していなかった。
   - **シンボル表記（1 件）**: [printer.scm](../../../../lib/core/printer.scm) の `%printer-symbol-needs-bars?` が大文字小文字を問わない `±inf.0`/`±nan.0` 接頭辞（例: `+NaN.0abc`）を判定していなかった。
5. **Numeric syntax (7 件)**:
   - **混合 exact/inexact 複素数（3 件）**: [reader.scm](../../../../lib/core/reader.scm) の `%parse-complex-or-real` が片側の inexact 性で他方も強制的に `inexact` 化していた。
   - **`test-precision`（4 件）**: 従来の `10^-6` 固定小数点 2 スロット `<flonum>` では指数表記（`e+NNN`/`e-NNN`）および 15〜17 桁有効数字 round-trip を保持できなかった。
6. **6.14 System interface (2 件)**:
   - [posix.scm](../../../../lib/core/posix.scm) の `file-exists?` / `get-environment-variable` が Wasm32 サンドボックス環境では常に失敗／`0` となり、`PATH` と `"."` が `#f` になっていた。
7. **回帰検証で検出・同時修正した 2 件（`make test_r7rs_jit_cng`）**:
   - **`proteus --no-jit` の `#534 (6.7 Strings)`・`#813 (6.13 Input and output)`**: [string.scm](../../../../lib/core/string.scm) の `list->string` および [eval.scm](../../../../lib/core/eval.scm) の `%eval-write-char` が `cp >= 256` の UTF-8 エンコードに未対応であり、`%eval-string=?` / `%eval-equal?` が `%utf8-resolve-str` を介していなかった。
   - **`bin/proteus` (JIT) の `#759 (6.10 Control Features)`・`#772 (6.11 Exceptions)`**: [jit.scm](../../../../src/driver/jit.scm) の `%tiered-uses-dynamic-macro?` が `call/cc` / `call-with-current-continuation` を `eval` フォールバック対象に残していたため、Issue #1255 以降の `*eval-scheme-base-overrides*` 経由で escape-only `%vm-escape-cc` に落ちていた。

### セキュリティ脅威分析と対策
| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-200**（ホスト情報漏洩） | `get-environment-variable` によるホスト環境変数露出や import 増加 | Wasm32 VM 側で `*wasm-sandbox-env*` の固定擬似値（`PATH="/usr/bin:/bin"`, `HOME="/sandbox"`）のみを返し、ホスト env 読み取り・新規 Wasm import を追加しない |
| **CWE-22**（パストラバーサル） | `file-exists?` の緩い実装による VFS 境界逸脱 | Wasm32 VM 側で `*wasm-sandbox-vfs-dirs*` に登録した `"."`/`"/"` のみ `#t` を返し、`..` 脱出拒否と `-EROFS` 書き込み禁止を維持 |
| **CWE-125 / CWE-787**（境界外 R/W） | UTF-8 多バイト拡張 `string-set!` 時のバッファ破壊 | `*utf8-mutated-strings*` と `%utf8-resolve-str` による安全な再配置で幅変更・`eq?` 同一性を維持し、全比較・I/O 経路を統一 |
| **CWE-400 / CWE-674**（過大再帰・リソース枯渇） | `reader` / マクロ展開・数値フォーマットの無限再帰や肥大 | `proteus-vm.wasm < 8 MiB`・`proteus-compiler.wasm < 10 MiB` かつ厳格 4 imports を厳守 |
| **非干渉性（Zero Regression）** | ネイティブ AOT Scheme コード生成への副作用 | `make check_scheme_no_diff` 0 差分および `./bootstrap.sh` `stage2 == stage3` を必須ゲートで確認 |

---

## 4. 実装内容 / Summary of Changes
Target Branch: `fix/1271-fix-playground-r7rs-full-vm-failures`

1. **テストハーネス tolerance 整合（`4.2`）**: [gen_playground_r7rs_samples.py](../../../../scripts/gen_playground_r7rs_samples.py) / [test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh) に `%test-equal?`（有限 inexact 実数 `1e-3` 許容、exact/複素数/NaN/inf/`-0.0` 厳密）を追加し、`mustBePerfect` を全 19 セクション＋`r7rs_full_sample.scm` `0 failed` へ引き上げ。
2. **`reader.scm` `#;`＋ドット対厳格化（`Read syntax` 5 件）**: `read-list` の `has-elem?` 追加、`#;` EOF 検査、`read-token` 単独 `.` 拒否。
3. **`printer.scm` シンボル `|...|` クォート強化（`Read syntax` 1 件）**: `%printer-ci-starts-with6?` で大文字小文字を問わない `±inf.0`/`±nan.0` 接頭辞を判定、`port-write-escaped-string` で `%utf8-resolve-str` を適用。
4. **`reader.scm` 混合複素数 exactness 保持（`Numeric syntax` 3 件）**: `%parse-complex-or-real` の強制 inexact 変換を削除。
5. **3 スロット HP flonum（`Numeric syntax` 4 件）**: [bignum.scm](../../../../lib/core/bignum.scm)・[predicates.scm](../../../../lib/core/predicates.scm)・[math.scm](../../../../lib/core/math.scm)・[equality.scm](../../../../lib/core/equality.scm)・[reader.scm](../../../../lib/core/reader.scm)・[string.scm](../../../../lib/core/string.scm) に `make-flonum-hp` / `bignum-expt-10` / `%flonum-hp->string` を導入。3 スロット同士は厳密 `(mant . exp10)` 比較、3 スロット vs 2 スロットは互換性のためスロット 1 の丸め済み `micros` で比較。
6. **UTF-8 幅可変 `string-set!`・`list->string`・`%eval-write-char`（`6.7` / `6.13`）**: `*utf8-mutated-strings*` / `%utf8-resolve-str` / `%utf8-string-set!` を [string.scm](../../../../lib/core/string.scm)・[eval.scm](../../../../lib/core/eval.scm)・[bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)・[equality.scm](../../../../lib/core/equality.scm)・[printer.scm](../../../../lib/core/printer.scm)・[port.scm](../../../../lib/core/port.scm) へ統合。`list->string` および `%eval-write-char` は `>= 256` 閾値（内部バイト列の二重エンコード防止）で UTF-8 エンコード対応。
7. **入れ子 `syntax-rules` 衛生性修正（`4.3` 2 件）**: [eval.scm](../../../../lib/core/eval.scm) `%eval-syntax-rules-expand` に `ipvar-ren` と内側リテラル衝突リネーム `clause-bindings` を追加。
8. **Wasm32 VM サンドボックスシステムインターフェース補完（`6.14` 2 件）＆ `jit.scm` `call/cc` 修正**: [posix.scm](../../../../lib/core/posix.scm) に `*wasm-sandbox-env*`/`*wasm-sandbox-vfs-dirs*` フックを追加し、[vm_wasm_main.scm](../../../../src/driver/vm_wasm_main.scm) のみで読み取り専用固定値を設定。[jit.scm](../../../../src/driver/jit.scm) `%tiered-uses-dynamic-macro?` から `call/cc` / `call-with-current-continuation` を除去して VM ネイティブ継続へ統一。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `site/playground-assets/r7rs_full_sample.scm` を `site/playground-assets/proteus-vm.wasm`（`#!fuel=2000000`）で実行した結果が **`1014 passed, 0 failed`（0 traps）** となること
- [x] [test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh) が `6.2 Numbers` を除く全 19 セクションおよび `r7rs_full_sample.scm` で `0 failed` をアサートして PASS すること
- [x] `proteus-vm.wasm` が `< 8 MiB` かつ厳格 4 imports（`env.proteus_host_{write,read,clock_ns,io}`）を維持し、ホスト環境変数・ホスト FS の漏洩がないこと（CWE-200 / CWE-22）
- [x] 以下の全品質ゲートが PASS すること:
  - `bash tests/backend/test_playground_r7rs_wasm.sh` / `bash tests/backend/test_proteus_vm_wasm_e2e.sh` / `bash tests/backend/test_proteus_compiler_wasm_e2e.sh` / `bash tests/backend/test_playground_site_e2e.sh` / `bash tests/backend/test_wasm_pipeline_parity_e2e.sh`
  - `make test_r7rs_aot` / `make test_r7rs_jit_cng` / `make test_string_to_number`
  - `python3 scripts/verify_pages_site.py` / `python3 scripts/verify_public_claims.py --check`
  - `make verify_wasm_stubs_parity verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`
  - `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）

---

## 6. 検証結果 / Verification Results
### 成果物メトリクス
| 成果物 | サイズ | SHA-256 | Imports |
| :--- | ---: | :--- | :--- |
| `bin/proteus-boot` | `11,038,000 B` | `070effffd00fa43fe5b833db469b4c1f00a3845d709654305b93fe707b40a5c2` | — |
| `site/playground-assets/proteus-vm.wasm` | `7,800,273 B` (`7.44 MiB < 8 MiB`) | `26146292fdf138dc973a308b3db59cae68c324e7a7cb4d0ccf69fb63d50a901e` | 4 (`proteus_host_{write,read,clock_ns,io}`) |
| `site/playground-assets/proteus-compiler.wasm` | `9,575,177 B` (`9.13 MiB < 10 MiB`) | `bbdeb409a0197b44cfa962ecbff2d6dad835d85be00d67a1ea3f5457fbb06baf` | 4 (`proteus_host_{write,read,clock_ns,io}`) |
| `site/playground-assets/r7rs_aot_sample.scm` | `15,338 B` | `a809b84b5446001392a963f15de3a4d4f19a0b7d422bf03453f7a0b6fb537157` | — |
| `site/playground-assets/r7rs_full_sample.scm` | `68,967 B` | `56df406bb9b159509120917073b6745fe97a2594733ed9c42e94888aa524c4fb` | — |

### 品質ゲート結果
- `./bootstrap.sh`: **PASS**（全 14 モジュール・`proteus_kernel_stdlib.{s,o}`・ELF `stage2-modular == stage3-modular` ビット完全一致）
- `make test_r7rs_jit_cng`: **PASS**（`bin/proteus` **`923/923`**・`bin/proteus-cng` **`923/923`**・`proteus --no-jit` **`923/923`**・`bin/proteus-vm` **`923/923`**・Issue #1063 全 4 モード PASS）
- `make test_r7rs_aot`: **PASS**（`cng --pure-aot` **`923/923`**・Issue #1064 Pure-AOT PASS）
- `make test_string_to_number`: **PASS**（`81 passed (Total: 81)`）
- `make check_scheme_no_diff`: **PASS**（0 diff lines across 2 Scheme suites）
- `bash tests/backend/test_playground_r7rs_wasm.sh`: **PASS**（全 19 VM セクション & `r7rs_full_sample.scm` **`1014 passed, 0 failed, 0 traps`**、`6.2 Numbers` bounded fuel exit `548ms`、コンパイラ 13/13 probes、`r7rs_aot_sample.scm` VM/AOT **`234/0`** [`1,613,477 B`]）
- `bash tests/backend/test_proteus_vm_wasm_e2e.sh`: **PASS**（12/12 groups）
- `bash tests/backend/test_proteus_compiler_wasm_e2e.sh`: **PASS**（12/12 groups）
- `bash tests/backend/test_playground_site_e2e.sh`: **PASS**（4/4 groups、DOM `207/207`、CSS `398==398`、HTTP 200 × 25）
- `bash tests/backend/test_wasm_pipeline_parity_e2e.sh`: **PASS**（4/4 groups、`hof compile budget: 630.08 ms < 750 ms`）
- `python3 scripts/verify_pages_site.py`: **PASS**
- `python3 scripts/verify_public_claims.py --check`: **PASS**（`bin/proteus-boot` SHA-256 `070effffd00f...`, `11,038,000 B`）
- `make verify_wasm_stubs_parity verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: **PASS**（`672` ファイル括弧均衡・`27` lint 単体テスト・`196 .sld` + `86 .scm`）
