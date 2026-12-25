---
ID: 1234
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-25
---

# [FEAT/ENH] Playground: 未使用の旧ミニ評価器 `playground_scheme_eval.scm` 削除および `proteus-vm.wasm` への純粋計算系ライブラリ追加 (ID: 1234)

## 1. 概要 / Summary
本 Issue では Browser Playground 上の R7RS VM（`proteus-vm.wasm`）の保守性と表現力を高めるため、以下 2 点を完遂する：
1. **旧ミニ評価器の完全撤去**: `proteus-vm.wasm` 移行に伴い未使用となった `scripts/playground_scheme_eval.scm` を削除し、唯一の現行参照である `mk/test_compiler.mk` の `lint_sexpr` 対象リストから除外する。
2. **純粋計算系ライブラリの `proteus-vm.wasm` 編入**: `INTERP_LARGE_LIBS` のうち OS/POSIX 非依存の **18 ファイル**（`socket.scm` / `posix_srfi170.scm` / `process.scm` / `time_srfi19.scm` / `green_thread.scm` を除外）を `WASM_VM_PURE_LARGE_LIBS` として切り出し、SSOT 登録モジュール `src/driver/interpreter_pure_large_libs.scm` とともに `WASM_VM_SRCS`（`proteus-vm.wasm`）へ組み込む。これにより、厳格な 4-import ホワイトリストおよび `< 8 MiB` サイズ上限を維持したまま、JSON・正規表現・文字集合・SRFI データ構造・書式化・乱数・SRFI 64/252 テスト＆PBT をブラウザ上で直接実行可能にする。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue:
  - [1189](closed/1000-1499/1189-build-browser-playground-for-proteus-lang-org-site.md)（Browser Playground 初版構築）
  - [1192](closed/1000-1499/1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Playground コンテンツ拡充）
  - [1194](closed/1000-1499/1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)（`proteus-vm.wasm` 実装・Playground 統合）
  - [1229](closed/1000-1499/1229-rebuild-wasm-artifacts-and-playground-assets-after-1217-1223.md)（Wasm32 成果物・Playground アセット再ビルド）
  - [1238](closed/1000-1499/1238-playground-virtual-loopback-tcp-http-server.md)（仮想ループバック TCP/HTTP サーバ・`proteus_host_io` op=7 `getrandom`）
- 関連設計書:
  - [DSN-33-14: Proteus Zero-Friction FFI & Wasm Export Factory 設計書](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] `scripts/playground_scheme_eval.scm`（削除済）
- [x] [mk/test_compiler.mk](../../mk/test_compiler.mk)（`lint_sexpr` から `scripts/playground_scheme_eval.scm` 削除、`src/driver/interpreter_pure_large_libs.scm` / `src/driver/interpreter_large_libs.scm` 追加）
- [x] [mk/sources.mk](../../mk/sources.mk)（`WASM_VM_PURE_LARGE_LIBS` 新設、`INTERP_LARGE_LIBS` の SSOT 導出、`WASM_VM_SRCS` 編入；`WASM_VM_STD_LIBS = $(INTERP_STD_CORE_LIBS)` を維持し `WASM_NET_VM_SRCS` の重複定義を回避）
- [x] [mk/build.mk](../../mk/build.mk)（`build/meta/interp_large_env.sbi` / `build/interp_large_gc_in.scm` へ `src/driver/interpreter_pure_large_libs.scm` 編入）
- [x] [src/driver/interpreter_pure_large_libs.scm](../../src/driver/interpreter_pure_large_libs.scm)（新規 SSOT：純粋計算系 18 モジュール＋SRFI 64/88/89 の `%eval-register-library!` 登録）
- [x] [src/driver/interpreter_large_libs.scm](../../src/driver/interpreter_large_libs.scm)（ネイティブ OS/POSIX/ソケット/スレッド専用 5 ライブラリ登録へ分離）
- [x] [examples/export/wasm/proteus-wasm-host.js](../../examples/export/wasm/proteus-wasm-host.js)・[site/proteus-wasm-host.js](../../site/proteus-wasm-host.js)（`op === 318` `getrandom` を `virtualNet` 非有効時も安全公開、`crypto.getRandomValues`＋境界チェック）
- [x] [src/driver/vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm)（`proteus-set-frozen-modules!` 下での新規純粋ライブラリ `import` 疎通確認済）
- [x] [scripts/build_playground_assets.sh](../../scripts/build_playground_assets.sh)（`manifest.json` の `proteus-vm.wasm` 説明文更新および `site/playground-assets/` 再生成）
- [x] [site/playground.js](../../site/playground.js)（`vm-json-regex` / `vm-srfi-pure` スニペット追加＋日英ラベル同期）
- [x] [tests/backend/test_proteus_vm_wasm_e2e.sh](../../tests/backend/test_proteus_vm_wasm_e2e.sh)（Group 10：純粋計算系ライブラリ群＋セキュリティ負例 4 件＋新規 `vm-` スニペット実行確認）
- [x] [tests/backend/test_proteus_compiler_wasm_e2e.sh](../../tests/backend/test_proteus_compiler_wasm_e2e.sh)（Group 8 スニペット走査で `vm-` 専用スニペットを AOT 対象外として除外）

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-400**（ReDoS / JSON 深さ・サイズ爆発 / 乱数・PBT 枯渇） | `(scheme regex)` のバックトラックや `(scheme json)` の過大ネスト、`(srfi 252)` / PBT ループによるブラウザタブ停止・OOM | `proteus-vm.wasm` の Fuel ステップ上限（`#!fuel=<N>`, 上限 `10,000,000`）・コピー GC ヒープ上限（`128 MiB`）・JSON 側の `json-nesting-depth-limit` / `json-number-of-character-limit` を維持。Group 10 負例テストで Fuel 超過および過大ネスト JSON が安全にエラー終了することを検証 |
| **CWE-22**（パストラバーサル / サンドボックス脱出） | `lib/core/show_columnar.scm` の `from-file` や `lib/core/property_ext.scm` の環境変数参照経由でのホスト露出 | `from-file` は既存 Wasm VFS（読み取り専用・`..` 拒否）経由で Fail-Closed 保護。`property_ext.scm` の `getenv` は `guard` による安全フォールバックを維持。OS 依存 5 ファイル（`socket.scm` / `posix_srfi170.scm` / `process.scm` / `time_srfi19.scm` / `green_thread.scm`）は `WASM_VM_PURE_LARGE_LIBS` から厳格除外し、Wasm インポートを 4 ホワイトリスト（`env.proteus_host_{write,read,clock_ns,io}`）に固定 |
| **CWE-338**（暗号学的/疑似乱数エントロピー不足） | `(srfi 27)` `random-source-randomize!` が Wasm 上で `sys-getrandom` 失敗または固定シードになるリスク | Issue #1238 で整備済みの `env.proteus_host_io` op=7（`crypto.getRandomValues`）経由で安全にエントロピー供給されることを E2E（Group 10）で検証 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1234-playground-cleanup-legacy-eval-and-add-pure-vm-libs`

1. **Step 1: 旧ミニ評価器 `scripts/playground_scheme_eval.scm` の撤去**
   - `scripts/playground_scheme_eval.scm` を削除。
   - `mk/test_compiler.mk` の `lint_sexpr` 対象リストから `scripts/playground_scheme_eval.scm` を除外。
   - `grep -rn --exclude-dir=closed playground_scheme_eval Makefile mk/ src/ scripts/ tests/ site/ docs/ examples/ .github/` でコード・Makefile 参照が **0 件** であることを確認。
2. **Step 2: 純粋計算系 18 ライブラリの SSOT 分離と `WASM_VM_SRCS` 編入**
   - `src/driver/interpreter_large_libs.scm` を以下 2 ファイルへ分割（重複定義ゼロ）：
     - **`src/driver/interpreter_pure_large_libs.scm`**（新規 SSOT）：
       `(scheme charset)`/`(srfi 14)`, `(scheme json)`/`(srfi 180)`, `(scheme regex)`/`(srfi 115)`, `(scheme text)`/`(srfi 135)`, `(scheme flexvector)`/`(srfi 214)`, `(srfi 207)`, `(scheme bytevector)`, `(srfi 27)`, `(scheme flonum)`/`(srfi 144)`, `(srfi 159)`/`(scheme show)` (+ `base`/`color`/`columnar`/`unicode`), `(srfi 160)`/`(scheme vector)` (+ `base`/各型サブモジュール), `(srfi 64)`, `(srfi 194)`, `(srfi 252)`, `(proteus property)` (+ `shrinker`), `(srfi 88)`, `(srfi 89)` の `%eval-register-library!` 登録を集約。
     - **`src/driver/interpreter_large_libs.scm`**（ネイティブ専用残置）：
       `(srfi 106)`, `(srfi 170)`, `(srfi 19)`, `(srfi 18)`, `(proteus process)` の登録のみを保持。
   - `mk/sources.mk`:
     - `WASM_VM_PURE_LARGE_LIBS`（18 ファイル：`flonum.scm`, `show.scm`, `show_color.scm`, `show_columnar.scm`, `show_unicode.scm`, `homovector.scm`, `charset.scm`, `json.scm`, `regex.scm`, `text.scm`, `flexvector.scm`, `bytestring.scm`, `bytevector_r6rs.scm`, `random.scm`, `random_gen.scm`, `property.scm`, `shrink.scm`, `property_ext.scm`）を定義。
     - `INTERP_LARGE_LIBS = $(WASM_VM_PURE_LARGE_LIBS) lib/core/socket.scm lib/core/posix_srfi170.scm lib/core/process.scm lib/core/time_srfi19.scm lib/core/green_thread.scm` として SSOT 導出。
     - `WASM_VM_STD_LIBS = $(INTERP_STD_CORE_LIBS)` を維持し、`WASM_NET_VM_SRCS` との重複定義を回避しつつ、`WASM_VM_SRCS` へ `$(WASM_VM_PURE_LARGE_LIBS)` と `src/driver/interpreter_pure_large_libs.scm` を編入。
   - `mk/build.mk`:
     - `build/meta/interp_large_env.sbi` および `build/interp_large_gc_in.scm` の依存・連結リストに `src/driver/interpreter_pure_large_libs.scm` を追加。
     - `build/proteus_vm_wasm_in.scm` で `lib/core/stdlib_macros.scm` が必要なマクロ展開を確認し、必要なら先頭へ含める。
   - `mk/test_compiler.mk` の `lint_sexpr` 対象リストに `src/driver/interpreter_pure_large_libs.scm` を追加。
   - *(注記)* `proteus-vm.wasm` のバイナリサイズ増加は `WASM_VM_PURE_LARGE_LIBS` 18 本＋登録コードにより `~4.3〜5.5 MiB` を想定し、既存上限 `< 8 MiB`（`test_proteus_vm_wasm_e2e.sh:35`）内に収める。
3. **Step 3: ビルドおよび Playground アセット再生成**
   - `make -j4 jit cng vm`、`make wasm-vm`、`bash scripts/build_playground_assets.sh` を実行し、`build/proteus-vm.wasm`・`site/playground-assets/`・`manifest.json` を最新同期。
   - 厳格 4-import ホワイトリスト（`proteus_host_{write,read,clock_ns,io}`）と `< 8 MiB` 上限を確認。
4. **Step 4: E2E テスト拡充（`tests/backend/test_proteus_vm_wasm_e2e.sh` Group 10）**
   - 正常系：`(scheme json)`（`string->json` / `json->string`）、`(scheme regex)`（`regexp-extract` / `regexp-replace-all`）、`(scheme charset)`、`(scheme text)`、`(scheme flexvector)`、`(srfi 207)`（bytestring）、`(scheme bytevector)`、`(scheme flonum)`、`(srfi 159)`（`show`）、`(srfi 160)`（`f64vector` 等）、`(srfi 27)`（`random-source-randomize!` 含む）＆ `(srfi 194)`、`(srfi 64)`、`(srfi 252)` の動作を検証。
   - 異常系・セキュリティ負例：過大ネスト JSON 拒否（`json-nesting-depth-limit`）、ReDoS/無限ループ Fuel 遮断、`show` `from-file "../etc/passwd"` の VFS `file-error` 拒否、未収録 OS ライブラリ `(srfi 170)` / `(proteus process)` の `import` 拒否を検証。
5. **Step 5: Playground サンプル・説明文・E2E 除外更新**
   - `site/playground.js` に `vm-` プレフィックスの厳選スニペット（例: `vm-json-regex`、`vm-srfi-pbt`）を日英タイトル・ヒント付きで追加（JA/EN i18n パリティ維持）。
   - `scripts/build_playground_assets.sh` の `manifest.json` 説明文（`proteus-vm.wasm` `descEn`/`descJa`）を更新し、再生成。
   - `tests/backend/test_proteus_compiler_wasm_e2e.sh` Group 8 スニペット走査で `id.startsWith("vm-")` を AOT コンパイラ対象外としてスキップする。
6. **Step 6: 品質ゲート検証**
   - 静的・差分ゲート: `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_wasm_stubs_parity check_scheme_no_diff`
   - Wasm / Playground E2E: `make test_proteus_vm_wasm_e2e test_proteus_compiler_wasm_e2e test_proteus_net_vm_wasm_e2e test_playground_site_e2e`、`python3 scripts/verify_pages_site.py`
   - ネイティブ回帰・不動点: `make -j4 jit cng vm && make test_fast`、`./bootstrap.sh`（`stage2 == stage3`）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `scripts/playground_scheme_eval.scm` が削除され、`Makefile`/`mk/`/`src/`/`scripts/`/`tests/`/`site/`/`.github/` 配下に残留参照が **0 件** であること（`ZERO_REFS`）
- [x] `WASM_VM_PURE_LARGE_LIBS`（18 ファイル）と `src/driver/interpreter_pure_large_libs.scm` が SSOT 分離され、ネイティブ `bin/proteus`・`bin/proteus-vm` および `WASM_NET_VM_SRCS` と重複定義ゼロでビルドできること
- [x] `build/proteus-vm.wasm` が `WebAssembly.validate` を通過し、4-import ホワイトリスト（`env.proteus_host_{write,read,clock_ns,io}`）のみを保持し、ファイルサイズが **`7,536,536 B (7.19 MiB) < 8 MiB`** に収まること
- [x] `make test_proteus_vm_wasm_e2e`（Group 1〜10：JSON / Regex / Charset / Text / Flexvector / Bytestring / Bytevector / Flonum / Show / Homovector / Random (`sys-getrandom` op=318 `crypto.getRandomValues` 連携) / SRFI 64 / SRFI 252 ＋ セキュリティ負例 4 件 ＋ `vm-json-regex`/`vm-srfi-pure`）が 100% PASS すること
- [x] `site/playground.js` の新規 `vm-` スニペットと更新済 `site/playground-assets/` が `make test_proteus_compiler_wasm_e2e`（9/9）、`make test_proteus_net_vm_wasm_e2e`（5/5）、`make test_playground_site_e2e`（4/4, DOM `188/188`, HTTP 200×20）、`python3 scripts/verify_pages_site.py` で 100% PASS すること
- [x] `make verify_zero_gauche`、`make lint_sexpr`（`662/662`）、`make test_lint_sexpr`（`27/27`）、`make test_r7rs_traceability`（`196 .sld`, `84 .scm`）、`make verify_wasm_stubs_parity`、`make check_scheme_no_diff`（0 diff）、`make test_fast`、`./bootstrap.sh`（`stage2-modular == stage3-modular` SHA-256 `7c7450a790e56ac46745a438fb15cf3a0b6c1ced4ec5efa02a855bdc65ff4f09`）が PASS すること
