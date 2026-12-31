# Proteus AI・開発者クイックリファレンス (`dev_cheatsheet.md`)

本ドキュメントは、Proteus の修正・ビルド・テスト・デバッグ・ベンチマーク計測を最短手数で行うための 1 枚完結リファレンスである。正典ルールは [AGENTS.md](../.agents/AGENTS.md)、ターゲット定義の正は [Makefile](../Makefile) を参照すること。

---

## 1. ホスト Scheme 実行コマンド (`RUN_SCHEME`)

[Makefile](../Makefile) で定義されるホスト Scheme 実行コマンドは次の通り。

```bash
# Gauche が利用可能な場合 (USE_GOSH=1, デフォルト)
gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I proteus -I . <script.scm>

# ILisp フォールバックを使う場合 (proteus/ ディレクトリで実行)
make USE_GOSH=0 <target>
# 直接実行:
PYTHONPATH=. python3 -m ilisp <script.scm>
```

> [!NOTE]
> `build/compiler.scm` を `gosh` で直接起動する場合は、ネイティブ専用 `sys-open` 回避のため `--nostdlib` を付け、入出力は標準入力・標準出力（`>` / `<`）を使うこと（`-o <file>` や自動 stdlib 探索はネイティブバイナリ `./bin/proteus-boot` 向け）。

---

## 2. モジュール別ビルド依存と所要時間マップ

Issue #1432 による巨大モジュール再分割後の `MODULAR_MODULES`（18 コンパイラモジュール＋`proteus_kernel_stdlib`、[mk/bootstrap.mk](../mk/bootstrap.mk) / [mk/sources.mk](../mk/sources.mk)）と主要成果物の対応表を示す。

| モジュール / 成果物 | 主な対応ソース | ビルド／検証コマンド | 所要時間目安 |
| --- | --- | --- | --- |
| `build/compiler.scm` | `$(PASSES)` 全連結 | `make compiler` | 〜1 秒 |
| `build/c_driver_runner.scm` | `compiler_passes` + `lir_interpreter` + `C99_FRONTEND_SOURCES` + `src/driver/c_driver.scm` | `make build/c_driver_runner.scm` | 〜1 秒 |
| `compiler_base_core` | `src/core/helpers.scm`, `nanopass*.scm`, `sast.scm`, `src/lir/lir_semantics.scm` 等 | `make -j4 bin/proteus-cc` | — |
| `compiler_base_proof` | `lib/proteus/axiom/*.scm`, `src/axiom/**/*.scm`, `proof_verifier.scm`, `src/core/pass_manager.scm` | `make -j4 bin/proteus-cc` | — |
| `compiler_base_eval` | `src/core/dataflow.scm`, `binding.scm`, `scope.scm`, `eval_in_language.scm`, `value_repr.scm`, `src/workbench/*.scm` | `make -j4 bin/proteus-cc` | — |
| `compiler_base_runtime` | `src/core/calling_convention.scm`, `sbi.scm`, `build/stdlib_bundle.scm`, `stdlib_shaker.scm` | `make -j4 bin/proteus-cc` | — |
| `frontend_expand_passes` | `src/frontends/scheme/frontend_lang.scm` 〜 `028_desugar_bindings.scm` | `make -j4 bin/proteus-cc` | — |
| `frontend_desugar_passes` | `src/frontends/scheme/029_desugar_dynamic.scm` 〜 `040_analysis.scm`, `lib/proteus/synapse/passes/*` | `make -j4 bin/proteus-cc` | — |
| `frontend_opt_passes` | `src/frontends/scheme/050_cp0.scm` 〜 `120_alias_escape.scm` | `make -j4 bin/proteus-cc` | — |
| `lir_passes` | `src/lir/lir_lang.scm` 〜 `src/lir/131_lir_safepoint.scm` | `make -j4 bin/proteus-cc` | — |
| `lir_ssa_passes` | `src/lir/132a..c_*.scm`, `src/lir/132_lir_braun_ssa.scm`, `src/lir/133a_lir_window_dse.scm` | `make -j4 bin/proteus-cc` | — |
| `lir_peep_passes` | `src/lir/133b_lir_liveness_forward.scm`, `src/lir/133c_lir_regalloc.scm` | `make -j4 bin/proteus-cc` | — |
| `lir_c99_opt_passes` | `src/lir/133d_lir_c99_opt.scm`, `src/lir/133_lir_peephole.scm` | `make -j4 bin/proteus-cc` | — |
| `backend_x86_codegen` | `src/backends/common/backend_lang.scm`, `src/backends/x86_64/140a`〜`142_backend_x86_freestanding.scm` | `make -j4 bin/proteus-cc` | — |
| `backend_x86_peephole` | `src/backends/x86_64/143a`〜`143_backend_x86_peephole.scm` | `make -j4 bin/proteus-cc` | — |
| `backend_x86_elf` | `src/backends/common/elf64_builder.scm`, `src/backends/x86_64/144a_x86_assembler.scm`, `144_backend_x86_elf.scm` | `make -j4 bin/proteus-cc` | — |
| `backend_aarch64_c` | `src/backends/aarch64/150a`〜`154_backend_aarch64_elf.scm`, `src/backends/c/160a`〜`160_backend_c.scm` | `make -j4 bin/proteus-cc` | — |
| `backend_wasm` | `src/backends/common/export_abi.scm`, `wasm_linker.scm`, `src/backends/wasm/170a`〜`170d_wasm_pipeline.scm` | `make -j4 bin/proteus-cc` | — |
| `backend_multi_tools` | `src/backends/scheme/180a`〜`180e`, `src/backends/rust/190`, `export_{bindings,attestation}`, `{macho64,pe64}`, `src/core/verify/*` | `make -j4 bin/proteus-cc` | — |
| `compiler_driver` | `src/driver/driver.scm` | `make -j4 bootstrap_verify_modular` | — |
| `bin/proteus-cc` | `$(C_DRIVER_OBJS)`（上記 + `c99_vm` / `c99_frontend` / `c99_driver`） | `make -j4 proteus-cc` | 数分〜（変更モジュールのみ再コンパイル） |
| `bin/proteus-boot` | 3-Stage モジュラー不動点検証済みネイティブバイナリ | `make -j4 bootstrap_verify_modular` | 全再ビルド時 〜20〜30 分（`stage2 == stage3` 検証含む） |

