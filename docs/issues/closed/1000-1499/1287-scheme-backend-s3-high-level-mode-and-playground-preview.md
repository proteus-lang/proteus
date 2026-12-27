---
ID: 1287
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-27
---

# [FEAT/ENH] Scheme Backend Phase S3: 高水準可読 Scheme 出力モード（`--target=scheme-high`）＆ Browser Playground コード生成プレビュー統合 (ID: 1287)

## 1. 概要 / Summary
[DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.6 Scheme バックエンド、Phase S3）として、Tier 1（完全意味保存 `--target=scheme`）の上に以下の開発体験・エコシステム拡張を追加する。

1. **`--target=scheme-high`（高水準可読 R7RS 出力モード）**: 新設する LIR ベース構造化リフティング（`src/backends/scheme/180c_scheme_high.scm`）により、純粋スカラ関数・非エスケープローカル関数（Scheme / C99 / Guest DSL 共通）を `bytevector` リニアメモリ（`*scm-mem*`）や `regs`/`fregs`/`flags` ベクタを介さない人間可読な R7RS-small Scheme としてプリティプリント出力する。非対応命令（ポインタ・構造体・ヒープ/線形メモリ・`setjmp`・クロージャ・FFI 等）を含む場合は、既定では診断コメント付きで Tier 1（`emit-scheme`）へ安全にフォールバックし、厳格モード（`--scheme-high-strict` / `(emit-scheme-high-opts prog gc-mode #t)`）では Fail-Closed エラー（`SCHEME-HIGH-001`）を返す。
2. **Browser Playground コード生成プレビュー統合**: 遅延ロード `proteus-codegen-preview.wasm`（サイズ予算 `< 7.5 MiB`・`<= 4 imports` 厳守）および Playground UI（[playground.html](../../../../site/playground.html)・[playground.js](../../../../site/playground.js)・[playground-worker.js](../../../../site/playground-worker.js)・[manifest.json](../../../../site/playground-assets/manifest.json)）のコード生成プレビュータブへ `scheme`（Tier 1）と `scheme-high`（High-Level）ターゲットを追加し、Scheme / Custom Rule DSL / C99（2-stage `#!mode=lir`）の全プレビュー対応プリセットからリアルタイム確認・関数ジャンプ・`.scm` ダウンロードを可能にする。

> ※ `--target=scheme-lib`（R7RS `define-library` 出力）は Phase S1.5（[Issue #1289](../../1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)）へ前倒し・分離された。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 (§5.6 Scheme バックエンド Phase S3)](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - 既存コード生成プレビュー構成: `proteus-codegen-preview.wasm`（Issue #1236、[test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)）
- 前提 Issue（完了済み）:
  - [Issue #1286 (Phase S2: 5-way 差動オラクル統合・ラウンドトリップ検証)](./1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md)
- 独立並列 Issue（非ブロッキング）:
  - [Issue #1289 (Phase S1.5: --target=scheme-lib 外部 .sld 出力・隔離アリーナ・イディオマティックファサード)](../../1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)（`src/backends/scheme/` 基盤を共有するが Phase S3 の着手・完了をブロックしない）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] 新規: [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm)
- [x] [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) / [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)（`%scheme-emit-blob!`・共通コア演算プレリュード・テーブル駆動化）
- [x] [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) / [150c_aarch64_runtime_stubs.scm](../../../../src/backends/aarch64/150c_aarch64_runtime_stubs.scm) / [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) / [141_backend_x86_gc.scm](../../../../src/backends/x86_64/141_backend_x86_gc.scm)（挙動不変の静的 `emit` チャンク blob 圧縮で Wasm32 `< 7.50 MiB` 予算確保）
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm) / [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [wasm_codegen_preview_main.scm](../../../../src/driver/wasm_codegen_preview_main.scm) / [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm)（`#1280` `lir-func-frame-layout` / `lir-frame-layout-ref` スタブ補完）
- [x] [sources.mk](../../../../mk/sources.mk) / [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)
- [x] [playground.html](../../../../site/playground.html) / [playground.js](../../../../site/playground.js) / [playground-worker.js](../../../../site/playground-worker.js)
- [x] [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh) / [manifest.json](../../../../site/playground-assets/manifest.json) / `site/playground-assets/proteus-codegen-preview.wasm`
- [x] 新規テスト: [test_scheme_backend_s3.scm](../../../../tests/backend/test_scheme_backend_s3.scm), [test_scheme_backend_s3.sh](../../../../tests/backend/test_scheme_backend_s3.sh)
- [x] 既存テスト拡充: [test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh), [test_proteus_cc_wasm_e2e.sh](../../../../tests/backend/test_proteus_cc_wasm_e2e.sh), [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [ci.yml](../../../../.github/workflows/ci.yml)（`test_scheme_backend_s3` 組み込み）

---

## 4. セキュリティ脅威モデル ＆ 品質制約 / Security Threat Model & Constraints

| CWE / 制約 | 脅威・リスク | 対策方針 |
| :--- | :--- | :--- |
| **CWE-20** | 不正な `#!target=` やプロトコル入力 | `wasm_codegen_preview_main.scm` の `#!target=` および `playground-worker.js` の `ALLOWED_CODEGEN_TARGETS` を厳格ホワイトリスト（`x86-64`, `aarch64`, `c`, `scheme`, `scheme-high`）で検証し、未知値は Fail-Closed 拒否。 |
| **CWE-22** | 出力パス・アセットのディレクトリトラバーサル | CLI `--target=scheme-high -o` で `diagnostic-safe-output-path?` を強制。`manifest.json` は `verify_pages_site.py` で相対パス・`playground-assets/` 配下境界を検証。 |
| **CWE-79** | プレビュー描画時の XSS | `playground.js` のコード生成プレビュー・関数ジャンプ・メタ情報はすべて `textContent` のみで描画し `innerHTML` 禁止を維持。 |
| **CWE-94 / CWE-116** | 生成 Scheme への任意 S 式注入・エスケープ漏れ | `180c_scheme_high.scm` でも全識別子を `scheme-sanitize-ident`、文字列を `scheme-escape-string` で無害化し、`top-asm` / `%inline-asm` は Fail-Closed 拒否。 |
| **CWE-400** | Wasm バンドル肥大・出力膨張・無限ループ | `proteus-codegen-preview.wasm` `< 7.5 MiB`・`<= 4 imports`・入力 `32 KiB`（LIR `512 KiB`）・出力 `256 KiB` 切り詰め（Scheme ターゲット時は `; ... truncated at 256 KiB for browser preview ...` コメント形式）を厳守。`proteus-compiler.wasm`（`< 10 MiB`）および `proteus-cc.wasm` へは `BACKEND_SCHEME_PASSES` を混入させない。 |

**セルフホスト制約**:
- `src/backends/scheme/180c_scheme_high.scm` は `lint_sexpr` 準拠（固定アリティ・二項 `+`/`*`・レキシカル `set!` ゼロ・第一級 `car`/`cdr` 禁止）および `verify_zero_gauche` 厳守。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1287-scheme-backend-s3-high-level-and-playground`

### Step 5.1: 高水準可読リフティング (`src/backends/scheme/180c_scheme_high.scm`) ＆ CLI 統合
- 適格性解析（許可命令集合・非エスケープ定数オフセット局所スタックスロットのスカラー昇格・部分幅/重なりエイリアス検出）。
- 高水準 R7RS コード生成（`emit-scheme-high`, `emit-scheme-high-opts`）: `*scm-mem*`・`regs`/`fregs`/`flags` ベクタ不使用、反復後向き生存解析による正確パラメータ推論、単一ブロック `letrec` 省略、`%jump-cond` の文字列/シンボル両条件コード対応、既定 Tier 1 フォールバック（サニタイズ済み診断コメント付き）、厳格モード `SCHEME-HIGH-001` Fail-Closed（2 引数 `error`）、`top-asm`/`%inline-asm` 常時 Fail-Closed（CWE-94）。
- ビルド・モジュール・CLI 配線（`sources.mk`, `module_header.scm`, `c_driver_module_header.scm`, `driver.scm`, `c_driver.scm`）。

### Step 5.2: `proteus-codegen-preview.wasm` への Scheme ターゲット統合 ＆ Wasm サイズ予算確保
- `WASM_CODEGEN_PREVIEW_SRCS` へ `$(BACKEND_SCHEME_PASSES)` を追加（`WASM_COMPILER_SRCS` / `WASM_CC_SRCS` 無改変）。
- `wasm_codegen_preview_main.scm` に `scheme` / `scheme-high` ディスパッチと `; ... truncated at 256 KiB ...` 接尾辞を追加。
- 静的 `emit` 行の挙動不変チャンク blob 圧縮（`180a`: 893 行、`160a`: 1,219 行、`150c`: 342 行、`140e`: 993 行、`141`: 2,304 行）および `180b` テーブル駆動化により、`build/proteus-codegen-preview.wasm` を `8,074,771 B (7.70 MiB)` → **`7,757,229 B (7.40 MiB)`**（上限 `7,864,320 B` に対して **104.6 KiB の余裕**）へ削減。

### Step 5.3: Browser Playground UI・Worker・アセット更新
- `playground-worker.js`, `playground.html`, `playground.js`, `scripts/build_playground_assets.sh`, `site/playground-assets/manifest.json`, `site/playground-assets/proteus-codegen-preview.wasm` を更新。

### Step 5.4: テストスイート新設 ＆ 既存 E2E / CI ゲート拡張
- 新規 `tests/backend/test_scheme_backend_s3.scm` + `tests/backend/test_scheme_backend_s3.sh`（単体 22 件［文字列 `%jump-cond` 回帰 2 件含む］+ E2E 67 件）。
- 既存 E2E 拡充（`test_proteus_codegen_preview_wasm_e2e.sh`, `test_proteus_cc_wasm_e2e.sh`, `test_playground_site_e2e.sh`）および `ci.yml` 組み込み。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_scheme_backend_s3` が単体・E2E（Tier 1 等価性・自動フォールバック・厳格 `SCHEME-HIGH-001` Fail-Closed・外部 `gosh -r7`・CWE-94/22）全件 PASS すること
- [x] `make test_proteus_codegen_preview_wasm_e2e` が全 5 ターゲット（`x86-64`, `aarch64`, `c`, `scheme`, `scheme-high`）で PASS し、`proteus-codegen-preview.wasm` が `< 7.5 MiB`・`<= 4 imports`、`proteus-compiler.wasm` が `< 10 MiB` を維持すること
- [x] `make test_proteus_cc_wasm_e2e`・`make test_playground_site_e2e`・`python3 scripts/verify_pages_site.py`・`make verify_wasm_stubs_parity` が全件 PASS すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`（0 diff）・`make test_backend_opcode_conformance test_scheme_backend_s0 test_scheme_backend_s1 test_scheme_backend_s2 test_backend_5way_diff` が全件 PASS すること
- [x] `JOBS=2 ./bootstrap.sh`（`stage2 == stage3` ビット完全一致・`src/backends/scheme/` 内新規 `SAST-SELFHOST-*` 警告 0 件）および `make -j2 bin/proteus bin/proteus-cc bin/proteus-vm jit cng` が PASS すること
- [x] [ci.yml](../../../../.github/workflows/ci.yml) に `test_scheme_backend_s3` が組み込まれ YAML 構文検証が PASS すること

---

## 7. 検証結果（2026-12-27）

| ゲート / テストスイート | 結果 | 計測値・備考 |
| :--- | :---: | :--- |
| `make verify_zero_gauche` | PASS | Gauche 依存 0 |
| `make lint_sexpr` / `make test_lint_sexpr` | PASS | `690` ファイル括弧均衡 / 単体 `27` 件 PASS |
| `make test_r7rs_traceability` | PASS | `196` `.sld` / `86` `.scm` 全件 PASS |
| `make verify_wasm_stubs_parity` | PASS | `17` / `25` / `3` / `11` 全件一致 |
| `make check_scheme_no_diff` | PASS | `0 diff lines across 2 Scheme suites (baseline=c1ed57d)` |
| `JOBS=2 ./bootstrap.sh` | PASS | 全 14 モジュール + `proteus_kernel_stdlib` + ELF `stage2-modular == stage3-modular` SHA-256: `1c580fb7f6430b5f9b75b82612be02809b7b09048961218a7c7d0634b11d3869`、`bin/proteus-boot` `11,649,688 B`、対象変更ファイルの `SAST-SELFHOST-*` 新規警告 `0` |
| `make test_backend_opcode_conformance` | PASS | `9/9`（`x86_64: 115/120`, `c: 111/120`, `wasm: 103/120`, `aarch64: 111/120`, `scheme: 111/120`, deferred `9`）+ 負例 `3/3` |
| `make test_polyglot_dispatch` / `test_backend_common_shared` | PASS | `39/39` / `51/51` |
| `make test_c_ubsan_diff` / `test_aarch64_b3` | PASS | `28/28` + UBSan `6/6` / `38/38`（`160a` / `150c` blob 圧縮不変確認） |
| `make test_scheme_backend_s0` / `s1` / `s2` | PASS | S0 `17/17 + 36/36` / S1 `17/17 + 38/38` / S2 `66/66` |
| `make test_scheme_backend_s3` | PASS | Unit **`22/22`**（文字列 `%jump-cond` `__scm_cbranch`・ブロック末尾回帰 2 件含む）+ E2E **`67/67`**（純粋関数ゼロ `*scm-mem*`・`vm`/`aot`/`gosh -r7` 完全一致・自動フォールバック・`SCHEME-HIGH-001`・CWE-22） |
| `make test_backend_5way_diff` | PASS | `24/24` × 5 エンジン + 負例 `5/5` |
| `make test_proteus_codegen_preview_wasm_e2e` | PASS | 全 5 グループ（`proteus-codegen-preview.wasm`: **`7,757,229 B` / `7.40 MiB < 7.50 MiB`**, `imports=4`、`proteus-compiler.wasm`: `9,658,093 B < 10 MiB`、`scheme/scheme-high` `11,440 B`, `cogen/scheme-high` `14,373 B`, 決定論・CWE-20/400・256 KiB 切詰め PASS） |
| `make test_proteus_cc_wasm_e2e` | PASS | 全 6 グループ（`proteus-cc.wasm`: `6,600,283 B` / `6.29 MiB`, `imports=4`、2-stage `c99 -> scheme`: `11,139 B`, `c99 -> scheme-high`: `4,169 B`） |
| `make test_playground_site_e2e` | PASS | 全 4 グループ（DOM `207/207`, HTTP 200 × `25` アセット, `#1247` `35/35` runs / `23/23` live compiles / `15/15` C99 codegen previews, live smoke 全 5 ターゲット PASS） |
| `python3 scripts/verify_pages_site.py` | PASS | 3 HTML, 5 JS, 11 required assets, playground manifest verified |
| `ci.yml` YAML 構文検証 | PASS | `[PASS] ci.yml YAML valid` |

### 副次修正
- `src/backends/scheme/180c_scheme_high.scm`: `test_proteus_codegen_preview_wasm_e2e` で Scheme フロントエンドが生成する文字列条件コード `(%jump-cond "jne" ...)` に対し `symbol->string` が未ガードだった不具合を修正（`__scm_cbranch` およびブロック末尾 `%jump-cond` の 2 箇所、`180b_scheme_isel.scm:828,930` と統一）。
- `src/driver/wasm_codegen_preview_stubs.scm`: `#1280` 以来未登録だった `lir-func-frame-layout` / `lir-frame-layout-ref` スタブを補完（`verify_wasm_stubs_parity` `25/25`）。
