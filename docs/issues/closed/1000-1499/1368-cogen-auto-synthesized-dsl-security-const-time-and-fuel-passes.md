---
ID: 1368
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Direct Cogen による DSL 特化セキュリティ検証パス自動合成（:secret 定数時間性・境界安全・Fuel 上限を生成 <dsl>c へ焼き込み） (ID: 1368)

## 1. 概要 / Summary
暗号プロトコル・パケットフィルタ・セキュリティ検知ルール（`cti-ql` 等）・金融ルールのような高信頼ドメイン DSL では、DSL スクリプトの作者（人間または AI）が誤って「秘密値に依存する分岐（タイミングサイドチャネル：CWE-208）」「境界外メモリアクセス（CWE-119/125）」「無限ループ（CWE-835）」を混入させるリスクがある。

Proteus にはすでに Axiom の定数時間・ABI 安全チェッカ（[security_check.scm](../../../../src/axiom/equiv/security_check.scm)）・`typed_lir.scm`・Self-SAST ルールエンジン・Fuel 強制注入機構が存在するが、現状は Direct Cogen が生成する `<dsl>c` の内部パイプラインへドメイン固有の強制不変条件を自動合成・焼き込む仕組みがない。

本 Issue では、DSL 評価器定義に付与したセキュリティポリシー属性（`:secret-fields`, `:max-fuel`, `:require-const-time #t`, `:forbid-heap-alloc #t`）を `derive-cogen-compiler` が読み取り、**生成される `<dsl>c` 自体に必須検証パスを自動焼き込み**することで、「どのユーザーがどんな DSL スクリプトを書いても `<dsl>c` を通過した出力は必ず定数時間・境界安全・停止保証を満たす」仕組みを構築する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-22 言語ワークベンチ・インタプリタ生成アーキテクチャ](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [security_check.scm](../../../../src/axiom/equiv/security_check.scm)
  - [sast.scm](../../../../src/core/sast.scm)
  - [cogen.scm](../../../../src/workbench/cogen.scm)
- 連携 Issue:
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1348 (Axiom 信頼境界仕様 ＆ 統一 AI 自己修復 (diagnostic ...) プロトコル)](./1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)
  - [Issue #1366 (生成 <dsl>c マルチバックエンド輸出工場対応)](./1366-cogen-generated-dslc-multi-backend-export-and-dsl-examples.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [workbench.sld](../../../../lib/proteus/workbench.sld)
- [ ] [workbench_impl.scm](../../../../lib/proteus/workbench/workbench_impl.scm)
- [ ] [cogen.scm](../../../../src/workbench/cogen.scm)
- [ ] [module_header.scm](../../../../src/core/module_header.scm)
- [ ] [security_check.scm](../../../../src/axiom/equiv/security_check.scm)（`AXIOM-SEC-003`・`axiom-check-constant-time` 連携）
- [ ] [diagnostic.scm](../../../../src/core/diagnostic.scm)（S 式 `DualSourceSpan` 診断互換）
- [ ] `tests/workbench/test_cogen_dsl_security_policy.scm`（新規）
- [ ] `tests/workbench/test_cogen_dsl_security_policy.sh`（新規）
- [ ] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [ ] [Makefile](../../../../Makefile)

---

## 4. 脅威モデルと設計制約 / Threat Model & Constraints
- **CWE-208 (Timing Side-Channel / Secret-Dependent Branch & Memory Indexing)**: `:secret-fields` で指定された入力フィールドに `:secret` テイントを付与し、算術・比較・ローカルスロット代入へ保守的に伝播する。`:require-const-time #t` 時は、テイント済み値に依存する条件分岐（`LIR-IF` / `if`）およびテーブル／メモリ添字アクセスをコンパイル時に `AXIOM-SEC-003` + `DualSourceSpan`（終了コード `2`）で Fail-Closed 拒否する。分岐レス算術・ビットマスク（`%cmov` 相当）実装のみ受理する。
- **CWE-400 / CWE-835 (Unbounded Loops & Resource Exhaustion)**: `:max-fuel N`（整数 `1..1000000`）・`:forbid-unbounded-loops #t`・`:memory-budget B`・`:forbid-heap-alloc #t` 指定時、非有界ループ／再帰やヒープ割付命令を静的拒否（`COGEN-FUEL-EXCEEDED` / `COGEN-HEAP-FORBIDDEN`）、あるいは静的ループ境界＋燃料デクリメントガードを自動注入する。
- **CWE-284 / CWE-807 (Policy Bypass Prevention)**: 生成された `<dsl>c` には不変ポリシー定数 `*cogen-embedded-security-policy*` が焼き込まれ、CLI フラグ（`--no-security-policy` / `--unsafe` 等）で無効化できない（試行時は `COGEN-POLICY-LOCKED`・終了コード `2` で拒否）。
- **CWE-20 (Policy Schema Validation)**: `define-dsl-policy` 内の未知キー・型不正・範囲外 `:max-fuel` を `COGEN-INVALID-POLICY` で Fail-Closed 拒否する。
- **TCB 境界・Wasm 予算・不変性**: Axiom TCB カーネル 4 ファイルは変更しない（`make verify_kernel_boundary` / `make verify_tcb_ratchet` 維持）。`proteus-codegen-preview.wasm < 7.5 MiB`（増分 `+15 KiB` 未満を目標）、`make check_scheme_no_diff` 差分 `0` を維持する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1368-cogen-auto-synthesized-dsl-security-passes`

1. **Phase 1: `define-dsl-policy` スキーマ・抽出・検証**
   - [workbench_impl.scm](../../../../lib/proteus/workbench/workbench_impl.scm)・[workbench.sld](../../../../lib/proteus/workbench.sld) および [cogen.scm](../../../../src/workbench/cogen.scm) に `define-dsl-policy` / `make-dsl-security-policy` / `dsl-security-policy?` / `cogen-extract-dsl-policy` を実装し、ソース S 式から `(define-dsl-policy ...)` を抽出・CWE-20 検証する。
   - サポート属性: `:secret-fields`, `:require-const-time`, `:max-fuel`, `:memory-budget`, `:forbid-unbounded-loops`, `:forbid-heap-alloc`。
2. **Phase 2: 生成 `<dsl>c` 埋め込み用 LIR セキュリティ検証パス群**
   - [cogen.scm](../../../../src/workbench/cogen.scm) に以下を実装し、[diagnostic.scm](../../../../src/core/diagnostic.scm) 互換の `DualSourceSpan` 付き `(diagnostic (id ...) (severity error) (span ...) (fix-hint ...))` 出力を統一する：
     - `cogen-verify-dsl-const-time`: `AXIOM-SEC-003` テイント解析および [security_check.scm](../../../../src/axiom/equiv/security_check.scm) の `axiom-check-constant-time` 連携ブリッジ
     - `cogen-enforce-dsl-fuel-and-budget`: `COGEN-FUEL-EXCEEDED` / `COGEN-HEAP-FORBIDDEN` 静的検査および有界 Fuel カウンタ注入
   - 必要に応じて公開シンボルを [module_header.scm](../../../../src/core/module_header.scm) に追加する。
3. **Phase 3: `cogen-driver-prepare!` ＆ `synthesize-compiler-cli-source` への焼き込み**
   - 抽出済みポリシーを不変定数 `*cogen-embedded-security-policy*` として `<dsl>c` に焼き込み、すべてのターゲット出力（`elf` / `shared` / `c-lib` / `wasm` / `wasm-via-c` / `scheme-lib`）の直前で強制実行する。
   - `--no-security-policy` / `--unsafe` 等の迂回フラグ試行時は `COGEN-POLICY-LOCKED`（終了コード `2`）で即終了する。
4. **Phase 4: テスト作成・登録**
   - `tests/workbench/test_cogen_dsl_security_policy.scm` および `tests/workbench/test_cogen_dsl_security_policy.sh` を作成し、[test_compiler.mk](../../../../mk/test_compiler.mk)・[Makefile](../../../../Makefile) へ `test_cogen_dsl_security_policy` を登録して以下を検証する：
     1. 秘密キー比較 DSL（`:secret-fields (key_a key_b) :require-const-time #t`）で秘密依存 `if` 分岐が `AXIOM-SEC-003` + `DualSourceSpan`（S 式診断含む）で拒否されること
     2. 分岐レス実装（ビットマスク／排他的論理和・減算比較）が通過し、生成 ELF / `shared` の実行結果が `Now` 評価と 100% 一致すること
     3. `:max-fuel` / `:forbid-unbounded-loops #t` / `:forbid-heap-alloc #t` 指定時に非有界ループやヒープ割付が拒否され、有界ルールが通過すること
     4. `--no-security-policy` 等の迂回フラグ試行が `COGEN-POLICY-LOCKED` で拒否されること
     5. `axiom-check-constant-time`（[security_check.scm](../../../../src/axiom/equiv/security_check.scm)）との LIR 検証パリティ確認

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `:require-const-time #t` を宣言した DSL 評価器から生成された `<dsl>c` が、秘密値に依存する分岐・テーブル参照を含むゲスト DSL を `AXIOM-SEC-003` + `DualSourceSpan`（終了コード `2`）で Fail-Closed 拒否すること
- [x] `:max-fuel` / `:forbid-unbounded-loops` / `:forbid-heap-alloc` 指定時に非有界ループ・ヒープ割付が `COGEN-FUEL-EXCEEDED` / `COGEN-HEAP-FORBIDDEN` で防止され、CWE-400 / CWE-835 を抑止すること
- [x] `--no-security-policy` 等の迂回フラグ試行が `COGEN-POLICY-LOCKED` で確実に拒否されること
- [x] ポリシー検査を通過した分岐レス DSL コードが全ターゲットへ正常コンパイル・実行され、`Now` 評価と結果一致し、`axiom-check-constant-time` と検証結果が一致すること
- [x] `make test_cogen_dsl_security_policy`、`make test_axiom_security_check`、`make test_workbench_cogen`、`make test_proteus_workbench_libs` がすべて PASS すること
- [x] `make test_proteus_codegen_preview_wasm_e2e`（`< 7.5 MiB`）、`make verify_kernel_boundary`、`make verify_tcb_ratchet`、`make verify_zero_gauche`、`make lint_sexpr`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression`、3 段階 `./bootstrap.sh`、`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results
- **3 段階ブートストラップ**: `./bootstrap.sh && make -j4 jit cng vm` — Stage 0a Self-SAST **0 violation(s)**、Stage 0b **PASS**、Stage 0c **83/83 PASS**、`stage2-modular == stage3-modular`（SHA-256: `a6914410864048674224c72f4d8b6756f2b58d5941ec16782acea03f549be6a2`, `16,320,816 B`）
- **Wasm Preview 予算**: `proteus-codegen-preview.wasm = 7,656,720 B`（`7.30 MiB < 7.5 MiB`, `+396 B` 増分, headroom `+207,600 B / 202.7 KiB`）
- **TCB / 境界**: `make verify_kernel_boundary` **PASS**、`make verify_tcb_ratchet` **1473/1600** lines（禁止シンボル `0`、TCB 4 ファイル無変更）
- **テスト結果**:
  - `make test_cogen_dsl_security_policy`: **31/31** 単体（Axiom `axiom-check-constant-time` パリティ検証含む）+ **4/4 E2E**（11 Fail-Closed 拒否＋分岐レス CT `elf`/`shared` Python `ctypes`＋不正ポリシー拒否）
  - `make test_axiom_security_check`: **48/48 PASS**
  - `make test_proteus_workbench_libs`: 全 5 モード + AOT ELF + zero-embed `nm=0` + hot-reload + Group 9 **PASS**
  - `make test_workbench_cogen`: 全 7 グループ + E2E CLI 生成 **PASS**
  - `make test_proteus_codegen_preview_wasm_e2e`: **8/8 PASS**
  - `make test_r7rs_traceability`: **203 `.sld` / 86 `.scm` PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff）
  - `make test_verify_regression`: **73/73 PASS**
  - `bash .githooks/pre-commit`: **PASS**（Gates 1/3・2/3・3/3、0 errors）
