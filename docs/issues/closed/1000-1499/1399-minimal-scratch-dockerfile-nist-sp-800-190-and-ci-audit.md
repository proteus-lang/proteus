---
ID: 1399
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] NIST SP 800-190 準拠・超最小 `FROM scratch` マルチステージ `Dockerfile`（`runtime` / `vm`）・`docker` 単体完結体験 ＆ CI セキュリティ監査ゲート導入 (ID: 1399)

## 1. 概要 / Summary
Proteus を誰でも `docker` コマンド単体で即座に試せる環境を提供するため、Proteus バイナリの Zero-libc 完全静的リンク特性（`bin/proteus`・`bin/proteus-modular`・`bin/proteus-vm` が動的リンカ `PT_INTERP`・libc・シェル・外部リンカ非依存）を最大限に活かした、**[NIST SP 800-190](https://csrc.nist.gov/pubs/sp/800/190/final)（Application Container Security Guide）準拠の超最小コンテナ構成**を整備する。

設計方針（超最小構成・`compose.yaml` 非採用・`docker` 単体完結）：
1. **単一マルチステージ `Dockerfile`（2 ターゲット構成・`linux/amd64`）**:
   - **コードベース実測に基づく同梱バイナリ設計**:
     - [jit.scm](../../../../src/driver/jit.scm)（L1924–1931, L2048–2118）のサブコマンドディスパッチは `proteus build` / `cogen` / `verify` / `export` を同一ディレクトリの `proteus-modular` へ委譲し、[driver.scm](../../../../src/driver/driver.scm)（L1577–1618, L2931–2956）は内蔵 ELF64 リンカによる `--target=elf` 出力時に `PROTEUS_STDLIB_GC`（`proteus_stdlib_gc.o`）・`PROTEUS_STDLIB`（`proteus_stdlib.o`）・`PROTEUS_STDLIB_MACROS`（`stdlib_macros.scm`）を参照する。
     - これらをすべて読み取り専用・`strip --strip-all` 済みの静的バイナリ／オブジェクトとして収容することで、OS・libc・シェル・外部 `as`/`ld`/`gcc` 一切ゼロのまま `FROM scratch` 内で全ワークフローが完結する（実測確認済み）。
   - **`vm`（極小・厳格 W^X / `FROM scratch`）**:
     - `strip --strip-all` 済み `/usr/local/bin/proteus-vm` ＋ `/usr/local/lib/proteus/`（`lib/` `.sld`/`.scm`）＋最小 `/etc/passwd`・`/etc/group` ＋ `LICENSE` のみ。
     - 実測サイズ：**非圧縮 `10,393,600 B`（~10 MiB <= 18 MiB 上限） / gzip 圧縮 `2,239,755 B`（~2.14 MiB）**、339 エントリ。JIT 用の実行可能メモリ（`PROT_EXEC`）を一切確保しない純粋バイトコード VM 実行環境を提供する。
   - **`runtime`（既定最終ステージ / `FROM scratch`）**:
     - `strip --strip-all` 済み `/usr/local/bin/proteus` ＋ `proteus-cng -> proteus` シンボリックリンク ＋ `/usr/local/bin/proteus-modular`（静的・セクションレス）＋ `/usr/local/lib/proteus/`（`lib/` `.sld`/`.scm` ＆ `proteus_stdlib_gc.o`・`proteus_stdlib.o`）＋ `/usr/local/share/proteus/examples/` ＋最小 `/etc/passwd`・`/etc/group` ＋ `LICENSE`。
     - 実測サイズ：**非圧縮 `48,322,560 B`（~47 MiB <= 65 MiB 上限） / gzip 圧縮 `10,654,810 B`（~10.16 MiB）**、382 エントリ。Scheme 実行（Tiered JIT / CNG / `--no-jit` / VM）・stdin/`-e` 評価・`examples/dsl/mini_rules/` 実行・Direct Cogen（`proteus cogen`）・内蔵アセンブラ／リンカによる Zero-libc ネイティブ ELF64 AOT ビルド（`proteus build --target=elf`）・Self-SAST/Axiom 検証（`proteus verify`）がすべてコンテナ単体で完結する。
2. **NIST SP 800-190 準拠のハードニング ＆ サプライチェーン保護**:
   - ビルダー基底イメージ `ubuntu:24.04`（[ci.yml](../../../../.github/workflows/ci.yml) と統一）の `@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09` 完全固定、ビルド時における `bin/proteus-boot` の SHA-256 照合（[SECURITY.md](../../../../SECURITY.md) / [VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md) と整合）、および任意でゼロトラスト再構築できる `ARG PROTEUS_BOOTSTRAP_FROM_GOSH=0`（SHA-256 固定 Gauche バイナリ取得・`BOOTSTRAP_SKIP_DAST=1 ./bootstrap.sh --with-gosh`）切替対応。
   - **ゼロ Gauche クリーンビルド確立**: [Makefile](../../../../Makefile) / [mk/build.mk](../../../../mk/build.mk) にネイティブ AOT ヘルパー `build/gen_lib_registry` / `build/gen_interp_sbi` を追加し、Ubuntu 24.04 ビルダー（`apt` に Gauche パッケージなし・`bin/proteus` 未生成のクリーン状態）において `binutils gcc make python3` のみ・外部ダウンロード完全ゼロ・`USE_GOSH=0` で完全ビルドできる構成とした。
   - ホワイトリスト方式の [.dockerignore](../../../../.dockerignore)（`*` 全拒否後にビルド必須パスのみ `!` 許可：`.git/`・`build/`・`*.debug`・`third_party/`・シークレット類を完全遮断）。
   - 非特権数値 UID/GID（`USER 65532:65532`）、最小 `/etc/passwd`・`/etc/group`（単一非 root エントリ、ログインシェル `/sbin/nologin`）、厳格パーミッション（実行ファイル `0555`、ライブラリ・データ・オブジェクト `0444`、ディレクトリ `0555`）、OCI Image Spec ラベル、BuildKit `sbom=true` / `provenance=mode=max` 対応。
3. **`docker` コマンド単体完結（`compose.yaml` 不要）**:
   - `compose.yaml` は設けず、`docker build` とハードニング済み `docker run`（`--read-only --cap-drop=ALL --security-opt=no-new-privileges:true --network=none --pids-limit=64 --memory=256m`）だけで即試せるクイックスタートを [README.md](../../../../README.md) へ整備した。
4. **CI・セキュリティ監査ゲート**:
   - 新規ワークフロー [.github/workflows/container.yml](../../../../.github/workflows/container.yml) に、Hadolint 静的検査（`failure-threshold: warning`）、Trivy `Dockerfile` 設定監査、`runtime` / `vm` 両ターゲットの Buildx ビルド、OCI エクスポートの SBOM/Provenance アテステーション検証、[scripts/verify_docker_hardening.sh](../../../../scripts/verify_docker_hardening.sh) によるハードニング・非 root・RO-FS・ゼロシェル・サイズ上限・AOT ビルドスモーク検証、および Trivy イメージ脆弱性監査（CRITICAL/HIGH 0 件）を自動ゲートとして組み込んだ。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [NIST SP 800-190: Application Container Security Guide](https://csrc.nist.gov/pubs/sp/800/190/final)
  - [DSN-33-31 Zero-libc ベアメタルランタイム ＆ `seccomp-bpf` サンドボックス設計書](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [SECURITY.md](../../../../SECURITY.md)（`bin/proteus-boot` SHA-256 検証・W^X 保護・リソース上限方針）
  - [VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md)
  - [Makefile](../../../../Makefile) / [mk/build.mk](../../../../mk/build.mk)（`install`・`bin/proteus`・`bin/proteus-vm`・`build/proteus-modular`・`build/proteus_stdlib*.o`・ゼロ Gauche AOT ヘルパー `build/gen_lib_registry`/`build/gen_interp_sbi`）
  - [lib/core/posix.scm](../../../../lib/core/posix.scm)（L782 `*proteus-default-prefix* = "/usr/local"`, L877 `PROTEUS_LIB_PATH`, L901 `/proc/self/exe` → `../lib/proteus` 解決規約）
  - [src/driver/jit.scm](../../../../src/driver/jit.scm)（L1924–1931, L2048–2118 サブコマンド `build`/`cogen`/`verify`/`export` の `proteus-modular` 委譲）
  - [src/driver/driver.scm](../../../../src/driver/driver.scm)（L1577–1618 `PROTEUS_STDLIB_GC`/`PROTEUS_STDLIB`/`PROTEUS_STDLIB_MACROS`, L1998 `PROTEUS_BUILD_CACHE_DIR`）
  - [ci.yml](../../../../.github/workflows/ci.yml)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [Dockerfile](../../../../Dockerfile)（新規：マルチステージ `builder` → `vm` [`FROM scratch`] / `runtime` [`FROM scratch`, 既定]、Hadolint `DL3003`/`DL3008`/`DL3029`・`pipefail` SIGPIPE 安全化・`.symtab`/`.debug_*`/`.gnu_debuglink` 除去＆ELF 不変条件アサート済み）
- [x] [.dockerignore](../../../../.dockerignore)（新規：デフォルト全拒否 `*` ＋ビルド必須パスのみ許可する厳格ホワイトリスト方式）
- [x] [scripts/verify_docker_hardening.sh](../../../../scripts/verify_docker_hardening.sh)（新規：NIST SP 800-190 ハードニング・非 root・RO-FS・ゼロシェル/libc/debug・サイズ上限・機能 E2E 一括検証スクリプト）
- [x] [.github/workflows/container.yml](../../../../.github/workflows/container.yml)（新規：全 9 Action フル長 40 文字コミット SHA ピン留め・`permissions: { contents: read }`・Hadolint・Trivy config/image・Buildx SBOM/Provenance OCI 検証・`verify_docker_hardening.sh` 監査ゲート）
- [x] [README.md](../../../../README.md)（Section 5 に `docker` 単体完結のクイックスタート＆ハードニング済み `docker run` 例追記。`scripts/verify_public_claims.py --check` の `bin/proteus-boot` SHA-256 スロット不変性を維持）
- [x] [Makefile](../../../../Makefile) / [mk/build.mk](../../../../mk/build.mk)（ゼロ Gauche クリーンビルド対応：`build/gen_lib_registry`・`build/gen_interp_sbi` ネイティブ AOT ヘルパー追加。既存インタプリタ版と 0 バイト差分一致を検証済み）

---

## 4. セキュリティ脅威分析 ＆ NIST SP 800-190 マッピング / Threat Model & Controls

| NIST SP 800-190 領域 | 脅威ベクトル / CWE | 実装対策（Fail-Closed） |
| :--- | :--- | :--- |
| **§4.1 イメージリスク（脆弱性・攻撃面）** | OS パッケージ・libc・シェル（`/bin/sh`）・SUID バイナリ・デバッグシンボル（`.symtab`/`.debug`/`.gnu_debuglink`）残存による Living-off-the-Land / CVE 露出（CWE-250 / CWE-215） | 最終 2 ターゲット双方を **`FROM scratch`** とし、`strip --strip-all` / `objcopy --remove-section=.gnu_debuglink` 済み静的 ELF64 バイナリと `.sld`/`.scm`/`.o` のみ収容。`readelf -SW` / `readelf -lW` で `.symtab`/`.debug_*`/`.gnu_debuglink`・`PT_INTERP`/`PT_DYNAMIC` 非存在と `GNU_STACK` 非実行（`RWE` なし）を確認、`docker export \| tar -tvf -` で `/bin/sh`・`*.so*`・`*.debug`・SUID/world-writable ゼロを自動検証 |
| **§4.1 イメージリスク（シークレット混入）** | ビルドコンテキスト経由での `.git/`・`.env`・秘密鍵・`build/` 中間物のレイヤー混入（CWE-200 / CWE-798） | `.dockerignore` を先頭 `*` の厳格ホワイトリスト方式とし、ビルド必須ソースのみ許可した上で `*.debug`/`.env*`/`*.pem`/`*.key`/`__pycache__/` を再除外 |
| **§4.2 レジストリ＆サプライチェーン** | 浮動タグ改ざん、シードバイナリ改ざん、GitHub Actions タグ差し替え（CWE-494 / CWE-829） | ビルダー基底イメージ `ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09` を完全固定。ビルダー内で `bin/proteus-boot` の SHA-256 を [SECURITY.md](../../../../SECURITY.md) の単一行と自動照合（不一致で即ビルド失敗）。任意 `PROTEUS_BOOTSTRAP_FROM_GOSH=1` 時の Gauche アーカイブも SHA-256 固定検証。CI アクション全 9 件を 40 文字コミット SHA ピン留め＋`permissions: { contents: read }`。BuildKit `sbom=true` / `provenance=mode=max` OCI アテステーション検証 |
| **§4.4 コンテナ実行時リスク（特権・改ざん）** | `root` 実行、書き込み可能ルート FS へのバイナリ改ざん、Linux Capability 悪用、Fork Bomb / OOM DoS（CWE-250 / CWE-400 / CWE-732） | `USER 65532:65532` 強制、ルート FS 内ファイル権限を `0555`/`0444` 読み取り専用化。実行時は `--read-only --cap-drop=ALL --security-opt=no-new-privileges:true --network=none --pids-limit=64 --memory=256m` を既定推奨・CI 検証。AOT 出力時のみ一時領域を `--tmpfs /tmp:rw,nosuid,nodev,size=64m` ＋ `-v "$OUT_DIR:/work:rw"` へ隔離 |
| **§4.4 W^X 厳格分離** | JIT 用の `PROT_EXEC` メモリ確保を禁じる高セキュリティ環境（seccomp / W^X 強制） | `vm` ターゲットは純粋バイトコード VM（`proteus-vm`）のみを同梱し `PROT_EXEC` 動的コード生成経路を持たない。さらに `--fuel 200` による無限ループ停止（CWE-400）をハードニング検証でテスト |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1399-minimal-scratch-dockerfile-nist-sp-800-190`

1. ホワイトリスト方式 [.dockerignore](../../../../.dockerignore) の作成
2. マルチステージ [Dockerfile](../../../../Dockerfile)（`builder` → `vm` / `runtime`）の作成とゼロ Gauche クリーンビルド対応（[Makefile](../../../../Makefile) / [mk/build.mk](../../../../mk/build.mk) の `build/gen_lib_registry`・`build/gen_interp_sbi` 追加）
3. 自動ハードニング・E2E 検証スクリプト [scripts/verify_docker_hardening.sh](../../../../scripts/verify_docker_hardening.sh) の作成
4. CI ワークフロー [.github/workflows/container.yml](../../../../.github/workflows/container.yml) の作成
5. [README.md](../../../../README.md) への `docker` 単体完結クイックスタート追記（Section 5）
6. クリーン `.dockerignore` ゼロ Gauche ビルド＋実機 `chroot --userspec=65532:65532` `FROM scratch` E2E 検証および Proteus 5 Quality Gates 全 PASS 確認

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `Dockerfile`（`builder` → `vm` [`FROM scratch`] / `runtime` [`FROM scratch`, 既定] の 2 最終ターゲット、双方 `USER 65532:65532`・ダイジェスト固定ビルダー・`bin/proteus-boot` SHA-256 検証・読み取り専用権限 `0555`/`0444`・OCI ラベル・`PROTEUS_LIB_PATH`/`PROTEUS_STDLIB_GC`/`PROTEUS_STDLIB`/`PROTEUS_STDLIB_MACROS`/`PROTEUS_BUILD_CACHE_DIR` 設定済み）およびホワイトリスト方式 `.dockerignore` が整備され、`compose.yaml` に依存せず `docker` コマンド単体で完結すること
- [x] `runtime`（非圧縮 `48,322,560 B` ~47 MiB `<= 65 MiB`）および `vm`（非圧縮 `10,393,600 B` ~10 MiB `<= 18 MiB`）両イメージが厳格サンドボックス下で正常動作し、`runtime` での `-p -e` 評価・stdin 評価・`--no-jit` SRFI-1・`proteus-cng`・`examples/dsl/mini_rules/` 実行＆Direct Cogen・`build --target=elf` Zero-libc ELF64 出力・`verify --audit-only`、および `vm` での純粋 VM 実行＆`--fuel 200` 停止がすべて PASS すること
- [x] `scripts/verify_docker_hardening.sh` により、両最終イメージにシェル・パッケージマネージャ・動的ライブラリ（`*.so*`）・デバッグシンボル（`*.debug`）・SUID/SGID・world-writable・シークレットが一切含まれないこと、`USER 65532:65532` および RO-FS 書込拒否が自動検証で PASS すること
- [x] `.github/workflows/container.yml` に Hadolint・Trivy（設定＋イメージ双方 CRITICAL/HIGH 0 件）・Buildx（SBOM/Provenance OCI アテステーション検証含む）・`scripts/verify_docker_hardening.sh` が全 9 件 40 文字コミット SHA ピン留め・最小権限で統合され、[README.md](../../../../README.md) の `docker` 手順が実動作と一致すること
- [x] `make verify_zero_gauche`・`make lint_sexpr`・`make test_r7rs_traceability`・`make verify_md_links`・`python3 scripts/verify_public_claims.py --check`・`python3 scripts/verify_pages_site.py`・`./bootstrap.sh`・`make test_fast`・`make test_verify_regression`・`bash .githooks/pre-commit` 等の既存品質ゲートがすべて PASS すること

---

## 7. 実装 ＆ 検証結果 / Implementation & Verification Summary

### 7.1 固定ダイジェスト ＆ GitHub Actions SHA ピン留め（実取得済み）
- **Builder Base Image**: `ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09`（`linux/amd64` manifest: `sha256:2cdbdced2e493da98397988c0b9d4da21e8d4e4294a9bda51ee17d2df95e246a`）
- **Optional Gauche Tarball**: `gauche-binary-ubuntu-latest.tar.gz` SHA-256 `c781fee5210d851723a79b2aab6629351e638d24ea171c36387a781f9f705dd8`
- **Pinned GitHub Actions（全 9 ステップ / 40 文字 SHA）**:
  - `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1` (`v7.0.1`)
  - `hadolint/hadolint-action@06be81baf89a55ffd0e24b8f04a4185738dd3387` (`v3.5.0`)
  - `docker/setup-buildx-action@f87e5991a6d7451dcb8d9637bfbc97413f497069` (`v4.4.1`)
  - `docker/build-push-action@c3c9e263c25d99ce0380d002d59b67737d91b0dc` (`v7.4.0`)
  - `aquasecurity/trivy-action@ed142fd0673e97e23eac54620cfb913e5ce36c25` (`v0.36.0`)

### 7.2 クリーン `.dockerignore` ゼロ Gauche ビルド ＆ 実機 `chroot` `FROM scratch` E2E 検証
> **環境注記**: 本作業コンテナにはローカル Docker デーモンおよび `hadolint`/`trivy` バイナリが未導入のため、Docker デーモン経由のビルド・Hadolint・Trivy・Buildx SBOM/Provenance 実行は [.github/workflows/container.yml](../../../../.github/workflows/container.yml) により GitHub Actions (`ubuntu-24.04`) 上で強制検証される。ローカル実機では、厳格 `.dockerignore` ホワイトリスト抽出＋`gosh` 完全除外 `PATH` でのクリーンビルド＋生成ルート FS への実機 `env -i ... chroot --userspec=65532:65532` 実行により、同等の Zero-libc / 非 root / RO-FS / ゼロシェル `FROM scratch` 動作を完全検証した。

- **クリーン・ゼロ Gauche ビルド（`PATH` から `gosh` 完全除外・`USE_GOSH=0`・`build/` ゼロ・`bin/proteus` ゼロ）**:
  - `SECURITY.md` `bin/proteus-boot` SHA-256 照合: `OK`
  - `build/gen_lib_registry` / `build/gen_interp_sbi` ネイティブ AOT ビルド＆既存インタプリタ出力との `diff -u`: **0 バイト差分（ビット完全一致）**
  - `build/proteus-modular`・`build/proteus_stdlib_gc.o`・`build/proteus_stdlib.o`・`jit`・`cng`・`vm` 全ビルド PASS
  - `strip --strip-all` / `objcopy` / `readelf -SW` / `readelf -lW` 検査: `.symtab`/`.debug_*`/`.gnu_debuglink` 0 件、`PT_INTERP`/`PT_DYNAMIC` 0 件、`RWE` `GNU_STACK` 0 件、SUID/SGID/world-writable/`.debug` 0 件
- **ルート FS サイズ ＆ Tar 監査**:
  - `vm`: 非圧縮 **`10,393,600 B`**（~10 MiB <= 18 MiB）、gzip **`2,239,755 B`**（~2.14 MiB）、339 エントリ、厳格 W^X 分離 PASS
  - `runtime`: 非圧縮 **`48,322,560 B`**（~47 MiB <= 65 MiB）、gzip **`10,654,810 B`**（~10.16 MiB）、382 エントリ、ゼロシェル/libc/debug/SUID/world-writable PASS
- **実機 `env -i ... chroot --userspec=65532:65532` `FROM scratch` E2E 検証**:
  - `vm`: `--version`・`-p -e '(+ 20 22)'`（`42`）・stdin（`42`）・`(import (scheme base) (srfi 1))`（`10`）・`--fuel 200` 無限ループ安全停止・`/bin/sh` 不在・RO `/work` 書込拒否 **全 PASS**
  - `runtime`: `--version`・`-p -e '(+ 20 22)'`（`42`）・stdin（`42`）・`--no-jit` SRFI-1（`10`）・`proteus-cng`（`42`）・`/bin/sh` 不在・RO `/work` 書込拒否・`examples/dsl/mini_rules/` Now 評価（`exit=2`）・Direct Cogen（`/work/mini_rules_compiled.scm`）・`build --target=elf` Zero-libc 静的 ELF64 出力（`ALERT=2`, `DROP=1`, `ALLOW=0`）・[README.md](../../../../README.md) `build --target=elf -e ...` 出力実行（`hello from scratch ELF`）・RO `/work` 下 `proteus verify --audit-only` **全 PASS**
- **スクリプト ＆ ワークフロー静的検査**:
  - `bash -n scripts/verify_docker_hardening.sh` ＆ `--help`: PASS
  - `.github/workflows/container.yml`: PyYAML パース PASS、全 9 件 40 文字コミット SHA ピン検証 PASS

### 7.3 Proteus 5 Quality Gates 検証結果
- **Gate 1**: `make verify_zero_gauche` PASS、`make lint_sexpr` 750 ファイル PASS、`make test_lint_sexpr` 29/29 PASS、`make verify_module_headers` 0 errors、`make test_verify_module_headers` 17/17 PASS、`make verify_wasm_stubs_parity` PASS
- **Gate 2**: `make test_r7rs_traceability` 100% PASS（202 `.sld` / 86 `.scm` / フロントエンド診断タグ / `docs/ref_r7rs_compliance.md`）
- **Gate 3**: `make verify_md_links` 0 errors、`make test_verify_md_links` 7/7 PASS、`python3 scripts/verify_public_claims.py --check` PASS、`python3 scripts/verify_pages_site.py` PASS、`bash .githooks/pre-commit` PASS
- **Gate 4**: `./bootstrap.sh` 3-Stage モジュラー固定点一致（`stage2-modular == stage3-modular`, SHA-256 `4e6bd77553cf94259a01174fa2f1d5420a093833783919c08e49d3e6e625742a`）PASS
- **Gate 5**: `make -j4 jit cng vm`・`make test_fast`（`check_scheme_no_diff` 0 diff）・`make test_verify_regression` 全 PASS
