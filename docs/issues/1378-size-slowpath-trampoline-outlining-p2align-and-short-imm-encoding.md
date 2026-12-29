---
ID: 1378
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] ネイティブバイナリ・コードサイズ圧縮（スローパス共有トランポリン集約・ループ限定 .p2align・32-bit 短縮即値エンコード・strip / 分割 .o/.sbi 展開） (ID: 1378)

## 1. 概要 / Summary
Proteus のセルフホストネイティブバイナリ（`bin/proteus-boot` 約 12.8 MB）および生成実行ファイルの `.text` サイズ・L1 I-Cache 密度について、実コード監査（[129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm), [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm), [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)）から以下の即効削減余地が確認されている。

1. **スローパスの各地点インライン重複**: 算術オーバーフローや GC 割付上限超過時の退避・引数セット・ランタイム呼出しコードが各演算地点にそのまま展開されており、`.text` サイズの大きな割合を占めている。
2. **不要な `.p2align` NOP パディング**: 関数先頭・ループヘッダ以外の非ホット内部ラベルにも `.p2align 4` / `.p2align 3` が挿入され、不要な `nop` バイトが蓄積している。
3. **64-bit 即値ロードの冗長エンコード**: 符号なし 32-bit 範囲に収まる即値ロード（例：`0` → `xor eax, eax`、`0..2^32-1` → `mov r32, imm32`）が 10 バイトの `movabs r64, imm64` として出力されている箇所が残っている。
4. **バイナリ `strip`・分割 `.o`/`.sbi` 展開**: リリース／出荷ビルド向け `--strip`（`.symtab`/`.strtab` 除去、`--keep-symtab` 監査フラグと排他制御）と、最小カーネル＋ライブラリ別分割 `.o`/`.sbi` リンクの標準ライブラリ全体への横展開が未完。

本 Issue ではこれら 4 施策を一括導入し、性能向上（L1 I-Cache ヒット率改善）とバイナリサイズ大幅削減を両立する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械 LIR・マルチターゲットバックエンドアーキテクチャ](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1182 (Split Std Libs into Minimal Kernel & Extra Layers)](./closed/1000-1499/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers.md)
  - [Issue #1183 (Per-Function .text Sections & --gc-sections Tree-Shaking)](./closed/1000-1499/1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)
  - [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)
  - [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)
  - [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- 連携 Issue:
  - [Issue #1301 (最適化基盤 Phase O5: 宣言的 Peephole)](./closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)
  - [Issue #1373 (単一スレッド時 Safepoint 消去 ＆ コールドアウトライン化)](./1373-perf-single-thread-safepoint-elision-and-budget-poll.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)
- [ ] [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)
- [ ] [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] `tests/backend/test_binary_code_size_compression.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1378-binary-code-size-compression`

> （`polish-issue` フェーズで詳細化予定）

1. [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm) で `mov r64, 0` → `xor r32, r32`（フラグ非生存時）、および `0 <= imm <= 0xFFFFFFFF` の `movabs r64, imm` → `mov r32, imm32`（5〜6 バイト短縮、暗黙ゼロ拡張利用）を徹底する。
2. [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm) の `.p2align` 出力を関数先頭およびバックエッジを持つループヘッダのみに限定し、不要な NOP パディングを削減する。
3. GC 起動・算術オーバーフローの定型スローパスを関数末尾のコールド領域／共有スタブトランポリンへ集約し、あわせて出荷ビルド用 `--strip` と分割 `.o`/`.sbi` ライブラリリンクの残存ライブラリ横展開を実施する（`--keep-symtab` 時は従来通りシンボル保持）。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `bin/proteus-boot` および代表ベンチマーク ELF バイナリの `.text` サイズ・総ファイルサイズが有意に削減されること
- [ ] 32-bit 短縮エンコード（フラグ生存性保護含む）および共有スローパストランポリンで全回帰テスト・GC ストレス・オーバーフロー昇格テストが 100% PASS すること
- [ ] `--strip` と `--keep-symtab` の排他・監査動作（`test_dual_mode_sld` 含む）がすべて PASS すること
- [ ] `make test_r7rs_aot`、`make test_elf_static_linker`、`make test_lua_e2e`、`./bootstrap.sh`（`stage2 == stage3`）がすべて PASS すること
