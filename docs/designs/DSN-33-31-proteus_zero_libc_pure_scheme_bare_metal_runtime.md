# [DSN-33-31] Zero-libc ベアメタルランタイム ＆ `seccomp-bpf` サンドボックス設計書

- **文書番号**: `DSN-33-31` *(旧 `DSN-33-07` / 旧 `DSN-36` / 旧 `DSN-33-48` `seccomp-bpf` 統合)*
- **上位文書**: [[DSN-33] PROTEUS 包括設計仕様書: S式メタコンパイラ基盤 ＆ 多重バックエンドトランスレーションアーキテクチャ](DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)
- **関連個別仕様書**:
  - [[DSN-33-11] Proteus 多言語フロントエンド（C99/Scheme）共通基盤 ＆ 構文・意味解析・CTFE 設計書](DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [[DSN-33-12] Proteus 階層型パス融合 ＆ DAG 最適化基盤設計書](DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [[DSN-33-13] Proteus 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重バックエンド設計書](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [[DSN-33-21] Proteus ステージ多相メタコンパイラ ＆ 二村射影フラクタル実行基盤設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-22] Proteus 言語ワークベンチ・インタプリタ自動生成 ＆ ゲスト言語ランタイム設計書](DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [[DSN-33-23] Proteus 内因的メタトレーシング JIT アーキテクチャ包括設計書](DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
  - [[DSN-33-43] Proteus 3方式統合・二村射影 Scheme インタプリタ自動生成・双対導出 ＆ メタ循環統合アーキテクチャ設計書](DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [[DSN-33-44] Proteus Lua (C言語実装) コンパイル ＆ musl libc セルフホスト実証設計書](../case_studies/CS-01-lua_547_and_musl_self_hosting.md)
  - [[DSN-33-41] ILisp・Proteus AOT・Proteus JIT 3種実行系 継続的性能評価・ベンチマーク基盤設計書](DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
- **関連設計書**:
  - [[DSN-31] ILisp R7RS Core Architecture Specification](DSN-31-ilisp_r7rs_intelligence_lisp_architecture_specification.md)
  - [[DSN-37] Synapse Dual-Plane Concurrent Runtime Architecture](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
- **文書ステータス**: `APPROVED`

---

## 1. 概要 (Executive Summary)

本設計仕様書（DSN-36）は、Issue #516（Zero-libc Pure Scheme Bare-Metal Runtime）に基づき、Proteus（Micro-Lisp / Scheme AOT コンパイラ）から **外部 C ライブラリ（Boehm GC等）および C 標準ライブラリ（glibc / musl libc）の依存を完全に排除し、100% Pure Scheme と Linux Raw Syscall のみで自己完結して動作する自立型（Freestanding / Bare-Metal）実行アーキテクチャ** を規定する。

本アーキテクチャにより、Proteus は `-nostdlib -static` フラグのみでリンク可能な超軽量・静的 ELF バイナリを直接出力可能となり、動的リンカ（`ld-linux.so`）や外部ランタイム（`runtime.c`）の存在しない極限環境（組み込み、Unikernel、セキュアコンテナ）での自立走行を達成する。

---

## 2. 背景とアーキテクチャ方針

### 2.1 課題と目的
従来の Proteus AOT コンパイラは、エントリポイント（`main`）、ヒープ獲得（`mmap`）、文字入出力（`read`, `write`, `printf`）を C 言語ランタイム（`proteus/runtime.c`）に依存していた。
しかし、外部依存のないゼロ・トラストおよび組み込み・低レイヤ環境への展開において、libc 依存は以下の課題を持つ：
1. **バイナリサイズとフットプリントの増大**: libc リンクによるメタデータや動的リンカのオーバーヘッド。
2. **サプライチェーンリスク**: 外部 C ライブラリの脆弱性や ABI 不一致のリスク。
3. **処理系の自給自足性**: Scheme コンパイラ自身がハードウェアおよびカーネル ABI を直接制御できない制約。

### 2.2 設計原則 (Design Principles)
- **Zero-libc**: `printf`, `malloc`, `exit`, `read`, `write` などの libc 関数を一切呼び出さない。
- **Zero External Runtime**: `runtime.c` のリンクを不要とし、Pure Scheme コードと直接生成されるアセンブリのみで完結。
- **Direct Linux Syscall ABI**: x86-64 Linux システムコール規約に直接準拠（`syscall` 命令、レジスタ配置：`rax, rdi, rsi, rdx, r10, r8, r9`）。
- **Demand-Paged BSS Initial Heap**: カーネルがロード時に自動提供するゼロ初期化 BSS ページ（16MB）を初期ヒープとして利用。
- **Backward Compatibility**: 従来の C ランタイム（`runtime.c`）とのリンクも `.weak _start` により 100% 後方互換を維持。

---

## 3. システム構成とデータフロー (Dataflow Architecture)

```mermaid
graph TD
    subgraph Scheme Layer ["Pure Scheme Layer (lib/posix.scm)"]
        App["ユーザー Scheme プログラム"] --> Posix["POSIX Scheme プリミティブ"]
        Posix --> SysWrite["sys-write (syscall 1)"]
        Posix --> SysRead["sys-read (syscall 0)"]
        Posix --> SysMmap["sys-mmap (syscall 9)"]
        Posix --> SysExit["sys-exit (syscall 60)"]
        Posix --> Fmt["sys-write-fixnum / sys-write-string"]
    end

    subgraph Compiler Layer ["Proteus Nanopass Compiler"]
        Septop["Pass 0-2: septop-prim? (%raw-syscall)"]
        LIR["Pass 6: LIR (%raw-syscall -> sysv x86-64 registers)"]
        CodeGen["Pass 7: x86-64 Assembly (.weak _start + .bss heap)"]
    end

    subgraph Kernel Layer ["Linux x86-64 Kernel"]
        SyscallInst["syscall 命令発行"]
        KernelEntry["Linux Kernel Syscall Dispatcher"]
    end

    App --> Septop
    Septop --> LIR
    LIR --> CodeGen
    CodeGen --> SyscallInst
    SyscallInst --> KernelEntry
```

---

## 4. 詳細設計仕様

### 4.1 Linux x86-64 システムコール呼出規約
Linux x86-64 の `syscall` 命令は、ユーザ空間の C 呼出規約（SysV ABI: `rdi, rsi, rdx, rcx, r8, r9`）と異なり、**`rcx` を戻り先 RIP の保存用としてカーネルがハードウェア的に破壊** する。そのため、第4引数には **`r10`** を使用する。

| レジスタ | 用途 | 備考 |
|---|---|---|
| `%rax` | システムコール番号 (Syscall Number) | 戻り値も `%rax` に格納 |
| `%rdi` | 第 1 引数 (arg1) | |
| `%rsi` | 第 2 引数 (arg2) | |
| `%rdx` | 第 3 引数 (arg3) | |
| `%r10` | 第 4 引数 (arg4) | ※ `%rcx` ではなく `%r10` |
| `%r8`  | 第 5 引数 (arg5) | |
| `%r9`  | 第 6 引数 (arg6) | |

#### LIR 命令とコード生成 (`06_lir.scm` & `07_backend_x86_64.scm`)
`(%raw-syscall sysno arg1 arg2 arg3 arg4 arg5 arg6)` は 7 引数をスタックから順次ロードし、`syscall` 命令を発行する：
```scheme
(define (lir-compile-raw-syscall args si env)
  ;; Load sysno, a1..a6 onto stack, then pop into rax, rdi, rsi, rdx, r10, r8, r9
  ...
  (emit-lir! '(%syscall)))
```

### 4.2 エントリポイントと BSS 初期ヒープ構造
カーネルから直接制御を受け取る `_start` シンボルを出力し、ヒープポインタ `%r12` の初期値を `.bss` セクション内の `proteus_initial_heap`（16MB）にバインドする。

```asm
    .intel_syntax noprefix
    .text
    .globl _start
    .weak _start
    .type _start, @function
_start:
    mov rbp, rsp
    and rsp, -16
    lea rdi, [rip + proteus_initial_heap]
    call scheme_entry
    mov rdi, rax
    sar rdi, 2
    mov rax, 60
    syscall

    .bss
    .align 16
    .globl proteus_initial_heap
proteus_initial_heap:
    .space 16777216     # 16 MB ゼロ初期化デマンドページング領域
```

### 4.3 Pure Scheme POSIX ランタイム (`lib/posix.scm`)
- `sys-exit (code)`: プロセスを正常/異常終了（syscall 60）。
- `sys-write (fd buf count)`: メモリバッファを直接出力（syscall 1）。
- `sys-read (fd buf count)`: 標準入力から直接バイト列を取得（syscall 0）。
- `sys-mmap (length)`: 無名メモリマップでヒープ領域を動的確保（syscall 9: `PROT_READ|PROT_WRITE=3`, `MAP_PRIVATE|MAP_ANONYMOUS=34`）。
- `sys-write-char (ch)`: 内部 16 バイトバッファ経由で 1 文字を標準出力に送出。
- `sys-write-string (str)`: Scheme 文字列のポインタをアンタグして一括書き込み。
- `sys-write-fixnum (n)`: 再帰的 10 進法アルゴリズムにより数値を完全 Pure Scheme で文字列化出力。

---

## 5. 品質検証とテスト基準

### 5.1 テスト項目
- `tests/test_bare_metal_proteus.py`:
  1. `test_bare_metal_freestanding_execution`: 文字列出力・四則演算・`sys-exit 0` の動作確認。
  2. `test_bare_metal_recursive_computation`: 再帰 Fibonacci (`fib 10 = 55`) の完全自立走行確認。
  3. `ldd` による動的ライブラリ依存ゼロ検証（`not a dynamic executable`）。
- Makefile ターゲット: `make test_freestanding`

### 5.2 実行結果
```
collected 2 items
tests/test_bare_metal_proteus.py::test_bare_metal_freestanding_execution PASSED
tests/test_bare_metal_proteus.py::test_bare_metal_recursive_computation PASSED
2 passed in 15.54s
```
- 後方互換性テスト: `make benchmark_trio` (100% PASS), `make test_passes` (93/93 PASS).

---

## 6. まとめ
本実装により、Proteus は外部ライブラリ（libgc）および C 標準ライブラリ（libc）の束縛から完全に脱却し、極小の Pure Scheme レイヤと Linux カーネル直結の Raw Syscall のみで自己完結して動作する Freestanding Bare-Metal 処理系としての強固な基盤を獲得した。

---

## 7. Zero-libc ELF 向け `seccomp-bpf` 自動サンドボックス設計（旧 `DSN-33-48` 統合）

> [!NOTE]
> 本節は旧 `DSN-33-48`（Issue #1288 により本正本 `DSN-33-31` へ SSOT 統合）の仕様を保持する。

### 1. 目的と閉世界（Closed-World）前提

通常の動的リンクバイナリは glibc / musl 等の内部実装が不透明なシステムコールを多数発行するため、コンパイル時に正確な許可リストを導出することが困難である。これに対し、Proteus が生成する **Zero-libc ELF64 バイナリ** は以下の特徴を持つ。

1. **閉世界システムコール発行**: すべての `syscall` / `svc #0` 命令は、コンパイラ自身が生成した LIR `(%syscall)` 命令または到達可能ランタイムスタブのみから emit される。
2. **デッドコード除去との連動**: Issue #1183 で導入された関数単位セクション分割（`.text.<fn>`）と `--gc-sections` により、未到達のランタイム機能（ファイル I/O や拡張メモリ操作等）は最終バイナリに存在しない。

#### 1.1 脅威モデルと防御目標

| 脅威 / CWE | 想定シナリオ | 本設計の防御策 |
| :--- | :--- | :--- |
| **CWE-250（最小権限違反）** | 計算専用 DSL バイナリが意図しない `execve` / `socket` / `openat` を実行 | 静的許可リスト外の syscall をカーネルレベルで遮断 |
| **CWE-284（権限昇格・サンドボックス脱出）** | x86-64 上で 32-bit `int 0x80` や x32 ABI ビットによる番号すり替え | cBPF フィルタ先頭で `AUDIT_ARCH` を必須検査 |
| **CWE-20 / 不透明な動的 syscall** | 実行時引数で決定される syscall 番号により静的解析を迂回 | Fail-Closed: `SECCOMP-DYNAMIC-SYSCALL`（終了コード `3`）でビルド拒否 |
| **適用失敗時の無保護実行** | 古いカーネルや制限環境で `prctl` / `seccomp` が失敗したまま継続 | Fail-Closed: 即 `exit_group(126)` で強制終了 |

---

### 2. 2 系統の静的 Syscall 集計アルゴリズム

コンパイルパイプラインの最終段（ELF64 出力直前）で、以下の 2 ソースから到達可能な syscall 番号集合 $S_{\text{allow}}$ を決定論的に算出する。

```mermaid
flowchart LR
    A["LIR (%syscall)<br/>129_lir_primitives.scm"] -->|"基本ブロック内定数伝播"| M["syscall 集合統合<br/>S_allow"]
    B["到達可能ランタイムスタブ<br/>140e / 141 / 142 / 150"] -->|"--gc-sections 生存シンボル照合"| M
    C["非定数 syscall 検出"] -->|"Fail-Closed"| D["SECCOMP-DYNAMIC-SYSCALL<br/>(exit 3, Protocol v1.0)"]
    M --> E[".rodata cBPF フィルタ<br/>生成 & _start 注入"]
```

#### 2.1 収集ソース A: ユーザー／stdlib LIR `(%syscall)`

- 対象: [src/lir/129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm) が生成する `(%syscall)` および [lib/core/posix.scm](../../lib/core/posix.scm) 由来のラッパ。
- 手法: 同一基本ブロック内で syscall 番号レジスタ（x86-64: `rax`, AArch64: `x8`）に対する定数伝播を行い、即値整数 `N` を抽出する。
- **Fail-Closed 判定**: 到達可能関数内で syscall 番号が非定数（実行時値・合流点 Phi 等で確定不能）である場合は、許可リストを暗黙に拡張せず診断 **`SECCOMP-DYNAMIC-SYSCALL`** を emit して終了コード `3` で拒否する。明示的な `--allow-syscall=<num>` が与えられた場合のみ上書きを許可する。

#### 2.2 収集ソース B: 到達可能ランタイム・GC・起動スタブ

現行コードベースに存在する主な x86-64 ランタイム syscall 発行元は以下の通り。

| ソースファイル | 主なルーチン | x86-64 syscall 番号 | 備考 |
| :--- | :--- | :---: | :--- |
| [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm) | `_start` | `158` (`arch_prctl`) | **起動専用**: フィルタ適用前に完了するため実行時許可リストから除外可能 |
| [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm) | 起動/ヒープ/時刻スタブ | `9` (`mmap`), `228` (`clock_gettime`) | `--gc-sections` で生存時のみ追加 |
| [141_backend_x86_gc.scm](../../src/backends/x86_64/141_backend_x86_gc.scm) | `proteus_oom_panic`, `proteus_arity_error`, GC 拡張 | `1` (`write`), `60` (`exit`), `25` (`mremap`), `28` (`madvise`), `228` (`clock_gettime`) | 到達可能セクションに応じて最小集合化 |
| [142_backend_x86_freestanding.scm](../../src/backends/x86_64/142_backend_x86_freestanding.scm) | `proteus_read_char`, `proteus_peek_char`, `proteus_flush` | `0` (`read`), `1` (`write`) | I/O プリミティブ生存時のみ追加 |
| [150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm) | AArch64 `svc #0` 経路 | AArch64 番号体系 | §6.2 にて整理 |

各ランタイムスタブに対してコンパイル時マニフェスト（`stub-symbol -> (syscall-num ...)`）を紐づけ、生存シンボル集合との積集合を取ることで $S_{\text{allow}} = S_{\text{LIR}} \cup S_{\text{live-stubs}} \cup S_{\text{explicit}}$ を確定する。

---

### 3. `_start` 注入タイミングと cBPF 命令列設計

#### 3.1 注入ポイント

[src/backends/x86_64/140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm) の `_start` 処理において、以下を厳守する。

1. `arch_prctl(ARCH_SET_FS=0x1002, proteus_worker_tls_table)`（`rax = 158`）による TLS 初期化を完了する。
2. `argc` / `argv` / `envp` 保存および環境変数スキャンを完了する。
3. **ここ（`call scheme_entry` の直前）で cBPF サンドボックスを適用する。**
4. `scheme_entry` を呼び出す。

この順序により、`arch_prctl (158)` のような起動フェーズ専用の特権寄りシステムコールを実行フェーズの許可リストから完全に除外できる。

#### 3.2 適用シーケンス（純粋アセンブリ・libc 不要）

```text
1. prctl(PR_SET_NO_NEW_PRIVS=38, 1, 0, 0, 0)
   x86-64: eax=157, edi=38, esi=1, edx=0, r10=0, r8=0, syscall
   -> 戻り値 < 0 なら .L_seccomp_fail へ

2. seccomp(SECCOMP_SET_MODE_FILTER=1, flags=0, &proteus_seccomp_fprog)
   x86-64: eax=317, edi=1, esi=0, rdx=rip+proteus_seccomp_fprog, syscall
   -> 戻り値 != 0 なら .L_seccomp_fail へ

.L_seccomp_fail:
   exit_group(126)  ; x86-64: eax=231, edi=126, syscall (Fail-Closed)
```

- `PR_SET_NO_NEW_PRIVS` を先行設定するため、非特権ユーザー・コンテナ環境でも `CAP_SYS_ADMIN` なしで適用可能。
- `seccomp` フィルタが失敗した状態でユーザーコードへ進むことは絶対に許可しない。

#### 3.3 `.rodata` レイアウトと cBPF プログラム構造

コンパイラは `.rodata.proteus_seccomp` セクションへ `struct sock_filter[]`（各 8 バイト: `code:u16, jt:u8, jf:u8, k:u32`）と `struct sock_fprog`（`len:u16, pad:6B, filter_ptr:u64`）を直接 emit する。

cBPF 論理フロー（Linux `struct seccomp_data` オフセット: `nr = 0`, `arch = 4`, `args[i] = 16 + 8*i`）:

1. `BPF_LD | BPF_W | BPF_ABS, k = 4`（`seccomp_data.arch` をロード）
2. `BPF_JMP | BPF_JEQ | BPF_K, k = AUDIT_ARCH_X86_64 (0xC000003E), jt=1, jf=0`
3. 不一致時: `BPF_RET | BPF_K, k = SECCOMP_RET_KILL_PROCESS (0x80000000)`（32-bit `int 0x80` バイパスを即座に遮断）
4. `BPF_LD | BPF_W | BPF_ABS, k = 0`（`seccomp_data.nr` をロード）
5. **x32 ABI 遮断**: `BPF_JMP | BPF_JGE | BPF_K, k = 0x40000000` に該当すれば違反アクションへ遷移
6. $S_{\text{allow}}$ の各番号 $n$ に対し `BPF_JMP | BPF_JEQ | BPF_K, k = n` → `SECCOMP_RET_ALLOW (0x7FFF0000)`
7. デフォルト終端: 違反アクション（既定 `SECCOMP_RET_KILL_PROCESS`）

---

### 4. Fail-Closed 規約・診断・違反時アクション

#### 4.1 動的 Syscall 検出時の診断（Protocol v1.0）

```scheme
(diagnostic
  (code SECCOMP-DYNAMIC-SYSCALL)
  (cwe "CWE-250")
  (level error)
  (location (file "app.scm") (line 14) (col 3))
  (message "Non-constant syscall number cannot be statically whitelisted under --seccomp-sandbox")
  (notes ("Use constant syscall numbers or pass explicit --allow-syscall=<num>"))
  (help ("Replace dynamic syscall dispatch with constant wrapper"))
  (schema-version "1.0")
  (phase seccomp-audit)
  (fix-hint
    (patch (remove-op (op raw-syscall))
           (rationale "dynamic syscall bypasses closed-world seccomp allowlist"))))
```

終了コードは [spec_diagnostic_protocol.md §5](../spec_diagnostic_protocol.md#5-標準終了コード規約-04) に従い **`3`**（セキュリティ／ポリシー違反）とする。

#### 4.2 違反時アクションモード

| オプション | カーネル戻り値 | 用途 |
| :--- | :--- | :--- |
| `--sandbox=kill`（既定） | `SECCOMP_RET_KILL_PROCESS` (`0x80000000`) | 本番実行（`SIGSYS` 終了コード `159`） |
| `--sandbox=errno` | `SECCOMP_RET_ERRNO \| EPERM` (`0x00050001`) | 障害分離・互換検証 |
| `--sandbox=log` | `SECCOMP_RET_LOG` (`0x7FFC0000`) | 監査ログ収集（開発時限定） |

---

### 5. CLI 仕様（将来実装インターフェース）

#### 5.1 静的監査コマンド: `proteus audit --sandbox`

```bash
./bin/proteus audit --sandbox <file.scm> [--diag-format=sexpr]
```

- 出力内容:
  - 静的抽出した許可 syscall 一覧（番号・名称・発生元セクション／関数）
  - 起動専用除外 syscall（例: `158 arch_prctl`）
  - 動的 syscall 検出の有無（検出時は `SECCOMP-DYNAMIC-SYSCALL` を出力し終了コード `3`）
  - cBPF フィルタ命令数（Linux 上限 `BPF_MAXINSNS = 4096` に対する使用率）

#### 5.2 サンドボックス埋め込みビルド: `proteus build --seccomp-sandbox`

```bash
./bin/proteus build --seccomp-sandbox [--sandbox=kill|errno|log] [--allow-syscall=<num>] <file.scm> -o <out>
```

- `--seccomp-sandbox` 指定時のみ `_start` 注入と `.rodata.proteus_seccomp` 出力を有効化し、既定ビルドの既存コード生成には影響を与えない（`make check_scheme_no_diff` 0 diff を維持）。
- `--allow-syscall=<num>` は厳格な非負整数ホワイトリスト検証（CWE-20）を行い、範囲外や非数値は終了コード `1` で拒否する。

---

### 6. Phase 2 引数レベル W^X 制約・AArch64 対応・テスト計画

#### 6.1 Phase 2 引数レベルフィルタ拡張

純粋計算 DSL・プラグイン型バイナリ向けに、syscall 番号だけでなく引数値（`seccomp_data.args[i]`）を検査するオプションを設計に含める。

- **標準入出力限定 (`--sandbox-io=stdio-only`)**: `write (1)` の `args[0]`（`fd`）を `{1, 2}` に、`read (0)` の `args[0]` を `{0}` に限定。
- **W^X 強制 (`--sandbox-wx`)**: `mmap (9)` の `args[2]`（`prot`）および `mprotect (10)` の `args[2]` において `PROT_EXEC (0x4)` ビットが立った要求を拒否。

#### 6.2 AArch64 ターゲット対応

| 項目 | x86-64 Linux | AArch64 Linux |
| :--- | :---: | :---: |
| `AUDIT_ARCH` | `0xC000003E` (`AUDIT_ARCH_X86_64`) | `0xC00000B7` (`AUDIT_ARCH_AARCH64`) |
| `prctl` syscall 番号 | `157` | `167` |
| `seccomp` syscall 番号 | `317` | `277` |
| `exit_group` syscall 番号 | `231` | `94` |
| 命令発行 | `syscall` | `svc #0`（`x8` に番号） |

[src/backends/aarch64/150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm) においても同一の 2 系統集計ロジックと `.rodata.proteus_seccomp` 形式を再利用する。

#### 6.3 検証・テスト計画

1. **単体テスト（集計＆ cBPF エンコーダ）**: 定数伝播抽出・生存スタブ積集合・非定数 `SECCOMP-DYNAMIC-SYSCALL` 拒否・`BPF_MAXINSNS` 超過検出。
2. **E2E 正常系テスト**: `--seccomp-sandbox` 付きでビルドした純粋計算プログラム・標準入出力プログラムが終了コード `0` で正常完了すること。
3. **E2E 遮断テスト（Negative Test）**: 許可リスト外の syscall（例: `getpid` / `openat`）や 32-bit `int 0x80` を実行するテストケースが、`SIGSYS`（終了コード `159` = `128 + 31`）で確実に強制終了されること。
4. **回帰ゲート**: 非サンドボックスビルドにおいて `make check_scheme_no_diff` が 0 diff であること、および QEMU AArch64 スモークテスト（`make test_aarch64_qemu`）が通過すること。

---

## 8. 関連ランタイム・サイズ・移植性拡張（隣接 SSOT との連携）

- **単一スレッド時 Safepoint 消去 ＆ コールドアウトライン化**: 非並行ベアメタルバイナリでのポーリング命令 0 バイト化（[#1373](../issues/closed/1000-1499/1373-perf-single-thread-safepoint-elision-and-budget-poll.md)、正本：[DSN-37](DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)）。
- **ネイティブバイナリ・コードサイズ圧縮**: スローパス共有トランポリン・ループ限定 `.p2align`・32-bit 短縮即値・`--strip` 展開（[#1378](../issues/closed/1000-1499/1378-size-slowpath-trampoline-outlining-p2align-and-short-imm-encoding.md)、正本：[DSN-33-13](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)）。
- **マルチ OS 向け型付き `%osal-*` 境界**: Linux ベアメタル `%raw-syscall` を維持しつつ Portable C 経由で macOS (`kqueue`) / Windows (`Winsock2`) へ展開（[#1331](../issues/closed/1000-1499/1331-portable-c-backend-multi-os-typed-osal-kqueue-winsock2.md)、正本：[DSN-33-13](DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md) / [DSN-38](DSN-38-proteus_http_server_and_network_runtime_architecture.md)）。
