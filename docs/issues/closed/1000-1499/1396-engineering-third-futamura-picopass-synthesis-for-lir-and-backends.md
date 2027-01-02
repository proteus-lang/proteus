---
ID: 1396
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] 工学的第3二村射影（Picopass / 融合コンビネータ）の中下位 LIR・x86-64/AArch64 最適化パス全面展開 ＆ CFG/ウィンドウ走査器自動合成 (ID: 1396)

## 1. 概要 / Summary
[DSN-33-21](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md) §2.3 および [DSN-33-12](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) §3 では、古典的な第3二村射影 $\mathrm{mix}(\mathrm{mix}, \mathrm{mix})$ の工学的具現化として「局所書き換え規則（Picopass）・属性計算規則（Femtopass）・検証規則（Atto）を宣言的に記述し、融合コンビネータから走査器・変換パスを自動合成する」設計を規定している。

これまでに Scheme フロントエンド（`026..030`, `050`, `100`, `121`, `122` 等）と x86-64 ピープホールの一部（[Issue #1297](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)・[Issue #1301](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)）では Picopass 化が進んだが、中・下位パイプラインの主要パスには依然として手書きの命令列走査ループや未接続の宣言規則が残存していた。

本 Issue では、LIR 命令列・CFG 基本ブロック・スライディングウィンドウに特化した宣言的合成コンビネータ（`define-lir-picopass` / `fuse-cfg-rules` / `fuse-window-rules` 拡張）を [nanopass_meta_extra.scm](../../../../src/core/nanopass_meta_extra.scm)、[nanopass.scm](../../../../src/core/nanopass.scm)、および [015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm) に整備し、残存する中・下位最適化パスを「工学的第3射影（規則合成による自動走査パス生成）」へ移行するとともに Axiom 等価性検証へ接続した。

### 現状コードベース調査とギャップ分析
1. **`define-lir-picopass` の欠落**（[nanopass_meta.scm](../../../../src/core/nanopass_meta.scm) / [nanopass.scm](../../../../src/core/nanopass.scm)）:
   - 既存の `define-picopass` + `fuse-window-rules`（`nanopass-sliding-window-fixpoint` / `nanopass-wrap-window-rules-input`）は存在したが、LIR/ASM 固有メタデータ（`:target` `'lir | 'mir-ssa | 'x86-64 | 'aarch64`、`:flags-guard`、`:liveness-guard`、`:c99-only`、`:axiom-spec`）を持つ `define-lir-picopass` が未定義だった。
2. **`fuse-cfg-rules` 基本ブロック CFG 走査合成器の欠落**（[nanopass_meta_extra.scm](../../../../src/core/nanopass_meta_extra.scm) / [nanopass.scm](../../../../src/core/nanopass.scm) / [015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm)）:
   - `L_mir_ssa` の `%block` リスト（ラベル＋パラメータ＋命令列）を走査・変換する `nanopass-cfg-block-window-fixpoint` / `nanopass-wrap-cfg-rules-input` および `fuse-cfg-rules` 展開器が未実装だった。
3. **Axiom 検証向け規則カタログ API の欠落**（[peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)）:
   - `*nanopass-rules*` はあるが、LIR/ASM 規則をターゲット別・Axiom 仕様付きで列挙・エクスポートして `verify-peephole-rule-w`（W=4/8 網羅等価性・refinement 検査）へ直結する API（`*nanopass-lir-rules*` / `nanopass-export-lir-rules-for-axiom`）が存在しなかった。
4. **手書き走査ループの残存**:
   - [128a_branch_fusion.scm](../../../../src/lir/128a_branch_fusion.scm)（`%lir-fuse-branches-window` は既存 `define-picopass` だが C99 分岐融合は手書き）
   - [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm)（`L_mir_ssa` 基本ブロック向け宣言的代数簡約・冗長移動パスなし）
   - [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm) / [133d2_c99_local_addr_fold.scm](../../../../src/lir/133d2_c99_local_addr_fold.scm)（手書きウィンドウ走査）
   - [143c5_x86_peephole_shift_fold.scm](../../../../src/backends/x86_64/143c5_x86_peephole_shift_fold.scm) L652 の 2 規則（`rule-x86-regmem-self-copy-test` / `rule-x86-regmem-redundant-zext32`）が宣言のみで `fuse-window-rules` パス未合成・未接続
   - [153_backend_aarch64_peephole.scm](../../../../src/backends/aarch64/153_backend_aarch64_peephole.scm)（`aarch64-peephole-pass-once` が約 200 行の手書き `let loop`）
5. **Slim Wasm 予算 ＆ 既定コード生成不変性制約**:
   - `build/proteus-codegen-preview.wasm` は上限 `7,864,320 B`（`7.5 MiB`）。新規コンビネータ基盤はすべて `WASM_COMPILER_BASE_SRCS` 除外対象の [nanopass_meta_extra.scm](../../../../src/core/nanopass_meta_extra.scm)・[nanopass.scm](../../../../src/core/nanopass.scm)・[015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm) に配置し、[wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm) / [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm) へ最小 no-op スタブ 4 本を追加して `7,731,148 B`（上限まで `133,172 B` の余裕）に収めた。また C99 専用規則は厳密にゲートし、Scheme `check_scheme_no_diff = 0 diff` と `*symbol-counter*` 不変性を維持した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）設計書](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [Issue #1297 (Phase O1: 6 大モノリス Pass 分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1301 (Phase O5: 宣言的 Picopass Peephole ＆ Axiom 網羅検証)](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)
- 連携 Issue:
  - [Issue #1346 (Axiom PCO / Peephole 網羅 LRAT 検証接続)](./1346-axiom-pco-compiler-pass-integration-for-o4-o5-and-codegen.md)
  - [Issue #1398 (第3二村射影メタ生成エンジン ＆ ハイブリッド境界固定)](../../1398-true-third-futamura-projection-cogen-meta-generator-and-hybrid-boundary.md)

---

## 3. 脅威モデル・セキュリティ要件・不変条件 / Threat Model & Security Requirements

| ID / 分類 | 脅威・リスク | 必須要件・緩和策 |
| :--- | :--- | :--- |
| **CWE-400** (リソース枯渇 / 無限書き換え) | 振動する書き換え規則（`A -> B`, `B -> A`）や巨大 CFG によるコンパイル停止 | 合成される `fuse-window-rules` / `fuse-cfg-rules` ループに厳格な Fuel 上限（`*nanopass-window-step-limit* = 16384`, `*nanopass-window-fixpoint-limit* = 16`, `*nanopass-cfg-block-limit* = 4096`）を強制し、上限到達時は安全に終了（Fail-Closed / 恒等フォールバック）。 |
| **CWE-20** (DSL 入力検証不備) | 不正な `:target`、未知キーワード、不正な `%block` 構造による未定義展開やクラッシュ | `nanopass-validate-lir-picopass-form`（非中断バリデータ）および Pass 015 展開時に `:target` を `'(lir mir-ssa x86-64 aarch64)` ホワイトリストで検証し、未知キーワード・不正節を構造化診断（`LIR-PICO-001/002/003`）で拒否。不正 CFG ブロック表現は恒等保持。 |
| **CWE-682** (誤最適化 / 健全性違反) | フラグ（`EFLAGS`/`NZCV`）生存中や部分幅レジスタ（`wN` ゼロ拡張 vs `xN`）・`sp`/`xzr`/`wzr`・メモリアイリアシングを無視した誤変換 | 該当する全移行規則に明示的な `:flags-guard` / `:liveness-guard` 事前条件を持たせ、代数／ビット演算／移動規則には `:axiom-spec` を付与して `verify-synthesized-lir-picopass-rules`（Axiom W=4/8 網羅検査）を通過。 |
| **セルフホスト ＆ Slim Wasm 不変条件** | ローカル `set!`・可変長 `+`/`*` 混入、`*symbol-counter*` ドリフト、Scheme 回帰、Wasm 上限超過 | 生成コードは `lint_sexpr` 100% 準拠、マクロ展開前後の `*symbol-counter*` 不変、C99 規則厳密ゲート（`check_scheme_no_diff = 0 diff`）、`build/proteus-codegen-preview.wasm < 7,864,320 B`（`7,731,148 B`）。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [nanopass_meta_extra.scm](../../../../src/core/nanopass_meta_extra.scm)
- [x] [nanopass.scm](../../../../src/core/nanopass.scm)
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm)
- [x] [128a_branch_fusion.scm](../../../../src/lir/128a_branch_fusion.scm)
- [x] [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm)
- [x] [133a_lir_window_dse.scm](../../../../src/lir/133a_lir_window_dse.scm)
- [x] [133d2_c99_local_addr_fold.scm](../../../../src/lir/133d2_c99_local_addr_fold.scm)
- [x] [143c5_x86_peephole_shift_fold.scm](../../../../src/backends/x86_64/143c5_x86_peephole_shift_fold.scm)
- [x] [153_backend_aarch64_peephole.scm](../../../../src/backends/aarch64/153_backend_aarch64_peephole.scm)
- [x] [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)
- [x] [wasm_compiler_stubs.scm](../../../../src/driver/wasm_compiler_stubs.scm) / [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm)
- [x] [sources.mk](../../../../mk/sources.mk) / [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [test_lir_picopass_synthesis.scm](../../../../tests/passes/test_lir_picopass_synthesis.scm)

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1396-engineering-third-futamura-lir-picopass-synthesis`

1. **Step 1: `define-lir-picopass` ＆ LIR/ASM 規則メタデータレジストリ**:
   - `*nanopass-lir-rules*`、`nanopass-register-lir-rule!`、`nanopass-list-lir-rules`、`nanopass-filter-lir-rules-by-target`、`nanopass-lookup-lir-rule`、`nanopass-export-lir-rules-for-axiom` を実装。
   - `nanopass-validate-lir-picopass-form`（非中断バリデータ）と `nanopass-expand-define-lir-picopass` を追加し、`:target` ホワイトリスト検証および `:flags-guard` / `:liveness-guard` / `:c99-only` / `:axiom-spec` 登録を配線。
   - [015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm) とホスト `define-macro` に `define-lir-picopass` を配線。
2. **Step 2: `fuse-cfg-rules` 基本ブロック CFG 走査・合成コンビネータ**:
   - `*nanopass-cfg-block-limit*`（`4096`）付きの `nanopass-cfg-block-window-fixpoint` と `nanopass-wrap-cfg-rules-input` を実装し、`fuse-cfg-rules` 展開器・`nanopass-build-cfg-pass-binding` を追加。
3. **Step 3: 中・下位 5 パスの宣言的規則移行**:
   - Pass `128a`（分岐融合 3 規則）、Pass `132c`（`L_mir_ssa` 代数/移動 6 規則 + `mir-ssa-declarative-peephole`）、Pass `133a`（ウィンドウ DSE 2 規則 + `%lir-window-dse-declarative`）、Pass `133d2`（C99 局所アドレス 2 規則 + `%c99-local-addr-declarative-window` を C99 専用分岐にライブ配線）、Pass `143c5`（x86-64 reg/mem 3 規則 + `%x86-regmem-declarative-window`）、Pass `153`（AArch64 ピープホール 8 規則 + `%aarch64-peephole-window-pass` を `aarch64-peephole-insts` にライブ配線）。全ファイルで `*symbol-counter*` 不変性を保持。
4. **Step 4: Axiom 等価性検証ブリッジ**:
   - `verify-synthesized-lir-picopass-rules` を追加し、`nanopass-export-lir-rules-for-axiom` の出力を `verify-peephole-rule-w`（W=4/8）へ接続。
5. **Step 5: 単体・合成・Axiom・境界検証テストスイート**:
   - [test_lir_picopass_synthesis.scm](../../../../tests/passes/test_lir_picopass_synthesis.scm) を作成し、Groups 1〜6（メタデータ登録・CWE-20・`fuse-cfg-rules`・ウィンドウ合成・CWE-400 ＆ 二分探索トグル・Axiom W=4/8）を検証。
6. **Step 6: 2段階ゼロ Gauche シード昇格 ＆ 3-Stage 不動点・全品質ゲート検証**:
   - 新 DSL 導入に伴う自己ホスティング鶏卵問題をゼロ Gauche の Stage 0.5 シード昇格で解消し、続いて完全ゼロ Gauche の 3-Stage `./bootstrap.sh`（`stage2-modular == stage3-modular`）を完遂。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `define-lir-picopass` / `fuse-cfg-rules` / `fuse-window-rules` により複数の中・下位 LIR/アセンブリ書き換え規則から単一走査パスがコンパイル時に自動合成されること
- [x] 対象中下位 5 パス（`128a` / `132c` / `133a`＆`133d2` / `143c5` / `153`）が宣言的規則定義へ移行され、Scheme コード生成が `check_scheme_no_diff = 0 diff`、AArch64・C99 5-way / Lua 回帰テストが 100% PASS すること
- [x] 合成された全規則が `*nanopass-lir-rules*` メタデータとして列挙・ターゲット別抽出可能であり、Axiom `verify-synthesized-lir-picopass-rules`（`verify-peephole-rule-w` 接続）が 100% PASS すること
- [x] CWE-20（不正 `:target` / キーワード拒否）および CWE-400（振動規則の Fuel 有界終了）が Fail-Closed で機能すること
- [x] `build/proteus-codegen-preview.wasm < 7,864,320 B`（`7,731,148 B`、上限まで `133,172 B` の余裕）、コンパイル時間・Peak RSS 回帰なし（`test_verify_regression` 73/73 PASS）、3-Stage `./bootstrap.sh` 不動点（`stage2 == stage3`）、および Proteus 品質ゲートを全通過すること

---

## 7. 検証結果 / Verification Results
- **ブートストラップ ＆ バイナリ不動点**（完全ゼロ Gauche 3-Stage `./bootstrap.sh`）:
  - Stage 0.5 シード昇格（`./bootstrap.sh --quick --skip-stage0`）→ 6 呼び出しファイル復元 → 本番 3-Stage `./bootstrap.sh`（3m40s）
  - 18 モジュール + `proteus_kernel_stdlib`（`.s` / `.o`）+ 最終 ELF ビット完全一致: `stage2-modular == stage3-modular`
  - `bin/proteus-boot` SHA-256: `251dd4ea80dcf29d9d025f30fc06ec65c4ad9b7c89b1cb6f040eb01b931685bc`（`17,042,856 B`）
  - ライブマニフェスト同期済: `README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`
- **Slim Wasm 予算 ＆ スタブ整合**:
  - `build/proteus-codegen-preview.wasm`: `7,731,148 B`（上限 `7,864,320 B`、`133,172 B` 余裕；4 スタブ追加による差分 `+1,110 B`）
  - `make verify_wasm_stubs_parity`: PASS（compiler stubs 36 / preview stubs 61 / cc stubs 7 / slim pipeline passes 13）
- **単体・合成・形式検証・差分テスト**:
  - `make lint_sexpr`: PASS（840 files balanced）
  - `make verify_module_headers`: PASS（0 errors）
  - `make test_lir_picopass_synthesis`: **23 passed, 0 failed**（Groups 1〜6、`>= 19` 規則登録、`LIR-PICO-001/002/003`、`fuse-cfg-rules`、133a/133d2/143c5/153 合成、CWE-400 収束、`picopass-enabled?` 二分探索、Axiom W=4/8 網羅検証）
  - `make test_peephole_exhaustive`: **24 passed (Total: 24)**
  - `make test_aarch64_parity`: **PASS=20 FAIL=0**（QEMU 実行、peephole 命令数 `18 -> 11`）
  - `make test_c99_lua_idioms`: **20 passed, 0 failed**（Native ELF / Portable C / VM）
  - `make test_backend_4way_diff`（5-Way Oracle）: **27/27 PASS** + 負例自己テスト **5/5 PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff: 0 diff lines across 2 Scheme suites (baseline=483dac3, engine=gosh)`）
  - `make test_verify_regression`: **73 passed, 0 failed**
