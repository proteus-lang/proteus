---
ID: 1118
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-15
---

# [FEAT/ENH] DSN-38 Step 1-4: SRFI 207 (Bytestrings) ＆ R7RS-large `(scheme bytevector)` 実装 (ID: 1118)

## 1. 概要 / Summary
[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 1（Step 1-4）として、UTF-8 文字列の `O(n)` `string-ref` 走査による HTTP パース劣化（`O(n^2)`）を回避し、かつネットワークバイトオーダー処理・Hex/Base64 変換を言語標準に則って提供するため、**SRFI 207 (`(srfi 207)`) Bytestrings** および **R7RS-large / R6RS `(scheme bytevector)`** を実装する。

既存の [lib/core/bytevector.scm](../../../../lib/core/bytevector.scm)（`proteus_stdlib.o` 組み込み）には触れず、拡張モジュールとして追加することで `./bootstrap.sh` バイナリ不変性を維持しつつ、[Issue #1115](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md) の動的 `(import ...)` ＆ AOT `.sld` 展開基盤で全 4 インタプリタモード＋AOT ELF から利用可能にする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §2.2 / §4.4 / §7.2](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1115 (Step 1-1: クローズ済み)](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)
- 後続ブロック対象 Issue:
  - [#1119](../../1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)（DSN-38 Step 1-5: M1 最小 HTTP/1.1 Example サーバ E2E 検収 — SRFI 207 によるゼロコピー／`O(n)` HTTP/1.1 ヘッダパースを利用）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/bytevector.scm](../../../../lib/core/bytevector.scm)（参照対象・無変更で `proteus_stdlib.o` 不変性を維持）
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm)（`(scheme base)` 束縛への `bytevector=?` エクスポート補完）
- [x] [lib/core/bytestring.scm](../../../../lib/core/bytestring.scm)（新規作成） — SRFI 207 Bytestrings 全主要手続き（コンストラクタ、Hex/Base64、比較、検索・分割・結合、トリミング、`bytestring-error?`）
- [x] [lib/srfi/207.sld](../../../../lib/srfi/207.sld)（新規作成） — `(srfi 207)` ライブラリ定義 ＆ Traceability ヘッダ
- [x] [lib/core/bytevector_r6rs.scm](../../../../lib/core/bytevector_r6rs.scm)（新規作成） — `(scheme bytevector)` エンディアン指定（big/little/native）16/32/64-bit・任意幅 `uint`/`sint` 読み書き・`u8-list` 変換
- [x] [lib/scheme/bytevector.sld](../../../../lib/scheme/bytevector.sld)（新規作成） — `(scheme bytevector)` ライブラリ定義 ＆ Traceability ヘッダ（R6RS 拡張手続き ＆ `endianness` 構文）
- [x] [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) — `(srfi 207)` ＆ `(scheme bytevector)` インタプリタ静的エクスポート登録
- [x] [mk/sources.mk](../../../../mk/sources.mk) / [mk/build.mk](../../../../mk/build.mk) — `lib/core/bytestring.scm` / `lib/core/bytevector_r6rs.scm` のインタプリタバンドル統合
- [x] [tests/srfi/test_srfi_207.scm](../../../../tests/srfi/test_srfi_207.scm)（新規作成） — SRFI 207 ＆ `(scheme bytevector)` 単体・RFC 4648 Base64・エンディアン・セキュリティ負例テスト
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `test_srfi_207` ターゲット登録（全 4 インタプリタモード ＋ AOT ELF）
- [x] [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) — SRFI 207 ＆ `(scheme bytevector)` サポート状況を `◎` へ更新（Issue `#1118` 紐付け）

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

ネットワーク入力（HTTP ヘッダ／Base64／バイナリプロトコルフレーム）を直接解析する層であるため、以下の脅威と防御要件を必須実装とする：

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-20 / CWE-125**<br>Out-of-Bounds / Invalid Input | 不正 `start`/`end`・負サイズ・境界超過オフセットによる OOB `bytevector-u8-ref`/`set!`、および不正文字・奇数長 Hex・不正 Base64 パディングの黙認 | すべてのスライス・エンディアン数値アクセスで `(<= 0 start end len)` / `(<= (+ index width) len)` を厳格検査する。`hex-string->bytevector` は奇数長・非 16 進文字、`base64->bytevector` は不正文字・不正パディング長を検知して `bytestring-error` を送出する。 |
| **CWE-20**<br>Non-ASCII Truncation | `(bytestring ...)` で 128 以上や負値・256 超整数が暗黙にビット切り捨て (`modulo 256`) される問題 | `char` 引数は ASCII (`<= 127`) のみ許可し、整数は `0..255` 範囲外を即座に拒否する。 |
| **CWE-400**<br>Algorithmic Complexity (`O(n^2)`) | HTTP パースで `string-ref` による `O(n^2)` 走査や、空区切り文字 `bytestring-split` での無限ループ／過大割当 | `bytevector-u8-ref` ベースの `O(n)` 線形走査で実装し、`bytestring-split` / `bytestring-contains` の 1 バイトおよび空区切りエッジケースを有界時間・有界メモリで処理する。 |
| **CWE-190**<br>Signed Integer Overflow / Endianness | `s16`/`s32`/`s64` および `sint` 変換時の符号拡張ミス | 2 の補数符号拡張を厳密に実装し、`uint`/`sint` の負値・範囲外値の `set!` を拒否する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1118-implement-srfi-207-bytestrings-and-scheme-bytevector`

### Phase 1: SRFI 207 (`lib/core/bytestring.scm`, `lib/srfi/207.sld`)
1. **エラー型 ＆ コンストラクタ**:
   - `bytestring-error?`（`'(%srfi-207-bytestring-error msg irritant)`）
   - `bytestring . args`: ASCII 文字 (`0..127`)、ASCII 文字列（非 ASCII 文字があればエラー）、整数 (`0..255`)、`bytevector` を連結した新規 `bytevector` を生成。
   - `make-bytestring list-of-items`, `make-bytestring! bv at list-of-items`, `make-bytestring-generator . args`
   - `bytestring->list bv [start [end]]`（整数/ASCII 文字変換）
2. **Hex ＆ Base64 変換**:
   - `bytevector->hex-string bv` / `hex-string->bytevector str`（小文字 hex 出力、大小文字受理、奇数長・非 hex 文字で `bytestring-error`）
   - `bytevector->base64 bv [digits]` / `base64->bytevector str [digits]`（RFC 4648 標準 `+/` ＋ URL-safe `-_` をオプション `digits` 2 文字文字列でサポート、不正文字・不正長で `bytestring-error`）
3. **比較・検索・分割・結合・置換・トリミング**:
   - `bytestring=?`, `bytestring<?`, `bytestring>?`, `bytestring<=?`, `bytestring>=?`（可変長 2 引数以上対応・辞書順比較）
   - `bytestring-index`, `bytestring-index-right`（述語・整数・文字の 3 形式 `pred/byte/char` サポート、`start`/`end` オプション）
   - `bytestring-break bv pred [start [end]]`, `bytestring-span bv pred [start [end]]`（2 値 `values` 返却）
   - `bytestring-split bv sep [grammar]`, `bytestring-join list-of-bv delim [grammar]`（`'infix`, `'strict-infix`, `'prefix`, `'suffix` 対応）
   - `bytestring-starts-with?`, `bytestring-ends-with?`, `bytestring-contains`
   - `bytestring-replace bv1 bv2 start1 end1 [start2 [end2]]`
   - `bytestring-pad`, `bytestring-pad-right`, `bytestring-trim`, `bytestring-trim-right`, `bytestring-trim-both`
   - **重要制約（`010_library.scm` / AOT 対応）**: 外部テストから `import` される際、R7RS 基本手続き以外の補助関数名が漏れないよう `%srfi207-*` で名前空間を閉じること。

### Phase 2: `(scheme bytevector)` (`lib/core/bytevector_r6rs.scm`, `lib/scheme/bytevector.sld`)
1. **エンディアン構文 ＆ 定数**:
   - `(define-syntax endianness ...)`（`big` -> `'big`, `little` -> `'little`, 他は構文エラー）、`native-endianness`（`(cond-expand (big-endian 'big) (else 'little))`）
2. **固定幅・任意幅エンディアン指定数値アクセス**:
   - `bytevector-s8-ref`, `bytevector-s8-set!`, `bytevector-u8-ref`, `bytevector-u8-set!`
   - `bytevector-u16-ref`, `bytevector-s16-ref`, `bytevector-u16-set!`, `bytevector-s16-set!`, `*-native-ref`, `*-native-set!`
   - `bytevector-u32-ref`, `bytevector-s32-ref`, `bytevector-u32-set!`, `bytevector-s32-set!`, `*-native-ref`, `*-native-set!`
   - `bytevector-u64-ref`, `bytevector-s64-ref`, `bytevector-u64-set!`, `bytevector-s64-set!`, `*-native-ref`, `*-native-set!`
   - `bytevector-uint-ref`, `bytevector-sint-ref`, `bytevector-uint-set!`, `bytevector-sint-set!`
   - `bytevector->u8-list`, `u8-list->bytevector`, `bytevector-fill!`
   - `lib/scheme/bytevector.sld` は `Traceability: docs/ref_r7rs_compliance.md` 付与の上、上記＋R7RS 基本バイトベクタ手続き（`bytevector?`, `make-bytevector`, `bytevector-length`, `bytevector=?`, `bytevector-copy`, `bytevector-copy!`, `utf8->string`, `string->utf8` 等）をエクスポートする。
   - **注意**: `(scheme bytevector)` は `define-syntax endianness` をエクスポートするため、Issue `#1115` で検証済みの `eval.scm` マクロ登録（`%eval-compile-syntax-rules` 等）＋ Pass 010 `define-syntax` 透過エクスポートの双方で `endianness` が動作することを確認する。

### Phase 3: 全実行系統合 ＆ 回帰テスト (`mk/`, `interpreter_large_libs.scm`, `tests/srfi/test_srfi_207.scm`)
1. [mk/sources.mk](../../../../mk/sources.mk) (`PROTEUS_LARGE_LIBS`) および [mk/build.mk](../../../../mk/build.mk)（`proteus_jit_combined.scm` / `proteus_vm_combined.scm`）へ `lib/core/bytestring.scm` と `lib/core/bytevector_r6rs.scm` を追加する。
2. [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) へ `'(srfi 207)` および `'(scheme bytevector)`（`endianness` 構文ルール含む）を登録する。
3. `tests/srfi/test_srfi_207.scm` を作成し、以下を全 4 インタプリタモード＋AOT ELF で検証する：
   - `bytestring` / `make-bytestring` / `bytestring->list` / 非 ASCII・範囲外エラー負例
   - `bytevector->hex-string` / `hex-string->bytevector`（奇数長・不正 hex 負例含む）
   - `bytevector->base64` / `base64->bytevector`（RFC 4648 ベクタ `"foo"`, `"foobar"`, バイナリ、URL-safe `-_`, 不正 Base64 負例含む）
   - `bytestring=?`/`<?`、`bytestring-index`/`index-right`、`bytestring-break`/`span`、`bytestring-split`（HTTP/1.1 ヘッダ行・`\r\n` 分割）、`bytestring-join`、`bytestring-starts-with?`/`ends-with?`、`bytestring-replace`、`bytestring-trim*`
   - `(scheme bytevector)`: `endianness` (`big`/`little`), `native-endianness`, `u16`/`s16`/`u32`/`s32`/`u64`/`s64` 往復（負数 2 の補数・ネットワークビッグエンディアン `0x12345678` 検証）、`uint`/`sint`、`bytevector->u8-list` / `u8-list->bytevector`、境界外負例。
4. [mk/test_runtime.mk](../../../../mk/test_runtime.mk) へ `test_srfi_207` ターゲットを追加する。

### Phase 4: ドキュメント同期 ＆ 品質ゲート
- [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) の `(scheme bytevector)` 行および **SRFI 207** 行を `◎`（Issue `#1118`）へ更新し、全品質ゲートを実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] SRFI 207 主要 API（`bytestring`, `make-bytestring`, `bytestring->list`, `bytestring=?`, `bytestring<?`, `bytestring-index`, `bytestring-index-right`, `bytestring-break`, `bytestring-span`, `bytestring-split`, `bytestring-join`, `bytestring-starts-with?`, `bytestring-ends-with?`, `bytestring-replace`, `bytevector->hex-string`, `hex-string->bytevector`, `bytevector->base64`, `base64->bytevector`, `bytestring-error?`）が実装されること
- [x] `(scheme bytevector)` の 16/32/64-bit エンディアン指定数値読み書き（`endianness`, `native-endianness`, `bytevector-s8/u16/s16/u32/s32/u64/s64-ref`/`set!`, `bytevector-uint/sint-ref`/`set!`, `bytevector->u8-list`/`u8-list->bytevector`）が実装されること
- [x] 第 4 節のセキュリティ要件（境界検査、非 ASCII/範囲外バイト拒否、奇数長/不正 Hex・不正 Base64 拒否、`O(n)` バイト走査）が負例テストを含め検証されること
- [x] AOT (`--target=elf`) ＆ 全 4 インタプリタモード（`tiered`/`trace`/`eval`/`proteus-cng`/`proteus-vm`）で `make test_srfi_207` が PASS し、[docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) 更新後、以下すべての品質ゲートを通過すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr && make test_lint_sexpr`
  - `make test_r7rs_traceability`
  - `make check_scheme_no_diff`
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm build/proteus_stdlib_gc.o && make test_r7rs_jit_cng`
  - `make test_srfi_207` ＆ `make test_fast`
  - `bash .githooks/pre-commit`
