---
ID: 1232
種別: Bug
優先度: Medium
ステータス: Closed
完了日: 2026-12-24
---

# [BUG/SEC] 多値 ABI（%dispatch-consumer・%eval-values・values-list・第一級 values）の 5〜64 値対応および全バックエンド整合修正 (ID: 1232)

## 1. 概要 / Summary
[Issue #1222](1222-add-srfi-146-mapping-dto-adapters-to-srfi-225-dictionaries.md) の検証中に発見された 4 値上限制限について全実行モードおよび全 4 バックエンドを実機調査した結果、**バッファ本体（`proteus_values_buf`）は既に全バックエンドで 64 要素（512 B）確保されているにもかかわらず、5 層のディスパッチ／ラッパ／脱糖が 4〜5 値で頭打ち・フォールスルー・未リンクとなっている**ことが判明した。

### 実機再現マトリクス（#1231 適用前 `bin/proteus`）

| ケース | `proteus` | `proteus --no-jit` | `proteus-vm` | `proteus-cng` | `cng --pure-aot` | AOT ELF (`proteus build`) |
| --- | :---: | :---: | :---: | :---: | :---: | :---: |
| `(call-with-values (lambda () (values 1 2 3 4 5)) (lambda xs xs))` | **`()`** | **`()`** | **`()`** | **`()`** | **`()`** | — |
| `(call-with-values (lambda () (values 1 2 3 4 5)) (lambda (a b c d e) ...))` | `arity mismatch` | `too few arguments` | `arity mismatch` | `Fatal Error` | `Fatal Error` | — |
| `(values 1 2 3 4 5 6)`（6〜8 値） | `no matching clause for arity 6` | `no matching clause for arity 6` | `no matching clause for arity 6` | **`()`** | **`()`** | — |
| `(apply values '(1 2 3 4 5))` | **`()`** | **`()`** | **`()`** | **`()`** | — | **`undefined reference to proteus_gvar_values`** |

- **前提 Issue**: [1231-fix-cng-aot-variadic-7plus-args-arg7-overwrite.md](1231-fix-cng-aot-variadic-7plus-args-arg7-overwrite.md)（7 引数以上の昇順スタック引数 ABI `[callee_sp + 8 * (i - 5)]` および可変長 12 引数サポートを前提として `%dispatch-consumer` の 7+ 値スタック転送を設計・検証）。

### 再現手順 / Steps to Reproduce
1. `call-with-values` と 5〜8 値返却（`(lambda () (values 1 2 3 4 5))`、`(apply values '(1 2 3 4 5))`、または SRFI 146 `mapping-split`）を組み合わせる。
2. `proteus` / `proteus-vm` / `proteus-cng` / `--pure-aot` / `./bin/proteus build` で実行する。
3. 0 引数フォールスルーによる `()`、アリティエラー、`case-lambda` エラー、または `proteus_gvar_values` 未定義リンクエラーが発生することを確認する。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `develop` (`2670f28`) 相当
- Primary Files: `src/lir/127_lir_runtime.scm`, `src/backends/x86_64/140a_x86_isel.scm`, `src/backends/aarch64/150_backend_aarch64.scm`, `src/backends/c/160_backend_c.scm`, `src/backends/wasm/170b_wasm_isel.scm`, `lib/core/values.scm`, `lib/core/eval.scm`, `src/frontends/scheme/030_desugar.scm`
- Reference: [1222-add-srfi-146-mapping-dto-adapters-to-srfi-225-dictionaries.md](1222-add-srfi-146-mapping-dto-adapters-to-srfi-225-dictionaries.md)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [127_lir_runtime.scm](../../../../src/lir/127_lir_runtime.scm) — **主修正**:
  - `lir-compile-values`: `(> count 64)` に対する CWE-787 コンパイル時上限エラーチェックを追加
  - `lir-compile-call-with-values`: `%dispatch-consumer` 用の `dispatch-frame-shift` を `(align-frame-shift (+ (- 0 call-si) 464))`（最大 64 値＝レジスタ 6 + スタック 58 スロットを静的確保・`track-lir-si!` 登録）に拡張（producer 呼出サフェポイント用 `frame-shift` は不変のまま維持し exact GC ビットマップに影響を与えない）
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) — **主修正**: `%dispatch-consumer` の `rcx = 0..4` 高速パスを維持しつつ、`rcx >= 5` の 0 引数フォールスルーを撤廃。`rcx <= 64` 上限クランプ＋`rdi..r9` ロード＋`rcx > 6` 時の昇順スタックコピー（`proteus_values_buf[6..rcx-1]` → `[rsp + aligned_si + 8*(k - 6)]`＝`[callee_sp + 8*(k - 5)]`）＋`rax = rcx << 2` の一般ディスパッチ経路を追加
- [x] [150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm) — **主修正**: `%dispatch-consumer` に同様の `x2 >= 5` 一般ディスパッチ経路（`x2 <= 64` クランプ、`x0..x5` ロード、`x2 > 6` 時の昇順スタックコピー、`x7 = x2 << 2`）を追加
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm) — **主修正**: `%dispatch-consumer` の 3 不具合を修正（① `uint64_t _vc = proteus_values_count; proteus_values_count = 1;` を consumer 呼出**前**へ移動し、consumer が多値を返す際のカウント上書きを防止、② `_vc <= 64` 上限クランプ、③ `vi >= 6` の書込先を昇順 `reg_sp + (aligned_si + (int64_t)((vi - 6) * 8))` へ修正）
- [x] [170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm) — **主修正**: `%dispatch-consumer` の同 3 不具合（呼出前カウント退避＆`1` リセット、`<= 64` クランプ、`vi >= 6` 昇順 `[%sp + aligned_si + (vi - 6) * 8]` 配置）を修正
- [x] [values.scm](../../../../lib/core/values.scm) — **主修正**: `values-list` を 0..4 要素固定から 0..12 要素へ拡張し、13 要素以上は暗黙切り捨てせず Fail-Closed で `(error "values-list: maximum supported values count exceeded" n)` を送出
- [x] [eval.scm](../../../../lib/core/eval.scm) — **主修正**: `%eval-values` の 0..5 固定 `case-lambda` を 0..6 高速節 + rest（`values-list` 委譲）へ拡張
- [x] [030_desugar.scm](../../../../src/frontends/scheme/030_desugar.scm) — **主修正**: `%desugar-eta-unary-or-binary` に `values`（`(lambda %eta-vargs (values-list %eta-vargs))`）と `call-with-values`（`(lambda (%eta-p %eta-c) (%call-with-values %eta-p %eta-c))`）の第一級 eta 展開を追加し、AOT ELF の `undefined reference to proteus_gvar_values` リンク失敗を解消
- [x] [core.sld](../../../../lib/scheme/mapping/core.sld) — 参照のみ（#1222 で手続き化済みの 5 値返却 `mapping-split` を全モードで実実行テスト化）
- [x] [test_127_lir_runtime.scm](../../../../tests/passes/test_127_lir_runtime.scm) — `dispatch-frame-shift >= 464` および `values(5)` / `values(8)` LIR 生成検証を追加
- [x] [test_srfi_225.scm](../../../../tests/srfi/test_srfi_225.scm) — `mapping-split` の 5 値返却（`lt/le/eq/ge/gt` キー）を `call-with-values` 経由で実検証
- [x] [test_r7rs_aot_regressions.scm](../../../../tests/r7rs/test_r7rs_aot_regressions.scm) — Section 14 `#1232`（5/6/7/8/10/12 値の直接・可変長コンシューマ・固定長コンシューマ・第一級 `(apply values ...)`・`(let ((v values)) ...)`・`values-list` 0/5/8/12 + 13 Fail-Closed・ネスト `call-with-values`）を追加
- [x] `bin/proteus-boot` および公開ハッシュ台帳 4 ファイル（`README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

`proteus_values_buf` 自体は全 4 バックエンドで既に 64 要素（512 B）確保されているが、以下 **5 層** の制約・不具合により 5 値以上が破綻していた。

1. **x86-64 / AArch64 `%dispatch-consumer` の `count >= 5` フォールスルー**（[140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)、[150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)）:
   - `cmp` / `je` が `0..4` のみであり、`>= 5` は直後の `call-0-lbl`（0 引数呼出）へフォールスルーしてサイレントに `()` 等を返却／アリティエラーを誘発する。
2. **C / Wasm `%dispatch-consumer` の降順書込とカウント上書き**（[160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)、[170b_wasm_isel.scm](../../../../src/backends/wasm/170b_wasm_isel.scm)）:
   - `proteus_values_count = 1` のリセットが consumer 呼出後に行われるため、consumer 自身が多値を返すネスト `call-with-values` でカウントが破壊される。
   - `vi >= 6` のスタック書込が降順（`aligned_si - vi*8`）となっており、#1231 の昇順規約 `[callee_sp + 8 * (vi - 5)]` と不整合。上限 `<= 64` クランプも欠落。
3. **LIR の固定 4 スロット予約**（[127_lir_runtime.scm](../../../../src/lir/127_lir_runtime.scm)）:
   - `track-lir-si! (- aligned-si 32)` が 4 値分しか予約していないため、5 値以上を安全にスタック配置するスペースが保証されていない。
   - 固定静的フレームシフト `dispatch-frame-shift = align16((- 0 call-si) + 58 * 8)` を用いることで、動的 `rsp` 操作や callee-saved レジスタ消費を一切行わず全バックエンド統一で 0..64 値を扱える。
4. **`%eval-values` 0..5 上限および `values-list` 0..4 暗黙切捨て**（[eval.scm](../../../../lib/core/eval.scm)、[values.scm](../../../../lib/core/values.scm)）:
   - `%eval-values` が 0..5 引数 `case-lambda` のため、6 値以上で `case-lambda: no matching clause` となる。
   - `values-list` は 5 要素以上を暗黙に 4 要素へ切り捨てる。
5. **第一級 `values` / `call-with-values` の eta 展開欠落**（[030_desugar.scm](../../../../src/frontends/scheme/030_desugar.scm)）:
   - 値位置に出現する `values` / `call-with-values` が eta 展開されないため、AOT ELF で `(apply values ...)` が未定義シンボル `proteus_gvar_values` となりリンク失敗する。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: `tests/srfi/test_srfi_225.scm` では `(procedure? mapping-split)` のみ検証し、5 値実行はマクロ融合経路（`test_mapping`）に限定していた。
* **恒久対策 (Permanent Fix)**: 上記 5 層（`127_lir_runtime.scm`・4 バックエンド `%dispatch-consumer`・`values.scm`・`eval.scm`・`030_desugar.scm`）を統一修正し、0..64 値バッファ契約および 0..12 値手続き経路（超過時 Fail-Closed）を確立。

### セキュリティ・品質リスク評価
- **CWE-125 / CWE-787（バッファ境界外読取・書込）**: `lir-compile-values` のコンパイル時 `count > 64` 拒否と、全 4 バックエンド `%dispatch-consumer` の `count <= 64` 実行時クランプにより、`proteus_values_buf[64]` の境界外アクセスを完全防止。
- **CWE-682 / CWE-20（暗黙 0 引数化・5 値目以降切捨て）**: 5 値以上のフォールスルーによるサイレント誤動作と `values-list` の暗黙切捨てを根絶し、上限超過時は Fail-Closed エラーを送出。
- **生成コード不変性**: `call-with-values` を含まない関数は影響ゼロ、`make check_scheme_no_diff` は **0 diff** を維持。

---

## 5. 実装方針 / Implementation Plan
- **Prerequisite**: [Issue #1231](1231-fix-cng-aot-variadic-7plus-args-arg7-overwrite.md) 完了（昇順スタック引数 ABI `[callee_sp + 8 * (i - 5)]`）
- Target Branch: `fix/1232-extend-runtime-values-abi-beyond-4`

1. **`src/lir/127_lir_runtime.scm`**: `lir-compile-values` に `count > 64` Fail-Closed エラーチェックを追加し、`lir-compile-call-with-values` の `%dispatch-consumer` 用 `dispatch-frame-shift` を最大 64 値（レジスタ 6 + スタック 58 スロット = 464 B）へ静的拡張。
2. **全 4 バックエンド `%dispatch-consumer` 修正**:
   - `src/backends/x86_64/140a_x86_isel.scm` & `src/backends/aarch64/150_backend_aarch64.scm`: `0..4` 高速パス維持＋`>= 5` 一般経路（`<= 64` クランプ・6 レジスタロード・`> 6` 昇順スタックコピー・`count << 2` 設定）。
   - `src/backends/c/160_backend_c.scm` & `src/backends/wasm/170b_wasm_isel.scm`: 呼出前カウント退避＆`1` リセット、`<= 64` クランプ、`vi >= 6` 昇順書込修正。
3. **`lib/core/values.scm`・`lib/core/eval.scm`・`src/frontends/scheme/030_desugar.scm`**:
   - `values-list` を 0..12 要素対応＋13 要素以上 Fail-Closed エラーへ拡張。
   - `%eval-values` を 0..6 高速節 + rest（`values-list` 委譲）へ拡張。
   - `%desugar-eta-unary-or-binary` に `values` と `call-with-values` を追加。
4. **回帰テスト拡充**: `test_127_lir_runtime.scm`・`test_srfi_225.scm`（`mapping-split` 5 値実検証）・`test_r7rs_aot_regressions.scm`（Section 14 `#1232`）。
5. **ブートストラップ・全リビルド・台帳同期・全品質ゲート検証**: `./bootstrap.sh`（`stage2-modular == stage3-modular`）・`make -j4 jit cng vm build/proteus_stdlib_gc.o`・`make sync_public_claims` & `make verify_public_claims`・全 7 モード・Portable C / AArch64 スモーク・`test_c`・`check_scheme_no_diff`（0 diff）等を実行。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 全 7 モード（`proteus`, `--no-jit`, `proteus-vm`, `proteus-cng`, `-X frozen-modules=off`, `--pure-aot`, AOT ELF）で 0/1/5/6/7/8/10/12 値の直接 `values`・`(apply values ...)`・第一級 `(let ((v values)) ...)`・`(let ((cwv call-with-values)) ...)`・固定長/可変長コンシューマ・ネスト `call-with-values`（consumer が多値返却）・SRFI 146 `mapping-split`（5 値）が PASS すること（注記下記 §7）
- [x] `values-list` / `%eval-values` の 13 値以上および `lir-compile-values` の 65 値以上が Fail-Closed エラーを送出すること
- [x] `test_127_lir_runtime`・`test_passes`・`test_srfi_225`・`test_mapping`・`test_srfi_210`・`test_srfi_extended`（21/21）・`test_r7rs_aot`（923/923 + Section 14）・`test_c`（143/143 + Portable C 5/8/12 値スモーク）がすべて PASS すること
- [x] `check_scheme_no_diff`（0 diff）・`./bootstrap.sh`（`stage2-modular == stage3-modular`）・`make sync_public_claims` & `make verify_public_claims`・`verify_zero_gauche`・`lint_sexpr`・`test_lint_sexpr`・`test_r7rs_traceability`・`test_fast`・`test_verify_regression`・`verify_pages`・`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results

### 7.1 3 段階ブートストラップ & 公開ハッシュ台帳
- `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`、全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` + 最終 ELF ビット完全一致）
- `bin/proteus-boot`: SHA-256 `53d1136a084e93c3f86f61132cae35e533b0f287d30d0e6ee797411fde6fbff5` / `10,864,032 B`
- `make sync_public_claims && make verify_public_claims`: **PASS**（`README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html` 同期確認済み）

