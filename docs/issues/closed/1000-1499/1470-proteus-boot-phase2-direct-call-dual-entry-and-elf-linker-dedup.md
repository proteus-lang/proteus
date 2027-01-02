---
ID: 1470
種別: Feature
優先度: High
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] `bin/proteus-boot` 最適化 Phase 2: 直接呼出デュアルエントリ化 ＆ 内蔵 ELF64 リンカ重複排除・ICF (ID: 1470)

## 1. 概要 / Summary
Issue #1469（Phase 1: `-868,168 B` → `16,188,656 B`）に続き、`bin/proteus-boot` のバイナリサイズ削減および実行速度改善の **Phase 2（直接呼出デュアルエントリ化 ＆ 内蔵 ELF64 リンカ重複排除・ICF）** を実装・検証し完了した。

1. **固定引数トップレベル関数のフォールスルー型デュアルエントリ化 ＆ `xor r10, r10` 省略**:
   - [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm): 固定引数（`expected-args` が確定）のトップレベル `proteus_fn_*` 関数に 0 バイト追加のフォールスルー型直接エントリ `.globl`/`.weak <label>__direct:` を `cmp rax, N; jne proteus_arity_error` の直後へ出力。モジュール内関数事前スキャン＋検証済み固定アリティ標準ライブラリ 35 関数（`string-append2`, `reverse`, `length`, `assq`, `memq`, `list-ref`, `string=?`, `equal?` 等、ローカル再定義時はシャドウ・CNG JIT slab モードでは無効）を `*x86-fixed-arity-map*` へ構築。
   - [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm): `x86-match-dual-entry-call` により、静的に引数個数が一致する `(%mov %rax N)`＋`(%direct-call|%direct-jump target ...)` を `<target>__direct` 呼出／末尾ジャンプへ書き換え（`mov eax, N` 省略）。さらに全トップレベル `proteus_fn_*` 直接呼出で不要な `xor r10, r10` を省略（非 `proteus_fn_*` ターゲットでは保守的に維持）。
2. **モジュラーシンボルテーブル重複排除 ＆ `.rodata.proteus_symstrs` 4 バイト整列化**:
   - [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm): モジュラーモード（`module-mode?`）において重複出力されていたレガシー `__proteus_symbol_table` を `.quad 0` のみに削減し、シンボル名文字列を `.rodata.proteus_symstrs` へ `.p2align 2`（4 バイト整列＝`%raw-load` 下位 2 bit `00` fixnum タグ不変条件を保持）で分離出力。
3. **内蔵 ELF64 リンカ (`elf64_builder.scm`) の重複排除・安全 ICF**:
   - [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm):
     - `elf64-gc-parsed-objects!`: `*__direct` フォールスルーラベルを関数スライス境界として誤分割しないよう保護。
     - `elf64-dedup-proteus-symtab!`: 全入力オブジェクト間の 16B `proteus_symtab_sec` エントリを重複排除（`14,089 → 6,283` ユニーク、Fail-Closed `SYMTAB-COLLISION-001` 維持）し、生存文字列のみを 4 バイト整列で `.rodata.proteus_symstrs` へコンパクション。
     - `elf64-icf-parsed-objects!`: ライブ `.text.*` セクションに対し `(サイズ, 機械語バイト列完全一致, 正規化グローバルリロケーション署名)` 一致による安全 ICF を実施（Scheme `.text.proteus_fn_*` / `.text..L_*` はクロージャオブジェクト単位の `eq?` のため `STT_SECTION` 参照を含め `placements-vec` エイリアスで安全統合）。

前提／関連フェーズ: [ID 1469 (Phase 1, Closed)](1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md)、[ID 1471 (Phase 3)](../../1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md)。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [mk/bootstrap.mk](../../../../mk/bootstrap.mk)
  - 関連 Issue: [1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md](1469-proteus-boot-phase1-cons-pair-check-and-gvar-codegen-opt.md), [1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md](../../1471-proteus-boot-phase3-fixed-frame-fuse-rules-outlining-and-cold-split.md), [1473-prune-unused-static-closure-objects.md](../../1473-prune-unused-static-closure-objects.md)

---

