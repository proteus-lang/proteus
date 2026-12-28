[Proteus トップ](../README.md) > [ドキュメント一覧](README.md) > **テストおよび検証ガイド**

---

# Proteus テストおよび検証ガイド (Testing & Verification Guide)

本ドキュメントは、Proteus コンパイラの品質保証（QA）、パス別単体テスト、インクリメンタル統合テスト、および 3 段階セルフホスティング不動点検証の実行・デバッグ手順を解説する。

- 正典アーキテクチャ仕様書: [DSN-33 (Proteus 包括設計仕様書)](designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- 関連仕様・手順書:
  - [パイプライン・Nanopass 詳細仕様書](spec_pipeline.md)
  - [低レベル IR (LIR) 正典仕様書](spec_lir.md)
  - [ファーストクラス継続 & dynamic-wind 技術仕様書](spec_continuations_and_unwind.md)
  - [3-Stage Bootstrap & 不動点自動検証プロトコル仕様書](guide_bootstrap.md)
  - [クロスプラットフォーム・ビルド手順書](guide_portable_build.md)

---

## 1. テストスイート体系

Proteus のテスト体系は、以下の 4 層から構成される。

```text
+---------------------------------------------------------------+
| Layer 4: ILisp AOT 連携テスト (.venv/bin/pytest tests/ilisp/)  |
+---------------------------------------------------------------+
| Layer 3: 3段階セルフホスティング不動点検証 (bootstrap.sh)       |
+---------------------------------------------------------------+
| Layer 2: compilerbook 準拠 インクリメンタル E2E テスト (test.sh)|
+---------------------------------------------------------------+
| Layer 1: Nanopass 別 単体テスト (tests/test_passes.scm)       |
+---------------------------------------------------------------+
```

---

## 2. 各レイヤーの実行方法

### Layer 1: パス別単体テスト (Nanopass Unit Tests)
各パス（Pass 1〜Pass 7）が期待通りの S 式変換を行っているかを個別に検査する。

```bash
cd proteus
# ILisp ホスト上で単体テストを実行
python3 -m ilisp tests/test_passes.scm
```

- **検証対象**:
  - `Pass 1`: `cond`, `case`, `let*`, `named-let`, `and`, `or` の脱糖
  - `Pass 2`: `free-vars` 集合抽出
  - `Pass 3`: 定数計算の畳み込み、自明分岐剪定、不要束縛削除
  - `Pass 4`: 複合引数のアトミック化、`%t0`〜`%t8` 束縛
  - `Pass 5`: ラムダリフティング、フラットクロージャ、`letrec` バックパッチ
  - `Pass 6`: LIR 命令列の正当性

### Layer 2: インクリメンタル E2E テスト (`test.sh`)
Abdulaziz Ghuloum 論文および *compilerbook* 準拠の 27 ステップ・全 7 フェーズテスト。

```bash
cd proteus
./test.sh
```

- **テストフェーズ一覧**:
  - `Phase 1`: 整数、即値リテラル、単項演算、ブール述語
  - `Phase 2`: 二項演算（`+`, `-`, `*`, 比較）、局所変数（`let`）、条件分岐（`if`）
  - `Phase 3`: ペアとリスト（`cons`, `car`, `cdr`）、`quote` リテラル
  - `Phase 4`: 第一級関数・クロージャ、相互再帰（`letrec`）、末尾呼び出し最適化（TCO 深度 100,000）
  - `Phase 5`: 標準ライブラリ脱糖（`cond`, `case`, `let*`, `and`, `or`, `string-append`）
  - `Phase 6`: システムコール I/O（`read-char`, `peek-char`, `write-char`）、自前 S 式パーサ（`read`）
  - `Phase 6b (Step 24〜26)`: 低レベル文字列/算術プリミティブ（Step 24）、メタサーキュラーマクロ展開器（Step 25）、Cheney 2-Space コピー GC 単体・連続サイクル（Step 26 / Issue #501）
  - `Phase 7`: 3段階セルフホスティングブートストラップ連鎖

### Layer 2b: Portable C バックエンドテスト (`test_c.sh`)
x86-64 に依存しない ANSI C99 / WebAssembly ターゲット向けコード生成の全項目自動検証。
```bash
cd proteus
./test_c.sh
```
- GCC `-Wall -Wextra -Werror` によるゼロ警告コンパイルおよび実行結果の照合。

### Layer 3: 3段階セルフホスティング不動点検証 (`bootstrap.sh`)
コンパイラが自らを完全にコンパイルできる能力（Self-Hosting）を数学的・決定論的に証明する最重要テスト。

```bash
cd proteus
./bootstrap.sh
```

- **検証フロー**:
  1. `Stage 1`: Python ILisp を使って `proteus_core.scm` を x86-64 にコンパイル $\to$ `scheme-stage1` バイナリ生成。
  2. `Stage 2`: `scheme-stage1` を使って `proteus_core.scm` を再コンパイル $\to$ `stage2.s` 出力。
  3. `Stage 3`: `scheme-stage2` を使って `proteus_core.scm` を再コンパイル $\to$ `stage3.s` 出力。
  4. **不動点検証**: `diff build/stage2.s build/stage3.s == 0` を確認。完全一致すれば合格。

### Layer 4: ILisp AOT 連携テスト (`pytest`)
ILisp（R7RS Scheme）から Proteus コード生成バックエンドを呼び出し、ネイティブ ELF を生成・実行する統合テスト。

```bash
.venv/bin/pytest tests/ilisp/test_proteus_codegen.py -v
```

### Layer 5: R7RS ファーストクラス継続 & dynamic-wind テスト (`test_call_cc.scm` - Issue #540)
エスケープ脱出、Multi-shot 複数回復帰、dynamic-wind (LCA 巻き戻し/再突入)、多値連携、協調型コルーチンの 7 つのシナリオを完全テスト。

```bash
cd proteus
make test_call_cc
```

- **詳細仕様**: [spec_continuations_and_unwind.md](spec_continuations_and_unwind.md)

### Layer 6: Mytkowicz バイアス排除 差分テスト (`differential_test_proteus.scm` - Issue #526)
環境変数パディングおよびリンク順序のバイアス（Mytkowicz et al., ASPLOS '09）を排除した状態で、Gauche / Chibi-Scheme / Chez Scheme との実行結果の完全一致を検証。

```bash
./bin/proteus -l benchmarks/bench_common.scm tools/differential_test_proteus.scm
```
- 全 10 種類の計算・アルゴリズムワークロード（フィボナッチ、アッカーマン、N-Queens、高階関数等）で 100% の出力一致を自動検証。

### Layer 7: 高速回帰ゲート・形式検証・セキュリティ品質ゲート (Issues #993〜#1002)

```bash
# 10 秒 Scheme ゼロ差分ゲート (#1002)
make check_scheme_no_diff

# 1 分 Fail-Fast 並列回帰スイート (#1001)
make -j4 test_fast

# LIR 実行可能意味論・パス単位 VM 翻訳検証 (#997)
make test_lir_semantics test_pass_vm_tv

# Self-SAST / Self-DAST / Proof DSL / Stage 0 静的ゲート (#993, #994, #995, #996)
make test_self_sast test_self_dast_smoke test_proof_dsl stage0_gate
```

### Layer 7: 階層化 LIR 単体テスト (`test_lir.sh` & `test_backend.sh` - Issue #591)
Frontend（Scheme $\to$ Canonical LIR）と Backend（Canonical LIR $\to$ Asm/C）の境界を分離した独立高速単体テスト。

```bash
cd proteus
# 1. Frontend 高速単体テスト (C/Asm コンパイラ不要、ミリ秒単位で Fast-Fail)
make test_lir_suite
# または
./test_lir.sh

# 2. Backend 単体テスト (LIR フィクスチャからコード生成・実行を直接検証)
make test_backend
# または
./test_backend.sh

# 3. 階層テスト一括実行
make test_hierarchical
```

- **LIR 中間出力モード**:
  - CLI: `cat source.scm | proteus --target-lir`
  - ソース内ディレクティブ: `(!target lir)`
- **Direct LIR Ingestion**:
  - `cat fixture.lir | proteus`（先頭が `(%lir-program ...)` の場合、Frontend パスをバイパスして Backend のみ直接実行）

### Layer 8: SRFI 64 ユニットテスト標準スイート (`make test_srfi_64` - Issue #819)
R7RS-large / SRFI 64 に準拠したユニットテスト標準フレームワーク `(srfi 64)` および `lib/test.scm`。テストスイートの階層グループ化、豊富なアサーションマクロ群、実行条件フィルタリング（`test-skip`, `test-expect-fail`）、およびカスタムテストランナー・コールバック機構を提供する。

```bash
cd proteus
# SRFI 64 テストスイートのネイティブ AOT コンパイル & 実行
make test_srfi_64
```

- **利用可能な API**:
  - グループ化構文: `test-begin`, `test-end`, `test-group`, `test-group-with-cleanup`, `test-apply`, `test-with-runner`
  - アサーション構文: `test-assert`, `test-eq`, `test-eqv`, `test-equal`, `test-approximate`, `test-error`
  - フィルタリング: `test-skip`, `test-expect-fail`, `test-match-nth`, `test-match-name`, `test-match-all`, `test-match-any`
  - テストランナー: `test-runner-simple`, `test-runner-null`, `test-runner-create`, `test-runner-current`, `test-runner-factory`
  - コールバックフック: `test-runner-on-test-begin!`, `test-runner-on-test-end!`, `test-runner-on-group-begin!`, `test-runner-on-group-end!`, `test-runner-on-final!`

### Layer 9: SRFI 78 軽量テストフレームワーク (`make test_srfi_78` - Issue #820)
R7RS-large / SRFI 78 に準拠した軽量テストフレームワーク `(srfi 78)` および `lib/check.scm`。単一ファイルや REPL でのアロー記法 `(check expr => expected)`、カスタム等価述語 `(check expr (=> equal-pred) expected)`、Eager Comprehension 反復テスト `(check-ec ...)`、実行モード切替、および SRFI 64 テストランナーとの透過的相互運用を提供する。

```bash
cd proteus
# SRFI 78 テストスイートのネイティブ AOT コンパイル & 実行
make test_srfi_78
```

- **利用可能な API**:
  - チェック構文: `(check expr => expected)`, `(check expr (=> equal-pred) expected)`
  - 内包表記構文: `(check-ec (: var [from] to) expr => expected)`, `(check-ec (:list var lst) expr (=> equal-pred) expected)`
  - 実行モード切替: `(check-set-mode! 'off)`, `(check-set-mode! 'summary)`, `(check-set-mode! 'report-failed)`, `(check-set-mode! 'report)`
  - 状態取得・リセット: `(check-reset!)`, `(check-passed?)`, `(check-report)`
  - SRFI 64 透過連携: `(test-runner-current)` がアクティブな環境では、`check` の結果を SRFI 64 アサーションとして自動記録・集計。

### Layer 10: SRFI 252 プロパティベーステスト (`make test_srfi_252` - Issues #821, #1177, #1178)
SRFI 252 完全準拠（`◎`: 公式全 31 エクスポート・SRFI 194 / SRFI 27 統合済、[Issue #1178](issues/closed/1000-1499/1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)）のプロパティテストライブラリ `(srfi 252)` および [`lib/core/property.scm`](../lib/core/property.scm)。全 5 インタプリタモードおよび AOT ELF（`--target=elf`）での `(import (srfi 252))` に対応し、決定論的先頭エッジケース列付きジェネレータ、SRFI 194 `current-random-source` によるタスクローカル再現性、`property-test-runner` 整形出力、コア `stdout` 分離（`test-runner-null` 完全サイレント）、有限ジェネレータ `eof-object?` 検出、および SRFI 64 公開 API テストランナー連携を提供する。

```bash
# SRFI 252 テストスイート（31 エクスポート一致 + AOT stdlib + 5 インタプリタモード + AOT ELF import 検証）
make test_srfi_252
```

- **公式全 31 エクスポート（過不足なし）**:
  - プロパティ検証手続き（5）: `(test-property [name] prop gen-list [runs])`, `(test-property-expect-fail ...)`, `(test-property-skip ...)`, `(test-property-error ...)`, `(test-property-error-type error-type [name] prop gen-list [runs])`
  - テストランナー（1）: `(property-test-runner)`（SRFI 64 `on-test-end` で `*** Property test failed:` / `Iteration:` / `Counterexample:` / `Result:` / `Error:` / `Random state:` を整形出力）
  - 基本型ジェネレータ（5）: `boolean-generator`, `bytevector-generator`, `char-generator`, `string-generator`, `symbol-generator`
  - 一般数ジェネレータ（5）: `complex-generator`, `integer-generator`, `number-generator`, `rational-generator`, `real-generator`
  - 正確数ジェネレータ（6）: `exact-complex-generator`, `exact-integer-complex-generator`, `exact-integer-generator`, `exact-number-generator`, `exact-rational-generator`, `exact-real-generator`
  - 非正確数ジェネレータ（5）: `inexact-complex-generator`, `inexact-integer-generator`, `inexact-number-generator`, `inexact-rational-generator`, `inexact-real-generator`
  - 複合・高階ジェネレータ（4）: `list-generator-of`, `pair-generator-of`, `procedure-generator-of`, `vector-generator-of`
- **再現性と乱数ソース制御（SRFI 27 / SRFI 194 統合）**:
  - 決定論的シード初期化には `(random-source-pseudo-randomize! default-random-source i j)` または `(with-random-source src thunk)` / `(parameterize ((current-random-source src)) ...)` を使用する。
  - 失敗時には SRFI 64 `test-result-alist` に `'counterexample`, `'property-iteration`, `'property-runs`, `'property-result`, `'property-error`, `'random-source-state` が記録され、`random-source-state-set!` で同一反例を再現できる。
- **非標準拡張の分離（`(proteus property)` & `(proteus property shrinker)` — [Issue #1179](issues/closed/1000-1499/1179-implement-proteus-property-extensions-and-shrinker-integration.md)）**:
  - 旧仕様外の 6 シンボル（`pair-generator`, `list-generator`, `vector-generator`, `sexpr-generator`, `property-random-seed-set!`, `property-random-seed-get`）は `(srfi 252)` から分離され、実戦拡張ライブラリ `(proteus property)`（[`lib/core/property_ext.scm`](../lib/core/property_ext.scm) / [`lib/proteus/property.sld`](../lib/proteus/property.sld)）で提供する。
  - `(proteus property)` は `(srfi 252)` 公式全 31 シンボルを re-export し、以下を追加する:
    - シード・CI 制御: `with-property-seed`, `property-random-seed-set!`, `property-random-seed-get`, `pbt-env-seed`（`PROTEUS_PBT_SEED`）, `pbt-env-runs`（`PROTEUS_PBT_RUNS`）, `pbt-deep-mode?`（`PROTEUS_PBT_DEEP`）。いずれも不正値は Fail-Closed エラー。
    - 実戦ジェネレータ・コンビネータ: `exact-integer-range-generator`, `fixnum-boundary-generator`（59-bit `±2^58` / 62-bit `±2^61`）, `bignum-generator`, `ieee754-flonum-generator`（`10^-6` micro-flonum 整合）, `unicode-char-generator`, `sexpr-generator`, `choose-from`, `one-of`, `weighted-generator`, `pair-generator`, `list-generator`, `vector-generator`。
    - 構造対応事後縮小: `current-property-shrinker`（既定 `shrink-args-tuple`）、`test-property/shrink`（失敗時のみ事後縮小して `'counterexample`, `'original-counterexample`, `'shrink-steps`, `'random-source-state`［試行開始前状態］を記録。成功時追加コスト 0）。
  - 汎用縮小器 `(proteus property shrinker)`（[`lib/core/shrink.scm`](../lib/core/shrink.scm) / [`lib/proteus/property/shrinker.sld`](../lib/proteus/property/shrinker.sld)）は `shrink-sexpr-size`, `shrink-scalar-int`（$O(\log |n|)$ 二分探索）, `shrink-ddmin-list`, `shrink-vector`, `shrink-string`, `shrink-bytevector`, `shrink-sexpr`, `shrink-value`, `shrink-args-tuple`, `shrink-failing-case`, `shrink-failing-args` を提供。
  - **防衛的 `max-length` 指針（CWE-400）**: `list-generator-of` / `vector-generator-of` / `string-generator` / `bytevector-generator` / `symbol-generator` の `32` ハードクランプは撤廃済み（既定上限 `100`）。外部入力や信頼できない設定値から `max-length` を受け取る場合は、呼び出し側で妥当な上限チェックを実施すること。
  - **VM 浅いクロージャ橋渡し注記**: インタプリタ VM モードではホスト手続きのトップレベル引数にある VM クロージャのみ自動ブリッジされ、リスト／ペア内側（例: `weighted-generator` の `(cons w gen)`）に VM クロージャを直接入れることはできない。ポータブルなテストでは `(choose-from ...)` 等のライブラリ側ジェネレータ手続きを渡すこと。
  - PEG 文法反転ファザー（[`src/peg/fuzzer.scm`](../src/peg/fuzzer.scm)）の PRNG も SRFI 27 `<random-source>` へ統一済みであり、`peg-grammar->generator` でゼロ引数ジェネレータ化できる。

```bash
# (proteus property) & (proteus property shrinker) テスト（AOT stdlib + 5 インタプリタモード + AOT ELF）
make test_proteus_property
```

### Layer 11: 3 大テストフレームワークの選択指針と統一ハーネス規約 (Issue #822)
Proteus では、テスト対象の規模・実行形態・特性に応じて 3 つの標準テストフレームワークを明確に使い分ける規約を採用している。

| フレームワーク | ライブラリ | 主な用途・シナリオ | 特徴・選択基準 |
| :--- | :--- | :--- | :--- |
| **SRFI 64** | `(srfi 64)`<br>`lib/core/test.scm` | 大規模ユニットテストスイート、CI 自動検証、Nanopass 階層テスト | `test-begin` / `test-end` によるグループ化、`test-equal` / `test-assert` / `test-approximate` / `test-error`。カスタムテストランナー連携。 |
| **SRFI 78** | `(srfi 78)`<br>`lib/core/check.scm` | 単一ファイル・モジュール内軽量テスト、REPL 対話的評価、内包表記反復 | `(check expr => expected)` アロー記法による直感的な式評価。実行モード切替（`off`, `summary`, `report`）。 |
| **SRFI 252** | `(srfi 252)`<br>`lib/core/property.scm` | プロパティベーステスト、不変条件・ラウンドトリップ検証、AST ファジング | 公式全 31 エクスポート完全準拠、ランダム入力生成（既定 100 回試行）、SRFI 194 タスクローカル再現性、決定論的先頭エッジケース列、`property-test-runner` 整形出力。 |

- **アサーション引数順序の統一原則**:
  - すべてのテストファイルにおける等価性アサーションは、SRFI 64 の標準順序 `(test-equal [name] expected actual)`（または `(assert-equal label expected actual)`）に従う。
  - 第一引数は省略可能またはテスト名ラベル（文字列）、第二引数は期待値（`expected`）、第三引数は被テスト式の実測値（`actual`）である。
  - これにより、テスト失敗時に「Expected」と「Actual」が逆転表示される誤検知・回帰マスキング（CWE-682）を恒久的に防止する。
- **Nanopass 共通ハーネス (`tests/passes/common.scm`)**:
  - 全 39 パスのテストファイルから重複する `*xxx-tests-*` および `assert-*` 定義を完全排除し、`tests/passes/common.scm` への結合により全パス横断の総合集計（`assert-report`）を実現している。
- **テストランナー統一フォーマッタと Verbose モード (Issue #823)**:
  - SRFI 64 カスタムランナー `test-runner-unified` および Nanopass 共通ハーネス `common.scm` において、出力形式を完全統一。
  - **スイート開始時**: `=== [Test Suite: <name>] ===`
  - **通常モード（デフォルト）**: 個別のアサーション行はサイレント化され、スイート完了サマリーのみを簡潔に出力。
  - **詳細モード (`PROTEUS_TEST_VERBOSE=1`)**: 個々のアサーションごとに `  [PASS] <test-name>` または `  [SKIP]`, `  [XFAIL]` を詳細表示。
  - **失敗時**: 実行モードに関わらず、失敗したアサーションの `[FAIL] <name>`、期待値（Expected）、実測値（Actual）をハイライト出力。
  - **スイート完了時**:
    ```text
    -------------------------------------------------------
     [RESULT] <name>: X passed, Y failed, Z skipped (Total: N)
    -------------------------------------------------------
    ```
  - ネイティブ ELF 実行テストスイートおよびバッチパステストの双方がこの統一規約に準拠する。

---

## 3. トラブルシューティング

### Q1. ブートストラップ中に SIGSEGV (signal 11) でクラッシュする
- **原因 1: ヒープ枯渇**: `runtime.c` のバンプアロケータは単調増加（Bump Allocator）であり、GC 実装前はコンパイラが自らを処理する際のメモリ消費量が `HEAP_SIZE`（1GB）を超えるとクラッシュする。
  - **対策**: パス内部で不要な `string->symbol` や無駄なクロージャ生成（CPS 乱用）を排除し、Scoped Temporary Variable Pool を使用すること。
- **原因 2: スタックアライメント違反**: x86-64 System V ABI では、`call` 命令発行時点で `rsp` が 16 バイト境界にアライメントされている必要がある。`sub rsp, N` で 16 バイトの倍数を維持しているか確認すること。

### Q2. Stage 2 と Stage 3 で `diff` が発生する (不動点が成立しない)
- **原因 1: 非決定論的シンボル名**: `unique-symbol` や `unique-label` のカウンタがパス間で共有され、評価順序によってラベル番号がずれている。
  - **対策**: カウンタを決定論的に初期化するか、固定プール（`%t0`〜`%t8`）を使用すること。
- **原因 2: ハッシュ順序の揺らぎ**: 辞書やシンボルテーブルの走査順序がランダム化されている場合。
  - **対策**: 決定論的リスト（FIFO）または整列済み探索を行うこと。

### Q3. GC (gc-collect!) 実行後にポインタが壊れて SIGSEGV が発生する
- **原因 1: 最深スタックポインタ (`deepest-sp`) 走査の漏れ**:
  `scheme_entry` のローカル変数は最上位スタックポインタ（エントリ時点の `rsp`）よりも下位（`[rsp - 8]` 〜 `[rsp - N]`）に配置される。GC ルート走査がエントリ時点の `rsp` のみを参照していると、呼び出し元フレームのローカル変数ルートがコピーされず、回収後にダングリングポインタを参照してクラッシュする。
  - **対策**: `gc-collect!` 内部で動的に最深部の `%get-rsp` を取得し、`deepest-sp` から `initial-rsp` までの全スタックワード（8 バイト刻み）を隙間なく精密走査すること。
- **原因 2: ポインタ・Fixnum タグ混同による誤コピー**:
  ヘッダの Fixnum タグ（最下位 2bit `00`）と転送先ヒープポインタ（タグ `01`/`10`/`11`）を混同し、未転送オブジェクトを転送済みと誤認する、またはその逆。
  - **対策**: ヘッダは常に Fixnum としてエンコードし、転送先ポインタの上書き後はタグが `00` 以外になる性質を利用して正しく判定すること。

---

## 4. 横断プロパティベーステスト（PBT）2 段階実行モデル（Issue #1180）

`(proteus property)` および `(srfi 252)` を用いた 4 領域 PBT スイート（数値タワー・Reader/Printer・Synapse 状態遷移・Nanopass/LIR 差分検証）は以下の 2 段階で運用する。

| モード | コマンド | 特徴 |
| :--- | :--- | :--- |
| **Tier 1（PR スモーク）** | `make test_pbt_smoke`（`TEST_PARALLEL_TARGETS` 編入済） | 固定決定論シード・有界試行（`runs=40..50`）で高速回帰検証 |
| **Tier 2（Deep 探索）** | `PROTEUS_PBT_DEEP=1 make fuzz_pbt_deep` | 高試行数（`runs=300..1000`）・`sys-getrandom` 探索シードをバナー出力 |

### 再現コマンド例

```bash
# 失敗時に表示されたシード・試行数で決定論的に再現
PROTEUS_PBT_SEED=<seed> PROTEUS_PBT_RUNS=50 make test_numeric_tower_pbt
PROTEUS_PBT_SEED=<seed> PROTEUS_PBT_RUNS=50 make test_reader_printer_pbt
PROTEUS_PBT_SEED=<seed> PROTEUS_PBT_RUNS=40 make test_synapse_state_pbt
PROTEUS_PBT_SEED=<seed> PROTEUS_PBT_RUNS=40 make test_nanopass_pbt

# Deep モード（試行数上書き可）
PROTEUS_PBT_DEEP=1 PROTEUS_PBT_RUNS=200 make fuzz_pbt_deep
```

- 関連 Issue: [Issue #1180](issues/closed/1000-1499/1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse.md)、[Issue #1185](./issues/closed/1000-1499/1185-fix-vm-export-arg-nested-vm-closure-in-aot-host-calls.md)（ネスト `%vm-closure` 境界）、[Issue #1186](./issues/closed/1000-1499/1186-fix-printer-write-char-null-unicode-and-symbol-bar-escaping.md)（`write` 文字切り詰め・シンボル `|...|` エスケープ）。