---

## 3. `musl` / Lua 5.4.7 ビルド・ベンチマーク手順

[test_compile_musl.sh](../tests/c99/test_compile_musl.sh) / [test_compile_lua.sh](../tests/c99/test_compile_lua.sh) / [test_lua_selfhost_e2e.sh](../tests/c99/test_lua_selfhost_e2e.sh) の制御変数と `make` ターゲットは次の通り。

```bash
# 1. musl-1.2.5 単体ビルド＆テスト（キャッシュ有効時は差分なしなら高速）
make compile_musl
# ネイティブ proteus-cc を指定し、全 .o を強制再ビルドする場合:
PROTEUS_CC_BIN=bin/proteus-cc REBUILD_MUSL=1 make compile_musl

# 2. Lua 5.4.7 (33 TU) ビルド（依存: compile_musl）
PROTEUS_CC_BIN=bin/proteus-cc make compile_lua

# 3. Lua 5.4.7 セルフホスト E2E テスト（GCC -O2 比較含む）
PROTEUS_CC_BIN=bin/proteus-cc REBUILD_LUA=1 make test_lua_e2e

# 4. Lua ビルドフェーズ別プロファイリング
make profile_lua
```

| 環境変数 | 既定値 | 役割 |
| --- | --- | --- |
| `PROTEUS_CC_BIN` | 未設定（`build/c_driver_runner.scm` 経由で実行） | 実行ファイル（例：`bin/proteus-cc`）を指定するとネイティブ C99 ドライバで高速コンパイル |
| `REBUILD_MUSL` | `0` | `1` で `build/musl_build/` キャッシュを無視して `musl-1.2.5` 全 TU と `c99_fast_rt` を再ビルド |
| `REBUILD_LUA` | `0` | `1` で `test_lua_e2e` 実行時に `lua_proteus` / `lua_gcc` を強制再ビルド |

