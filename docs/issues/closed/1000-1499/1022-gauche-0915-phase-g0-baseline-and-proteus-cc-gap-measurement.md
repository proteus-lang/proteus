---
ID: 1022
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-25
---

# [FEAT/ENH] Gauche 0.9.15 Phase G0 ベースライン確立・`proteus-cc` ギャップ実測および Phase G1 統合計画 (ID: 1022)

## 1. 概要 / Summary
Proteus C フロントエンド（`proteus-cc`）を Lua 5.4.7（[DSN-33-44](../designs/DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md)）から、GNU C 拡張・POSIX `pthreads`・Boehm GC・共有ライブラリ・`autoconf` を含む現実のシステムソフトウェア（**Gauche 0.9.15**）コンパイルレベルへ成熟させる。

本 Issue では [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) に基づき、以下を完遂する：
- **Phase G0（完了済）**: `Gauche-0.9.15.tgz` 取得・GCC 最小ベースライン確立（`make -C src check` 51 スイート PASS）・91 TU 初回ギャップ実測・`DSN-33-47` 設計書策定。
- **Phase G1（本 Issue 実装スコープ）**: `CC=proteus-cc ./configure` 互換ドライバ拡張、虚数リテラル（`1.0fi` 等）、`sigsetjmp` / `struct __jmp_buf_tag` 型互換、GNU C 互換（`void*` 加算・`dlsym` 変換）、および最小内蔵ヘッダ 3 本（`stdatomic.h` / `alloca.h` / `sys/stat.h`）の整備。
- **Phase G2〜G5（後続 Issue へ分離）**: `__atomic_*` / `__builtin_alloca` / `_Complex` SysV ABI Lowering、巨大 TU 高速化、Boehm GC 自前コンパイル、`-fPIC`（`GOTPCREL`）・`-shared`（`ext/*.so`）。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-47: Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
  - [DSN-33-44](../designs/DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md), [DSN-33-11](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md), [DSN-33-13](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 関連要件:
  - `REQ-FR-02`（[REQ-01-system_requirements.md](../requirements/REQ-01-system_requirements.md)）
  - `F-02`（[REQ-02-feature_list.md](../requirements/REQ-02-feature_list.md)）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)（Phase G0 新規作成・§5 Issue マトリクス更新済）
