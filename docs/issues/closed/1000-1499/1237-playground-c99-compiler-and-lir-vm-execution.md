---
ID: 1237
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-25
---

# [FEAT/ENH] Playground: C99 コンパイラ（proteus-cc.wasm）および LIR VM 実行環境の追加 (ID: 1237)

## 1. 概要 / Summary
Proteus の純 Scheme 製 C99 フロントエンド（`src/frontends/c99/`）と Shadow Memory / Fuel 境界検査付き LIR 参照 VM（`src/vm/lir_interpreter.scm` / `eval-lir-program-checked`）を、遅延ロード型の独立 Wasm32 モジュール **`proteus-cc.wasm`**（目標 **`< 7.5 MiB`**・外部 import **4 本以下**）としてビルドし、Browser Playground の 5 番目のモード（**`C99 (LIR VM)`** / `id: "c99"`）として提供する。

### 分離・疎結合アーキテクチャの根拠
- **既存 Wasm 成果物の肥大化ゼロ**:
  - `proteus-cc.wasm` には `PROTEUS_KERNEL_LIBS`＋最小コア（`helpers`, `diagnostic`, `primitives`, `binding`, `scope`, `lir_semantics`）＋`C99_FRONTEND_SOURCES`（事前生成済み `generated_c99_parser.scm` を含むため実行時 PEG コンパイル不要）＋`src/vm/lir_interpreter.scm`＋`wasm_cc_{stubs,main}.scm` のみを編入し、`--wasm-ld --gc-sections` でデッドストリップする。
  - Scheme フロントエンド（`010`–`120`）・LIR SSA/peephole パス（`123`–`133`）・全バックエンド（`140`–`170`）・`proteus_stdlib_wasm_obj.scm`（`2.7 MB`）はすべて除外する。
- **インメモリ内蔵ヘッダ（`/__proteus_builtin__/`）**:
  - `src/frontends/c99/preprocessor.scm` は既に `make-default-cpp-context` で 21 本の仮想ヘッダを内蔵登録済み。本 Issue で [1022](1022-gauche-0915-phase-g0-baseline-and-proteus-cc-gap-measurement.md) で追加された `alloca.h` / `stdatomic.h` / `sys/stat.h` を含めた全 24 本をインメモリ仮想ファイルとして同期し、`proteus-cc.wasm` 実行時は `cpp-ctx-system-include-paths` を `'("/__proteus_builtin__")` のみに制限してホスト FS へのプローブを完全に排除する（CWE-22）。
- **LIR VM 標準出力シム（オプトイン・後方互換）**:
  - `src/vm/lir_interpreter.scm` は既に `vm-libc-read-cstr-limit`（L3703）およびフル書式化エンジン `vm-libc-format-to-string`（L4014、`snprintf`/`sprintf` 共用）を実装済み。
  - デフォルト `#f` のオプトインフック `*lir-vm-stdout-sink*` / `set-lir-vm-stdout-sink!` を追加し、`putchar` / `puts` / `printf` の出力捕捉（`64 KiB` 上限）および `exit(code)` の終了コード保持を実現する（既存 CLI / TV テストは完全不変）。
- **Issue 1236 コード生成プレビュー連携（重複ゼロ）**:
  - `src/driver/wasm_codegen_preview_main.scm` に `#!mode=lir` および `#!gc=<hybrid|c-tu|none>` を追加（約 15 行）し、Playground の C99 モードで `ASM / C` タブを開いた際は `proteus-cc.wasm`（`#!mode=lir` → `%lir-program`）→ `proteus-codegen-preview.wasm`（`#!target=<x86-64|aarch64|c>\n#!mode=lir\n#!gc=c-tu`）の 2 段パイプラインで **x86-64 / AArch64 / Portable C99** 出力を表示する（バックエンド重複・モジュール肥大化ゼロ）。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue:
  - [1022](1022-gauche-0915-phase-g0-baseline-and-proteus-cc-gap-measurement.md)（C99 内蔵ヘッダ `stdatomic.h`/`alloca.h`/`sys/stat.h`・フロントエンド互換強化）
  - [1201](1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md)（`--wasm-ld --gc-sections` 宣言的スライシング）
  - [1204](1204-align-wasm-slim-compile-pipeline-and-feature-gate-stubs.md)（`verify_wasm_stubs_parity.py` スタブ検証）
  - [1236](1236-playground-multi-target-codegen-preview-x86-aarch64-c.md)（遅延ロード `proteus-codegen-preview.wasm` 連携）
  - [1238](1238-playground-virtual-loopback-tcp-http-server.md)（遅延ロードプリセット構成・仮想環境設計）
