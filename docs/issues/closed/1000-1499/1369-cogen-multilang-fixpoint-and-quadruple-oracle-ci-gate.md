---
ID: 1369
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Direct Cogen 自己再生固定点（make test_cogen_fixpoint）＆ 四重差分オラクルの多言語拡張（Scheme＋第 2 言語）および CI 必須ゲート化 (ID: 1369)

## 1. 概要 / Summary
現在、[mk/test_compiler.mk](../../../../mk/test_compiler.mk) には `test_case_c_offline_futamura_cogen`（[test_case_c_offline_futamura_cogen.scm](../../../../tests/workbench/test_case_c_offline_futamura_cogen.scm)）および `test_quadruple_futamura_oracle`（[test_quadruple_futamura_oracle.scm](../../../../tests/workbench/test_quadruple_futamura_oracle.scm)）が存在するものの、以下の課題が残っている。

1. **CI 未編入・検証範囲の限定性**: [ci.yml](../../../../.github/workflows/ci.yml) では `test_workbench_cogen` のみ実行されており、Scheme 自己再生サイクルや四重差分オラクル（`Now` / `Case-A` / `Case-B` / `Case-C`）が CI の必須ゲートになっていない。またテスト入力も単一式の検証や 11 ケース程度に留まっている。
2. **第 2 言語での汎用性未実証**: Direct Cogen が Scheme 専用に過適合しておらず、別構文・別意味論の言語（例：ループ・関数・配列・ローカル変数を持つ C99 サブセットまたはミニ Python サブセット）でも同一の二村射影・自己再生・四重差分オラクルが完走することの継続的実証ゲートがない。

