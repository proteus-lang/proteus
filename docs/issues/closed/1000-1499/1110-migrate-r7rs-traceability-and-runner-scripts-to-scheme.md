---
ID: 1110
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-18
---

# [FEAT/ENH] Phase 3: R7RS トレーサビリティ検証およびマルチエンジン R7RS テストランナーの Proteus Scheme 移行 ＆ Python スクリプト廃止 (ID: 1110)

## 1. 概要 / Summary

[Issue #1108](1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md) で整備した `(proteus process)`（`process-run`, `process-run-parallel`, `directory-walk`, `make-temp-directory`, `delete-directory-recursive`, `%posix-monotonic-ns`）および [Issue #1109](1109-self-host-lint-sexpr-in-proteus-scheme.md) のセルフホスト AOT ツール化パターンを基盤として、以下の 2 本の Python スクリプトを Proteus Scheme へ完全移行し、**旧 Python スクリプト 2 本（`scripts/verify_r7rs_traceability.py`・`tests/r7rs/run_r7rs_jit_cng.py`）を `git rm` により完全に廃止・削除した**：

1. **`scripts/verify_r7rs_traceability.py`（171 行）→ [`scripts/verify_r7rs_traceability_core.scm`](../../../../scripts/verify_r7rs_traceability_core.scm) + [`scripts/verify_r7rs_traceability.scm`](../../../../scripts/verify_r7rs_traceability.scm) + AOT ELF `build/verify_r7rs_traceability`**:
   - 再帰的 `.sld` ヘッダ監査（**125** ファイル）、`lib/core/*.scm` セクションコメント監査（**57** ファイル）、フロントエンド診断タグ `[R7RS §...]` 監査（`020_macro_expander.scm`・`030_desugar.scm` 各 2 件以上）、`docs/ref_r7rs_compliance.md` カバレッジ監査（§3 ＆ `Issue #658`〜`#665`）を $O(N)$ バイトベクタ走査で完全再現した。
   - **CI クリーンチェックアウト要件**: [`.github/workflows/ci.yml`](../../../../.github/workflows/ci.yml) および [`.githooks/pre-commit`](../../../../.githooks/pre-commit) では `make test_r7rs_traceability` が `./bootstrap.sh` および `make -j4 jit cng vm` の **前**（`bin/proteus` 未生成状態）に実行される。このため `build/lint_sexpr` と同一のデュアル実行方式を採用し、通常時（`USE_NATIVE_BOOT=1` かつ `FULL_BOOTSTRAP != 1`）は [`bin/proteus-boot`](../../../../bin/proteus-boot) + `build/proteus_stdlib_gc.o` からビルドされる AOT ELF `build/verify_r7rs_traceability` で実行し、`USE_NATIVE_BOOT=0` / `FULL_BOOTSTRAP=1` 環境では `$(RUN_PROTEUS_SCRIPT)`（`./bin/proteus` → `gosh`）へ循環依存なく自動フォールバックする。
2. **`tests/r7rs/run_r7rs_jit_cng.py`（493 行）→ [`tests/r7rs/run_r7rs_jit_cng_core.scm`](../../../../tests/r7rs/run_r7rs_jit_cng_core.scm) + [`tests/r7rs/run_r7rs_jit_cng.scm`](../../../../tests/r7rs/run_r7rs_jit_cng.scm)**:
   - [`tests/r7rs/r7rs_tests.scm`](../../../../tests/r7rs/r7rs_tests.scm)（2,564 行・**923** 件のトップレベル `test`/`test-assert`・19 セクション）の $O(N)$ バイトベクタ S 式分割・セクション別定義検証（`define-syntax` / `define-record-type` / `define` / `set!`）・`(begin prev core)` リライト・`(proteus process)` の `process-run-parallel`（`epoll` 単一イベントループ並列＋個別タイムアウト強制終了）によるマルチエンジン実行・差分一致集計・セクション別内訳表示・`--dump-failures`・`--strict` を完全再現した。
   - 実行対象ターゲット（`test_r7rs_jit_cng`・`test_r7rs_vm_cng`・`test_r7rs_aot`）はすべて `bin/proteus` を前提に持つため、`./bin/proteus` 上で `(import (proteus process))` を直接ドッグフーディング実行する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [docs/ref_r7rs_compliance.md](../../../ref_r7rs_compliance.md)（R7RS 準拠マトリクス・§3 トレーサビリティ規約・923 件実測記録）
- 関連 Issue:
  - 前提基盤: [Issue #1108 (Scheme スクリプト向け POSIX OS・プロセス出力キャプチャ基盤)](1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md)
  - 先行実績: [Issue #1109 (S 式リンタの Proteus Scheme セルフホスト化 ＆ AOT ツール化・Python 削除)](1109-self-host-lint-sexpr-in-proteus-scheme.md)
  - 移植元経緯: [Issue #1094 (`verify_r7rs_traceability.py` 移植 ＆ `test_r7rs_traceability` ゲート有効化)](1094-port-r7rs-traceability-verifier.md)
  - 後続予定: [Issue #1111 (ベンチマーク・プロファイラ・差分テストドライバ群の Proteus Scheme 移行)](../../1111-migrate-benchmark-profiler-and-differential-test-drivers-to-scheme.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成
- [x] [`scripts/verify_r7rs_traceability_core.scm`](../../../../scripts/verify_r7rs_traceability_core.scm)（純粋検証コア：$O(N)$ バイトベクタ読込・UTF-8 パターン走査・4 種監査関数・ポータブル `%trace-directory-walk`）
- [x] [`scripts/verify_r7rs_traceability.scm`](../../../../scripts/verify_r7rs_traceability.scm)（CLI エントリポイント：`--root <dir>`, `--help` / `-h`, 既存 Python 版同一バナー出力・終了コード `0`/`1`）
- [x] [`tests/r7rs/test_verify_r7rs_traceability.scm`](../../../../tests/r7rs/test_verify_r7rs_traceability.scm)（正常ツリー・4 種欠落負例・CWE-22 不正ルート拒否・CWE-59 シンボリックリンク非追跡・実リポジトリ監査の 9 単体テスト）
- [x] [`tests/r7rs/run_r7rs_jit_cng_core.scm`](../../../../tests/r7rs/run_r7rs_jit_cng_core.scm)（純粋ライブラリコア：$O(N)$ バイトベクタ S 式分割・`split-list-elements`・`extract-top-level-forms`・`is-bare-symbol?`・`rewrite-test-item`・`classify-engine-result`・CLI 引数解析・整形出力）
- [x] [`tests/r7rs/run_r7rs_jit_cng.scm`](../../../../tests/r7rs/run_r7rs_jit_cng.scm)（マルチエンジンテストランナー本体：`(proteus process)` `process-run` / `process-run-parallel` / `make-temp-directory` / `delete-directory-recursive` / `%posix-monotonic-ns` 使用）
- [x] [`tests/r7rs/test_run_r7rs_jit_cng.scm`](../../../../tests/r7rs/test_run_r7rs_jit_cng.scm)（ネスト `#|...|#`・`#;`・`|...|`・`#\`・`#(`・`#u8(`・`test-begin`/`test-end` スタック・`rewrite-test-item`・結果分類・CWE-674 深度ガード・実 `r7rs_tests.scm` 923 件抽出一致の 7 単体テスト）

### 廃止・削除対象 (`git rm`)
- [x] `scripts/verify_r7rs_traceability.py`（削除完了）
- [x] `tests/r7rs/run_r7rs_jit_cng.py`（削除完了）

### 更新対象
- [x] [`Makefile`](../../../../Makefile)（`VERIFY_R7RS_TRACEABILITY_DEP` / `VERIFY_R7RS_TRACEABILITY_CMD` 追加、`.PHONY` へ `test_r7rs_traceability` / `test_verify_r7rs_traceability` / `test_run_r7rs_jit_cng` / `test_r7rs_vm_cng` 追加）
- [x] [`mk/build.mk`](../../../../mk/build.mk)（`build/verify_r7rs_traceability` AOT ELF ビルドルール新設）
- [x] [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（`test_r7rs_traceability`・`test_r7rs_jit_cng`・`test_r7rs_vm_cng`・`test_r7rs_aot` の Python 呼び出しを Scheme / AOT 実行へ切替、および `test_verify_r7rs_traceability`・`test_run_r7rs_jit_cng` ターゲット追加）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`lint_sexpr` 対象へ新規 `.scm` 6 ファイルを追加して自己リント・Dogfooding）
- [x] [`.githooks/pre-commit`](../../../../.githooks/pre-commit)（`make test_r7rs_traceability` が Python スクリプトなしで通過することを検証）
- [x] [`.github/workflows/ci.yml`](../../../../.github/workflows/ci.yml)（クリーンチェックアウト CI 導線で `bin/proteus` 未ビルド状態のまま `make test_r7rs_traceability` が通過することを検証）
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md)（最新実行コマンドの `run_r7rs_jit_cng.py` リンクを `run_r7rs_jit_cng.scm` へ更新）
- [x] [`.agents/agents/software-quality-assurance-specialist.agent.md`](../../../../.agents/agents/software-quality-assurance-specialist.agent.md)（`verify_r7rs_traceability.scm` 125 `.sld` + 57 `lib/core/*.scm` ＆ `run_r7rs_jit_cng.scm` へ更新）
- [x] [`.agents/agents/systems-auditor.agent.md`](../../../../.agents/agents/systems-auditor.agent.md)（`verify_r7rs_traceability.scm` へ更新）

### 参照パターン（変更なし）
- [`scripts/run_scheme_shard.scm`](../../../../scripts/run_scheme_shard.scm)（CoW 並列実行・CWE-22 パス検証・終了コード管理パターンの参照先）
- [`scripts/lint_sexpr.scm`](../../../../scripts/lint_sexpr.scm) ＆ [`scripts/lint_sexpr_core.scm`](../../../../scripts/lint_sexpr_core.scm)（$O(N)$ バイトベクタ走査・AOT ELF + `RUN_PROTEUS_SCRIPT` デュアル実行パターンの参照先）
- [`lib/core/process.scm`](../../../../lib/core/process.scm) ＆ [`lib/proteus/process.sld`](../../../../lib/proteus/process.sld)（`(proteus process)` API 定義）

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-22 / CWE-59**（パストラバーサル・シンボリックリンクループ） | `--root` 引数への NUL バイト・`..` 注入、あるいは `lib/` 配下のシンボリックリンク循環による無限再帰・リポジトリ外ファイル読込 | `--root` および走査対象パス中の空文字・NUL バイト・`..` セグメント（`%trace-invalid-root?`）を拒否する。走査には `(proteus process)` の `directory-walk`（`AT_SYMLINK_NOFOLLOW` ＆ `max-depth = 64` 既定）を使用し、Gauche フォールバック側も `file-is-symlink?` による非追跡と深さ上限 64 を強制する。 |
| **CWE-78**（コマンドインジェクション） | テストランナーがサブプロセス起動時にシェル経由で式やパスを展開してしまう | `process-run` / `process-run-parallel` の `argv` リスト直接 `sys-execve` 起動のみを使用し、シェル呼び出し（`/bin/sh -c`）を一切行わない。 |
| **CWE-377**（安全でない一時ファイル競合 / TOCTOU） | テストケース用 `.scm` ファイルを予測可能な `/tmp` パスへ作成し、競合・シンボリックリンク差し替え・残骸リークを招く | 実行ごとに `(make-temp-directory "proteus-r7rs")`（`sys-getrandom` 64-bit hex サフィックス＋原子的 `#o700` 作成）で専用作業ディレクトリを 1 つ作成し、`guard` により正常終了・例外終了の双方で `(delete-directory-recursive tmpdir)` を確実に実行する。 |
| **CWE-400**（リソース枯渇・デッドロック・孤児プロセス） | Proteus の UTF-8 `string-ref` による $O(N^2)$ 遅延、巨大ファイル読込による OOM、暴走テスト子プロセスによるハングや孫プロセス残留 | ファイル読込は `open-binary-input-file` + チャンク `read-bytevector`（64 MiB 上限）＋`bytevector-u8-ref` の $O(N)$ 線形走査とする。サブプロセス実行は `process-run` / `process-run-parallel` に `timeout-ms`（`1500` / `3000`）と `max-output-bytes`（1 MiB）を明示指定し、タイムアウト時はプロセスグループ一括強制終了＋ゾンビ回収を保証する。`--workers` は `1..64` に厳格制限する。 |
| **CWE-674**（無制限再帰によるスタックオーバーフロー） | 極端に深いネスト括弧・ネスト `#|...|#`・連鎖 `#;` により S 式分割器がスタックを超過する | `%r7rs-skip-ws-and-comments`・`%r7rs-read-one-datum-span`・`%r7rs-scan-list-span` に明示的深度上限（`*r7rs-runner-max-depth* = 1024`）を設け、超過時はクラッシュさせず安全エラーへ遷移する。 |
| **CWE-1333**（ReDoS / 正規表現バックトラッキング） | `verify_r7rs_traceability` のパターン照合で病的入力に対し指数時間バックトラッキングが発生する | 汎用バックトラッキング正規表現を避け、`;;+.*§`（行内の `";;"` 後方での UTF-8 `0xC2 0xA7` 検出）および `\[R7RS\s+§[^\]]+\]`（固定決定性状態機械）を $O(N)$ 単一パスバイトベクタ走査で実装する。 |
| **CI / Bootstrap 循環回避 & Self-Hosting 規約** | クリーン CI で `bin/proteus` 未ビルド時に `test_r7rs_traceability` が失敗する、または新規 `.scm` が自己ホスト制約（二項 `+`/`*` 等）に違反する | `build/verify_r7rs_traceability` は `bin/proteus-boot` + `build/proteus_stdlib_gc.o` で事前生成可能とし、`FULL_BOOTSTRAP=1` / `USE_NATIVE_BOOT=0` では `RUN_PROTEUS_SCRIPT` へフォールバックする。新規 6 `.scm` すべてを `make lint_sexpr` 対象に追加し、コンパイラ/ランナー本体側の `make verify_zero_gauche` 違反をゼロに維持する。 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1110-migrate-r7rs-traceability-and-runner-scripts-to-scheme`

1. [`scripts/verify_r7rs_traceability_core.scm`](../../../../scripts/verify_r7rs_traceability_core.scm)・[`scripts/verify_r7rs_traceability.scm`](../../../../scripts/verify_r7rs_traceability.scm)・[`tests/r7rs/test_verify_r7rs_traceability.scm`](../../../../tests/r7rs/test_verify_r7rs_traceability.scm): $O(N)$ バイトベクタ走査による 4 種監査、`build/verify_r7rs_traceability` AOT ELF ＆ `FULL_BOOTSTRAP=1`/`gosh` フォールバック、9 単体テスト（正常系・4 種異常系・CWE-22/59・実リポジトリ）を実装。
2. [`tests/r7rs/run_r7rs_jit_cng_core.scm`](../../../../tests/r7rs/run_r7rs_jit_cng_core.scm)・[`tests/r7rs/run_r7rs_jit_cng.scm`](../../../../tests/r7rs/run_r7rs_jit_cng.scm)・[`tests/r7rs/test_run_r7rs_jit_cng.scm`](../../../../tests/r7rs/test_run_r7rs_jit_cng.scm): $O(N)$ バイトベクタ S 式分割・`(proteus process)` `process-run`/`process-run-parallel`/`make-temp-directory`/`delete-directory-recursive`・全 CLI オプション・7 単体テストを実装。
3. Python 版とのパリティ確認（`diff -u` 0 差分および全 923 件・19 セクション完全一致）後に `scripts/verify_r7rs_traceability.py`・`tests/r7rs/run_r7rs_jit_cng.py` を `git rm` で削除。
4. [`Makefile`](../../../../Makefile)・[`mk/build.mk`](../../../../mk/build.mk)・[`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)・[`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)・[`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md)・[`.agents/agents/software-quality-assurance-specialist.agent.md`](../../../../.agents/agents/software-quality-assurance-specialist.agent.md)・[`.agents/agents/systems-auditor.agent.md`](../../../../.agents/agents/systems-auditor.agent.md) を更新し、全品質ゲートを検証。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `scripts/verify_r7rs_traceability.py` および `tests/r7rs/run_r7rs_jit_cng.py` が `git rm` により完全に廃止・削除され、リポジトリ内のコード・Makefile・フック・CI・アクティブ設定からこれら `.py` 版への実行参照が 0 件であること
- [x] [`scripts/verify_r7rs_traceability_core.scm`](../../../../scripts/verify_r7rs_traceability_core.scm)・[`scripts/verify_r7rs_traceability.scm`](../../../../scripts/verify_r7rs_traceability.scm)・[`tests/r7rs/test_verify_r7rs_traceability.scm`](../../../../tests/r7rs/test_verify_r7rs_traceability.scm) が実装され、AOT ELF `build/verify_r7rs_traceability`・`./bin/proteus`・`FULL_BOOTSTRAP=1` (`gosh`) のすべてで Python 版とバイト単位同一の検証結果（125 `.sld` ＆ 57 `lib/core/*.scm` ＆ フロントエンド診断タグ ＆ `ref_r7rs_compliance.md`）を返すこと
- [x] [`tests/r7rs/run_r7rs_jit_cng_core.scm`](../../../../tests/r7rs/run_r7rs_jit_cng_core.scm)・[`tests/r7rs/run_r7rs_jit_cng.scm`](../../../../tests/r7rs/run_r7rs_jit_cng.scm)・[`tests/r7rs/test_run_r7rs_jit_cng.scm`](../../../../tests/r7rs/test_run_r7rs_jit_cng.scm) が `(proteus process)` を用いて実装され、`r7rs_tests.scm` の 923 件・19 セクション・全 CLI オプション（`--include-vm` / `--include-no-jit` / `--include-pure-aot` / `--only-pure-aot` / `--dump-failures` / `--strict` / `--workers`）が Python 版と同等以上の性能・正確性で動作すること
- [x] 第 4 節の全セキュリティ要件（CWE-22 / 59 / 78 / 377 / 400 / 674 / 1333・一時ディレクトリ確実削除・非シェル実行・ゾンビ/FD リークなし）が単体テストおよび実機実行で検証されること
- [x] 以下の必須品質ゲートがすべて 100% PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr`（432 ファイル括弧バランス一致）＆ `make test_lint_sexpr`（27/27 PASS）
  - `make test_verify_r7rs_traceability`（9/9 PASS ＋ AOT CLI 検査）＆ `make test_r7rs_traceability`（通常 AOT・`FULL_BOOTSTRAP=1`・`USE_NATIVE_BOOT=0` すべて PASS）
  - `make test_run_r7rs_jit_cng`（7/7 PASS ＋ `--help` PASS）
  - `make test_r7rs_jit_cng`（全 4 エンジン `923/923` PASS ＋ Issue `#1063` 回帰スイート 4 モード PASS）
  - `make test_r7rs_vm_cng`（3 エンジン `923/923` PASS）＆ `make test_r7rs_aot`（`proteus-cng --pure-aot` `923/923` PASS ＋ Issue `#1064` 回帰スイート PASS）
  - `make check_scheme_no_diff`（0 diff lines across 2 Scheme suites vs baseline `d3d692d`）
  - `./bootstrap.sh`（3 段階 `stage2-modular == stage3-modular` ビット完全一致、SHA-256 `6e3719d4a5b37c453be9e35266a1da0c692876fb28c9efabdeb4fab95bdc2381`）
  - `make -j4 jit cng vm` ＆ `make test_fast`（39 Nanopass 1046/1046・C99 PCH 28/28 & 18/18・`pure-scheme-runtime` 27/27・In-Memory Pipeline 6/6）＆ `make test_verify_regression`（73/73 PASS）＆ `bash .githooks/pre-commit`

---

## 7. 実装・検証サマリー / Implementation & Verification Summary

- **パリティ検証結果（Python 版削除前）**:
  - `verify_r7rs_traceability`: `./build/verify_r7rs_traceability`（`0.051s`）・`./bin/proteus`・`gosh` の 3 実行経路すべてが `python3 scripts/verify_r7rs_traceability.py`（`0.026s`）と `diff -u` 0 差分（125 `.sld`・57 `lib/core/*.scm`・フロントエンド診断タグ・`ref_r7rs_compliance.md` 100% PASS）。
  - `run_r7rs_jit_cng`: 削除直前の直接比較で `bin/proteus` `3.56s`・`bin/proteus-cng` `10.72s`・`proteus --no-jit` `3.58s`・`bin/proteus-vm` `2.36s`・`cng --pure-aot` `11.52s`（Python 版 `11.54s`）で全 19 セクション **923/923** 完全一致、一時ディレクトリ残存 0 件。
- **実装時の技術的知見**:
  1. Proteus の `bytevector-copy!` は R7RS 準拠の `(bytevector-copy! to at from start end)`（第 5 引数は長さではなく終端インデックス）であり、スライス切り出しでは `(+ start len)` / `(- tn 1)` を渡すことで全 923 件抽出を正確に実現した。
  2. Proteus の UTF-8 文字列は内部表現が C 文字列境界の影響を受けるため、CWE-22 の経路検査は `bytevector` レベルでの NUL 検査と併用して空文字・`..` セグメント検査を `%trace-invalid-root?` に統合した。
- **最終品質ゲート実測結果（Python 削除後）**:
  - `make test_r7rs_jit_cng`: `bin/proteus` `5.24s`・`bin/proteus-cng` `13.37s`・`proteus --no-jit` `6.09s`・`bin/proteus-vm` `4.59s`（すべて `923/923` PASS、3-way 一致 `923/923`、Issue `#1063` 4 モード PASS）。
  - `make test_r7rs_vm_cng`: `bin/proteus` `5.70s`・`bin/proteus-cng` `13.84s`・`bin/proteus-vm` `4.65s`（すべて `923/923` PASS）。
  - `make test_r7rs_aot`: `cng --pure-aot` `14.66s`（`923/923` PASS、Issue `#1064` PASS）。
  - `./bootstrap.sh`: 全 14 モジュール・`proteus_stdlib`（`.s`/`.o`）・最終 ELF `stage2-modular == stage3-modular` ビット完全一致（SHA-256 `6e3719d4a5b37c453be9e35266a1da0c692876fb28c9efabdeb4fab95bdc2381`）。
