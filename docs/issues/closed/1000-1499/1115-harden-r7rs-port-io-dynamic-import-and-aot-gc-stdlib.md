---
ID: 1115
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-15
---

# [FEAT/ENH] DSN-38 Step 1-1: R7RS-small ポート I/O ストリーム堅牢化・インタプリタ動的 import ＆ 既存 R7RS-large 統合・AOT GC 有効 stdlib 整備 (ID: 1115)

## 1. 概要 / Summary
[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 1（Step 1-1）として、後続の SRFI 106 ソケット層・SRFI 170 POSIX API・SRFI 207 / bytevector・HTTP/1.1 サーバ実装の基盤となる以下 4 点を整備する：

1. **Part A — R7RS-small §6.13 ポート I/O ストリーム堅牢化**（[lib/core/port.scm](../../../../lib/core/port.scm)）：`sys-write` の short-write 再送ループ、`EINTR` (`-4`) リトライ、`EOF` (`0`) と `-EAGAIN` (`-11`) / 致命的負 `errno` の厳密分離、非ブロック部分読み出し `port-read-some-bytevector!`, および共有クローズ状態セル付き FD ポートコンストラクタ（`%open-fd-input-port` / `%open-fd-output-port`）の実装。
2. **Part B — インタプリタ動的 `(import ...)` 実装 ＆ 既存 R7RS-large 統合**：全 4 インタプリタ実行経路（`bin/proteus` の `tiered` / `trace` / `eval`、`bin/proteus-vm`、`bin/proteus-cng`）で R7RS §5.2/§5.6 `(import iset ...)`（`only` / `except` / `prefix` / `rename` および `-I`/`-A` ロードパス連動による外部 `.sld` 解決）を動作させ、既に `lib/core/` に実装済みの R7RS-large / SRFI モジュール（`charset`, `json`, `regex`, `text`, `flexvector` 等）を結合・`%lookup-library-exports` へ登録する。
3. **Part C — AOT GC 有効標準ライブラリ (`build/proteus_stdlib_gc.o`) ＆ シンボル衝突解消**：`(!gc none)` なしの `build/proteus_stdlib_gc.o` を整備し、`driver.scm` が `gc-mode` に応じて `proteus_stdlib.o` と自動選択・リンクするようにする。同時に Pass 010（[src/frontends/scheme/010_library.scm](../../../../src/frontends/scheme/010_library.scm)）で stdlib 内蔵済みライブラリの二重定義による ELF リンク時シンボル衝突を防ぎ、分割コンパイル時の GC ヒープ・ポートパラメータセル初期化を保証する。
4. **Part D — 回帰・単体・結合テスト整備**：上記 Part A〜C を検証する単体テストおよび 4 インタプリタモード＋AOT ELF 結合テストを追加する。

本 Issue は [#1116](../../1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md)（SRFI 106）、[#1117](../../1117-implement-srfi-170-posix-api-essential-subset.md)（SRFI 170）、[#1118](../../1118-implement-srfi-207-bytestrings-and-scheme-bytevector.md)（SRFI 207 / `scheme/bytevector`）、および [#1119](../../1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)（SRFI 19/27 / M1 HTTP Example）の前提基盤（ブロッキング依存元）である。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.1 / §4.7 / §7.2](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)
- 後続ブロック対象 Issue:
  - [#1116](../../1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md)（DSN-38 Step 1-2: SRFI 106 Basic Socket Interface & TCP Echo Example）
  - [#1117](../../1117-implement-srfi-170-posix-api-essential-subset.md)（DSN-38 Step 1-3: SRFI 170 POSIX API）
  - [#1118](../../1118-implement-srfi-207-bytestrings-and-scheme-bytevector.md)（DSN-38 Step 1-4: SRFI 207 & `scheme/bytevector`）
  - [#1119](../../1119-implement-srfi-19-utc-time-srfi-27-random-and-m1-http-example.md)（DSN-38 Step 1-5: SRFI 19/27 & M1 HTTP/1.1 Example）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/port.scm](../../../../lib/core/port.scm)
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm)
- [x] [lib/core/charset.scm](../../../../lib/core/charset.scm), [lib/core/json.scm](../../../../lib/core/json.scm), [lib/core/regex.scm](../../../../lib/core/regex.scm), [lib/core/text.scm](../../../../lib/core/text.scm), [lib/core/flexvector.scm](../../../../lib/core/flexvector.scm)（インタプリタ結合・エクスポート登録対象）
- [x] [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm)（新規作成：インタプリタ向け R7RS-large エクスポートテーブル）
- [x] [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm)
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm)
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [src/core/helpers.scm](../../../../src/core/helpers.scm)（`-I`/`-A` ロードパス状態・組み込みライブラリ判定整合）
- [x] [src/driver/entries/stdlib_entry.scm](../../../../src/driver/entries/stdlib_entry.scm)（参照・無変更保証対象）
- [x] [src/driver/entries/stdlib_gc_entry.scm](../../../../src/driver/entries/stdlib_gc_entry.scm)（新規作成）
- [x] [src/frontends/scheme/010_library.scm](../../../../src/frontends/scheme/010_library.scm)
- [x] [src/frontends/scheme/110_closure_convert.scm](../../../../src/frontends/scheme/110_closure_convert.scm)（トップレベル変数エイリアス呼び出し判定修正）
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk)
- [x] [tests/runtime/test_port_stream_io.scm](../../../../tests/runtime/test_port_stream_io.scm), [tests/runtime/test_port_stream_pipe_aot.scm](../../../../tests/runtime/test_port_stream_pipe_aot.scm), [tests/r7rs/test_dynamic_import.scm](../../../../tests/r7rs/test_dynamic_import.scm), [tests/runtime/test_aot_gc_stdlib.scm](../../../../tests/runtime/test_aot_gc_stdlib.scm), `tests/fixtures/acme/`（新規作成）

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

本 Issue は外部 `.sld` ロードおよび低水準ストリーム FD 制御を追加・改修するため、以下の脅威と防御要件を必須実装とする：

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-22**<br>Path Traversal | `(import (.. .. etc passwd))` や悪意あるセグメント、NUL バイト (`\x00`) による `-I`/`-A` ロードパス外ファイルの任意読み込み | `.sld` パス解決前にライブラリ名各セグメントを厳格検証し、空文字・`\x00`・`/`・`\`・`.`・`..` を含む要素を即座に拒否（エラー送出）する。`.sld` 内 `(include ...)` もリポジトリ/インクルードルート外逸脱を防止する。 |
| **CWE-400**<br>Resource Exhaustion / Infinite Loop | 循環 `import` や深すぎる `define-library` 連鎖によるスタックオーバーフロー・無限再帰、および応答しない FD での `sys-write` 無限スピン | ロード中ライブラリ集合による循環検出と最大ネスト深度上限（例: `max-depth = 64`）を強制する。`sys-write` 再送ループでは連続 0 バイト書き込み（progress=0）や致命的負値時にスピンせず I/O エラーを送出する。 |
| **CWE-754 / CWE-391**<br>Unchecked Error / Conflated EOF | `sys-write` 戻り値無視による静かなデータ欠損、`sys-read` の `-EAGAIN` (`-11`) や `-EBADF` (`-9`) / `-ECONNRESET` (`-104`) を正常 EOF (`0`) と誤認 | `sys-write` は全バイト完了またはエラーまでループ監視し、`EINTR` (`-4`) のみ再試行する。`sys-read` は `0` (EOF)・`-4` (`EINTR` リトライ)・`-11` (`EAGAIN` -> `'would-block` / `#f` 返却)・その他 `< 0` (`file-error` 送出) を厳密分離する。 |
| **CWE-416 / CWE-675**<br>Double-Close / FD Reuse Hijack | ソケット等の双方向 FD（入力ポートと出力ポートで同一 FD を共有）で双方を `close-port` した際に発生する FD 二重クローズや他スレッド新規 FD の誤クローズ | `%open-fd-input-port` / `%open-fd-output-port` に明示的 `close-fd?` フラグまたは共有ミュータブル参照カウントセル（1 要素ベクタ等）を導入し、FD の `sys-close` が高々 1 回のみ実行されることを保証する。 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib`

### Phase 1: `lib/core/port.scm` ストリーム I/O 堅牢化 ＆ FD ポートコンストラクタ追加
1. **低水準 `sys-write` / `sys-read` ラッパ導入**:
   - [lib/core/port.scm](../../../../lib/core/port.scm) に `%port-write-all-fd` を追加し、`sys-write` の戻り値 `n` を検査する：
     - `n > 0`: 書き込み済みオフセットを `n` 進め、残バイト数が `0` になるまでループ（short-write 再送）。
     - `n == -4` (`EINTR`): 再試行（シグナル割り込み復帰）。
     - `n == 0` または `n < 0`（`-32` `EPIPE`, `-104` `ECONNRESET`, `-11` `EAGAIN` 等）: 無限スピン防止のためゼロ進捗／エラーを検知し、致命的 `errno` は R7RS `file-error` を送出する（`-11` `EAGAIN` は上位要件に従い非ブロック通知またはリトライ上限付きエラー化）。
   - `%port-read-fd` を追加し、単一 `sys-read` を実行して `-4` (`EINTR`) のみ再試行、戻り値 `0`（clean EOF）、`-11` (`EAGAIN` -> `'would-block` 等）、その他 `< 0`（`file-error` 送出）を明確に分類する。
2. **既存書き込み/読み込み経路の堅牢化**:
   - `port-flush-output`, `port-write-char`, `port-write-string-range`, `port-write-bytevector-range`（現状 `sys-write` 戻り値を破棄している全箇所）を `%port-write-all-fd` 経由へ置き換える。
   - `port-read-char` および `port-peek-char` が `ret <= 0` をすべて `(eof-object)` とみなしている箇所を修正し、`0` のみ `(eof-object)`、`-4` は再試行、他の `< 0` は `file-error` を送出するようにする。
   - 従来のバイト単位ループ読み出しである `port-read-bytevector!`（通常ファイル向けに `count` 到達まで読む仕様）を維持しつつ、HTTP/TCP ストリームの Keep-Alive 接続でブロッキングハングしない単一 `sys-read` 部分読み出しプリミティブ **`port-read-some-bytevector!`**（読み取った実バイト数・`(eof-object)`・非ブロック `'would-block` を返す）を新設する。
3. **FD バックエンドバイナリポートコンストラクタの追加**:
   - 後続 [#1116](../../1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md)（SRFI 106 `socket-input-port` / `socket-output-port`）向けに `%open-fd-input-port` および `%open-fd-output-port` を追加する。引数として `(fd [close-fd? | shared-close-cell])` を受け取り、共有クローズセル（参照カウントデクリメントで `0` 到達時のみ `sys-close`）による二重クローズ防止を実装する。
4. **自己ホスティング制約の遵守**:
   - [lib/core/port.scm](../../../../lib/core/port.scm) への変更は `scripts/lint_sexpr.py`（2 引数 `+`/`*`、first-class `car`/`cdr` 禁止等）および `make verify_zero_gauche`、`make check_scheme_no_diff`（コンパイラ自己出力不変）を完全に満たすこと。

### Phase 2: インタプリタ動的 `(import ...)` 実装 ＆ 既存 R7RS-large ライブラリ統合
1. **既存未結合 R7RS-large コアモジュールの結合**（[mk/sources.mk](../../../../mk/sources.mk), [mk/build.mk](../../../../mk/build.mk)）:
   - [lib/core/charset.scm](../../../../lib/core/charset.scm), [lib/core/json.scm](../../../../lib/core/json.scm), [lib/core/regex.scm](../../../../lib/core/regex.scm), [lib/core/text.scm](../../../../lib/core/text.scm), [lib/core/flexvector.scm](../../../../lib/core/flexvector.scm) のトップレベル定義名衝突有無を監査し、`PROTEUS_LARGE_LIBS`（またはインタプリタ向けバンドル定義）へ追加する（いずれも `lint_sexpr.py` 通過確認済み）。
   - [mk/build.mk](../../../../mk/build.mk) の `build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` に上記モジュール群を取り込む。
2. **共通動的 `(import ...)` 解決エンジンの実装**（[lib/core/eval.scm](../../../../lib/core/eval.scm)）:
   - `%lookup-library-exports` を現状の R7RS-small 16 種＋`box`/`comparator` 限定から拡充し、結合済み R7RS-large / SRFI 群（`(scheme hash-table)`/`(srfi 69)`/`(srfi 125)`, `(scheme json)`/`(srfi 180)`, `(scheme regex)`/`(srfi 115)`, `(scheme list)`/`(srfi 1)`, `(scheme charset)`/`(srfi 14)`, `(scheme format)`/`(srfi 28)`/`(srfi 48)`, `(scheme sort)`/`(srfi 95)`/`(srfi 132)`, `(scheme bitwise)`/`(srfi 151)`, `(scheme vector)`/`(srfi 133)`, `(scheme ephemeron)`/`(srfi 124)`, `(scheme text)`/`(srfi 135)`, `(scheme flexvector)`/`(srfi 214)` 等）のエクスポートテーブルを網羅登録する。
   - 共通手続き `%eval-import-sets!` を実装する：
     - `%resolve-import-set` により `only` / `except` / `prefix` / `rename` 変換を適用する。
     - 未登録ライブラリはライブラリ名検証（CWE-22）後に `proteus-resolve-load-path`（`-I` / `-A` パス連動）で `.sld` を探索し、循環・深度上限（CWE-400）を検査した上で `define-library` 内の `export` / `import` / `begin` / `include` / `include-ci` / `cond-expand` を評価・キャッシュする。
     - `(include ...)` パス解決では `.sld` 相対（例: `../core/json.scm`）とリポジトリルート相対（例: `lib/core/hashtable.scm`）の双方をサポートする。
     - 解決した公開シンボルを `glob-env` へバインドする。
   - `%eval-core`（`cond-expand` ハンドラ直後）に `((eq? head 'import) ...)` 分岐を追加する。
3. **VM バイトコード経路の no-op 解消**（[src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm), [src/driver/vm_main.scm](../../../../src/driver/vm_main.scm)）:
   - [src/vm/bytecode_compiler.scm](../../../../src/vm/bytecode_compiler.scm) の `((eq? head 'import) (%vm-emit-const! cs (if #f #f)))`（現状 no-op）を修正し、`define-syntax` 処理と対称にコンパイル時およびロード時双方で `%eval-import-sets!` を `glob-env` に適用する。
   - `.ubc` キャッシュシリアライズ経路（`%ubc-compile-entries` 等）でもインポートされた束縛が欠落しないことを確認・対応する。
4. **`proteus-cng` および `proteus` (`tiered`/`trace`/`eval`) の連携**（[src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm), [src/driver/jit.scm](../../../../src/driver/jit.scm)）:
   - [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm) において、`frontend-validate-forms-imports!` / `frontend-env-add-import!` が `fenv` 記録のみで終わっていた箇所を改修し、解決された束縛を `r7rs-env` / SSOT フォールバック環境へ同期する。また `run-cng-execute-opts` のホストエクスポートマップが新規バンドル stdlib シンボルを DCE で誤削除しないよう維持する。
   - [src/driver/jit.scm](../../../../src/driver/jit.scm)（`tiered` / `trace` / `eval`）で `-I`/`-A` 探索パスおよび `(import ...)` 評価が一貫して動作することを確認する。

### Phase 3: AOT GC 有効 stdlib (`build/proteus_stdlib_gc.o`) ＆ Pass 010 シンボル衝突解消
1. **GC 有効 stdlib エントリとターゲット追加**（`src/driver/entries/stdlib_gc_entry.scm`, [mk/build.mk](../../../../mk/build.mk)）:
   - [src/driver/entries/stdlib_entry.scm](../../../../src/driver/entries/stdlib_entry.scm) と同じ内蔵ライブラリ群を含みつつ `(!gc none)` を含まない `src/driver/entries/stdlib_gc_entry.scm` を新規作成する。
   - 従来の `build/proteus_stdlib.o`（`(!gc none)`）は `./bootstrap.sh` および `make check_scheme_no_diff` のために**一切変更せず維持**する。
   - [mk/build.mk](../../../../mk/build.mk) に `build/proteus_stdlib_gc.o` ビルドターゲットを追加する（`(!gc none)` を付与せず、`(!module #t)` 等を設定）。
   - **重要ピットフォール対策（クロスオブジェクト初期化）**: [mk/test_runtime.mk](../../../../mk/test_runtime.mk) に既知注記がある通り、分割コンパイルでユーザ ELF オブジェクトと stdlib オブジェクトを別個にリンクする構成では、`*current-input-port-cell*` / `*current-output-port-cell*` / `*current-error-port-cell*` 等のポートパラメータセルや GC ヒープ状態（`gc-from` / `gc-nursery-base` 等）の初期化順不整合が生じ得る。`build/proteus_stdlib_gc.o` の初期化エントリ（`proteus_stdlib_init` 等）でユーザコード実行前に GC 状態と標準ポートパラメータセルが確実に共有・初期化されることを実装・検証する。
2. **ドライバの `gc-mode` 別自動リンク切替**（[src/driver/driver.scm](../../../../src/driver/driver.scm)）:
   - [src/driver/driver.scm](../../../../src/driver/driver.scm) の `find-proteus-stdlib-object`（既存の重複分岐を整理）を `gc-mode` 引数付きの `find-proteus-stdlib-object-for-gc` へリファクタリングする：
     - `gc-mode` が `'none` の場合：`PROTEUS_STDLIB` / `build/proteus_stdlib.o` を選択。
     - GC 有効モード（`'all` / `'generational` 等）の場合：`PROTEUS_STDLIB_GC` / `build/proteus_stdlib_gc.o` を選択（未ビルド時は明確なエラーメッセージで案内）。
   - [src/driver/driver.scm](../../../../src/driver/driver.scm) のリンク呼び出し箇所へ `gc-mode` を渡す。
3. **Pass 010 シンボル衝突防止 ＆ パス解決統一**（[src/frontends/scheme/010_library.scm](../../../../src/frontends/scheme/010_library.scm)）:
   - `stdlib_entry.scm` / `stdlib_gc_entry.scm` に既に焼き込まれているライブラリ集合を `*aot-stdlib-baked-libraries*` として定義する（`hash-table`/`srfi 69`/`125`, `list`/`srfi 1`, `comparator`/`srfi 128`, `format`/`srfi 28`/`48`, `sort`/`srfi 95`/`132`, `bitwise`/`srfi 151`, `vector`/`srfi 133`, `box`/`srfi 111`, `ephemeron`/`srfi 124`）。
   - これら焼き込み済みライブラリの `(import ...)` 展開時は本体定義を再生成せず（`proteus_fn_*` シンボル重複による ELF リンクエラー防止）、`prefix` / `rename` 等で `loc-name != exp-name` の場合のみエイリアス `(define <loc-name> <exp-name>)` を出力する。
   - Pass 010 の `.sld` 内 `(include ...)` パス解決も `.sld` 相対（`../core/json.scm` 等）とリポジトリルート相対（`lib/core/hashtable.scm` 等）の双方を一貫解決し、未焼き込みライブラリ（`json`, `regex`, `text`, `flexvector`, `charset`, および今後の `106`/`170`/`207`/`19`/`27`）がオンデマンド展開できるようにする。

### Phase 4: 単体・統合・4 モード＋AOT 回帰テストの追加
- **ポート I/O 単体テスト**（`tests/runtime/` または `tests/r7rs/`）:
  - パイプを用いた大量書き込み（short-write 再送ループ）検証。
  - `port-read-some-bytevector!` の部分読み出し、Clean EOF (`0`)、非ブロック `-EAGAIN`、閉鎖済み FD 読み書き時の `file-error` 送出検証。
  - `%open-fd-input-port` / `%open-fd-output-port` 共有クローズセルで二重クローズが発生しないことの検証。
- **動的 `(import ...)` ＆ R7RS-large 結合テスト**:
  - `only` / `except` / `prefix` / `rename`、`-I` 指定カスタム `.sld` の解決、CWE-22 不正パス拒否、CWE-400 循環 `import` 拒否、および `(import (scheme hash-table) (scheme json) (scheme regex) (scheme charset) (scheme text) (scheme flexvector))` を全 4 インタプリタモード（`proteus --mode=tiered`, `--mode=trace`, `--mode=eval`, `proteus-vm`, `proteus-cng`）と AOT (`--target=elf`) で実行・検証する。
- **AOT GC 有効 stdlib 結合テスト**:
  - `--target=elf`（既定 GC 有効）で `build/proteus_stdlib_gc.o` をリンクした実行バイナリを生成し、stdlib 経由の大規模アロケーション＋複数回 GC 回収＋`current-output-port` パラメータ利用＋`(import (scheme hash-table) (scheme json))` がシンボル衝突や OOM なく完走することを確認する。
- [mk/test_runtime.mk](../../../../mk/test_runtime.mk) へ新規テストターゲットを登録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] [lib/core/port.scm](../../../../lib/core/port.scm) にて `sys-write` short-write 再送、`EINTR` (`-4`) 再試行、`EOF` (`0`)・`-EAGAIN` (`-11`)・致命的 `errno` (`< 0`) の厳密分離、`port-read-some-bytevector!`、および共有クローズセル対応 `%open-fd-input-port` / `%open-fd-output-port` が動作し単体テストを通過すること
- [x] 第 4 節のセキュリティ防御要件（CWE-22 不正ライブラリ名拒否、CWE-400 循環/深度上限/ゼロ進捗スピン防止、CWE-754/391 エラー伝播、CWE-416/675 共有 FD 二重クローズ防止）が負例テストを含め検証されていること
- [x] 全 4 インタプリタモード（`bin/proteus` `tiered`/`trace`/`eval`、`bin/proteus-vm`、`bin/proteus-cng`）および AOT (`--target=elf`) の双方で動的 `(import ...)`（`only`/`except`/`prefix`/`rename`・`-I` カスタム `.sld`）および `(import (scheme hash-table) (scheme json) (scheme regex) (scheme charset) (scheme text) (scheme flexvector))` が PASS すること
- [x] `build/proteus_stdlib_gc.o` がビルドされ、[src/driver/driver.scm](../../../../src/driver/driver.scm) が `gc-mode` に応じて `proteus_stdlib.o` / `proteus_stdlib_gc.o` を自動選択し、GC 回収・標準ポートパラメータ・焼き込み済み＆`.sld` 展開ライブラリの混在リンクが重複シンボルエラーなしに動作すること
- [x] 以下すべての品質ゲートを修正完了後に実行し 100% PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr && make test_lint_sexpr`
  - `make test_r7rs_traceability`
  - `make check_scheme_no_diff`（コンパイラ／Scheme AOT 出力差分ゼロ）
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm && make test_r7rs_jit_cng`（全エンジン R7RS 回帰テスト完全通過）
  - `make test_fast` および新規追加した `#1115` テストターゲット（`test_port_stream_io`, `test_dynamic_import`, `test_aot_gc_stdlib`）
  - `bash .githooks/pre-commit`
