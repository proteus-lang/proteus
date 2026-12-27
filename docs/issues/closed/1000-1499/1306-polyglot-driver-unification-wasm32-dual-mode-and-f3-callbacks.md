---
ID: 1306
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] Polyglot ドライバ統合（proteus/proteus-cc）・0-import Wasm32 Dual-Mode 対応・--keep-symtab 監査 ＆ Phase F3 双方向 C99→Scheme コールバック (ID: 1306)

## 1. 概要 / Summary
`#1291` / `#1292` / `#1305` で確立した Polyglot FFI および Dual-Mode `.sld` 自動生成基盤に残存していた以下 4 つのギャップを、最小・堅牢・ゼロカーネル膨張の方針で一括実装し、Polyglot FFI 基盤を完結させた。

1. **0-import スタンドアロン Wasm32 での Dual-Mode `.sld` 対応**: [c_driver.scm](../../../../src/driver/c_driver.scm)（`%c-drv-compile-polyglot-unified-inner`）で `--target=wasm` 時にも `polyglot-expand-define-foreign-forms` を有効化し、[stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm) に `stdlib-link-reachable-forms-standalone-wasm`（`(%c-unreachable)` による trap-only `error`）を追加することで、Dual-Mode `.sld`（`sha256` / `lz4` / `json`）を `0 imports` のままネイティブ Wasm32 で実行可能にした。
2. **最終 ELF での `--keep-symtab` 監査対応**: [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm) に `*elf64-keep-symtab*` / `set-elf64-keep-symtab!` / 決定論的・上限 `65,536` シンボル表ビルダーを追加し、`-g` 無効時でも `--keep-symtab` 指定時に 8 セクション ELF64 を出力して `nm` による直接シンボル監査を可能にした。
3. **Polyglot ドライバの統合（`proteus` ↔ `proteus-cc`）**: [driver.scm](../../../../src/driver/driver.scm) に `-F <spec>` / `-F<spec>`（CWE-20/400）・`--keep-symtab`・ゼロシェル `process-exec`（`sys-execve`）による兄弟 `proteus-cc` への安全な委譲（不在時は `POLYGLOT-002`）を追加し、[jit.scm](../../../../src/driver/jit.scm) の `%proteus-find-compiler-bin` を `<exe-dir>/proteus-modular` 優先に調整して `..` 不使用で `bin/proteus-modular` → `bin/proteus-cc` の兄弟解決を確立した。
4. **Phase F3 双方向 C99 → Scheme コールバック実装**: [011_polyglot_ffi.scm](../../../../src/frontends/scheme/011_polyglot_ffi.scm) に世代カウンタ付きハンドルテーブル（上限 `4,096`、`FFI-HANDLE-001/002`）・二重例外／継続バリア（`dynamic-wind` + `guard`、`FFI-EXN-BARRIER-001`）・`define-foreign-callback`（`f64` はビット完全 `(lo32, hi32)` ペア＋`flonum->f64-bv`）・`*polyglot-cb-keepalive*` による CP0 DCE 防止と動的型維持を追加。[124b_lir_foreign_call.scm](../../../../src/lir/124b_lir_foreign_call.scm) / [lir_verifier.scm](../../../../src/lir/lir_verifier.scm) / [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm) で `(callback #t)` 時の Moving GC スタックマップ＋`%hp` (`r12` at `proteus_gc_state + 272`) / `%hlim` (`r14`) 同期を実装し、[c_driver.scm](../../../../src/driver/c_driver.scm) で x86-64 SysV AMD64 トランポリンと `sbi-verify-polyglot-no-callback-ex!`（`POLYGLOT-CB-001`）を統合した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-14 Zero-Friction FFI と Wasm Export Factory 設計書](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [Issue #1291 (Polyglot Phase F1+F2: define-foreign / import-c / 外部 .sld FFI)](./1291-polyglot-f1-f2-scheme-foreign-and-import-c-external-sld-bindings.md)
  - [Issue #1292 (Dual-Mode cond-expand 外部 .sld 規約と sha256 パイロット)](./1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)
  - [Issue #1305 (Dual-Mode .sld ファサード自動生成と lz4/json 横展開)](./1305-dual-mode-sld-facade-codegen-and-lz4-json-rollout.md)

---

## 3. セキュリティ・脅威モデル・制約 / Security, Threat Model & Constraints

| 脅威ベクトル / CWE | 対象 | 実装・検証済み防御策 / Fail-Closed 規約 |
| :--- | :--- | :--- |
| **CWE-416**（Moving GC Use-After-Free） | Phase F3 C99 → Scheme コールバック、`proteus_handle_t` | 世代カウンタ付きハンドルテーブル（上限 `4,096`、`*polyglot-cb-slots*` / `*polyglot-cb-gens*`）。`(callback #t)` 境界での `%c-call` スタックマップ＋`%hp`/`%hlim` 同期（`proteus_gc_state + 272` / `proteus_heap_limit`）およびトランポリン側 `xor r13d, r13d` 初期化。失効／世代不一致ハンドルは `FFI-HANDLE-001`、生 `bv-slice`/`cstr` は `FFI-CALLBACK-001`、`(callback #f)` → トランポリン到達は `POLYGLOT-CB-001`（`sbi-verify-polyglot-no-callback-ex!`）で Fail-Closed。 |
| **CWE-755 / スタック破壊**（例外・継続越境） | C99 → Scheme コールバック境界 | `dynamic-wind` + `guard` の二重バリアにより、`raise` および脱出 `call/cc` の両方を `FFI-EXN-BARRIER-001`（stderr 出力 + exit `70`）で捕捉・遮断。 |
| **CWE-22 / CWE-78**（安全なドライバ委譲） | `driver.scm` → `proteus-cc` 委譲 | シェル不使用の `process-exec`（`sys-execve` argv 配列渡し）のみ使用。`path-has-dotdot-segment?` で `..` を排除し、`jit.scm` は `<exe-dir>/proteus-modular` を優先。兄弟 `proteus-cc` 不在時は `POLYGLOT-002` で Fail-Closed。 |
| **CWE-20 / CWE-400**（リソース・入力境界） | ハンドルテーブル、`-F`、`--keep-symtab`、Wasm32 | 生存ハンドル上限 `4,096`（超過時 `FFI-HANDLE-002`）。`driver.scm` の `-F` は `[A-Za-z0-9_-]{1,64}`・最大 `64` 回。`--keep-symtab` は上限 `65,536`・`(vaddr, name)` 決定論ソート。Wasm32 Dual-Mode インポート数は厳密に `0`。 |
| **カーネル境界・Wasm サイズ・自己ホスティング制約** | 全変更ファイル | `nm zero-embed: 0`、`proteus-codegen-preview.wasm < 7.50 MiB`、`proteus-compiler.wasm < 10.00 MiB`、`verify_wasm_stubs_parity`、`check_scheme_no_diff`（`0 diff`）、`lint_sexpr`、ゼロ Gauche 依存を厳守。 |

---

## 4. 変更・新規ファイル / Modified & Added Files
- [x] [stdlib_shaker.scm](../../../../src/core/stdlib_shaker.scm)
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [011_polyglot_ffi.scm](../../../../src/frontends/scheme/011_polyglot_ffi.scm)
- [x] [124b_lir_foreign_call.scm](../../../../src/lir/124b_lir_foreign_call.scm)
- [x] [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)
- [x] [sbi.scm](../../../../src/core/sbi.scm)
- [x] [elf64_builder.scm](../../../../src/backends/common/elf64_builder.scm)
- [x] [140a_x86_isel.scm](../../../../src/backends/x86_64/140a_x86_isel.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [jit.scm](../../../../src/driver/jit.scm)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [test_dual_mode_sld.sh](../../../../tests/backend/test_dual_mode_sld.sh)
- [x] [test_polyglot_f3_callbacks.sh](../../../../tests/backend/test_polyglot_f3_callbacks.sh)（新規：Phase F3 ＆ Moving GC ストレス回帰スイート）

---

## 5. 検証結果サマリー / Verification Summary

| 検証ゲート / スイート | 結果 | 備考 |
| :--- | :---: | :--- |
| `make test_polyglot_f3_callbacks` | **PASS (9/9)** | Group 1（`i32`/`u32`/`i64`/`bool`/`f64`/`void`/クロージャ捕捉/ネスト再入: `42 307 10.0 #t #f 42 45 990 21`）、Group 2（10,000× 再入 Moving GC ストレス、`proteus_gc_state[7]` Minor GC > 0 ＆ `proteus_gc_state[8]` Major GC > 0 ＆ スタックローカル生存ルート確認: `173445000 #t #t #t`）、Group 3（`FFI-HANDLE-001/002`, `FFI-EXN-BARRIER-001` `raise`/`call/cc` exit `70`, `FFI-CALLBACK-001`, `POLYGLOT-CB-001`, `POLYGLOT-002`） |
| `make test_dual_mode_sld` | **PASS (18/18 unit + 25/25 E2E)** | `--keep-symtab` 付与 `nm` 監査（Native: `T crc32`/`T compress_block`/`T inspect` 有、Portable: `0` 件、`--keep-symtab --no-dce-output` 回帰ガードで `T crc32` 維持確認）、スタンドアロン Wasm32 Dual-Mode（`sha256`+`lz4`+`json`, **`0 imports`**, GCC オラクル一致 `81063`）、統合 `bin/proteus` Native/Portable `-F`/Wasm32（`0 imports`, `81063`）一致＋CWE-20 `-F` 拒絶、全 9 エンジン/モード一致、エラーパリティ `14/14` |
| `make test_polyglot_f1_f2` | **PASS (16/16 unit + 10/10 E2E)** | `define-foreign` / `import-c` / 外部 `.sld` / Wasm32 `0 imports` / IEEE-754 往復 / 負例全件 PASS |
| `make test_c_derived_sld_factory` | **PASS (52/52)** | `--check-fresh` 3/3、供給網負例、3 ライブラリ同時 `import` 全 7 処理系一致 |
| `make test_scheme_backend_s15` | **PASS (21/21 unit + 43/43 E2E)** | 全 7 処理系＋隔離アリーナ＋セキュリティ負例 |
| `make verify_kernel_boundary verify_compiler_kernel_boundary` | **PASS** | `nm zero-embed: bin/proteus=0, bin/proteus-vm=0`（Layer 1 混入 0 件） |
| `make verify_wasm_stubs_parity` | **PASS** | `21 / 30 / 3` スタブ＋`11` slim パス完全一致 |
| `make test_proteus_codegen_preview_wasm_e2e` | **PASS (7/7)** | **`7,489,362 B` (`7.14 MiB < 7.50 MiB`)**, `imports=4` |
| `make test_proteus_compiler_wasm_e2e` | **PASS (12/12)** | **`9,308,585 B` (`8.88 MiB < 10.00 MiB`)**, `imports=4` |
| `make check_scheme_no_diff` | **PASS (0 diff)** | ベースライン `7bcebde` 比 0 行差分 |
| `make test_r7rs_traceability verify_zero_gauche lint_sexpr test_lint_sexpr` | **PASS** | 202 `.sld` / 86 `.scm` トレーサビリティ、ゼロ Gauche、`lint_sexpr` 699 ファイル、unit 27/27 |
| `BOOTSTRAP_JOBS=2 ./bootstrap.sh` | **PASS** | 全 14 モジュール＋`proteus_kernel_stdlib (.s/.o)`＋最終 ELF `stage2-modular == stage3-modular`（SHA-256: `942315a7dea47f68ca4f7f75ec323a5a75b16e0e6cead867aafd970836ce0ce4`）、`bin/proteus-boot` `12,368,624 B` |
| ブートストラップ後再検証 | **PASS** | `test_polyglot_f3_callbacks` (`9/9`)・`test_dual_mode_sld` (`18/18+23/23`)・`test_polyglot_f1_f2` (`16/16+10/10`)・`verify_kernel_boundary` / `verify_compiler_kernel_boundary` PASS |

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `bin/proteus` と `bin/proteus-cc` の双方で `(import-c ...)`、`-F` オーバーライド、および Dual-Mode `.sld`（`sha256` / `lz4` / `json`）が同一結果で動作すること
- [x] スタンドアロン `--target=wasm` で Dual-Mode `.sld` が `0 imports` のまま実行一致すること
- [x] `--keep-symtab` 指定時の最終 ELF に対して `nm` で Native C シンボル（`crc32` / `compress_block` / `inspect` 等）と Portable 側の非混入を直接確認できること
- [x] `make test_polyglot_f3_callbacks`（正例、10,000× Moving GC ストレス、および `FFI-HANDLE-001/002` / `FFI-EXN-BARRIER-001` / `FFI-CALLBACK-001` / `POLYGLOT-CB-001` / `POLYGLOT-002` 負例）、`make test_dual_mode_sld`、`make test_polyglot_f1_f2` が 100% PASS すること
- [x] `make verify_kernel_boundary` / `make verify_compiler_kernel_boundary`（`nm zero-embed: 0`）、`make verify_wasm_stubs_parity`、`make test_proteus_codegen_preview_wasm_e2e`（`< 7.50 MiB`）、`make test_proteus_compiler_wasm_e2e`（`< 10.00 MiB`）が PASS すること
- [x] 必須品質ゲート一式：`make verify_zero_gauche`、`make lint_sexpr`、`make test_lint_sexpr`、`make check_scheme_no_diff`（0 diff）、`make test_r7rs_traceability`、`BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3` 不動点完全一致）が PASS すること
