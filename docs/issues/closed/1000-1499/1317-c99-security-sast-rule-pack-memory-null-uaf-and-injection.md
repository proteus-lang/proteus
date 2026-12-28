---
ID: 1317
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] C99 セキュリティ SAST ルールパック拡張（memcpy/sizeof・NULL・UAF/二重解放・realloc・除算/乗算・注入系） (ID: 1317)

## 1. 概要 / Summary
[Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) の宣言的 S 式 SAST ルールエンジン基盤、C99 `sema` 型付き AST（`c-typed-unit`）、および [dataflow.scm](../../../../src/core/dataflow.scm) のデータフロー／テイント解析事実を活用し、実 C99 コードベースへの波及効果が最も高いメモリ安全・整数安全・注入系の 9 つの組込セキュリティルールパック（新規 [sast_c99_rules.scm](../../../../src/core/sast_c99_rules.scm)）を実装する。

対象ルール群（全 9 種）:
1. `SAST-CWE-120-MEMCPY`（`memcpy`/`memmove`/`memset`/`strncpy` の宛先サイズ超過・`sizeof(ptr)` 誤用）
2. `SAST-CWE-476-NULL-DEREF`（`malloc`/`calloc`/`realloc`/`fopen` 戻り値の NULL 未検査参照）
3. `SAST-CWE-415-416-UAF`（同一 CFG 内の `free(p)` 後参照および二重 `free`）
4. `SAST-CWE-401-REALLOC`（`p = realloc(p, n)` 失敗時の元ポインタ喪失リーク）
5. `SAST-CWE-369-DIVZERO`（定数 0 除算・未検証テイント値の除算／剰余）
6. `SAST-CWE-457-UNINIT`（関数内状態追跡／到達定義に基づく未初期化ローカル読出）
7. `SAST-CWE-190-ALLOC-MUL`（未検査 `malloc(n * sz)` / `realloc(p, n * sz)` の乗算オーバーフロー）
8. `SAST-CWE-78-CMD-INJ`（`system`/`popen`/`exec*` への非リテラル・テイント文字列渡し）
9. `SAST-CWE-22-PATH-TRAV`（`fopen`/`open`/`freopen`/`openat` への未検証テイントパス流入）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10.2, §10.4）
  - [Issue #1295 (IR 検証 Phase V3: C99 sema 型付き AST / Self-SAST 監査)](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1315 (C99 sema 後 Self-SAST の構造体メンバ配列・memcpy 長さ・単純ループ境界検査拡充)](../../1315-c99-sema-sast-struct-array-memcpy-and-loop-bound-audit.md)
  - [Issue #1316 (宣言的 S 式 SAST ルールベースエンジン基盤)](./1316-declarative-sast-rule-engine-and-external-rule-packs.md)（先行完了）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [sast_c99_rules.scm](../../../../src/core/sast_c99_rules.scm)（新規）: 上記 9 ルールの宣言的ルール定義（`#1316` スキーマ準拠）および軽量 `O(N)` 関数内状態解析 `sast-analyze-c99-fn-facts`（nullable / freed / uninit / tainted / nonzero / alloc-checked 状態追跡、CWE-400 反復・深度上限付き）
- [x] [sema.scm](../../../../src/frontends/c99/sema.scm): `c-sizeof-expr`（L2468）で被演算子がポインタ型の場合のみ後方互換な任意 4 要素目メタデータ `(list 'sizeof-ptr sub-ty var-name)` を付加
- [x] [sast.scm](../../../../src/core/sast.scm): `sast-audit-c99-ast` 開始時に組込 C99 ルールパック登録を確保し、関数単位で `sast-analyze-c99-fn-facts` が生成したコンテキスト `ctx` を `#1316` の `sast-eval-node-rules!` へ引き渡し
- [x] [sast_rule_engine.scm](../../../../src/core/sast_rule_engine.scm): C99 キャストアンラップ（`c-implicit-cast` / `c-cast`）、再帰的テイント検査、固定安全述語 4 種（`float-type?` / `dst-array-overflow?` / `sizeof-ptr-mismatch?` / `any-arg-fact?`）、`*sast-rule-reset-hook*` を追加
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm): 組込ルール登録手続き・公開シンボルの登録
- [x] [sources.mk](../../../../mk/sources.mk): `COMPILER_BASE_CORE` へ `src/core/sast_c99_rules.scm` を追加し、`WASM_COMPILER_BASE_SRCS` の `filter-out` へ追加（ブラウザ Wasm サイズ影響 `+0 B` を維持）
- [x] [test_c99_sema_sast_v3.sh](../../../../tests/c99/test_c99_sema_sast_v3.sh): 既存 V3 テストとの互換性・回帰確認
- [x] [test_self_sast.scm](../../../../tests/compiler/test_self_sast.scm): Section 9 ルールパック登録・述語単体・`SAST-CWE-369-DIVZERO` 定数 0 テスト追加
- [x] [test_c99_security_sast_pack.sh](../../../../tests/c99/test_c99_security_sast_pack.sh)（新規）＋ [test_compiler.mk](../../../../mk/test_compiler.mk) ターゲット `test_c99_sast_pack`: 全 9 ルールの正例／負例・偽陽性ガード・SARIF 2.1.0 出力・Lua 5.4.7 コア 20 TU + `third_party/c_libs` ゼロ FP 検証

> [!NOTE]
> `sema.scm` の `c-const-val` 4 要素目メタデータはオプショナルであり、既存の MIR lowering（[c99_lower_mir.scm](../../../../src/frontends/c99/c99_lower_mir.scm)）や `verify-c99-typed-unit` の挙動・コード生成・ABI を一切変更しない（`make check_scheme_no_diff` = `0 diff` 維持）。

---

## 4. 全 9 ルール仕様と誤検知（False Positive）回避戦略

| ルール ID | CWE | Severity | 検出対象パターン（AST / Fact） | 誤検知回避ガード（負例） |
| :--- | :--- | :--- | :--- | :--- |
| `SAST-CWE-120-MEMCPY` | CWE-120 | error | `memcpy`/`memmove`/`memset`/`strncpy` の長さ引数が宛先固定配列サイズ超過、または `(c-const-val ... (sizeof-ptr ...))` | `sizeof(arr)`（配列型）・`sizeof(*p)`・`&p` ソース・`T **` 宛先・匿名 `sizeof(T*)`・`:bounds-checked` 封印 |
| `SAST-CWE-476-NULL-DEREF` | CWE-476 | warning | `malloc`/`calloc`/`realloc`/`fopen`/`strdup`/`strndup`/`freopen` 戻り値の変数 `p` が `nullable` のまま逆参照／`->`／添字／標準ライブラリ引数へ渡される | 支配枝で `if (p != NULL)` / `if (!p) return;` / `if (p)` / `p && *p` / `while (p)` を通過済み |
| `SAST-CWE-415-416-UAF` | CWE-415/CWE-416 | error | 同一関数 CFG 内で `free(p)` 後に `p` が `freed` のまま逆参照・`->`・添字・引数渡し・二重 `free` される | `free(p); p = NULL;`・早期 `return`/`goto` 分岐・合流時は積集合・`c-label`/`c-case`/`c-default` でクリア |
| `SAST-CWE-401-REALLOC` | CWE-401 | warning | `p = realloc(p, n)`（代入先と第 1 引数が同一変数 `p`） | `tmp = realloc(p, n); if (!tmp) { free(p); return ...; } p = tmp;` |
| `SAST-CWE-369-DIVZERO` | CWE-369 | error | `/`・`%` の右辺が定数 `0`、または未検証の `tainted` 変数（浮動小数点は除外） | 支配枝で `if (d != 0)` / `if (d == 0) return;` / `if (d > 0)` 通過済み、浮動小数点除算（IEEE-754） |
| `SAST-CWE-457-UNINIT` | CWE-457 | warning | 初期化子なしのローカルスカラー／ポインタ変数 `x` の rvalue 読出 `(c-var-ref x_n _ ...)` | `&x` 取得・`static`/`extern`・配列／構造体／共用体・分岐合流は積集合・`c-label`/`c-case`/`c-default` でクリア |
| `SAST-CWE-190-ALLOC-MUL` | CWE-190 | warning | `malloc(a * b)` / `realloc(p, a * b)` で定数×定数でなく両因子が未検査 | `calloc(n, sz)`・支配枝の `if (n > bound) return 0;` 等の境界検査 |
| `SAST-CWE-78-CMD-INJ` | CWE-78 | error | `system`/`popen`/`exec*` への非文字列リテラル・非 NULL 引数 | 定数文字列リテラル `system("echo ok")` |
| `SAST-CWE-22-PATH-TRAV` | CWE-22 | warning | `fopen`/`open`/`freopen` 第 1 引数・`openat` 第 2 引数へ未検証 `tainted` 値が流入 | 定数文字列リテラル、`strstr(path, "..") != 0` 早期リターンやサニタイザ通過済み |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1317-c99-security-sast-rule-pack`

1. 先行依存 [Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) 完了ブランチ（`f3309ad`）から分岐。
2. [sema.scm](../../../../src/frontends/c99/sema.scm) L2479 付近の `c-sizeof-expr` に後方互換な `sizeof-ptr` 4 要素目メタデータを追加。
3. [sast_rule_engine.scm](../../../../src/core/sast_rule_engine.scm) にキャストアンラップ・再帰テイント検査・固定安全述語 4 種・`*sast-rule-reset-hook*` を追加。
4. [sast_c99_rules.scm](../../../../src/core/sast_c99_rules.scm) に `O(N)` 関数内状態解析（`%sc99-tick!`・`%sc99-walk-expr`・`%sc99-walk-stmt` のトップレベル手続き構成でセルフホスティング `letrec` 分割を回避）と全 9 宣言的ルールを実装。
5. [sast.scm](../../../../src/core/sast.scm)・[sources.mk](../../../../mk/sources.mk)・[test_compiler.mk](../../../../mk/test_compiler.mk)・モジュールヘッダへ統合し、[test_self_sast.scm](../../../../tests/compiler/test_self_sast.scm) Section 9 と [test_c99_security_sast_pack.sh](../../../../tests/c99/test_c99_security_sast_pack.sh) を追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 上記 9 つの C99 セキュリティルールすべてが [Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) の宣言的ルール形式で `src/core/sast_c99_rules.scm` に実装されていること
- [x] `sema.scm` の `sizeof-ptr` メタデータが後方互換であり、コード生成・ABI への影響がゼロ（`make check_scheme_no_diff` = `0 diff`）であること
- [x] `tests/c99/test_c99_security_sast_pack.sh`（`make test_c99_sast_pack`）で全 9 ルールの正例／負例テストおよび SARIF 2.1.0 出力テストが 100% PASS すること
- [x] 既存 C99 テスト群および Lua 5.4.7 コア 20 TU・`third_party/c_libs` で False Positive が **0 件** であること
- [x] 関数内状態追跡が `O(N)`（ステップ上限 `20000`・深度上限 `64`）であり、`make test_c99_large_tu_budget` を超過せず PASS すること
- [x] 以下の品質ゲートがすべて PASS すること:
  - `make test_c99_sast_pack` / `make test_c99_sema_sast_v3`
  - `make test_self_sast` / `make self_sast`（`0 violation(s)`）
  - `make test_c99_large_tu_budget`
  - `make verify_kernel_boundary` / `make verify_wasm_stubs_parity`
  - `make check_scheme_no_diff`（`0 diff`）
  - `make lint_sexpr` / `make test_lint_sexpr`
  - `BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3` 不動点一致）
  - `bash .githooks/pre-commit`

---

## 7. 検証結果 / Verification Results
- `make verify_zero_gauche lint_sexpr test_lint_sexpr`: **PASS**（704 files balanced, `29/29` unit tests）
- `make test_r7rs_traceability`: **PASS**（202 `.sld`, 86 `.scm`）
- `make verify_wasm_stubs_parity`: **PASS**（21 / 30 / 3 stubs + 11 slim passes）
- `make test_self_sast`: **PASS**（**`99/99`**, 0 failed）
- `make self_sast`: **PASS**（**`0 violation(s)`**）
- `make test_c99_sast_pack`: **PASS**（**`68/68`**, 0 failed — 全 9 ルール正例/負例 + SARIF `cwe`/`astPath`/`fixHint` + Lua 5.4.7 コア 20 TU + `lz4_block.c` + `json_scan.c` ゼロ FP）
- `make test_c99_sema_sast_v3`: **PASS**（**`30/30`**, 0 failed）
- `make test_sast_dast_advanced`: **PASS**（**`49/49`**, 0 failed）
- `make test_c99_large_tu_budget`: **PASS**（single `-O`: `329MB`/`3523ms`, 4-way: `1316MB`, CWE-400: `333ms`/`158MB`, `string-length`: `20ms`）
- `make verify_kernel_boundary`: **PASS**（`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`, 0 upward refs）
- `make check_scheme_no_diff`: **PASS**（**`0 diff`** across 2 suites, baseline `f3309ad`）
- `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **PASS**（Stage 0a `0 violation(s)`・Stage 0b Proof PASS・Stage 0c `49/49`・全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` + ELF `stage2 == stage3` 完全一致 SHA-256 `98ad10be14d829eea88b377833bacac3a984cc72add48212c7e77869b8ed265f`, `bin/proteus-boot` `12,655,960 B`）
- `python3 scripts/verify_public_claims.py --sync` + `bash .githooks/pre-commit`: **PASS**（全 3 ゲート合格、アーカイブ内リンク切れ `0`）
