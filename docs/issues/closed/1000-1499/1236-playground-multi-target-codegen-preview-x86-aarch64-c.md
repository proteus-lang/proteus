---
ID: 1236
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-25
---

# [FEAT/ENH] Playground: x86-64 / AArch64 / C バックエンドのコード生成プレビュー追加（遅延ロード Wasm 分離） (ID: 1236)

## 1. 概要 / Summary
Browser Playground の右パネル・インスペクタに **`ASM / C` タブ**を追加し、エディタ上のコードをブラウザ内だけで **x86-64（GNU Intel 構文）**・**AArch64（GNU ARM64 構文）**・**Portable C99** へコンパイルしてテキストプレビューできる機能を提供する。

既存の `proteus-compiler.wasm`（現在 `9,128,265 B` / `8.71 MiB`、`< 10 MiB` 予算）を肥大化させないため、マルチターゲット・テキスト生成専用の遅延ロード Wasm モジュール **`proteus-codegen-preview.wasm`**（目標サイズ **`< 7.5 MiB`**・外部 import 上限 **4 個**）を分離ビルドし、`site/playground-assets/manifest.json` の `codegenPreview` エントリとして登録する。

### 軽量化・分離設計の根拠
- **除外できる巨大コンポーネント**:
  - `build/proteus_stdlib_wasm_obj.scm`（`2.7 MB` の base64 Wasm32 stdlib オブジェクト — テキスト ASM/C 出力には不要）。
  - `BACKEND_WASM_PASSES`（`wasm_linker.scm`, `170a/b/c/d`, `170_backend_wasm.scm`）。
  - `BACKEND_X86_ELF_PASSES`（`elf64_builder.scm`, `144a_x86_assembler.scm`, `144_backend_x86_elf.scm`）および `154a_aarch64_assembler.scm` / `154_backend_aarch64_elf.scm`（バイナリエンコーダは不要）。
  - `BACKEND_X86_PEEPHOLE_PASSES`（`143a/b/c`, `143` 計 `11,856` 行 — プレビューでは `(pipeline-disable-pass! 'x86-peephole)` とスタブ `(define (optimize-x86-peephole asm) asm)` で安全に無効化）。
- **編入する最小構成**:
  - `build/wasm_stdlib_macros.scm`（`4.6 KB`）＋ `src/backends/common/export_abi.scm` ＋ `BACKEND_X86_CODEGEN_PASSES`（`9,507` 行）＋ `150_backend_aarch64.scm`（`2,082` 行）＋ `160_backend_c.scm`（`3,616` 行）を `--wasm-ld --gc-sections` でデッドストリップ。
  - `src/workbench/cogen.scm` は既に `WASM_COMPILER_BASE_SRCS` に含まれており、Scheme（`scheme` モード、`define-export` 含む）と Rule DSL（`mini_rules` の `#!mode=cogen`）の双方をそのままプレビュー可能。
- **既存バックエンド無改変（ゼロ差分保証）**:
  - `140d_x86_emit.scm`・`150_backend_aarch64.scm`・`160_backend_c.scm` の全テキスト出力は既存の `(set-emit-line-sink! sink)`（`140a_x86_isel.scm` 定義）を経由することを実測確認済み。`140_backend_x86_64.scm` / `150_backend_aarch64.scm` / `160_backend_c.scm` は一切変更せず、`make check_scheme_no_diff` 0 差分を保証する。
  - ※ `140d_x86_emit.scm:431`（`%label`）のみ `sink` が非 `#f` の場合に `sink` を呼ぶ契約のため、プレビュー側では必ず `(set-emit-line-sink! ...)` を設定して呼び出す。
