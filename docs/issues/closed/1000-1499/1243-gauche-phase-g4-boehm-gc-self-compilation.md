---
ID: 1243
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Gauche 0.9.15 Phase G4: Boehm GC 8.2.4 自前コンパイルによる外部 `libgc` 依存撤廃 (ID: 1243)

## 1. 概要 / Summary
[DSN-33-47](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G4 として、Gauche 0.9.15 同梱の Boehm GC 8.2.4（`gc/` 配下全ソース）を `bin/proteus-cc` で自前コンパイルし、Boehm GC 単体テスト（`gctest`）通過および外部 `libgc` なしでの `src/gosh` 全 51 コアテストスイート通過を達成する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-47: Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
  - [DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 関連要件:
  - `REQ-FR-02`（[REQ-01-system_requirements.md](../../../requirements/REQ-01-system_requirements.md)）
  - `F-02`（[REQ-02-feature_list.md](../../../requirements/REQ-02-feature_list.md)）
- 前提 Issue: [1242](./1242-gauche-phase-g3-core-check-and-cross-bootstrap-ddc.md)
- 後続 Issue: [1244](../../1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/frontends/c99/lexer.scm](../../../../src/frontends/c99/lexer.scm)・[src/frontends/c99/parser.scm](../../../../src/frontends/c99/parser.scm)・[src/frontends/c99/generated_c99_parser.scm](../../../../src/frontends/c99/generated_c99_parser.scm)・[src/peg/grammars/c99.peg](../../../../src/peg/grammars/c99.peg)（GNU 識別子 `$` 許可、`__int128_t` / `__uint128_t` typedef 登録）
- [x] [src/frontends/c99/sema.scm](../../../../src/frontends/c99/sema.scm)（16B アライン `__int128_t` / `__uint128_t`、GNU ゼロ長配列 `T a[0]`、`__builtin_frame_address(0)` / `__builtin_return_address(0)`）
- [x] [src/frontends/c99/c99_lower_abi.scm](../../../../src/frontends/c99/c99_lower_abi.scm)・[src/frontends/c99/c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)（`%c99-tree-has-alloca?` 拡張、フレーム/リターンアドレス `%inline-asm` Lowering）
- [x] [src/backends/x86_64/140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)・[src/backends/x86_64/140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)（`x86-body-has-c-alloca?` 拡張、x86-64 レッドゾーン違反を解消する `c-tu` 限定フレームホイスティング・`%c-atomic-*` / `%inline-asm` 対応）
- [x] [mk/test_c99.mk](../../../../mk/test_c99.mk)・[Makefile](../../../../Makefile)
- [x] 新規テスト: [tests/c99/test_c99_boehm_gc_compat.scm](../../../../tests/c99/test_c99_boehm_gc_compat.scm)、[tests/c99/test_c99_boehm_gc_compat.sh](../../../../tests/c99/test_c99_boehm_gc_compat.sh)、[tests/c99/test_gauche_boehm_gc.sh](../../../../tests/c99/test_gauche_boehm_gc.sh)

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-416 / CWE-825**（Use-After-Free：保守的 GC ルート見逃し） | LIR/Peephole 最適化が `volatile` アクセスや生存 `ScmObj` のレジスタ・スタック保持を消去・破壊すると、生存中オブジェクトが誤回収される | `132b_c99_mem2reg.scm` / `133a_lir_window_dse.scm` / `143c_x86_peephole_reg_mem.scm` で `volatile` 意味論・callee-saved レジスタ退避（`rbx`, `rbp`, `r12`..`r15`）・スタック可視性を保持する |
| **CWE-362**（Stop-the-World シグナル・スレッド競合） | `pthread_stop_world.c` でのメモリバリア欠如や `asm volatile` 並び替えにより、回収中スレッドがヒープを破壊する | `c99_lower_inline_asm.scm` の `asm volatile("" ::: "memory")` コンパイラバリア、`ucontext_t` / `<signal.h>`、`__atomic_*` フェンスを忠実に Lowering する |
| **CWE-787**（`SIGSEGV` + `sigsetjmp` スタック境界プローブ破損） | `os_dep.c` のスタック境界検出で `sigsetjmp` 越しのローカル変数がレジスタ昇格されると復帰後に値が壊れ誤アドレスを参照する | `132b_c99_mem2reg.scm` が `lower-ctx-needs-setjmp?` を厳守し、`sigsetjmp` / `setjmp` 使用関数の変数を安全にスタック保持する |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1243-gauche-phase-g4-boehm-gc-self-compilation`

1. **Step G4-1: Boehm GC 8.2.4 全 TU のギャップ棚卸し**
   - `gc/` 配下の全コンパイル対象 TU（`alloc.c`, `mark.c`, `mark_rts.c`, `mach_dep.c`, `os_dep.c`, `pthread_stop_world.c`, `pthread_support.c`, `dyn_load.c` 等）を `bin/proteus-cc -c` で一括試行し、FAIL / TIMEOUT を診断コード別に分類する。

2. **Step G4-2: フロントエンド・インライン asm・最適化パスの修正（`c-tu` 限定）**
   - 観測されたギャップに対し、`asm volatile("" ::: "memory")` コンパイラバリア、`__builtin_frame_address(0)` / `__builtin_return_address(0)`、`__attribute__((noinline|constructor|visibility))`、`volatile` 順序保持、`sigsetjmp` 安全な `132b_c99_mem2reg.scm`、および `GC_BUILTIN_ATOMIC` 組み込みを `c-tu` 限定で実装・修正する。

3. **Step G4-3: `libgc.a` 自前ビルドと `gctest` 実証**
   - `proteus-cc` 生成 `.o` 群から `libgc.a` をアーカイブし、Boehm GC 標準の `gctest`（シングルスレッドおよび `pthreads` マルチスレッド）を `proteus-cc` でコンパイル・リンクして PASS させる。

4. **Step G4-4: 外部 `libgc` なし `src/gosh` リンク＆51 スイート再検証**
   - Phase G2/G3 の `proteus-cc` 製 Gauche `src/` オブジェクトと自前 `libgc.a` をリンクして `src/gosh` を生成する。
   - `ldd` / `readelf -d` で外部 `libgc` への依存がゼロであることを確認し、`make -C src check` 全 51 スイートおよび GC ストレス実行を PASS させる。

5. **Step G4-5: 回帰テストと Make ターゲット整備**
   - `tests/c99/test_c99_boehm_gc_compat.scm`（`volatile` / メモリバリア / `__builtin_frame_address` / `sigsetjmp` 越し保持）および `tests/c99/test_gauche_boehm_gc.sh` を作成し、`mk/test_c99.mk` と `Makefile` に登録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Boehm GC 8.2.4（`gc/`）全対象 TU が `bin/proteus-cc -c` で PASS（31/31、FAIL 0 / TIMEOUT 0）すること
- [x] `proteus-cc` でビルドした Boehm GC 単体テスト `gctest`（シングルスレッド・マルチスレッド）が PASS すること
- [x] 外部 `libgc` 依存ゼロ（`ldd` / `readelf -d` で確認済）でリンクした `src/gosh` が `make -C src check` 全 **51/51 テストスイート PASS** すること
- [x] `test_c99_boehm_gc_compat` が 100% PASS すること
- [x] `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が全件 PASS すること

---

## 7. 実証結果 / Verification Results
- **Boehm GC 8.2.4 自前コンパイル ＆ `gctest` (`make test_gauche_boehm_gc`)**:
  - `31/31 TUs`（26 `libgc` + `gcj_mlc`, `backgraph`, `checksums`, `extra/gc`, `tests/test`）が `bin/proteus-cc -c` で **FAIL=0 / TIMEOUT=0**（23s）。
  - Boehm GC 全 31 `.o` の x86-64 レッドゾーン監査（`>0x80` below `%rsp`）: **0 違反**。
  - 自前 `libgc.a`: `397,676 B`。
  - `gctest`（MT・4 marker threads）: **PASS**（280 collections in 73 ms、`Collector appears to work`）。
  - `gctest`（ST・`GC_MARKERS=1`）: **PASS**（259 collections in 93 ms、`Collector appears to work`）。
- **x86-64 レッドゾーン修正（副次発見の根本対処）**:
  - 初回 51 スイート実行時に `system.scm` で 1 件の間欠失敗が発生した原因を追跡し、`140c_x86_layout.scm` の `c-tu-analyze-hoist-frame-body` がリーフ関数（`call-ord == 0` かつ `push-regs == '()`）・`%c-atomic-*`・`%inline-asm` で早期棄却していたことを特定（Boehm GC 31 `.o` 中 9 関数・Gauche コア 91 `.o` 中 8 関数、最大 `vm.o :: run_loop` 6,693 箇所 / `-0x26d0(%rsp)`）。
  - `c-tu` 限定で上記 3 経路のフレームホイスティングを有効化（`%inline-asm` 時は 512 B 正オフセットスクラッチ領域を予約し、`140a_x86_isel.scm` に `inline-asm-hoist-tree` と `scratch-base = 504` を追加）。
  - 再ビルド後、**Gauche コア 91 `.o` + Boehm GC 31 `.o` = 全 122 `.o` でレッドゾーン違反 0 件**を達成し、`system.scm` **5/5 連続 PASS**（各 `126/126`）。
- **ゼロ外部 `libgc` `gosh-proteus` ＆ 51/51 コアテスト**:
  - `build/gauche_proteus_g4/src/gosh-proteus`（`11,126,080 B`）: `ldd` / `readelf -d` 外部 `libgc` ゼロ、`nm` で内部 `GC_init` / `GC_malloc` 確認。
  - `PASS=51/51 FAIL=0 CRASH=0 SKIP=0`（34s、`Total: 21439 tests, 21439 passed, 0 failed, 0 aborted.`、`test-summary-check` exit 0）。
  - マルチスレッド GC ストレステスト（4 threads × 2,000 list allocs + explicit `gc`）: `(1999000 2001000 2003000 2005000)` PASS。
- **回帰・品質ゲート**:
  - `make test_c99_boehm_gc_compat`: Scheme **11/11**、E2E **4/4**（`SIGALRM` 連打下 `redzone_signal_safety` 含む）。
  - `make test_gauche_core_check`: **51/51**（`21,439/21,439`、37s、91 TU 再ビルド 126s）。
  - `make test_c99_generated_parser_freshness` PASS、`test_c99_lexer` **75/75**、`test_c99_parser` **21/21**、`test_c99_peg_grammar` **20/20**、`test_c99_gnu_ext` **22/22**、`test_c99_gauche_g1_compat` **51/51 + 26/26**、`test_c99_gauche_g2_features` **12/12 + 7/7**、`test_c99_gauche_g3_regressions` **13/13 + 6/6**、`test_c_ddc` Tier 1–3 全件 SHA-256 ビット完全一致、`test_proteus_cc_native` PASS（Lua 26/26・`big.lua` 0.98× GCC・19.36×/18.36× vs `gosh`）。
  - `make verify_zero_gauche` PASS、`make lint_sexpr` 669 files PASS、`make test_lint_sexpr` 27/27 PASS、`make test_r7rs_traceability` 100% PASS、`make check_scheme_no_diff` **0 diff**（baseline `563b150`）。
  - `./bootstrap.sh`: `stage2-modular == stage3-modular`（SHA-256: `4654436597e24e7f245f50242a669c58076365579b2c71e40bc6bce71c6145c1`）、`python3 scripts/verify_public_claims.py --sync && --check` PASS。
  - 新ブート済み `bin/proteus-cc` 上で `test_c99_boehm_gc_compat` および `REBUILD_GC_G4=1 make test_gauche_boehm_gc` を再実行し全件 PASS。
