---
ID: 1185
種別: Bug
優先度: Medium
ステータス: New
---

# [BUG] `bin/proteus-vm` / `bin/proteus` でリスト・ペア内にネストした `%vm-closure` を AOT ホスト手続きへ渡すと `procedure?` が `#f` を返す (ID: 1185)

## 1. 概要 / Summary

既定プロファイル（`PROTEUS_LIB_PROFILE=standard`）の `bin/proteus-vm` および `bin/proteus` では、`(proteus property)` / `(srfi 252)` 等の `PROTEUS_LARGE_LIBS` 群が `interp_large_gc.o` へ AOT コンパイルされている。

バイトコード VM 上で実行されるユーザーコードが `%vm-closure` をトップレベル引数ではなく**リストやペアの要素としてネスト**して AOT ホスト手続き（`test-property`, `test-property/shrink`, `weighted-generator` 等）に渡すと、`%vm-export-arg` がトップレベル引数のみをラップするため、AOT 側の `procedure?` 判定が `#f` を返して実行時エラーで停止する。

---

## 2. 最小再現手順 / Minimal Reproducer

```scheme
;; 再現コマンド:
;; ./bin/proteus-vm -e '<below>'
(import (scheme base) (scheme write) (proteus property))
(define (my-gen) 42)
(test-property/shrink "t" (lambda (x) (= x 42)) (list my-gen) 5)
```

実測エラー:

```text
*** ERROR: test-property/shrink: expected list of generator procedures
    Irritants: (#(%vm-closure #(%vm-proto #<symbol> ...) ()))
```

同様に以下も失敗する:

```scheme
(test-property "t" (lambda (x) (= x 42)) (list my-gen) 5)
;; *** ERROR: test-property: expected list of generator procedures

(weighted-generator (list (cons 1 (lambda () 42))))
;; *** ERROR: weighted-generator: expected procedure
```

一方、`./bin/proteus-cng`（単一 CNG スラブ実行）または `./bin/proteus-vm -X frozen-modules=off`（外部 `.sld` ロード）では正常に `#t` を返す。

---

## 3. 原因推定 / Root Cause

- [`src/vm/bytecode_vm.scm`](../../src/vm/bytecode_vm.scm) の `%vm-export-arg` は AOT ホスト手続き呼び出し時の**トップレベル引数**のみを `%vm-closure -> AOT trampoline` へ変換しており、リスト・ペア・ベクタ内に格納された `%vm-closure` を再帰ラップしない。
- 一方、AOT コンパイル済み `lib/core/property_ext.scm`（[`lib/core/property_ext.scm`](../../lib/core/property_ext.scm)）や `lib/core/property.scm` の `procedure?` チェックは AOT 表現（タグ付きペア）のみを想定しており、`#(%vm-closure ...)` を手続きと認識しない。

---

## 4. トレーサビリティ / Traceability

- 発見元: [Issue #1180: 数値タワー・Reader/Printer・Nanopass/LIR・Synapse 横断プロパティベーステストスイートの本格展開](closed/1000-1499/1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse.md)（バグトリアージ規約により分離起票）
- 関連ファイル:
  - [`src/vm/bytecode_vm.scm`](../../src/vm/bytecode_vm.scm)
  - [`lib/core/property_ext.scm`](../../lib/core/property_ext.scm)
  - [`lib/core/property.scm`](../../lib/core/property.scm)

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 既定プロファイル（`PROTEUS_LIB_PROFILE=standard`）の `bin/proteus-vm` および `bin/proteus` で、`test-property` / `test-property/shrink` / `weighted-generator` にユーザー定義 VM クロージャを含むリスト・ペアを渡してもエラーにならず正常実行できること。
- [ ] `PROTEUS_LIB_PROFILE=minimal` および `bin/proteus-cng` 双方で回帰しないこと。
- [ ] 最小再現テストを回帰スイートへ追加すること。
