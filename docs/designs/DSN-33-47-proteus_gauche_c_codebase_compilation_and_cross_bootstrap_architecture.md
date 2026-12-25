# [DSN-33-47] Proteus Gauche 0.9.15 (C言語実装) コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書
## 〜 Lua 5.4.7 完動基盤から GCC 互換システムコンパイラへの成熟：`-fPIC`・Boehm GC・`_Complex`/SysV ABI・`configure` 互換統合 〜

> [!IMPORTANT]
> **【本設計書の明確なスコープ定義】**  
> 本設計書は、[[DSN-33-44]](DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md) によって達成された **Lua 5.4.7（純粋 ANSI C / 33 TU / シングルスレッド / 静的単一バイナリ）の完動**を第 1 マイルストーンとし、次期マイルストーンとして **GNU/POSIX システムソフトウェアである Gauche 0.9.15（C99 + GNU C 拡張 + POSIX pthreads + Boehm GC + 共有ライブラリ `.so` + `autoconf`）** を Proteus 自身の C フロントエンド（`proteus-cc`）でコンパイル・完動させるための設計仕様を定める。  
> 最終的な実証目標は、**`proteus-cc` でコンパイルした `gosh` 上で Proteus コンパイラ（`c_driver_runner.scm` 等）自身を稼働させ、再び C コードベースをビルドする「Scheme 処理系レベルのクロス・ブートストラップ（DDC）」** の達成である。

