---
ID: 1318
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] Scheme / Polyglot FFI / Wasm / ネットワーク境界 SAST 対象拡大およびルールパック実装 (ID: 1318)

## 1. 概要 / Summary
現在の Stage 0a `--self-sast --audit-only` はコンパイラ本体（`$(PASSES)`）のみを監査対象としており、高リスク境界である **Polyglot FFI / 外部 `.sld`（`define-foreign`・`import-c`・`define-foreign-callback`）**、**ネットワーク／プロセス標準ライブラリ（`lib/proteus/net/`・[process.sld](../../../../lib/proteus/process.sld)）**、および **Wasm32 0-import 境界** が SAST 対象外となっていた。

SAST 監査対象をこれら境界領域へ拡大し、先行完了した [Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) の宣言的 S 式ルールエンジン上で専用ルールパック（新規 [sast_boundary_rules.scm](../../../../src/core/sast_boundary_rules.scm)）を実装した。

対象ルール群（全 5 種）:
1. `SAST-FFI-001-SLICE-LEN`（`bv-slice` 長さ引数が実長を超え得る未検証経路・CWE-125/CWE-787）
2. `SAST-FFI-002-GC-RAW-PTR`（Moving GC 下で `c-ptr` / `tagged-ptr` 生ポインタを GC 誘発操作跨ぎで保持・CWE-416）
3. `SAST-FFI-003-EVAL-SHELL`（未検証入力の `eval` / シェル経由コマンド連結・CWE-78/CWE-94）
4. `SAST-WASM-001-IMPORT-LEAK`（standalone 0-import / `wasm-js` 4-import 許可リスト外のホスト import 混入・CWE-284）
5. `SAST-NET-001-UNBOUNDED-READ`（`lib/proteus/net/` での上限なしソケット／HTTP ヘッダ・ボディ読込・CWE-400）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10.1, §10.2）
  - [Issue #1306 (Polyglot ドライバ統合・Wasm32 Dual-Mode・Phase F3 コールバック)](./1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md)
  - [Issue #1316 (宣言的 S 式 SAST ルールベースエンジン基盤)](./1316-declarative-sast-rule-engine-and-external-rule-packs.md)（先行完了）
  - [Issue #1317 (C99 セキュリティ SAST ルールパック)](./1317-c99-security-sast-rule-pack-memory-null-uaf-and-injection.md)（先行完了）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [sast_boundary_rules.scm](../../../../src/core/sast_boundary_rules.scm)（新規）: 5 ルールの宣言的定義・高速事前フィルタ・`O(N)` 境界ファクト解析（GC 誘発跨ぎ追跡 / `bv-slice` 長さガード / 読込上限）・Wasm Section 2 バイナリ import パーサ（`sast-audit-wasm-imports`）
- [x] [sast.scm](../../../../src/core/sast.scm): Scheme 監査入口での境界ルール登録・ファクト連携（`%sast-eval-scheme-decl!`）および `define-library` 節走査対応
- [x] [sast_rule_engine.scm](../../../../src/core/sast_rule_engine.scm): マルチリセットフック `sast-add-reset-hook!`、`target-ir: 'wasm`、`wasm-import-forbidden?` 述語を追加
- [x] [sast_c99_rules.scm](../../../../src/core/sast_c99_rules.scm): `sast-add-reset-hook!` へ移行して複数パック共存に対応
- [x] [011_polyglot_ffi.scm](../../../../src/frontends/scheme/011_polyglot_ffi.scm) / [124b_lir_foreign_call.scm](../../../../src/lir/124b_lir_foreign_call.scm) / [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm) / [170d_wasm_pipeline.scm](../../../../src/backends/wasm/170d_wasm_pipeline.scm): 境界契約整合確認（変更なし）
- [x] [tcp.sld](../../../../lib/proteus/net/tcp.sld) / [tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm) / [http.sld](../../../../lib/proteus/net/http.sld) / [http_impl.scm](../../../../lib/proteus/net/http_impl.scm) / [process.sld](../../../../lib/proteus/process.sld): ゼロ FP 監査確認（変更なし）
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm): 新規公開シンボルの登録
- [x] [sources.mk](../../../../mk/sources.mk): `COMPILER_BASE_CORE` へ `src/core/sast_boundary_rules.scm` を追加し、`WASM_COMPILER_BASE_SRCS` の `filter-out` へ追加（ブラウザ Wasm サイズ影響 `+0 B` 維持）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk): `LINT_SEXPR_CHECK` および新規ターゲット `test_sast_boundary_pack` 追加
- [x] [test_self_sast.scm](../../../../tests/compiler/test_self_sast.scm): Section 10（`sast-add-reset-hook!` 共存・登録確認）追加
- [x] [test_sast_boundary_pack.scm](../../../../tests/compiler/test_sast_boundary_pack.scm)（新規）: 全 5 ルールの正例／負例・SARIF 2.1.0・偽造封印 `PROOF-CWE-807`・実境界ライブラリ 7 ファイルのゼロ FP 検証

---

## 4. セキュリティ／脅威分析 & 全 5 ルール仕様

| ルール ID | CWE | Severity | 検出対象パターン（AST / バイナリ境界） | 誤検知回避ガード（負例） | 推奨 `fix-hint` |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `SAST-FFI-001-SLICE-LEN` | CWE-125/CWE-787 | error | `%call-foreign` の `bv-slice` 引数で、`bytevector-length` 境界検証または `:bounds-checked` 封印なしに明示オフセット／長さが渡される | `bytevector-length` 比較ガード通過済み、正規 `*proof-seal-cap*` 封印 | Add `(<= (+ off len) (bytevector-length bv))` guard before passing `bv-slice` to FFI. |
| `SAST-FFI-002-GC-RAW-PTR` | CWE-416 | error | `c-ptr`/`tagged-ptr` 束縛変数が GC 誘発操作跨ぎで後続 `%call-foreign` へ生存 | `cb-sync? = #t`、GC 誘発なし、正規 `:gc-safe` 封印 | Copy native data into a managed bytevector or avoid holding raw `c-ptr` across GC allocations. |
| `SAST-FFI-003-EVAL-SHELL` | CWE-78/CWE-94 | error | 非リテラル `eval` / `system` / `popen` / `process-shell` / `process-exec (sh -c ...)` | 定数リテラル引数、ゼロシェル `(process-exec (list bin arg ...))` | Replace shell command concatenation with zero-shell `(process-exec (list bin arg ...))`. |
| `SAST-WASM-001-IMPORT-LEAK` | CWE-284 | error | standalone `0 imports` または `wasm-js` 許可 4 件（`env.proteus_host_{write,read,clock_ns,io}`）以外の import、または破損 Wasm バイナリ（CWE-125 Fail-Closed） | standalone `0 imports`、`wasm-js` 許可 4 件のみ | Remove unauthorized host import or declare explicit `wasm-js` 4-import allowlist. |
| `SAST-NET-001-UNBOUNDED-READ` | CWE-400 | warning | 蓄積型 `socket-recv` / `tcp-recv` / `tcp-recv-into!` / `read-line` の名前付き `let` ループで上限ガード欠落 | `*http-max-*`/`*tcp-*`/`cap`/`limit`/`need`/`want`/`space` 上限比較、または蓄積なしのストリーミングコールバック | Enforce an explicit byte/line upper bound (e.g. `*http-max-header-bytes*`) in read loop. |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1318-polyglot-wasm-net-sast-rules`

1. `sast_rule_engine.scm` に `sast-add-reset-hook!`・`target-ir: 'wasm`・`wasm-import-forbidden?` を追加し、`sast_c99_rules.scm` も `sast-add-reset-hook!` へ移行。
2. `src/core/sast_boundary_rules.scm` に 5 ルール・高速事前フィルタ・`O(N)` 境界ファクト解析・Wasm Section 2 バイナリ import パーサを実装。
3. `sast.scm`（`%sast-eval-scheme-decl!`・`define-library` 走査）・`mk/sources.mk`・`mk/test_compiler.mk`・モジュールヘッダへ統合。
4. `test_self_sast.scm` Section 10 と新規 `test_sast_boundary_pack.scm` を追加し、実境界 7 ファイルでのゼロ FP を確認。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `SAST-FFI-001-SLICE-LEN`・`SAST-FFI-002-GC-RAW-PTR`・`SAST-FFI-003-EVAL-SHELL`・`SAST-WASM-001-IMPORT-LEAK`・`SAST-NET-001-UNBOUNDED-READ` が `#1316` 宣言的ルールパックとして実装され、正例／負例テスト（SARIF 2.1.0 `cwe`/`astPath`/`fixHint` 含む）が 100% PASS すること
- [x] [tcp_impl.scm](../../../../lib/proteus/net/tcp_impl.scm)・[http_impl.scm](../../../../lib/proteus/net/http_impl.scm)・[process.sld](../../../../lib/proteus/process.sld)・既存 Polyglot 境界（全 7 ファイル）に対する監査で既存コード違反・誤検知が **0 件** であること
- [x] `proteus-codegen-preview.wasm` / `proteus-compiler.wasm` へのサイズ影響が `+0 B` であること
- [x] 以下の品質ゲートがすべて PASS すること:
  - `make test_sast_boundary_pack` / `make test_self_sast` / `make self_sast`（`0 violation(s)`）
  - `make verify_kernel_boundary` / `make verify_wasm_stubs_parity`
  - `make check_scheme_no_diff`（`0 diff`）
  - `make lint_sexpr` / `make test_lint_sexpr` / `make test_r7rs_traceability`
  - `BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3` 不動点一致）
  - `bash .githooks/pre-commit`

---

## 7. 検証結果 / Verification Results
- `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（705 files balanced, `29/29` unit tests）
- `make test_r7rs_traceability`: **PASS**（202 `.sld`, 86 `.scm`）
- `make verify_wasm_stubs_parity`: **PASS**（21 / 30 / 3 stubs + 11 slim passes）
- `make test_self_sast`: **PASS**（**`102/102`**, 0 failed）
- `make test_sast_boundary_pack`: **PASS**（**`36/36`**, 0 failed — 全 5 ルール正例/負例 + SARIF + 偽造封印 `PROOF-CWE-807` + 実境界 7 ファイルゼロ FP）
- `make self_sast`: **PASS**（**`0 violation(s)`**）
- `make test_c99_sast_pack`: **PASS**（**`68/68`**, 0 failed）
- `make test_c99_sema_sast_v3`: **PASS**（**`30/30`**, 0 failed）
- `make test_sast_dast_advanced`: **PASS**（**`49/49`**, 0 failed）
- `make test_c99_large_tu_budget`: **PASS**（single `-O`: `329MB`/`3458ms`, 4-way: `1316MB`, CWE-400: `320ms`/`158MB`, `string-length`: `21ms`）
- `make verify_kernel_boundary`: **PASS**（`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`, 0 upward refs）
- `make check_scheme_no_diff`: **PASS**（**`0 diff`** across 2 suites, baseline `a499c35`）
- `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **PASS**（Stage 0a `0 violation(s)`・Stage 0b Proof PASS・Stage 0c `49/49`・全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` + ELF `stage2 == stage3` 完全一致 SHA-256 `301cf10247a1d03a463c450115d10fc5016fec1c8fab1c141f41e3c23438192b`, `bin/proteus-boot` `12,687,224 B`）
- `python3 scripts/verify_public_claims.py --sync` + `bash .githooks/pre-commit`: **PASS**（全 3 ゲート合格、アーカイブ内リンク切れ `0`）
