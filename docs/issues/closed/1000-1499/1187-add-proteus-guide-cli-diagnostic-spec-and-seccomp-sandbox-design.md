---
ID: 1187
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-21
---

# [FEAT/ENH] AI 自己記述ガイド CLI（`proteus guide`）・構造化診断 S 式プロトコル v1.0 規約 ＆ Zero-libc ELF 向け `seccomp-bpf` 自動サンドボックス設計計画 (ID: 1187)

## 1. 概要 / Summary

先行 [Issue #1137](1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md) で整備された外部向け [CLAUDE.md](../../../../CLAUDE.md)・[AI_AGENT_GUIDE.md](../../../AI_AGENT_GUIDE.md)・[diagnostic.scm](../../../../src/core/diagnostic.scm) を土台とし、AI コーディングエージェントの自己修復精度とトークン効率、および Zero-libc ELF の信頼性基盤を強化する以下の 3 項目を一括整備した。

1. **AI 自己記述ガイド CLI（`proteus guide`）のプロトタイプ実装**:
   最小トークン（実測 3,350 bytes / 約 800〜900 tokens）で「対応 R7RS/SRFI/Proteus ライブラリ（168 `.sld`: `scheme/*` 63・`srfi/*` 70・`proteus/*` 35）」「Proteus 独自拡張・自己ホスティング制約」「推奨コマンド・終了コード規約・品質ゲート」を CLI から構造化出力（Markdown / 単一 S 式）する。
2. **構造化診断 S 式 `(diagnostic ...)` Protocol v1.0 規約の正式策定**:
   既存の `%build-diagnostic-sexpr` 出力との後方互換を維持しつつ、AI の自動修正を誘導する型付き `fix-hint` パッチ語彙・再現可能な `counterexample` 標準形式・`schema-version "1.0"` を正式仕様書（[docs/spec_diagnostic_protocol.md](../../../spec_diagnostic_protocol.md)）として定義した。
3. **Zero-libc ELF 向け `seccomp-bpf` 自動サンドボックス設計計画書の策定**:
   libc の不透明なシステムコールを持たない Proteus Zero-libc ELF の特性を活かし、コンパイラが emit したシステムコールを静的集計して `_start` 直後に `seccomp-bpf` で許可リスト外を遮断する最小実装設計書（[docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)）を作成した。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-31 (Zero-libc / Freestanding ベアメタルランタイム)](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-33-45 (内蔵 Self-SAST / DAST & 堅牢化 C99)](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [DSN-33-46 (内蔵証明検証器 Axiom & 関係等価性検証)](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提・先行 Issue（Closed）:
  - [#1137 (Axiom × AI 自律修復プロトコル統一・`CLAUDE.md` / `AI_AGENT_GUIDE.md` 整備)](1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [#1147 (`.sld` を SSOT とした組み込みライブラリ登録表の自動生成化)](1147-unify-builtin-library-registry-ssot-from-sld.md)
  - [#1183 (関数単位セクション分割 ＆ `--gc-sections` Tree-Shaking 完全有効化)](1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)
- 補足: `DSN-33-47` は既存 Gauche C コードベースコンパイル設計書で使用済みのため、`seccomp-bpf` 自動サンドボックス設計書の番号には **`DSN-33-48`** を割り当てた。

---

## 3. 影響範囲と成果物 / Deliverables

### 新設ファイル
- [x] [src/driver/guide.scm](../../../../src/driver/guide.scm)（`proteus guide` サブコマンド本体・Markdown / S 式フォーマッタ）
- [x] [docs/spec_diagnostic_protocol.md](../../../spec_diagnostic_protocol.md)（`(diagnostic ...)` Protocol v1.0 正式仕様書）
- [x] [docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)（Zero-libc ELF 向け `seccomp-bpf` 自動サンドボックス設計書）
- [x] [tests/compiler/test_proteus_guide.sh](../../../../tests/compiler/test_proteus_guide.sh)（`proteus guide` 全オプション・S 式構文妥当性・不正引数 E2E テスト）

### 変更ファイル
- [x] [src/driver/jit.scm](../../../../src/driver/jit.scm)（`%proteus-dispatch-subcommand` に `"guide"` 分岐を追加）
- [x] [src/driver/cli_common.scm](../../../../src/driver/cli_common.scm)（`cli-print-unified-help` に `guide` 行を追記）
- [x] [src/core/diagnostic.scm](../../../../src/core/diagnostic.scm)（ヘッダコメントに `docs/spec_diagnostic_protocol.md` Protocol v1.0 参照を追記。コード生成影響ゼロ）
- [x] [docs/AI_AGENT_GUIDE.md](../../../AI_AGENT_GUIDE.md)（`proteus guide`・`spec_diagnostic_protocol.md`・`DSN-33-48` 参照追記）
- [x] [CLAUDE.md](../../../../CLAUDE.md)（`proteus guide` クイックコマンド・仕様書/設計書リンク追記）
- [x] [docs/README.md](../../../README.md)（`spec_diagnostic_protocol.md` の目次同期）
- [x] [docs/processes/MNG-01-document_ledger.md](../../../processes/MNG-01-document_ledger.md)（`DSN-33-48` および `spec_diagnostic_protocol.md` の台帳登録・Mermaid 図更新）
- [x] [mk/build.mk](../../../../mk/build.mk)（`INTERP_JIT_DRIVER_SRCS` へ `src/driver/guide.scm` を追加）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk), [Makefile](../../../../Makefile)（`lint_sexpr` 対象へ `src/driver/guide.scm` を追加、`test_proteus_guide` ターゲット登録）

---

## 4. バージョニング方針 / Versioning Policy

Proteus 全体がまだリリースバージョンを付与してリリースされていないため、構造化診断 S 式プロトコル仕様は **`Protocol v1.0`**（`schema-version "1.0"`）として初版策定した。既存の [tests/axiom/test_ai_repair_protocol.scm](../../../../tests/axiom/test_ai_repair_protocol.scm) との完全後方互換を維持するため、`%build-diagnostic-sexpr` 自体は変更せず仕様契約および `proteus guide --format=sexpr` の `schema-version "1.0"` を先に統一した。

---

## 5. 検証結果 / Verification Results

実施ブランチ: `feat/1187-add-proteus-guide-cli-diagnostic-spec-and-seccomp-sandbox-design`

| 検証項目 | 結果 |
| :--- | :--- |
| `make verify_zero_gauche` | PASS |
| `make lint_sexpr` | PASS（537 files balanced） |
| `make test_lint_sexpr` | PASS（27/27） |
| `make test_r7rs_traceability` | PASS（168 `.sld`, 67 `lib/core/*.scm`） |
| `make check_scheme_no_diff` | PASS（0 diff lines, baseline=`7d9f911`） |
| `make -j4 jit cng vm` | PASS（`bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm`） |
| `make test_proteus_guide` | PASS（40 passed, 0 failed; default md = **3,350 bytes**） |
| `make test_ai_repair_protocol` | PASS |
| `./bootstrap.sh` | PASS（`stage2-modular == stage3-modular`, SHA-256: `82d3e199f62d23e2317b8e58b4ccabbd0d136ca3dc0fbd05b676711f5f891710` = `bin/proteus-boot` 完全一致） |
| `make test_fast` | PASS |
| `make test_verify_regression` | PASS（73/73） |
| `bash .githooks/pre-commit` | PASS |
| Markdown 相対リンク・絶対パス・`v1.1` 残留検査 | PASS（0 broken links, 0 absolute paths, 0 `v1.1`） |

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `proteus guide`（既定 Markdown）、`proteus guide --format=sexpr`、および `--topic=all|dialect|libs|commands|diagnostics|selfhost` が実装・動作し、不正引数時に終了コード `1` を返すこと。
- [x] `proteus guide --format=sexpr` の出力が有効な単一 S 式として `read` 可能であり、`--topic=all` の出力が簡潔（実測 3,350 bytes / 約 800〜900 トークン）であること。
- [x] `docs/spec_diagnostic_protocol.md`（Protocol v1.0、型付き `fix-hint` 語彙、`counterexample` 形式、`schema-version "1.0"`）が作成されていること。
- [x] `docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md`（閉世界静的 syscall 集計、`_start` 注入タイミング、`AUDIT_ARCH` 検証、Fail-Closed 規約、`audit --sandbox` CLI 仕様、Phase 2 W^X 拡張）が作成されていること。
- [x] [docs/AI_AGENT_GUIDE.md](../../../AI_AGENT_GUIDE.md)・[CLAUDE.md](../../../../CLAUDE.md)・[docs/README.md](../../../README.md)・[docs/processes/MNG-01-document_ledger.md](../../../processes/MNG-01-document_ledger.md) が相対パスのみで同期更新されていること。
- [x] [tests/compiler/test_proteus_guide.sh](../../../../tests/compiler/test_proteus_guide.sh) が作成され、`Makefile` / `mk/test_compiler.mk` の `test_proteus_guide` ターゲットから実行可能であること。
- [x] 必須品質ゲート一式（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `check_scheme_no_diff`, `./bootstrap.sh`, `jit cng vm`, `test_proteus_guide`, `test_ai_repair_protocol`, `test_fast`, `test_verify_regression`, `pre-commit`）がすべて PASS すること。
