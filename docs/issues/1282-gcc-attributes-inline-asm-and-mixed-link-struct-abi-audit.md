---
ID: 1282
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] GCC 拡張属性・拡張インラインアセンブリ拡充および GCC 混在リンク構造体 ABI 整合監査 (ID: 1282)

## 1. 概要 / Summary
`bin/proteus-cc` は glibc の GCC 専用インラインアセンブリを回避するため意図的に `__GNUC__` を定義していないが、その結果として実世界の C コードベースやシステムヘッダで以下の ABI / 互換性ギャップが顕在化した。
- **システムヘッダ分岐**: `Modules/faulthandler.c` 等で glibc `<sys/resource.h>` が非 `__GNUC__` 経路（`#define getrlimit getrlimit64`）へ分岐し型衝突を発生。
- **構造体レイアウト乖離**: CPython `Include/internal/pycore_tracemalloc.h:43-50` の `#ifdef __GNUC__ __attribute__((packed))` が無視され、GCC ビルド `.o`（12 B）と Proteus ビルド `.o`（16 B）で構造体サイズが 4 B ずれ、`_PyRuntimeState` 内のオフセットが不一致となる（外部 `.so` 拡張や GCC 混在リンク時の重大な ABI リスク）。
- **GNU/C 拡張ロングテール**: 静的 Flexible Array Member 初期化子、`__attribute__((packed|aligned|visibility|constructor|cleanup))`、高度な拡張インライン asm サブセット（CPython 3.13+ `mimalloc` 等）の要求。

本 Issue では GCC 拡張属性と拡張インライン asm サブセットを拡充し、システムヘッダ・CPython 公開/内部構造体における GCC との ABI 整合を監査・検証する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1259 (CPython 3.12 Phase P3)](./closed/1000-1499/1259-cpython-phase-p3-core-libpython-build-and-regression.md)
  - [Issue #1260 (CPython 3.12 Phase P4)](./1260-cpython-phase-p4-ext-so-elf-tls-and-computed-goto.md)
  - [Issue #1262 (CPython 3.13 コンパイル対応)](./1262-cpython-3-13-compilation-mimalloc-and-free-threaded-build.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [preprocessor.scm](../../src/frontends/c99/preprocessor.scm)
- [ ] [parser.scm](../../src/frontends/c99/parser.scm)
- [ ] [type_layout.scm](../../src/frontends/c99/type_layout.scm)
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [c99_lower_inline_asm.scm](../../src/frontends/c99/c99_lower_inline_asm.scm)
- [ ] [tests/c99/](../../tests/c99/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1282-gcc-attributes-inline-asm-and-abi-audit`

> （`polish-issue` フェーズで詳細化予定）

1. `__attribute__((packed, aligned, visibility, constructor, cleanup, ...))` の構文・意味・レイアウト（特に `packed` 構造体のサイズ・フィールドオフセット）の互換状況を棚卸し・実装する。
2. 最小 `__GNUC__` 互換プロファイル導入の是非（glibc インライン asm 回避とのトレードオフ）を評価し、必要な拡張インライン asm サブセットを明確化する。
3. GCC と Proteus 間でシステムヘッダおよび CPython/Gauche 代表構造体の `sizeof` / `offsetof` を自動照合する ABI 監査テストを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `packed` を含む主要 GCC 拡張属性の構造体サイズ・オフセットが GCC と一致し、自動監査テストで検証されること
- [ ] GCC 混在リンク時の代表的な ABI 乖離（`tracemalloc_frame` 等）が解消または明示診断されること
- [ ] 既存 C99 回帰および必須品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `check_scheme_no_diff` / `./bootstrap.sh`）が PASS すること
