---
ID: 1399
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] NIST SP 800-190 準拠・超最小 `FROM scratch` マルチステージ `Dockerfile`（`runtime` / `vm`）・`docker` 単体完結体験 ＆ CI セキュリティ監査ゲート導入 (ID: 1399)

## 1. 概要 / Summary
Proteus を誰でも `docker` コマンド単体で即座に試せる環境を提供するため、Proteus バイナリの Zero-libc 完全静的リンク特性（`bin/proteus`・`bin/proteus-vm` が動的ライブラリ・シェル・外部リンカ非依存）を最大限に活かした、**[NIST SP 800-190](https://csrc.nist.gov/pubs/sp/800/190/final)（Application Container Security Guide）準拠の超最小コンテナ構成**を整備する。

設計方針（案 A・超最小構成・`compose.yaml` 非採用）：
1. **単一マルチステージ `Dockerfile`（2 ターゲット構成・`linux/amd64`）**:
   - **`runtime`（既定 / `FROM scratch`）**: `strip` 済み `proteus`（＋`proteus-cng` シンボリックリンク）、`lib/`（`.sld`/`.scm`）、`examples/` のみを含む超最小イメージ（OS・libc・シェル・パッケージマネージャ・SUID バイナリ全廃、約 26 MB / 圧縮後 ~8 MB 目安）。Scheme 実行・stdin/`-e` 評価・内蔵アセンブラ／リンカによるネイティブ ELF64 AOT ビルド・Direct Cogen・Self-SAST/Axiom 検証が完結する。
   - **`vm`（極小・厳格 W^X / `FROM scratch`）**: `strip` 済み `proteus-vm` と `lib/` のみ（約 11 MB / 圧縮後 ~3.5 MB 目安）。JIT 用の実行可能メモリ（`PROT_EXEC`）を一切使わない純粋バイトコード VM 実行環境を提供する。
2. **NIST SP 800-190 準拠のハードニング ＆ サプライチェーン保護**:
   - ビルダー基底イメージの `@sha256:<digest>` 完全固定、`bin/proteus-boot` 整合確認、ホワイトリスト方式の `.dockerignore`（`.git/`・`build/`・`*.debug`・シークレット類の徹底除外）。
   - 非特権数値 UID/GID（`USER 65532:65532`）、最小 `/etc/passwd`・`/etc/group`、バイナリ `0555`・ライブラリ `0444` の読み取り専用パーミッション、OCI Image Spec ラベル、BuildKit `--sbom=true --provenance=mode=max` 対応。
3. **`docker` コマンド単体完結（`compose.yaml` 不要）**:
   - `compose.yaml` は設けず、`docker build` / `docker run`（`--read-only --cap-drop=ALL --security-opt=no-new-privileges:true --network=none --pids-limit=64 --memory=256m`）だけで即試せるクイックスタートを [README.md](../../README.md) へ整備する。
4. **CI・セキュリティ監査連携**:
   - `.github/workflows/` に `Dockerfile` 静的検査（Hadolint）、`runtime` / `vm` 両ターゲットのビルド、ハードニング実行スモーク検証（非 root・`--read-only`・`--cap-drop=ALL`・`--network=none`・シェル非存在確認・Scheme 実行＆ELF AOT ビルド）、および Trivy 脆弱性スキャン（OS/イメージ CVE ゼロ検証）を自動ゲートとして組み込む。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [NIST SP 800-190: Application Container Security Guide](https://csrc.nist.gov/pubs/sp/800/190/final)
  - [DSN-33-31 Zero-libc ベアメタルランタイム ＆ `seccomp-bpf` サンドボックス設計書](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [mk/build.mk](../../mk/build.mk)（`install`・`bin/proteus`・`bin/proteus-vm` ビルド定義）
  - [lib/core/posix.scm](../../lib/core/posix.scm)（`PROTEUS_LIB_PATH`・`../lib/proteus` 解決規約）
  - [ci.yml](../../.github/workflows/ci.yml)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `Dockerfile`（新規：マルチステージ `builder` → `vm` [`scratch`] / `runtime` [`scratch`]）
- [ ] `.dockerignore`（新規：ホワイトリスト方式・シークレット／ビルド中間物除外）
- [ ] `scripts/verify_docker_hardening.sh`（新規：NIST SP 800-190 ハードニング・非 root・RO-FS・AOT ビルド検証スクリプト）
- [ ] `.github/workflows/container.yml`（新規、または [ci.yml](../../.github/workflows/ci.yml) 統合：Hadolint・Docker ビルド・ハードニング検証・Trivy 監査ゲート）
- [ ] [README.md](../../README.md)（`docker` 単体完結の最小クイックスタート手順・ハードニング済み `docker run` 例追記）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1399-minimal-scratch-dockerfile-nist-sp-800-190`

> （`polish-issue` フェーズでベースイメージ最新ダイジェスト・CI ジョブ発火条件・Trivy/Hadolint バージョン固定・サイズ上限を詳細化予定）

1. ホワイトリスト方式の `.dockerignore` と、ダイジェスト固定ビルダーから `runtime`（既定 `scratch`）および `vm`（`scratch`）の 2 ターゲットを生成するマルチステージ `Dockerfile` を作成する（`compose.yaml` は作成しない）。
2. `scripts/verify_docker_hardening.sh` を作成し、`runtime` / `vm` 両イメージに対し、`--read-only --cap-drop=ALL --security-opt=no-new-privileges:true --network=none --pids-limit=64 --memory=256m` 下での `-p -e` 評価・stdin 実行・`examples/` 実行・`build --target=elf` 出力・非 root UID (`65532`)・`/bin/sh` 非存在・イメージサイズ上限を一括検証する。
3. `.github/workflows/` に Docker CI・監査ワークフロー（Hadolint + `docker buildx build` + `verify_docker_hardening.sh` + Trivy ゼロ HIGH/CRITICAL ゲート）を追加し、[README.md](../../README.md) に `docker` コマンド単体で試せる最小手順を記載する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `Dockerfile`（`runtime`・`vm` 2 ターゲット、双方 `FROM scratch`・`USER 65532:65532`・ダイジェスト固定ビルダー・OCI ラベル付き）およびホワイトリスト方式 `.dockerignore` が整備され、`compose.yaml` に依存せず `docker` コマンド単体で完結すること
- [ ] `runtime` / `vm` 両イメージが `--read-only --cap-drop=ALL --security-opt=no-new-privileges:true --network=none --pids-limit=64 --memory=256m` の厳格サンドボックス下で正常動作し、`runtime` での Scheme 実行・stdin 評価・`build --target=elf` および `vm` での純粋 VM 実行がすべて PASS すること
- [ ] 両最終イメージにシェル・パッケージマネージャ・動的ライブラリ・デバッグシンボル・シークレットが一切含まれないことが自動検証（`scripts/verify_docker_hardening.sh`）で確認できること
- [ ] CI に Hadolint・Docker ビルド・ハードニング実行検証・Trivy 脆弱性スキャン（CRITICAL/HIGH 0 件）が統合され、[README.md](../../README.md) の `docker` 手順が実動作と一致すること
- [ ] `make verify_zero_gauche`・`make lint_sexpr`・`make verify_md_links`・`bash .githooks/pre-commit` 等の既存品質ゲートがすべて PASS すること