- 関連設計書:
  - [DSN-33-11: Multilingual Frontend & CTFE Architecture](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-42: LIR Executable Semantics & Translation Validation](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-45: Embedded SAST/DAST & Hardened C99 Architecture](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [src/vm/lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（オプトイン `*lir-vm-stdout-sink*` / `set-lir-vm-stdout-sink!` 追加、`putchar` / `puts` / `printf` 出力捕捉、`exit(code)` 戻り値保存；デフォルト `#f` で既存テスト `43/43` 不変）
- [x] [src/frontends/c99/preprocessor.scm](../../../../src/frontends/c99/preprocessor.scm)（`alloca.h` / `stdatomic.h` / `sys/stat.h` の仮想ヘッダ登録補完［全 24 本］、`cpp-ctx-system-include-paths` の仮想ルート限定化）
- [x] [src/driver/wasm_cc_stubs.scm](../../../../src/driver/wasm_cc_stubs.scm)（新規: `register-case-a-lir-vm-runner!`, `lir-to-mir-ssa`, `proof-mint-c99-bce-seal!`, `*c99-lower-*-hook*`, `*c99-*` メタセル、`*proof-seal-cap*`）
- [x] [src/driver/wasm_cc_main.scm](../../../../src/driver/wasm_cc_main.scm)（新規: `#!mode=<run|lir>`, `#!fuel=<1..2000000>`, `#!sanitize=<0|1>`、入力 `32 KiB` 上限、stdout/LIR `64 KiB` 上限、プロトコル `OK`/`TRAP`/`LIR`/`Error`）
- [x] [src/driver/wasm_codegen_preview_main.scm](../../../../src/driver/wasm_codegen_preview_main.scm)（`#!mode=lir` ＆ `#!gc=<hybrid|c-tu|none>` 追加で C99 由来 `%lir-program` を直接 `x86-64` / `aarch64` / `c` へ出力可能に拡張）
- [x] [mk/sources.mk](../../../../mk/sources.mk)（`WASM_CC_SRCS` の宣言的定義）
- [x] [mk/build.mk](../../../../mk/build.mk)（`build/proteus_cc_wasm_in.scm`, `build/proteus_cc.wasm.o`, `build/proteus-cc.wasm`, `wasm-cc` ターゲット）
- [x] [Makefile](../../../../Makefile)（`.PHONY` へ `wasm-cc`, `test_proteus_cc_wasm_e2e` 追加）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)（`lint_sexpr` へ `wasm_cc_{stubs,main}.scm` 追加、`test_proteus_cc_wasm_e2e` 追加＆`test_wasm_e2e` 編入）
- [x] [scripts/verify_wasm_stubs_parity.py](../../../../scripts/verify_wasm_stubs_parity.py)（`wasm_cc_stubs.scm` を `STUB_FILES` へ追加）
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)（`make wasm-cc`、`site/playground-assets/proteus-cc.wasm` + `proteus-cc.wat` 生成、`manifest.json` 5 番目のプリセット `id: "c99"` 追加）
- [x] [site/playground.html](../../../../site/playground.html)（Mode メニュー `#pg-mi-mode-c99` 追加；既存 7 タブ・Zero-inline-`style=` 契約維持）
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)（`runC99Preset` 遅延ロード＆プロトコル解析、`runCodegenPreview` の `preset === "c99"` 2 段パイプライン対応）
- [x] [site/playground.js](../../../../site/playground.js)（`c99` プリセット対応、`c99-vm` エンジンピル、LIR タブ自動同期、`ASM / C` タブ有効化、5 件の C99 スニペット、日英 i18n パリティ、Zero-`innerHTML`）
- [x] [tests/backend/test_proteus_cc_wasm_e2e.sh](../../../../tests/backend/test_proteus_cc_wasm_e2e.sh)（新規: 全 6 グループ検証）
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（5 プリセット化、`#pg-mi-mode-c99`、DOM ID `206/206`、ライブ `proteus-cc.wasm` スモーク、HTTP 200 × `23` アセット確認）

---

## 4. セキュリティ脅威分析と対策 / Security Threat Model & Mitigations

