---
ID: 1183
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] x86-64 バックエンド関数単位セクション出力（-ffunction-sections 相当）＆ 初期化分離による --gc-sections リンク時 Tree-Shaking 実効化 (ID: 1183)

## 1. 概要 / Summary

現在 [`Makefile`](../../Makefile) の `LDFLAGS` には `-static --gc-sections` が指定されているが、[`src/backends/x86_64/140d_x86_emit.scm`](../../src/backends/x86_64/140d_x86_emit.scm) がモジュール内の全関数を単一の `.text` セクションへ出力しているため、リンカは `proteus_stdlib*.o` やコンパイラ／AOT 出力内の未使用関数を 1 バイトも除去できない（例: `proteus_stdlib.o` の `.text` 全体 1.24 MB が丸ごとリンクされる）。

さらに、単一の `proteus_stdlib_init` が全ライブラリのトップレベル変数を強参照する初期化構造も `--gc-sections` による未使用コード除去を阻害する。

本 Issue では、x86-64 コード生成器でトップレベル関数単位の `.section .text.<sym>,"ax",@progbits`（`-ffunction-sections` 相当）出力をサポートし、初期化コードのモジュール単位分離（または遅延初期化）および内蔵アセンブラ・リンカ（`144a_x86_assembler.scm` / `elf64_builder.scm`）対応と合わせて、リンク時 Tree-Shaking を実効化する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-12: 階層型パス ＆ 分割コンパイル基盤](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-31: Zero-libc Pure Scheme Bare-Metal Runtime](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [Issue #1150: 段階 3 ライブラリ単位 `.ubc`/`.ucng` キャッシュ ＆ AOT 分割 `.o` リンク (関連)](1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [Issue #1182: `PROTEUS_STD_LIBS` 最小カーネル層 2 層分割 (先行関連)](1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)（関数単位 `.section .text.<sym>,"ax",@progbits` 出力オプション／実装）
- [ ] [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（`proteus_stdlib_init` 強参照解消と初期化フック設計）
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm), [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)（複数 `.text.*` セクションのアセンブル・内蔵 `--ld` 到達可能性 GC 整合）
- [ ] [build.mk](../../mk/build.mk), [driver.scm](../../src/driver/driver.scm)（AOT 出力・`build/lint_sexpr` 等のセクション GC 検証適用）
- [ ] `tests/backend/` / `tests/compiler/`（未使用関数が ELF から除去されることおよび GC ルート／`proteus_symtab_sec`・`proteus_globals_sec` 非破壊の検証テスト）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1183-enable-per-function-text-sections-and-gc-sections-tree-shaking`

1. （`polish-issue` にて `proteus_globals_sec` / `proteus_symtab_sec` / `.init_array`・GC ルート登録・内蔵 `--ld` の `SHF_ALLOC` セクション生存規則との安全設計を確定する）
2. `140d_x86_emit.scm` に関数単位 `.text.<sym>` 出力を実装し、GNU `as`/`ld --gc-sections` および内蔵 `--as`/`--ld` の双方でビット一致・実行正当性を確認する。
3. `proteus_stdlib_init` の一括初期化による全関数強参照を解消し、最小 AOT バイナリ（Hello World / `build/lint_sexpr` 等）で未使用ライブラリ関数が確実に除去されることを `nm` / `readelf -S` / バイナリサイズ比較で検証する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] 関数単位 `.text.<sym>` 出力と `--gc-sections` により、AOT 出力バイナリから未参照の標準ライブラリ関数が除去され、バイナリサイズが有意に削減されること。
- [ ] `proteus_globals_sec` / `proteus_symtab_sec` / DWARF / GC ルート走査・例外・継続に退行がないこと。
- [ ] GNU ツールチェーンおよび内蔵 `--as` / `--ld`（`./bootstrap.sh` 3-stage `stage2 == stage3` 含む）の双方で `make test_differential_elf`, `make test_fast`, `make test_r7rs_aot`, `make verify_zero_gauche`, `make lint_sexpr`, `bash .githooks/pre-commit` が PASS すること。