- **ベースライン出力サイズ実測（`fib(10)`、`./bin/proteus build`）**:
  - `x86-64`: `111,377 B`（`4,745` 行、先頭 `fib` 定義: `388` 行目）
  - `aarch64`: `21,716 B`（`883` 行、先頭 `fib` 定義: `56` 行目）
  - `c`: `42,063 B`（`1,073` 行、先頭 `fib` 定義: `693` 行目）
  - いずれも `256 KiB` プレビュー上限内に収まる（関数ジャンプ・検索フィルタの併用で即座にユーザーコード位置へ到達可能）。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue:
  - [1199](1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md)（Wasm コンパイルパイプライン統一・ドライバ軽量化）
  - [1201](1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md)（`--wasm-ld --gc-sections` による宣言的スライシング）
  - [1204](1204-align-wasm-slim-compile-pipeline-and-feature-gate-stubs.md)（`verify_wasm_stubs_parity.py` によるスタブ整合性検証）
  - [1228](1228-simplify-playground-plan-a-clean-collapsible-ide.md)（Google Docs 型 6 メニュー IDE）
  - [1229](1229-rebuild-wasm-artifacts-and-playground-assets-after-1217-1223.md)（Wasm32 成果物・Playground アセット再ビルド）
  - [1235](1235-playground-live-direct-cogen-dsl-specialization.md)（Direct Cogen ライブ生成体験強化）
- 関連設計書:
  - [DSN-33-13: Typed Machine LIR & Multi-Target Backend Architecture](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14: Zero-Friction FFI & Wasm Export Factory](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規・更新対象
- [x] [src/driver/wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm)（新規: `optimize-x86-peephole` 等の軽量無効化スタブ 23 件）
- [x] [src/driver/wasm_codegen_preview_main.scm](../../../../src/driver/wasm_codegen_preview_main.scm)（新規: `#!target=<x86-64|aarch64|c>`＋任意 `#!mode=<scheme|cogen>`・`32 KiB` 入力上限・`set-emit-line-sink!` `256 KiB` 打ち切り・プロトコル `OK\n<text>\x1f<totalBytes>\x1f<truncatedFlag>`）
- [x] [mk/sources.mk](../../../../mk/sources.mk)（`WASM_CODEGEN_PREVIEW_SRCS` の宣言的定義）
- [x] [mk/build.mk](../../../../mk/build.mk)（`build/proteus_codegen_preview_wasm_in.scm`, `build/proteus_codegen_preview.wasm.o`, `build/proteus-codegen-preview.wasm`, `wasm-codegen-preview` ターゲット）
- [x] [Makefile](../../../../Makefile)（`.PHONY` へ `wasm-codegen-preview`, `test_proteus_codegen_preview_wasm_e2e` 追加）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)（`lint_sexpr` へ新ドライバ 2 ファイル追加、`test_proteus_codegen_preview_wasm_e2e` ターゲット追加＆`test_wasm_e2e` 編入）
- [x] [scripts/verify_wasm_stubs_parity.py](../../../../scripts/verify_wasm_stubs_parity.py)（`wasm_codegen_preview_stubs.scm` の arity パリティ検証追加＆識別子境界正規表現修正 `(?=[\s\)])`）
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)（`make wasm-codegen-preview`・`site/playground-assets/proteus-codegen-preview.wasm` コピー・`manifest.json` `codegenPreview` エントリ出力）
- [x] [scripts/verify_pages_site.py](../../../../scripts/verify_pages_site.py)（`manifest.json` `codegenPreview.wasm` の CWE-22 パス境界・存在・非空検証追加）
- [x] [site/playground.html](../../../../site/playground.html)（右パネル `#pg-tab-codegen` [7 タブ化]・`#pg-panel-codegen`・View メニュー `#pg-mi-view-codegen`・ターゲット選択・生成ボタン・関数ジャンプ・フィルタ・全文/省略トグル・コピー・ダウンロード・メタ・プレビュー・案内；インライン `style=` ゼロ）
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)（`type: "codegen-preview"` ハンドラ、`ALLOWED_CODEGEN_TARGETS` ホワイトリスト、`proteus-codegen-preview.wasm` 遅延ロード＆キャッシュ、進行通知 `downloading`/`compiling`）
- [x] [site/playground.js](../../../../site/playground.js)（`runCodegenPreview()`、関数/シンボルジャンプパーサ [`x86-64`/`aarch64` ラベル & `c` 関数定義]、検索フィルタ・ウィンドウ表示・Blob ダウンロード [`.s`/`.c`]、ソース編集時キャッシュ無効化、日英 i18n パリティ＋`tips.tabCodegen` 23 キー、Zero-`innerHTML`）
- [x] [site/styles.css](../../../../site/styles.css)（`.pg-codegen-bar` ライト/ダーク両テーマスタイル、括弧パリティ `384 == 384`）
- [x] [tests/backend/test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)（新規: Wasm 検証・4-import 検査・`< 7.5 MiB` 予算・`x86-64`/`aarch64`/`c` 正常系＋`cogen` モード＋CWE-20/400 負例＋決定性検証）
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（`role="tab"`/`tabpanel` 7 件・新規 DOM ID パリティ `205/205`・`codegenPreview` CWE-22 負例・HTTP 200 × `21` 確認・ライブ `proteus-codegen-preview.wasm` スモーク・I18N tips `23` キーパリティ）

