---
ID: 1117
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] DSN-38 Step 1-3: SRFI 170 (POSIX API) 必須サブセット実装 ＆ Issue #1108 統合 (ID: 1117)

## 1. 概要 / Summary
[DSN-38](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md) Stage 1（Step 1-3）および既存の [Issue #1108](1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) との統合として、静的ファイル配信・ディレクトリ走査・プロセス制御・POSIX エラーハンドリングに必要な **SRFI 170 (`(srfi 170)`)** 必須サブセットを Zero-libc で実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-38 §4.3 / §7.2](../designs/DSN-38-proteus_http_server_and_network_runtime_architecture.md)
  - [Issue #1108 (POSIX OS・プロセス捕捉基盤)](1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md)
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/posix.scm](../../lib/core/posix.scm)
- [ ] [lib/core/eval.scm](../../lib/core/eval.scm)
- [ ] [docs/ref_r7rs_compliance.md](../ref_r7rs_compliance.md)
- [ ] `lib/srfi/170.sld`（新規予定）
- [ ] `tests/srfi/test_srfi_170.scm`（新規予定）
- [ ] [mk/test_runtime.mk](../../mk/test_runtime.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1117-implement-srfi-170-posix-api-essential-subset`

1. （`polish-issue` フェーズにて詳細化予定）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Linux x86-64 / AArch64 向けに `newfstatat`/`fstat`, `getdents64`, `mkdir`/`mkdirat`, `getcwd`/`chdir`, `getpid`, `nanosleep`, `fcntl`（`O_NONBLOCK`/`FD_CLOEXEC`）が実装され、`struct stat` レイアウトが両アーキテクチャで検証されること
- [ ] SRFI 170 公開 API（`file-info` 系、`directory-files`, `create-directory`, `current-directory`, `pid`, `posix-time`, `monotonic-time`, `posix-error?`/`posix-error-number`/`posix-error-name`/`posix-error-message`）が AOT ＆ 4 インタプリタモードで動作すること
- [ ] [Issue #1108](1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) の `sys-pipe` / `sys-mkdir` / `sys-getdents64` / `stat` と矛盾なく統合され、`make test_r7rs_traceability` 含む全品質ゲートを通過すること
