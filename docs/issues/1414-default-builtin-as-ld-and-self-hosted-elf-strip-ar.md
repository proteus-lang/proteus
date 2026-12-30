---
ID: 1414
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] mk/build.mk の内蔵 --as / --ld 既定化 ＆ 自前 ELF strip・ar アーカイバ実装による脱 GNU binutils (ID: 1414)

## 1. 概要 / Summary
`bootstrap.sh --pure-tools` では既に内蔵 x86-64 アセンブラ（`144a_x86_assembler.scm`）と ELF64 静的リンカ（`144_backend_x86_elf.scm`）を用いて GNU `as` / `ld` なしでブートストラップ可能になっている。しかし、`mk/build.mk` の通常ビルドは依然として GNU `as` / `ld` が既定であり、また `strip` / `objcopy` / `ar`（`.a` 静的アーカイブ生成・読取）についても外部 GNU binutils 依存が残っている。

本 Issue では通常ビルドの `--as` / `--ld` 既定化と、自前 ELF `strip`（非 alloc / デバッグ・シンボルテーブル除去）および `ar`（UNIX `!<arch>\n` 形式の読み書き）の Scheme 実装を行い、GNU binutils からの脱却を推進する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [src/backends/x86_64/144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
  - [src/backends/x86_64/144_backend_x86_elf.scm](../../src/backends/x86_64/144_backend_x86_elf.scm)
  - [src/backends/aarch64/154a_aarch64_assembler.scm](../../src/backends/aarch64/154a_aarch64_assembler.scm)
  - [src/backends/aarch64/154_backend_aarch64_elf.scm](../../src/backends/aarch64/154_backend_aarch64_elf.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/backends/x86_64/144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] [src/backends/x86_64/144_backend_x86_elf.scm](../../src/backends/x86_64/144_backend_x86_elf.scm)
- [ ] [src/backends/aarch64/154a_aarch64_assembler.scm](../../src/backends/aarch64/154a_aarch64_assembler.scm)
- [ ] [src/backends/aarch64/154_backend_aarch64_elf.scm](../../src/backends/aarch64/154_backend_aarch64_elf.scm)
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)
- [ ] [Makefile](../../Makefile)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [mk/bootstrap.mk](../../mk/bootstrap.mk)
- [ ] [bootstrap.sh](../../bootstrap.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1414-default-builtin-as-ld-and-self-hosted-elf-strip-ar`

1. （`/polish-issue` にて `mk/build.mk` 内の GNU `as`/`ld` 全呼び出し箇所、内蔵 `--as`/`--ld` の未対応ディレクティブ・性能差、および自前 `strip` / `ar` の CLI・フォーマット仕様を精査する。）
2. `mk/build.mk` の既定アセンブラ・リンカを内蔵 `--as` / `--ld` へ段階移行する（ホスト GNU binutils 選択フラグは比較検証・緊急フォールバック用に維持可）。
3. ELF64 の非 alloc セクション・シンボルテーブル除去を行う簡易 `strip` と、UNIX `!<arch>\n` 形式の `ar` 読み書き機能を Scheme で実装し、`144_backend_x86_elf.scm` / `driver.scm` へ統合する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] GNU binutils（`as` / `ld` / `strip` / `ar`）を `PATH` から遮断した環境で、主要ビルドおよび 3 段階ブートストラップ（`stage2 == stage3` ビット完全一致）が PASS すること
- [ ] 自前 `strip` / `ar` の出力が ELF64 仕様・UNIX `ar` 形式に準拠し、既存テスト・バイナリサイズ予算・性能回帰閾値を満たすこと
- [ ] `bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、および `make test_verify_regression` が PASS すること