## 3. 変更ファイル / Modified Files
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)（`*x86-fixed-arity-map*`・`x86-match-dual-entry-call`・`proteus_fn_*` 直接呼出時の `xor r10, r10` 省略）
- [x] [140c_x86_layout.scm](../../../../src/backends/x86_64/140c_x86_layout.scm)（固定引数トップレベル関数への `.globl`/`.weak <label>__direct:` 出力・事前スキャン＋検証済み標準ライブラリ 35 関数プリシード）
- [x] [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（モジュラービルド時のレガシー `__proteus_symbol_table` 削減・`.rodata.proteus_symstrs` `.p2align 2` 分離出力）
- [x] [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)（`__direct` GC スライス保護・`elf64-dedup-proteus-symtab!`・`elf64-icf-parsed-objects!`）
- [x] [test_proteus_boot_phase2_opt.sh](../../../../tests/compiler/test_proteus_boot_phase2_opt.sh) / [mk/test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)（Phase 2 回帰テストスイート追加・配線）

---

## 4. 実測結果 / Measured Results

### 4.1 バイナリサイズ (`bin/proteus-boot`)
| 指標 | Original (Phase 1 前) | Phase 1 完了 (#1469) | Phase 2 完了 (#1470) | Phase 2 差分 | 累計差分 |
| :--- | ---: | ---: | ---: | ---: | ---: |
| `bin/proteus-boot` | `17,056,824 B` (`16.267 MiB`) | `16,188,656 B` (`15.439 MiB`) | **`15,278,680 B` (`14.571 MiB`)** | **`-909,976 B` (`-5.62%`)** | **`-1,778,144 B` (`-10.42%`)** |
| 直接呼出 `__direct` 化率 | `0 / 86,166` (`0.0%`) | `0 / 86,166` (`0.0%`) | **`72,097 / 86,166` (`83.7%`)** | `+72,097` 件 | `+72,097` 件 |
| 総命令数 (`stage2_*.s`) | `3,683,425` | `3,383,933` | **`3,259,918`** | **`-124,015` (`-3.66%`)** | **`-423,507` (`-11.50%`)** |

### 4.2 コンパイル実行速度（3 回計測中央値: Phase 1 `bin/proteus-boot` vs Phase 2）
| ベンチマーク入力 | Phase 1 中央値 | Phase 2 中央値 | 改善幅 |
| :--- | ---: | ---: | ---: |
| `build/frontend_desugar_passes_in.scm` | `6,370 ms` | **`5,464 ms`** | **`-906 ms` (`-14.2%`)** |
| `build/backend_x86_peephole_in.scm` | `9,502 ms` | **`8,871 ms`** | **`-631 ms` (`-6.6%`)** |

---

## 5. 完了条件検証 / Verification Summary (DoD)
- [x] **バイナリサイズ**: `bin/proteus-boot` を `16,188,656 B → 15,278,680 B`（`-909,976 B / -5.62%`、累計 `-1,778,144 B / -10.42%`）へ削減（注: `.rodata` Scheme 文字列リテラル横断マージは安全境界のため後続フェーズへ分離）。
- [x] **速度改善**: `frontend_desugar_passes_in.scm` `-14.2%`、`backend_x86_peephole_in.scm` `-6.6%`（回帰ゼロ）。
- [x] **機能・安全性テスト**:
  - [x] `PROTEUS_TEST_COMPILER=./bin/proteus-boot make test_proteus_boot_phase2_opt`: **8/8 PASS**（`__direct` 呼出/末尾ジャンプ、`xor r10` 0 件、間接呼出 arity 不一致 Fail-Closed トラップ、クロスモジュール symtab 重複排除、`.rodata.proteus_symstrs` 検証）
  - [x] `make test_elf_static_linker`: **31/31 + E2E 5/5 PASS**
  - [x] `make test_gc_sections_tree_shaking`: **PASS**（GNU `ld` / 内蔵 `--ld` 両系検証）
  - [x] `make test_symbol_hash_collision`: **34/34 ユニット + 13/13 E2E PASS**（`entries=14089 unique_ids=6283 collisions=0`）
- [x] **必須品質ゲート**:
  - [x] フル 3 段階 `./bootstrap.sh`: `stage2-modular == stage3-modular`（全 18 モジュール + `proteus_kernel_stdlib` + 最終 ELF ビット完全一致、SHA-256: `3e82d7d572ae128129c59b163e7ae5b5465bda5ae6bf569625050201f09bcd83`）
  - [x] `make -j4 jit cng vm`: `bin/proteus` / `bin/proteus-cng` / `bin/proteus-vm` ビルド PASS
  - [x] `make sync_public_claims` + `bash .githooks/pre-commit`: 0 エラー PASS
  - [x] `ALLOW_SCHEME_CODEGEN_DIFF=1 SKIP_STATIC_GATES=1 make test_fast` + `make test_verify_regression` (**73/73**): 100% PASS
