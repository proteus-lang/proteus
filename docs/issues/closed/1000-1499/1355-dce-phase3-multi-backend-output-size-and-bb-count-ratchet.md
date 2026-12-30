---
ID: 1355
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] DCE Phase 3g: 全 5 バックエンド出力 DCE 効果ラチェット検証 ＆ サイズ・基本ブロック数・ランタイム構成ベンチマーク基盤 (ID: 1355)

## 1. 概要 / Summary
DCE Phase 1（[Issue #1308](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)）・Phase 2（[Issue #1309](./1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)）および Phase 3a–3f（`#1349`〜`#1354`）による大幅な出力コード削減は、今後のフロントエンド・LIR・ランタイム機能追加によって意図せずリグレッション（不要ヘルパーの巻き込み再膨張や中継ブロック復活）を起こしやすい。

本 Issue では、代表的な 5 題材（`min_add`, `fib10`, `c99_hello`, `discount_rules`, `c99_lib_subset`）について、全バックエンド（`scheme`, `scheme-high`, `scheme-lib`, `c`, `x86_64`, `aarch64`, `wasm`）および Playground プレビュー Wasm（`proteus-codegen-preview.wasm` `#!dce=1`）の以下メトリクスを自動計測・上限ラチェット監視する検証スイート `make test_backend_dce_ratchet` を整備し、CI へ常設化する。
- 生成コードバイト数・行数・削減率
- 残存ランタイムヘルパー数・禁止シンボル不在（例：`(+ 1 1)` での `*scm-mem*` / `scm-init-memory!` / `scm-make-fregs` / `scm-make-flags` / `scm-cc?` / `scm-u8` / `bin_imm_slow` / `bb___scm_cont_` 不在）
- 関数内基本ブロック数・中継ラムダ数

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1308 (バックエンド出力 DCE Phase 1)](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1309 (バックエンド出力 DCE Phase 2)](./1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)
  - [discount_rules.scm](../../../../examples/export/discount_rules.scm)
  - [test_compiler.mk](../../../../mk/test_compiler.mk)
  - [ci.yml](../../../../.github/workflows/ci.yml)