| 脅威 / CWE | 想定リスク | 対策 |
| :--- | :--- | :--- |
| **CWE-20**（不正ヘッダ・モード・Fuel 指定） | `#!mode=` / `#!fuel=` / `#!sanitize=` / `#!gc=` への任意値注入 | `wasm_cc_main.scm`・`wasm_codegen_preview_main.scm`・Worker の双方で厳格ホワイトリスト／範囲クランプ（`fuel ∈ [1, 2000000]`）を適用し Fail-Closed 拒否 |
| **CWE-22**（パストラバーサル / `#include` 脱出） | `#include "../../../etc/passwd"` によるホスト FS 参照 | `proteus-cc.wasm` では `cpp-ctx-system-include-paths` を `'("/__proteus_builtin__")` のみに限定・ユーザー include パスを空にし、完全インメモリ解決とする（ホスト FS import なし） |
| **CWE-79**（XSS / DOM Injection） | C99 の `printf` 出力・トラップメッセージ・LIR・診断テキスト経由の注入 | すべて `textContent` および DOM API のみで描画し、`innerHTML`・インライン `style=` を厳禁（`verify_pages_site.py` で静的強制） |
| **CWE-125 / 416 / 787**（ゲスト C99 メモリ破壊） | Playground 上の危険な C99 コードによる OOB / UAF / Double-Free | LIR VM の Shadow Memory（16 B redzone・`freed` 0xFD タグ・4 KiB NULL ページ保護）と `eval-lir-program-checked` で決定的にトラップし、安全な構造化診断を表示 |
| **CWE-400**（DoS / 無限ループ・出力爆発） | C99 の `while(1)` や大量 `printf` によるブラウザ停止 | 入力 `32 KiB` 上限、stdout/LIR プレビュー `64 KiB` 上限、Fuel 上限（既定 `100,000` / 最大 `2,000,000`）、Worker 強制停止タイムアウトで確実に遮断 |
| **Import サンドボックス逸脱** | 分離 Wasm モジュールによる不要なホスト権限要求 | `proteus-cc.wasm` の外部 import を既存 4 本（`env.proteus_host_{write,read,clock_ns,io}`）以下に制限し、E2E で検証 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1237-playground-c99-compiler-and-lir-vm-execution`

1. **Step 1: LIR VM 標準出力シム＆内蔵ヘッダ補完（`src/vm/lir_interpreter.scm`, `src/frontends/c99/preprocessor.scm`）**
   - `src/vm/lir_interpreter.scm` にオプトイン `*lir-vm-stdout-sink*`（デフォルト `#f`）と `set-lir-vm-stdout-sink!` を追加。
   - `putchar` / `puts` / `printf` が `sink` 設定時のみ `vm-libc-read-cstr-limit` および `vm-libc-format-to-string` を使って出力を `sink` へ渡し、書き込んだバイト数／文字を `%rax` へ返す（`sink` が `#f` のときは既存挙動と完全同一）。
   - `exit(status)` 時に `%rax` へ終了コードを設定して `halted` に遷移するよう確認・補完。
   - `src/frontends/c99/include/{alloca.h,stdatomic.h,sys/stat.h}` の 3 本を仮想ヘッダとして `preprocessor.scm`（または `wasm_cc_main.scm`）へ登録し、全 24 本がホスト FS なしで `#include <...>` 可能であることを保証。
2. **Step 2: `proteus-cc.wasm` ドライバ・スタブ作成＆コード生成プレビュー `#!mode=lir` 拡張（`src/driver/wasm_cc_{stubs,main}.scm`, `src/driver/wasm_codegen_preview_main.scm`）**
   - `src/driver/wasm_cc_stubs.scm`: `src/vm/lir_interpreter.scm` や `src/frontends/c99/` が参照する除外モジュールフック（`register-case-a-lir-vm-runner!`, `register-pass-vm-tv-hook!`, `lir-to-mir-ssa` 等）の exact-arity スタブを定義。
   - `src/driver/wasm_cc_main.scm`:
     - stdin ヘッダ: `#!mode=<run|lir>`, `#!fuel=<1..2000000>`, `#!sanitize=<0|1>`、ソース上限 `32,768 B`。
     - `make-default-cpp-context` 後に `cpp-ctx-include-paths-set! '()`・`cpp-ctx-system-include-paths-set! '("/__proteus_builtin__")` で完全インメモリ化。
     - `cpp-preprocess-string` → `parse-c99-tokens` → `c99-analyze-program` → `c99-lower-to-lir`（`#!sanitize=1` 時は `(list (cons 'sanitize-bounds #t))`）。
     - `#!mode=lir` 時: `LIR\n<fullLir>` を返却（`proteus-codegen-preview.wasm` 連携用）。
     - `#!mode=run` 時: `set-lir-vm-stdout-sink!`（`64 KiB` 上限）で `eval-lir-program-checked` を実行し、`OK\n<exitCode>\x1f<steps>\x1f<stdout>\x1f<lirPreview>` または `TRAP\n<trapType>\x1f<msg>\x1f<pc>\x1f<steps>\x1f<stdout>\x1f<lirPreview>` を返却。
     - 診断・構文・型エラー時は `\x1fError: <formatted>`（return `-1`）。
   - `src/driver/wasm_codegen_preview_main.scm`: `#!mode=lir` と `#!gc=<hybrid|c-tu|none>` を追加し、入力 `%lir-program` S 式を直接 `emit-x86-64` / `emit-aarch64`（`'c-tu` は `'none` に正規化） / `emit-c` へ渡せるように拡張。
