---
ID: 1260
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] CPython 3.12 Phase P4: 動的拡張モジュール (.so)・ELF TLS (_Thread_local/__thread)・Computed Goto (&&label / goto *) 実装と性能実証 (ID: 1260)

## 1. 概要 / Summary
CPython 3.12 の完全なエコシステム互換性とインタプリタ実行性能を達成するため、高度な C11 / GNU ランタイム・コード生成機能（ELF TLS・Computed Goto）を実装し、動的拡張モジュール（`*.cpython-*.so`）のビルド・ロードおよび GCC 版との性能比較実証を行う。

主な対象機能:
- ELF Thread-Local Storage（`_Thread_local` / `__thread`）: `.tdata` / `.tbss`（`SHF_TLS`）、`STT_TLS` シンボル、x86-64 Local-Exec（`%fs:sym@TPOFF`, `R_X86_64_TPOFF32`）および `-fPIC` Initial-Exec（`sym@GOTTPOFF(%rip)`, `R_X86_64_GOTTPOFF`）。
- Computed Goto（`&&label` / `goto *expr`）: LIR `%blockaddr` / `%indirect-br` の追加と Braun SSA・Peephole CFG エッジ保全、x86-64 `lea [rip + .Llabel]` / `jmp *reg` による CPython `--with-computed-gotos`（`Python/ceval.c`）対応。
- 動的拡張モジュール（`*.cpython-*.so`）: 既存 `-fPIC` / `-shared` 基盤（Issue #1244）を活用し、0 `TEXTREL` で主要拡張モジュールをビルド・`import` 実証し、`python_proteus` vs `python_gcc` ベンチマークベースラインを記録する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-49 Proteus CPython 3.12 (C11) コンパイル設計書（Phase P0 実測ベースライン）](../case_studies/CS-03-cpython_312_c11_compilation.md)
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1244 (Gauche Phase G5: `-fPIC`/`GOTPCREL`/`-shared` 基盤)](./closed/1000-1499/1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so.md)
  - [Issue #1259 (Phase P3: コア `libpython` ＆ `python` 実行ファイルビルドと基本回帰実証)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)

- **Phase P0 実測からのフィードバック（[#1256](./closed/1000-1499/1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)）**: `Python/pystate.c:75` が `HAVE_THREAD_LOCAL` 未定義により `#error "no supported thread-local variable storage classifier"`（`C99-CPP-002`）で停止することを確認済み。本 Phase の ELF TLS（`_Thread_local` / `__thread`）実装および `Include/pyport.h:668` との整合が根本解決となる。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [c99.peg](../../src/peg/grammars/c99.peg)
- [ ] [parser.scm](../../src/frontends/c99/parser.scm)
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)
- [ ] [lir_lang.scm](../../src/lir/lir_lang.scm)
- [ ] [132_lir_braun_ssa.scm](../../src/lir/132_lir_braun_ssa.scm)
- [ ] [133_lir_peephole.scm](../../src/lir/133_lir_peephole.scm)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)
- [ ] [143_backend_x86_peephole.scm](../../src/backends/x86_64/143_backend_x86_peephole.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] [144_backend_x86_elf.scm](../../src/backends/x86_64/144_backend_x86_elf.scm)
- [ ] [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [tests/c99/](../../tests/c99/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1260-cpython-phase-p4-ext-so-elf-tls-computed-goto`

> （`polish-issue` フェーズで詳細化予定）

1. `_Thread_local` / `__thread` のフロントエンド・ELF セクション（`.tdata` / `.tbss`, `SHF_TLS`, `STT_TLS`）・x86-64 再配置（`TPOFF32` / `GOTTPOFF`）を実装する。
2. Computed Goto（`&&label` / `goto *expr`）のフロントエンド・LIR（`%blockaddr` / `%indirect-br`）・SSA/Peephole CFG 保全・x86-64 コード生成および Pass 160 Portable C バックエンド同期を実装する。
3. CPython 3.12 を `--with-computed-gotos` でビルドし、主要動的拡張モジュール（`*.cpython-*.so`, 0 `TEXTREL`）のビルド・`import` を実証する。
4. `python_proteus` vs `python_gcc` の性能ベースラインを計測・記録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `_Thread_local` / `__thread`（静的リンクおよび `-fPIC`）の単体・マルチスレッド E2E テストが PASS すること
- [ ] Computed Goto テストおよび CPython `--with-computed-gotos` ビルドが PASS すること
- [ ] 主要 CPython 動的拡張 `.so`（0 `TEXTREL`）のロード・動作検証が PASS すること
- [ ] `python_proteus` vs `python_gcc` 性能ベースラインが記録され、全品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `check_scheme_no_diff` / `./bootstrap.sh`）が PASS すること
