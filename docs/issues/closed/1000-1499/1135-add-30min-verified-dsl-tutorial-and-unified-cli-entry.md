---
ID: 1135
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] 「30分で検証付き小言語を作る」トップレベル DSL チュートリアル (examples/dsl/) ＆ 統一 proteus サブコマンド導線の整備 (ID: 1135)

## 1. 概要 / Summary
現在リポジトリ最上位の `examples/` 配下には [`examples/tcp/`](../../../examples/tcp/) と [`examples/http/`](../../../examples/http/) のみが配置され、ワークベンチ実例は [`src/workbench/examples/cti_ql.scm`](../../../src/workbench/examples/cti_ql.scm)（340 行 / 約 16 KB）に埋没している。また CLI も複数バイナリ（`proteus`, `proteus-cng`, `proteus-vm`, `proteus-cc`, `proteus-cogen`）が並列露出している。本 Issue では約 20 行の PEG 文法と約 40 行のステージ多相評価器から専用コンパイラ・Zero-libc ELF を導出するトップレベル看板チュートリアル `examples/dsl/mini_rules/`（「30分で検証付き小言語を作る」＋60秒デモ）を新設し、後方互換を保った統一サブコマンド体系 `proteus <run|build|cogen|verify|cc|export>` を整備する。

### DSL 選定方針 (`mini_rules` を採用)
看板チュートリアルには [`src/workbench/examples/cti_ql.scm`](../../../src/workbench/examples/cti_ql.scm) ではなく **`examples/dsl/mini_rules/`** を採用する。
- **シンプルさ**: 符号付き整数のみ（文字列・正規表現なし）、PEG 文法約 20 行＋ステージ多相評価器コア約 40 行で完結する。
- **Zero-libc ELF 適合性**: 位置引数（整数のみ）→ 終了コード（`0=ALLOW` / `1=DROP` / `2=ALERT`）のため、生成 ELF が `printf` や文字列パースランタイムに依存しない最小構成になる。
- **直感性**: HTTP/TCP ログ・パケットのフィルタ判定ルールとして用途が即座に伝わる。
- **既存例の位置づけ**: [`src/workbench/examples/cti_ql.scm`](../../../src/workbench/examples/cti_ql.scm) は `docs/guide_dsl_workbench.md` 内で文字列比較・固定フレーム記述子 (`gfd`)・Direct Cogen ルール拡張を含む発展例として参照する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-25 §5.2 (「30分で検証付き小言語を作る」最短オンボーディング導線 ＆ 統一 CLI)](../../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#52-30分で検証付き小言語を作る最短オンボーディング導線--統一-cli)
  - [DSN-33-22 (言語ワークベンチ設計書)](../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [REQ-01 (REQ-FR-05, REQ-FR-08)](../../requirements/REQ-01-system_requirements.md)
  - 前提完了 Issue: [Issue #1134 (Zero-Gauche Direct Cogen ＆ `(proteus workbench)` 整備)](1134-realize-zero-gauche-direct-cogen-and-workbench-library.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] `examples/dsl/mini_rules/` (`rules.peg`, `rules_interp.scm`, `sample.rules`, `README.md` 新設)
- [x] [examples/README.md](../../../examples/README.md)
- [x] [docs/guide_dsl_workbench.md](../../guide_dsl_workbench.md)（新設）
- [x] [docs/README.md](../../README.md), [MNG-01-document_ledger.md](../../processes/MNG-01-document_ledger.md)
- [x] [src/driver/jit.scm](../../../src/driver/jit.scm), [src/driver/cli_common.scm](../../../src/driver/cli_common.scm), [src/driver/driver.scm](../../../src/driver/driver.scm)
- [x] [src/workbench/cogen.scm](../../../src/workbench/cogen.scm)
- [x] [tests/workbench/test_mini_rules_e2e.sh](../../../tests/workbench/test_mini_rules_e2e.sh)（新設）, [mk/test_compiler.mk](../../../mk/test_compiler.mk), [Makefile](../../../Makefile)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1135-add-30min-verified-dsl-tutorial-and-unified-cli-entry`

### 4.1 `mini_rules` DSL ＆ 入出力仕様
- **目的**: HTTP/TCP イベント（整数フィールド）に対する簡易パケット／ログフィルタ判定ルールを記述する小言語。
- **戻り値（終了コード）**: `0` = `ALLOW`, `1` = `DROP`, `2` = `ALERT`
- **データ型**: 符号付き整数のみ（文字列・正規表現なし）。
- **規模目標**: PEG 文法 約 20 行 / ステージ多相評価器コア 約 40 行。

| カテゴリ | 要素 | 優先度（高→低） | 備考 |
| :--- | :--- | :---: | :--- |
| **リテラル** | 10進整数 (`[0-9]+`) | 1 | 例: `0`, `22`, `500` |
| **識別子** | `[a-zA-Z_][a-zA-Z0-9_]*` | 1 | 入力フィールド名（`status`, `latency`, `port`, `is_external` 等） |
| **括弧** | `( expr )` | 1 | グループ化 |
| **単項演算** | `!` | 2 | 論理否定（0 なら 1、それ以外なら 0） |
| **比較演算** | `==`, `!=`, `<`, `<=`, `>`, `>=` | 3 | 結果を 1（真） / 0（偽）で返す |
| **論理演算** | `&&`, `\|\|` | 4 | 短絡評価（0 を偽、非 0 を真とみなす） |
| **三項演算** | `cond ? then_expr : else_expr` | 5 | 右結合の条件分岐 |

- **サンプルルール (`sample.rules`)**:
  ```text
  (status >= 500 && latency > 200) ? 2 : (port == 22 && is_external == 1) ? 1 : 0
  ```
- **ステージ多相分離 (`rules_interp.scm`)**:
  - `Now`（コンパイル時 / 部分評価時）に消化するもの: PEG パース結果の AST 構造走査、演算子ディスパッチ（比較・論理・分岐）、定数畳み込み。
  - `Later`（実行時）に残すもの: 入力環境（フィールド値）の参照、入力値に対する整数比較・条件分岐。
  - 出力: 判定結果の整数（`0` / `1` / `2`）を終了コード（`$?`）として返す。
- **入出力インターフェース**:
  - 入力: 位置引数（整数のみ、出現順固定。例: `status latency port is_external` → `503 250 443 1`）。
  - 出力: プロセス終了コード（`$?`）。

### 4.2 統一 `proteus <subcommand>` CLI ディスパッチ設計
- 現状の役割分離:
  - `bin/proteus`（[src/driver/jit.scm](../../../src/driver/jit.scm) + [src/driver/cli_common.scm](../../../src/driver/cli_common.scm)）: ユーザー向け玄関口（VM / Tiered JIT / CNG 実行ドライバ）。
  - `build/proteus-modular` / `bin/proteus-boot`（[src/driver/driver.scm](../../../src/driver/driver.scm)）: AOT コンパイラ・`--cogen`・検証器本体。
  - `bin/proteus-cc`（`src/driver/c_driver.scm`）: C99 コンパイラ。
- **後方互換ルール**:
  - `argv[0]` が `proteus-cng` で終わる場合はサブコマンド横取りを絶対に行わない。
  - `argv[1]` が `("run" "build" "cogen" "verify" "cc" "export")` のいずれか、かつ `(not (file-exists? (car rest)))` の場合のみサブコマンドとしてディスパッチする（同名スクリプトファイルの直接実行を維持）。
- **サブコマンド転送表**:
  | サブコマンド | 実行方式 | 転送仕様 |
  | :--- | :--- | :--- |
  | `proteus run [opts] <file> [args...]` | インプロセス | 先頭 `"run"` を除去して `cli-parse-interpreter-args` へ渡す。`<file>` 到達以降はホストオプション解釈を停止し、`--grammar ... --input ... -- 503 250 443 1` をそのまま `(command-line)` へ渡す。 |
  | `proteus build [opts] <file> [-o <out>]` | `process-exec` | ネイティブコンパイラ（`PROTEUS_COMPILER` → 隣接 `proteus-modular` / `build/proteus-modular` / `bin/proteus-modular` / `bin/proteus-boot`）へ転送。ターゲット指定が無い場合は `--target=elf` を既定付与。 |
  | `proteus cogen [opts]` | `process-exec` | ネイティブコンパイラへ `--cogen` を先頭付与して転送。 |
  | `proteus verify [opts]` | `process-exec` | ネイティブコンパイラへ検証フラグ（`--audit-only`, `--verify-equiv`, `--verify-proofs`, `--audit-axioms`, `--model-boundary`）を転送。ファイルのみ指定時は `--audit-only` を既定付与。 |
  | `proteus cc [opts]` | `process-exec` | 隣接 `proteus-cc` へ転送。 |
  | `proteus export [opts]` | `process-exec` | ネイティブコンパイラへ転送。ターゲット未指定時は `--target=c` を既定付与（[Issue #1138](../../1138-implement-c-abi-shared-library-export-and-ffi-templates.md) / [#1140](../../1140-add-wasm32-wasi-export-via-zero-dep-c99-backend.md) と前方互換）。 |
- **統一ワークフロー例**:
  1. インタプリタ実行 (`Now`):
     `proteus run examples/dsl/mini_rules/rules_interp.scm --grammar examples/dsl/mini_rules/rules.peg --input examples/dsl/mini_rules/sample.rules -- 503 250 443 1`
  2. 専用コード導出 (`cogen`):
     `proteus cogen examples/dsl/mini_rules/rules_interp.scm --grammar examples/dsl/mini_rules/rules.peg --input examples/dsl/mini_rules/sample.rules -o build/mini_rules_compiled.scm`
  3. AOT ビルド (`build`):
     `proteus build build/mini_rules_compiled.scm -o build/mini_rules_bin`
  4. 単体実行:
     `./build/mini_rules_bin 503 250 443 1; echo $?`（期待値: `2`）
- **ヘルプ・引数パーサ更新**:
  - [src/driver/cli_common.scm](../../../src/driver/cli_common.scm): `cli-print-unified-help` にサブコマンド一覧を追記。
  - [src/driver/driver.scm](../../../src/driver/driver.scm): `parse-cli-arguments` / `print-compiler-help` を拡張し、`--cogen` モードで位置引数 `<interp.scm>`（`--interpreter` 省略時）と `--input <file>` / `--input=<file>`（`*cli-cogen-input*`）を受理する。

### 4.3 Direct Cogen ([src/workbench/cogen.scm](../../../src/workbench/cogen.scm)) 拡張
- **トークナイザ・パーサ拡張**: `%cg-tokenize-infix` および `%cg-parse-*` に単項 `!`、論理演算 `&&` / `||`（短絡評価）、右結合三項演算 `cond ? then_expr : else_expr` を§4.1の優先度順で追加する。既存の infix / S 式テストの互換性を維持する。
- **第 1 二村射影（特化残余コード導出）モード対応**:
  - `cogen-driver-prepare!` に `--input <guest-file>`（任意）が渡された場合は第 1 二村射影モードとして動作する:
    1. ゲストソースをパースし、部分評価器（`Now` で AST 走査・演算子ディスパッチ・定数畳み込みを消化、`Later` で自由変数のフィールド参照・比較・分岐を保持）を実行する。
    2. 自由フィールド変数を決定的順序で `(cdr (command-line))` の位置引数から `string->number`（厳格整数検証付き）で束縛し、判定結果を `(exit result)` で返す純粋 Scheme 残余コードを生成する。
    3. 出力先が `.scm` または `--emit-scheme-only` ならそのまま書き出し、それ以外は直接 ELF64 バイナリへコンパイルする。
  - `--input` 省略時は従来の第 2 二村射影モード（スタンドアロンコンパイラバイナリ合成）を完全維持する。

### 4.4 `examples/dsl/mini_rules/` ＆ ドキュメント整備
1. `examples/dsl/mini_rules/` 配下に以下を新規作成する:
   - `rules.peg`: 約 20 行の PEG 文法定義。
   - `rules_interp.scm`: `(proteus workbench)` を利用したステージ多相評価器コア（約 40 行）＋ `--grammar` / `--input` / `--` を扱う CLI ハーネス。
   - `sample.rules`: サンプルフィルタ判定ルール。
   - `README.md`: 60 秒クイックデモ・30 分チュートリアル 4 ステップ手順。
2. [examples/README.md](../../../examples/README.md) に `dsl/mini_rules/` セクションを追記する。
3. [docs/guide_dsl_workbench.md](../../guide_dsl_workbench.md) を新設し、チュートリアル解説・統一 `proteus` サブコマンドリファレンス・発展例 [`src/workbench/examples/cti_ql.scm`](../../../src/workbench/examples/cti_ql.scm) への導線をまとめる。
4. [docs/README.md](../../README.md) および [MNG-01-document_ledger.md](../../processes/MNG-01-document_ledger.md) を厳格に相対リンクのみで同期更新する。

### 4.5 セキュリティ脅威分析 ＆ 緩和策 (Threat Model)
| 脅威 / CWE | 発生箇所 | 緩和策 |
| :--- | :--- | :--- |
| **CWE-78** (OS コマンド注入) | `proteus <subcommand>` の外部バイナリ起動 | シェル経由を禁止し、`process-exec`（`sys-fork` + `sys-execve` 直接 argv 配列渡し）のみを使用する。 |
| **CWE-22** (パストラバーサル) | `--grammar`, `--input`, `-o` 出力先パス | `cli-safe-path-str?` および `cogen-validate-path` / `cogen-validate-output-path` で NUL バイト・危険文字・不正 `..` を拒否する。 |
| **CWE-20** (不適切な入力検証) | 位置引数（整数）・ルールファイル入力 | `rules_interp.scm` および生成残余コードの双方で `string->number` + `exact-integer?` 検証を行い、引数不足・非整数入力時は明確な診断メッセージと非 0 終了コードで終了する。 |
| **CWE-400** (無制御リソース消費) | 深すぎる括弧／三項演算・再帰評価 | `*cogen-cli-max-depth* = 500` および `rules_interp.scm` の明示的再帰深度ガードによりスタック枯渇を防止する。 |

### 4.6 E2E 検証スクリプト ＆ Makefile 統合
- `tests/workbench/test_mini_rules_e2e.sh` を新設し、`proteus run`（`Now`）と `proteus cogen` → `proteus build`（Zero-libc ELF）の結果一致、Tower Collapse 検査、および個別バイナリ後方互換性を自動検証する。
- [mk/test_compiler.mk](../../../mk/test_compiler.mk) および [Makefile](../../../Makefile) に `test_mini_rules_e2e` ターゲットを登録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `examples/dsl/mini_rules/`（`rules.peg`, `rules_interp.scm`, `sample.rules`, `README.md`）が新規構築され、`make lint_sexpr` を PASS すること。
- [x] `Now` インタプリタ実行（`proteus run`）と導出・ビルドした Zero-libc ELF（`proteus cogen ... --input ...` → `proteus build`）の終了コードが、`ALLOW=0`（`200 50 443 1`）、`DROP=1`（`200 50 22 1`）、`ALERT=2`（`503 250 443 1`）、`!` / `||` / 境界値ケースで完全一致し、不正・不足引数時に非 0 で失敗すること。
- [x] `proteus cogen --input ...` の残余コード（`build/mini_rules_compiled.scm`）が Tower Collapse 検査を PASS し、AST 解釈・ディスパッチシンボルを含まないこと。
- [x] 統一サブコマンド `proteus <run|build|cogen|verify|cc|export>` が動作し、既存の `proteus <script.scm>`, `proteus-cng`, `proteus-vm`, `proteus-cc`, `proteus-cogen`, `proteus-modular` のフラグ・動作互換性を 100% 維持すること。
- [x] [docs/guide_dsl_workbench.md](../../guide_dsl_workbench.md), [examples/README.md](../../../examples/README.md), [docs/README.md](../../README.md), [MNG-01-document_ledger.md](../../processes/MNG-01-document_ledger.md) が相対パスのみで同期されていること。
- [x] 必須品質ゲートを全件 PASS すること:
  - `make verify_zero_gauche` — PASS
  - `make lint_sexpr` (523 files) & `make test_lint_sexpr` (27/27) — PASS
  - `make test_r7rs_traceability` (168 `.sld` + 67 `.scm`) — PASS
  - `./bootstrap.sh` (`stage2-modular == stage3-modular`, SHA-256: `62c460fe45ff426853f5523a101ce67552d84edadd7d338bf865f6153da25f0e`) — PASS
  - `make -j4 jit cng vm` — PASS
  - `make test_workbench_cogen`, `make test_proteus_workbench_libs` (5 modes + AOT ELF + zero-embed + hot-reload), `make test_mini_rules_e2e` (6/6 groups) — PASS
  - `make check_scheme_no_diff` (0 diff lines) & `make test_fast` & `make test_verify_regression` & `bash .githooks/pre-commit` — PASS