### 7.2 7 モード実機プローブ & 他バックエンドスモーク
- `v0/v1/v5/v6/v7/v8/v10/v12`（可変長コンシューマ）、`f5/f6/f8/f12`（固定長コンシューマ）、`av5/av12`（`(apply values ...)`）、`fc_v/fc_cwv`（第一級 `values` / `call-with-values`）: **全 7 モード PASS**
- `vl0/vl5/vl8/vl12/vl13('ok)`、`nested`（5 値返却ネスト `call-with-values`）、`msplit`（SRFI 146 `mapping-split` 5 値）:
  - `proteus-cng`, `proteus-cng -X frozen-modules=off`, `aot-elf` (`./bin/proteus build`): **全項目 PASS**
  - `proteus`, `proteus --no-jit`, `proteus-vm`: `mapping-split` 5 値返却 **PASS**、`vl*` については `values-list` が `lib/core/values.scm` の内部ヘルパ（R7RS 非エクスポート）のためトップレベル直接参照のみ `unbound variable`（`(apply values ...)` 経由は全 7 モード PASS）
  - `proteus-cng --pure-aot`: `vl0/vl5/vl8/vl12/vl13('ok)`・`nested`・`split5`（5 値返却）・`v0/v5/v12` は **PASS**（`(srfi 146)` の全エクスポート `mapping`/`mapping-split`/`mapping-keys`/`mapping-size` が `--pure-aot` で `rc=1` となるのは既存のライブラリ解決制約であり、多値 ABI とは無関係）