- 連携 Issue:
  - [Issue #1349 (到達不能スローパス除去)](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)
  - [Issue #1350 (LIR CFG 簡約)](./1350-dce-phase3-lir-cfg-simplify-jump-threading-and-block-merging.md)
  - [Issue #1351 (メモリ非使用時の線形メモリ・ヒープ初期化省略)](./1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md)
  - [Issue #1352 (未使用 fregs / flags 除去)](./1352-dce-phase3-unused-fregs-flags-and-live-register-compaction.md)
  - [Issue #1353 (ランタイムヘルパー分岐特化)](./1353-dce-phase3-runtime-helper-specialization-scm-cc-and-return-type-decode.md)
  - [Issue #1354 (Pass 135 不動点反復 DCE)](./1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security, Threat Model & Constraints
- **CWE-22 / CWE-78（作業ディレクトリ隔離・シェルインジェクション防御）**:
  - 隔離作業ディレクトリ `build/tests/test_backend_dce_ratchet/` を使用し、全シェル変数をダブルクオートする。JSON レポートは Python の `json.dump` で生成し、`eval` や未エスケープ文字列展開は一切使用しない。
- **非フレーキー決定論性**:
  - ラチェット閾値はバイト数・行数・基本ブロック数・中継ラムダ数・ヘルパー数・禁止シンボル数といった完全決定論的な構造メトリクスのみとし、実行時間などの変動メトリクスは合否判定に含めない。
- **Fail-Closed 負例検証（`--self-test`）**:
  - 合成的な禁止シンボル混入・BB 数増加・バイトサイズ膨張に対してラチェット判定器が確実に非 0 終了することを常時検証する。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [test_backend_dce_ratchet.sh](../../../../tests/backend/test_backend_dce_ratchet.sh)（新規：5 題材 × 全バックエンドのサイズ・BB 数・禁止シンボルラチェット検証＋JSON レポート＋`--self-test`）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_backend_dce_ratchet` ターゲット追加）
- [x] [ci.yml](../../../../.github/workflows/ci.yml)（`Cross-Backend Parity, Portable C UBSan, AArch64 & 5-Way Differential Gates` ステップへ追加）
- [x] [discount_rules.scm](../../../../examples/export/discount_rules.scm)（テスト題材として参照のみ）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1355-dce-phase3-output-size-bb-ratchet`

1. **`tests/backend/test_backend_dce_ratchet.sh` の実装（隔離先 `build/tests/test_backend_dce_ratchet/`）**:
   - **代表 5 題材**:
     1. `min_add`: `(+ 1 1)`
     2. `fib10`: `(define (fib n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2))))) (fib 10)`
     3. `c99_hello`: C99 TU（`fib` + `main` + 未使用 `static` ヘルパー、`bin/proteus-cc` 経由）
     4. `discount_rules`: [discount_rules.scm](../../../../examples/export/discount_rules.scm)（`define-export` ルート保持確認）
     5. `c99_lib_subset`: `lz4`/`json` イディオムを模した複数関数 C99 ライブラリ（公開関数＋未使用 `static` ヘルパー、`--target=scheme-lib --dce-output` および `--target=c --dce-output`）
   - **対象バックエンド**: `scheme`, `scheme-high`, `scheme-lib`（`c99_lib_subset`）, `c`, `x86_64`, `aarch64`, `wasm`。
   - **計測・JSON 出力・ラチェット判定**:
     - Python `json.dump` で `build/tests/test_backend_dce_ratchet/ratchet_report.json` に `bytes_off`, `bytes_on`, `reduction_pct`, `lines_on`, `helper_count`, `bb_count`, `trampoline_count`, `forbidden_hits` を記録する。
     - `min_add` 禁止シンボル不在チェック:
       - `scheme`: `*scm-mem*`, `scm-init-memory!`, `*scm-tls-base*`, `*scm-hp*`, `scm-make-fregs`, `scm-make-flags`, `scm-cc?`, `scm-u8`, `bin_imm_slow`, `bb___scm_cont_`, `bb__x2e_L_hot_exit_`
       - `c`: `proteus_platform_alloc_heap`, `proteus_gc_collect`, `proteus_gc_state`, `reg_f0`, `cmp_pf`, `bin_imm_slow`
       - `wasm`: サイズ上限＋GC コレクタ関数 0 個
     - `(fixture, backend)` ごとのバイトサイズ上限・基本ブロック数上限を適用する。
     - 意味等価サニティチェック（Scheme は `proteus-vm`、C は GCC `-Werror`、x86-64 はネイティブ ELF 実行、Wasm は `node` 実行可能時）で正解値一致を検証する。
   - **Playground プレビュー Wasm 連動検証**:
     - `node` および [proteus-codegen-preview.wasm](../../../../site/playground-assets/proteus-codegen-preview.wasm)（デフォルトは最新 `build/proteus-codegen-preview.wasm`）が存在する場合、`#!target=<scheme|scheme-high|c|x86-64|aarch64>\n#!dce=1\n(+ 1 1)` のサイズ上限と禁止シンボル不在（`bin_imm_slow`, `*scm-mem*`, `scm-make-fregs`, `scm-cc?`, `scm-u8`, `bb___scm_cont_`）を検証する。
   - **`--self-test` 負例モード**:
     - 合成禁止シンボル混入・合成 BB 数膨張・合成サイズ超過を Python ラチェット判定器へ入力し、非 0 終了を検証する。
2. **Makefile 登録（[test_compiler.mk](../../../../mk/test_compiler.mk)）**:
   - `test_backend_dce_ratchet: bin/proteus-boot bin/proteus-cc bin/proteus-vm tests/backend/test_backend_dce_ratchet.sh` を定義し、通常モードと `--self-test` の両方を実行する。
3. **CI 常設化（[ci.yml](../../../../.github/workflows/ci.yml)）**:
   - `Cross-Backend Parity, Portable C UBSan, AArch64 & 5-Way Differential Gates` ステップ内に `make test_backend_dce_phase1 test_backend_dce_phase2 test_backend_dce_ratchet` を追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `make test_backend_dce_ratchet` が全 5 題材 × 全バックエンドおよび Playground プレビュー Wasm（`#!dce=1`）でサイズ・BB 数・禁止シンボル上限チェックと意味等価チェックを 100% PASS すること
- [x] `bash tests/backend/test_backend_dce_ratchet.sh --self-test` が意図的な禁止シンボル混入・BB 数膨張・サイズ超過を確実に検出（FAIL 判定）すること
- [x] `build/tests/test_backend_dce_ratchet/ratchet_report.json` に全計測結果が決定論的 JSON で出力されること
- [x] [ci.yml](../../../../.github/workflows/ci.yml) に常設化され、`make verify_zero_gauche`、`make lint_sexpr`、`make verify_md_links` がすべて PASS すること

---

## 7. 検証結果サマリー / Verification Summary (2026-12-30)
- **代表 5 題材 × 全バックエンド実測 (`--no-dce-output` → `--dce-output`)**:
  - `min_add`: `scheme` `13,014→1,492 B (-88.5%, bb=0)`, `scheme-high` `4,071→1,463 B (-64.1%, bb=0)`, `c` `44,684→5,727 B (-87.2%, bb=0)`, `x86_64` `129,721→29,123 B (-77.5%, bb=119)`, `aarch64` `19,603→1,814 B (-90.7%, bb=0)`, `wasm` `3,294→1,875 B (-43.1%, pages 32→5, funcs 59→54)`
  - `fib10`: `scheme` `18,754→10,824 B (-42.3%, bb=19)`, `scheme-high` `11,825→9,607 B (-18.8%, bb=19)`, `c` `48,489→14,886 B (-69.3%, bb=10)`, `x86_64` `132,779→36,761 B (-72.3%, bb=128)`, `aarch64` `23,593→7,647 B (-67.6%, bb=4)`, `wasm` `4,025→2,593 B (-35.6%, pages 32→5, funcs 60→55)`
  - `c99_hello`: `scheme` `51,189→17,075 B (-66.6%)`, `scheme-high` `51,280→17,166 B (-66.5%)`, `c` `43,055→6,673 B (-84.5%)`, `x86_64` `1,425→1,144 B (-19.7%)`
  - `discount_rules`: `scheme` `29,509→24,261 B (-17.8%)`, `scheme-high` `29,603→24,355 B (-17.7%)`, `c` `56,673→23,704 B (-58.2%)`, `x86_64` `108,178→106,932 B (-1.2%)`, `aarch64` `27,647→26,267 B (-5.0%)`, `wasm` `5,710→5,627 B (-1.5%)`
  - `c99_lib_subset`: `scheme-lib` `26,559→12,976 B (-51.1%, dead static helper 除去)`, `c (-shared)` `43,693→6,912 B (-84.2%)`
  - **Playground プレビュー Wasm (`build/proteus-codegen-preview.wasm`, `#!dce=1`)**: `scheme` `13,870→1,543 B (-88.9%)`, `scheme-high` `5,734→1,485 B (-74.1%)`, `c` `45,299→5,798 B (-87.2%)`, `x86-64` `126,912→29,140 B (-77.0%)`, `aarch64` `17,553→1,829 B (-89.6%)`（禁止シンボル全 0 件）
- **ゲート検証**:
  - `make test_backend_dce_ratchet`: **24/24 matrix + 5/5 preview + 13/13 semantic + 5/5 `--self-test` PASS**
  - `build/tests/test_backend_dce_ratchet/ratchet_report.json`: 決定論的 JSON 生成・スキーマ検証 PASS
  - `ci.yml` YAML 検証 / `verify_zero_gauche` / `lint_sexpr` (750 files) / `verify_md_links` (130 files, 0 errors): **PASS**
  - （コンパイラ／ランタイムソース未変更のため `./bootstrap.sh` 再実行は不要）