### 変更しない基準ファイル（不変性維持）
- [src/backends/x86_64/140_backend_x86_64.scm](../../../../src/backends/x86_64/140_backend_x86_64.scm)
- [src/backends/aarch64/150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)
- [src/backends/c/160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)
  - 既存の `set-emit-line-sink!` フックをそのまま利用し、Scheme/C99 コード生成差分ゼロを保証する。

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-20**（不正ターゲット・モード指定） | `#!target=` / `#!mode=` への任意値注入による想定外分岐や異常終了 | Wasm 側（`%wcp-parse-header`）および Worker 側（`ALLOWED_CODEGEN_TARGETS = new Set(["x86-64", "aarch64", "c"])`）の二重ホワイトリスト検証で Fail-Closed 拒否 |
| **CWE-22**（パストラバーサル） | `manifest.json` の `codegenPreview.wasm` による `playground-assets/` 外参照 | `scripts/verify_pages_site.py` で `is_relative_to(assets_dir)`・相対パス・非空検証を強制し、`test_playground_site_e2e.sh` に負例を追加 |
| **CWE-79**（XSS / DOM Injection） | 生成アセンブリ・C コード・エラー診断・関数名一覧の描画経由でのスクリプト注入 | すべて `textContent` および DOM API（`createElement`）のみで描画し、`innerHTML`・インライン `style=` を厳禁（`verify_pages_site.py` で静的強制） |
| **CWE-400**（DoS / 出力・メモリ枯渇） | 巨大入力や大規模コード生成によるブラウザタブ停止・メモリ超過 | 入力 `32 KiB` 上限、`*emit-line-sink*` 蓄積時の `256 KiB` 打ち切り（打ち切り到達後は後続行を破棄し `totalBytes` のみ加算）、Worker 側 `15,000 ms` タイムアウト強制再起動 |
| **Import サンドボックス逸脱** | 分離 Wasm モジュールが想定外のホスト権限を要求 | `proteus-codegen-preview.wasm` の外部 import を既存 4 本（`env.proteus_host_{write,read,clock_ns,io}`）以下に制限し、E2E で検証 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1236-playground-multi-target-codegen-preview-x86-aarch64-c`

1. **Step 1: プレビュー専用ドライバ＆スタブの作成（`src/driver/wasm_codegen_preview_{stubs,main}.scm`）**
   - `wasm_codegen_preview_stubs.scm`: `wasm_compiler_stubs.scm` の不要フックに加え、`optimize-x86-peephole`（`(define (optimize-x86-peephole asm) asm)`）や `c-export-header-path` 等の軽量スタブを定義（`scripts/verify_wasm_stubs_parity.py` で arity 一致を保証）。
   - `wasm_codegen_preview_main.scm`:
     - stdin プロトコル: `#!target=<x86-64|aarch64|c>\n`（必須またはデフォルト `x86-64`）および任意 `#!mode=<scheme|cogen>\n` に続くソースコード（最大 `32,768 B`）。
     - コンパイル実行: `(pipeline-disable-pass! 'x86-peephole)` を設定し、`scheme` 時は `extract-define-export-forms` + `wasm-pipeline-slim-compile-to-lir` 相当のスリム経路、`cogen` 時は `%cogen-host-parse-guest` / `%cogen-host-specialize` 経由で LIR を生成。
     - 出力捕捉: `(set-emit-line-sink! ...)` で各行を蓄積。合計バイト数が `262,144 B (256 KiB)` を超えた場合はバッファ追加を停止し、`truncatedFlag=1` と `totalBytes` のみを更新（CWE-400）。終了時は必ず `(set-emit-line-sink! #f)` で復元。
     - stdout プロトコル: 成功時 `OK\n<text>\x1f<totalBytes>\x1f<truncatedFlag>`（return `0`）、失敗時 `\x1fError: <diagnostic>`（return `-1`）。
     - self-hosting 制約（2 引数 `+`/`*`、非 first-class `car`/`cdr`、ゼロ Gauche）を厳守。
