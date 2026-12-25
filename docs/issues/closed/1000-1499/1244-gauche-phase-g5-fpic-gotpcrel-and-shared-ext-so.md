---
ID: 1244
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-26
---

# [FEAT/ENH] Gauche 0.9.15 Phase G5: `-fPIC`（`GOTPCREL`）・`-shared` 拡張および `libgauche-0.98.so` / `ext/*.so` 完全ビルド (ID: 1244)

## 1. 概要 / Summary
[DSN-33-47](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G5 として、x86-64 ELF バックエンドに完全な `-fPIC`（`R_X86_64_REX_GOTPCRELX` / `R_X86_64_GOTPCREL`、`R_X86_64_PLT32`、`.rodata` 相対オフセットジャンプテーブルによる `DT_TEXTREL` ゼロ）および `-shared` 共有ライブラリ（`ET_DYN`）リンク支援を実装し、`libgauche-0.98.so` と `ext/`（`gauche.uvector`, `gauche.process` 等）の動的拡張モジュール完全ビルドを達成する。

### 現行実装のギャップ確認（調査済）
- `src/backends/common/elf64_builder.scm`（L3265）はすでに `R_X86_64_GOTPCREL` (9) / `GOTPCRELX` (41) / `REX_GOTPCRELX` (42) の**適用側**を実装済み。
- 一方、`src/backends/x86_64/144a_x86_assembler.scm`（L4503-4515）の発行可能リロケーションは `PLT32` (4) / `PC32` (2) / `64` (1) / `32` (10) / `32S` (11) のみで、`@GOTPCREL` 発行および `.long symA - symB` ラベル差分式が未実装。
- `src/backends/x86_64/140c_x86_layout.scm`（L747）および `140a_x86_isel.scm`（L595）の `c-tu` スイッチジャンプテーブルは `.data` `.quad` 絶対アドレスであり、`-fPIC` 下では `.rodata` 相対オフセット化が必要。
- `src/driver/c_driver.scm` では `*x86-no-pie*`（L408-413）のみ切替えており、PIE と共有ライブラリ向け `-fPIC`（GOT 経由シンボル間置・相対 JT）のフラグ分離が未実装。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-47: Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](../../../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
  - [DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 関連要件:
  - `REQ-FR-02`（[REQ-01-system_requirements.md](../../../requirements/REQ-01-system_requirements.md)）
  - `F-02`（[REQ-02-feature_list.md](../../../requirements/REQ-02-feature_list.md)）
- 前提 Issue: [1243](./1243-gauche-phase-g4-boehm-gc-self-compilation.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/driver/c_driver.scm](../../../../src/driver/c_driver.scm)（`*x86-fpic*` 分離、`__PIC__`/`__pic__`、`%c-drv-validate-wl-arg!` CWE-78/22、`-o` CWE-22、`-shared` リンク時 `-no-pie` 抑止）
- [x] [src/core/c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（`*x86-no-pie*`, `*x86-fpic*` エクスポート）
- [x] [src/frontends/c99/sema.scm](../../../../src/frontends/c99/sema.scm)（GNU `sizeof(fn_type) == 1`、C99/GNU `__func__` / `__FUNCTION__` / `__PRETTY_FUNCTION__`）
- [x] [src/backends/x86_64/140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)（`*x86-fpic*`、`%code-ref`/`%global-addr` `@GOTPCREL`、Tier-2 相対 JT）
- [x] [src/backends/x86_64/140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)（`emit-x86-switch-jump-tables-list!` `.rodata` `.long` 相対オフセット表）
- [x] [src/backends/x86_64/143c_x86_peephole_reg_mem.scm](../../../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)（`x86-raw-reg-indirect-jmp?` / `x86-match-pic-jt-tail` による `jmp r11` 誤認修正）
- [x] [src/backends/x86_64/144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm)（`@GOTPCREL` / `@PLT` パース、`R_X86_64_REX_GOTPCRELX` (42) / `R_X86_64_GOTPCREL` (9) 発行、クロスセクション `sym_diff32`）
- [x] [mk/test_c99.mk](../../../../mk/test_c99.mk)・[Makefile](../../../../Makefile)
- [x] 新規テスト: [tests/c99/test_c99_fpic_shared.scm](../../../../tests/c99/test_c99_fpic_shared.scm)、[tests/c99/test_c99_fpic_shared.sh](../../../../tests/c99/test_c99_fpic_shared.sh)、[tests/c99/test_gauche_fpic_ext.sh](../../../../tests/c99/test_gauche_fpic_ext.sh)

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-123 / `DT_TEXTREL` 排除** | 共有ライブラリ内で絶対アドレス再配置が残ると書き込み可能コード領域（`TEXTREL`）が生じ、RELRO や ASLR の防御効果が低下する | `-fPIC` 下では `140c_x86_layout.scm` の `.data` `.quad` テーブルを `.rodata` 32bit 相対 `.long <target> - <jt_lbl>` へ置換し、`readelf -d` で `TEXTREL` ゼロを検証する |
| **CWE-78 / CWE-22**（`-shared` / `-Wl,` インジェクション・パストラバーサル） | カンマ分割される `-Wl,-soname,...` や `-Wl,-rpath,...` 経由でシェルメタ文字や不正出力先が渡される可能性がある | 分割後の全 `-Wl,` トークンに `c99-assert-safe-arg!`、`-o` 出力先に `diagnostic-safe-output-path?` を適用し、ホストリンカ起動は `process-exec` 配列引数渡しを厳守する |
| **CWE-426**（信頼できないライブラリ検索パス） | 暗黙に `.` や `/tmp` 等の相対/共有 `RPATH` を埋め込むと共有ライブラリハイジャックの原因となる | `c_driver.scm` が明示指定外の `RPATH` を一切注入しないことを保証する |
| **Scheme コード生成不変性** | `-fPIC` 変更が通常 Scheme AOT のコード生成を変化させると既存バイナリ検証が崩れる | `*x86-fpic*` を `*x86-no-pie*` から分離し、GOT / 相対 JT 生成を `(and (eq? (car *backend-gc-mode*) 'c-tu) (car *x86-fpic*))` に厳密限定（`make check_scheme_no_diff` 0 diff 維持） |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1244-gauche-phase-g5-fpic-gotpcrel-and-shared-ext-so`

1. **Step G5-1: `*x86-fpic*` フラグ分離とシンボル結合属性伝播**
   - `src/backends/x86_64/140a_x86_isel.scm` に `*x86-fpic*` を新設し、`src/driver/c_driver.scm` L412 の `-fPIC` / `-fpic` / `-fno-pic` から配線する。
   - `sema.scm` → `c99_lower_mir.scm` → `lower_to_lir.scm` で TU 内閉鎖（`static`）か外部公開／シンボル間置可能かを識別し LIR へ伝播する。

2. **Step G5-2: `@GOTPCREL` / `@PLT` コード生成とアセンブラ対応**
   - `140a_x86_isel.scm` の `%global-addr` / `%global-ref` / `%global-set!` および関数アドレス取得を、`(and (eq? (car *backend-gc-mode*) 'c-tu) (car *x86-fpic*))` かつ非 `static` 外部シンボルの場合に `mov reg, qword ptr [rip + sym@GOTPCREL]` へ切り替える。
   - `144a_x86_assembler.scm` に `@GOTPCREL` / `@PLT` オペランド解析を追加し、L4503-4515 に `R_X86_64_REX_GOTPCRELX` (42) / `R_X86_64_GOTPCREL` (9) の `SHT_RELA` 発行を追加して、`elf64_builder.scm` L3265 側と結合検証する。

3. **Step G5-3: `.rodata` PC 相対ジャンプテーブルの実装**
   - `140a_x86_isel.scm` L595 および `140c_x86_layout.scm` L747 で、`(and (eq? (car *backend-gc-mode*) 'c-tu) (car *x86-fpic*))` 時に `.rodata` の 32bit 相対オフセット表（`.long .L_bb - .L_jt`）と `lea` / `movsxd` / `add` / `jmp` 列へ切り替える。
   - `144a_x86_assembler.scm` に `.long symA - symB` 同一セクション内ラベル差分式の解決を追加する。

4. **Step G5-4: `-shared` / `-Wl,` リンカ連携の完成**
   - `src/driver/c_driver.scm` の `c-link-objects`（L1632, L1869-1910）で `-shared` 指定時に `-no-pie` を抑止し、サニタイズ済み `-Wl,` オプション（`-soname`, `-rpath`, `--as-needed` 等）をホスト `ld` へ安全転送する。

5. **Step G5-5: `libgauche-0.98.so`・動的 `src/gosh`・`ext/*.so` ビルド**
   - `bin/proteus-cc -fPIC -shared` で `libgauche-0.98.so`、動的リンク版 `src/gosh`、および `ext/*.so`（`gauche.uvector`, `gauche.process`, `gauche.threads` 等）をビルドする。
   - `readelf -d` で全 `.so` の `TEXTREL` ゼロを確認し、`src/gosh` からの動的ロード・動作確認および `make -C src check`（51 スイート）を実行する。

6. **Step G5-6: 回帰テストと Make ターゲット整備**
   - `tests/c99/test_c99_fpic_shared.scm` / `.sh`（`.so` 間グローバル参照・シンボル間置・PIC ジャンプテーブル・`dlopen`/`dlsym`・`readelf` リロケーション/`TEXTREL` 検査・CWE-78/22 負例）を追加し、`mk/test_c99.mk` と `Makefile` に `test_c99_fpic_shared` を登録する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_c99_fpic_shared`（外部グローバル GOT 参照・シンボル間置・相対 JT・`dlopen`/`dlsym`・`TEXTREL` ゼロ・CWE-78/22 負例）が 100% PASS すること
- [x] `proteus-cc -fPIC -shared` で `libgauche-0.98.so` および `ext/*.so`（`gauche.uvector`, `gauche.process` 等計 13 モジュール）がビルドでき、`readelf -d` で `TEXTREL` が 0 件であること
- [x] 動的拡張込みの `src/gosh` が `gauche.uvector` / `gauche.process` をロード・実行でき、`make -C src check` 全 **51/51 テストスイート PASS** すること
- [x] `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が全件 PASS すること

---

## 7. 実証結果 / Verification Results
- **`make test_c99_fpic_shared`**:
  - Scheme **32/32 PASS**（`*x86-fpic*` / `*x86-no-pie*` 分離、`__PIC__`/`__pic__`、`@GOTPCREL`、`.rodata` `.long` 相対 JT、`R_X86_64_REX_GOTPCRELX` (42) / `PC32` (2) / `PLT32` (4)、CWE-78/22 負例 6 件）。
  - E2E **8/8 PASS**（`readelf -rW` リロケーション検査、`libpic_a.so.0` / `libpic_b.so.0` 0 `TEXTREL`・有効 `SONAME`・0 暗黙 `RPATH`、`.so` 間 GOT グローバル更新＆関数ポインタ一致、16-case PIC JT、`LD_PRELOAD` シンボル間置、`dlopen`/`dlsym`、`pic_sw_varargs` PIC JT 越し引数保持、CWE-78/22 CLI 拒否）。
- **`make test_gauche_fpic_ext`（新ブート済み `bin/proteus-cc` 上）**:
  - Boehm GC PIC **26/26 TU**（`libgc_pic.a` `398,564 B`、17s）および Gauche コア PIC **90/90 TU**（112s）ビルド成功。
  - `build/gauche_proteus_g5/src/libgauche-0.98.so.0.15`（`13,855,016 B`）: **0 `TEXTREL`**、有効 `SONAME`、**外部 `libgc` 依存ゼロ**。
  - 動的 `gosh`（`44,944 B`）: `ldd` で `libgauche-0.98.so.0` 結合、外部 `libgc` ゼロ。
  - 全 **13/13 `ext/*.so`**（`gauche--{collection,sequence,dictionary,parameter,process,hook,record,generator,bitvector,fcntl}.so`, `gauche--uvector.so` [`3,637,800 B`], `binary--io.so`, `rfc--sha.so`）: すべて **0 `TEXTREL`**。
  - 動的拡張スモーク（`uvector`, `process`, `fcntl`, `bitvector`, `generator`, `binary.io`, `rfc.sha`）: **PASS**。
  - `ext/gauche/test-process.scm`: **PASS**。
  - 補足診断 `ext/uvector/test.scm`: **3,000/3,010 PASS**（残り 10 件は Phase G2 由来の既存 `c64`/`c128` `_Complex` 境界ケース）。
  - 動的 `gosh` コアテスト: **51/51 PASS**（`Total: 21439 tests, 21439 passed, 0 failed, 0 aborted.`、38s、`test-summary-check` exit 0）。
- **副次修正**:
  - `src/backends/x86_64/143c_x86_peephole_reg_mem.scm`: `jmp r11` をテールコールと誤認して `vprintf_pass1` の `va_list` 引数ストアを削除していた deadness DFS 3 箇所 + `x86-swg` を修正。
  - `src/frontends/c99/sema.scm`: GNU `sizeof(fn_type) == 1`（厳格 `-std=c99` は `C99-LAY-001` 維持）および C99/GNU `__func__` / `__FUNCTION__` / `__PRETTY_FUNCTION__` を追加。
- **回帰・品質ゲート**:
  - `test_c99_struct_union_layout` **89/89**、`test_c99_boehm_gc_compat` **11/11 + 4/4**、`test_c99_gauche_g1_compat` **51/51 + 26/26**、`test_c99_gauche_g2_features` **12/12 + 7/7**、`test_c99_gauche_g3_regressions` **13/13 + 6/6**、`test_c99_gnu_ext` **22/22**、`test_c99_generated_parser_freshness` PASS、`test_c99_lexer` **75/75**、`test_c99_parser` **21/21**、`test_c99_peg_grammar` **20/20**。
  - `make verify_zero_gauche` PASS、`make lint_sexpr` 669 files PASS、`make test_lint_sexpr` **27/27** PASS、`make test_r7rs_traceability` 100% PASS、`make check_scheme_no_diff` **0 diff**（baseline `953b891`）。
  - `./bootstrap.sh`: `stage2-modular == stage3-modular`（SHA-256: `7c725398dcaeec255bcd9f792e794891c5aaa0fbf2c5e0658746096fa00712e2`）、`python3 scripts/verify_public_claims.py --sync && --check` PASS。