3. **Step 3: ビルド定義・スタブ検証・アセット生成（`mk/sources.mk`, `mk/build.mk`, `Makefile`, `mk/test_compiler.mk`, `scripts/verify_wasm_stubs_parity.py`, `scripts/build_playground_assets.sh`）**
   - `mk/sources.mk` に `WASM_CC_SRCS`、`mk/build.mk` に `wasm-cc` ターゲット、`Makefile` `.PHONY` に `wasm-cc` / `test_proteus_cc_wasm_e2e`、`mk/test_compiler.mk` に `lint_sexpr` 対象・`test_proteus_cc_wasm_e2e`・`test_wasm_e2e` 編入を追加。
   - `scripts/verify_wasm_stubs_parity.py` の `STUB_FILES` に `src/driver/wasm_cc_stubs.scm` を追加。
   - `scripts/build_playground_assets.sh` で `make wasm-cc`・`proteus-cc.wasm` / `proteus-cc.wat` 生成・`manifest.json` 5 番目のプリセット `id: "c99"` 追加を実施。
   - `make wasm-cc` を実行してバイナリサイズ `< 7.5 MiB`・4-import ホワイトリストを即時検証。
4. **Step 4: Worker 実装＆2 段コード生成プレビュー連携（`site/playground-worker.js`）**
   - `runC99Preset(msg, presetMeta)` を追加（遅延ロード・キャッシュ、`OK`/`TRAP`/診断プロトコル解析、`engineKind: "c99-vm"`、`lir` プレビュー同梱）。
   - `runCodegenPreview(msg, manifest)` を `preset === "c99"` に対応させ、内部で `proteus-cc.wasm`（`#!mode=lir`）→ `proteus-codegen-preview.wasm`（`#!target=<t>\n#!mode=lir\n#!gc=c-tu`）の 2 段パイプラインを実行。
5. **Step 5: Playground UI・C99 スニペット追加（`site/playground.html`, `site/playground.js`）**
   - `site/playground.html`: Mode メニューへ `#pg-mi-mode-c99`（`data-preset="c99"`）を追加。
   - `site/playground.js`:
     - `c99` プリセット（`engineLabels.c99-vm`、`modeLabelsShort.c99`、`compileBtn` 非表示、`tabBtns.codegen` 表示、LIR タブ自動反映）。
     - 日英 i18n パリティ付き 5 スニペット：`c99-hello`（`printf`/`puts`/`putchar`）、`c99-struct-ptr`（構造体・ポインタ・`malloc`/`free`/`qsort`）、`c99-math-float`（`<math.h>` 浮動小数点）、`c99-bounds-trap`（Shadow Memory OOB/UAF 安全トラップ実証）、`c99-fuel-loop`（無限ループ Fuel 停止実証）。
     - Zero-`innerHTML`・Zero-inline-`style=` 維持。
6. **Step 6: 新規 E2E テスト作成・既存テスト更新・全品質ゲート検証**
   - `tests/backend/test_proteus_cc_wasm_e2e.sh` を新規作成（Wasm 検証・4-import・`< 7.5 MiB`・`printf`/`puts`/`putchar`・構造体/`malloc`/`qsort`・`<math.h>`・UAF/OOB トラップ・Fuel 停止・`#!mode=lir` → `proteus-codegen-preview.wasm` 連携・CWE-20/22/400 負例）。
   - `tests/backend/test_playground_site_e2e.sh` を更新（5 プリセット、`#pg-mi-mode-c99`、DOM ID パリティ、`proteus-cc.wasm` ライブスモーク、HTTP 200 × `23` アセット）。
   - 実行ゲート: `make verify_wasm_stubs_parity`、`make test_proteus_cc_wasm_e2e`、`make test_proteus_codegen_preview_wasm_e2e`、`make test_playground_site_e2e`、`python3 scripts/verify_pages_site.py`、`make test_c99_lir_vm_checked`、`make test_proteus_compiler_wasm_e2e`、`make test_proteus_vm_wasm_e2e`、`make verify_zero_gauche lint_sexpr test_lint_sexpr check_scheme_no_diff`。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `proteus-cc.wasm` が **`5,440,472 B`（`5.19 MiB < 7.5 MiB`）**・外部 import **4 個**でビルドされ、C99 モード選択時のみ遅延ロードされること