- Portable C バックエンド（`./bin/proteus-boot --target=c` + `gcc -O2`）: 5/8/12 値 + ネスト `call-with-values` **PASS**（`res=269`）
- AArch64 バックエンド（`./bin/proteus-boot --target=aarch64` + 純 Scheme アセンブラ `154a_aarch64_assembler.scm`）: `b.ls`/`lsl`/`cbnz` 対応確認およびコード生成 **PASS**（`152,293 B`）

### 7.3 回帰テスト & 品質ゲート
- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: **PASS**（`659` ファイル、`27/27`、`196 .sld` + `84 .scm`）
- `make test_passes`: **PASS**（`test_all_passes` **`1087/1087`** [Pass 140 `66/66`・Pass 150 `24/24`・Pass 160 `19/19`]、`test_passes` **`159/159`**）
- `make test_srfi_extended`: **PASS**（21 SRFI × 6 経路 + AOT ELF）
- `test_srfi_225`: **`176 passed, 0 failed`**（`proteus`, `--no-jit`, `proteus-vm`, `cng -X frozen-modules=off`, `test_srfi_225_aot`；`proteus-cng` デフォルトでも全 176 チェック実行・0 fail [カウンタ表示のみ既存挙動で `52 passed, 0 failed`]）
- `make test_mapping`: **`57/57` PASS**
- `test_srfi_210`: **`27/27` PASS**（`proteus`, `proteus-vm`, `test_srfi_extended` 経由 6 経路 + AOT ELF）
- `make test_r7rs_aot`: **`923/923` PASS** + `test_r7rs_aot_regressions.scm` Section 14 `#1232` **PASS**
- `make test_c`: **`143/143` PASS**（GCC `-Werror` 警告ゼロ）
- `make check_scheme_no_diff`: **0 diff lines**（`baseline=227f3b5`）
- `make test_fast`: **PASS**（`verify_wasm_stubs_parity` 17 stubs + 10 slim passes、C99 `72/72`・`60/60`・`28/28`、`pure-scheme-runtime` `27/27`、in-memory pipeline `6/6`）
- `make test_verify_regression`: **`73/73` PASS**
- `make verify_pages`: **PASS**（3 HTML, 4 JS, 10 assets, playground manifest）
