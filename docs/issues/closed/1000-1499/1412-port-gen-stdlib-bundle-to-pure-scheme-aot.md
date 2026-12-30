---
ID: 1412
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] コアビルドの完全脱 Python 化: gen_stdlib_bundle.py の純粋 Scheme / AOT バイナリ化 (ID: 1412)

## 1. 概要 / Summary
実コード監査の結果、`scripts/gen_stdlib_bundle.py`（582 行・本 Issue にて撤去）は、現在コアビルド（[mk/build.mk](../../../../mk/build.mk) L6–31）において唯一必須となっている Python スクリプトであることが確認された。

| 生成物 | CLI モード | 主な消費箇所 |
| :--- | :--- | :--- |
| `build/stdlib_bundle.scm` | `-o build/stdlib_bundle.scm <sources...>` | [src/core/stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm)（コンパイラ標準ライブラリ・ツリーシェイカ） |
| `build/wasm_stdlib_macros.scm` | `--macros-only -o ...` | [src/driver/wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm), [src/driver/wasm_codegen_preview_main.scm](../../../../src/driver/wasm_codegen_preview_main.scm) |
| `build/wasm_stdlib_macros_raw.scm` | `--macros-raw -o ...` | `build/proteus_stdlib.wasm.o` |
| `build/proteus_stdlib_wasm_obj.scm` | `--embed-binary <obj> -o ... --symbol '*proteus-stdlib-wasm-obj-b64*'` | `src/driver/wasm_compiler_main.scm` |

