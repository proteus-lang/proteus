---
ID: 1185
種別: Bug
優先度: Medium
ステータス: Closed
完了日: 2026-12-21
---

# [BUG] `bin/proteus-vm` / `bin/proteus` でリスト・ペア内にネストした `%vm-closure` を AOT ホスト手続きへ渡すと `procedure?` が `#f` を返す (ID: 1185)

## 1. 概要 / Summary

既定プロファイル（`PROTEUS_LIB_PROFILE=standard`）の `bin/proteus-vm` および `bin/proteus` では、`(proteus property)` / `(srfi 252)` 等の `PROTEUS_LARGE_LIBS` 群が `interp_large_gc.o` へ AOT コンパイルされている。

バイトコード VM 上で実行されるユーザーコードが `%vm-closure` をトップレベル引数ではなく**リストやペア（およびベクタ）の要素としてネスト**して AOT ホスト手続き（`test-property`, `test-property/shrink`, `weighted-generator` 等）に渡すと、`%vm-export-arg` がトップレベル引数のみをラップするため、AOT 側の `procedure?` 判定が `#f` を返して実行時エラーで停止する。

---

## 2. 最小再現手順 / Minimal Reproducer

```scheme
;; 再現コマンド:
;; ./bin/proteus-vm -e '<below>'
(import (scheme base) (scheme write) (proteus property))
(define (my-gen) 42)
(test-property/shrink "t" (lambda (x) (= x 42)) (list my-gen) 5)
```

実測エラー（修正前）:

```text
*** ERROR: test-property/shrink: expected list of generator procedures
    Irritants: (#(%vm-closure #(%vm-proto #<symbol> ...) ()))
```

同様に以下も失敗していた（修正前）:

```scheme
(test-property "t" (lambda (x) (= x 42)) (list my-gen) 5)
;; *** ERROR: test-property: expected list of generator procedures

(weighted-generator (list (cons 1 (lambda () 42))))
;; *** ERROR: weighted-generator: expected procedure
```

一方、`./bin/proteus-cng`（単一 CNG スラブ実行）または `./bin/proteus-vm -X frozen-modules=off`（外部 `.sld` ロード）では正常に `#t` を返す。

---

## 3. 原因推定 / Root Cause

- [`src/vm/bytecode_vm.scm`](../../../../src/vm/bytecode_vm.scm) の `%vm-export-arg`（line 618）は AOT ホスト手続き呼び出し時の**トップレベル引数**のみを `%vm-closure -> AOT trampoline` へ変換しており、リスト・ペア・ベクタ内に格納された `%vm-closure` を再帰ラップしなかった。
- さらに、`(test-with-runner r ...)` 等の `%eval-exported-macro` を含む式は `eval`（[`lib/core/eval.scm`](../../../../lib/core/eval.scm)）へフォールバックし、`%eval-apply-proc` が AOT `(procedure? proc)` へ `(apply proc args)` を直接呼ぶため、`args` 内の `%vm-closure`（トップレベルおよびネスト）が未変換のまま渡っていた。
- また、GC モードで AOT コンパイルされる `pair?` 高速判定（下位タグ `1` のみ検査）が AOT クロージャ（ヘッダ語 `8`）にも一致してしまうため、再帰走査時に `procedure?` を `pair?` より先に判定しないと、ベクタ内等で一度ラップされた AOT クロージャを `(cons (car val) (cdr val))` で破壊してしまう点も修正中に特定・解消した。
- 一方、AOT コンパイル済みの [`lib/core/property.scm`](../../../../lib/core/property.scm)（`test-property` 等）や [`lib/core/property_ext.scm`](../../../../lib/core/property_ext.scm)（`test-property/shrink`, `weighted-generator` 等）の `procedure?` チェックは AOT 表現（ヘッダ語 `8` のタグ付きペア）のみを想定しており、`#(%vm-closure ...)` を手続きと認識しない。

---

## 4. トレーサビリティ / Traceability

