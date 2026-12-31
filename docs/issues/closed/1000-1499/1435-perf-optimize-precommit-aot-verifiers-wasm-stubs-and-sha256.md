---
ID: 1435
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2027-01-01
---

# [FEAT/ENH] Optimize Pre-Commit AOT Verifiers (`verify_wasm_stubs_parity` & `verify_sha256_core`) (ID: 1435)

## 1. 概要 / Summary
ウォーム状態の `pre-commit` ゲート（Post-#1434 実測 **12.46s**）において、`verify_public_claims`（**3.89s**）と `verify_wasm_stubs_parity`（**3.81s**）を中心に、`lint_sexpr`・`verify_module_headers`・`verify_pages_site` の 5 つの AOT 検証ツールが所要時間の大部分を占めていた。

本 Issue では、**外部ツール依存ゼロ（純粋 Scheme FIPS 180-4 SHA-256 維持）**・**ルール緩和ゼロ（Fail-Closed 維持）**・**セルフホスティング AOT サブセット完全準拠**のもと、アルゴリズム／アロケーション／定数シフト＋代数簡約／`port-read-some-bytevector!` 直接 `sys_read` 化を実施し、ウォーム `pre-commit` 全体を **`12.46s → 2.12s（5.88×）`** へ短縮した。

---

## 2. トレーサビリティ / Traceability
- 最適化対象コア:
  - [scripts/verify_wasm_stubs_parity_core.scm](../../../../scripts/verify_wasm_stubs_parity_core.scm)
  - [scripts/verify_sha256_core.scm](../../../../scripts/verify_sha256_core.scm)
  - [scripts/verify_public_claims_core.scm](../../../../scripts/verify_public_claims_core.scm)
  - [scripts/verify_pages_site_core.scm](../../../../scripts/verify_pages_site_core.scm)
  - [scripts/verify_module_headers_core.scm](../../../../scripts/verify_module_headers_core.scm)
  - [scripts/lint_sexpr_core.scm](../../../../scripts/lint_sexpr_core.scm)
