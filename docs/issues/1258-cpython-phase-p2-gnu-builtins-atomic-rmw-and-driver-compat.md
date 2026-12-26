---
ID: 1258
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] CPython 3.12 Phase P2: GNU ビルトイン・_Atomic 暗黙 RMW 降下およびドライバ互換拡張 (ID: 1258)

## 1. 概要 / Summary
CPython 3.12 のコアヘッダおよびランタイム実装で頻出する GNU ビルトイン関数、C11 `_Atomic` 修飾変数の暗黙ロード／ストア／RMW（Read-Modify-Write）降下、および `proteus-cc` ドライバのビルド互換フラグを追加する。

主な対象機能:
- GNU ビルトイン: `__builtin_clz{,l,ll}`, `__builtin_ctz{,l,ll}`, `__builtin_popcount{,l,ll}`, `__builtin_bswap{16,32,64}`, `__builtin_unreachable`, `__builtin_constant_p`, `__builtin_types_compatible_p`, `__builtin_{add,sub,mul}_overflow`（既存 LIR `%add-overflow` / `%sub-overflow` / `%mul-overflow` を活用）。
- `_Atomic` 暗黙操作降下: `_Atomic T` 型変数への読み書き、複合代入、および `++` / `--` 演算を、既存の `__atomic_load` / `__atomic_store` / `__atomic_fetch_*` / `__atomic_compare_exchange` LIR プリミティブ（既定: 逐次一貫性 `seq_cst`）へ自動降下する。
- ドライバ互換フラグ（`c_driver.scm`）: `-rdynamic`, `-fwrapv`, `-fvisibility=hidden|default`, `-fno-semantic-interposition`, `-fexcess-precision=standard` および Phase P0 で特定された CPython `configure`/Makefile フラグ（CWE-78/22 Fail-Closed 検証を維持）。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1256 (Phase P0: ベースライン実測・ギャップ台帳化)](./1256-cpython-phase-p0-baseline-and-c11-gap-measurement.md)
  - [Issue #1257 (Phase P1: C11 中核構文・意味解析拡張)](./1257-cpython-phase-p1-c11-core-syntax-and-semantics.md)
- 後続 Issue: [Issue #1259 (Phase P3: コア `libpython` ＆ `python` 実行ファイルビルドと基本回帰実証)](./1259-cpython-phase-p3-core-libpython-build-and-regression.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)
- [ ] [c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm)
- [ ] [stdatomic.h](../../src/frontends/c99/include/stdatomic.h)
- [ ] [140a_x86_isel.scm](../../src/backends/x86_64/140a_x86_isel.scm)
- [ ] [144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1258-cpython-phase-p2-gnu-builtins-atomic-rmw`

> （`polish-issue` フェーズで詳細化予定）

1. `sema.scm` / `lower_to_lir.scm` / `c99_lower_mir.scm` に GNU ビルトイン群を追加し、`__builtin_{add,sub,mul}_overflow` を既存 LIR オーバーフロー命令へ接続する。
2. `140a_x86_isel.scm` / `144a_x86_assembler.scm` に必要なビット操作・バイトスワップ命令選択を追加し、`160_backend_c.scm`（Portable C バックエンド）へ等価意味論を同期する。
3. `_Atomic T` 変数への暗黙 load / store / RMW / `++` / `--` を既存の `__atomic_*` 降下経路へ接続する。
4. `c_driver.scm` に CPython `configure`/Makefile 互換フラグを CWE-78/22 Fail-Closed ガード付きで追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 各 GNU ビルトインおよび `_Atomic` 暗黙 load/store/RMW の単体・E2E テスト（マルチスレッド検証含む）が PASS すること
- [ ] Pass 160 Portable C バックエンドとの意味論同期が確認されていること
- [ ] 既存 C99 / Gauche 回帰テストおよび品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `check_scheme_no_diff` / `./bootstrap.sh`）が PASS すること
