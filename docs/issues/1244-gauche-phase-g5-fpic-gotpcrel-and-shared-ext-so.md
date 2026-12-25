---
ID: 1244
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] Gauche 0.9.15 Phase G5: `-fPIC`（`GOTPCREL`）・`-shared` 拡張および `libgauche-0.98.so` / `ext/*.so` 完全ビルド (ID: 1244)

## 1. 概要 / Summary
[DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G5 として、x86-64 ELF バックエンドに完全な `-fPIC`（`R_X86_64_REX_GOTPCRELX` / `R_X86_64_GOTPCREL`、`R_X86_64_PLT32`、`.rodata` 相対オフセットジャンプテーブルによる `DT_TEXTREL` ゼロ）および `-shared` 共有ライブラリ（`ET_DYN`）リンク支援を実装し、`libgauche-0.98.so` と `ext/`（`gauche.uvector`, `gauche.process` 等）の動的拡張モジュール完全ビルドを達成する。

### 現行実装のギャップ確認（調査済）
- `src/backends/common/elf64_builder.scm`（L3265）はすでに `R_X86_64_GOTPCREL` (9) / `GOTPCRELX` (41) / `REX_GOTPCRELX` (42) の**適用側**を実装済み。
- 一方、`src/backends/x86_64/144a_x86_assembler.scm`（L4503-4515）の発行可能リロケーションは `PLT32` (4) / `PC32` (2) / `64` (1) / `32` (10) / `32S` (11) のみで、`@GOTPCREL` 発行および `.long symA - symB` ラベル差分式が未実装。
- `src/backends/x86_64/140c_x86_layout.scm`（L747）および `140a_x86_isel.scm`（L595）の `c-tu` スイッチジャンプテーブルは `.data` `.quad` 絶対アドレスであり、`-fPIC` 下では `.rodata` 相対オフセット化が必要。
- `src/driver/c_driver.scm` では `*x86-no-pie*`（L408-413）のみ切替えており、PIE と共有ライブラリ向け `-fPIC`（GOT 経由シンボル間置・相対 JT）のフラグ分離が未実装。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-47: Proteus Gauche 0.9.15 コンパイル ＆ クロス・ブートストラップ実証アーキテクチャ設計書](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
  - [DSN-33-13](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 関連要件:
  - `REQ-FR-02`（[REQ-01-system_requirements.md](../requirements/REQ-01-system_requirements.md)）
  - `F-02`（[REQ-02-feature_list.md](../requirements/REQ-02-feature_list.md)）
- 前提 Issue: [1243](1243-gauche-phase-g4-boehm-gc-self-compilation.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/driver/c_driver.scm](../../src/driver/c_driver.scm)（`-fPIC`/`-fpic`/`-fno-pic` 分離、`c-link-objects` L1632・L1869-1910 の `-shared` / `-Wl,` 転送）
- [ ] [src/frontends/c99/sema.scm](../../src/frontends/c99/sema.scm)・[src/frontends/c99/c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm)・[src/frontends/c99/lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)（`static` ローカル束縛 vs 外部公開/間置可能シンボル属性の LIR 伝播）
- [ ] [src/backends/x86_64/140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)（`*x86-fpic*`、`%global-addr`/`%global-ref`/`%global-set!` GOT 経由、Tier-2 相対 JT）
- [ ] [src/backends/x86_64/140c_x86_layout.scm](../../src/backends/x86_64/140c_x86_layout.scm)（L747 `emit-x86-switch-jump-tables-list!` の `.rodata` `.long` 相対オフセット表）
- [ ] [src/backends/x86_64/140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)（PIC ディレクティブ・シンボル出力整合）
- [ ] [src/backends/x86_64/144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)（`@GOTPCREL` / `@PLT` パース、`R_X86_64_REX_GOTPCRELX` (42) / `R_X86_64_GOTPCREL` (9) 発行、`.long symA - symB`）
- [ ] [src/backends/common/elf64_builder.scm](../../src/backends/common/elf64_builder.scm)（L3265 `GOTPCREL`/`GOTPCRELX`/`REX_GOTPCRELX` 適用側との結合検証）
- [ ] [mk/test_c99.mk](../../mk/test_c99.mk)・[Makefile](../../Makefile)
- [ ] 新規テスト（本 Issue 実装時に作成）: `tests/c99/test_c99_fpic_shared.scm`、`tests/c99/test_c99_fpic_shared.sh`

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
- [ ] `make test_c99_fpic_shared`（外部グローバル GOT 参照・シンボル間置・相対 JT・`dlopen`/`dlsym`・`TEXTREL` ゼロ・CWE-78/22 負例）が 100% PASS すること
- [ ] `proteus-cc -fPIC -shared` で `libgauche-0.98.so` および `ext/*.so`（`gauche.uvector`, `gauche.process` 等）がビルドでき、`readelf -d` で `TEXTREL` が 0 件であること
- [ ] 動的拡張込みの `src/gosh` が `gauche.uvector` / `gauche.process` をロード・実行でき、`make -C src check` 全 **51/51 テストスイート PASS** すること
- [ ] `make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が全件 PASS すること