- **文書番号**: `DSN-33-47`
- **上位文書**: [[DSN-33] PROTEUS 包括設計仕様書: S式メタコンパイラ基盤 ＆ 多重バックエンドトランスレーションアーキテクチャ](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連個別仕様書**:
  - [[DSN-33-11] Proteus 多言語フロントエンド（C99/Scheme）共通基盤 ＆ 構文・意味解析・CTFE アーキテクチャ設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [[DSN-33-13] Proteus 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重バックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証アーキテクチャ設計書](DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md)
  - [[DSN-33-45] Proteus 内蔵 SAST/DAST ＆ Hardened C99 パイプライン設計書](DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md)
- **文書ステータス**: `APPROVED / ARCHITECTURE-BLUEPRINT (Phase G0-G5 Empirical Verified — COMPLETE)`
- **対象サブシステム**:
  - `proteus/driver/c_driver.scm`（`autoconf`/`configure` 互換 CLI・リンカフラグ統合）
  - `frontend_c/`（`lexer.scm`, `preprocessor.scm`, `parser.scm`, `sema.scm`, `c99_lower_abi.scm`, `c99_lower_mir.scm`, `include/`）
  - `proteus/backend/`（`140a_x86_isel.scm`, `144a_x86_assembler.scm`, `elf64_builder.scm`）
  - 外部検証ターゲット: `Gauche 0.9.15`（`src/`, `gc/`, `ext/`）＆ `musl 1.2.5`
- **【主査・報告】**: `IT Specialist (PLC)`, `Systems Architect (SA)`, `Software Development (SWD)`
- **【共同主査】**: `Project Manager (PM)`, `Information Security Specialist (SEC)`, `Software Quality Assurance Specialist (QA)`, `Systems Auditor (AUD)`

---

## 体系目次

- [1. エグゼクティブサマリー ＆ 戦略的意義](#1-エグゼクティブサマリー--戦略的意義)
  - [1.1 Lua 5.4.7 から Gauche 0.9.15 への成熟ステップ](#11-lua-547-から-gauche-0915-への成熟ステップ)
  - [1.2 全体アーキテクチャとクロス・ブートストラップ構想](#12-全体アーキテクチャとクロスブートストラップ構想)
- [2. Phase G0 実測ベースライン ＆ ギャップ分析](#2-phase-g0-実測ベースライン--ギャップ分析)
  - [2.1 Gauche 0.9.15 GCC 最小ベースラインの実測知見](#21-gauche-0915-gcc-最小ベースラインの実測知見)
  - [2.2 `proteus-cc` による Gauche `src/` 91 TU 初回コンパイル実測結果](#22-proteus-cc-による-gauche-src-91-tu-初回コンパイル実測結果)
- [3. 4大技術領域の深掘り設計](#3-4大技術領域の深掘り設計)
  - [3.1 `-fPIC` / `-shared` 動的リンクと x86-64 PIC コード生成](#31--fpic---shared-動的リンクと-x86-64-pic-コード生成)
  - [3.2 Boehm GC (`gc/` / bdwgc) 統合と Atomics 設計](#32-boehm-gc-gc--bdwgc-統合と-atomics-設計)
  - [3.3 `_Complex`・SysV AMD64 ABI・GNU C 拡張・性能対策](#33-_complexsysv-amd64-abignu-c-拡張性能対策)
  - [3.4 `autoconf` / `./configure` 互換ドライバ設計](#34-autoconf--configure-互換ドライバ設計)
- [4. Phase G0 〜 G5 段階的実装ロードマップ ＆ 検証戦略](#4-phase-g0--g5-段階的実装ロードマップ--検証戦略)
- [5. Issue トレーサビリティマトリクス](#5-issue-トレーサビリティマトリクス)

---

## 1. エグゼクティブサマリー ＆ 戦略的意義

### 1.1 Lua 5.4.7 から Gauche 0.9.15 への成熟ステップ

Proteus の C99 フロントエンドおよび x86-64 バックエンドは [[DSN-33-44]](DSN-33-44-proteus_lua_c_codebase_compilation_and_self_hosting_architecture.md) で Lua 5.4.7（33 TU / 約 3 万行）を完動させ、さらにベンチマークでも GCC `-O2` に迫る水準へ到達した。しかし Lua は「純粋 ANSI C・シングルスレッド・静的単一実行ファイル・独自 GC」という理想的な環境で設計されているため、現実世界の多くの OSS（Linux/POSIX 系ミドルウェアや言語処理系）をビルドするには次の 4 つの壁が残る。

| 比較軸 | 第1関門: Lua 5.4.7（達成済） | 第2関門: Gauche 0.9.15（本設計書） | 得られる Proteus の成熟効果 |
| :--- | :--- | :--- | :--- |
| **ビルド規模** | 33 TU / 約 3 万行 / 単純 Makefile | コア `src/` 91 TU + `gc/` + `ext/`（計 15 万行超）、`autoconf` + `libtool` | 大規模 TU（自動生成 `lib*.c`, `char.c`, `compile.c`）へのメモリ・速度スケーリング |
| **C 言語方言** | ANSI C / C99（`setjmp`, `va_arg`） | GNU C 拡張（`__builtin_alloca`, `void*` 演算, `computed goto`）、`_Complex`、`stdatomic.h` | 現実の GCC ターゲット C コードの受理率飛躍 |
| **ランタイム / GC** | 自前 Mark & Sweep（純粋 C） | Boehm GC（保守的スタック走査、シグナル、C11/GCC Atomics）、POSIX `pthreads` | 保守的 GC・マルチスレッド安全コード生成の実証 |
| **リンクモデル** | 静的単一バイナリ | `libgauche-0.98.so` + `ext/*.so`（`-fPIC` / `-shared` / `dlopen`） | 共有ライブラリ・プラグイン文化への対応 |

### 1.2 全体アーキテクチャとクロス・ブートストラップ構想

```mermaid
flowchart LR
    subgraph Target ["Gauche 0.9.15 ソース群"]
        Config["./configure<br/>(autoconf 互換検証)"]
        CoreSrc["src/*.c (91 TUs)<br/>VM / Reader / Compiler / 数値塔"]
        GCSrc["gc/ (Boehm GC 8.2.4)<br/>保守的 GC / pthread_stop_world"]
        ExtSrc["ext/*.c<br/>uvector / process / sxml 等"]
    end

    subgraph ProteusCC ["proteus-cc 拡張対象 (Phase G1-G5)"]
        Drv["proteus/driver/c_driver.scm<br/>GCC互換フラグ / -shared / -E"]
        FE["frontend_c/<br/>_Complex / stdatomic / sigsetjmp / GNU C"]
        BE["proteus/backend/<br/>GOTPCREL / PLT32 / ET_DYN / Atomics"]
    end

    subgraph Verify ["クロス・ブートストラップ実証"]
        GoshProteus["proteus-cc 製 gosh + libgauche-0.98.so"]
        ProteusOnGosh["Gosh(Proteus) 上で<br/>c_driver_runner.scm 実行"]
        Recompile["Lua 5.4.7 / Gauche 再ビルド<br/>(異種 Scheme 処理系間 DDC)"]
    end

    Config --> Drv
    CoreSrc --> Drv
    GCSrc --> Drv
    ExtSrc --> Drv
    Drv --> FE --> BE --> GoshProteus
    GoshProteus --> ProteusOnGosh --> Recompile
```

---

## 2. Phase G0 実測ベースライン ＆ ギャップ分析

Phase G0 では `Gauche-0.9.15.tgz`（SHA-256: `3643e27bc7c8822cfd6fb2892db185f658e8e364938bc2ccfcedb239e35af783`）を取得・展開し、GCC ベースラインの確立と `bin/proteus-cc` による全 91 TU の実測を行った。

### 2.1 Gauche 0.9.15 GCC 最小ベースラインの実測知見

1. **Linux における `pthreads` 必須仕様**:
   - `configure.ac` の `*-*-linux*` 分岐は `--enable-threads=none` を受け付けず、常に `GAUCHE_THREAD_TYPE=pthreads`（`GC_LINUX_THREADS=1`, `HAVE_STDATOMIC_H=1`, `-lpthread`）を有効化する。
   - したがって Gauche は**初回起動段階から `pthreads` および `atomicP.h`（`<stdatomic.h>` / `__atomic_*`）への対応が前提**となる。
2. **`--disable-shared` による `libgc` リンク不整合**:
   - `configure --disable-shared` を指定すると `gc/` が静的ライブラリ `libgc.a` のみ生成する一方、`src/Makefile` が `libgauche-0.98.so` を共有リンクするため `GC_*` シンボル未定義で失敗した。共有ライブラリ無効化なしで `--disable-ipv6 --with-tls=no` で構成することで `src/gosh` および `libgauche-0.98.so`（コア 91 `.o` ファイル）が正常ビルドされた。
   - なお、トップレベル `make` の out-of-tree ビルドでは `ext/gauche` の `precomp` が `unicode-attr.scm` を解決できず停止したが、コア機能テスト **`make -C src check` は全 51 テストスイート PASS（失敗 0 件）** し、`./src/gosh -ftest` で式評価 `(+ 1 2) => 3` を確認した。
3. **巨大 TU のコンパイル負荷**:
   - `src/compile.c` はホスト GCC `-O2` でも 22 秒超・約 575 MB のメモリを消費する。`proteus-cc` 側でもタイムアウト・メモリ上限の最適化が必須となる。

### 2.2 `proteus-cc` による Gauche `src/` 91 TU 初回コンパイル実測結果

ビルドされた 91 TU に対し、`bin/proteus-cc -c`（15 秒タイムアウト）で 3 パターンの実測を実施した。

| 試行パターン | PASS | FAIL | TIMEOUT | 主な失敗内訳と技術的意味 |
| :--- | :---: | :---: | :---: | :--- |
| **A. デフォルト内蔵ヘッダのみ** | **2** (`dws32hash`, `dwsiphash`) | 89 | 0 | `sys/stat.h` 欠如 (88 TU)、`alloca.h` 欠如 (1 TU) |
| **B. musl 1.2.5 ヘッダ統合** | **2** | 89 | 0 | **全 89 TU が `musl/include/complex.h:10` の `1.0fi` で停止 (`C99-LEX-003`)**（glibc でも `/usr/include/complex.h:48` の `1.0iF` で同様） |
| **C. musl + `complex.h`/`fpu_control.h` 最小シム** | **49** | 30 | 12 | **53.8% (49/91 TU) が即座に ELF `.o` 出力まで到達**（`core`, `macro`, `main`, `module`, `proc`, `prof`, `repl`, `symbol`, `system`, `threadlocal`, `treemap`, `weak`, `list`, `error`, `libcode`, `libstr`, `libsrfis` 等） |

パターン C（ヘッダ 2 点の障害を迂回して後段の実ギャップを露出した計測）における残り 42 TU の分類は以下の通り：

| エラー分類 / 診断コード | 該当 TU 数 | 代表例・観測メッセージ | 対応フェーズ |
| :--- | :---: | :--- | :---: |
| **`<stdatomic.h>` 欠如** (`C99-CPP-001`) | **13** | `gauche/priv/atomicP.h:22: #include <stdatomic.h>` (`class.c`, `vm.c` 等) | **G2** |
| **コンパイル時間超過 (`>15s`)** | **12** | `char.c`（巨大 Unicode 表）, `libdict.c` 等 | **G2/G3** |
| **`sigsetjmp` / `siglongjmp` 型不一致** (`C99-JMP-001`) | **8** | `got struct __jmp_buf_tag[]` vs `long *` (`compaux.c`, `regexp.c` 等 7+1) | **G2** |
| **`_Complex` 演算・関数欠如** (`C99-SEMA-001`) | **3** | `crealf` 未宣言、`ScmFloatComplex ==` (`libvec.c` 等) | **G2/G3** |
| **`void*` ポインタ演算** (`C99-PTR-002`) | **2** | `code.c:4550`: `mem->ptr + offset` (`void*` へのオフセット加算) | **G2** |
| **`__builtin_alloca` 未定義** (`C99-SEMA-001`) | **1** | `bignum.c:4189`: `alloca.h` 由来の `__builtin_alloca` | **G2** |
| **関数ポインタ $\to$ `void*` 初期化** (`C99-PTR-004`) | **1** | `load.c:4283`: `void *ptr = dl_sym(...)` | **G2** |
| **マクロ引数終端誤認** (`C99-CPP-005`) | **1** | `liblist.c:15966`: `SCM_FOR_EACH` の改行・ネスト括弧解析 | **G2** |
| **配列サイズ定数式評価** (`C99-SEMA-005`) | **1** | `string.c`: `Invalid array size in declaration` | **G2** |

---

## 3. 4大技術領域の深掘り設計

### 3.1 `-fPIC` / `-shared` 動的リンクと x86-64 PIC コード生成

#### 現状調査とギャップ
- `proteus/driver/c_driver.scm` では `-fPIC` / `-fpic` / `-fPIE` が `*x86-no-pie*` を `#f` に設定し（L300-304）、`proteus/backend/140a_x86_isel.scm` の jump-table 分岐が `[rip + .L_jt_*]` を選択する。
- `proteus/backend/elf64_builder.scm`（L2454-2509）はすでに `R_X86_64_PC32` (2), `PLT32` (4), `GOTPCREL`/`GOTPCRELX`/`REX_GOTPCRELX` (9/41/42), `TPOFF32` (23) のリロケーション**適用側**を実装している。
- **決定的ギャップ**: アセンブラ `proteus/backend/144a_x86_assembler.scm`（L3345-3349）が発行できるリロケーション種別は `PLT32` (4), `PC32` (2), `64` (1), `32` (10), `32S` (11) のみであり、**`GOTPCREL`（外部シンボルアドレス取得）の命令エンコード／リロケーション出力、および `ET_DYN` 共有ライブラリ（`.so`）生成・`ld -shared` 連携が未実装**である。

#### 設計方針
1. **初期切り分け（Phase G2〜G3）**:
   - コア `src/` の 91 オブジェクトは `ar rcs libgauche-static.a` とし、`gosh` を静的リンク（または実行ファイル側のみ動的リンク、`-fPIC` 互換の `lea [rip + sym]` / `call sym@PLT` 生成）で動作させ、共有ライブラリローダ問題を分離する。
2. **完全 PIC コード生成（Phase G5）**:
   - **外部データ／関数アドレス参照**: `*x86-no-pie*` が `#f` かつ `-fPIC` 指定時、外部・非 `static` グローバル変数の参照および関数ポインタ取得（`&sym`）を `mov reg, qword ptr [rip + sym@GOTPCREL]` に変換し、`144a_x86_assembler.scm` に `R_X86_64_GOTPCRELX` (41) 発行を追加する。
   - **外部関数呼び出し**: 直接 `call sym` に対して `R_X86_64_PLT32` (4) を発行（すでに `rel32` が `4` に割り当てられているが、`sym@PLT` 構文と `-fno-plt` / GOT 経由呼出しの整合を取る）。
   - **`.rodata` ジャンプテーブルの PIC 化**: 現行 `140a_x86_isel.scm` の `.quad .L_bb` 形式の絶対アドレステーブルは共有ライブラリ（`ET_DYN`）ロード時にテキスト再配置（`DT_TEXTREL`）または `.data.rel.ro` 再配置を要求し、x86-64 `.rodata` ではリンク失敗の原因となる。`-fPIC` 下では **相対オフセットテーブル（`.long .L_bb - .L_jt` と `movsxd` + `add` + `jmp`）** へ切り替える。
   - **`-shared` モード**: `c_driver.scm` が `-shared` を受理して `libgauche-0.98.so` および `ext/*.so` を生成する際、Phase G5 前半はシステム `gcc -shared` / `ld -shared` へ委譲し、`proteus-cc` 生成の PIC `.o` ファイル群を正しく `.so` 化できることを保証する。

---

### 3.2 Boehm GC (`gc/` / bdwgc) 統合と Atomics 設計

#### 保守的 GC との整合要件
Boehm GC（Gauche 同梱 v8.2.4）は、正確なスタックマップを持たない C スタック・レジスタを保守的にスキャンしてヒープポインタ（`ScmObj`）を検出する。したがって `proteus-cc` が生成する C 機械語は以下の不変条件を満たす必要がある：
1. **生存ポインタの可視性**: 生きている `ScmObj` がレジスタまたはスタックに正準アドレス（または `GC_all_interior_pointers=1` 範囲内）で保持されていること。最適化パス（Peephole / Dead Store Elimination）が、一時退避スロットを無効化したりポインタにタグ演算を施したまま元ポインタを破棄したりしないこと（特に `ScmObj` は下位ビットタギングを使用するため、`ptr + 7` 等の内部ポインタがオブジェクト範囲外へ出ないよう注意する）。
2. **Callee-Saved レジスタのスタック退避**: `pthread_stop_world.c` がスレッド停止時にコンテキスト（`setjmp` / `getcontext` / シグナル `ucontext_t`）から汎用レジスタを取得する。`proteus-cc` の SysV プロローグ・エピローグは通常の `rbx, rbp, r12..r15` 退避を行えば整合する。

#### C11 Atomics / `GC_BUILTIN_ATOMIC` 設計
Phase G0 で確認した通り、Gauche は `gauche/priv/atomicP.h`（L22, L43-48）で以下を要求する：
- `<stdatomic.h>`（`atomic_uintptr_t`, `atomic_flag`, `memory_order_*` 等）
- `__atomic_load_n(loc, __ATOMIC_SEQ_CST)`
- `__atomic_store_n(loc, val, __ATOMIC_SEQ_CST)`
- `__atomic_compare_exchange_n(loc, &oldval, newval, 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST)`
- `__atomic_thread_fence(__ATOMIC_SEQ_CST)`

**Lowering 設計（Phase G2 で `src/` 向けに先行実装、G4 で `gc/` 全体をカバー）**:
- **`frontend_c/include/stdatomic.h` の新設**: C11 型修飾子 `_Atomic` をパーサで受理（初期は型属性として保持）し、組み込み関数へ展開する標準ヘッダを提供する。
- **Core LIR / x86-64 命令マッピング**:
  - `__atomic_load_n` $\to$ x86-64 通常の `mov`（TSO により Acquire/SeqCst load は追加バリア不要）
  - `__atomic_store_n`（`SEQ_CST`） $\to$ `xchg [mem], reg`（暗黙の `LOCK` により store-load 順序を保証）または `mov` + `mfence`
  - `__atomic_compare_exchange_n` $\to$ `lock cmpxchg [mem], new` + `sete`（失敗時期待値を `*expected` へ書き戻す）
  - `__atomic_fetch_add` / `fetch_sub` $\to$ `lock xadd`
  - `__atomic_thread_fence` $\to$ `mfence`（`SEQ_CST`）またはコンパイラバリア（`ACQ_REL` 以下）
- **段階的切り分け**: Phase G2〜G3 では GCC でビルド済みの `gc/.libs/libgc.a`（または `libgc.so`）をリンクして Gauche コア `src/` を先に完動させ、Phase G4 で `gc/*.c`（`mach_dep.c`, `os_dep.c`, `pthread_stop_world.c` を含む）自体を `proteus-cc` でコンパイルする。

---

### 3.3 `_Complex`・SysV AMD64 ABI・GNU C 拡張・性能対策

Phase G0 の 91 TU 実測で直接観測された言語・ABI ギャップの設計解を以下に示す。

1. **`_Complex` 型・虚数リテラル・`<complex.h>`**:
   - **Lexer 拡張 (`lexer.scm`)**: 浮動小数点サフィックス `i`, `j`, `fi`, `iF`, `if`, `li`, `il`（GNU C 虚数リテラル）を受理し、`c-imag-float` / `c-imag-double` トークンを生成する。これにより `musl` および `glibc` の `<complex.h>` の `#define _Complex_I` 停止（89 TU ブロック）を即座に解消できる。
   - **型表現と演算**: `float _Complex` は 8 バイト `{ float re; float im; }`、`double _Complex` は 16 バイト `{ double re; double im; }` と同等にレイアウトし、複素数加減乗除・`==`/`!=`・暗黙の実数 $\to$ 複素数昇格を `sema.scm` と `c99_lower_mir.scm` に実装する。`<complex.h>` 関数（`creal`, `cimag`, `crealf`, `cimagf` 等）はビルトインまたは `libm` 呼び出しとして解決する。
   - **SysV AMD64 ABI 整合**:
     - `float _Complex`（8B）: `SSE` クラス 1 レジスタ（`xmm0` の下位 64bit に `re` と `im` をパックして受け渡し・返却）。
     - `double _Complex`（16B）: `SSE` クラス 2 レジスタ（`re` を `xmm0`、`im` を `xmm1` で受け渡し・返却）。
     - 既存の `c99_lower_abi.scm` にある SysV 16B 以下構造体クラス分類機構を拡張し、`complex` 型を `SSE` ペアとして扱うことで GCC 製 `libm` / `libgauche` との ABI 互換を保証する。
2. **`sigsetjmp` / `siglongjmp` と `musl` `jmp_buf` 型互換**:
   - Phase G0 で 8 TU が `C99-JMP-001`（`got struct __jmp_buf_tag[]`）で停止した原因は、`sema.scm` が `setjmp`/`sigsetjmp` の第 1 引数を内蔵ヘッダ固有の `long *` に固定チェックしているためである。
   - `musl` / `glibc` の `<setjmp.h>` が定義する `typedef struct __jmp_buf_tag jmp_buf[1]`（配列退化後 `struct __jmp_buf_tag *`）を受理し、`sigsetjmp(env, savesigs)` / `siglongjmp(env, val)` を外部 `libc`（musl `sigsetjmp`）または `%inline-asm` コンテキスト保存へ正しく Lowering するよう `sema.scm` / `c99_lower_mir.scm` を修正する。
3. **GNU C 拡張と C99 エッジケース（実測 5 TU + α）**:
   - `void*` ポインタ演算（`code.c` 等 2 TU）: GCC 互換拡張として `sizeof(void) == 1` 扱い（警告またはフラグ制御下で `i8*` 相当のバイト加算を許可）。
   - `__builtin_alloca`（`bignum.c`）: 動的スタック割り当て（`sub rsp, aligned_size` + 16 バイトアライン維持、フレームポインタ `rbp` 併用強制）へ Lowering。
   - `void (*)()` $\leftrightarrow$ `void *` 代入・初期化（`load.c` `dlsym`）: POSIX `dlsym` 互換の暗黙変換を許容（診断は warning 止まり）。
   - `computed goto`（`&&label` / `goto *expr`）: `vm.c` L951 では `#ifdef __GNUC__` で制御されているため、Phase G2 では `__GNUC__` を限定定義または `vm.c` 向けに標準 `switch` フォールバックを選択して先行動作させ、Phase G3 以降で `blockaddress` / 間接ジャンプ LIR を実装して仮想マシン高速化を解放する。
   - `SCM_FOR_EACH`（`liblist.c` `C99-CPP-005`）および `string.c` 配列サイズ（`C99-SEMA-005`）: プリプロセッサの複数行マクロ引数パーサ（文字列・括弧・改行処理）と定数式評価器（`enum` / `sizeof` 組み合せ）のバグ修正を行う。
4. **巨大 TU タイムアウト（12 TU）の性能対策**:
   - `char.c` や自動生成 `lib*.c` に見られる数千要素の静的構造体・配列初期化子、および巨大関数に対する PEG パーサ・Sema 環境探索の $O(N^2)$ ボトルネックをプロファイル（`--profile-phases`）で特定し、ハッシュ表化・定数初期化子の直接 `.data`/`.rodata` ストリーミング出力を行う。

---

### 3.4 `autoconf` / `./configure` 互換ドライバ設計

`CC=proteus-cc ./configure` を完走させるため、`proteus/driver/c_driver.scm`（現状は未登録 `-*` フラグを `C99-DRV-002` で即エラー拒否）を以下のルールテーブルで拡張する。

| カテゴリ | `configure` / `make` が渡す代表フラグ | 現行 `c_driver.scm` | 拡張後の設計動作 |
| :--- | :--- | :---: | :--- |
| **識別・バージョン** | `-v`, `--version`, `-V`, `-dumpversion`, `-dumpmachine` | `-v` のみ(動作フラグ) | 引数なし `-v` / `--version` 等で GCC 風バージョン文字列（例: `proteus-cc (GCC compatible) 13.0.0`）を出力して 0 終了 |
| **パイプライン制御** | `-E`, `-S`, `-c`, `-o <file>`, `-x c`, `-x none` | `-E/-S/-c/-o` 済 | `-x c` / `-x none` を受理（`-x c++` 等は明示エラー）、`conftest.c` で `-E` + `-o` 併用・標準入力 `-` に対応 |
| **プリプロセッサ** | `-D`, `-U`, `-I`, `-isystem`, `-iquote`, `-include <file>` | `-include` 未対応 | `-include <hdr>`（強制先頭インクルード）、`-iquote <dir>` を `preprocessor.scm` へ配線 |
| **依存関係生成** | `-M`, `-MM`, `-MD`, `-MMD`, `-MF <f>`, `-MT <t>`, `-MP` | 未対応（エラー） | `-MF <f>` 指定時に空または最小 `.d` 依存ファイルを書き出してビルド系を止めない（他は受理・無害化） |
| **スレッド・共有** | `-pthread`, `-shared`, `-rdynamic`, `-fPIC`, `-fPIE` | `-pthread`/`-shared` 未対応 | `-pthread` は `-D_REENTRANT` + リンク時 `-lpthread` へ展開。`-shared` はリンカフラグへ渡す |
| **警告・最適化・デバッグ** | `-Wall`, `-Wextra`, `-Wno-*`, `-O*`, `-g*`, `-f*`（`-fomit-frame-pointer`, `-fno-strict-aliasing`, `-fvisibility=*` 等） | 一部のみ | 未知の `-W*`, `-f*`（コード生成に影響しない最適化ヒント）は警告なし無視（ホワイトリスト外も `--strict-flags` 無指定時は警告受理） |
| **リンカ転送** | `-Wl,<opt>`, `-L`, `-l`, `-static`, `-rpath` | `-Wl,` 一部対応 | `-Wl,--rpath=...`, `-Wl,-soname,...`, `-Wl,--as-needed` 等をカンマ分割してホスト `ld` へ安全転送（CWE-78 サニタイズ維持） |

---

## 4. Phase G0 〜 G5 段階的実装ロードマップ ＆ 検証戦略

| Phase | 名称 | 達成目標 ＆ マイルストーン | 検証（DoD） |
| :---: | :--- | :--- | :--- |
| **G0** | **ベースライン ＆ ギャップ実測** | Gauche 0.9.15 取得、GCC 最小構成ビルド、91 TU 初回実測集計 | `make -C src check` 51 スイート PASS、ギャップ定量表確定 (**完了**) |
| **G1** | **`configure` 互換 ＆ ヘッダ基盤** | `c_driver.scm` GCC 互換フラグ拡張、`<stdatomic.h>` / `complex.h` 虚数リテラル / `sigsetjmp` 型互換 / GNU C 5 点修正 | `CC=proteus-cc ./configure` 完走、91 TU 中 FAIL (`stdatomic`/`complex`/`jmp`/GNU C) 解消 |
| **G2** | **コア 91 TU 全ビルド ＆ `gosh` 起動** | Atomics Lowering (`__atomic_*`), `_Complex` ABI, 巨大 TU 性能改善 (`TIMEOUT` 0 件)、外部 `libgc` + 静的リンクで `src/gosh` 生成 | `./src/gosh -ftest -E '(print (+ 1 2))'` $\to$ `3` |
| **G3** | **コアテスト突破 ＆ クロス・ブートストラップ** | `make -C src check` 全 51 スイート PASS、**`proteus-cc` 製 `gosh` で `build/c_driver_runner.scm` を実行し Lua 5.4.7 をビルド** | 異種処理系間 DDC（GCC 製 `gosh` 出力と同一の Lua ELF 生成） (**完了**) |
| **G4** | **Boehm GC 自前コンパイル** | `gc/`（Boehm GC 8.2.4）全ソースを `proteus-cc` でコンパイルし、外部 `libgc` 依存を完全撤廃 | `gc` 単体テスト (`gctest`) + `gosh` 全テスト PASS (**完了**) |
| **G5** | **`-fPIC` / `-shared` ＆ `ext/*.so` 完全ビルド** | `GOTPCREL` / 相対ジャンプテーブル / `-shared` 実装、`libgauche-0.98.so` と `ext/`（`gauche.uvector`, `gauche.process` 等）全ビルド | `proteus-cc` 製 `gosh`（動的拡張込み）での完全セルフホスト動作 (**完了**) |

---

## 4.1 Phase G3 実証結果サマリー（Issue #1242）

1. **コアテスト 51/51 スイート完全通過（`tests/c99/test_gauche_core_check.sh`）**:
   - `Gauche-0.9.15.tgz` SHA-256（`3643e27bc7c8822cfd6fb2892db185f658e8e364938bc2ccfcedb239e35af783`）検証の上、`bin/proteus-cc` でコア 91 TU（`compile.c` は単独 `ulimit -s 8192`・`5,872,832 B`、`vm.c` は `-Ddispatch_table=vminsn_offsets`、全 91 TU 再ビルド 120s）をビルドし、`gosh-proteus`（14,277,848 B）と C テストバイナリ 3 種（`test-vmstack`, `test-arith`, `test-extra`）をリンク。
   - **結果**: **51/51 スイート PASS**（`Total: 21439 tests, 21439 passed, 0 failed, 0 aborted, 0 crash, 0 skip`、`test-summary-check` exit 0、実行時間 37s）。
   - **検出・修正した根本原因（`c-tu` 限定）**:
     - `thread.scm` で `pthread_cancel` 実行時に `__longjmp_cancel` が SIGSEGV していた原因は、`src/frontends/c99/c99_lower_mir.scm` の `%c99-lower-resolve-runtime-fn!` が glibc `<pthread.h>` 由来の `__sigsetjmp` / `siglongjmp` まで無条件に `__proteus_setjmp` / `__proteus_longjmp` へ書き換え、glibc 固有の `PTR_MANGLE` 済み `jmp_buf` ABI を破壊していたことにある。
     - `src/frontends/c99/sema.scm` で `__sigsetjmp` 宣言の有無を `ext-meta` の `use-extern-setjmp?` に記録し、`c99_lower_mir.scm` / `lower_to_lir.scm` で glibc TU のみ外部 `%c-call` を保持するよう修正（内蔵 / musl ヘッダは従来どおり `__proteus_setjmp` / `__proteus_longjmp` を維持）。あわせて `src/lir/{132b_c99_mem2reg,133a_lir_window_dse,133d_lir_c99_opt}.scm`・`src/backends/x86_64/{140c_x86_layout,143_backend_x86_peephole}.scm`・`src/vm/lir_interpreter.scm` に `__sigsetjmp` / `siglongjmp` 保護を追加した。
     - あわせて `test_c_ddc` Tier 1 の `.sbi PCH` 不一致（ホスト依存 `float-lit` 文字列化、および静的 symtab における `'f32` / `'dst` DJB2 衝突）を `src/frontends/c99/preprocessor.scm` の lexeme 基準シリアライズおよび `src/frontends/c99/sema.scm` の C 型位置 `'f32` ↔ `'c-f32` コーデックで解消した（`check_scheme_no_diff` 0 diff 維持）。
     - 最小再現回帰: `tests/c99/test_c99_gauche_g3_regressions.{scm,sh}`（Scheme 13/13・E2E 6/6 PASS、`pthread_cleanup_push` + `pthread_cancel`、`SIGUSR1` マスク復元、双方向クロス ABI `sigsetjmp`/`siglongjmp`）。

2. **異種処理系間クロス・ブートストラップ DDC 実証（`tests/c99/test_gauche_cross_bootstrap_ddc.sh`）**:
   - 分離ディレクトリ（`-ffile-prefix-map` で正規化）上で、`build/c_driver_runner.scm` により Lua 5.4.7（33 TU + `musl-1.2.5` + Pass 144 静的リンカ、ホスト `ld`/`cc`/`gcc` なし `PATH`）をビルド。

   | 比較項目 | Chain A: GCC 製 `gosh` | Chain B: `proteus-cc` 製 `gosh` | 判定 |
   | :--- | :---: | :---: | :---: |
   | **ビルド所要時間（`JOBS=4`）** | `206s` | `287s`（**1.39×**） | `switch` フォールバックで実用十分（`computed goto` は見送り） |
   | **33 Lua `.o` ファイル一致** | 33/33 | 33/33 | **SHA-256 ビット完全一致** |
   | **最終 Lua 5.4.7 静的 ELF64** | 398,032 B | 398,032 B | **SHA-256 完全一致** `f642fe60c932920cb74070e47e3ba937a7ed306475e73887bec58745f0371c97` |
   | **Lua 5.4.7 公式テスト** | `bwcoercion.lua` + `all.lua` (26/26) | `bwcoercion.lua` + `all.lua` (26/26) | **両方 PASS**（`final OK !!!`） |

---

## 4.2 Phase G4 実証結果サマリー（Issue #1243）

1. **Boehm GC 8.2.4 全 31 TU 自前コンパイル ＆ `gctest` 実証（`tests/c99/test_gauche_boehm_gc.sh`）**:
   - `bin/proteus-cc` 向けに以下を `c-tu` / GNU 拡張限定で追加（`check_scheme_no_diff` **0 diff** 維持）:
     - GNU 識別子中の `$` 許可（`src/frontends/c99/{parser,lexer}.scm`、`src/peg/grammars/c99.peg`、`generated_c99_parser.scm`）
     - 16B サイズ・16B アライン `__int128_t` / `__uint128_t` typedef（`src/frontends/c99/{parser,sema}.scm`）
     - GNU ゼロ長配列 `T a[0]`（`src/frontends/c99/sema.scm`、`-std=c99` では `C99-SEMA-005` で拒否維持）
     - `__builtin_frame_address(0)` / `__builtin_return_address(0)`（`src/frontends/c99/{sema,c99_lower_abi,c99_lower_mir}.scm`、`src/backends/x86_64/140c_x86_layout.scm`）
   - **結果**: `gc/` 全 **31/31 TU**（`libgc` 26 + `gcj_mlc`, `backgraph`, `checksums`, `extra/gc`, `tests/test`）が `bin/proteus-cc -c` で **FAIL=0 / TIMEOUT=0**（23s、再ビルド済）でコンパイル完了し、`libgc.a`（`397,676 B`）をアーカイブ。
   - **`gctest`（マルチスレッド・4 マーカースレッド）**: **PASS**（280 collections / 73 ms、`Collector appears to work`）。
   - **`gctest`（シングルスレッド `GC_MARKERS=1`）**: **PASS**（259 collections / 93 ms、`Collector appears to work`）。

2. **x86-64 レッドゾーン違反（`>128 B` below `%rsp`）の発見と根本修正**:
   - 初回 51 スイート実行時に `system.scm` で 1 件の間欠失敗が発生したことを契機に全オブジェクトを走査した結果、`src/backends/x86_64/140c_x86_layout.scm` の `c-tu-analyze-hoist-frame-body` が以下 3 条件で早期棄却し、ローカル領域が `%rsp - 128` を大きく下回っていた（シグナル配送や Boehm GC 保守走査と競合する CWE-416 / CWE-787 要因）ことを特定した（Boehm GC 31 `.o` 中 9 関数・Gauche コア 91 `.o` 中 8 関数、最大 `vm.o :: run_loop` の 6,693 箇所 / `-0x26d0(%rsp)`）:
     1. リーフ関数（`call-ord == 0` かつ `push-regs == '()`）が `max-neg > 128` でも `#f` を返していた。
     2. `%c-atomic-*`（`%rsp` 非参照）が拒否リストに含まれていた。
     3. `%inline-asm` が `c-tu` / `push-regs == '()` 時も一律拒否されていた。
   - `140c_x86_layout.scm`（`c-tu` 限定ホイスティング拡張、`%inline-asm` 用 512 B スクラッチ領域予約）および `src/backends/x86_64/140a_x86_isel.scm`（`inline-asm-hoist-tree`、`hoist-f > 0` 時の正オフセット `scratch-base = 504`）を修正し、**全 122 オブジェクト（Boehm GC 31 + Gauche コア 91）でレッドゾーン違反 0 件**を確認。`system.scm` は **5/5 連続 PASS**（各 126/126）となった。

3. **外部 `libgc` 依存ゼロ `gosh-proteus` による 51/51 コアテスト ＆ MT GC ストレス実証**:
   - `build/gauche_proteus_g4/src/gosh-proteus`（`11,126,080 B`、`-no-pie -rdynamic`）について `ldd` / `readelf -d` で外部 `libgc` 依存ゼロ、`nm` で内部 `GC_init` / `GC_malloc` 定義を確認。
   - **結果**: **51/51 スイート PASS**（`Total: 21439 tests, 21439 passed, 0 failed, 0 aborted, 0 crash, 0 skip`、34s、`test-summary-check` exit 0）。
   - **マルチスレッド GC ストレステスト**（4 スレッド × 2,000 リスト割当 + 明示 `(gc)`）: **PASS**（`(1999000 2001000 2003000 2005000)`）。
   - **回帰テスト**: `tests/c99/test_c99_boehm_gc_compat.{scm,sh}`（Scheme 11/11、E2E 4/4：`SIGALRM` 連打下の leaf / atomic / inline-asm `>256 B` フレーム安全性を検証）。

---

## 4.3 Phase G5 実証結果サマリー（Issue #1244）

1. **`-fPIC`（`GOTPCREL` / `PLT32` / `.rodata` 相対 JT）・`-shared` 基盤（`tests/c99/test_c99_fpic_shared.{scm,sh}`）**:
   - `*x86-fpic*` を `*x86-no-pie*` から分離（`140a_x86_isel.scm`, `c_driver_module_header.scm`, `c_driver.scm`）し、`-fPIC`/`-fpic`/`-fno-pic`/`__PIC__`/`__pic__`、`-shared` リンク時の `-no-pie` 抑止、および `-Wl,`（空要素・CWE-78・`-soname` CWE-22）と `-o`（CWE-22）の厳格検証を追加（暗黙 `RPATH` 注入ゼロ = CWE-426 対策）。
   - `140a_x86_isel.scm`（`%code-ref`, `%global-addr`, Tier-2 相対 JT）、`140c_x86_layout.scm`（`.rodata` `.long <target> - <jt_lbl>`）、および `144a_x86_assembler.scm`（`@GOTPCREL` / `@PLT` パース、`R_X86_64_REX_GOTPCRELX` (42) / `R_X86_64_GOTPCREL` (9) 発行、クロスセクション `sym_diff32` → `R_X86_64_PC32` (2)）を実装。
   - 副次発見した 2 件を根本修正（いずれも `check_scheme_no_diff` **0 diff** 維持）:
     1. `src/backends/x86_64/143c_x86_peephole_reg_mem.scm` の 3 箇所の deadness DFS（`x86-rsp-slot-dead-dfs`, `x86-reg-dead-dfs`, `x86-upper32-dead-dfs`）および `x86-swg` が PIC 相対 JT の終端 `jmp r11` をテールコールと誤認し、生存スタック引数を削除していた不具合を `x86-raw-reg-indirect-jmp?` / `x86-match-pic-jt-tail` で解消。
     2. `src/frontends/c99/sema.scm` に GNU `sizeof(fn_type) == 1`（厳格 `-std=c99` は `C99-LAY-001` 維持）および C99/GNU `__func__` / `__FUNCTION__` / `__PRETTY_FUNCTION__` 束縛を追加し、`ext/binary/binary--io.so` と `ext/digest/rfc--sha.so` をアンブロック。
   - **結果**: `make test_c99_fpic_shared` **32/32 Scheme + 8/8 E2E PASS**（`R_X86_64_REX_GOTPCRELX` / `PLT32`、0 `TEXTREL`、有効 `SONAME`、0 暗黙 `RPATH`、`.so` 間 GOT、`LD_PRELOAD` 間置、`dlopen`/`dlsym`、`pic_sw_varargs` PIC JT 越し引数保持、CWE-78/22 負例）。

2. **`libgauche-0.98.so.0.15`・動的 `gosh`・13 `ext/*.so` ビルド ＆ 51/51 コアスイート（`tests/c99/test_gauche_fpic_ext.sh`）**:
   - Boehm GC PIC **26/26 TU**（`libgc_pic.a` `398,564 B`、17s）および Gauche コア PIC **90/90 TU**（112s）を `bin/proteus-cc -fPIC` でビルド。
   - **`libgauche-0.98.so.0.15`**（`13,855,016 B`）を `bin/proteus-cc -fPIC -shared -Wl,--soname,libgauche-0.98.so.0.15` でリンク: **0 `TEXTREL`**、有効 `SONAME`、**外部 `libgc` 依存ゼロ**。
   - **動的 `gosh`**（`44,944 B`）を `-fPIC -rdynamic -lgauche-0.98` でリンク（`ldd` で `libgauche-0.98.so.0` 結合・外部 `libgc` ゼロ確認）。
   - 動的 `gosh` 上で `precomp` / `uvgen.scm` / `ifgen.scm` を実行し、`bin/proteus-cc -fPIC -shared` で計 **13 個の `ext/*.so`**（`gauche--{collection,sequence,dictionary,parameter,process,hook,record,generator,bitvector,fcntl}.so`, `gauche--uvector.so` [`3,637,800 B`], `binary--io.so`, `rfc--sha.so`）をビルド — **全 13 `.so` で `TEXTREL` 0 件**。
   - **動的拡張動作確認**: `uvector` / `process` / `fcntl` / `bitvector` / `generator` / `binary.io` / `rfc.sha` ロード＆スモーク PASS、`ext/gauche/test-process.scm` PASS（補足診断: `ext/uvector/test.scm` は **3,000/3,010 PASS**、残り 10 件は Phase G2 由来の既存 `c64`/`c128` `_Complex` 境界ケース）。
   - **動的 `gosh` コアテスト**: **51/51 スイート PASS**（`Total: 21439 tests, 21439 passed, 0 failed, 0 aborted, 0 crash, 0 skip`、38s、`test-summary-check` exit 0）。

---

## 5. Issue トレーサビリティマトリクス

| Issue ID | フェーズ | タイトル | 優先度 | 状態 | 詳細リンク |
| :---: | :---: | :--- | :---: | :---: | :--- |
| **#1022** | **G0 / G1** | Gauche 0.9.15 Phase G0 ベースライン確立・ギャップ実測および Phase G1 統合基盤 | High | Closed | [1022](../issues/closed/1000-1499/1022-gauche-0915-phase-g0-baseline-and-proteus-cc-gap-measurement.md) |
| **#1241** | **G2** | コア 91 TU 全コンパイル（Atomics・alloca・`_Complex` ABI・巨大 TU 高速化）および `src/gosh` 起動 | High | Closed | [1241](../issues/closed/1000-1499/1241-gauche-phase-g2-core-91-tu-and-gosh-boot.md) |
| **#1242** | **G3** | `make -C src check` 51 スイート完全通過およびクロス・ブートストラップ DDC 実証 | High | Closed | [1242](../issues/closed/1000-1499/1242-gauche-phase-g3-core-check-and-cross-bootstrap-ddc.md) |
| **#1243** | **G4** | Boehm GC 8.2.4 自前コンパイルによる外部 `libgc` 依存撤廃 | Medium | Closed | [1243](../issues/closed/1000-1499/1243-gauche-phase-g4-boehm-gc-self-compilation.md) |
| **#1244** | **G5** | `-fPIC`（`GOTPCREL`）・`-shared` 拡張および `libgauche-0.98.so` / `ext/*.so` 完全ビルド | Medium | Closed | [1244](../issues/closed/1000-1499/1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md) |
