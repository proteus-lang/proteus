---
ID: 1310
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] モジュールヘッダ二重管理解消とクロスモジュール export 静的整合性ゲート (ID: 1310)

## 1. 概要 / Summary
クロスモジュール関数・大域変数を追加するたびに [module_header.scm](../../../../src/core/module_header.scm) と [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) の両方を手動更新する必要があり、1 件でも export が漏れると数分かかる Stage 1 モジュラーリンク時まで検出できない課題（[Issue #1296](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md) でも 11 シンボル漏れ）を解決するため、以下を完了した。

1. **1 秒未満・ゼロ Gauche ネイティブ AOT 静的 export 整合性チェッカー** `build/verify_module_headers`（`0.920s`）を実装し、[build.mk](../../../../mk/build.mk)・[test_compiler.mk](../../../../mk/test_compiler.mk)・[test_suites.mk](../../../../mk/test_suites.mk)・[Makefile](../../../../Makefile)・[pre-commit](../../../../.githooks/pre-commit) へ統合。
2. **両モジュールヘッダの SSOT（単一正本）化**: [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) から重複 `698` シンボル・宙吊り dead export `4` 件・共通層昇格 `29` シンボル（計 `731` 行）を除去し、不足していたクロスモジュール export を正本側へ補完。

### 変更前後メトリクス（実測）
| 指標 | 変更前 | 変更後 |
| :--- | ---: | ---: |
| `module_header.scm`（`%declare-extern-identifiers` + マクロ 22） | `1,389` | `1,443`（`+54`） |
| `c_driver_module_header.scm`（C99 固有差分） | `4,009` | `3,281`（`-731` / `+3`） |
| ヘッダ間 SSOT 重複（`module_header ∩ c_driver_module_header`） | `698` | **`0`** |
| 宙吊り dead export | `4` | **`0`** |
| クロスモジュール export 漏れ | `57` | **`0`** |
| 有効 export 和集合（`c_driver_env.sbi`） | `4,700` | `4,724`（dead 4 除去・不足 28 追加） |
| `build/verify_module_headers` 実行時間 | — | **`0.920s` (< 1.0s)** |

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1109 (ネイティブ AOT S 式リント基盤)](./1109-self-host-lint-sexpr-in-proteus-scheme.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR 直接ミューテーション DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1297 (最適化基盤 Phase O1: 6 大モノリス Pass の物理分割)](../../1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1320 (コンパイラ自己健全性・PEG ReDoS SAST ルールパック)](./1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)

---

## 3. 変更ファイル / Changed Files
- [scripts/verify_module_headers_core.scm](../../../../scripts/verify_module_headers_core.scm)（新規）: ゼロ Gauche・Layer-0 カーネル stdlib のみ・自己ホスティング制約準拠の静的 export 整合性チェッカーコア（4096 バケットハッシュテーブル、`O(N log N)` マージソート、CWE-22 `%vmh-safe-path?`、CWE-400/674 上限、`error[SAST-SELFHOST-007-EXPORT] [CWE-710]`）
- [scripts/verify_module_headers.scm](../../../../scripts/verify_module_headers.scm)（新規）: `build/verify_module_headers` CLI エントリポイント
- [tests/compiler/test_verify_module_headers.scm](../../../../tests/compiler/test_verify_module_headers.scm)（新規）: 全 4 検査カテゴリ・`define-language`・ローカルシャドウ・マクロ免除・CWE-22 負例テスト（`17/17 PASS`）
- [src/core/module_header.scm](../../../../src/core/module_header.scm): コンパイラ共通 SSOT（`54` シンボル追加: コンパイラ 14 モジュール値位置参照・C99→コンパイラ参照）
- [src/core/c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm): 重複 `698`・dead `4`（`%c-drv-ends-with?`, `%c-drv-starts-with?`, `%c99-filter-relocs-out`, `sbi-extract-lir-clause-list`）・共通昇格 `29` を除去し、C99 固有 `3` シンボル（`c-lex-set-assembler-mode!`, `cpp-set-assembler-mode!`, `cpp-set-c-std!`）を追加
- [Makefile](../../../../Makefile), [mk/build.mk](../../../../mk/build.mk), [mk/test_compiler.mk](../../../../mk/test_compiler.mk), [mk/test_suites.mk](../../../../mk/test_suites.mk), [.githooks/pre-commit](../../../../.githooks/pre-commit): AOT ビルド規則、`build/meta/module_manifest.scm` 自動生成、`verify_module_headers` / `test_verify_module_headers` 統合

---

## 4. セキュリティ対策 / Security Controls
| 脅威 / CWE | 対策（Fail-Closed） |
| :--- | :--- |
| **CWE-22** | `%vmh-safe-path?` が空文字列・NUL バイト・`..` パス要素を拒否し非 0 終了 |
| **CWE-400** | 4096 バケット零 bignum ハッシュテーブル、`O(N log N)` マージソート、`*vmh-max-forms* = 200000` 上限で **`0.920s`** 完了 |
| **CWE-674** | `*vmh-max-depth* = 1024` による再帰深度上限 |
| **CWE-710** | 4 検査（単一ヘッダ内重複・ヘッダ間 SSOT 重複・未定義 export・クロスモジュール export 漏れ）すべて `error[SAST-SELFHOST-007-EXPORT] [CWE-710]` で Fail-Closed 停止 |

---

## 5. 検証結果 / Verification Results
- `time ./build/verify_module_headers build/meta/module_manifest.scm`: **`[PASS] (0 errors)` / `0.920s`**
- `make verify_module_headers test_verify_module_headers`: **`17 passed, 0 failed`**
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity`: **PASS**（`lint_sexpr`: `710 file(s)`、`test_lint_sexpr`: `29` tests、`test_r7rs_traceability`: 202 `.sld` / 86 `.scm`）
- `make test_self_sast self_sast`: **`148/148 PASSED`** / **`0 violation(s)`**
- `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **`stage2-modular == stage3-modular`**（SHA-256: `0abbdb752d522fb0dea52eb1796a0b10bd407fafcdf43dccd1c869d2df58b54b` — `#1320` とビット完全一致＝ゼロ挙動変更実証）
- `make -j4 proteus-cc && make test_c99_sast_pack verify_kernel_boundary check_scheme_no_diff`: `proteus-cc` リンク成功、`test_c99_sast_pack` **`68/68`**、`verify_kernel_boundary` **`nm zero-embed: 0`**、`check_scheme_no_diff` **`0 diff`**
- `python3 scripts/verify_public_claims.py --sync`: 同期済み