---

## 4. C99 最適化とセルフホスト制約チェックリスト

1. **C99 専用最適化の厳格なゲーティング（Scheme モード汚染防止）**:
   - `src/lir/`（[133d_lir_c99_opt.scm](../src/lir/133d_lir_c99_opt.scm), [133_lir_peephole.scm](../src/lir/133_lir_peephole.scm) 等）では、必ず `(not (lir-body-scheme-lir? insts))` または `(car *lir-c99-mode*)` でガードすること。
   - `src/backends/x86_64/`（`140*`, `143*`）では、C99 TU 専用変換を `(eq? (car *backend-gc-mode*) 'c-tu)` で明示ガードすること。
   - C99 最適化変更後は即座に `make check_scheme_no_diff` で Scheme 出力差分 0 行を確認すること。
2. **Proteus セルフホスト Scheme サブセット制約**:
   - ローカル変数への `set!` を避け、状態セル（`(cons val '())` + `set-car!`）または末尾再帰・多値・束縛返却を用いる。
   - `+`, `-`, `*`, `append` 等の可変長風プリミティブは **2 引数呼び出し**（例：`(+ a (+ b c))`、`append` 入れ子）で記述する。
   - 特定関数名（例：`sum8` 等）に依存したハードコード分岐をコンパイラ本体へ書かない。
   - 全 `.scm` 変更時は `make test_lint_sexpr` で括弧バランスを検証し、`.md` 内の内部リンクは **相対パスのみ**（絶対パス 0 件）を使用する。

---

## 5. 診断・バイセクト・品質ゲートコマンド一覧

| 目的 | コマンド | 所要時間・備考 |
| --- | --- | --- |
| **10 秒 Scheme ゼロ差分ゲート** | `make check_scheme_no_diff` | ウォーム 〜8.5 秒 / コールド 〜14 秒。意図的 Scheme 変更時のみ `ALLOW_SCHEME_CODEGEN_DIFF=1` |
| **1 分 Fail-Fast 回帰スイート** | `make -j4 test_fast` | 約 52〜59 秒（直列約 1 分 20 秒）。Tier 1〜3 を最短で検証 |
| **フル並列テストスイート** | `make -j4 test` | 約 19 分 44 秒（直列比 約 3.1 倍高速）。`test_aot` 含む全スイート |
| **C99 単体・E2E コア** | `make test_c99_e2e` / `test_c99_pch_opt` | 各数秒〜十数秒。C99 ドライバ・PCH・`-O2` の高速検証 |
| **Nanopass 1:1 単体テスト** | `make test_passes` | 39 パス一括バッチ検証 |
| **Gauche 非依存・S 式・Python ゲート** | `make verify_zero_gauche test_lint_sexpr && make py_compile` | コミット前の必須静的ゲート |

### コンパイラ標準バイセクトオプション（`proteus-boot` / `proteus-cc` 共通）

```bash
# 特定パス直後の IR を stderr に出力し、対象関数のみ抽出する
bin/proteus-cc --dump-after=lir-final --fn=sum8 -O2 -S input.c -o /tmp/out.s

# x86 Peephole 直後をダンプし、特定パスを無効化して原因切り分け（カンマ区切り可）
bin/proteus-cc --dump-after=x86-peephole --fn=sum8 --disable-pass=x86-post-peephole,lir-peephole -O2 -S input.c -o /tmp/out.s

# Scheme モード (gosh 経由):
gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I . build/compiler.scm --nostdlib --dump-after=lir-final --fn=sum8 < input.scm > /dev/null
```

- `--dump-after=<pass>`: パス ID、`all`、`lir-final`、`x86-peephole`、`x86-post-peephole` を指定可能（stderr 出力）。
- `--fn=<name>`: `%lir-program` / `%asm-program` / Scheme 定義列から `<name>`（`proteus_fn_<name>` / `.L_c99_static_fn_<name>` 含む）のみ抽出。
- `--disable-pass=<pass[,...]>`: カンマ区切りで複数パス無効化（不正文字・空値は `C99-DRV-002` で拒否）。
