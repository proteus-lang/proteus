---
ID: 1264
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] CPython 3.15 コンパイル対応（Free-Threaded mimalloc Raw 必須化・abi3t 安定 ABI・実験的トレース JIT ビルド検証） (ID: 1264)

## 1. 概要 / Summary
CPython 3.14 コンパイル対応（#1263）を前提に、CPython 3.15 を Proteus の C フロントエンド（`proteus-cc`）でコンパイル・実証する。
3.15 特有の変更点として、以下を対象とする:
- Free-Threaded ビルドにおける `mimalloc` Raw アロケータ必須化。
- `abi3t` Free-Threaded 安定 ABI 対応。
- `PEP 782` `PyBytesWriter` / `PEP 788` 等の C-API 更新。
- 更新された実験的トレース JIT のビルド構成検証。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1263 (CPython 3.14 コンパイル対応)](./1263-cpython-3-14-compilation-official-free-threaded-and-tail-call-interpreter.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [preprocessor.scm](../../src/frontends/c99/preprocessor.scm)
- [ ] [parser.scm](../../src/frontends/c99/parser.scm)
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [lower_to_lir.scm](../../src/frontends/c99/lower_to_lir.scm)
- [ ] [src/lir/](../../src/lir/)
- [ ] [src/backends/x86_64/](../../src/backends/x86_64/)
- [ ] [tests/c99/](../../tests/c99/)
- [ ] [test_c99.mk](../../mk/test_c99.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1264-cpython-3-15-compilation`

> （`polish-issue` フェーズで詳細化予定）

1. CPython 3.15 対象タグ/コミットのピン留めと 3.14 からの差分ギャップ計測。
2. 標準 GIL ビルド（`python3.15`）および `mimalloc` Raw 必須構成の Free-Threaded ビルド（`python3.15t`）の `proteus-cc` コンパイル・回帰実証。
3. `abi3t` を含む動的拡張モジュール（`.so`, 0 `TEXTREL`）のビルド・ロード実証および実験的トレース JIT ビルド構成の互換確認。
4. GCC 版との動作・性能比較ベースライン記録および回帰テスト統合。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] ピン留め済み CPython 3.15 ベースライン差分ギャップレポートが作成されていること
- [ ] `python3.15` および `python3.15t`（`mimalloc` Raw 必須構成）のビルド・基本回帰テストが PASS すること
- [ ] `abi3t` 動的拡張モジュール `.so`（0 `TEXTREL`）のロード検証が PASS すること
- [ ] 全 Proteus 品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `check_scheme_no_diff` / `./bootstrap.sh`）が PASS すること
