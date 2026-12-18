---
ID: 1108
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-18
---

# [FEAT/ENH] Phase 2: Scheme スクリプト向け POSIX OS・プロセス出力キャプチャ基盤の拡充 (ID: 1108)

## 1. 概要 / Summary

Phase 3 の Python スクリプト群移行（[Issue #1109](../../1109-self-host-lint-sexpr-in-proteus-scheme.md)・[Issue #1110](../../1110-migrate-r7rs-traceability-and-runner-scripts-to-scheme.md)・[Issue #1111](../../1111-migrate-benchmark-profiler-and-differential-test-drivers-to-scheme.md)）の前提基盤として、Zero-libc 直接 Linux システムコール上の **デッドロックフリーなサブプロセス出力キャプチャ・タイムアウト・並列実行・ファイルシステム走査ライブラリ `(proteus process)`** を実装・検証する。

### 既存実装との棚卸し（Issue `#1117` / `#1120` / `#1131` 完了済み分との差分）
- **実装済み（再実装不要・再利用対象）**:
  - [`lib/core/posix.scm`](../../../../lib/core/posix.scm): `sys-pipe`, `sys-pipe2`, `sys-mkdir`, `sys-mkdirat`, `sys-getdents64`, `sys-newfstatat`, `sys-fstat`, `sys-unlinkat`, `sys-rename`, `sys-renameat`, `sys-getcwd`, `sys-chdir`, `sys-getpid`, `sys-getppid`, `sys-fork`, `sys-execve`, `sys-wait4`, `sys-waitpid`, `sys-waitpid-status`, `sys-kill`, `sys-dup2`, `sys-fcntl`, `sys-read-bv`, `sys-write-bv`, `sys-epoll-create1`, `sys-epoll-ctl`, `sys-epoll-pwait`, `sys-nanosleep`, `sys-clock-gettime-monotonic`, `sys-getrandom`, `process-exec`
  - [`lib/core/posix_srfi170.scm`](../../../../lib/core/posix_srfi170.scm) / [`lib/srfi/170.sld`](../../../../lib/srfi/170.sld): `file-info` 系（`size`, `mode`, `mtime`, `regular?`, `directory?`, `symlink?` 等）, `directory-files`, `create-directory`, `delete-directory`, `current-directory`, `pid`, `parent-pid`, `process-fork`, `process-waitpid`, `process-kill`, `posix-time`, `monotonic-time`, `sleep-nanoseconds`, `posix-error*`
- **本 Issue で追加・整備する不足基盤**:
  1. **不足低水準 syscall ＆ インタプリタ露出補完**: `sys-setpgid`（x86-64: `109`, AArch64: `154` — タイムアウト時の孫プロセス含むプロセスグループ一括強制終了に必須）および `%posix-monotonic-ns` の追加、さらに未公開だった `sys-dup2`, `sys-rename`, `sys-renameat`, `process-exec` の [`lib/core/eval.scm`](../../../../lib/core/eval.scm) / [`src/driver/jit.scm`](../../../../src/driver/jit.scm) 露出。
  2. **高水準プロセス実行・出力キャプチャ・並列実行 API（`lib/core/process.scm` / `lib/proteus/process.sld`）**: `epoll_pwait` ＋ `O_NONBLOCK` による stdout/stderr/stdin 同時多重化・デッドロック防止・タイムアウト強制終了・出力バイト上限・経過時間計測を備えた `process-run`, `process-capture`, `process-run-parallel` および結果レコードアクセサ群。
  3. **スクリプト向け安全ファイルシステム補助 API**: `file-size`, `file-regular?`, `file-directory?`, `file-symlink?`, `create-directory-parents`（`mkdir -p` 相当）, `delete-directory-recursive`（シンボリックリンク非追跡安全削除）, `directory-walk`（深さ上限・非追跡再帰走査）, `make-temp-directory`（`sys-getrandom` ＋原子 `0700` 作成）。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)（SRFI 170 / §6.14 システムインターフェース）
  - [docs/designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
- 関連 Issue:
  - 先行基盤: [Issue #1117 (SRFI 170 POSIX API 必須サブセット実装)](1117-implement-srfi-170-posix-api-essential-subset.md)
  - 先行基盤: [Issue #1131 (マルチワーカー `sys-kill` / `process-fork` / `process-waitpid` 監督基盤)](1131-add-so-reuseport-multi-worker-parallelism-for-http-server.md)
  - 後続依存: [Issue #1110 (R7RS トレーサビリティ検証・マルチエンジンテストランナー移行)](../../1110-migrate-r7rs-traceability-and-runner-scripts-to-scheme.md)
  - 後続依存: [Issue #1111 (ベンチマーク・プロファイラ・差分テストドライバ移行)](../../1111-migrate-benchmark-profiler-and-differential-test-drivers-to-scheme.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成
- [x] [`lib/core/process.scm`](../../../../lib/core/process.scm)（`(proteus process)` コア実装：`process-run`, `process-capture`, `process-run-parallel`, `process-result*`, 安全ファイルシステム補助群）
- [x] [`lib/proteus/process.sld`](../../../../lib/proteus/process.sld)（R7RS `define-library (proteus process)` 定義 ＆ `Traceability: docs/ref_r7rs_compliance.md` ヘッダ）
- [x] [`tests/runtime/test_process_capture.scm`](../../../../tests/runtime/test_process_capture.scm)（全 5 インタプリタモード＋AOT ELF 統合検証スイート：基本実行・64 KiB 超 stdout/stderr 同時出力デッドロック耐性・stdin 供給・cwd/env 上書き・タイムアウト＆孫プロセス一括終了・並列実行・ファイルシステム補助・セキュリティ負例）

### 更新対象
- [x] [`lib/core/posix.scm`](../../../../lib/core/posix.scm)（x86-64/AArch64 `*sys-setpgid*`・`sys-setpgid`・`%posix-monotonic-ns`・`sys-write-bv-offset` 追加、`%posix-merge-env` / `%posix-build-ptr-array` / `%posix-spawn-with-fds` のゼロアロケーション `execve` 補助）
- [x] [`lib/core/eval.scm`](../../../../lib/core/eval.scm)（`%build-proteus-runtime-bindings` へ `sys-setpgid`, `%posix-monotonic-ns`, `sys-dup2`, `sys-rename`, `sys-renameat`, `process-exec` 追加）
- [x] [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)（`(%eval-register-library! '(proteus process) %build-proteus-process-bindings)` 登録）
- [x] [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm)（`%cng-r7rs-small-builtin-import?` へ `(proteus process)` 追加、および `*cng-tier1-unsafe-host-externs*` へプロセス・ブロッキング I/O 手続き群を追加しフェイルクローズ維持）
- [x] [`src/driver/jit.scm`](../../../../src/driver/jit.scm)（`run-cng-execute-opts` ホストエクスポート保持リストへ新規 `sys-*` / `process-*` / `%posix-monotonic-ns` 記号を追加）
- [x] [`mk/sources.mk`](../../../../mk/sources.mk) / [`mk/build.mk`](../../../../mk/build.mk)（`PROTEUS_LARGE_LIBS` および `build/proteus_jit_combined.scm`・`build/proteus_vm_combined.scm` へ `lib/core/process.scm` を追加）
- [x] [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（`test_process_capture` ターゲット登録：全 5 インタプリタモード＋AOT ELF）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`lint_sexpr` 対象へ `lib/proteus/process.sld` および `tests/runtime/test_process_capture.scm` を追加）

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-78**（コマンドインジェクション） | シェル（`/bin/sh -c`）経由のメタ文字解釈・引数インジェクション | `argv` リストによる直接 `sys-execve` 起動のみを提供し、シェル呼び出しを一切行わない。`argv`・`cwd`・`env` キー/値中の NUL バイトおよび `env` キー中の `=` を事前検査して拒否する。 |
| **CWE-403**（FD リーク） | パイプ FD・`epoll` FD が子プロセスへ継承され、EOF 検出不能・リソース枯渇を引き起こす | 全パイプを `sys-pipe2(fds, O_CLOEXEC)`（`524288`）、`epoll` を `sys-epoll-create1(EPOLL_CLOEXEC)` で生成。親側の子側端は `fork` 直後に即時 `sys-close` し、異常終了時も `guard` で全 FD を確実にクローズする。 |
| **CWE-400 / デッドロック**（リソース枯渇・孤児プロセス） | 64 KiB 超の stdout/stderr 同時出力によるパイプ詰まり、無制限出力による OOM、タイムアウト時の孫プロセス残留 | `O_NONBLOCK` ＋単一 `sys-epoll-pwait` ループで stdin/stdout/stderr を同時多重化。出力上限 `max-output-bytes`（既定 16 MiB）で打ち切り・破棄ドレイン。子プロセスで `(sys-setpgid 0 0)` を設定し、タイムアウト時は `(sys-kill (- 0 pid) 15)` → `(sys-kill (- 0 pid) 9)` でプロセスグループ全体を一括終了し `sys-waitpid-status` で必ずゾンビ回収する。`process-run-parallel` の並列数は `1..64` に制限する。 |
| **CWE-22 / CWE-59 / CWE-674**（パス・シンボリックリンク・再帰攻撃） | `delete-directory-recursive` による `/` や `..` の誤削除、シンボリックリンク追跡による意図しない領域削除や無限ループ | `delete-directory-recursive` は空文字・`"/"`・`"."`・`".."`・`..` セグメント含有・NUL 含有パスを拒否。`directory-walk` および `delete-directory-recursive` は `file-info path #f`（`AT_SYMLINK_NOFOLLOW`）を使用し、`max-depth`（既定 64）を強制する。 |
| **CWE-377**（安全でない一時ファイル競合） | 予測可能な一時ディレクトリ名や他ユーザーからのシンボリックリンク事前配置（TOCTOU） | `make-temp-directory` は `sys-getrandom` 由来の 64-bit 暗号学的乱数 hex サフィックス＋原子的 `sys-mkdir`（モード `#o700`）の衝突リトライ（最大 32 回）で生成する。 |
| **GC Safety / JIT 隔離** | `sys-fork` 後の子プロセス側ヒープ割当・GC 発生、または Tier-1 JIT スラブへのブロッキング syscall 誤昇格 | `argv` / `envp` の生ポインタ配列バイトベクタおよびパス解決はすべて `sys-fork` **前**に完了させ、子プロセス側はゼロアロケーションで `sys-setpgid`/`sys-chdir`/`sys-dup2`/`sys-close`/`sys-execve`/`sys-exit` のみ実行する。新規プロセス API は `*cng-tier1-unsafe-host-externs*` へ登録して Tier-1 昇格を遮断する。 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts`

### Phase 1: 低水準 syscall ＆ ランタイム露出補完（[`lib/core/posix.scm`](../../../../lib/core/posix.scm), [`lib/core/eval.scm`](../../../../lib/core/eval.scm), [`src/driver/jit.scm`](../../../../src/driver/jit.scm)）
1. [`lib/core/posix.scm`](../../../../lib/core/posix.scm):
   - アーキテクチャ別定数 `*sys-setpgid*`（x86-64: `109`, AArch64: `154`）および `(sys-setpgid pid pgid)` を追加する。
   - `O_NONBLOCK`（`2048`）・`F_GETFL`（`3`）・`F_SETFL`（`4`）・`O_CLOEXEC`（`524288`）の定数またはヘルパを整理する。
   - 既存の `%posix-resolve-executable`・`argv` 構築ロジックを共有可能な内部ヘルパとして整理し、`envp`（マージ済み環境変数配列）バイトベクタ構築＋ゼロアロケーション子プロセス実行ヘルパ `%posix-spawn-with-fds`（`exe`, `argv-bv`, `envp-bv`, `cwd-or-false`, `in-r`, `out-w`, `err-w`, `close-fds`）を追加する（`sys-fork` 後の子プロセス側でヒープ割当を一切行わない構造）。
2. [`lib/core/eval.scm`](../../../../lib/core/eval.scm) ＆ [`src/driver/jit.scm`](../../../../src/driver/jit.scm):
   - `%build-proteus-runtime-bindings` および `run-cng-execute-opts` 保持リストへ `sys-setpgid`, `sys-dup2`, `sys-rename`, `sys-renameat`, `process-exec`, `%posix-resolve-executable`（または `process-run` 等公開 API）を登録する。

### Phase 2: `(proteus process)` ライブラリ実装（`lib/core/process.scm`, `lib/proteus/process.sld`）
1. **構造化結果型 (`process-result`)**:
   - タグ付きベクタ `#(%proteus-process-result exit-code stdout-bv stderr-bv timed-out? truncated? elapsed-ns)` として表現し、以下を公開する：
     - `process-result?`, `process-result-exit-code`, `process-result-stdout`（`utf8->string`）, `process-result-stderr`（`utf8->string`）, `process-result-stdout-bytes`, `process-result-stderr-bytes`, `process-result-timed-out?`, `process-result-truncated?`, `process-result-elapsed-ns`。
2. **`process-run` ＆ `process-capture`**:
   - `(process-run argv)` / `(process-run argv opts)`:
     - `opts` は連想リスト：`stdin`（文字列/バイトベクタ）, `cwd`（文字列）, `env`（`(KEY . VAL)` 連想リスト上書き）, `timeout-ms`（正整数ミリ秒）, `max-output-bytes`（正整数、既定 16 MiB）, `merge-stderr?`（真偽値）。
     - `sys-pipe2(..., O_CLOEXEC)` でパイプを生成し、`sys-fork` 後に親側で `O_NONBLOCK` ＋ `sys-epoll-create1(EPOLL_CLOEXEC)` ＋ `sys-epoll-pwait` 多重化ループを実行する。
     - `stdin` 供給時は `-EPIPE` / `-EAGAIN` を安全処理し、全送信完了時に `in-w` を閉じて子へ EOF を伝える。`stdin` 未指定時は子側 `fd 0` を `/dev/null`（`O_RDONLY`）へ接続し TTY ハングを防ぐ。
     - タイムアウト超過時は `(sys-kill (- 0 pid) 15)` → 短い猶予（10 ms）＋非ブロッキング `waitpid` → 未終了なら `(sys-kill (- 0 pid) 9)` および `(sys-kill pid 9)` で確実にプロセスグループごと終了させ、最後にブロッキング `sys-waitpid-status(pid, 0)` でゾンビを完全回収する。
   - `(process-capture argv)` / `(process-capture argv timeout-ms)`: `process-run` の簡便ラッパー。
3. **`process-run-parallel`**:
   - `(process-run-parallel jobs max-workers)`: `jobs` は `(list argv opts)` のリスト、`max-workers` は `1..64` で検証。最大 `max-workers` 個のアクティブ子プロセスを単一 `epoll` イベントループで並行駆動し、各ジョブ個別のタイムアウト・出力上限・終了回収を管理して入力順の `process-result` リストを返す。
4. **安全ファイルシステム補助 API**:
   - `file-size`, `file-regular?`, `file-directory?`, `file-symlink?`
   - `create-directory-parents`（`mkdir -p` 相当、各階層を順次 `create-directory` し `EEXIST`＋ディレクトリ確認時はスキップ）
   - `delete-directory-recursive`（危険パス拒否＋`AT_SYMLINK_NOFOLLOW` 後順再帰削除）
   - `directory-walk`（`max-depth` 既定 64、シンボリックリンク非追跡、決定論的ソート済みリスト返却）
   - `make-temp-directory`（`sys-getrandom` 8 バイト hex＋`/tmp/<prefix>-<hex>` モード `#o700` 原子生成）
5. **モジュール統合 ＆ トレーサビリティ遵守**:
   - `lib/core/process.scm` に `;; §...` セクションコメント、`lib/proteus/process.sld` に `Traceability: docs/ref_r7rs_compliance.md` を明記し、`make test_r7rs_traceability`・`scripts/lint_sexpr.py`（二項 `+`/`*`、固定アリティ、`case-lambda` 6 引数以下）を 100% 満たす。
   - [`mk/sources.mk`](../../../../mk/sources.mk), [`mk/build.mk`](../../../../mk/build.mk), [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm), [`src/driver/compile_and_go.scm`](../../../../src/driver/compile_and_go.scm), [`src/driver/jit.scm`](../../../../src/driver/jit.scm) へ統合する。

### Phase 3: 包括テストスイート（[`tests/runtime/test_process_capture.scm`](../../../../tests/runtime/test_process_capture.scm), [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)）
以下の全ケースを全 5 インタプリタモード（`tiered`, `trace`, `eval`, `proteus-cng`, `proteus-vm`）および AOT ELF（`--target=elf`）で検証する `make test_process_capture` を追加する：
1. 基本実行（`echo` stdout 捕捉・非ゼロ終了コード捕捉・存在しない実行ファイルで終了コード `127` / 明確なエラー）
2. **64 KiB 超 stdout ＆ stderr 同時出力テスト**（各 128 KiB 同時書出しでデッドロックせず全バイト欠損なく捕捉）
3. `stdin` 供給テスト（`cat` へ 100 KiB 入力を供給し一致検証）
4. `cwd` および `env` 上書きテスト（作業ディレクトリ変更・環境変数注入確認、`merge-stderr?` 結合確認）
5. **タイムアウト ＆ プロセスグループ強制終了テスト**（`sleep 30` および孫プロセスを起動するスクリプトに対し `timeout-ms: 150` で迅速に `timed-out? = #t` で復帰し、孫プロセス・ゾンビ・FD リークが残らないことを確認）
6. **CWE-400 出力上限テスト**（`max-output-bytes: 1024` に対し大量出力コマンドで `truncated? = #t`・捕捉長 `<= 1024` かつ正常終了）
7. **`process-run-parallel` 並列実行テスト**（6 ジョブを `max-workers: 3` で実行し、順序保持・一部タイムアウト混在時の他ジョブ無影響を確認）
8. **ファイルシステム補助 ＆ セキュリティ負例テスト**（`make-temp-directory` `#o700`・`create-directory-parents`・`directory-walk`・`file-size`/`file-regular?`/`file-directory?`・`delete-directory-recursive`、および NUL 引数拒否・`=` 含む env キー拒否・`delete-directory-recursive "/"` / `".."` 拒否）

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `sys-setpgid`（x86-64 / AArch64）、`%posix-monotonic-ns`、および不足ランタイム露出（`sys-dup2`, `sys-rename`, `sys-renameat`, `process-exec`）が [`lib/core/posix.scm`](../../../../lib/core/posix.scm) / [`lib/core/eval.scm`](../../../../lib/core/eval.scm) / [`src/driver/jit.scm`](../../../../src/driver/jit.scm) に整備されること
- [x] [`lib/core/process.scm`](../../../../lib/core/process.scm) および [`lib/proteus/process.sld`](../../../../lib/proteus/process.sld)（`(proteus process)`）が実装され、`process-run`, `process-capture`, `process-run-parallel`, `process-result*`, およびファイルシステム補助 API 群が全 5 インタプリタモード＋AOT ELF で動作すること
- [x] 第 4 節の全セキュリティ要件（CWE-78 / 403 / 400 / 22 / 59 / 674 / 377・64 KiB 超デッドロック耐性・プロセスグループ強制終了・Tier-1 フェイルクローズ）が [`tests/runtime/test_process_capture.scm`](../../../../tests/runtime/test_process_capture.scm) で検証されること
- [x] 以下の必須品質ゲートがすべて 100% PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr` ＆ `make test_lint_sexpr`（423 ファイル括弧バランス一致、23 unittest OK）
  - `make test_r7rs_traceability`（125 `.sld` ＆ 57 `lib/core/*.scm` 100% PASS）
  - `make check_scheme_no_diff`（0 diff lines across 2 Scheme suites vs baseline `a0b044d`）
  - `./bootstrap.sh`（3 段階 `stage2-modular == stage3-modular` ビット完全一致、SHA-256 `6e3719d4a5b37c453be9e35266a1da0c692876fb28c9efabdeb4fab95bdc2381`、全 14 モジュール・`proteus_stdlib` 一致）
  - `make -j4 jit cng vm build/proteus_stdlib_gc.o`
  - `make test_process_capture`（5 インタプリタモード＋AOT ELF PASS）＆ `make test_srfi_170`（5 インタプリタモード＋AOT ELF PASS）＆ `make test_r7rs_jit_cng`（`923/923×4`＋Issue `#1063` PASS）
  - `make test_fast`（39 Nanopass 1046/1046・C99 PCH 28/28 & 18/18・`pure-scheme-runtime` 27/27・In-Memory Pipeline 6/6＋セキュリティ検証）＆ `bash .githooks/pre-commit`

---

## 7. 実装・検証サマリー / Implementation & Verification Summary

- **実装時の技術的知見**:
  1. `build/proteus_jit_combined.scm` の結合順により [`src/core/helpers.scm`](../../../../src/core/helpers.scm) 内のスタブ `(define (sys-clock-gettime-monotonic) (cons 0 0))` が `lib/core/posix.scm` の実 syscall 定義を上書きしていた。既存の `check_scheme_no_diff` 0 差分を維持するため [`src/core/helpers.scm`](../../../../src/core/helpers.scm) には手を加えず、[`lib/core/posix.scm`](../../../../lib/core/posix.scm) に直接ナノ秒を返す `(%posix-monotonic-ns)` を新設して [`lib/core/eval.scm`](../../../../lib/core/eval.scm)・[`src/driver/jit.scm`](../../../../src/driver/jit.scm)・[`lib/core/process.scm`](../../../../lib/core/process.scm) へ配線した。
  2. テスト補助 `make-repeat-string` が UTF-8 `string-set!` を 102,400 回以上反復すると `--mode=eval` / `trace` / `cng` でスタックオーバーフローするため、`(utf8->string (make-bytevector count (char->integer ch)))` に置き換え全 5 モード＋AOT ELF での完走を確認した。
