---
ID: 1284
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Scheme Backend Phase S0（プロトタイプ実装）: src/backends/scheme/ 3 分割骨格・letrec 末尾呼出 CFG・bytevector リニアメモリ＆--target=scheme 最小 E2E (ID: 1284)

## 1. 概要 / Summary
[DSN-33-13](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.6 Scheme バックエンド・Phase S0）として、第 5 のバックエンド `src/backends/scheme/` の **プロトタイプ実装** を行った。

フロントエンドでサポートされた言語（Scheme / C99）を統一 `%lir-program` 経由で純 R7RS-small 準拠の Scheme コードとして出力できる最小エンドツーエンド経路（`--target=scheme`）を `proteus` および `proteus-cc` の双方へ構築し、以下を実証した。

- 既存 4 バックエンドに揃えた 3 ファイル責務分離構成（[180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) / [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm) / [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)）
- R7RS §3.5 Proper Tail Calls に基づく **`letrec` 末尾呼び出し CFG**（ディスパッチループ不要・非既約 CFG も O(1) スタック実行）
- **レキシカル `set!` ゼロ**・エイリアス統一済み固定長 `vector` レジスタファイル
- 単一 R7RS **`bytevector` リニアメモリ**（NULL ガードページ `[0, 4096)` ＋ 上限境界チェック付き）
- `(cond-expand (proteus ...) (else ...))` による純 R7RS ビット演算シムと 64-bit 決定論的マスク演算
- 最小 Scheme / C99 プログラムの出力が **`bin/proteus-vm` および `bin/proteus-boot --target=elf` AOT ラウンドトリップの双方で一致実行** されること

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR ＆ 多重ターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.6 Scheme バックエンド）
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 後続 Issue:
  - [Issue #1285 (Phase S1: 全 120 オペコード・C99 フル互換・Polyglot 混在対応)](../../1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md)
  - [Issue #1289 (Phase S1.5: `--target=scheme-lib` 外部 `.sld` 出力・隔離アリーナ・イディオマティックファサード)](../../1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
  - [Issue #1286 (Phase S2: 5-way 差動オラクル統合・ラウンドトリップ検証)](../../1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md)
  - [Issue #1287 (Phase S3: 高水準可読 `--target=scheme-high` ＆ Playground プレビュー)](../../1287-scheme-backend-s3-high-level-mode-and-playground-preview.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成
- [x] [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)
- [x] [180b_scheme_isel.scm](../../../../src/backends/scheme/180b_scheme_isel.scm)
- [x] [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)
- [x] [test_scheme_backend_s0.scm](../../../../tests/backend/test_scheme_backend_s0.scm)
- [x] [test_scheme_backend_s0.sh](../../../../tests/backend/test_scheme_backend_s0.sh)

### 変更対象
- [x] [sources.mk](../../../../mk/sources.mk)
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)

### 共有 SSOT（無破壊再利用）
- [backend_driver.scm](../../../../src/backends/common/backend_driver.scm)（`backend-make-block-params`, `backend-scan-blocks!`, `backend-with-fn-c-tu`, `backend-program-clause-val`）
- [data_and_stubs.scm](../../../../src/backends/common/data_and_stubs.scm)
- [lir_parallel_move.scm](../../../../src/lir/lir_parallel_move.scm)（`lir-parallel-copy-plan-for-params`）

---

## 4. セキュリティ脅威モデルと制約 / Threat Model & Constraints

| CWE | 脅威 | Phase S0 対策 |
| :--- | :--- | :--- |
| **CWE-94 / CWE-116** | ゲスト言語の識別子・文字列リテラルが出力 Scheme 構文を破壊／任意 S 式注入 | `scheme-sanitize-ident`（`[A-Za-z0-9_]` 以外は `_x<hex>_` 符号化＋接頭辞）および `scheme-escape-string`（`\`・`"`・`\n`・`\r`・`\t`・制御/非 ASCII `\x<hex>;`）。`%inline-asm` は Fail-Closed 拒否。 |
| **CWE-119 / CWE-125 / CWE-787** | 不正ポインタによる `bytevector` リニアメモリ範囲外 R/W・NULL 参照 | 全 load/store ヘルパーで NULL ガードページ `[0, 4096)` および上限 `addr + width <= *scm-mem-size*` を検査し違反時は `error` トラップ。 |
| **CWE-190** | 64-bit / 32-bit 境界での R7RS 多倍長整数との乖離 | 全整数演算を `scm-u64` / `scm-s64` マスク関数経由で正規化し、シフト量も `modulo cnt 64` でマスク。 |
| **CWE-22** | `-o <path>` 指定によるパストラバーサル | `driver.scm`（`open-and-redirect-output-file!`）および `c_driver.scm`（`--target=scheme`）の双方で `diagnostic-safe-output-path?` を強制。 |
| **CWE-400** | 過大リニアメモリ確保・無限ループ | デフォルトリニアメモリ上限 `1048576` B（1 MiB）固定＋燃料フック `*scm-fuel*`。 |

- `BACKEND_SCHEME_PASSES` は `BACKEND_MULTI_TOOLS_PASSES` のみに配置し、`WASM_COMPILER_SRCS` / `WASM_CODEGEN_PREVIEW_SRCS` / `WASM_CC_SRCS` への混入ゼロ（Wasm バンドルサイズ影響 **0 B**）。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1284-scheme-backend-s0-prototype`

1. `mk/sources.mk` に `BACKEND_SCHEME_PASSES` を新設し、`BACKEND_MULTI_TOOLS_PASSES` のみへ接続。`module_header.scm` と `c_driver_module_header.scm` の双方へ `emit-scheme` / `scheme-sanitize-ident` / `scheme-escape-string` / `scheme-emit-runtime-header!` を登録。
2. `180a_scheme_runtime.scm` に CWE-94/116 サニタイザ、`cond-expand (proteus ...)` ビット演算シム、`u64`/`s64` 正規化・除算/剰余、1 MiB `bytevector` リニアメモリ＋境界検査、フラグ、最小 I/O シム（`putchar`/`puts`/`exit`/`proteus_write_*`/`scm-print-value`）、および `scm-unimpl-slow!` / `scm-unimpl-foreign!` / `scm-trap!` ヘルパーを実装。
3. `180b_scheme_isel.scm` に統一 16-GPR 別名スロット写像、`%block`/`%label` 平坦化（空 `%block` 統合によるダミートランポリン排除・一意継続ラベル生成）、途中条件分岐の継続ブロック分割、並列コピー解消、S0 最小オペコード群＋`%safepoint-poll`/`%memory-fence`/`%add-overflow`/`%sub-overflow`/`%mul-overflow`、`%inline-asm`・未知命令 Fail-Closed を実装。
4. `180_backend_scheme.scm` に `emit-scheme` オーケストレータ（例外安全状態復元、最大仮想レジスタスロット計算、静的データ/文字列レイアウト、関数テーブル、C99 `main` / Scheme `__scheme_entry` エントリ）を実装。
5. `driver.scm`（`'pass-180-backend-scheme`）および `c_driver.scm`（ホスト `cc` 非呼出・複数 TU `c99-merge-lir-programs` 対応）に `--target=scheme` と CWE-22 出力パス検査を接続。
6. `tests/backend/test_scheme_backend_s0.{scm,sh}` と `mk/test_compiler.mk`（`test_scheme_backend_s0`）を整備。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr` が新規 3 ファイルを含め全件 PASS すること
- [x] `make test_scheme_backend_s0` が単体（CWE-94 / CWE-119 / CWE-190 / `%inline-asm` Fail-Closed / レキシカル `set!` ゼロ / 二項 `+`/`*`）および Scheme・C99 最小 E2E（`bin/proteus-vm` ＆ `bin/proteus-boot --target=elf` ラウンドトリップ一致）で全件 PASS すること
- [x] `make check_scheme_no_diff`（0 diff）、`make test_backend_opcode_conformance`（既存 4 バックエンド不変）、`make test_r7rs_traceability` が PASS すること
- [x] `./bootstrap.sh`（`stage2 == stage3` ビット完全一致）および `make -j2 bin/proteus bin/proteus-vm bin/proteus-cc jit cng` が PASS すること

---

## 7. 検証結果（2026-12-27）
- **静的ゲート**:
  - `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（689 ファイルバランス確認・27 ユニットテスト）
  - `make test_r7rs_traceability`: **100% PASS**（196 `.sld`・86 `.scm`）
- **Scheme Backend S0 スイート**:
  - `make test_scheme_backend_s0`: **PASS**（lint 4/4・単体 **17/17**・E2E **36/36**）
    - Scheme E2E: `arith` (`42`), `cond` (`99`), `fib10` (`55`), `tail_sum` (`5050`) — `proteus-vm` ＆ `proteus-boot --target=elf` ラウンドトリップ完全一致
    - C99 E2E: `c_arith_bit` (`230` [GCC 一致]), `c_loop` (`85`), `c_fib` (`55`), `c_array_ptr` (`140`), `c_io` (`rc=7`, `"OK\nhello-scheme"`), `multi-tu` (`42`), `null-deref` トラップ (`rc=1`), CWE-22 `-o` 拒否（C99/Scheme 双方 `rc=1`）
- **非干渉・共通基盤**:
  - `make check_scheme_no_diff`: **0 diff lines**（baseline `74a87ab`）
  - `make test_backend_opcode_conformance`: **8/8 + 4/4 + 負例 3/3 PASS**（SSOT 120: `x86_64 115`, `c 111`, `wasm 103`, `aarch64 111`）
  - `make test_backend_common_shared`: **51/51 PASS**
- **3 段階セルフホスティング不動点**:
  - `JOBS=2 ./bootstrap.sh`: **PASS**（全 14 モジュール + `proteus_kernel_stdlib` `.s`/`.o` + 最終 ELF ビット完全一致）
  - `stage2-modular == stage3-modular` SHA-256: `a9abb730cf152ce3389568f581ad791f6f480d23d02baf48b7ef334508fa5cb8`
  - `bin/proteus-boot`: `11,613,768` B、`src/backends/scheme/*` の `SAST-SELFHOST-*` 新規警告 `0` 件
- **観測された既知事項（本 Issue スコープ外）**:
  - `proteus-cc --target=vm` において `c_arith_bit.c` が `bignum-div-rem: division by zero` を起こす既知不具合および `<lir-vm>` での `putchar`/`puts` 非出力を確認（`c_arith_bit` / `c_io` はネイティブ `proteus-cc` 出力および GCC と照合済み）。
  - `proteus-boot --target=elf` の 0 引数 `letrec` サンク内に生の `(error ...)` を置いた際に関数参照が欠落する既知事象を 7 行最小再現で確認し、ランタイムヘルパー呼び出し（`scm-unimpl-slow!` 等）経由へ回避済み。
