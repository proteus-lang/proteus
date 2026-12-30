---
ID: 1413
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [FEAT/ENH] pre-commit・CI 検証スクリプト群（scripts/*.py 残り 7 本）の純粋 Scheme / AOT 化による scripts/ 脱 Python 化 (ID: 1413)

## 1. 概要 / Summary
実コード監査による `scripts/*.py` 残り 7 本（合計 2,140 行、`scripts/gen_stdlib_bundle.py` は [Issue #1412](./1412-port-gen-stdlib-bundle-to-pure-scheme-aot.md) で分離）の棚卸し結果は以下の通り：

| スクリプト | 行数 | 主な Python 依存 | 呼び出し元 | Scheme 置換基盤 |
| :--- | ---: | :--- | :--- | :--- |
| `verify_markdown_links.py` (→ [`verify_markdown_links.scm`](../../../../scripts/verify_markdown_links.scm)) | 276 | `re`, `os`, `pathlib`, `subprocess` | `pre-commit`, `ci.yml`, `mk/test_compiler.mk` | `verify_r7rs_traceability_core.scm` の CWE-59 走査＋`(proteus process)` `process-capture` |
| `verify_public_claims.py` (→ [`verify_public_claims.scm`](../../../../scripts/verify_public_claims.scm)) | 328 | `hashlib`, `json`, `re`, `subprocess` | `pre-commit`, `ci.yml`, `pages.yml`, `mk/test_compiler.mk` | 共通 SHA-256 + `lib/core/json.scm` + `process-capture` |
| `gen_playground_r7rs_samples.py` (→ [`gen_playground_r7rs_samples.scm`](../../../../scripts/gen_playground_r7rs_samples.scm)) | 272 | `hashlib`, `json`, `re`, `pathlib` | `build_playground_assets.sh`, `verify_pages_site.py` | 共通 SHA-256 + `lib/core/json.scm` + $O(N)$ S 式走査 |
| `verify_pages_site.py` (→ [`verify_pages_site.scm`](../../../../scripts/verify_pages_site.scm)) | 442 | `html.parser`, `hashlib`, `json`, `re` | `pre-commit`, `ci.yml`, `pages.yml`, `test_playground_site_e2e.sh` | 状態機械 HTML/CSP/CSS/JS スキャナ + 共通 SHA-256 + `lib/core/json.scm` |
| `verify_wasm_stubs_parity.py` (→ [`verify_wasm_stubs_parity.scm`](../../../../scripts/verify_wasm_stubs_parity.scm)) | 95 | `pathlib`, `re` | `pre-commit`, `ci.yml`, `mk/test_compiler.mk`, `mk/test_suites.mk` | $O(N)$ シグネチャ／パス名走査 |
| `verify_backend_opcode_conformance.py` (→ [`verify_backend_opcode_conformance.scm`](../../../../scripts/verify_backend_opcode_conformance.scm)) | 353 | `re`, `glob`, `pathlib` | `mk/test_compiler.mk` (`--self-test` 6/6) | $O(N)$ コメント除去・`lir_op_meta.scm` 1:1 バイジェクション検証 |
| `verify_symtab_collisions.py` (→ [`verify_symtab_collisions.scm`](../../../../scripts/verify_symtab_collisions.scm)) | 374 | `struct`, `os`, `tempfile` | `ci.yml`, `mk/test_compiler.mk`, `test_symbol_hash_collision.sh` | 純粋 bytevector ELF64（`ET_EXEC` / `ET_REL`）パーサ + 47-bit 正規ハッシュ |

**CI 上の重要発見（`.github/workflows/pages.yml`）**: `pages.yml` は `bin/proteus-boot` を含むリポジトリをチェックアウトするだけで、`bin/proteus` のビルドや `gosh` / `gcc` のインストールを行わない。したがって `build/verify_pages_site` および `build/verify_public_claims` は **`bin/proteus-boot` 単体**（内蔵 `--as` / `--ld` 対応を含む）からビルドできることを必須要件とする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [Issue #1412](./1412-port-gen-stdlib-bundle-to-pure-scheme-aot.md)（`gen_stdlib_bundle.py` 先行 Scheme 化）
  - [Issue #1411](./1411-ci-test-verify-module-headers-gosh-string-to-utf8-unbound.md)（`cond-expand (gauche ...)` パターン）
  - [scripts/verify_r7rs_traceability_core.scm](../../../../scripts/verify_r7rs_traceability_core.scm)
  - [lib/core/json.scm](../../../../lib/core/json.scm)
  - [src/vm/ubc_cache.scm](../../../../src/vm/ubc_cache.scm)（FIPS 180-4 SHA-256 参照実装）
  - [lib/proteus/process.sld](../../../../lib/proteus/process.sld)

---

## 3. 脅威モデル ＆ セキュリティ不変条件 / Threat Model & Security Invariants

| 脅威 / CWE | リスク | 対策 / 不変条件 |
| :--- | :--- | :--- |
| **CWE-22 / CWE-59** (Path Traversal / Symlink Escape) | リポジトリ外・サイト外ファイルの読取／検証回避 | リポジトリルート内封じ込め、NUL/`..`/絶対パス拒否、シンボリックリンク安全走査上限（`64`）、`MD-CWE-22` / `MD-LINK-001` / `MD-ABS-001` 完全パリティ |
| **CWE-78** (Command Injection) | `git` 呼出等のシェル連結 | `sh -c` ゼロ。`git diff --cached --name-status` や `git rev-parse --short HEAD` は引数リスト形式 `(process-capture (list "git" ...))` のみ使用 |
| **CWE-79 / CSP** (Pages 静的セキュリティ) | 移植時の検査緩和による XSS/CSP 漏れ | `tests/backend/test_playground_site_e2e.sh` Group 2 の全 14 負例（`unsafe-eval`, `unsafe-inline`, `worker-src`, `innerHTML`, CWE-22, `iframe sandbox`, SHA-256 不一致）を規約緩和ゼロで 100% 通過 |
| **CWE-400 / CWE-1333** (有界 I/O・ゼロ ReDoS) | 巨大ファイル／悪意ある ELF セクション／バックトラック遅延 | ファイル読取上限 `64 MiB`、有界 ELF セクション／C 文字列パース、正規表現ゼロの $O(N)$ 状態機械スキャナ |
| **Fail-Closed 自己テスト** | 検証器自体の退行見逃し | `verify_backend_opcode_conformance --self-test`（6/6）、`verify_symtab_collisions --self-test`、`test_verify_md_links`（7/7）を完全移植 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] `scripts/verify_markdown_links.py`（撤去済 → `scripts/verify_markdown_links.scm`）
- [x] `scripts/verify_public_claims.py`（撤去済 → `scripts/verify_public_claims.scm`）
- [x] `scripts/verify_pages_site.py`（撤去済 → `scripts/verify_pages_site.scm`）
- [x] `scripts/verify_wasm_stubs_parity.py`（撤去済 → `scripts/verify_wasm_stubs_parity.scm`）
- [x] `scripts/verify_backend_opcode_conformance.py`（撤去済 → `scripts/verify_backend_opcode_conformance.scm`）
- [x] `scripts/verify_symtab_collisions.py`（撤去済 → `scripts/verify_symtab_collisions.scm`）
- [x] `scripts/gen_playground_r7rs_samples.py`（撤去済 → `scripts/gen_playground_r7rs_samples.scm`）
- [x] `tests/compiler/test_verify_markdown_links.py`（撤去済 → `tests/compiler/test_verify_markdown_links.scm`）
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [tests/compiler/test_symbol_hash_collision.sh](../../../../tests/compiler/test_symbol_hash_collision.sh)
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)
- [x] [.githooks/pre-commit](../../../../.githooks/pre-commit)
- [x] [.github/workflows/ci.yml](../../../../.github/workflows/ci.yml)
- [x] [.github/workflows/pages.yml](../../../../.github/workflows/pages.yml)
- [x] [Makefile](../../../../Makefile)
- [x] [mk/build.mk](../../../../mk/build.mk)
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [mk/test_suites.mk](../../../../mk/test_suites.mk)
- 新規作成予定: 共通ヘルパ `scripts/verify_sha256_core.scm`、各ツールの `scripts/<tool>_core.scm` + `scripts/<tool>.scm`（計 7 ペア）、および `tests/compiler/test_verify_markdown_links.scm`

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1413-port-remaining-verify-and-gen-python-scripts-to-scheme-aot`

### Phase 0: 共通純粋 Scheme ヘルパ整備
- `src/vm/ubc_cache.scm` の FIPS 180-4 SHA-256 実装を参考に、Layer-0 AOT 互換（`lint_sexpr` 準拠＋`(cond-expand (gauche ...) (else))`）の `scripts/verify_sha256_core.scm` を抽出し、`verify_public_claims` / `verify_pages_site` / `gen_playground_r7rs_samples` の SSOT とする。

### Phase 1: `pre-commit` ＆ Pages 必須 4 本
1. `verify_markdown_links`: `--check` / `--staged-closed`、コードフェンス／インラインコードスキップ、`MD-CWE-22` / `MD-LINK-001` / `MD-ABS-001` を移植し、`build/verify_markdown_links` と `tests/compiler/test_verify_markdown_links.scm`（7/7）を整備する。
2. `verify_public_claims`: `--check` / `--sync` を `verify_sha256_core.scm` + `lib/core/json.scm` + `(proteus process)` で移植し、`build/verify_public_claims` を生成する。
3. `gen_playground_r7rs_samples`: `--write` / `--check` / `--out-dir` を移植し、`build/gen_playground_r7rs_samples` を生成して `scripts/build_playground_assets.sh` を切替える。
4. `verify_pages_site`: 状態機械 HTML/CSP/CSS/JS/manifest 検証器（`gen_playground_r7rs_samples_core.scm`, `verify_sha256_core.scm`, `lib/core/json.scm` 連携）を `build/verify_pages_site` として移植し、`tests/backend/test_playground_site_e2e.sh` Group 2 の全 14 負例を規約緩和ゼロで通過させる。
5. `.githooks/pre-commit` Section 2 を AOT Scheme バイナリ並列実行へ切替える。

### Phase 2: コンパイラ／ELF 静的検証 3 本
1. `verify_wasm_stubs_parity`（95L）: スタブシグネチャ（31/54/7）およびスリムパイプライン 13 パス検証を `build/verify_wasm_stubs_parity` へ移植する。
2. `verify_backend_opcode_conformance`（353L）: SSOT オペコード片道ラチェット＋`lir_op_meta.scm` 1:1 バイジェクション＋`--self-test`（6/6）を `build/verify_backend_opcode_conformance` へ移植する。
3. `verify_symtab_collisions`（374L）: 純粋 bytevector ELF64（`ET_EXEC` / `ET_REL`）セクション・シンボルテーブル解析＋47-bit 正規ハッシュ検査＋`--allow-missing`＋合成 ELF64 による `--self-test` を `build/verify_symtab_collisions` へ移植し、`tests/compiler/test_symbol_hash_collision.sh` を切替える。

### Phase 3: CI / Pages 移行・旧 `.py` 撤去・総合検証
1. `Makefile` / `mk/build.mk` / `mk/test_compiler.mk` / `mk/test_suites.mk` / `.github/workflows/ci.yml` / `.github/workflows/pages.yml` を更新する（`pages.yml` は `bin/proteus-boot` 単体から `build/verify_pages_site` と `build/verify_public_claims` をビルド可能にし、`paths:` フィルタも同期する）。
2. 移行完了した `scripts/*.py` 7 本と `tests/compiler/test_verify_markdown_links.py` を撤去し、全追加 `.scm` ファイルを `lint_sexpr` 対象へ登録する。
3. 検証実行：
   - `make test_verify_md_links verify_md_links verify_public_claims verify_wasm_stubs_parity test_backend_opcode_conformance verify_symtab_collisions test_symbol_hash_collision test_playground_site_e2e`
   - `bash .githooks/pre-commit`（`.githooks/pre-commit` 内の `python3` 呼出 0 件を確認）
   - `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）および `make test_verify_regression`（73/73）

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 対象 7 本の `scripts/*.py` および `tests/compiler/test_verify_markdown_links.py` が純粋 Scheme / AOT バイナリへ移行・撤去され、[Issue #1412](./1412-port-gen-stdlib-bundle-to-pure-scheme-aot.md) と合わせて `scripts/*.py` が **0 件** になること
- [x] `bash .githooks/pre-commit` が `python3` を一切呼ばずに 100% PASS すること
- [x] 全負例・自己テスト（`test_verify_md_links` 10/10、`test_playground_site_e2e` Group 2 の 14 負例、`verify_backend_opcode_conformance --self-test` 6/6、`verify_symtab_collisions --self-test` 4/4 ＆ `test_symbol_hash_collision` 13/13）が 100% PASS すること
- [x] `.github/workflows/pages.yml` 相当検証（`bin/proteus-boot` のみ、`gosh` / `gcc` / `python3` なし）で `verify_pages_site` および `verify_public_claims --check` が PASS すること（`PATH=/nonexistent` で全 7 AOT ツール検証済）
- [x] `make verify_zero_gauche`、`make lint_sexpr`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、および `make test_verify_regression`（73/73）がすべて PASS すること

---

## 7. 実装結果・検証エビデンス
- **新規純粋 Scheme / AOT 実装**（`scripts/*.py` 0 件、`.githooks/pre-commit` の `python3` 呼出 0 件）:
  - 共通 SHA-256: `scripts/verify_sha256_core.scm`（ストリーミング $O(1)$ メモリ FIPS 180-4）
  - 7 ペア AOT ツール: `build/verify_markdown_links`, `build/gen_playground_r7rs_samples`, `build/verify_public_claims`, `build/verify_pages_site`, `build/verify_wasm_stubs_parity`, `build/verify_backend_opcode_conformance`, `build/verify_symtab_collisions`
  - ユニットテスト: `tests/compiler/test_verify_markdown_links.scm`（10/10 PASS）
  - ゼロ `PATH` 改善: `verify_markdown_links_core.scm` / `verify_pages_site_core.scm` の cwd 取得を `pwd` サブプロセスから `(srfi 170)` の `(current-directory)`（`getcwd` syscall）へ切替え。
- **検証結果**:
  - `PATH=/nonexistent` での全 7 AOT ツール実行: **全 PASS**（`verify_markdown_links` 128 files / 0 errors、`verify_pages_site` 3 HTML / 5 JS / 11 assets、`verify_public_claims` PASS、`gen_playground_r7rs_samples` 0-byte diff、`verify_wasm_stubs_parity` 31/54/7/13、`verify_backend_opcode_conformance --self-test` 6/6、`verify_symtab_collisions --self-test` 4/4）
  - `gen_playground_r7rs_samples`: JSON・`r7rs_aot_sample.scm`（`15,338 B`）・`r7rs_full_sample.scm`（`68,967 B`）が旧 Python 実装と **0-byte diff**
  - `verify_pages_site` Group 2 負例テスト: **14/14 rejected**（CSP/XSS/`iframe sandbox`/CWE-22/SHA-256 規約緩和ゼロ）
  - `test_verify_md_links`: **10/10 PASS**（`bin/proteus` + `gosh` + AOT `--help`）
  - `test_backend_opcode_conformance`: **11/11 + 172/172 bijection + 6/6 self-test PASS**
  - `test_symbol_hash_collision`: **13/13 PASS**（15 `stage3_*.o`, `bin/proteus`, `bin/proteus-cc`, `bin/proteus-vm`, `bin/proteus-cng`, `proteus_stdlib_gc.o`, `symhash_c_pairs.o` 全衝突 0）
  - `test_playground_site_e2e`: **4/4 groups PASS**
  - `test_quality_gates_parallel`: **54/54 PASS**
  - `test_verify_regression`: **73/73 PASS**
  - `bash .githooks/pre-commit`: **PASS**（`lint_sexpr` 784 files, Zero Gauche, Markdown links 128 files 0 errors）
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff lines**, baseline=`e69fc4d`）
  - `.github/workflows/ci.yml` / `.github/workflows/pages.yml`: YAML 構文 **PASS**
