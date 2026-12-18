---
ID: 1109
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-18
---

# [FEAT/ENH] Phase 3: S 式リンタ（lint_sexpr / test_lint_sexpr）の Proteus Scheme セルフホスト化 ＆ AOT ツール化 (ID: 1109)

## 1. 概要 / Summary

`scripts/lint_sexpr.py`（897 行）および `tests/compiler/test_lint_sexpr.py`（23 単体テスト）を Proteus Scheme で完全再実装し、ネイティブ AOT ELF ツール（`build/lint_sexpr`）およびポータブル Scheme 実行経路へ移行した上で、**既存の Python スクリプト 2 本（`scripts/lint_sexpr.py` / `tests/compiler/test_lint_sexpr.py`）を完全に廃止・削除（`git rm`）** した。

### 実測ベースラインと設計制約
- **Python 版ベースライン実測**:
  - `PASSES`（99 ファイル）: **`1.468s`**
  - `make lint_sexpr`（全 423 ファイル）: **`2.115s`**（同一比較時 `2.244s`）
- **AOT ELF 化後の実測**:
  - `make lint_sexpr`（全 426 ファイル・自己リント含む）: **`0.643s`**（Python 比 **3.29×〜3.49× 高速化**）
- **デュアル実行・ブートストラップ循環回避要件**:
  - 通常時（`USE_NATIVE_BOOT=1` かつ `FULL_BOOTSTRAP != 1`）は、[`bin/proteus-boot`](../../../../bin/proteus-boot) + `build/proteus_stdlib_gc.o` でビルドされた AOT ネイティブバイナリ `build/lint_sexpr` を一次実行器として使用する。
  - `build/compiler.scm` を再構築する必要がある `USE_NATIVE_BOOT=0` / `FULL_BOOTSTRAP=1` 環境では、`build/lint_sexpr` への循環依存を避けるため `./bin/proteus` → `$(RUN_SCHEME)`（`gosh` / `ilisp`）へ自動フォールバックし、純粋 Scheme としても 100% 同一の検証結果・終了コードを返す。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [docs/processes/MNG-01-document_ledger.md](../../../processes/MNG-01-document_ledger.md)
  - [docs/designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md](../../../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- 関連 Issue:
  - 先行実績: [Issue #1107 (統計回帰検証スクリプト群の Proteus Scheme 移行・Python 削除)](1107-migrate-statistical-regression-scripts-to-scheme.md)
  - 先行基盤: [Issue #1108 (Scheme スクリプト向け POSIX OS・プロセス出力キャプチャ基盤)](1108-extend-posix-os-and-process-capture-primitives-for-scheme-scripts.md)
  - 後続予定: [Issue #1110 (R7RS トレーサビリティ検証・テストランナーの Scheme 移行)](../../1110-migrate-r7rs-traceability-and-runner-scripts-to-scheme.md)
  - 後続予定: [Issue #1111 (ベンチマーク・プロファイラ・差分テストドライバの Scheme 移行)](../../1111-migrate-benchmark-profiler-and-differential-test-drivers-to-scheme.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成
- [x] [`scripts/lint_sexpr_core.scm`](../../../../scripts/lint_sexpr_core.scm)（純粋ライブラリコア：`lint-scheme-source`, `is-compiler-source-path?`, `check-proteus-compat-bv`, `lint-file`, `format-lint-error`, `lint-error-*` アクセサ群）
- [x] [`scripts/lint_sexpr.scm`](../../../../scripts/lint_sexpr.scm)（CLI エントリポイント：`--quiet` / `-q`, `--help` / `-h`, 複数ファイル走査, stdout/stderr・終了コード `0`/`1`）
- [x] [`tests/compiler/test_lint_sexpr.scm`](../../../../tests/compiler/test_lint_sexpr.scm)（既存 23 単体テスト完全移植 ＋ unary/ternary `-`・CWE-22/674・UTF-8 カラム検証の計 27 テスト）

### 廃止・削除対象 (`git rm`)
- [x] `scripts/lint_sexpr.py`（削除完了）
- [x] `tests/compiler/test_lint_sexpr.py`（削除完了）

### 更新対象
- [x] [`Makefile`](../../../../Makefile)（`LINT_SEXPR_DEP`, `LINT_SEXPR_CMD`, `LINT_SEXPR_CHECK` マクロ更新）
- [x] [`mk/build.mk`](../../../../mk/build.mk)（`build/lint_sexpr` AOT ELF ビルドルール新設、`$(PYTHON) scripts/lint_sexpr.py` 呼び出し 8 箇所を `$(LINT_SEXPR_CMD)` へ置換）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`lint_sexpr` ターゲットへ自己リント対象 `scripts/lint_sexpr_core.scm` / `scripts/lint_sexpr.scm` / `tests/compiler/test_lint_sexpr.scm` 追加 ＆ `test_lint_sexpr` ターゲット切替）
- [x] [`mk/test_c99.mk`](../../../../mk/test_c99.mk)（`generate_c99_parser` / `build/c_driver_runner.scm` の `$(PYTHON) scripts/lint_sexpr.py` 置換）
- [x] [`tests/peg/test_peg_self_hosting_aot.sh`](../../../../tests/peg/test_peg_self_hosting_aot.sh)（`${PYTHON} scripts/lint_sexpr.py` を `./build/lint_sexpr` / `./bin/proteus` / `${RUN_SCHEME}` 優先切替へ置換）
- [x] [`.githooks/pre-commit`](../../../../.githooks/pre-commit) ＆ [`.github/workflows/ci.yml`](../../../../.github/workflows/ci.yml)（クリーンチェックアウト CI 導線で Python 版なしに `lint_sexpr` / `test_lint_sexpr` 通過を検証）
- [x] 参照ドキュメント・エージェント規約更新：[`CONTRIBUTING.md`](../../../../CONTRIBUTING.md), [`.agents/AGENTS.md`](../../../../.agents/AGENTS.md), [`.agents/skills/refine-existing-feature/SKILL.md`](../../../../.agents/skills/refine-existing-feature/SKILL.md), [`.agents/agents/software-quality-assurance-specialist.agent.md`](../../../../.agents/agents/software-quality-assurance-specialist.agent.md), [`.agents/agents/project-manager.agent.md`](../../../../.agents/agents/project-manager.agent.md), [`.agents/agents/it-specialist-programming-languages-and-compilers.agent.md`](../../../../.agents/agents/it-specialist-programming-languages-and-compilers.agent.md), [`.agents/agents/software-development.agent.md`](../../../../.agents/agents/software-development.agent.md)

---

## 4. セキュリティ脅威分析・防御要件 / Security Threat Model

| CWE / 分類 | 脅威シナリオ | 防御要件 / Mitigation |
| :--- | :--- | :--- |
| **CWE-400**（リソース枯渇 / $O(N^2)$ アルゴリズム遅延・OOM） | Proteus の UTF-8 文字列に対する `string-ref` は先頭からの UTF-8 走査により大規模ファイルで $O(N^2)$ になり得る。また巨大バイナリや不正ファイルの読み込みでメモリ枯渇を招く。 | ソース読み込みは `open-binary-input-file` + チャンク `read-bytevector` に統一し、`bytevector-u8-ref` で **$O(N)$ 線形バイト走査** を行う。最大ファイルサイズ上限（64 MiB）を設け、エラー行テキスト抽出はエラー発生時のみ遅延切り出しとする。 |
| **CWE-674**（無制限再帰によるスタックオーバーフロー） | 極端に深くネストされた `((((...))))` 入力により `%parse-tokens` や `%compat-check-expr!` の再帰がスタック（VM オペランドスタック 16,384 含む）を超過する。 | 明示的な最大ネスト深度上限（`*lint-max-nesting-depth* = 1024`）を構文解析および互換性検査の双方に導入し、超過時はクラッシュや VM スタック例外ではなく診断付き `LintError` を返して終了コード `1` で安全停止する。 |
| **CWE-22 / CWE-158**（パス正規化バイパス / NUL バイト注入） | `tests/../src/core/foo.scm` のような非正規化パスで `is-compiler-source-path?` の検査をすり抜ける、あるいは CLI 引数に NUL バイトが含まれる。 | `is-compiler-source-path?` で `\` → `/` 置換・`.` 除去・`..` 畳み込みの完全パス正規化を実施する。CLI 入力パス中の NUL バイト（`0x00`）は事前拒否する。 |
| **CWE-78**（コマンド / シェルインジェクション） | 任意パスを含む Makefile / シェル経由呼び出しでの引数展開事故。 | `LINT_SEXPR_CMD` は直接バイナリ＋`argv` 渡しとし、`eval` 等を介さない。 |
| **Self-Hosting Circularity & Dogfooding** | `build/lint_sexpr` 自身が `build/compiler.scm` を必要とすると循環依存になる。またリンタ自身が自己ホスト制約を破るリスクがある。 | `build/lint_sexpr` は `USE_NATIVE_BOOT=1` かつ `FULL_BOOTSTRAP != 1`（[`bin/proteus-boot`](../../../../bin/proteus-boot) 使用時）のみ依存・ビルドし、それ以外は `./bin/proteus` → `$(RUN_SCHEME)` へフォールバックする。さらに `make lint_sexpr` 対象へ `scripts/lint_sexpr_core.scm` / `scripts/lint_sexpr.scm` / `tests/compiler/test_lint_sexpr.scm` を追加して自己検証（Dogfooding）する。 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1109-self-host-lint-sexpr-in-proteus-scheme`

1. [`scripts/lint_sexpr_core.scm`](../../../../scripts/lint_sexpr_core.scm): Pass 1（`%lint-pass1-bv`）と Pass 2（`%tokenize-bv`, `%lint-is-number-literal?`, `%parse-tokens`, `check-proteus-compat-bv`）をすべて $O(N)$ バイトベクタ走査・トップレベル関数（Proteus AOT 開発での内部クロージャ特化参照回避）・`*lint-max-nesting-depth* = 1024` 上限・CWE-22 パス正規化・バイナリ算術互換で実装。
2. [`scripts/lint_sexpr.scm`](../../../../scripts/lint_sexpr.scm) ＆ [`mk/build.mk`](../../../../mk/build.mk) ＆ [`Makefile`](../../../../Makefile): CLI ラッパと `build/lint_sexpr`（`build/proteus_stdlib_gc.o` リンク）を構築し、`LINT_SEXPR_DEP` / `LINT_SEXPR_CMD` / `LINT_SEXPR_CHECK` で通常 AOT / `FULL_BOOTSTRAP=1` フォールバックを切替可能に整備。
3. [`tests/compiler/test_lint_sexpr.scm`](../../../../tests/compiler/test_lint_sexpr.scm): Python 版の全 23 テスト＋`'-'` 引数数検査・CWE-22 正規化・CWE-674 超過停止・UTF-8 マルチバイトカラム追跡の 27 テストを移植。
4. Python 版（423 ファイル＋全エラー/互換違反フィクスチャ）との 100% バイト単位差分パリティ確認後、`scripts/lint_sexpr.py` と `tests/compiler/test_lint_sexpr.py` を `git rm` により完全削除。
5. [`mk/build.mk`](../../../../mk/build.mk)・[`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)・[`mk/test_c99.mk`](../../../../mk/test_c99.mk)・[`tests/peg/test_peg_self_hosting_aot.sh`](../../../../tests/peg/test_peg_self_hosting_aot.sh) およびドキュメント・`.agents/` 配下の全参照を移行し、全品質ゲートを検証。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `scripts/lint_sexpr.py` および `tests/compiler/test_lint_sexpr.py` が `git rm` により完全に廃止・削除され、リポジトリ内のコード・Makefile・フック・CI・アクティブ設定から `.py` 版への参照が 0 件であること
- [x] [`scripts/lint_sexpr_core.scm`](../../../../scripts/lint_sexpr_core.scm)・[`scripts/lint_sexpr.scm`](../../../../scripts/lint_sexpr.scm)・[`tests/compiler/test_lint_sexpr.scm`](../../../../tests/compiler/test_lint_sexpr.scm) が Proteus Scheme で実装され、既存 23 テスト相当＋CWE-22/674/UTF-8/`-` の計 27 テストすべてに 100% PASS し、Python 版とバイト単位同一の診断出力を提供すること
- [x] スタンドアロン AOT ELF `build/lint_sexpr` が `make lint_sexpr`（426 ファイル）を **`0.643s`** で完了し、Python 版ベースライン（`2.115s`）を大きく上回る高速性で動作し、かつ `RUN_SCHEME`（`gosh` / `ilisp`）フォールバックでも循環依存なく動作すること
- [x] 以下の必須品質ゲートがすべて 100% PASS すること：
  - `make verify_zero_gauche`
  - `make lint_sexpr`（426 ファイル自己リント含む、`0.643s`）＆ `make test_lint_sexpr`（27/27 PASS × 全 5 Proteus モード＋`gosh`＋`build/lint_sexpr` CLI スモーク＋`FULL_BOOTSTRAP=1` フォールバック）
  - `make test_r7rs_traceability`（125 `.sld` ＆ 57 `lib/core/*.scm` 100% PASS）
  - `make check_scheme_no_diff`（baseline `8f48c4b` 比で 0 diff lines across 2 Scheme suites）
  - `./bootstrap.sh`（3 段階 `stage2-modular == stage3-modular` ビット完全一致、SHA-256 `6e3719d4a5b37c453be9e35266a1da0c692876fb28c9efabdeb4fab95bdc2381`、全 14 モジュール・`proteus_stdlib` 一致、Stage 3 スモーク `42`）
  - `make test_peg_self_hosting_aot` ＆ `make test_verify_regression`（73/73 PASS）
  - `make test_fast`（39 Nanopass 1046/1046・C99 PCH 28/28 & 18/18・`pure-scheme-runtime` 27/27・In-Memory Pipeline 6/6）＆ `bash .githooks/pre-commit`

---

## 7. 実装・検証サマリー / Implementation & Verification Summary

- **Python 廃止前パリティ検証**: 全 423 ソースおよび 6 種のエラー・自己ホスト互換違反フィクスチャ（未閉 `(`, 余剰 `)`, 未閉文字列, 未閉 `#|`, 9 種の `bad_compat.scm`, 欠損ファイル）において、Python 版・`./build/lint_sexpr`・`./bin/proteus`・`gosh` 間で終了コード・標準出力・標準エラー出力の 100% バイト一致を確認した後に Python 2 ファイルを `git rm` 削除した。
- **VM スタック安全上限 (`*lint-max-nesting-depth* = 1024`)**: 当初案 `4096` は `bin/proteus-vm` / `--mode=tiered` のオペランドスタック上限 `16384` を超過したため、`1024`（検証テスト深度 `1100`）に設定し、AOT・`tiered`・`trace`・`eval`・`cng`・`vm`・`gosh` の全環境で 27/27 PASS を達成した。
- **AOT ビルド設計上の知見**: `%compat-check-*` 群が内部定義クロージャをトップレベルへ渡す構造では AOT のグローバル特化参照が未解決シンボルを生むため、`ctx` ベクタを引数に取る純粋トップレベル関数群として整理し、ゼロクロージャ割当かつ高速な AOT リンクを実現した。