2. **Step 2: ビルド定義・スタブ検証・アセット生成スクリプト整備（`mk/sources.mk`, `mk/build.mk`, `Makefile`, `mk/test_compiler.mk`, `scripts/verify_wasm_stubs_parity.py`, `scripts/build_playground_assets.sh`, `scripts/verify_pages_site.py`）**
   - `mk/sources.mk` に `WASM_CODEGEN_PREVIEW_SRCS` を宣言的に追加（`WASM_COMPILER_BASE_SRCS` + `WASM_COMPILER_FRONTEND_SRCS` + `WASM_COMPILER_LIR_SRCS` + `src/backends/common/export_abi.scm` + `BACKEND_X86_CODEGEN_PASSES` + `150_backend_aarch64.scm` + `160_backend_c.scm` + `wasm_codegen_preview_{stubs,main}.scm`、`proteus_stdlib_wasm_obj.scm`・`BACKEND_WASM_PASSES`・`BACKEND_X86_ELF_PASSES`・`BACKEND_X86_PEEPHOLE_PASSES`・`154*` を除外）。
   - `mk/build.mk` に `build/proteus_codegen_preview_wasm_in.scm` / `.wasm.o` / `build/proteus-codegen-preview.wasm` および `wasm-codegen-preview` ターゲットを追加（`PATH=/nonexistent ./bin/proteus build --target=wasm-js-obj` + `--wasm-ld --gc-sections`）。
   - `Makefile` の `.PHONY` へ `wasm-codegen-preview`, `test_proteus_codegen_preview_wasm_e2e` を追加し、`mk/test_compiler.mk` の `lint_sexpr` 対象へ新ドライバ 2 ファイルを追加。
   - `scripts/verify_wasm_stubs_parity.py` を拡張して `wasm_codegen_preview_stubs.scm` の arity パリティも検証。
   - `scripts/build_playground_assets.sh` で `make wasm-codegen-preview` を実行し、`site/playground-assets/proteus-codegen-preview.wasm` 配置と `manifest.json` `codegenPreview`（`wasm`, `wasmBytes`, `imports`）出力を追加。
   - `scripts/verify_pages_site.py` に `manifest.json` `codegenPreview.wasm` の CWE-22 パス境界・存在・非空検証を追加。