**ブートストラップ循環依存なし**: `build/gen_stdlib_bundle` は `bin/proteus-boot` でコンパイルし `build/proteus_kernel_stdlib_gc.o`（Layer-0 `PROTEUS_KERNEL_LIBS` のみ、`build/stdlib_bundle.scm` 非依存）へリンクする構成とし、[mk/build.mk](../../../../mk/build.mk) L953–1018 の既存 AOT ヘルパ（`build/lint_sexpr`, `build/gen_lib_registry`, `build/verify_module_headers`）と完全同一パターンで動作させる。`USE_NATIVE_BOOT=0` / `FULL_BOOTSTRAP=1` 時は `(cond-expand (gauche (use scheme.base) (use scheme.file)) (else))`（[Issue #1411](./1411-ci-test-verify-module-headers-gosh-string-to-utf8-unbound.md) 準拠）付きの `$(RUN_PROTEUS_SCRIPT)` へフォールバックする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - `scripts/gen_stdlib_bundle.py`（旧実装・撤去済）
  - [scripts/gen_lib_registry_core.scm](../../../../scripts/gen_lib_registry_core.scm)（AOT ビルドヘルパ参照パターン）
  - [src/core/stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm)
  - [mk/build.mk](../../../../mk/build.mk)
  - [Makefile](../../../../Makefile)
  - [Issue #1411](./1411-ci-test-verify-module-headers-gosh-string-to-utf8-unbound.md)

---

## 3. 脅威モデル ＆ セキュリティ不変条件 / Threat Model & Security Invariants

| 脅威 / CWE | リスク | 対策 / 不変条件 |
| :--- | :--- | :--- |
| **CWE-22** (Path Traversal / NUL / `\`) | `-o`, `--embed-binary`, 入力ソース経由の意図しないファイル読書き | 空文字・NUL (`0`)・`\` (`92`)・`..` パスセグメントを `%gsb-safe-path?` で即拒否 |
| **CWE-94** (コード注入) | `--symbol` 引数を通じた任意 S 式・コード注入 | `%gsb-safe-symbol?` で空白・括弧・引用符・`;`・`#`・制御文字・NUL を含まない安全な Scheme 識別子のみ許可 |
| **CWE-400 / CWE-674** (リソース枯渇・深いネスト) | 過大入力や深い括弧ネストによるメモリ枯渇・スタック溢れ | チャンク読取上限 `64 MiB`、括弧ネスト上限 `1024`、フォーム数上限 `200000` |
| **CWE-1333** (ReDoS) | バックトラック正規表現による遅延 | 正規表現ゼロ。純粋 $O(N)$ bytevector/string 状態機械レキサとハッシュ表依存枝刈り |
| **セルフホスト部分集合 ＆ Zero-Gauche** | AOT 再ビルド・`lint_sexpr` 違反 | 二項 `+`/`*`、第一級 `car`/`cdr` 回避、`verify_zero_gauche` 準拠（AOT `(else)` 空枝） |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] `scripts/gen_stdlib_bundle.py` — 旧実装（0-byte 差分検証後に `git rm` 撤去）
- [x] [scripts/gen_lib_registry_core.scm](../../../../scripts/gen_lib_registry_core.scm) — 実装・AOT 化パターンの参照先（変更不要）
- [x] [src/core/stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm) — 消費側互換検証のみ（変更不要）
- [x] [mk/build.mk](../../../../mk/build.mk) — `build/gen_stdlib_bundle` ビルドルール追加および L6–31 の呼び出し置換
- [x] [Makefile](../../../../Makefile) — `GEN_STDLIB_BUNDLE_DEP` / `GEN_STDLIB_BUNDLE_CMD` を `USE_NATIVE_BOOT` / `FULL_BOOTSTRAP` 全 3 分岐に追加＋`.PHONY` 登録
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk) — `lint_sexpr` 対象リスト追加および `test_gen_stdlib_bundle` ターゲット追加
- [x] 新規作成: [scripts/gen_stdlib_bundle_core.scm](../../../../scripts/gen_stdlib_bundle_core.scm), [scripts/gen_stdlib_bundle.scm](../../../../scripts/gen_stdlib_bundle.scm), [tests/compiler/test_gen_stdlib_bundle.scm](../../../../tests/compiler/test_gen_stdlib_bundle.scm)

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1412-port-gen-stdlib-bundle-to-pure-scheme-aot`

### Phase 1: コア実装 (`scripts/gen_stdlib_bundle_core.scm`)
1. ヘッダおよび `(cond-expand (gauche (use scheme.base) (use scheme.file)) (else))` を配置し、CWE-22/94/400/674 バリデータ（`%gsb-safe-path?`, `%gsb-safe-symbol?`, チャンク読取上限付き `%gsb-read-file-bytes`）を実装する。
2. `gen_stdlib_bundle.py` と完全パリティの $O(N)$ レキサ／パーサを実装する：
   - `gsb-parse-top-forms`: `;` 行コメント、ネスト `#|...|#`、`#\char` 名前付きリテラル、`"..."` エスケープ、`|...|` エスケープシンボル、不均衡括弧での Fail-Closed エラー。
   - `gsb-strip-comments-and-indent`, `gsb-extract-cond-expand-else`, `gsb-extract-def-name`（`define` / `define-syntax`）。
3. 依存抽出器 `gsb-extract-deps`: `_tokenize_sexpr` パリティ（`#(` / `#u8(` → `(`、`#t`/`#f`/`#x..` スキップ）、`quote`/`quasiquote`/`unquote`/`unquote-splicing`・`(case ...)` のデータムスキップ、予約語／数値リテラル除外、出現順重複除去、ハッシュ表による `known-names` への $O(1)$ 枝刈り。
4. エミッタ：`gsb-scheme-string-literal`（`\\`, `\"`, `\n`, `\t`, `\r`, `< 32` の `\x<hex>;`）、`gsb-chunked-vector-literal`（4096 バイトチャンク）、純粋 Scheme RFC 4648 `gsb-base64-encode`（`=` パディング）。
5. 生成エントリ：`gsb-collect-entries`, `gsb-collect-macro-forms`, `gsb-embed-binary`。

### Phase 2: CLI・ビルド統合 (`scripts/gen_stdlib_bundle.scm`, `Makefile`, `mk/build.mk`)
1. `-o` / `--output`, `--macros-only`, `--macros-raw`, `--embed-binary`, `--symbol`, `--help`/`-h`, および位置引数 `sources` を解析する CLI を実装する。
2. `Makefile`（L125–158）の 3 分岐へ `GEN_STDLIB_BUNDLE_DEP` / `GEN_STDLIB_BUNDLE_CMD` を `GEN_LIB_REGISTRY_*` と同様に配線し、`mk/build.mk` に `build/gen_stdlib_bundle{_input.scm,.s,.o,}` を定義して L6–31 の `python3 scripts/gen_stdlib_bundle.py` を置換する。

### Phase 3: バイト完全一致検証・テスト・撤去
1. `tests/compiler/test_gen_stdlib_bundle.scm` と `test_gen_stdlib_bundle` ターゲットを追加する（`bin/proteus`・`USE_GOSH=1` 時の `$(RUN_SCHEME)` フォールバック・AOT CLI 負例 `--help`/欠損ファイル/CWE-22 `../`/CWE-94 不正 `--symbol` を検証）。
2. 全 4 ターゲット（`build/stdlib_bundle.scm`, `build/wasm_stdlib_macros.scm`, `build/wasm_stdlib_macros_raw.scm`, `build/proteus_stdlib_wasm_obj.scm`）の 2 行ヘッダ以降の本文が旧 `scripts/gen_stdlib_bundle.py` と `cmp -s` で **0 diff** であることを確認する。
3. `scripts/gen_stdlib_bundle.py` を撤去（`git grep gen_stdlib_bundle.py` で稼働参照 0 件を確認）し、新規 `.scm` ファイルを `mk/test_compiler.mk` の `lint_sexpr` 対象へ追加する。

### Phase 4: 検証（`src/`・`lib/` 変更なしのため `./bootstrap.sh` は不要）
- `make build/gen_stdlib_bundle test_gen_stdlib_bundle`
- `USE_GOSH=0 make test_gen_stdlib_bundle`
- 生成物削除後に `python3` 非使用環境で `build/stdlib_bundle.scm`, `build/wasm_stdlib_macros.scm`, `build/wasm_stdlib_macros_raw.scm` を再生成確認
- `bash .githooks/pre-commit`, `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）, `make test_verify_regression`（73/73）
- Wasm 消費側回帰確認: `make test_proteus_compiler_wasm_e2e test_proteus_codegen_preview_wasm_e2e`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `build/stdlib_bundle.scm`、`build/wasm_stdlib_macros.scm`、`build/wasm_stdlib_macros_raw.scm`、`build/proteus_stdlib_wasm_obj.scm` の本体出力が旧 `scripts/gen_stdlib_bundle.py` とバイト完全一致（diff 0）すること
- [x] `test_gen_stdlib_bundle` が `bin/proteus`・`gosh` フォールバック・AOT `build/gen_stdlib_bundle` の 3 経路すべてで PASS し、CWE-22 / CWE-94 / CWE-400 / 不均衡括弧の各負例を拒否すること
- [x] `scripts/gen_stdlib_bundle.py` を撤去し、`python3` なしでコアビルド（`build/stdlib_bundle.scm`・`stage0_gate`・`compiler`）が完結すること
- [x] `make verify_zero_gauche`、`make lint_sexpr`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、および `make test_verify_regression`（73/73）がすべて PASS すること

---

## 7. 実装結果・検証エビデンス
- **新規実装**:
  - `scripts/gen_stdlib_bundle_core.scm`: 純粋 Scheme / Layer-0 互換 $O(N)$ bytevector レキサ・パーサ、`(cond-expand ... (else ...))` 展開、ハッシュ表依存枝刈り、純粋 Scheme RFC 4648 Base64、チャンク化 `(vector ...)` 直接出力、CWE-22/94/400/674 検証を実装（`lint_sexpr` 0 errors）。
  - `scripts/gen_stdlib_bundle.scm`: 全 CLI モード（`-o`, `--macros-only`, `--macros-raw`, `--embed-binary`, `--symbol`, `--help`）対応。
  - `tests/compiler/test_gen_stdlib_bundle.scm`: 34 アサーション（3 経路検証＋AOT 負例）。
- **バイト完全一致検証**（先頭 2 行ヘッダ以降の本文を `cmp -s` 比較）:
  - `build/stdlib_bundle.scm`（1,181 defs, `blob=319,772 B`, `index=71,108 B`）: **0-byte diff**
  - `build/wasm_stdlib_macros.scm`（28 macros, `4,364 B`）: **0-byte diff**
  - `build/wasm_stdlib_macros_raw.scm`（28 macros, `4,364 B`）: **0-byte diff**
  - `build/proteus_stdlib_wasm_obj.scm`（`2,792,132` b64 chars）: **0-byte diff**
  - サンプルバイナリ `--embed-binary`（`6,832` b64 chars）: **0-byte diff**
- **品質ゲート・E2E 結果**（`src/`・`lib/` 変更なしのため `./bootstrap.sh` スキップ）:
  - `make build/gen_stdlib_bundle test_gen_stdlib_bundle`: **PASS**（34/34）
  - `USE_GOSH=0 make test_gen_stdlib_bundle`: **PASS**（34/34）
  - `gosh` 直接 CLI 実行 `--help`: **PASS**
  - `git rm scripts/gen_stdlib_bundle.py`: 稼働参照 **0 件**
  - `bash .githooks/pre-commit`: **PASS**（`lint_sexpr` 768 files, Zero Gauche, Markdown links 0 errors）
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff lines**, baseline=`376cb61`）
  - `make test_verify_regression`: **PASS**（73/73 assertions）
  - `make test_proteus_compiler_wasm_e2e`: **PASS**（13/13 groups, `proteus-compiler.wasm=9,267,325 B`）
  - `make test_proteus_codegen_preview_wasm_e2e`: **PASS**（7/7 groups, `proteus-codegen-preview.wasm=7,399,038 B`, headroom `+465,282 B / 454.4 KiB`）
