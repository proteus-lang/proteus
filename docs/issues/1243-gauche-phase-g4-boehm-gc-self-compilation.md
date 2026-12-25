---
ID: 1243
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] Gauche 0.9.15 Phase G4: Boehm GC 8.2.4 自前コンパイルによる外部 `libgc` 依存撤廃 (ID: 1243)

## 1. 概要 / Summary
[DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G4 として、Gauche 0.9.15 同梱の Boehm GC 8.2.4（`gc/` 配下全ソース）を `bin/proteus-cc` で自前コンパイルし、Boehm GC 単体テスト（`gctest`）通過および外部 `libgc` なしでの `src/gosh` 全 51 コアテストスイート通過を達成する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-47: Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
  - [DSN-33-13](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 関連要件:
  - `REQ-FR-02`（[REQ-01-system_requirements.md](../requirements/REQ-01-system_requirements.md)）
  - `F-02`（[REQ-02-feature_list.md](../requirements/REQ-02-feature_list.md)）
- 前提 Issue: [1242](1242-gauche-phase-g3-core-check-and-cross-bootstrap-ddc.md)
- 後続 Issue: [1244](1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/frontends/c99/preprocessor.scm](../../src/frontends/c99/preprocessor.scm)・[src/frontends/c99/parser.scm](../../src/frontends/c99/parser.scm)・[src/frontends/c99/sema.scm](../../src/frontends/c99/sema.scm)（GNU 属性・組み込み関数・`<signal.h>` / `ucontext_t` 互換）
- [ ] [src/frontends/c99/c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm)・[src/frontends/c99/c99_lower_inline_asm.scm](../../src/frontends/c99/c99_lower_inline_asm.scm)（`asm volatile("" ::: "memory")`、`GC_BUILTIN_ATOMIC`、`volatile` 順序保証）
- [ ] [src/lir/132b_c99_mem2reg.scm](../../src/lir/132b_c99_mem2reg.scm)・[src/lir/133a_lir_window_dse.scm](../../src/lir/133a_lir_window_dse.scm)（`sigsetjmp` 保護・保守的ルート生存保証）
- [ ] [src/backends/x86_64/140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)・[src/backends/x86_64/143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)（callee-saved レジスタ退避・スタック走査整合）
- [ ] [mk/test_c99.mk](../../mk/test_c99.mk)・[Makefile](../../Makefile)
- [ ] 新規テスト（本 Issue 実装時に作成）: `tests/c99/test_c99_boehm_gc_compat.scm`、`tests/c99/test_gauche_boehm_gc.sh`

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
- [ ] Boehm GC 8.2.4（`gc/`）全対象 TU が `bin/proteus-cc -c` で PASS（FAIL 0 / TIMEOUT 0）すること
- [ ] `proteus-cc` でビルドした Boehm GC 単体テスト `gctest`（シングルスレッド・マルチスレッド）が PASS すること
- [ ] 外部 `libgc` 依存ゼロ（`ldd` / `readelf -d` で確認済）でリンクした `src/gosh` が `make -C src check` 全 **51/51 テストスイート PASS** すること
- [ ] `test_c99_boehm_gc_compat` が 100% PASS すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が全件 PASS すること