3. **Step 3: Worker 遅延ロード＆プロトコル実装（`site/playground-worker.js`）**
   - `ALLOWED_CODEGEN_TARGETS = new Set(["x86-64", "aarch64", "c"])` を定義。
   - `type: "codegen-preview"` メッセージハンドラで `manifest.codegenPreview.wasm` を既存 `getModuleInfo(...)` 経由で**初回選択時のみ遅延ロード・キャッシュ**（`emitProgress(..., "downloading" | "compiling")` を発行）。
   - `scheme` / `mini_rules` プリセットに対応し、レスポンス `{ id, ok, type: "codegen-preview", target, mode, text, totalBytes, truncated, compileMs, wasmBytes, imports, error }` を返却。
4. **Step 4: Playground UI・関数ジャンプ・ダウンロード実装（`site/playground.html`, `site/playground.js`, `site/styles.css`）**
   - `site/playground.html`:
     - 右パネルに 7 つ目のタブ `#pg-tab-codegen`（`ASM / C`）と `#pg-panel-codegen`、View メニュー項目 `#pg-mi-view-codegen` を追加。
     - パネル内にターゲット選択 `#pg-codegen-target`（`x86-64` / `aarch64` / `c`）、生成ボタン `#pg-codegen-run`、関数ジャンプ `#pg-codegen-func-select`、フィルタ `#pg-codegen-filter`、全文/省略トグル `#pg-codegen-toggle-full`、コピー `#pg-copy-codegen`、ダウンロード `#pg-dl-codegen`、メタ表示 `#pg-codegen-meta`、プレビュー `#pg-preview-codegen`、案内 `#pg-guide-codegen` を配置（インライン `style=` なし）。
   - `site/playground.js`:
     - `runCodegenPreview()`（`timeoutMs = 15000`、`source`/`target`/`preset` キー単位のインメモリキャッシュ、ソース編集時無効化）。
     - ターゲット別の関数/シンボル抽出パーサ（`x86-64`/`aarch64` はラベル行 `^[A-Za-z_.$][A-Za-z0-9_.$]*:`、`c` はトップレベル関数定義 `^(?:static\s+)?(?:uint64_t|int64_t|int32_t|void|double)\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(`）。
     - 検索フィルタ・省略/全文切替・Blob ダウンロード（`preview_<target>.s` / `preview_c.c`、`revokeObjectURL` 徹底）。
     - `I18N.ja` / `I18N.en` 両方にラベル・ガイド・`tips.tabCodegen` を追加し 100% パリティ維持（Zero-`innerHTML`）。
   - `site/styles.css`: Codegen ツールバー・バッジをライト/ダーク両テーマ対応で追加し、`{` == `}` 括弧パリティを維持。
5. **Step 5: 新規 E2E テスト作成・既存テスト更新・全品質ゲート検証**
   - `tests/backend/test_proteus_codegen_preview_wasm_e2e.sh` を新規作成：
     - `WebAssembly.validate`、4-import ホワイトリスト、バイナリサイズ `< 7.5 MiB` 予算。
     - `fib(10)` における `x86-64` / `aarch64` / `c` 正常系（それぞれの構文特徴・`fib` シンボル出現確認）。
     - `cogen` モード（`mini_rules` ルール）における `x86-64` / `aarch64` / `c` 正常系。
     - 決定性チェック（同一入力のバイト完全一致）および負例（不正 `#!target=`, 不正 `#!mode=`, `> 32 KiB` 入力, 空入力, `256 KiB` 超え出力のトランケート確認）。
   - `tests/backend/test_playground_site_e2e.sh` を更新：
     - `role="tab"` 7 件化、新規 DOM ID パリティ、`codegenPreview.wasm` CWE-22 負例、HTTP 200 確認、`I18N` tips `23` キーパリティ、ライブ `proteus-codegen-preview.wasm` スモーク検証を追加。
   - 実行ゲート: `make test_proteus_codegen_preview_wasm_e2e`、`make test_playground_site_e2e`、`make test_proteus_compiler_wasm_e2e`、`make test_proteus_vm_wasm_e2e`、`python3 scripts/verify_pages_site.py`、`make verify_wasm_stubs_parity`、`make verify_zero_gauche lint_sexpr test_lint_sexpr check_scheme_no_diff`。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `proteus-compiler.wasm` のバイナリサイズが不変（`9,128,265 B` / `8.71 MiB`）であり、`proteus-codegen-preview.wasm` が **`6,738,371 B`（`6.43 MiB < 7.5 MiB`）**・外部 import **4 個**でビルド・遅延ロードされること
