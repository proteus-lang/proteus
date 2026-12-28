---
ID: 1315
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] C99 sema 後 Self-SAST（Phase V3）の構造体メンバ配列・memcpy 長さ・単純ループ境界検査拡充 (ID: 1315)

## 1. 概要 / Summary
[Issue #1295](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md) で `sast-audit-c99-ast`（[sast.scm](../../../../src/core/sast.scm)）を型付き `sema` AST へ対応させ、[Issue #1317](./1317-c99-security-sast-rule-pack-memory-null-uaf-and-injection.md) で宣言的 9 ルールパック（[sast_c99_rules.scm](../../../../src/core/sast_c99_rules.scm)）と関数内状態解析を導入した。

本 Issue では残存していた 3 つの検査ギャップをゼロ誤検知（Lua 5.4.7 コア 20 TU + `lz4_block.c` + `json_scan.c`）・Wasm `+0 B`・ゼロ挙動変更（Scheme コード生成 0 diff）で解消した:
1. **構造体／共用体メンバ固定長配列の解決と FAM 免除**（CWE-125/787）: `s.buf[const]` / `p->buf[const]` / `u.buf[const]` の定数 OOB を検出し、長さ `<= 1` の `c-member` 配列（Flexible Array Member `[0]`/`[1]`/`[]`）および ISO C99 §6.5.6 の正当な `&arr[N]`（one-past-the-end）を免除。
2. **`memcpy`/`memmove`/`strncpy` の変数長区間伝播 ＆ `src` オーバーリード検出**（CWE-120/125）: 関数内状態ベクトルを 6→7 スロット（`:bounds` 区間マップ追加）へ拡張し、`dst-array-overflow?` の `c-member`・下限区間対応および新規ルール `SAST-CWE-125-MEMCPY-SRC`（`memcpy`/`memmove` の固定長配列・`c-member` 配列・文字列リテラルオーバーリード、`strncpy` は NUL 終端停止あり得るため除外）を追加。
3. **単純 `for`/`while` 誘導変数ループ境界チェック**（CWE-125/787）: 単一走査 `O(N)` の正規ループ認識により off-by-one（`i <= N`, `i < N` での `arr[i+1]` 等）を新規ルール `SAST-CWE-787-LOOP-OOB` で検出し、ループ内 `i` 更新・`if (i < N)` ガード・早期 `break`/`return`/`continue`・正当な `:bounds-checked` 封印を免除（偽造封印は `PROOF-CWE-807`）。

> 調査結果: [sema.scm](../../../../src/frontends/c99/sema.scm) の `c-member` 生成は既に配列減衰前の `(array elem-ty len)` を `c-typed` に保持しており、変更不要だった。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1295 (IR 検証 Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1317 (C99 セキュリティ SAST ルールパック全 9 種)](./1317-c99-security-sast-rule-pack-memory-null-uaf-and-injection.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)

---

## 3. 変更ファイル / Changed Files
- [src/core/sast.scm](../../../../src/core/sast.scm):
  - `SAST-CWE-787-LOOP-OOB`（`CWE-125/CWE-787`）登録
  - `%sast-c99-unwrap-casts` / `%sast-c99-fam-member?` / 深度制限付き `%sast-c99-array-length-d` / `%sast-c99-seals-have?`
  - `in-addr?` 伝播による `&arr[N]` one-past-the-end 免除および `:bounds-checked` 封印連携
  - 単一走査 `O(N)` 正規 `for`/`while` ループ誘導変数境界チェッカー＆`local-consts` 追跡
- [src/core/sast_c99_rules.scm](../../../../src/core/sast_c99_rules.scm):
  - 関数内状態ベクトルを 6→7 スロット（`#(nullable freed uninit tainted nonzero alloc-checked bounds)`）へ拡張
  - 軽量区間マップ（`%sc99-iv-*`、死分岐矛盾 `lo > hi` 判定・`%sc99-iv-join`・`%sc99-eval-interval`・`%sc99-refine-state-by-cond` の `==`/`<`/`<=`/`>`/`>=` 精密化）
  - ループ入口での事前状態記録およびループ内変更変数（`%sc99-collect-mutated-vars`）の `bounds` 無効化（古い事前定数による誤検知防止）
  - ルール 10 種目 `SAST-CWE-125-MEMCPY-SRC`（`CWE-125`）登録
- [src/core/sast_rule_engine.scm](../../../../src/core/sast_rule_engine.scm):
  - `*sast-rule-allowed-predicates*` へ `src-array-overread?` 追加
  - `%sast-c99-fam-member-node?` による FAM 免除、`%sast-src-array-bytes`（固定長配列・`c-member`・文字列リテラル NUL 込み）、`%sast-rule-len-lower-bound`（定数・`:bounds` 矛盾検査・`+` 伝播）、`%sast-dst-array-overflow?` / `%sast-src-array-overread?`
- テスト:
  - [tests/compiler/test_self_sast.scm](../../../../tests/compiler/test_self_sast.scm)（Section 13: 21 件追加 → **`169/169`**）
  - [tests/c99/test_c99_sema_sast_v3.sh](../../../../tests/c99/test_c99_sema_sast_v3.sh)（Group 5: 35 件追加 → **`65/65`**、SARIF 2.1.0 `cwe`/`astPath`/`fixHint` 検証）
  - [tests/c99/test_c99_security_sast_pack.sh](../../../../tests/c99/test_c99_security_sast_pack.sh)（`NEW_RULES` へ `SAST-CWE-125-MEMCPY-SRC` / `SAST-CWE-787-LOOP-OOB` を追加し実コードゼロ FP 監査）
- ブートストラップ更新: `bin/proteus-boot`（`12,767,424 B`、SHA-256 `6b4c1c7978a93159ca396acd51a9da068e6dae8a0149a729bf4dc243df6fd28d`）および `make sync_public_claims` 同期ファイル

> 変更ファイルはすべて `mk/sources.mk` の `WASM_COMPILER_BASE_SRCS` から除外済みのため、Wasm バンドルサイズ増分は **`+0 B`**。また新規ヘルパーはすべてファイルプライベート（`%sast-*` / `%sc99-*`）で `module_header.scm` のエクスポート追加は不要。

---

## 4. セキュリティ・脅威分析 / Security & Threat Analysis

| 脅威 / CWE | リスク内容 | 対策（実装済み） |
| :--- | :--- | :--- |
| **CWE-120 / CWE-787** | `s.buf[N]`・`memcpy(s.buf, src, n)`（`n=32`）・`for (i=0; i<=N; i++) a[i]` | `SAST-CWE-20` / `SAST-CWE-120-MEMCPY` / `SAST-CWE-787-LOOP-OOB` で SARIF 2.1.0（`cwe`/`astPath`/`fixHint`）出力 |
| **CWE-125** | `memcpy`/`memmove` での固定長 `src`・文字列リテラルオーバーリード、ループ off-by-one 読取 | `SAST-CWE-125-MEMCPY-SRC` および `SAST-CWE-787-LOOP-OOB`（`strncpy` は除外） |
| **CWE-400** | ループ・区間解析の非線形時間化 | 既存ステップ上限 `20000`・深度上限 `64`、ループ／式走査深度 `<= 32`、単一走査 `O(N)`・不動点反復なし |
| **CWE-807** | 手動 `:bounds-checked` による検査回避 | 正規 `*proof-seal-cap*` による `%proof-seal :bounds-checked` のみ受理、偽造は `PROOF-CWE-807` |
| **誤検知回避** | FAM `[0]`/`[1]`/`[]`・`&arr[N]`・死分岐矛盾・早期 `break` ループ・ガード付き添字 | 厳格免除およびループ変更変数の `bounds` 無効化で Lua 5.4.7 コア 20 TU + `lz4_block.c` + `json_scan.c` ゼロ FP |

---

## 5. 完了条件・検証結果 / Success Criteria (DoD)
- [x] 構造体／共用体メンバ固定長配列 OOB（FAM・`&arr[N]` 除外）、`memcpy`/`memmove`/`strncpy` 変数長超過、`memcpy`/`memmove` `src` オーバーリード、単純 `for`/`while` ループ off-by-one の全項目が検出され SARIF 2.1.0 へ出力されること
- [x] `make test_c99_sast_pack`: **`68/68 PASS`**（Lua 5.4.7 コア 20 TU + `lz4_block.c` + `json_scan.c` で **誤検知 `0` 件**；※`third_party/c_libs/sha256/sha256.c` はローカル未配置のためスキップ）
- [x] `make test_c99_sema_sast_v3`: **`65/65 PASS`**（ブートストラップ前・後ともに PASS）
- [x] `make test_self_sast self_sast`: **`169/169 PASS`**, **`0 violation(s)`**
- [x] `make test_sast_dast_advanced`: **`83/83 PASS`** / `make test_sast_boundary_pack`: **`36/36 PASS`**
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr verify_module_headers test_verify_module_headers`: すべて PASS（`710` files, `29/29`, `0 errors`, `17/17`）
- [x] `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **`stage2-modular == stage3-modular`** ビット完全一致不動点（SHA-256 `6b4c1c7978a93159ca396acd51a9da068e6dae8a0149a729bf4dc243df6fd28d`、`bin/proteus-boot` `12,767,424 B`、Stage 0a `0 violation(s)` / 0b PASS / 0c `83/83`）
- [x] `make verify_kernel_boundary`: **`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`**
- [x] `make check_scheme_no_diff`: **`0 diff lines across 2 Scheme suites (baseline=76b3818)`**
- [x] `make verify_wasm_stubs_parity`: PASS（`21` / `30` / `3` + `11`）
- [x] `make test_c99_large_tu_budget`: PASS（`rss=329MB < 512MB`, `time=3341ms < 15000ms`, `-j4 sum_rss=1316MB < 2560MB`, `CWE-400 338ms`, `string-length 20ms`）