- ビルド・テスト:
  - [mk/build.mk](../../../../mk/build.mk)
  - [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
  - [tests/compiler/test_verify_sha256_and_verifiers.scm](../../../../tests/compiler/test_verify_sha256_and_verifiers.scm)
  - [src/lir/129_lir_primitives.scm](../../../../src/lir/129_lir_primitives.scm)
- 関連 Issue:
  - [1434-perf-migrate-slow-test-fast-suites-from-gosh-to-native-aot.md](1434-perf-migrate-slow-test-fast-suites-from-gosh-to-native-aot.md)
  - [1437-consolidate-aot-verify-gen-tools-onto-proteus-cng-ucng-cache.md](../../1437-consolidate-aot-verify-gen-tools-onto-proteus-cng-ucng-cache.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [scripts/verify_wasm_stubs_parity_core.scm](../../../../scripts/verify_wasm_stubs_parity_core.scm)
- [x] [scripts/verify_sha256_core.scm](../../../../scripts/verify_sha256_core.scm)
- [x] [scripts/verify_public_claims_core.scm](../../../../scripts/verify_public_claims_core.scm)
- [x] [scripts/verify_pages_site_core.scm](../../../../scripts/verify_pages_site_core.scm)
- [x] [scripts/verify_module_headers_core.scm](../../../../scripts/verify_module_headers_core.scm)
- [x] [scripts/lint_sexpr_core.scm](../../../../scripts/lint_sexpr_core.scm)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [tests/compiler/test_verify_sha256_and_verifiers.scm](../../../../tests/compiler/test_verify_sha256_and_verifiers.scm)（新規単体テスト）

※ `src/` および `lib/` の変更はゼロ（Staged Bootstrap Policy に従い 3-stage 再ブートストラップ不要）。

---

## 4. 実装内容 / Implementation Summary
Target Branch: `feat/1435-perf-optimize-precommit-aot-verifiers`

- **Batch A（`verify_wasm_stubs_parity_core.scm`）**: O(N²) の毎ループ `(string->utf8 hay)` を廃止し、生バイトベクタ単一走査 `%vwsp-extract-define-sig-bv-len`、2048 バケット O(1) 文字列ハッシュ表 `%vwsp-make-ht`、256 KiB 再利用スクラッチバッファ＋`port-read-some-bytevector!` 直接 `sys_read` を導入（`(!disable-pass pass-synapse-inject-safepoints)` 追加）。
- **Batch B（`verify_sha256_core.scm` / `verify_public_claims_core.scm`）**: `%vsha-compress-block!` 内の全ローテートをコンパイル時定数シフト＋代数簡約（`a << 30` のみ事前マスク `3` による 62-bit 符号付き fixnum オーバーフロー回避、冗長 `bitwise-ior` / 中間 `4294967295` マスク削減）へインライン展開し、`num_arithmetic_shift` ランタイム呼出を **0 件** 化。`%vsha-update-range!` + 256 KiB 再利用バッファ `port-read-some-bytevector!`、`%vpc-find-substr` のゼロ割付 `string-ref` 化、`(!disable-pass pass-synapse-inject-safepoints)` 追加。
- **Batch C（`verify_pages_site_core.scm`）**: 35 MB 超の `.wasm`/`.wat` アセット全体を毎回読み込んでいた `%vps-file-nonempty?` を 1 バイト `read-u8` 確認へ修正。`%vps-find-substr` / `%vps-find-substr-ci` / `%vps-has-prefix?` / `%vps-has-suffix-ci?` のゼロ割付文字比較化、`%vps-read-bytes` の `port-read-some-bytevector!` 化、`(!disable-pass pass-synapse-inject-safepoints)` 追加。
- **Batch D（`verify_module_headers_core.scm` / `lint_sexpr_core.scm`）**: `%vmh-sym-hash` を `string-ref` + ビットマスク `4095`（ゼロ `string->utf8` / ゼロ `remainder`）へ変更。`%lint-pass1-bv` を事前確保並列 line/col ベクタスタック（`*lint-max-nesting-depth*` + 超過時リストフォールバック）へ変更し、`%lint-read-file-bytes` を `port-read-some-bytevector!` 化。
- **Batch E**: 新規 [test_verify_sha256_and_verifiers.scm](../../../../tests/compiler/test_verify_sha256_and_verifiers.scm)（NIST FIPS 180-4 ベクタ 0/3/55/56/63/64/65/128 B・1M `'a'`・ストリーミング一致・`%vwsp-*`/`%vps-*`/`%vpc-*` 境界テスト）を追加し、影響する 7 つのスタンドアロン AOT バイナリを再ビルド。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `./build/verify_wasm_stubs_parity` が **`< 0.20s`**（実測 **51 ms**）で PASS し、検証件数（31 + 54 + 7 + 13）が変更前と完全一致。
- [x] `./build/verify_public_claims --check` が **`< 0.50s`**（実測 **441 ms**）で PASS し、`sha256sum bin/proteus-boot` とビット完全一致（外部 `sha256sum` 依存ゼロ）。
- [x] `./build/verify_pages_site` が **`< 0.25s`**（実測 **91 ms**）で PASS し、`test_playground_site_e2e`（CWE-22/CSP/XSS 負例含む）が 100% PASS。
- [x] `./build/verify_module_headers build/meta/module_manifest.scm` が **1,370 ms → 973 ms**（0 errors, 1.41×; 残りは標準 `(read p)` リーダー下限）で PASS し、`test_verify_module_headers`（17/17）が 100% PASS。
- [x] `./build/lint_sexpr`（793 ファイル）が **`< 0.65s`**（直接実測 **640 ms**、`make`: **734 ms**）で PASS し、`test_lint_sexpr`（29/29）が 100% PASS。
- [x] ウォーム `bash .githooks/pre-commit` 全体が **`< 3.0s`**（実測 **2.12s**、初回 **2.91s**）で 100% PASS。
- [x] `test_verify_sha256_and_verifiers`（36/36）、`test_proteus_build_orchestrator`（6/6）、`SKIP_STATIC_GATES=1 make test_fast`、`make test_verify_regression`（73/73）、`make verify_zero_gauche`、`make verify_md_links` が 100% PASS。

---

## 6. 完了サマリー・実測結果 / Verification & Benchmark Results

| ゲート / ツール | Before (Post-#1434) | Phase 1 | Phase 2 (Final) | 倍率・結果 |
| :--- | ---: | ---: | ---: | :--- |
| `verify_wasm_stubs_parity` | 3,811 ms | 395 ms | **51 ms** | **74.7×**（31+54+7+13 一致） |
| `verify_public_claims --check` | 3,893 ms | 735 ms | **441 ms** | **8.83×**（`sha256sum` 完全一致） |
| `verify_pages_site` | 1,244 ms | 913 ms | **91 ms** | **13.7×**（3 HTML, 5 JS, 11 assets, manifest） |
| `verify_module_headers` | 1,370 ms | 976 ms | **973 ms** | **1.41×**（0 errors; `(read p)` リーダー下限） |
| `lint_sexpr` (direct, 793 files) | 959 ms | 787 ms | **640 ms** | **1.50×**（793/793 balanced） |
| `make lint_sexpr` (793 files) | 2,692 ms | 1,100 ms | **734 ms** | **3.67×**（793/793 balanced） |
| `bash .githooks/pre-commit` (warm) | 12,463 ms | 2,726 ms | **2,119 ms** | **5.88×**（目標 `< 3.0s` 達成） |
| `test_playground_site_e2e` | — | 43,051 ms | **27,439 ms** | **1.57×**（4/4 グループ PASS） |

### 品質ゲート結果
- `make test_verify_sha256_and_verifiers`: **36/36 PASS**（526 ms）
- `make test_lint_sexpr`: **PASS**（122 ms）
- `make test_verify_module_headers`: **PASS**（144 ms）
- `make test_verify_regression`: **73/73 PASS**（577 ms）
- `make test_playground_site_e2e`: **4/4 グループ PASS**（25 アセット HTTP 200）
- `make test_proteus_build_orchestrator`: **6/6 グループ PASS**
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**
- `make verify_zero_gauche`: **PASS**
- `git diff -- src/ lib/`: 空（再ブートストラップ不要）