本 Issue では、Scheme（拡張ベンチマーク群＋セルフホスト固定点）と第 2 言語の双方をカバーする **`make test_cogen_fixpoint`** を整備し、CI 必須ゲートとして常設化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-21 ステージ多相メタコンパイラ ＆ 二村射影アーキテクチャ](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [test_case_c_offline_futamura_cogen.scm](../../../../tests/workbench/test_case_c_offline_futamura_cogen.scm)
  - [test_quadruple_futamura_oracle.scm](../../../../tests/workbench/test_quadruple_futamura_oracle.scm)
  - [ci.yml](../../../../.github/workflows/ci.yml)
- 連携 Issue:
  - [Issue #1362 (Stream / CPS 直結パース＆降格)](./1362-cogen-stream-cps-zero-ast-peg-to-lir-lowering.md)
  - [Issue #1363 (PSDS フィールド粒度 BTA)](./1363-cogen-psds-field-level-bta-and-fast-opt-compile-tiers.md)
  - [Issue #1366 (生成 <dsl>c マルチバックエンド輸出工場対応)](./1366-cogen-generated-dslc-multi-backend-export-and-dsl-examples.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [test_quadruple_futamura_oracle.scm](../../../../tests/workbench/test_quadruple_futamura_oracle.scm)
- [x] [test_case_c_offline_futamura_cogen.scm](../../../../tests/workbench/test_case_c_offline_futamura_cogen.scm)
- [x] [scheme_interp.scm](../../../../src/workbench/scheme_interp.scm)（ビット演算プリミティブ追加：`bitwise-and`/`bitwise-ior`/`bitwise-xor`/`bitwise-not`/`arithmetic-shift`）
- [x] [test_cogen_fixpoint.sh](../../../../tests/workbench/test_cogen_fixpoint.sh)（新規：ゼロ Gauche 統合固定点ゲート）
- [x] [test_cogen_second_lang_fixpoint.sh](../../../../tests/workbench/test_cogen_second_lang_fixpoint.sh)（新規：第 2 言語［Mini-C 風命令型サブセット］固定点テスト）
- [x] `tests/fixtures/cogen_minic/`（新規：`minic.peg`, `minic_interp.scm`, テストプログラム 6 本）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [Makefile](../../../../Makefile)
- [x] [ci.yml](../../../../.github/workflows/ci.yml)

---

## 4. 設計・運用制約 / Operational & Security Constraints
- **隔離作業ディレクトリ規約（`#1314`）**: すべての生成物・一時ファイルは `build/tests/test_cogen_fixpoint/` 配下に隔離し、リポジトリルートや `/tmp` に残留させない（並列 `make -j` 安全）。
- **ゼロ Gauche 依存**: CI 必須ゲート `test_cogen_fixpoint` は `bin/proteus` / `bin/proteus-boot` / `bin/proteus-vm` / `bin/proteus-cogen` のみで完結し、`gosh` を一切呼び出さない（`make verify_zero_gauche` 遵守）。
- **CI 実行時間予算・Workflow Lint 準拠**: `test_cogen_fixpoint` 単体で 60 秒以内を目標とし、[ci.yml](../../../../.github/workflows/ci.yml) 変更時は `make test_lint_dockerfile`（YAML 構文・`timeout-minutes` 必須等）を必ず PASS させる。
- **CWE-22 / CWE-78 安全**: シェルハーネスはクォート徹底・安全パス検証・`set -euo pipefail` で記述する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1369-cogen-multilang-fixpoint-ci-gate`

1. **Phase 1: Scheme 四重差分オラクル拡充（11 → 16 ケース以上）**
   - [test_quadruple_futamura_oracle.scm](../../../../tests/workbench/test_quadruple_futamura_oracle.scm) を現行 11 ケース（`1.1`〜`1.11`）から **16 ケース以上** へ拡充する（高階関数・クロージャ捕獲、多引数再帰、負数・ゼロ・除算／剰余境界値、多段ネスト条件分岐、論理／ビット演算、静的/動的混在 `stage-now`/`stage-later` 複合式）。
   - `Now` / `Case-A` / `Case-B` / `Case-C` の 4 系統完全一致に加え、手書き AOT コンパイラ出力（`bin/proteus-boot`）との結果完全一致チェックを追加する。
2. **Phase 2: 自己再生固定点テスト拡充**
   - [test_case_c_offline_futamura_cogen.scm](../../../../tests/workbench/test_case_c_offline_futamura_cogen.scm) および [test_compiler.mk](../../../../mk/test_compiler.mk) の自己再生ステップを拡充し、複数ゲストプログラム（算術・分岐・let 束縛・再帰・境界値）で Direct Cogen 自己再生生成物による実行一致および 2 回連続コンパイルでの決定論的バイナリ（SHA-256）完全一致を検証する。
3. **Phase 3: 第 2 言語（Mini-C 風命令型サブセット）固定点ハーネス作成**
   - `tests/workbench/test_cogen_second_lang_fixpoint.sh` および `tests/fixtures/cogen_minic/`（ローカル変数束縛・条件分岐 `if/else`・有界ループ／関数呼出・整数配列アクセスを備えた `.peg`＋ステージ多相評価器）を新規作成する。
   - `build/tests/test_cogen_fixpoint/` 隔離下で以下を検証する：
     1. `proteus-cogen` によるスタンドアロン `<lang>c` 生成
     2. 複数ゲストプログラム（ループ集計・条件分岐・関数・配列総和など 5 ケース以上）の `<lang>c` → ネイティブ ELF コンパイル＆実行
     3. `Now` インタプリタ参照評価との出力 100% 一致
     4. 同一入力 2 パス生成（`<lang>c` 2 回再コンパイル）での決定論的 SHA-256 ビット完全一致（固定点再現性）
4. **Phase 4: `make test_cogen_fixpoint` 統合 ＆ CI 必須ゲート化**
   - [test_compiler.mk](../../../../mk/test_compiler.mk) に統合ターゲット `test_cogen_fixpoint`（`test_quadruple_futamura_oracle` + `test_case_c_offline_futamura_cogen` + `test_cogen_second_lang_fixpoint.sh`）を定義し、[Makefile](../../../../Makefile) の `.PHONY` へ登録する。
   - [ci.yml](../../../../.github/workflows/ci.yml) の検証ステップへ `make test_cogen_fixpoint` を必須ゲートとして編入する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_cogen_fixpoint` で Scheme 四重差分オラクル（16 ケース以上＋手書き AOT 出力一致）＋自己再生固定点（決定論的 SHA-256 一致含む）が 100% PASS すること
- [x] 第 2 言語（ループ・分岐・関数・配列付き Mini-C サブセット）で Direct Cogen による `<lang>c` 生成・5 ケース以上のゲスト実行・`Now` 評価一致・2 パス決定論的 SHA-256 一致が 100% PASS すること
- [x] すべての生成物が `build/tests/test_cogen_fixpoint/` に隔離され、`make test_cogen_fixpoint` が [ci.yml](../../../../.github/workflows/ci.yml) の必須ゲートとして登録され、ゼロ Gauche 依存かつ実行時間予算（60 秒以内目安）で完了すること
- [x] `make test_lint_dockerfile`、`make test_workbench_cogen`、`make verify_zero_gauche`、`make lint_sexpr`、`make verify_md_links`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`make test_verify_regression`、`bash .githooks/pre-commit` がすべて PASS すること（コンパイラソース変更時のみ `./bootstrap.sh` を実行）

---

## 7. 実装結果 / Verification Summary
- **Scheme 四重差分オラクル拡充**: `test_quadruple_futamura_oracle.scm` を 11 → **19 ケース**（`1.1`〜`1.19`: 高階クロージャ捕獲 `make-adder`、高階関数引数 `apply-twice`、多引数再帰 `gcd(48, 18)`、負数 `quotient`/`remainder`/`modulo` 境界、ゼロ消去・負数減算、多段ネスト分岐・論理演算、ビット演算／シフト、`stage-now`/`stage-later` 複合式）へ拡充。`194/194 PASS`（ゼロ Gauche `bin/proteus-vm` および `RUN_SCHEME` 双方）。
  - 副次的発見: `stage-poly-lower` は `lambda` 境界で束縛された変数キャプチャ（`make-adder`）は正常に展開するが、`let` 境界で束縛された変数を返す `lambda` キャプチャは `unbound-variable` と報告する。
- **Native AOT 出力一致**: `bin/proteus-boot --target=elf` による 6 表現（`1.12`/`1.13`/`1.14`/`1.16`/`1.17`/`1.18`）のネイティブ実行結果が四重オラクルと 100% 一致。
- **Scheme 自己再生固定点**: `scheme_c_1` / `scheme_c_2` が 2 パス決定論的 ELF64 SHA-256 完全一致（`21d5512119196bc4485580af050771793e59931034c5fdc3f777c1fde0efa144`）。6 ゲストプログラムすべてで 2 パス ELF64 SHA-256 完全一致かつ `scheme_c == --target=eval == AOT` を達成。`test_case_c_offline_futamura_cogen`: `58/58 PASS`（`build/tests/test_case_c_offline_futamura_cogen/` に隔離）。
- **第 2 言語（Mini-C サブセット）固定点**: `tests/fixtures/cogen_minic/`（`minic.peg`, `minic_interp.scm`, 6 プログラム）と `tests/workbench/test_cogen_second_lang_fixpoint.sh` を新設。`minic_c_1` / `minic_c_2` が 2 パス ELF64 SHA-256 完全一致（`e5b1facb6758b89057ae9645871dc22959cbd00fb77ebc8cb2cc8f085e725c35`）。6 プログラム・計 20 動的引数ベクトルで Tower Collapse、`Now == ELF64`、2 パスゲスト ELF SHA-256 一致、直接 infix Stream-CPS 決定性、CWE-22 パストラバーサル拒否をすべて PASS。
- **CI 必須ゲート編入**: `Makefile`（`.PHONY`）・`mk/test_compiler.mk`（`test_cogen_fixpoint`, `lint_sexpr`, `verify_zero_gauche`）・`.github/workflows/ci.yml`（`zero-gauche-static-bootstrap-and-core` ジョブ、`USE_GOSH=0 make test_cogen_fixpoint`）へ統合。
- **実行時間・品質ゲート**:
  - `USE_GOSH=0 make test_cogen_fixpoint`: **PASS（13,304 ms / 予算 60 s）**、全生成物を `build/tests/test_cogen_fixpoint/` に隔離。
  - `make test_lint_dockerfile`: **11/11 PASS**
  - `make verify_zero_gauche`: **PASS**
  - `make lint_sexpr`: **827 files PASS**
  - `make test_quadruple_futamura_oracle`: **194/194 PASS**
  - `make test_case_c_offline_futamura_cogen`: **58/58 PASS**
  - `make test_workbench_cogen`: **PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**
  - `make test_verify_regression`: **73/73 PASS**
  - `./bootstrap.sh`: コンパイラ本体 `PASSES` / `build_manifest.sexp` の変更なし（`scheme_interp.scm` はワークベンチ評価器のみ）のため規約に従いスキップ。
