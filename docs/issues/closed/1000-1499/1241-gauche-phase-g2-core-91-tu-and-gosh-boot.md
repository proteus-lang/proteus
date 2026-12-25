---
ID: 1241
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-25
---

# [FEAT/ENH] Gauche 0.9.15 Phase G2: コア 91 TU 全コンパイル（Atomics・alloca・`_Complex` ABI・巨大 TU 高速化）および `src/gosh` 起動 (ID: 1241)

## 1. 概要 / Summary
[DSN-33-47](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G2 として、Phase G1（[Issue 1022](1022-gauche-0915-phase-g0-baseline-and-proteus-cc-gap-measurement.md)）で解消した `configure` 互換・虚数リテラル・`sigsetjmp`・GNU C 互換・最小内蔵ヘッダ基盤を土台に、Gauche 0.9.15 コア `src/` 全 91 TU の完全コンパイル（FAIL 0 / TIMEOUT 0）および外部 `libgc` リンクによる最小 `src/gosh` 起動を達成する。

Phase G0 実測（`musl` + 最小シム併用時 49 PASS / 30 FAIL / 12 TIMEOUT）で確認された残存ギャップは以下の通り：
- **`<stdatomic.h>` / `__atomic_*`（13 TU）**: 実命令（`lock cmpxchg` / `lock xadd` / `xchg` / `mfence`）への Lowering 未実装（Phase G1 では最小宣言・非アトミック暫定定義のみ）
- **巨大 TU タイムアウト（12 TU、`>15s`）**: `char.c`、`libdict.c`、`compile.c` 等のコンパイル時間超過
- **`_Complex` 型・SysV AMD64 ABI（3 TU）**: `crealf` / `cimagf` / 複素数比較 / 16B ペア受け渡し未実装
- **`__builtin_alloca`（1 TU）**: `bignum.c` の動的スタック割当（16B アラインメント・`rbp` フレームポインタ併用）未実装
- **マクロ引数終端誤認（1 TU）**: `liblist.c` `SCM_FOR_EACH` での `C99-CPP-005`
- **配列サイズ定数式評価（1 TU）**: `string.c` での `C99-SEMA-005`

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-47: Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
  - [DSN-33-11](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 関連要件:
  - `REQ-FR-02`（[REQ-01-system_requirements.md](../../../requirements/REQ-01-system_requirements.md)）
  - `F-02`（[REQ-02-feature_list.md](../../../requirements/REQ-02-feature_list.md)）
- 前提 Issue: [1022](1022-gauche-0915-phase-g0-baseline-and-proteus-cc-gap-measurement.md)
- 後続 Issue: [1242](../../1242-gauche-phase-g3-core-check-and-cross-bootstrap-ddc.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/peg/grammars/c99.peg](../../../../src/peg/grammars/c99.peg)・[src/frontends/c99/parser.scm](../../../../src/frontends/c99/parser.scm)・[src/frontends/c99/generated_c99_parser.scm](../../../../src/frontends/c99/generated_c99_parser.scm)（`_Atomic` 型修飾子・必要に応じた `_Complex` 構文受理）
- [x] [src/frontends/c99/preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm)（`%cpp-collect-macro-args`、`*c99-builtin-stdatomic-h*`、`*c99-builtin-alloca-h*` の二重同期）
- [x] [src/frontends/c99/c_lang.scm](../../../../src/frontends/c99/c_lang.scm)・[src/frontends/c99/type_layout.scm](../../../../src/frontends/c99/type_layout.scm)（`c99-sysv-type-abi-class`、`c99-plan-sysv-abi`）
- [x] [src/frontends/c99/sema.scm](../../../../src/frontends/c99/sema.scm)（`c99-resolve-declarator-type`、`c99-eval-const-int-expr`、`_Atomic`、`_Complex`、`__atomic_*`、`__builtin_alloca`）
- [x] [src/frontends/c99/c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)・[src/frontends/c99/c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm)・[src/frontends/c99/lower_to_lir.scm](../../../../src/frontends/c99/lower_to_lir.scm)
- [x] [src/lir/lir_lang.scm](../../../../src/lir/lir_lang.scm)・[src/lir/lir_verifier.scm](../../../../src/lir/lir_verifier.scm)
- [x] [src/backends/x86_64/140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)・[src/backends/x86_64/140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)・[src/backends/c/160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)・[src/vm/lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)
- [x] [lib/core/c_runtime_builtins.scm](../../../../lib/core/c_runtime_builtins.scm)（`__sigsetjmp` を `*c99-setjmp-fn-names*` に登録）
- [x] [src/frontends/c99/include/stdatomic.h](../../../../src/frontends/c99/include/stdatomic.h)・[src/frontends/c99/include/alloca.h](../../../../src/frontends/c99/include/alloca.h)（`preprocessor.scm` 内のインライン定義と同時同期）
- [x] [mk/test_c99.mk](../../../../mk/test_c99.mk)・[mk/test_compiler.mk](../../../../mk/test_compiler.mk)・[Makefile](../../../../Makefile)
- [x] 新規テスト: [tests/c99/test_c99_gauche_g2_features.scm](../../../../tests/c99/test_c99_gauche_g2_features.scm)、[tests/c99/test_c99_gauche_g2_features.sh](../../../../tests/c99/test_c99_gauche_g2_features.sh)

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-362 / CWE-667**（競合状態・アトミック性違反） | `<stdatomic.h>` / `__atomic_*` が非アトミックな通常 load/store のまま残るとマルチスレッド `pthreads` 環境でデータ競合・ロック破壊が発生する | `c-tu` 限定で実命令（`lock cmpxchg` / `lock xadd` / `xchg` / `mfence`）へ Lowering し、非アトミック暫定定義へのサイレントフォールバックを廃止する |
| **CWE-770 / CWE-787**（`__builtin_alloca` スタック不整合・境界破壊） | 動的スタック割当で 16B アラインメントが崩れる、またはエピローグで `rsp` 復元漏れが発生すると ABI 違反・スタック破壊を起こす | 割当サイズを `(size + 15) & ~15` で 16B 切り上げし、`alloca` 使用関数では `rbp` フレームポインタを強制有効化・エピローグで `mov rsp, rbp` 復元を行う。符号なしサイズ扱いと極端なサイズチェックを維持する |
| **CWE-704**（`_Complex` SysV AMD64 ABI 不一致） | `float _Complex`（8B）や `double _Complex`（16B）を整数レジスタや誤った `sret` で受け渡すと GCC 製 `libm` / 外部ライブラリ呼出で値破損が発生する | `c99-sysv-type-abi-class` / `c99-plan-sysv-abi` で `float _Complex` を 1 本 `SSE` パック、`double _Complex` を 2 本 `SSE`（`xmm0`/`xmm1`）に分類し、GCC クロス ABI テストで実機一致検証する |
| **CWE-400**（アルゴリズム計算量・コンパイル時間枯渇） | `char.c` / `libdict.c` / `compile.c` 等の巨大 TU が $O(N^2)$ ループによりタイムアウト・過大メモリ消費を引き起こす | `bin/proteus-cc --profile-phases --profile-asm-parse` で実測し、ハッシュ表化・ストリーミング出力で $O(N)$ 化し、bounded な時間・メモリで完了させる |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1241-gauche-phase-g2-core-91-tu-and-gosh-boot`

1. **Step G2-1: プリプロセッサ・Sema 残存エラー修正＆`_Atomic` 修飾子受理**
   - `src/frontends/c99/preprocessor.scm` の `%cpp-collect-macro-args` を修正し、`liblist.c` `SCM_FOR_EACH` のような改行・ネスト括弧を含む関数形式マクロ呼び出し（`C99-CPP-005`）を正しく回収する。
   - `src/frontends/c99/sema.scm` の `c99-resolve-declarator-type` / `c99-eval-const-int-expr` を調査・修正し、`string.c` の定数式配列サイズ評価（`C99-SEMA-005`）を解消する。
   - `src/peg/grammars/c99.peg` / `src/frontends/c99/parser.scm` / `src/frontends/c99/sema.scm` に `_Atomic` 型修飾子受理を追加し、`make generate_c99_parser` で `src/frontends/c99/generated_c99_parser.scm` を再生成する。

2. **Step G2-2: C11 / GCC Atomics の実命令 Lowering（`c-tu` 限定）**
   - 対象組み込み: `__atomic_load_n`, `__atomic_store_n`, `__atomic_exchange_n`, `__atomic_compare_exchange_n`, `__atomic_fetch_{add,sub,or,and,xor}`, `__atomic_thread_fence`, `atomic_flag_*`（1/2/4/8B 整数・ポインタ幅対応）。
   - `sema.scm` → `c99_lower_mir.scm` → `lir_lang.scm` / `lir_verifier.scm` → `140a_x86_isel.scm` にアトミック LIR オペレーションを追加する（既存の `144a_x86_assembler.scm` の `mfence` / `xchg` / `xadd` / `cmpxchg` エンコーダを再利用）。
   - すべてのバックエンド変更を `c-tu` モードに厳密限定し、`make check_scheme_no_diff` 0 diff を維持する。
   - **二重同期注意**: `src/frontends/c99/include/stdatomic.h` と `src/frontends/c99/preprocessor.scm` 内の `*c99-builtin-stdatomic-h*` を必ず同時に更新する。

3. **Step G2-3: `__builtin_alloca` / `alloca` 動的スタック割当（`c-tu` 限定）**
   - `sema.scm` / `c99_lower_mir.scm` で `__builtin_alloca` / `alloca` を専用 LIR 命令へ Lowering する。
   - `c99_lower_abi.scm` で `alloca` 使用関数にフレームポインタ必須フラグを設定し、`140a_x86_isel.scm` で 16B 切り上げ `sub rsp` とエピローグ `mov rsp, rbp` 復元を生成する。
   - **二重同期注意**: `src/frontends/c99/include/alloca.h` と `src/frontends/c99/preprocessor.scm` 内の `*c99-builtin-alloca-h*` を必ず同時に更新する。

4. **Step G2-4: `_Complex` 型・演算・SysV AMD64 ABI Lowering**
   - `c_lang.scm` / `type_layout.scm` / `sema.scm` に `float _Complex`（8B）および `double _Complex`（16B）型表現を追加する。
   - `c99_lower_mir.scm` で加減乗除（`+`/`-`/`*`/`/`）・等価比較（`==`/`!=`）・実数→複素数暗黙昇格・`creal`/`cimag`/`crealf`/`cimagf` ビルトインを Lowering する。
   - `type_layout.scm` の `c99-sysv-type-abi-class` / `c99-plan-sysv-abi` と `c99_lower_abi.scm` を拡張し、`float _Complex` は `SSE` 1 レジスタパック、`double _Complex` は `SSE` 2 レジスタ（`xmm0`/`xmm1`）で受け渡し・返却する。

5. **Step G2-5: 巨大 TU コンパイル性能最適化**
   - タイムアウトした 12 TU（`char.c`, `libdict.c`, `compile.c` 等）に `bin/proteus-cc --profile-phases --profile-asm-parse` を実行し、フェーズ別時間（Lexer / CPP / Parser / Sema / Lower / RegAlloc / Emit / Asm）を計測する。
   - 支配的な $O(N^2)$ ボトルネック（巨大配列初期化子・シンボル/環境探索・リスト連結等）をハッシュ表化・ストリーミング出力で $O(N)$ 化する。

6. **Step G2-6: 全 91 TU ビルド・`src/gosh` 初回起動・回帰テスト登録**
   - `Gauche-0.9.15` のコア `src/` 全 91 TU を `bin/proteus-cc -c` でコンパイルし、`ar rcs libgauche-static.a` でアーカイブした上で、GCC ビルド済み外部 `libgc` + `-lpthread -lm -ldl` とリンクして `src/gosh` を生成する。
   - `./src/gosh -ftest -E '(print (+ 1 2))'` のほか、クロージャ・多倍長整数・複素数・`call/cc`・スレッド最小スモークを確認する。
   - `tests/c99/test_c99_gauche_g2_features.scm` / `.sh` を追加し、`mk/test_c99.mk` および `Makefile` に `test_c99_gauche_g2_features` ターゲットを登録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Gauche 0.9.15 コア `src/` 全 91 TU が `bin/proteus-cc -c` で **91/91 PASS（FAIL 0 / TIMEOUT 0）** すること
- [x] 外部 `libgc` リンク版 `src/gosh` が `./src/gosh -ftest -E '(print (+ 1 2))'`（Gauche CLI 仕様準拠: `-e '(print (+ 1 2))' -E 'exit 0'`）で `3` を出力し、クロージャ・bignum・`_Complex`・`call/cc`・`pthreads` スモークチェックがすべて PASS すること
- [x] `make test_c99_gauche_g2_features`（Atomics 実命令・`alloca` アラインメント/`rbp` 復元・`_Complex` SysV ABI 対 GCC 比較・複数行マクロ・定数式配列サイズ・`__sigsetjmp`/`siglongjmp`）が 100% PASS すること
- [x] 既存 C99 回帰スイート（`test_c99_gauche_g1_compat`、`test_c99_floating_point`、`test_sse2_xmm_abi`、`test_c99_setjmp_longjmp`、`test_c99_gnu_ext`、`test_proteus_cc_native`）が全件 PASS すること
- [x] `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make test_c99_generated_parser_freshness`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が全件 PASS すること

---

## 7. 検証結果サマリー / Empirical Verification Results

### 7.1 Gauche 0.9.15 コア `src/` 全 91 TU コンパイル結果
- **91 / 91 PASS（FAIL 0 / TIMEOUT 0）** — `build/gauche_proteus_g2/src/*.o`（85 `libgauche_OBJECTS` + `main.o` = 86 コア `.o` + 5 スタンドアロン `gauche-config.o`, `test-extra.o`, `libextra.o`, `test-vmstack.o`, `test-arith.o`）。
- 巨大 TU・主要 TU 実測:
  - `compile.c`（9.4 MB, 166,817 行）: `%lir-rewrite-abstract-tree` を `cdr` 末尾再帰化し、デフォルト `ulimit -s 8192` で **`41.61s` / `5.7 MB` `.o` / RC=0**。
  - `vm.c`（`-Ddispatch_table=vminsn_offsets` 併用）: `4.18s` / RC=0。
  - `number.c`: `4.26s`, `libnum.c`: `4.48s`, `libvec.c`: `3.22s`, `port.c`: `2.23s`, `regexp.c`: `1.89s`, `write.c`: `1.81s`, `read.c`: `1.67s`。
  - スタンドアロン 5 TU: `gauche-config.c` `2.84s`, `test-extra.c` `1.21s`, `libextra.c` `2.17s`, `test-vmstack.c` `1.14s`, `test-arith.c` `3.38s`。

### 7.2 `gosh-proteus` 初回起動・スモーク検証（100% `proteus-cc` コア `.o` + 外部 `libgc_pic.a`）
- リンク: `cc -rdynamic main.o libgauche-static.a libgc_pic.a -lcrypt -lrt -lm -lpthread -ldl -o build/gauche_gcc_min/src/gosh-proteus`（14 MB、未定義/重複シンボル 0）。
- 発見・修正した実機不具合:
  1. glibc `<setjmp.h>` の `sigsetjmp` マクロが `__sigsetjmp` に展開される一方 `siglongjmp` が `__proteus_longjmp` に Lowering され、`PTR_MANGLE` 不一致で終了時 SIGSEGV が発生 → `lib/core/c_runtime_builtins.scm` の `*c99-setjmp-fn-names*` に `__sigsetjmp` を追加し、14 TU を再コンパイル（`U __sigsetjmp` 0 件確認）。
  2. `%c99-lower-lvalue-has-addr?`（`src/frontends/c99/c99_lower_mir.scm`）が `c-unop` のうち `'deref` 以外（`_Complex` の `~a` / `-a` / `+a`）も lvalue 扱いしていた不具合を修正。
- 6/6 スモークテスト（GCC `gosh` とバイト完全一致・全件 `RC=0`）:
  - `arith`: `3`
  - `closure`: `42`
  - `bignum`（`(expt 2 200)`）: `1606938044258990275541962092341162602522202993782792835301376`
  - `complex`: `4.0+6.0i`, `-5.0+10.0i`, `5.0`
  - `call/cc`: `42`
  - `pthreads`（`gauche.threads`）: `42`

### 7.3 回帰テスト・品質ゲート結果
- `make test_c99_gauche_g2_features`: **12/12 Scheme + 7/7 Native E2E PASS**（`mfence` / `xchg` / `lock xadd` / `lock cmpxchg`、`pthread` 4 スレッド競合 80,000 回、`alloca`/VLA 16B アラインメント・>6 引数・`rbp` 保存、`_Complex` SysV AMD64 対 GCC 双方向クロス ABI リンク）。
- 既存 C99 回帰: `test_c99_gauche_g1_compat`（51/51 + 26/26 E2E）、`test_c99_floating_point`（100/100 + 17/17）、`test_sse2_xmm_abi`（48/48 + 9/9）、`test_c99_setjmp_longjmp`（ALL PASS）、`test_c99_gnu_ext`（22/22 + 2 native binaries）、`test_proteus_cc_native`（ALL PASS、Lua 5.4.7 33 TU `all.lua` 26 モジュール 1.00× GCC・ビルド `8.614s` vs `137.299s` = 15.94×、`FUZZ_COUNT=500` 19.18×）。
- 品質ゲート: `make verify_zero_gauche` PASS、`make lint_sexpr`（669 ファイル）PASS、`make test_lint_sexpr`（27/27）PASS、`make test_r7rs_traceability`（196 `.sld`, 86 `.scm`）PASS（`develop` 既存の `lib/core/wasm_stdlib_shims.scm` R7RS コメント欠落 1 行を併せて補修）、`make test_c99_generated_parser_freshness` PASS、`make check_scheme_no_diff`（0 diff vs `ed4d965`）PASS、`./bootstrap.sh`（全 14 モジュール + `proteus_kernel_stdlib.{s,o}` + 最終 ELF `stage2-modular == stage3-modular` SHA-256: `bff1da1f96b4a15e0daac77c12723e85e17c762ab7d91572020087374ab0e555`）PASS、`make -j4 jit cng vm` PASS、`make test_fast` PASS、`make test_verify_regression`（73/73）PASS、`bash .githooks/pre-commit` PASS。
