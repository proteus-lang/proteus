---
ID: 1290
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-27
---

# [FEAT/ENH] C 由来外部 .sld ライブラリ量産パイプライン（Route 1）パイロット実証＆供給網・カーネル境界ガバナンスゲート (ID: 1290)

## 1. 概要 / Summary
`--target=scheme-lib`（[Issue #1289](./1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)）を用いて純粋な C99 ライブラリ資産をコンパイラカーネル外の外部 R7RS-small `.sld` ライブラリへ再現可能・決定論的に変換する **Route 1 量産パイプライン（ライブラリファクトリ）** を構築し、OS 非依存の純粋 C ライブラリ 3 本でパイロット実証する。

1. **パイロット対象 3 ライブラリ（`(proteus contrib <name>)` 統一規約）**:
   - **`(proteus contrib sha256)` → `lib/proteus/contrib/sha256.sld`**: FIPS 180-4 SHA-256 ＆ IEEE 802.3 CRC32（暗号／チェックサム系・MIT）。
   - **`(proteus contrib lz4)` → `lib/proteus/contrib/lz4.sld`**: LZ4 ブロック圧縮・伸長コーデック（軽量圧縮系・BSD-2-Clause）。
   - **`(proteus contrib json)` → `lib/proteus/contrib/json.sld`**: RFC 8259 厳格 JSON 検証・`struct JsonStats`・キー検索（パーサ系・MIT）。
   - [010_library.scm](../../../../src/frontends/scheme/010_library.scm) の `library-name->sld-path`（`lib/proteus/contrib/<name>.sld`）自動探索および後続 [Issue #1292](../../1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md) の `(proteus contrib <name>)` 規約と完全整合する。
2. **供給網・再現性ガバナンス（オフライン完結）**:
   - 宣言的 TSV マニフェスト `third_party/c_libs/manifest.tsv` で上流識別子・バージョン・`source_kind`（`vendored` | `tarball`）・URL／相対パス・固定 SHA-256・SPDX ライセンス・許可 `cflags`・エクスポート一覧・`mem_bytes` を一元管理する。
   - 既存の [third_party_cache.sh](../../../../scripts/third_party_cache.sh) を再利用・拡張し、`vendored` と `tarball` の双方で固定 SHA-256 検証（CWE-494/354）・パス検証（CWE-22）・`PROTEUS_OFFLINE=1` オフライン完結ビルドを保証する。
3. **変換前安全性ゲート・決定論性・7 処理系差動オラクル**:
   - 変換前に `bin/proteus-cc --sanitize-bounds --linker=host` で各ライブラリの上流 C テストベクタを実行し、Shadow Memory 境界・NULL 違反 0 件を確認する。
   - 2 回連続生成した `.sld` の SHA-256 完全一致（タイムスタンプ・絶対パス非混入）および `--check-fresh` によるドリフト検出を強制する。
   - GCC ネイティブ実行結果と、3 ライブラリを同時 `import` した生成 `.sld` の実行結果を **全 7 処理系**（`proteus-vm`, `proteus-cng` cold+warm `.ucng`, `proteus-boot` AOT ELF, `gosh -r7`, `guile --r7rs`, `chibi-scheme`）で比較し、出力完全一致およびマルチインスタンス隔離・境界エラー契約を検証する。
4. **カーネル境界・トレーサビリティ・ブートストラップ不変性（Wasm `+0 B`）**:
   - 生成 `.sld` 先頭に `;;; Traceability: docs/ref_r7rs_compliance.md`（[verify_r7rs_traceability_core.scm](../../../../scripts/verify_r7rs_traceability_core.scm) 要件）と来歴コメント（タイムスタンプ・絶対パスゼロ）を自動付与する。
   - 7 処理系差動オラクルで検出した [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm) の AOT 初期化順バグ（裸の `(scm-init-memory!)` → `(define _scm-init-done (scm-init-memory!))`）を 1 行修正し、`proteus-boot` 含む全 7 処理系で完全一致を達成した（`180d` は Wasm 非混入のため `site/playground-assets/` `+0 B` 維持）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.6 Scheme バックエンド）
  - [DSN-33-42 LIR 実行可能形式意味論・参照 VM ＆ 翻訳検証設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提 Issue（完了済み）:
  - [Issue #1289 (Phase S1.5: --target=scheme-lib 外部 .sld 出力・隔離アリーナ・イディオマティックファサード)](./1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
  - [Issue #1286 (Phase S2: 5-way 差動オラクル統合・ラウンドトリップ検証)](./1286-scheme-backend-s2-5way-diff-oracle-and-roundtrip-verification.md)
  - [Issue #1283 (共通サードパーティキャッシュ＆オフラインテスト完結化)](./1283-c99-opt-level-differential-fuzzing-and-offline-test-reproducibility.md)
- 後続 Issue:
  - [Issue #1292 (Dual-Mode cond-expand 外部 .sld 規約)](../../1292-dual-mode-cond-expand-sld-native-lto-and-portable-scheme-dispatch.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [third_party_cache.sh](../../../../scripts/third_party_cache.sh)（`proteus_verify_safe_relpath`, `proteus_verify_file_sha256`, `proteus_fetch_manifest_source` 追加）
- [x] 新規: `third_party/c_libs/manifest.tsv`（TSV 14 列宣言的マニフェスト）
- [x] 新規: `third_party/c_libs/sha256/{sha256_crc32.c,test_vectors.c}`（FIPS 180-4 SHA-256 + IEEE 802.3 CRC32、MIT）
- [x] 新規: `third_party/c_libs/lz4/{lz4_block.c,test_vectors.c}`（LZ4 ブロック圧縮・伸長、BSD-2-Clause）
- [x] 新規: `third_party/c_libs/json/{json_scan.c,test_vectors.c}`（RFC 8259 厳格 JSON 検証・`struct JsonStats`・キー検索、MIT）
- [x] 新規: `scripts/gen_c_derived_sld.sh`（マニフェスト検証・`--sanitize-bounds` 事前検査・決定論的 `.sld` 生成・`Traceability` + 来歴ヘッダ付与・`lint_sexpr` 検証・`--check-fresh` ドリフト検出）
- [x] 新規: `lib/proteus/contrib/{sha256.sld,lz4.sld,json.sld}`（自動生成外部 `.sld`、カーネル非埋込）
- [x] [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)（AOT `define` hoisting 下でも静的データ・`*scm-hp*` 初期化を確実化するため `(scm-init-memory!)` → `(define _scm-init-done (scm-init-memory!))` へ 1 行修正）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`LINT_SEXPR_AUTO_LIBS` へ `$(wildcard lib/proteus/contrib/*.sld)` 追加、`verify_kernel_boundary` へ `contrib` 固有シンボルゼロ埋込チェック追加、`test_c_derived_sld_factory` ターゲット追加）
- [x] [Makefile](../../../../Makefile)（`.PHONY` へ `test_c_derived_sld_factory` 追加）
- [x] [ci.yml](../../../../.github/workflows/ci.yml)（`test_c_derived_sld_factory` ゲート組み込み）
- [x] 新規: `tests/backend/test_c_derived_sld_factory.sh`（供給網負例・`--sanitize-bounds`・7 処理系差動オラクル・境界／隔離・`Traceability`／ゼロ埋込検証）
- [x] `bin/proteus-boot` 同期に伴う公開主張ハッシュ更新（`README.md`, `SECURITY.md`, `site/index.html`, `benchmarks/VERIFIED_MANIFEST.md`）

※ `mk/sources.mk`・`site/playground-assets/` は無変更（Wasm `+0 B` 維持）。

---

## 4. セキュリティ脅威モデル ＆ 品質制約 / Security Threat Model & Constraints

| CWE / 制約 | 脅威・リスク | 対策方針 |
| :--- | :--- | :--- |
| **CWE-20** | 不正なマニフェスト列数・未知 `source_kind`・未許可 SPDX・範囲外 `mem_bytes` | マニフェストを厳格パースし、SPDX 許可リスト `MIT\|BSD-2-Clause\|BSD-3-Clause\|Zlib\|Apache-2.0\|Unlicense\|0BSD`、`mem_bytes` ∈ `[65536, 67108864]`、必須フィールド欠落・列数不一致をすべて Fail-Closed 拒否する。 |
| **CWE-22** | ソースパス・出力 `.sld`・`tar` アーカイブ経由のパストラバーサル／任意ファイル上書き | `proteus_verify_safe_relpath` で先頭 `/`・`..` セグメント・バックスラッシュ・NUL を拒否。出力先は `lib/proteus/contrib/<stem>.sld`（または `--out-dir` 境界内の `<stem>.sld`）に制限。`tarball` 展開前に既存 `proteus_tar_list` 検査を実行する。 |
| **CWE-78** | マニフェスト値（`cflags`, `lib_name`, `sources`）経由のコマンドインジェクション | シェル `eval` を一切禁止（`IFS=$'\t' read -r` による純配列処理）。`cflags` は `-O\|-O0\|-O2\|-std=c99\|-std=c11\|-D[A-Za-z_][A-Za-z0-9_=]*` の許可リストのみ受理する。 |
| **CWE-94** | ライブラリ名による予約名前空間乗っ取りや S 式注入 | `lib_name` の予約先頭セグメント（`scheme` / `srfi`）を拒否し、`--target=scheme-lib`（[180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)）の `SCHEME-LIB-001..003` 検証をそのまま継承する。 |
| **CWE-119 / CWE-125 / CWE-787** | パイロット C コードやファサード境界での OOB 読書き | 変換前に `proteus-cc --sanitize-bounds --linker=host` で全 3 本のテストベクタを実行（違反 0 件必須＋OOB 注入負例 `C99-SAN-001` exit `134` 確認）。さらに C 公開関数のバッファ長仮引数名を [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm) の `%slib-len-hint-name?`（`len`, `cap`）に厳密一致させ、自動生成ファサードのペアワイズ境界検査を有効化する。 |
| **CWE-400** | 過大アリーナ指定・過大出力 `.sld`・圧縮／伸長バッファ超過 | `mem_bytes` を `[65536, 67108864]` に制限。出力 `.sld` にサイズ上限チェック（ライブラリ単体 ≤ `4 MiB`）を設ける。LZ4 伸長は出力 `cap` 超過時・不正オフセット時に負のエラーコードを返し、JSON 走査も入力 `len` 厳守。 |
| **CWE-494 / CWE-354** | 上流ソース／キャッシュ／ベンダーファイルの改ざん・差し替え | `vendored` と `tarball` の双方で固定 SHA-256 検証を必須化。1 バイト改ざん時に非ゼロ終了で即 Fail-Closed 拒否することを負例テストで実証する。 |
| **CWE-674** | 深くネストした JSON 入力によるスタック枯渇・DoS | `json_scan.c` で最大ネスト深度上限（`64`）を明示検査し、超過時はエラーコード `-2` を返して安全に拒否する。 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1290-c-derived-sld-library-factory-pilot`

- Step 5.1: [third_party_cache.sh](../../../../scripts/third_party_cache.sh) に `proteus_verify_safe_relpath`, `proteus_verify_file_sha256`, `proteus_fetch_manifest_source` を追加。
- Step 5.2: `third_party/c_libs/{sha256,lz4,json}/`（フリースタンディング純 C99、`len`/`cap` 仮引数名厳守、`gcc -std=c99 -O2 -Wall -Wextra -Werror` 警告 0）と 14 列固定 SHA-256 `third_party/c_libs/manifest.tsv` を作成。
- Step 5.3: `scripts/gen_c_derived_sld.sh`（`--list`/`--build`/`--verify`/`--check-fresh`/`--manifest=`/`--lib=`/`--out-dir=`/`--offline`）をゼロ `eval`・許可リスト検証・`--sanitize-bounds`・二重生成 SHA-256 決定論比較・`Traceability` + `Provenance` ヘッダ付与付きで実装。
- Step 5.4: `lib/proteus/contrib/{sha256.sld,lz4.sld,json.sld}` 生成配置および [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile) / [ci.yml](../../../../.github/workflows/ci.yml) 配線。
- Step 5.5: `tests/backend/test_c_derived_sld_factory.sh`（Group 1〜4）実装、および発見された [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm) line 865 の AOT 初期化順バグ修正（`(define _scm-init-done (scm-init-memory!))`）→ ブートストラップ再構築 → 3 `.sld` 再生成。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `third_party/c_libs/manifest.tsv` と純 C99 パイロット 3 本（`sha256`, `lz4`, `json`）が固定 SHA-256・SPDX 許可リスト管理下で整備され、`PROTEUS_OFFLINE=1 bash scripts/gen_c_derived_sld.sh --build` および `--check-fresh` が PASS すること
- [x] `lib/proteus/contrib/{sha256.sld,lz4.sld,json.sld}` が 2 回連続生成 SHA-256 完全一致・`lint_sexpr` 合格・`Traceability` ヘッダ付き・タイムスタンプ/絶対パス非混入で生成配置されること
- [x] `make test_c_derived_sld_factory` が Group 1〜4（供給網負例 6 種、`tarball` モード、`--sanitize-bounds` 0 違反＋OOB exit `134`、3 ライブラリ同時 `import` の GCC vs 全 7 処理系一致、マルチインスタンス隔離・境界エラー・CWE-674 拒否）で全件 PASS すること
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_compiler_kernel_boundary verify_kernel_boundary check_scheme_no_diff`（0 diff）が全件 PASS し、`contrib` シンボル埋込 `0` であること
- [x] `make test_ucng_cache` および `make test_library_search_path` が PASS すること
- [x] `JOBS=2 ./bootstrap.sh`（`stage2 == stage3` ビット完全一致・Wasm 資産無膨張 `+0 B`）が PASS すること
- [x] [ci.yml](../../../../.github/workflows/ci.yml) に `test_c_derived_sld_factory` が組み込まれ YAML 構文検証が PASS すること

---

## 7. 検証結果（2026-12-27）

- **生成 `.sld` 決定論成果物（2 回連続生成 SHA-256 一致・`lint_sexpr` PASS・`Traceability`/`Provenance` 完備・絶対パス 0）**:
  - `lib/proteus/contrib/sha256.sld`: `76,317 B`, SHA-256: `d71ab3299f60df64f43db55a0926a39e3f6c30187001f2b46b0fb03113cba258`
  - `lib/proteus/contrib/lz4.sld`: `81,311 B`, SHA-256: `7a9d110cb96f6675d5d78e837cf5f47a8c3235ad1ee039f607a4ec952e605677`
  - `lib/proteus/contrib/json.sld`: `218,493 B`, SHA-256: `afbee230d5eec18d955442aa37230b4333c8643cc961220d6877514aa1f67365`
- **3 段階ブートストラップ不動点**: `JOBS=2 ./bootstrap.sh && make -j2 jit cng vm proteus-cc` **PASS**（`stage2-modular == stage3-modular`、SHA-256: `563bf20a3c801050cc0e191c3ebb32e0b3df459f404093cfd8823aaa44a28682`、`bin/proteus-boot`: `11,735,968 B`、`proteus_kernel_stdlib.o` SHA-256: `a33318304da05af5370529a1188bf593ff6021dc10a90c44a041a0a87e160d7a`、`site/playground-assets/` 変更 `0 B`）
- **Route 1 ファクトリ E2E ＆ ガバナンス**: `make test_c_derived_sld_factory` **`PASS=36 FAIL=0`**
  - Group 1: `--list` (3), `PROTEUS_OFFLINE=1 --check-fresh`, `tarball` モード（offline 未キャッシュ rc=2 / cached PASS / 改ざん CWE-494 rc=1 / `../` CWE-22 rc=1）, マニフェスト負例 6 種（CWE-494/22/78/20/400/94）全件 Fail-Closed 拒否
  - Group 2: `--sanitize-bounds` 3/3 違反 0 件 + OOB 注入 exit `134` (`C99-SAN-001`)
  - Group 3: 3 ライブラリ同時 `import` GCC オラクル vs 全 7 処理系（`proteus-vm`, `proteus-cng` cold+warm `.ucng`, `proteus-boot` AOT ELF, `gosh -r7`, `guile --r7rs`, `chibi-scheme`）完全一致（`3421780262 ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad 80 10 1 1 2 4 2 7 2 1290 -42 proteus 0 -2`）
  - Group 4: 3/3 `lint_sexpr`, `Traceability`, `Provenance`, 絶対パス非混入 PASS
- **回帰・境界・静的・CI ゲート**:
  - `make test_scheme_backend_s15`: PASS（Unit `21/21` + E2E `39/39`）
  - `make verify_zero_gauche`: PASS
  - `make lint_sexpr`: PASS（`694` files）
  - `make test_lint_sexpr`: PASS（`27` tests）
  - `make test_r7rs_traceability`: PASS（`199` `.sld`, `86` `.scm`）
  - `make verify_wasm_stubs_parity`: PASS（`17/25/3/11`）
  - `make check_scheme_no_diff`: PASS（`0 diff lines`, baseline=`cacdfc8`）
  - `make verify_compiler_kernel_boundary`: PASS（Layer 1 混入 `0`）
  - `make verify_kernel_boundary`: PASS（`nm zero-embed: bin/proteus=0, bin/proteus-vm=0 (Net + Workbench + Contrib)`）
  - `make test_ucng_cache`: PASS（`49/49`）
  - `make test_library_search_path`: PASS（`all 6 sections`）
  - `python3 scripts/verify_public_claims.py --sync && bash .githooks/pre-commit`: PASS（全 3 段階ゲート）
  - `.github/workflows/ci.yml` YAML 構文検証: PASS