- [x] Playground 右パネルの `ASM / C` タブで `x86-64` / `AArch64` / `C` プレビューが動作し、`scheme` と `mini_rules`（`cogen`）の双方で関数ジャンプ・フィルタ・コピー・ダウンロード（`.s`/`.c`）が機能すること
- [x] 入力 `32 KiB` 上限・出力 `256 KiB` トランケート（CWE-400）、ターゲット/モード二重ホワイトリスト（CWE-20）、`manifest.json` パス境界（CWE-22）、Zero-`innerHTML`・Zero-inline-`style=`（CWE-79）がすべて検証済みであること
- [x] `src/backends/x86_64/140_backend_x86_64.scm`・`src/backends/aarch64/150_backend_aarch64.scm`・`src/backends/c/160_backend_c.scm` に変更がないこと
- [x] `make test_proteus_codegen_preview_wasm_e2e`、`make test_playground_site_e2e`、`make test_proteus_compiler_wasm_e2e`、`make test_proteus_vm_wasm_e2e`、`python3 scripts/verify_pages_site.py`、`make verify_wasm_stubs_parity`、`make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff` が 100% PASS すること

---

## 7. 完了記録 / Completion Notes（2026-12-25）
- **`build/proteus-codegen-preview.wasm`**: `6,738,371 B`（`6.43 MiB < 7.5 MiB`）、4 imports (`env.proteus_host_{write,read,clock_ns,io}`)、ゼロツールチェーン Wasm32 ビルド成功。
- **`build/proteus-compiler.wasm`**: `9,128,265 B`（`8.71 MiB`）で不変。
- **`make verify_wasm_stubs_parity`**: PASS（`17` compiler スタブ、`23` codegen-preview スタブ、`10` slim パス）。副次的に `verify_wasm_stubs_parity.py` のプレフィックス誤マッチ正規表現を `(?=[\s\)])` へ修正。
- **`make test_proteus_codegen_preview_wasm_e2e`**: PASS（5/5 グループ、`scheme/x86-64` `108,735 B`・`scheme/aarch64` `19,052 B`・`scheme/c` `42,001 B`・`cogen/{x86-64,aarch64,c}` [`proteus_fn_eval_rule`]・決定性・CWE-20/400 負例・`256 KiB` トランケート `296,185 B -> 262,193 B`）。
- **`make test_playground_site_e2e`**: PASS（4/4 グループ、セキュリティ負例 12/12、DOM ID `205/205`、`codegenPreview` CWE-22 負例、ライブ `x86-64`/`aarch64`/`c` スモーク、I18N tips `23/23`、HTTP 200 × `21`）。
- **`python3 scripts/verify_pages_site.py`**: PASS（3 HTML / 5 JS / 11 必須アセット）。
- **`make test_proteus_compiler_wasm_e2e`**: PASS（9/9 グループ）。
- **`make test_proteus_vm_wasm_e2e`**: PASS（10/10 グループ、`7,536,536 B`）。
- **`make verify_zero_gauche lint_sexpr test_lint_sexpr check_scheme_no_diff`**: PASS（`664` ファイル balanced、`27/27`、`0 diff lines`）。
- **バックエンド不変性**: `140_backend_x86_64.scm` / `150_backend_aarch64.scm` / `160_backend_c.scm` の `git diff` 空。
- **CSS 括弧パリティ**: `384 == 384` PASS。
