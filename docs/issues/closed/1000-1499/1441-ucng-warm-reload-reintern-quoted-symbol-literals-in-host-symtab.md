---
ID: 1441
種別: Bug
優先度: High
ステータス: Closed
---

# [BUG] `.ucng` ウォームキャッシュリロード時にホストシンボルテーブル未登録のクォート済みシンボルが `?` と表示される (ID: 1441)

## 1. 概要 / Summary
`.ucng` キャッシュ（`--mode=cng --cng-whole-module --ucng-cache` / `--emit-ucng` / `--load-ucng` / `--cng-split-modules`）のウォームリロード時に、`.scm` リーダーを通らないためホスト側シンボルテーブル（`proteus_find_symbol_str`）にクォート済みシンボル文字列が存在せず `display` / `write` / `symbol->string` が `?` を返す不具合を修正した。

## 2. 設計・実装 / Design & Security
- **後方互換 `.ucng.sym` サイドカー（[src/driver/ucng_cache.scm](../../../../src/driver/ucng_cache.scm)）**:
  - 既存 `.ucng` バイナリ形式は 100% 不変（`make test_ucng_cache` 49/49 PASS）。
  - `ucng-collect-form-symbols`: `forms`（ペア／ベクター再帰走査）から重複なしシンボル名を `*ucng-max-ext-syms*`（16,384 件）／`*ucng-max-sym-len*`（512）上限内で収集。
  - `ucng-write-symbols-sidecar!`: 長さプレフィックス付き UTF-8 行 `<char-len>\t<raw-name>\n` を `ucng-write-file-atomic!` でアトミック保存（S 式 `read`/`eval` ゼロで CWE-502 回避、`:`・空白等を含むシンボル名に安全）。
  - `ucng-reintern-symbols-sidecar!`: `O_NOFOLLOW`（CWE-59）および厳格な境界／上限チェック（CWE-400）のうえで `(string->symbol name)` でホストシンボルテーブルへ再インターン。破損・トランケーション・上限超過時は Fail-Closed で `(cons 'error ...)` を返却。
- **ドライバ配線（[src/driver/jit.scm](../../../../src/driver/jit.scm)）**:
  - `%cng-try-persist-ucng-cache!` および `run-cng-emit-ucng!` で `.ucng.sym` を保存。
  - `%cng-init-ucng-session` で `ucng-load-and-verify!` の前に `ucng-reintern-symbols-sidecar!` を実行（破損サイドカー時は `.ucng` の `mmap` すら行わず Fail-Closed）。

## 3. 実測・検証結果
- **`tests/compiler/test_ucng_symbol_reintern.sh`**: **4/4 グループ PASS**
  - 最小再現（`mem-check:demo-bounds`）: Cold == Warm == `mem-check:demo-bounds`
  - `display` / `write` / `symbol->string` / `eq?` パリティ: Cold == Warm == `mem-check:demo-bounds|ns::alpha/beta|custom-sym-1441|#t`
  - `--emit-ucng` / `--load-ucng` および `--cng-split-modules` Cold/Warm パリティ: **PASS**
  - 破損 `.ucng.sym`（`999999\tbad\n`）: `--load-ucng` は Fail-Closed 拒否、`--ucng-cache` は安全に再コンパイル回復
- **`tests/compiler/test_expand_dsl_cng.sh`**（直接 `(display (check-demo-mem 'ok))` へ復元）: **PASS**（cold **41.4 ms** / warm **31.8 ms**、`mem-check:demo-bounds 42`）
- **`tests/compiler/test_cng_split_modules.sh`**: **5/5 グループ PASS**
- **`make test_ucng_cache`**: **49/49 PASS**
- **`SKIP_STATIC_GATES=1 make test_fast`**: **PASS**（12s）
- **`make test_verify_regression`**: **73/73 PASS**
- **`bash .githooks/pre-commit`**: **PASS**

## 4. トレーサビリティ / Traceability
- 関連資料:
  - 発見元 Issue: [1439-pass015-pre-expanded-pure-r7rs-compiler-and-pass-tests-on-cng.md](1439-pass015-pre-expanded-pure-r7rs-compiler-and-pass-tests-on-cng.md)
  - 関連 Issue: [1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md](1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md)
  - 関連 Issue: [1440-cng-split-module-ucng-cache-for-expanded-compiler-passes.md](1440-cng-split-module-ucng-cache-for-expanded-compiler-passes.md)

## 5. 変更ファイル / Changed Files
- [x] [src/driver/ucng_cache.scm](../../../../src/driver/ucng_cache.scm)
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm)
- [x] [tests/compiler/test_expand_dsl_cng.sh](../../../../tests/compiler/test_expand_dsl_cng.sh)
- [x] [tests/compiler/test_ucng_symbol_reintern.sh](../../../../tests/compiler/test_ucng_symbol_reintern.sh)

## 6. 完了条件 / Success Criteria (DoD)
- [x] 最小再現コマンドで Cold/Warm ともに `mem-check:demo-bounds` が完全一致出力される。
- [x] `display` / `write` / `symbol->string` / `eq?` が `.ucng` Cold/Warm 間で完全一致し、`--cng-split-modules` および `test_expand_dsl_cng.sh` の直接表示検証も PASS する。
- [x] 破損したシンボル長・上限超過に対する CWE-400 Fail-Closed 検証が PASS し、`make -j4 jit cng vm`、`make test_ucng_cache`（49/49）、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression` がすべて 100% PASS する。
