---
ID: 1198
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-23
---

# [FEAT/ENH] 事前コンパイル済み Wasm32 標準ライブラリオブジェクト（`stdlib.wasm.o`）＆ 純 Scheme Wasm リンカ関数単位 `--gc-sections` 実装 (ID: 1198)

## 1. 概要 / Summary

Issue [#1197](1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity.md) の完了により、単一正本 `lib/core/`（`WASM_STDLIB_SRCS` 18 ファイル）からの定義単位 AST Tree-Shaker が確立し、CLI `--target=wasm-js` と Browser Playground（`proteus-compiler.wasm`、`6.07 MiB`）で全 10 非無限スニペットの 1:1 パリティを達成した。一方で現状のベースラインでは、`(+ 1 1)` が `34.05 ms` / `5,930 B` であるのに対し、`display` 等を使うスニペット（`fib`/`closure`/`hof`/`qsort`/`tak`/`macro`/`library`/`tower`/`guard`）は毎回 88〜95 個の `lib/core/` 定義をソースから再パース・再コンパイルするため **`1.9〜2.2 s`**（`hof`: `2,239.58 ms`）を要している。

本 Issue では、正本 `lib/core/`（`WASM_STDLIB_SRCS`）をビルド時に一度だけネイティブ再配置可能 Wasm32 オブジェクト（`build/proteus_stdlib.wasm.o`）へ事前コンパイルし、純粋 Scheme リンカ [wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm) に**マルチ TU リロケーションリンクおよび関数・データ・グローバル単位の `--gc-sections`（デッドコード除去）**を実装する。

ネイティブ ELF64 経路の `build/proteus_stdlib_gc.o` ＋ `ld --gc-sections` と同じアーキテクチャを、ゼロ外部ツールチェーン（`clang` / `wasm-ld` 不使用）および `lib/core/` 単一正本（SSOT）を維持したまま Wasm32 でも実現し、CLI `--target=wasm-js` と `proteus-compiler.wasm` の双方を高速化する。あわせて単一 TU 向けの `wasm-gc-sections-module-bv` API を提供し、後続の Issue [#1201](../../1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md) がそのまま再利用できるようにする。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・関連 Issue:
  - [#1196 (Stage 4: ネイティブ Wasm32 バックエンド GC/ランタイム拡張 ＆ ゼロツールチェーン移行)](1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Closed）
  - [#1197 (単一正本 `lib/core/` 定義単位 Tree-Shaker 統合 ＆ Playground パリティ)](1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity.md)（Closed・前提）
  - [#1201 (Wasm リンカ `--gc-sections` による `WASM_COMPILER_SRCS` 手動間引き・ダミースタブ群の削減／統合)](../../1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md)（後続・`--gc-sections` 利用先）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model

- **CWE-22 (パストラバーサル防御)**:
  - `--target=wasm-obj`・`--target=wasm-js-obj`・`--wasm-ld`・`wasm-link-objects-files!`・環境変数 `PROTEUS_WASM_STDLIB` の全入出力パスに対し、`..` セグメント・NUL バイト・バックスラッシュ（`\`）を含む非安全パスを拒否する。
  - Playground で `proteus_stdlib.wasm.o` を外部アセット化するフォールバック構成を採る場合は、`scripts/verify_pages_site.py` の manifest パス検証（CWE-22）対象に追加する。
- **CWE-20 / CWE-125 / CWE-787 (再配置可能オブジェクト・リロケーション境界検証)**:
  - Wasm マジック番号 / バージョン、セクション長境界、シンボルインデックス境界、リロケーションパッチ範囲（`off + width <= sec-len`）を厳密に検査し、不正入力は Fail-Closed でエラー終了する。
  - リロケーション種別は許可ホワイトリスト（`0..7, 14, 16, 18, 19`）のみ受理する。
  - 重複 strong シンボル・未解決シンボル・未許可インポート（`'standalone` は 0 import 厳守、`'wasm-js` は `env.proteus_host_{write,read,clock_ns,io}` の 4 つのみ）を Fail-Closed で拒否する。
- **CWE-400 (リソース・サイズ上限制御)**:
  - オブジェクト数・セクション数・シンボル数および結合後 `.rodata`（`<= 16 MiB`）に上限を設ける。
  - `build/proteus-compiler.wasm < 10 MiB`、`site/playground-assets/ < 16 MiB`、および `(+ 1 1)` / 0-import `define-export` ライブラリにおける不要 stdlib ゼロ混入（`(+ 1 1) < 16 KiB`）を維持する。
- **決定性・自己ホスティング・非回帰制約**:
  - 同一の `.wasm.o` 入力列はバイト完全一致の `.wasm` を生成する（決定論的シンボル解決・宣言順初期化）。
  - 変更した全 Scheme ソースは `verify_zero_gauche`・`lint_sexpr`・`test_lint_sexpr`・`check_scheme_no_diff`（0 差分）・R7RS `923/923×5`・`./bootstrap.sh`（`stage2 == stage3`）をすべて満たす。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [src/backends/wasm/170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)
- [x] [src/backends/wasm/170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)
- [x] [src/backends/common/wasm_linker.scm](../../../../src/backends/common/wasm_linker.scm)
- [x] [src/frontends/scheme/110_closure_convert.scm](../../../../src/frontends/scheme/110_closure_convert.scm)
- [x] [src/core/module_header.scm](../../../../src/core/module_header.scm)
- [x] [src/core/stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm)
- [x] [scripts/gen_stdlib_bundle.py](../../../../scripts/gen_stdlib_bundle.py)
- [x] [src/driver/driver.scm](../../../../src/driver/driver.scm)
- [x] [src/driver/wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm)
- [x] [mk/sources.mk](../../../../mk/sources.mk)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)
- [x] `tests/backend/test_wasm_linker_gc_sections_e2e.sh`（新規）
- [x] [tests/backend/test_wasm_native_e2e.sh](../../../../tests/backend/test_wasm_native_e2e.sh)
- [x] [tests/backend/test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1198-precompiled-stdlib-wasm-object-and-linker-gc-sections`

1. **ネイティブ再配置可能 `.wasm.o` 形式とエミッタの実装**（`170b_wasm_isel.scm`, `170_backend_wasm.scm`, `110_closure_convert.scm`, `module_header.scm`）
   - WebAssembly Tool Conventions 準拠のカスタムセクション（`linking` v2: `WASM_SEGMENT_INFO` + `WASM_SYMBOL_TABLE`、`reloc.CODE`、`reloc.DATA`）を出力する。
   - 標準リロケーション種別 `0..7` に加え、64 bit 値・アドレス向けに `R_WASM_MEMORY_ADDR_SLEB64 (14)`（10 byte SLEB64）、`R_WASM_MEMORY_ADDR_I64 (16)`（8 byte LE）、`R_WASM_TABLE_INDEX_SLEB64 (18)`（10 byte SLEB64）、`R_WASM_TABLE_INDEX_I64 (19)`（8 byte LE）を使用する。
   - 固定 ABI 契約: Wasm グローバル `0..44` は固定マシンレジスタとして共有し、ユーザー / stdlib の Scheme グローバル（`proteus_gvar_*`）は `WASM_SYMTAB_GLOBAL` ＋ `R_WASM_GLOBAL_INDEX_LEB (7)` としてリンク時に `*wasm-g-user-base* (45)` 以降へ統合する。ランタイムヘルパ（`__proteus_rt_*`, `__proteus_slow_*`）は未定義関数シンボルとして出力し、リンク時に最終統合済み `num-gvars` を使って 1 度だけ合成する（`f-gc-collect` が厳密なライブルーティング数のみ走査するため）。
   - 細粒度データセグメント: 名前付きデータオブジェクト（`.L_str_*`, `.L_static_closure_*`, `.L_qpair_*`, `.L_qvec_*`, LIR `data`/`bss`）ごとに 1 Data Segment を割り当て、`--gc-sections` が未到達データを個別に除去できるようにする。
   - 弱結合 stdlib とグローバル単位初期化: `.wasm.o` モジュールモードでは stdlib シンボルに `WASM_SYM_BINDING_WEAK` を付与し（ユーザー定義によるシャドーイングを許容）、トップレベル関数の静的クロージャ（`kind=0`）およびグローバル変数ごとの個別初期化関数 `proteus_ginit_<gvar>`（`kind=1`）をカスタムセクション `"proteus.ginits"` に記録する（モノリシックな `proteus_stdlib_init` が全 995 定義を強制引き込みすることを防ぐ）。
   - 決定論的 DJB2 静的シンボル表 `(sym-id, name)` を `"proteus.symtab"`、TU メタデータ（`has-exn?`, `needs-numeric-tower?`, `entry-fn-sym-idx`）を `"proteus.meta"` に格納する。
   - 公開 API `build-wasm32-obj-bv-opts` / `emit-wasm32-obj-file-opts!` を `src/core/module_header.scm` にエクスポートする。

2. **マルチ TU リンカ ＆ 関数・データ・グローバル単位 `--gc-sections` の実装**（`src/backends/common/wasm_linker.scm`）
   - 既存の単一 TU 経路 `wasm-link-object-file-opts!` / `wasm-link-object-file!` はそのまま保持し、`--target=wasm-via-c` / `--target=wasm-js-via-c` の 100% 互換を維持する。
   - 公開 API として `(wasm-link-objects-bv obj-bvs opts)`、`(wasm-link-objects-files! in-paths out-path opts)`、および Issue [#1201](../../1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md) が再利用する単一 TU 向け `(wasm-gc-sections-module-bv obj-bv opts)` を追加する。
   - strong 優先 weak 上書きのシンボル解決と、`O(V + E)` ワークリスト BFS による関数・データセグメント・グローバル横断 `--gc-sections` を実装する:
     - 生存グローバル `G` は静的クロージャ（`kind=0`）を活性化するか、`proteus_ginit_<G>`（`kind=1`）を宣言順で `scheme_entry` の初期化列に追加する。
     - fixnum オーバーフロー用トランポリン `__proteus_slow_proteus_fn_num_*` は、`needs-numeric-tower?` が真または `num*`/`math`/`bignum` 系シンボルが直接参照された場合を除き weak / 任意エッジ（未到達時は `f-trap`）として扱い、`(+ 1 1)` や `fib` への多倍長・数値タワー混入を防ぐ。
     - 生存かつアドレス取得済みの関数のみ間接テーブルスロット（Section 4/9）を割り当て、all-zero `.bss` セグメントはアドレス予約を維持しつつ Section 11 から除去し、`"proteus.symtab"` は `id` 単位で統合・重複排除する。
     - ランタイムヘルパ・`f-gc-collect(merged-num-gvars)`・`scheme_entry`（宣言順の生存 `proteus_ginit_*` 呼び出し＋`:wasm-js` stdout フラッシュラッパ）・`proteus_main`・任意の `proteus_print_val`（`write` / `display` 生存時のみ）・Mode A C ABI ラッパを合成する。
     - 5 byte ULEB32 / 10 byte SLEB64 / 4 byte LE / 8 byte LE の全リロケーションを境界検査付きでパッチし、最終 `.wasm` から `linking` / `reloc.*` / `proteus.*` の全カスタムセクションを除去する。

3. **事前コンパイル済み `build/proteus_stdlib.wasm.o` ＆ マクロ専用プレリュード生成**（`scripts/gen_stdlib_bundle.py`, `mk/sources.mk`, `mk/build.mk`, `src/driver/driver.scm`）
   - `scripts/gen_stdlib_bundle.py` に `--macros-only` オプションを追加し、`$(WASM_STDLIB_SRCS)` から `define-syntax` のみ（約 26 定義 / 約 3 KiB、`cond-expand` 展開込み・単一正本）を抽出する `build/wasm_stdlib_macros.scm` を自動生成する。
   - `mk/build.mk` に `make wasm-stdlib` / `build/proteus_stdlib.wasm.o` ルールを追加し、`PATH=/nonexistent ./bin/proteus build --target=wasm-js-obj --module-mode --nostdlib -o build/proteus_stdlib.wasm.o build/wasm_stdlib_input.scm` でゼロツールチェーン生成する。
   - `src/driver/driver.scm` に `--target=wasm-obj`・`--target=wasm-js-obj` およびリンカ起動オプション `--wasm-ld`（CWE-22 検査付き）を追加する。

4. **CLI `--target=wasm-js` ＆ Playground `proteus-compiler.wasm` への統合**（`src/driver/driver.scm`, `src/driver/wasm_compiler_main.scm`, `src/core/stdlib_shaker.scm`, `scripts/build_playground_assets.sh`）
   - CLI `--target=wasm-js`（非 `define-export` かつ `--nostdlib` 未指定）: `build/proteus_stdlib.wasm.o`（または `PROTEUS_WASM_STDLIB`）が存在する場合、マクロ専用プレリュードのみ先頭に付与してユーザーコードのみを `allow-extern-symbols = #t` で `user-obj-bv` へコンパイルし、`wasm-link-objects-bv` で `(list user-obj-bv stdlib-obj-bv)` を `--gc-sections` リンクする。オブジェクト不在時または `--wasm-stdlib-mode=source` 指定時は既存の `stdlib-link-reachable-forms` へフォールバックする。
   - Playground `proteus-compiler.wasm`: Scheme コンパイル経路を `user-obj-bv` ＋ 事前コンパイル済み `proteus_stdlib.wasm.o` ＋ `wasm-link-objects-bv` へ切り替える。
     - **主方針**: 314 KiB のソースバンドル blob を撤廃して ~3 KiB のマクロ専用プレリュードのみ残し、チャンク分割 `proteus_stdlib.wasm.o` を埋め込む（`build/proteus-compiler.wasm < 9.5 MiB` かつ `site/playground-assets/ < 16 MiB` を満たすこと）。
     - **サイズ超過時の切替方針（`>= 9.5 MiB`）**: `site/playground-assets/proteus_stdlib.wasm.o` を独立静的アセットとして配信し、`scripts/verify_pages_site.py` で CWE-22 検証したうえで `proteus_host_io` 読取専用 VFS 経由で初回 1 回だけ読み込む。

5. **専用リンカ E2E スイート・性能計測・全品質ゲート検証**
   - `tests/backend/test_wasm_linker_gc_sections_e2e.sh` を新設し、以下を網羅する:
     1. マルチ TU `.wasm.o` ＋ `build/proteus_stdlib.wasm.o` リンク＆実行（`filter`/`even?`/`map`/`fold-left`/3 引数 `append`/`symbol->string`）
     2. `--gc-sections` による関数・データ・グローバル除去確認（`(+ 1 1)` で stdlib 関数 / データ残存 0 個・`< 16 KiB`）
     3. ユーザー strong シンボルによる weak stdlib シンボル（例: `even?`）のシャドーイング
     4. 同一入力に対するバイト完全一致の決定論的出力
     5. セキュリティ負例（CWE-22 パストラバーサル、不正マジック番号、範囲外リロケーションオフセット、未解決シンボル、未許可インポートの Fail-Closed 拒否）
     6. CLI / Playground のコンパイル時間比較（#1197 ベースライン `hof = 2,239.58 ms` との実測比較）
   - 全必須ゲート（`test_wasm_linker_gc_sections_e2e`, `test_wasm_native_e2e`, `test_wasm_js_e2e`, `test_wasm_via_c_e2e`, `test_wasm_via_c_runtime_e2e`, `test_proteus_vm_wasm_e2e`, `test_proteus_compiler_wasm_e2e` 8/8, `test_playground_site_e2e`, `verify_pages_site.py`, `test_r7rs_aot` / `test_r7rs_jit_cng` 923/923×5, `test_interp_profiles`, `check_scheme_no_diff`, `./bootstrap.sh`, `verify_public_claims.py`, `test_fast`, `test_verify_regression`, `verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `.githooks/pre-commit`）を実行する。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能・設計要件
- [x] `make wasm-stdlib` がゼロツールチェーン（`PATH=/nonexistent`）で `build/proteus_stdlib.wasm.o` を生成できること。
- [x] `wasm-link-objects-bv` / `wasm-link-objects-files!` / `wasm-gc-sections-module-bv` が実装され、既存の `wasm-link-object-file-opts!`（`wasm-via-c` 経路）に回帰がないこと。
- [x] `--gc-sections` により `(+ 1 1)` および 0-import `define-export` ライブラリで未到達 stdlib 関数・データ・グローバルが除去され、`(+ 1 1)` の出力 `.wasm` が `< 16 KiB` であること。
- [x] ユーザー定義 strong シンボルが weak stdlib シンボルを正しくシャドーイングし、グローバル初期化子 `proteus_ginit_*` が宣言順かつ生存分のみ実行されること。
- [x] 同一入力のリンク結果がバイト完全一致（決定論的）であること。
- [x] Playground 全 10 非無限スニペット（`add`, `fib`, `closure`, `hof`, `qsort`, `tak`, `macro`, `library`, `tower`, `guard`）が `proteus-vm.wasm` と 1:1 出力一致すること。

### 性能・サイズ予算
- [x] `proteus-compiler.wasm` での `hof` コンパイル時間が **`< 500 ms`**（#1197 ベースライン `2,239.58 ms` 比 4× 以上高速化）であること。
- [x] `build/proteus-compiler.wasm < 10 MiB` かつ `site/playground-assets/ < 16 MiB` であること。

### セキュリティ・品質ゲート
- [x] `tests/backend/test_wasm_linker_gc_sections_e2e.sh` の正例・負例（CWE-20/22/125/400/787）全 PASS
- [x] `make test_wasm_native_e2e test_wasm_js_e2e test_wasm_via_c_e2e test_wasm_via_c_runtime_e2e` PASS
- [x] `make test_proteus_vm_wasm_e2e test_proteus_compiler_wasm_e2e test_playground_site_e2e` PASS
- [x] `python3 scripts/verify_pages_site.py && python3 scripts/verify_public_claims.py --check` PASS
- [x] `make test_r7rs_aot && make test_r7rs_jit_cng && make test_interp_profiles`（923/923×5 回帰なし）PASS
- [x] `make check_scheme_no_diff`（0 差分）＆ `./bootstrap.sh`（`stage2 == stage3` ビット完全一致）PASS
- [x] `make test_fast test_verify_regression` PASS
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit` PASS
---

## 7. 検証結果・実測メトリクス / Verification Results

- **ゼロツールチェーン成果物・サイズ予算**:
  - `build/proteus_stdlib.wasm.o`: **`1,950,585 B`**（1.86 MiB、`PATH=/nonexistent` ゼロツールチェーン再現確認済み）
  - `build/wasm_stdlib_macros.scm`: **28 macros / `4,364 B`**（`lib/core/` SSOT）
  - `build/proteus-compiler.wasm`: **`8,830,374 B`**（8.42 MiB < 10 MiB 予算、4 imports）
  - `build/proteus-vm.wasm`: **`3,134,891 B`**（2.99 MiB、4 imports）
  - `site/playground-assets/`: **`14 MiB`**（< 16 MiB 予算）
- **コンパイル速度・バイナリサイズ**:
  - CLI `hof`: `--wasm-stdlib-mode=obj` **`107.3 ms`** vs `source` **`1,725.1 ms`**（**16.08× 高速化**）
  - CLI `add.wasm`: **`5,142 B`**（< 16 KiB、50 funcs、`--gc-sections` 除去確認）
  - CLI `hof.wasm`: **`246,739 B`**（`rc=220`、決定論的 SHA-256 `8a1977dfb2177f569c0031db6e628f6f8d92ec5e9d4393f721cddfc0956bb1a3`）
  - Playground `proteus-compiler.wasm` 全 10 非無限スニペット（`proteus-vm.wasm` と 1:1 出力一致、コールドインスタンス化計測）:
    - `add`: **`5,306 B`** / **`40.18 ms`** (`result=2`)
    - `fib`: `362,440 B` / **`395.60 ms`** (`result=55`)
    - `closure`: `361,806 B` / **`393.66 ms`** (`result=42`)
    - `hof`: `427,757 B` / **`433.79 ms`** (`result=220`、#1197 `2,239.58 ms` 比 **5.16× 高速化**)
    - `qsort`: `371,947 B` / **`424.07 ms`** (`result=8`)
    - `tak`: `362,385 B` / **`400.89 ms`** (`result=1`)
    - `macro`: `361,820 B` / **`394.99 ms`** (`result=42`)
    - `library`: `362,495 B` / **`392.22 ms`** (`result=25`)
    - `tower`: `363,680 B` / **`392.67 ms`** (`result=1/2`)
    - `guard`: `364,990 B` / **`414.89 ms`** (`result=(5 caught-zero)`)
- **追加修正した不具合**:
  - `c-sanitize-label` による `.L_` → `proteus_L_` マングルを `170_backend_wasm.scm`・`170b_wasm_isel.scm`・`wasm_linker.scm` の TU ローカル判定へ反映。
  - `src/driver/jit.scm` に `--wasm-ld`・`--module-mode`・`--wasm-stdlib-mode=` のパススルーを追加。
  - Wasm32 コピー GC において `make-bytevector` / `make-string` / `make-vector` 等の動的サイズ確保前に `*wasm-rt-gc-need*` 付き GC 事前チェックと動的拡張（CWE-787 防御、最大 128 MiB 上限維持）を実装し、`%wasm-build-alloc-bump-body` の `active_si` を `4096` へ引き上げ。
- **品質ゲート全 PASS**:
  - `make test_wasm_linker_gc_sections_e2e`（6/6、CWE-20/22/125/787 負例含む）
  - `make test_wasm_js_e2e`（4/4）、`make test_wasm_native_e2e`（4/4）、`make test_wasm_via_c_e2e`（5/5）、`make test_wasm_via_c_runtime_e2e`（6/6）
  - `make test_proteus_vm_wasm_e2e`（7/7）、`make test_proteus_compiler_wasm_e2e`（8/8、全 10 スニペット 1:1）、`make test_playground_site_e2e`（4/4）、`verify_pages_site.py`
  - `make test_r7rs_aot`（923/923、`12.89s`）、`make test_r7rs_jit_cng`（923/923×4）、`make test_interp_profiles`
  - `make check_scheme_no_diff`（0 差分）
  - `./bootstrap.sh`（`stage2-modular == stage3-modular`、SHA-256 `d22399d53c1a596aaa81ccb7e699bb6ad128eeb83c53823ca7fc9e2a308883b0`）
  - `verify_public_claims.py --sync && --check`、`make test_fast`、`make test_verify_regression`（73/73）
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`（542 files balanced / 27/27 / 168 `.sld` + 67 `.scm`）、`bash .githooks/pre-commit`
