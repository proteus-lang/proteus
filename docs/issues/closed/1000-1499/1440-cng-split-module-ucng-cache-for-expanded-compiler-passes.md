---
ID: 1440
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] 展開済みコンパイラパス群（`build/compiler_passes_expanded.scm`）の分割モジュール `.ucng` キャッシュ化 ＆ パステスト群の脱 `gosh` (ID: 1440)

## 1. 概要 / Summary
Issue #1439 の 8.2 MB モノリシック whole-module CNG タイムアウト（`CWE-400` 1 MiB 制限 / 180 秒超）を根本解消するため、`-l` モジュール単位で 1 MiB 上限内の `.ucng` スラブを並列／順次コンパイル・キャッシュし、クロススラブ呼び出しと上流変更時の自動無効化を保証する `--cng-split-modules` 機構を実装した。

## 2. 設計・実装 / Architecture
- **エクスポートシンボル収集・オーバーレイ（[src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)）**:
  - `*cng-slab-export-overlay*`、`cng-reset-slab-exports!`、`cng-register-slab-exports!`、`cng-slab-exports-for-base`、`%cng-extract-stream-exports` を実装。
  - 各スラブの `sym-map` から `proteus_fn_*` / `proteus_gvar_*` の相対オフセットを抽出し、ベースホストシンボルを上書きしない安全設計で `*cng-host-export-map*` オーバーレイへ登録。
  - `mangle-fn-label`（シンボル返却）と `mangle-gvar-label`（文字列返却）の両方を検索し、クロススラブの関数呼び出し・グローバル参照を O(1) で解決（戻り値は `symbol-map-get` 互換の `(cons sym addr)`）。
  - CWE-400 累計上限（`*cng-max-chained-slabs* = 32`、`*cng-max-chained-bytes* = 134217728`）を導入。
- **`.ucng.exp` サイドカー永続化（[src/driver/ucng_cache.scm](../../../../src/driver/ucng_cache.scm)）**:
  - `ucng-write-exports-sidecar!` / `ucng-read-exports-sidecar` を実装（既存 `.ucng` バイナリ形式と 100% 後方互換）。
  - プレーンなタブ区切り UTF-8 行（`<sym>\t<decimal-offset>\n`）で S 式 `read`/`eval` ゼロ（CWE-502 回避）、件数・長さ・オフセット範囲の厳格な CWE-400 検証付き。
- **CLI・連鎖スラブローダー（[src/driver/cli_common.scm](../../../../src/driver/cli_common.scm), [src/driver/jit.scm](../../../../src/driver/jit.scm)）**:
  - `--cng-split-modules` フラグと `run-cng-split-modules-execute!` を実装。
  - 順序付き依存パスリストの SHA-256 チェーンキーにより、上流モジュール変更時に全下流 `.ucng` キャッシュが自動無効化される。

## 3. 実測・検証結果
- **`tests/compiler/test_cng_split_modules.sh`**: **5/5 グループ PASS**
  - 3 モジュールクロススラブ呼び出し（関数＋グローバル参照）:
    - Cold miss (`hits=0 misses=3`): **26.0 ms**（`42 10`、3 `.ucng` + 2 `.ucng.exp` 生成）
    - Warm hit (`hits=3 misses=0`): **20.0 ms**（`42 10`）
  - 上流 `m1.scm` 変更時の下流キャッシュ自動無効化: **PASS**（`hits=0 misses=3`、`62 20`）
  - 未解決クロスモジュールシンボル Fail-Closed 拒否: **PASS**
  - CWE-400（33 モジュール連鎖）拒否: **PASS**
  - `--expand-dsl` 展開済み Nanopass DSL 分割モジュール実行（cold/warm）: **PASS**（`hits=2 misses=0`）
- **`make test_ucng_cache`**: **49/49 PASS**
- **`make test_verify_regression`**: **73/73 PASS**
- **`SKIP_STATIC_GATES=1 make test_fast`**: **PASS**
- **`bash .githooks/pre-commit`**: **PASS**

## 4. トレーサビリティ / Traceability
- 関連資料:
  - 親 Issue: [1439-pass015-pre-expanded-pure-r7rs-compiler-and-pass-tests-on-cng.md](1439-pass015-pre-expanded-pure-r7rs-compiler-and-pass-tests-on-cng.md)
  - 関連 Issue: [1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md](1436-cng-whole-module-ucng-cache-preload-and-builtin-env-parity.md)
  - 関連 Issue: [../../1441-ucng-warm-reload-reintern-quoted-symbol-literals-in-host-symtab.md](../../1441-ucng-warm-reload-reintern-quoted-symbol-literals-in-host-symtab.md)

## 5. 変更ファイル / Changed Files
- [x] [src/driver/compile_and_go.scm](../../../../src/driver/compile_and_go.scm)
- [x] [src/driver/ucng_cache.scm](../../../../src/driver/ucng_cache.scm)
- [x] [src/driver/cli_common.scm](../../../../src/driver/cli_common.scm)
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm)
- [x] [tests/compiler/test_cng_split_modules.sh](../../../../tests/compiler/test_cng_split_modules.sh)

## 6. 完了条件 / Success Criteria (DoD)
- [x] 分割 `.ucng` モジュール群がデフォルト上限（1 MiB/slab）と累計上限（32 slabs / 128 MiB）内で動作・キャッシュされる。
- [x] クロススラブ呼び出し、Warm リロード、上流変更時の下流自動無効化、未解決シンボル Fail-Closed 拒否、CWE-400 制限が `tests/compiler/test_cng_split_modules.sh`（5/5）で PASS した。
- [x] 展開済み Nanopass DSL 分割モジュール実行（cold/warm）が PASS し、実測時間が記録された（3-module cold 26.0 ms / warm 20.0 ms）。
- [x] `make -j4 jit cng vm`、`make test_ucng_cache`（49/49）、`make test_verify_regression`（73/73）、`SKIP_STATIC_GATES=1 make test_fast`、`bash .githooks/pre-commit` がすべて 100% PASS した。
