---
ID: 1263
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] CPython 3.14 コンパイル対応（公式 Free-Threaded PEP 779・C11 公開ヘッダ・Tail-Calling インタプリタ musttail 評価） (ID: 1263)

## 1. 概要 / Summary
CPython 3.13 コンパイル対応（#1262）を前提に、CPython 3.14 を Proteus の C フロントエンド（`proteus-cc`）でコンパイル・実証する。
3.14 特有の変更点として、以下を対象とする:
- 公開 C-API ヘッダ `Python.h` の C11 準拠要件への対応。
- PEP 779 により公式サポート化された Free-Threaded ビルド（`python3.14t`）。
- 標準ライブラリ拡張（`compression.zstd` / HACL* 等の新規 C モジュール）。
- Tail-Calling インタプリタ（`--with-tail-call-interp` / `musttail` 属性）のフォールバック（computed-goto / switch）動作確認と、`proteus-cc` での TCO / `musttail` 対応評価。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-11 Proteus 多言語フロントエンド（C99 / Scheme）共通基盤設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-13 Proteus 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 前提 Issue:
  - [Issue #1262 (CPython 3.13 コンパイル対応)](./1262-cpython-3-13-compilation-mimalloc-and-free-threaded-build.md)
- 後続 Issue:
  - [Issue #1264 (CPython 3.15 コンパイル対応)](./1264-cpython-3-15-compilation-abi3t-mimalloc-raw-and-jit-tracing.md)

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
Target Branch: `feat/1263-cpython-3-14-compilation`

> （`polish-issue` フェーズで詳細化予定）

1. CPython 3.14 ソースのピン留めと 3.13 からの差分ギャップ計測（公開 C11 ヘッダ・新規 C モジュール・`configure` プローブ）。
2. 標準 GIL ビルド（`python3.14`）および公式 Free-Threaded ビルド（`python3.14t`, PEP 779）の `proteus-cc` コンパイル・動的拡張 `.so` ビルド・基本回帰実証。
3. Tail-Calling インタプリタ（`musttail`）の既存フォールバック（computed-goto / switch）動作確認と、`proteus-cc` における `musttail` / 末尾呼出コード生成拡張の実現性評価・実装判断。
4. GCC 版との動作・性能比較および回帰テスト統合。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] CPython 3.14 ベースライン差分ギャップレポートが作成されていること
- [ ] `python3.14` および `python3.14t` のビルド・動的拡張 `.so` ビルド・基本回帰テストが PASS すること
- [ ] Tail-Calling インタプリタ / `musttail` の評価結果およびフォールバック動作確認が記録されていること
- [ ] 全 Proteus 品質ゲート（`verify_zero_gauche` / `lint_sexpr` / `check_scheme_no_diff` / `./bootstrap.sh`）が PASS すること