- 発見元: [Issue #1180: 数値タワー・Reader/Printer・Nanopass/LIR・Synapse 横断プロパティベーステストスイートの本格展開](1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse.md)（バグトリアージ規約により分離起票）
- 関連実装・テスト:
  - [`src/vm/bytecode_vm.scm`](../../../../src/vm/bytecode_vm.scm)
  - [`lib/core/eval.scm`](../../../../lib/core/eval.scm)
  - [`src/driver/jit.scm`](../../../../src/driver/jit.scm)
  - [`src/driver/vm_main.scm`](../../../../src/driver/vm_main.scm)
  - [`lib/core/property.scm`](../../../../lib/core/property.scm)
  - [`lib/core/property_ext.scm`](../../../../lib/core/property_ext.scm)
  - [`tests/compiler/test_bytecode_vm.scm`](../../../../tests/compiler/test_bytecode_vm.scm)
  - [`tests/srfi/test_proteus_property.scm`](../../../../tests/srfi/test_proteus_property.scm)
  - [`tests/srfi/test_proteus_property_import.scm`](../../../../tests/srfi/test_proteus_property_import.scm)

---

## 5. 影響範囲と関連ファイル / Scope and Affected Files

### 変更対象ファイル
- [x] [`src/vm/bytecode_vm.scm`](../../../../src/vm/bytecode_vm.scm)（`%vm-export-arg-deep`, `%vm-export-arg-deep-vec`, `%vm-export-arg-for-proc`, `%vm-shallow-export-proc?` 実装、`%vm-call-host-with-bridge` / Tier-1 アップコール / `%vm-exec-ubc-entries!` 接続）
- [x] [`lib/core/eval.scm`](../../../../lib/core/eval.scm)（`*eval-foreign-export-arg-hook*` / `%eval-set-foreign-export-arg-hook!` 新設、`%eval-apply-proc` 配線）
- [x] [`src/driver/jit.scm`](../../../../src/driver/jit.scm)（`%eval-set-foreign-export-arg-hook!` 設定・例外/終了時クリア）
- [x] [`src/driver/vm_main.scm`](../../../../src/driver/vm_main.scm)（`%eval-set-foreign-export-arg-hook!` 設定・例外/終了時クリア）
- [x] [`tests/compiler/test_bytecode_vm.scm`](../../../../tests/compiler/test_bytecode_vm.scm)（ネスト変換・ミューテータ／同一性保全・循環リスト耐性・`apply` 回帰テスト追加）
- [x] [`tests/srfi/test_proteus_property.scm`](../../../../tests/srfi/test_proteus_property.scm)（`test-property` / `test-property/shrink` / `weighted-generator` 回帰テスト追加）
- [x] [`tests/srfi/test_proteus_property_import.scm`](../../../../tests/srfi/test_proteus_property_import.scm)（`test-with-runner` 内でのネストユーザー定義クロージャ回帰テスト追加）

### 参照対象ファイル
- [x] [`lib/core/property.scm`](../../../../lib/core/property.scm)
- [x] [`lib/core/property_ext.scm`](../../../../lib/core/property_ext.scm)
- [x] [`scripts/lint_sexpr.scm`](../../../../scripts/lint_sexpr.scm)

---

## 6. 実装方針 / Implementation Plan

Target Branch: `fix/1185-fix-vm-export-arg-nested-vm-closure-in-aot-host-calls`

### 6.1 構造共有・境界付き再帰エクスポート（`%vm-export-arg` / `%vm-export-arg-deep`）

- [`src/vm/bytecode_vm.scm`](../../../../src/vm/bytecode_vm.scm) に `%vm-export-arg-deep` / `%vm-export-arg-deep-vec` / `%vm-export-arg-for-proc` を実装し、トップレベルの `vm-closure?` に加え、`pair?` および非内部 `vector?` の内部にネストした `%vm-closure` を AOT トランポリンへ変換する。
- **判定順序の厳守**:
  1. `(vm-closure? val)` を `(vector? val)` より先に判定（`%vm-closure` 自身が長さ 3 のベクタのため）。
  2. `(procedure? val)` を `(pair? val)` より先に判定（GC モード `pair?` 高速タグ判定がクロージャタグ `1` と重なり、AOT クロージャを壊すため）。
  3. `%vm-proto` タグ付き内部ベクタは走査対象から除外。
- **構造共有（ゼロコピー高速経路）**: ペア・ベクタとも子要素がすべて `eq?` 不変なら元のオブジェクトをそのまま返却し、`eq?` 同一性と GC 非圧迫を保証。

### 6.2 ミューテータ／同一性依存／大規模コンテナ向けホストプリミティブの除外

- `%r7rs-env-find-cell` で `glob-env` の実束縛手続き（ラッパラムダ）を解決・キャッシュし、`set-car!`, `set-cdr!`, `vector-set!`, `vector-fill!`, `vector-copy!`, `list-set!`, `eq?`, `eqv?`, `equal?`, `car`, `cdr`, `cons`, `pair?`, `null?`, `list?`, `vector?`, `vector-ref`, `vector-length`, `length`, `reverse`, `append`, `memq`, `memv`, `member`, `assq`, `assv`, `assoc`, `write`, `write-simple`, `write-shared`, `display` の場合は深掘り走査をスキップ。

### 6.3 `eval` フォールバック経路へのフック接続

- [`lib/core/eval.scm`](../../../../lib/core/eval.scm) に `%eval-set-foreign-export-arg-hook!` を追加し、`%eval-apply-proc` の AOT `procedure?` 呼出経路で引数を変換。
- [`src/driver/jit.scm`](../../../../src/driver/jit.scm)・[`src/driver/vm_main.scm`](../../../../src/driver/vm_main.scm)・[`src/vm/bytecode_vm.scm`](../../../../src/vm/bytecode_vm.scm)（`%vm-exec-ubc-entries!`）でフックを設定し、例外および正常終了時に `#f` へクリア。

### 6.4 脅威モデルとセキュリティ要件

- **CWE-674（無限再帰／循環構造によるスタックオーバーフロー）**: 祖先リスト（`visiting`）による循環検出および最大再帰深度上限（`*vm-export-max-depth*` = `32`）を強制。
- **CWE-400（CPU/メモリ枯渇 DoS）**: 1 呼出あたりの訪問ノード予算上限（`*vm-export-max-nodes*` = `1024`）を強制。
- **自己ホスティング制約**: [`scripts/lint_sexpr.scm`](../../../../scripts/lint_sexpr.scm) 規約遵守、`make check_scheme_no_diff` 0 diff。

### 6.5 実測検証サマリー / Verification Results

- **3 プロファイル検証（`PROTEUS_LIB_PROFILE`）**:
  - `minimal`（`proteus-vm` / `proteus`）: `(#t #t 42)` PASS（※備考: 外部 `srfi/64.sld` 単体の `test-with-runner` は本件と無関係の既存 `eval: unbound variable` を確認）。
  - `full`（`proteus-vm` / `proteus`）: `test-with-runner` 内を含め `(#t #t 42)` PASS。
  - `standard`（`proteus-vm` / `proteus` / `proteus-cng`、既定復元）: `test-with-runner` 内を含め `(#t #t 42)` PASS。
- **回帰テスト**:
  - `make test_bytecode_vm`: 4/4 PASS（静的バイトコード検証 11/11、R7RS + ネスト `list`/`vector`/`apply`/ミューテータ/`eq?`/循環リスト、fuel 制限、リソース上限）。
  - `make test_proteus_property`: AOT stdlib + 全 5 インタプリタモード（`proteus`, `proteus --no-jit`, `proteus --mode=eval`, `proteus-cng`, `proteus-vm`）+ AOT ELF すべて PASS。
  - `make test_r7rs_jit_cng`: `bin/proteus` **923/923**, `bin/proteus-cng` **923/923**, `proteus --no-jit` **923/923**, `bin/proteus-vm` **923/923**（3-way 完全一致）。
  - `make test_fast`: 全 3 Tier PASS。
  - `make test_verify_regression`: **73/73** PASS。
- **静的・自己ホスティング品質ゲート**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: PASS（536 ファイル、27/27 単体、168 `.sld` + 67 `.scm`）。
  - `make check_scheme_no_diff`: **0 diff**（baseline=`0cb44eb`）。
  - `./bootstrap.sh`: 全 14 モジュール + `proteus_kernel_stdlib.{s,o}` + `stage2-modular == stage3-modular` ビット完全一致（SHA-256: `db455a42819ba4f5cdd9bd1b5a5cdb3e241ce2dde7d950888c4a562a7dc858fe`）。
  - `bash .githooks/pre-commit`: PASS。

---

## 7. 完了条件 / Success Criteria (DoD)

- [x] `PROTEUS_LIB_PROFILE=standard` / `minimal` / `full` の `bin/proteus-vm`・`bin/proteus` および `bin/proteus-cng` すべてで、最小再現スクリプト（`test-property` / `test-property/shrink` / `weighted-generator`）および新規回帰テストが正常実行・PASS すること。
- [x] ベクタ内ネスト `%vm-closure` が AOT ホスト側で `procedure?` 判定 `#t` となり呼出可能であること。
- [x] ミューテータ（`set-car!` / `vector-set!`）・`eq?` 同一性保全・循環リスト・大規模リスト（`list_sum_200k` 相当）で回帰・性能退行がないこと。
- [x] 以下の必須品質ゲートがすべて PASS すること:
  - [x] `make verify_zero_gauche`
  - [x] `make lint_sexpr` & `make test_lint_sexpr`
  - [x] `make check_scheme_no_diff`（0 diff）
  - [x] `./bootstrap.sh`（3-stage `stage2 == stage3` ビット完全一致）
  - [x] `make -j4 jit cng vm`
  - [x] `make test_proteus_property`
  - [x] `make test_r7rs_jit_cng`（923/923×4）
  - [x] `make test_fast`
  - [x] `bash .githooks/pre-commit`