- [x] [src/driver/c_driver.scm](../../src/driver/c_driver.scm)（`<c-driver-options>`, `parse-c-driver-args`, `c-driver-build-cpp-context`, `c-compile-translation-unit`, `%c99-compile-file-to-lir-impl`, `c-link-objects`, `c-driver-main`）
- [x] [src/core/c_driver_module_header.scm](../../src/core/c_driver_module_header.scm)（新規 `<c-driver-options>` アクセサおよび `*c99-gnu-extensions*` エクスポート同期）
- [x] [src/peg/grammars/c99.peg](../../src/peg/grammars/c99.peg)・[src/frontends/c99/parser.scm](../../src/frontends/c99/parser.scm)・[src/frontends/c99/generated_c99_parser.scm](../../src/frontends/c99/generated_c99_parser.scm)・[src/frontends/c99/lexer.scm](../../src/frontends/c99/lexer.scm)・[src/frontends/c99/float_ieee754.scm](../../src/frontends/c99/float_ieee754.scm)（虚数リテラル `1.0fi` / `1.0iF` / `1.0if` / `1.0i` / `1.0j` / `1.0li` 等）
- [x] [src/frontends/c99/sema.scm](../../src/frontends/c99/sema.scm)（`%sema-analyze-setjmp-longjmp-call` `struct __jmp_buf_tag *` 互換、GNU モード限定 `void*` バイト演算・関数ポインタ⇄`void*` 暗黙変換）
- [x] [src/backends/x86_64/143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)（`proteus_symtab_sec` での `'cl`/`'e*` djb2 ハッシュ衝突回避：`%x86-reg8-str` 導入、`c-tu` 限定）
- [x] [src/frontends/c99/include/stdatomic.h](../../src/frontends/c99/include/stdatomic.h)（新規）・[src/frontends/c99/include/alloca.h](../../src/frontends/c99/include/alloca.h)（新規）・[src/frontends/c99/include/sys/stat.h](../../src/frontends/c99/include/sys/stat.h)（新規）
- [x] [tests/c99/test_c99_gauche_g1_compat.scm](../../tests/c99/test_c99_gauche_g1_compat.scm)・[tests/c99/test_c99_gauche_g1_compat.sh](../../tests/c99/test_c99_gauche_g1_compat.sh)＆ [mk/test_c99.mk](../../mk/test_c99.mk)・[Makefile](../../Makefile)・[mk/test_compiler.mk](../../mk/test_compiler.mk)
- *(Phase G2〜G5 後続 Issue 対象)*: [src/frontends/c99/c99_lower_abi.scm](../../src/frontends/c99/c99_lower_abi.scm), [src/frontends/c99/c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm), [src/backends/x86_64/140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm), [src/backends/x86_64/144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-78**（OS コマンドインジェクション） | 新設 CLI フラグ（`-include`, `-MF`, `-MT`, `-MQ`, `-iquote`, `-Wl,*`, `-shared`）経由のメタ文字注入 | 全値引数に `c99-assert-safe-arg!` を強制適用し、シェルメタ文字・制御文字を `C99-DRV-002` で Fail-Closed 拒否。ホストリンカ呼び出しは `process-exec` 配列引数渡しを維持 |
| **CWE-22**（出力パストラバーサル） | `-MF <dep-file>` や `-o` による意図しないディレクトリへのファイル書き出し | `diagnostic-safe-output-path?` を適用し、`..` 等を含む危険出力先を拒否 |
| **CWE-400**（循環インクルード・枯渇） | `-include` 強制インクルードによる再帰展開ループ・リソース枯渇 | 既存の `*cpp-max-include-depth*`（64）制限下で処理し、深さ超過を安全拒否 |
| **CWE-704**（型安全境界の緩和） | GNU C 拡張（`void*` 演算・`sigsetjmp` 型互換）による過剰なチェック緩和 | `void*` 演算はバイト幅 1 の加減算のみ許可し、直接デリファレンス（`*vp`）は引き続き `C99-PTR-002` で拒否。`setjmp` / `sigsetjmp` は `long *` および `struct __jmp_buf_tag *` のみ許可し、サイズ不足配列（`< *c99-jmp-buf-size*`）は引き続き `C99-JMP-001` で拒否 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1022-gauche-phase-g0-and-g1-foundation`

### 5.1 Phase G0 実測サマリー（完了）
1. **GCC ベースライン (`build/gauche_gcc_min`)**:
   - `Gauche-0.9.15.tgz`（SHA-256: `3643e27bc7c8822cfd6fb2892db185f658e8e364938bc2ccfcedb239e35af783`）を取得・展開。
   - Linux では `configure.ac` が `--enable-threads=none` を無視し常に `GAUCHE_THREAD_TYPE=pthreads`（`HAVE_STDATOMIC_H=1`）となること、また `--disable-shared` は `libgauche-0.98.so` と `gc` のリンク不整合を起こすことを確認。
   - `--disable-ipv6 --with-tls=no` で `src/gosh`（91 `.o`）をビルドし、`make -C src check` 全 **51 テストスイート PASS**（失敗 0 件）を確認。
2. **`bin/proteus-cc -c` 全 91 TU 初回トライアル（15s タイムアウト）**:
   - デフォルト内蔵ヘッダのみ: **2 PASS / 89 FAIL**（`sys/stat.h` 欠如 88、`alloca.h` 欠如 1）。
   - `musl 1.2.5` ヘッダ併用: **2 PASS / 89 FAIL**（全 89 TU が `musl/include/complex.h:10` の `1.0fi` で `C99-LEX-003`）。
   - `musl` + `complex.h`/`fpu_control.h` 最小シム: **49 PASS (53.8%) / 30 FAIL / 12 TIMEOUT**。
     - 残り 42 TU の内訳: `stdatomic.h` 欠如 (13)、`TIMEOUT >15s` (12: `char.c`, `libdict.c` 等)、`sigsetjmp`/`siglongjmp` `jmp_buf` 型不一致 (8)、`_Complex` `crealf`/比較 (3)、`void*` 演算 (2)、`__builtin_alloca` (1)、関数ポインタ → `void*` 初期化 (1)、`SCM_FOR_EACH` マクロ引数 (1)、配列サイズ定数式 (1)。

### 5.2 Phase G1 ステップバイステップ実装計画
1. **Step G1-1: `src/driver/c_driver.scm` `autoconf` / `./configure` 互換拡張**
   - `<c-driver-options>` に `force-includes`, `iquote-dirs`, `dep-file`, `dep-target`, `shared?`, `pthread?` フィールドを追加。
   - `parse-c-driver-args` に以下を追加（全値引数に `c99-assert-safe-arg!` 適用）：
     - `--version` / `-dumpversion` / `-dumpmachine` / `-V` / 入力なし `-v`（GCC 互換バージョン文字列を出力し終了コード 0）
     - `-x c` / `-x none`（非 C 言語は `C99-DRV-002`）、`-E -o <file>` 併用、`-` 標準入力
     - `-include <file>` / `-iquote <dir>`（`preprocessor.scm` へ配線）
     - `-M` / `-MM` / `-MD` / `-MMD` / `-MP` / `-MF <file>` / `-MT <t>` / `-MQ <t>`（`-MF` 指定時は `diagnostic-safe-output-path?` 検証後に最小 `.d` ファイルを出力）
     - `-pthread`（`-D_REENTRANT` ＋ リンク時 `-lpthread`）、`-shared`（ホストリンカへ `-shared` 転送）
     - `-Os` / `-Ofast` / `-Og`、`-fvisibility=*`、既知安全 `-f*`、未知 `-W*` の無害受理
2. **Step G1-2: `src/frontends/c99/lexer.scm` 虚数リテラル対応**
   - `%c-scan-raw-token` / `%c-decode-float-literal` の浮動小数点サフィックス解析を拡張し、`i`/`I`/`j`/`J` と `f`/`F`/`l`/`L` の組合せ（`1.0fi`, `1.0iF`, `1.0if`, `1.0i`, `1.0li` 等）を受理（`C99-LEX-003` 解消）。
3. **Step G1-3: `src/frontends/c99/sema.scm` `sigsetjmp` & GNU C 互換 3 点**
   - `%sema-analyze-setjmp-longjmp-call`（L1148-1199）で `struct __jmp_buf_tag *` を受理し（サイズ不足配列 `< *c99-jmp-buf-size*` の拒否は維持）、`C99-JMP-001`（8 TU）を解消。
   - `void*` バイト単位加減算・ポインタ減算（L1280, L1346, L1353, L1365, L1470, L1777）を GNU C 互換として許可（`*vp` デリファレンスは引き続き `C99-PTR-002` で拒否）。
   - 関数ポインタ⇄`void*` 暗黙変換（L1501, L1530, L1739）を POSIX `dlsym` 互換として許可。
4. **Step G1-4: 最小内蔵ヘッダ 3 本追加（`src/frontends/c99/include/`）**
   - `stdatomic.h`、`alloca.h`、`sys/stat.h` を追加し、`preprocessor.scm` の組み込みインクルードパスから解決可能にする。
5. **Step G1-5: テスト＆後続 Issue 起票**
   - `tests/c99/test_c99_gauche_g1_compat.scm` / `.sh` を新規追加し、`mk/test_c99.mk` へ編入（`configure` 互換 CLI・CWE-78/22 負例・虚数リテラル・`sigsetjmp`・`void*` 演算・`dlsym`・新規 3 ヘッダを検証）。
   - Phase G2〜G5（G2: Atomics/alloca/`_Complex` ABI/巨大 TU 高速化、G3: 51 スイート＆クロスブートストラップ、G4: Boehm GC、G5: `GOTPCREL`/`-shared`）の後続 Issue を起票し、`DSN-33-47` §5 マトリクスと同期。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `Gauche-0.9.15.tgz` の取得・SHA-256 検証・展開、および GCC 最小ベースライン（`make -C src check` 51 スイート PASS）の確立
- [x] `bin/proteus-cc -c` による Gauche `src/` 全 91 TU のギャップ定量計測
- [x] [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) 設計書の策定と 4 大技術領域（`-fPIC`/`-shared`、Boehm GC、`_Complex`/SysV ABI/GNU C、`configure` 互換）の設計確定
- [x] `src/driver/c_driver.scm` が `--version` / `-dumpversion` / `-dumpmachine` / 入力なし `-v` / `-pthread` / `-shared` / `-M*` / `-include` / `-iquote` / `-x c` / `-` stdin / `-E -o` / `-Os` / 未知 `-W*` を受理し、CWE-78（シェルメタ文字）および CWE-22（`-MF` 危険パス）負例テストを Fail-Closed 拒否すること
- [x] `lexer.scm` / `parser.scm` / `float_ieee754.scm` / `sema.scm` / 内蔵ヘッダ 3 本（`stdatomic.h` / `alloca.h` / `sys/stat.h`）が `make test_c99_gauche_g1_compat`（Scheme `51/51`・CLI E2E `26/26`）および `make test_c99_stdlib_headers` で 100% PASS すること
- [x] C99 回帰スイート（`peg_grammar` `20/20`、`lexer` `75/75`、`pointers_and_escape` `39/39`、`funcptr_and_switch_cfg` `28/28`、`lua_idioms` `20/20`、`setjmp_longjmp` `23/23`、`floating_point` `100/100` + `17/17`、`gnu_ext` `22/22` + ネイティブ 2/2）が全件 PASS すること
- [x] `make test_c`（`143/143`）、`make test_proteus_cc_native`（全 33 Lua TU SHA-256 完全一致・公式 Lua 5.4.7 PASS・`11.21x`/`8.28x` 高速化）、`make verify_zero_gauche`、`make lint_sexpr`（`661/661`）、`make test_lint_sexpr`（`27/27`）、`make check_scheme_no_diff`（0 diff）、`./bootstrap.sh`（全 14 モジュール＋`stage2-modular == stage3-modular` SHA-256 `7c7450a790e56ac46745a438fb15cf3a0b6c1ced4ec5efa02a855bdc65ff4f09`）が PASS すること
- [x] Phase G2〜G5 の個別後続 Issue（`1241`〜`1244`）が起票され、`DSN-33-47` §5 マトリクスが更新されていること
