---
ID: 1119
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-15
---

# [FEAT/ENH] DSN-38 Step 1-5: SRFI 19 (UTC 日時) ＆ SRFI 27 (getrandom 乱数) 実装 ＆ M1 最小 HTTP/1.1 Example サーバ E2E 検収 (ID: 1119)

## 1. 概要 / Summary
[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 1（Step 1-5）として、HTTP レスポンスヘッダ（RFC 9110 `Date:` / `Last-Modified:`）向けの **SRFI 19 (`(srfi 19)`) UTC 日時サブセット** およびセッション/トークン生成向けの **SRFI 27 (`(srfi 27)`) `getrandom` 連携乱数** を実装する。

あわせて Stage 1 の総仕上げ（マイルストーン **M1**）として、L4 TCP (`examples/tcp/minimal_echo_server.scm`) と明確に分離された L7 HTTP/1.1 最小リファレンス実装 `examples/http/minimal_http_server.scm` および `examples/README.md` を作成し、全 4 インタプリタ実行経路＋AOT (`--target=elf` + `build/proteus_stdlib_gc.o`) による Single-Source Dual Execution E2E 検収を実施する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.5 / §7.2 / §7.5 / §7.6](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1115 (Step 1-1: クローズ済み)](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)
  - [Issue #1116 (Step 1-2: クローズ済み)](1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md)
  - [Issue #1117 (Step 1-3: クローズ済み)](1117-implement-srfi-170-posix-api-essential-subset.md)
  - [Issue #1118 (Step 1-4: クローズ済み)](1118-implement-srfi-207-bytestrings-and-scheme-bytevector.md)
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/posix.scm](../../../../lib/core/posix.scm) — Linux x86-64 (`318`) / AArch64 (`278`) `sys-getrandom` 追加
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm) — `%build-proteus-runtime-bindings` への `sys-getrandom` 登録
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — `run-cng-execute-opts` シンボル保持リスト更新
- [x] [lib/core/time_srfi19.scm](../../../../lib/core/time_srfi19.scm)（新規作成） — SRFI 19 UTC 時刻・日付・RFC 9110 IMF-fixdate / ISO-8601 フォーマット＆パース
- [x] [lib/srfi/19.sld](../../../../lib/srfi/19.sld)（新規作成） — `(srfi 19)` ライブラリ定義 ＆ Traceability ヘッダ
- [x] [lib/core/random.scm](../../../../lib/core/random.scm)（新規作成） — SRFI 27 `getrandom` シード・決定論的 PRNG ソース・`random-integer`/`random-real`
- [x] [lib/srfi/27.sld](../../../../lib/srfi/27.sld)（新規作成） — `(srfi 27)` ライブラリ定義 ＆ Traceability ヘッダ
- [x] [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) — `(srfi 19)` ＆ `(srfi 27)` インタプリタ静的エクスポート登録
- [x] [mk/sources.mk](../../../../mk/sources.mk) / [mk/build.mk](../../../../mk/build.mk) — `lib/core/time_srfi19.scm` / `lib/core/random.scm` のインタプリタバンドル統合
- [x] [examples/http/minimal_http_server.scm](../../../../examples/http/minimal_http_server.scm)（新規作成） — M1 Single-Source Dual Execution HTTP/1.1 最小サーバ
- [x] [examples/README.md](../../../../examples/README.md)（新規作成） — L4 TCP / L7 HTTP Example のビルド・実行ガイド
- [x] [tests/srfi/test_srfi_19.scm](../../../../tests/srfi/test_srfi_19.scm) / [tests/srfi/test_srfi_27.scm](../../../../tests/srfi/test_srfi_27.scm)（新規作成） — SRFI 19 / SRFI 27 単体・セキュリティ負例テスト
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `test_srfi_19_27_m1` ターゲット登録（SRFI 19/27 4 モード＋AOT ELF ＋ M1 Dual Execution HTTP/1.1 Keep-Alive E2E）
- [x] [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) — **SRFI 19** ＆ **SRFI 27** 行を `◎` へ更新（Issue `#1119` 紐付け）

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

乱数エントロピー・日時解析・公開 HTTP/1.1 サーバ実装を含むため、以下の脅威と防御要件を必須実装とする：

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-338**<br>Weak PRNG / Insufficient Entropy | 時刻シードのみによる予測可能な乱数生成、または `getrandom` の `EINTR` / 短読み出し時の未初期化シード | Linux `getrandom` システムコール（x86-64: `318`, AArch64: `278`）を `EINTR` 再試行・全バイト充填ループで呼び出し、`random-source-randomize!` で真のカーネルエントロピーを取得する（全ソース共有ではなく状態セル独立）。 |
| **CWE-20**<br>Invalid Bounds / Malformed Date | `random-integer` への `n <= 0` 指定、または `string->date` への不正月名・存在しない日付（例: `month=13`, `day=32`）の黙認 | `random-integer` は正の正確整数のみ受理し、`<= 0` を即時エラー拒否。`string->date` は月/日/時/分/秒範囲を厳格検査する。 |
| **CWE-400 / CWE-444**<br>Header Exhaustion / HTTP Request Smuggling | `minimal_http_server.scm` への無限大ヘッダ送信によるメモリ枯渇（OOM / GC 肥大）、または不正リクエストライン・多重 `Content-Length` | ヘッダ総量上限（`8192` バイト）超過時は **`431 Request Header Fields Too Large`** または `400 Bad Request` を返して接続を閉じ、異常ソケット切断時は `MSG_NOSIGNAL`＋`guard` で無停止継続する。 |
| **GC Safety**<br>Copying GC Pointer Movement | `sys-getrandom` 実行中のバイトベクタアドレス移動、および M1 サーバ長時間 Keep-Alive ループでのヒープ肥大 | `sys-getrandom` は `#1116` の `%posix-buf-ptr` 経由でゼロアロケーション呼び出しを行う。E2E 検証では連続 Keep-Alive 処理後のヒープ生存を確認する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example`

### Phase 1: `sys-getrandom` システムコール基盤 ([lib/core/posix.scm](../../../../lib/core/posix.scm), [lib/core/eval.scm](../../../../lib/core/eval.scm), [src/driver/jit.scm](../../../../src/driver/jit.scm))
1. `(cond-expand ((or aarch64 arm64) (define *sys-getrandom* 278)) (else (define *sys-getrandom* 318)))` を追加する。
2. `(define (sys-getrandom buf len flags) ...)` を `%posix-buf-ptr` 経由のゼロアロケーション実装で追加し（`scripts/lint_sexpr.py` 準拠）、[lib/core/eval.scm](../../../../lib/core/eval.scm) の `%build-proteus-runtime-bindings` および [src/driver/jit.scm](../../../../src/driver/jit.scm) 保持リストへ登録する。

### Phase 2: SRFI 19 (UTC 日時) ＆ SRFI 27 (乱数) 実装
1. **SRFI 19 (`lib/core/time_srfi19.scm`, `lib/srfi/19.sld`)**:
   - 定数・型: `time-utc`, `time-monotonic`, `time-duration`, `make-time`, `time?`, `time-type`, `time-second`, `time-nanosecond`, `set-time-type!`, `set-time-second!`, `set-time-nanosecond!`, `copy-time`。
   - 現在時刻・比較・演算: `current-time` (`[type]`: `sys-clock-gettime-realtime` / `sys-clock-gettime-monotonic` 連携), `time=?`, `time<?`, `time>?`, `time<=?`, `time>=?`, `time-difference`, `add-duration`, `subtract-duration`（ナノ秒正規化付き）。
   - 日付レコード・UTC 相互変換（Howard Hinnant 式またはグレゴリオ暦シリアル日変換でうるう年・1970 年エポック前後を正確変換）：
     - `make-date`, `date?`, `date-nanosecond`, `date-second`, `date-minute`, `date-hour`, `date-day`, `date-month`, `date-year`, `date-zone-offset`, `date-week-day`, `date-year-day`。
     - `time-utc->date`, `date->time-utc`, `current-date` (`[tz-offset]`)。
   - フォーマット・パース:
     - `date->string date [format-str]`: RFC 9110 IMF-fixdate (`"~a, ~d ~b ~Y ~H:~M:~S GMT"`) および ISO-8601 (`"~Y-~m-~dT~H:~M:~SZ"`) 含む SRFI 19 書式指定子（`~a`, `~A`, `~b`, `~B`, `~d`, `~e`, `~H`, `~m`, `~M`, `~S`, `~Y`, `~y`, `~z`, `~~`）。
     - `string->date input-str template-str`: IMF-fixdate および ISO-8601 パース＋範囲検証。
2. **SRFI 27 (`lib/core/random.scm`, `lib/srfi/27.sld`)**:
   - 62-bit fixnum 上でもオーバーフローせず 64-bit 乱数品質を保てる `(x0 . x1)` ペア状態（2×31-bit または SplitMix/XorShift 系）または bytevector 状態による `random-source`。
   - `make-random-source`, `random-source?`, `default-random-source`, `random-source-state-ref`, `random-source-state-set!`, `random-source-randomize!`（`sys-getrandom` + `EINTR` 再試行＋完全充填ループ）, `random-source-pseudo-randomize!`（`i`, `j` から決定的状態設定）, `random-source-make-integers`, `random-source-make-reals`, `random-integer`, `random-real`。
3. **全実行系統合**:
   - [mk/sources.mk](../../../../mk/sources.mk)・[mk/build.mk](../../../../mk/build.mk)・[src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) へ `lib/core/time_srfi19.scm` / `lib/core/random.scm` および `'(srfi 19)` / `'(srfi 27)` を登録する。

### Phase 3: M1 HTTP/1.1 Example サーバ・ドキュメント・E2E 検収
1. **`examples/http/minimal_http_server.scm`**:
   - `(import (scheme base) (scheme write) (scheme process-context) (srfi 106) (srfi 207) (srfi 19) (srfi 27) (scheme json))` を用い、単一ソースで 4 インタプリタモードと AOT ELF の双方で無改変動作させる。
   - HTTP/1.1 リクエスト行＆ヘッダパース（SRFI 207 `bytevector-u8-ref` / `bytestring-*` ベース、ヘッダ上限 `8192B`）、`Connection: close` / HTTP/1.0 判定、Keep-Alive 同一 TCP 接続での複数リクエスト連続処理、`Date:` ヘッダ（SRFI 19 `date->string` IMF-fixdate）、`/`, `/health`, `/json`（SRFI 27 nonce 付き JSON 応答）、`400` / `404` / `431` 応答を実装する。CLI `[port [max-conns]]` 対応・`LISTENING <port>` 出力。
2. **`examples/README.md`**:
   - [tcp/minimal_echo_server.scm](../../../../examples/tcp/minimal_echo_server.scm) および `http/minimal_http_server.scm` の目的・標準インポート構成・インタプリタ (`bin/proteus`, `bin/proteus-vm`, `bin/proteus-cng`) および AOT (`build/proteus-modular --target=elf`) 実行手順を記載する（相対パス厳守）。
3. **テスト・Makefile 統合**:
   - `tests/srfi/test_srfi_19.scm`, `tests/srfi/test_srfi_27.scm` を作成し、全 4 インタプリタモード＋AOT ELF で単体・負例検証する。
   - [mk/test_runtime.mk](../../../../mk/test_runtime.mk) に `test_srfi_19_27_m1` ターゲットを追加し、上記単体テストに加え **`minimal_http_server.scm` の AOT ELF 版および `bin/proteus-vm` インタプリタ版双方**を起動して Keep-Alive 連続 HTTP/1.1 リクエスト（`GET /`, `GET /health`, `GET /json`, `404`, `Connection: close`）および `minimal_echo_server` との動作一致を自動 E2E 検証する。

### Phase 4: ドキュメント同期 ＆ 品質ゲート
- [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) の **SRFI 19** および **SRFI 27** を `◎`（Issue `#1119`）へ更新し、全品質ゲートを実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Linux `sys-getrandom`（x86-64: `318`, AArch64: `278`）が [lib/core/posix.scm](../../../../lib/core/posix.scm)・[lib/core/eval.scm](../../../../lib/core/eval.scm)・[src/driver/jit.scm](../../../../src/driver/jit.scm) へ追加され、`lint_sexpr.py` を通過すること
- [x] SRFI 19 UTC サブセット（`current-time`, `time-utc`, `time-monotonic`, `time-utc->date`, `date->time-utc`, `date-*`, `date->string`, `string->date`：RFC 9110 IMF-fixdate / ISO-8601 対応）が全 4 インタプリタモード＋AOT ELF で動作すること
- [x] SRFI 27（`default-random-source`, `make-random-source`, `random-integer`, `random-real`, `random-source-randomize!` (`getrandom` 連携), `random-source-pseudo-randomize!`, state save/restore）が全 4 インタプリタモード＋AOT ELF で動作し、`n <= 0` 負例が拒否されること
- [x] `examples/http/minimal_http_server.scm`（および `examples/tcp/minimal_echo_server.scm`・`examples/README.md`）を無改変で 4 インタプリタモードと AOT (`--target=elf` + `build/proteus_stdlib_gc.o`) の双方で起動でき、Keep-Alive 連続リクエスト（`/`, `/health`, `/json`, `Date:` ヘッダ、404/400/431、相手切断耐性）の M1 E2E テストが 100% PASS すること
- [x] [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) 更新後、以下すべての品質ゲートを最終修正後に実行して 100% PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr && make test_lint_sexpr`
  - `make test_r7rs_traceability`
  - `make check_scheme_no_diff`
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm build/proteus_stdlib_gc.o && make test_r7rs_jit_cng`
  - `make test_srfi_19_27_m1` ＆ `make test_fast`
  - `bash .githooks/pre-commit`
