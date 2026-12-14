---
ID: 1117
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-15
---

# [FEAT/ENH] DSN-38 Step 1-3: SRFI 170 (POSIX API) 必須サブセット実装 ＆ Issue #1108 統合 (ID: 1117)

## 1. 概要 / Summary
[DSN-38](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 1（Step 1-3）および既存の [Issue #1108](../../1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) との統合として、静的ファイル配信・ディレクトリ走査・プロセス制御・POSIX エラーハンドリングに必要な **SRFI 170 (`(srfi 170)`)** 必須サブセットを Zero-libc 直接 Linux システムコール（x86-64 / AArch64）で実装する。

[Issue #1115](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)・[Issue #1116](1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md) で確立した `%posix-buf-ptr`・全 4 インタプリタ動的 `(import ...)`・Pass 010 `.sld` 展開・`build/proteus_stdlib_gc.o` 基盤上に構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.3 / §7.2](../../../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1108 (POSIX OS・プロセス捕捉基盤)](../../1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md)
  - [Issue #1115 (Step 1-1: クローズ済み)](1115-harden-r7rs-port-io-dynamic-import-and-aot-gc-stdlib.md)
  - [Issue #1116 (Step 1-2: クローズ済み)](1116-implement-srfi-106-basic-socket-interface-and-tcp-echo-example.md)
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lib/core/posix.scm](../../../../lib/core/posix.scm) — Linux x86-64 / AArch64 syscall 定数・生ラッパー（`sys-newfstatat`, `sys-fstat`, `sys-getdents64`, `sys-mkdirat`, `sys-unlinkat`, `sys-getcwd`, `sys-chdir`, `sys-getpid`, `sys-nanosleep`, `sys-pipe2` 等）追加
- [x] [lib/core/eval.scm](../../../../lib/core/eval.scm) — `%build-proteus-runtime-bindings` への新規 `sys-*` 登録
- [x] [lib/core/posix_srfi170.scm](../../../../lib/core/posix_srfi170.scm)（新規作成） — SRFI 170 `posix-error`、`file-info`（`cond-expand` x86-64/AArch64 `struct stat` デコード）、`directory-files`、`create-directory`、`delete-directory`、`current-directory`、`pid`、`posix-time`、`monotonic-time`
- [x] [lib/srfi/170.sld](../../../../lib/srfi/170.sld)（新規作成） — R7RS `define-library (srfi 170)` エクスポート定義 ＆ Traceability ヘッダ
- [x] [src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) — `(srfi 170)` のインタプリタ静的エクスポート登録
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm) — `run-cng-execute-opts` シンボル保持リスト更新
- [x] [mk/sources.mk](../../../../mk/sources.mk) / [mk/build.mk](../../../../mk/build.mk) — `lib/core/posix_srfi170.scm` のインタプリタバンドル統合
- [x] [tests/srfi/test_srfi_170.scm](../../../../tests/srfi/test_srfi_170.scm)（新規作成） — SRFI 170 API・`struct stat` レイアウト・`directory-files`・セキュリティ負例テスト
- [x] [mk/test_runtime.mk](../../../../mk/test_runtime.mk) — `test_srfi_170` ターゲット登録（全 4 インタプリタモード ＋ AOT ELF）
- [x] [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) — SRFI 170 サポート状況の同期・`Issue #1117` 紐付け

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

ファイルシステムメタデータ走査・ディレクトリ操作・時刻/スリープ制御を追加するため、以下の脅威と防御要件を必須実装とする：

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-22 / CWE-59**<br>Path Injection / Symlink Follow | NUL バイト (`\x00`) によるパス切り詰め、または `follow?` = `#f` 指定時のシンボリックリンク意図しない追跡 | `sys-newfstatat` / `openat` 前にパス文字列中の NUL バイト (`#\null`) を検査して即座に拒否する。`follow?` が `#f` のときは `AT_SYMLINK_NOFOLLOW` (`#x100`) を確実に付与する。 |
| **CWE-403**<br>FD Leak Across `execve` | `directory-files` で開いたディレクトリ FD や `sys-pipe2` のパイプ FD が子プロセスへ継承漏洩 | `open`/`openat` で `O_RDONLY | O_DIRECTORY | O_CLOEXEC` を付与し、`sys-pipe2` に `O_CLOEXEC` を指定可能にして `close` 漏れも `guard` で防ぐ。 |
| **CWE-125 / CWE-190**<br>Out-of-Bounds `getdents64` / `getcwd` | 破損または異常な `d_reclen` による無限ループ・バッファ外読み出し、異常長パスによる過大バッファ要求 | `getdents64` パース時に `d_reclen <= 0` または `(+ pos d_reclen) > nread` を検査して中断/エラー化し、`d_name` は NUL 終端まで安全に抽出する。`getcwd` バッファサイズは妥当上限で制限する。 |
| **CWE-20**<br>Invalid Time / Sleep Args | 負数・非整数・`> 999999999` ナノ秒での `nanosleep` 呼び出し | 時間・秒・ナノ秒引数を事前検証し不正時は明確にエラー送出する。 |
| **GC Safety**<br>Copying GC Pointer Movement | `struct stat` / `linux_dirent64` / `timespec` 用バッファの syscall 実行中の移動 | `lib/core/posix.scm` 内で `#1116` のゼロアロケーション `%posix-buf-ptr` を経由して `%raw-syscall` を呼び出す。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1117-implement-srfi-170-posix-api-essential-subset`

### Phase 1: Zero-libc Linux x86-64 / AArch64 syscall 拡充 ([lib/core/posix.scm](../../../../lib/core/posix.scm), [lib/core/eval.scm](../../../../lib/core/eval.scm))
1. **アーキテクチャ別 syscall 番号追加** (`(cond-expand ((or aarch64 arm64) ...) (else ...))`):
   - **x86-64**: `*sys-fstat*` (`5`), `*sys-nanosleep*` (`35`), `*sys-getpid*` (`39`), `*sys-getcwd*` (`79`), `*sys-chdir*` (`80`), `*sys-mkdir*` (`83`), `*sys-rmdir*` (`84`), `*sys-getdents64*` (`217`), `*sys-mkdirat*` (`258`), `*sys-newfstatat*` (`262`), `*sys-unlinkat*` (`263`), `*sys-pipe2*` (`293`)。（既設: `*sys-openat*=257`, `*sys-clock-gettime*=228`, `*sys-fcntl*=72`）
   - **AArch64**: `*sys-getcwd*` (`17`), `*sys-mkdirat*` (`34`), `*sys-unlinkat*` (`35`), `*sys-chdir*` (`49`), `*sys-pipe2*` (`59`), `*sys-getdents64*` (`61`), `*sys-newfstatat*` (`79`), `*sys-fstat*` (`80`), `*sys-nanosleep*` (`101`), `*sys-getpid*` (`172`)。
2. **生 syscall ラッパー手続き追加**（[Issue #1108](../../1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) 整合）:
   - `sys-newfstatat` (`dirfd`, `path`, `statbuf`, `flags`), `sys-fstat` (`fd`, `statbuf`), `sys-getdents64` (`fd`, `dirp`, `count`), `sys-mkdir` (`path`, `mode`), `sys-mkdirat` (`dirfd`, `path`, `mode`), `sys-unlinkat` (`dirfd`, `path`, `flags`), `sys-getcwd` (`buf`, `size`), `sys-chdir` (`path`), `sys-getpid` (`()`), `sys-nanosleep` (`req`, `rem`), `sys-pipe` (`fds-bv`) / `sys-pipe2` (`fds-bv`, `flags`), および汎用クロック取得 `sys-clock-gettime-pair` (`clk-id`, `timespec-bv`)。
   - **自己ホスティング制約遵守**: [lib/core/posix.scm](../../../../lib/core/posix.scm) は `scripts/lint_sexpr.py`・`verify_zero_gauche`・`check_scheme_no_diff` 準拠。
3. **インタプリタ統合**:
   - [lib/core/eval.scm](../../../../lib/core/eval.scm) の `%build-proteus-runtime-bindings` および [src/driver/jit.scm](../../../../src/driver/jit.scm) 保持リストへ上記 `sys-*` 手続きを登録する。

### Phase 2: SRFI 170 ライブラリ実装 ＆ 全実行系統合 (`lib/core/posix_srfi170.scm`, `lib/srfi/170.sld`)
1. **POSIX エラー型 (`posix-error`)**:
   - タグ付きレコード/リスト `'(%srfi-170-posix-error errno name message proc)`。
   - `posix-error?`, `posix-error-number`, `posix-error-name`, `posix-error-message`（主要 `errno` コード `ENOENT`=2, `EINTR`=4, `EBADF`=9, `EAGAIN`=11, `EACCES`=13, `EEXIST`=17, `ENOTDIR`=20, `EISDIR`=21, `EINVAL`=22, `EPIPE`=32, `ENOTEMPTY`=39 等を記号名・説明文にマッピング）。
2. **`struct stat` アーキテクチャ別オフセットデコード ＆ `file-info` 系**:
   - `(cond-expand ((or aarch64 arm64) ...) (else ...))` により、`x86-64` (`st_dev@0`, `st_ino@8`, `st_nlink@16`, `st_mode@24`, `st_uid@28`, `st_gid@32`, `st_rdev@40`, `st_size@48`, `st_blksize@56`, `st_blocks@64`, `st_atim@72`, `st_mtim@88`, `st_ctim@104`, size 144B) と `AArch64` (`st_dev@0`, `st_ino@8`, `st_mode@16`, `st_nlink@20`, `st_uid@24`, `st_gid@28`, `st_rdev@32`, `st_size@48`, `st_blksize@56`, `st_blocks@64`, `st_atim@72`, `st_mtim@88`, `st_ctim@104`, size 128B) を正確に読み取る。
   - `file-info` (`fname-or-port [follow?]`: `string?` なら `sys-newfstatat` (`follow?` が `#f` なら `AT_SYMLINK_NOFOLLOW`=`256`)、FD/port なら `sys-fstat`)、`file-info?`、各アクセサ（`file-info:device`, `file-info:inode`, `file-info:mode`, `file-info:nlinks`, `file-info:uid`, `file-info:gid`, `file-info:rdev`, `file-info:size`, `file-info:blksize`, `file-info:blocks`, `file-info:atime`, `file-info:mtime`, `file-info:ctime`）および述語（`file-info:regular?`, `file-info:directory?`, `file-info:symlink?`, `file-info:fifo?`, `file-info:socket?`：`S_IFMT`=`#o170000` マスク判定）。
3. **ディレクトリ・プロセス・時刻 API**:
   - `directory-files` (`dir [dotfiles?]`: `O_RDONLY | O_DIRECTORY | O_CLOEXEC` で開き `sys-getdents64` ループ、`.` / `..` 除外、`dotfiles?` が `#f` のときは `.` 始まりも除外)。
   - `create-directory` (`fname [mode]`, 既定 `#o777`), `delete-directory` (`fname`: `sys-unlinkat` + `AT_REMOVEDIR`=`512`), `current-directory` (`[new-dir]`)。
   - `pid` (`sys-getpid`), `posix-time` (`CLOCK_REALTIME`=0 -> 秒・ナノ秒ペアまたは整数/タイムスタンプ), `monotonic-time` (`CLOCK_MONOTONIC`=1), `sleep-nanoseconds`（または `nanosleep` 相当）。
4. **`lib/srfi/170.sld` ＆ 全モード統合**:
   - `lib/srfi/170.sld`（`Traceability: docs/ref_r7rs_compliance.md` 付与）を作成し、[mk/sources.mk](../../../../mk/sources.mk)・[mk/build.mk](../../../../mk/build.mk)・[src/driver/interpreter_large_libs.scm](../../../../src/driver/interpreter_large_libs.scm) へ統合する。

### Phase 3: 検証スイート (`tests/srfi/test_srfi_170.scm`, [mk/test_runtime.mk](../../../../mk/test_runtime.mk))
- `tests/srfi/test_srfi_170.scm` を作成し、以下を全 4 インタプリタモード＋AOT ELF で検証する：
  - `file-info`（通常ファイルサイズ・モード・mtime・ディレクトリ判定、存在しないファイルで `posix-error?` / `ENOENT`）
  - `create-directory` / `directory-files`（通常＋`dotfiles?` 有無） / `delete-directory`（存在済み作成で `EEXIST`）
  - `current-directory` の取得・一時移動・復帰
  - `pid` (> 0)、`posix-time` / `monotonic-time` 単調性
  - `sys-pipe2` によるパイプ送受信スモーク（Issue #1108 整合）
  - セキュリティ負例（NUL バイト含むパス拒否、`follow?` の挙動）
- [mk/test_runtime.mk](../../../../mk/test_runtime.mk) に `test_srfi_170` ターゲットを登録する。

### Phase 4: ドキュメント同期 ＆ 品質ゲート
- [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) の SRFI 170 行を更新（`Issue #1117` 紐付け）し、全品質ゲートを実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Linux x86-64 / AArch64 向けに `newfstatat`/`fstat`, `getdents64`, `mkdir`/`mkdirat`, `unlinkat`, `getcwd`/`chdir`, `getpid`, `nanosleep`, `pipe2`, `fcntl` が [lib/core/posix.scm](../../../../lib/core/posix.scm) に実装され、`lint_sexpr.py` を通過すること
- [x] 第 4 節のセキュリティ要件（NUL バイトパス拒否、`AT_SYMLINK_NOFOLLOW`、`O_CLOEXEC`、`getdents64` 境界検査、ゼロアロケーション syscall 渡し）が負例テストを含め検証されること
- [x] SRFI 170 公開 API（`file-info` 系、`directory-files`, `create-directory`, `delete-directory`, `current-directory`, `pid`, `posix-time`, `monotonic-time`, `posix-error?`/`posix-error-number`/`posix-error-name`/`posix-error-message`）が AOT (`--target=elf`) ＆ 全 4 インタプリタモード（`tiered`/`trace`/`eval`/`proteus-cng`/`proteus-vm`）で PASS すること
- [x] [Issue #1108](../../1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) の `sys-pipe` / `sys-mkdir` / `sys-getdents64` / `stat` と矛盾なく統合され、[docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md) 更新後、以下すべての品質ゲートを 100% PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr && make test_lint_sexpr`
  - `make test_r7rs_traceability`
  - `make check_scheme_no_diff`
  - `./bootstrap.sh`（3 段階 `stage2 == stage3` ビット完全一致）
  - `make -j4 jit cng vm build/proteus_stdlib_gc.o && make test_r7rs_jit_cng`
  - `make test_srfi_170` ＆ `make test_fast`
  - `bash .githooks/pre-commit`