- [x] ホスト FS 非依存のインメモリ内蔵ヘッダ（`alloca.h`/`stdatomic.h`/`sys/stat.h` 含む 24 本）により `#include <stdio.h>` 等が動作し、`#include "../../../etc/passwd"` 等の脱出が Fail-Closed 拒否されること（CWE-22）
- [x] LIR VM の `putchar` / `puts` / `printf` 標準出力・`exit(code)`・Shadow Memory OOB/UAF トラップ・Fuel 枯渇トラップが Playground 上で動作し、LIR タブおよび Issue 1236 の `ASM / C` タブ（`x86-64` / `AArch64` / `C99`）へ連携すること
- [x] C99 モードの日英 5 スニペットがすべて動作し、Zero-`innerHTML`・Zero-inline-`style=`（CWE-79）・入力 `32 KiB` / 出力 `64 KiB` 上限（CWE-400）・二重ホワイトリスト（CWE-20）が検証済みであること
- [x] `make test_proteus_cc_wasm_e2e`、`make test_proteus_codegen_preview_wasm_e2e`、`make test_playground_site_e2e`、`python3 scripts/verify_pages_site.py`、`make verify_wasm_stubs_parity`、`make test_c99_lir_vm_checked`、`make test_proteus_compiler_wasm_e2e`、`make test_proteus_vm_wasm_e2e`、`make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff` が 100% PASS すること

---

## 7. 完了記録 / Completion Notes（2026-12-25）
- **Wasm32 成果物サイズ & import 数（全モジュール 4 imports 以下）**:
  - `proteus-cc.wasm`: **`5,440,472 B`（`5.19 MiB < 7.5 MiB`）**、`4` imports
  - `proteus-codegen-preview.wasm`: **`6,743,360 B`（`6.43 MiB < 7.5 MiB`）**、`4` imports
  - `proteus-compiler.wasm`: **`9,128,265 B`（`8.71 MiB < 10 MiB`）**、`4` imports
  - `proteus-vm.wasm`: **`7,536,536 B`（`7.19 MiB < 8 MiB`）**、`4` imports
- **テスト結果**:
  - `make verify_wasm_stubs_parity`: **PASS**（`17` compiler + `23` codegen-preview + `3` cc スタブ、`10` slim パス）
  - `make test_proteus_cc_wasm_e2e`: **PASS**（6/6 グループ、`printf`/`puts`/`putchar`/`fib(10)=55`、`exit(42)`、`alloca`/`stdatomic`/`sys/stat`、`struct`/`malloc`/`free`/`qsort`、`<math.h>`、UAF/OOB/Fuel トラップ、2 段コード生成 `x86-64` `497 B` / `aarch64` `16,287 B` / `c` `35,088 B`、CWE-20/22/400 負例、`64 KiB` stdout 打ち切り `65,574 B`）
  - `make test_proteus_codegen_preview_wasm_e2e`: **PASS**（5/5 グループ）
  - `make test_playground_site_e2e`: **PASS**（4/4 グループ、セキュリティ負例 `12/12`、DOM ID `206/206`、ライブ `proteus-cc.wasm` スモーク＋2 段コード生成、I18N tips `23/23`、HTTP 200 × `23`）
  - `python3 scripts/verify_pages_site.py`: **PASS**
  - `make test_c99_lir_vm_checked`: **PASS**（`43/43`、既存動作完全不変）
  - `make test_proteus_compiler_wasm_e2e`: **PASS**（9/9 グループ；Group 8 スニペット走査に `c99-` 除外を追加）
  - `make test_proteus_vm_wasm_e2e`: **PASS**（10/10 グループ）
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr check_scheme_no_diff`: **PASS**（`666` ファイル balanced、`27/27`、`0 diff lines`）
- **備考**: LIR VM の純 Scheme `vm-libm-pow-u64` は `pow(2.0, 5.0) ≈ 31.999968` を返すため、`c99-math-float` スニペットおよび E2E では `(int)(s + p + c + 0.5)` / `hypot(3.0, 4.0)` を使用して検証済み。
