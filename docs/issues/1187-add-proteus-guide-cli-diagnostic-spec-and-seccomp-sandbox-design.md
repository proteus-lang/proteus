---
ID: 1187
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] AI 自己記述ガイド CLI（`proteus guide`）・構造化診断 S 式プロトコル v1.1 規約 ＆ Zero-libc ELF 向け `seccomp-bpf` 自動サンドボックス設計計画 (ID: 1187)

## 1. 概要 / Summary

先行 [Issue #1137](closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md) で整備された外部向け [CLAUDE.md](../../CLAUDE.md)・[AI_AGENT_GUIDE.md](../AI_AGENT_GUIDE.md)・[diagnostic.scm](../../src/core/diagnostic.scm) を土台とし、AI コーディングエージェントの自己修復精度とトークン効率、および Zero-libc ELF の信頼性基盤を強化する以下の 3 項目を一括整備する。

1. **AI 自己記述ガイド CLI（`proteus guide`）のプロトタイプ実装**:
   最小トークン（目安 800〜1,200 tokens）で「対応 R7RS/SRFI ライブラリ」「Proteus 独自拡張・自己ホスティング制約」「推奨コマンド・終了コード規約・品質ゲート」を CLI から構造化出力（Markdown / S 式）する。
2. **構造化診断 S 式 `(diagnostic ...)` Protocol v1.1 規約の正式策定**:
   既存の `%build-diagnostic-sexpr` 出力との後方互換を維持しつつ、AI の自動修正を誘導する型付き `fix-hint` パッチ語彙・再現可能な `counterexample` 標準形式・`schema-version` を正式仕様書（`docs/spec_diagnostic_protocol.md`）として定義する。
3. **Zero-libc ELF 向け `seccomp-bpf` 自動サンドボックス設計計画書の策定**:
   libc の不透明なシステムコールを持たない Proteus Zero-libc ELF の特性を活かし、コンパイラが emit したシステムコールを静的集計して `_start` 直後に `seccomp-bpf` で許可リスト外を遮断する最小実装設計書（`docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md`）を作成する。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
  - [DSN-33-31 (Zero-libc / Freestanding ベアメタルランタイム)](../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [DSN-33-45 (内蔵 Self-SAST / DAST & 堅牢化 C99)](../designs/DSN-33-45-proteus_embedded_sast_dast_and_hardened_c99_architecture.md)
  - [DSN-33-46 (内蔵証明検証器 Axiom & 関係等価性検証)](../designs/DSN-33-46-proteus_embedded_proof_verifier_and_relational_equivalence_architecture.md)
- 前提・先行 Issue（Closed）:
  - [#1137 (Axiom × AI 自律修復プロトコル統一・`CLAUDE.md` / `AI_AGENT_GUIDE.md` 整備)](closed/1000-1499/1137-unify-axiom-ai-repair-protocol-and-cogen-differential-oracle.md)
  - [#1147 (`.sld` を SSOT とした組み込みライブラリ登録表の自動生成化)](closed/1000-1499/1147-unify-builtin-library-registry-ssot-from-sld.md)
  - [#1183 (関数単位セクション分割 ＆ `--gc-sections` Tree-Shaking 完全有効化)](closed/1000-1499/1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)
- 補足: `DSN-33-47` は既存 Gauche C コードベースコンパイル設計書で使用済みのため、`seccomp-bpf` 自動サンドボックス設計書の番号には **`DSN-33-48`** を割り当てる。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新設予定ファイル
- [ ] `src/driver/guide.scm`（新設：`proteus guide` サブコマンド本体・Markdown / S 式フォーマッタ）
- [ ] `docs/spec_diagnostic_protocol.md`（新設：`(diagnostic ...)` Protocol v1.1 正式仕様書）
- [ ] `docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md`（新設：Zero-libc ELF 向け `seccomp-bpf` 自動サンドボックス設計書）
- [ ] `tests/compiler/test_proteus_guide.sh`（新設：`proteus guide` 全オプション・S 式構文妥当性・不正引数 E2E テスト）

### 変更対象ファイル
- [ ] [src/driver/jit.scm](../../src/driver/jit.scm)（`%proteus-dispatch-subcommand` に `"guide"` 分岐を追加）
- [ ] [src/driver/cli_common.scm](../../src/driver/cli_common.scm)（必要に応じヘルプ一覧・`guide` 引数補助を追記）
- [ ] [src/core/diagnostic.scm](../../src/core/diagnostic.scm)（Protocol v1.1 の任意後方互換フィールド `schema-version` 追記検討・コメント整合）
- [ ] [docs/AI_AGENT_GUIDE.md](../AI_AGENT_GUIDE.md)（`proteus guide` と `docs/spec_diagnostic_protocol.md` への参照追記）
- [ ] [CLAUDE.md](../../CLAUDE.md)（`proteus guide` クイックコマンド追記）
- [ ] [docs/README.md](../README.md)（新設仕様書・設計書 2 本の目次同期）
- [ ] [docs/processes/MNG-01-document_ledger.md](../processes/MNG-01-document_ledger.md)（`DSN-33-48` および `spec_diagnostic_protocol.md` の台帳登録）
- [ ] [mk/build.mk](../../mk/build.mk)（`INTERP_JIT_DRIVER_SRCS` へ `src/driver/guide.scm` を追加）
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk), [Makefile](../../Makefile)（`lint_sexpr` 対象リストへ `src/driver/guide.scm` を追加、`test_proteus_guide` ターゲット登録）

### 参照対象ファイル（`seccomp-bpf` 設計調査元）
- [src/backends/x86_64/140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)（`_start` / `sys_arch_prctl` / `sys_mmap` / `sys_clock_gettime`）
- [src/backends/x86_64/141_backend_x86_gc.scm](../../src/backends/x86_64/141_backend_x86_gc.scm)（`sys_write` / `sys_exit` / `sys_madvise` / `sys_mremap` / `sys_clock_gettime`）
- [src/backends/x86_64/142_backend_x86_freestanding.scm](../../src/backends/x86_64/142_backend_x86_freestanding.scm)（`sys_read` / `sys_write`）
- [src/backends/aarch64/150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm)（AArch64 `svc #0` 経路）
- [src/lir/129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)（`lir-compile-raw-syscall` / `(%syscall)` 生成元）
- [lib/core/posix.scm](../../lib/core/posix.scm)（stdlib POSIX syscall ラッパ群）
- [scripts/gen_lib_registry_core.scm](../../scripts/gen_lib_registry_core.scm)（SLD SSOT ライブラリ一覧連携先）
- [scripts/lint_sexpr.scm](../../scripts/lint_sexpr.scm)（自己ホスティング S 式制約）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1187-add-proteus-guide-cli-diagnostic-spec-and-seccomp-sandbox-design`

> **制約**: `src/driver/guide.scm` を含む全 `.scm` 変更は `scripts/lint_sexpr.scm` 規約（2 引数 `+` / `*`、`car`/`cdr` 第一級利用禁止、Zero Gauche 依存）を遵守する。また `proteus guide` はコンパイラ本体を起動せず `jit.scm` 経路で即応答させ、既存のネイティブコード生成には一切差分を与えない（`make check_scheme_no_diff` 0 diff）。

### 4.1 `proteus guide` サブコマンドのプロトタイプ実装（`src/driver/guide.scm`, `src/driver/jit.scm`, `src/driver/cli_common.scm`）

1. **モジュール構成・CLI ディスパッチ接続**:
   - `src/driver/guide.scm`（新設）に以下の関数を定義する：
     - 公開エントリ: `proteus-run-guide-cli`（終了コード `0` または `1` を返却）
     - 引数解析: `%guide-parse-args`
     - レンダラ: `%guide-render-markdown` / `%guide-render-sexpr`
     - 静的トピックデータ: `dialect` / `libs` / `commands` / `diagnostics` / `selfhost`
   - [src/driver/jit.scm](../../src/driver/jit.scm) line 2090 付近の `%proteus-dispatch-subcommand` に `(string=? sub "guide")` 分岐を追加し、外部コンパイラプロセスを `exec` せず同一プロセス内で `(exit (proteus-run-guide-cli rest))` と即応答（目標 `< 50 ms`）する。
   - [mk/build.mk](../../mk/build.mk) line 564 の `INTERP_JIT_DRIVER_SRCS` に `src/driver/guide.scm` を追加し、[mk/test_compiler.mk](../../mk/test_compiler.mk) line 5 の `lint_sexpr` 対象リストにも登録する。
   - `guide` サブコマンド専用のオプション解析を実装する：
     - `--format=md|sexpr`（既定: `md`）
     - `--topic=all|dialect|libs|commands|diagnostics|selfhost`（既定: `all`）
     - `--help` / `-h`
   - 未知フラグや不正な `--format` / `--topic` 値はホワイトリスト検証で拒否し、終了コード `1` で終了する（CWE-20）。
2. **トークンバジェット設計**:
   - `--topic=all` の既定出力を **約 800〜1,200 トークン以内** に収める高密度構成とし、エージェントが 1 回のツール呼び出しで必要情報を欠落なく取得できるようにする。
   - 特定分野のみ必要な場合は `--topic=<name>` でさらにトークン消費を削減する。
3. **収録コンテンツ（SSOT 整合）**:
   - **`dialect`**: R7RS-small 準拠状況、数値タワー／継続／マクロの注意点、Proteus 独自拡張（`define-export`, `(proteus workbench)`, `(proteus axiom ...)`, `(proteus synapse ...)`）。
   - **`selfhost`**: 自己ホスティング制約（2 引数 `+` / `*`、第一級 `car`/`cdr` 禁止、`case-lambda` / 可変長制約、`make lint_sexpr`、`make check_scheme_no_diff` による C99 最適化分離ルール）。
   - **`libs`**: 利用可能な `(scheme ...)` / `(srfi ...)` / `(proteus ...)` ライブラリ一覧（[gen_lib_registry_core.scm](../../scripts/gen_lib_registry_core.scm) の SLD SSOT と整合する決定論的リスト）。
   - **`commands`**: `proteus run` / `build` / `cogen --verify-oracle` / `verify superopt` / `export` の最短レシピ、および必須品質ゲートコマンド（`make verify_zero_gauche lint_sexpr test_fast`）。
   - **`diagnostics`**: 統一 S 式診断 `(diagnostic ...)` の要点、型付き `fix-hint` 語彙、終了コード規約（`0..4`）。
4. **S 式出力フォーマット（`--format=sexpr`）**:
   - 返却値を単一の valid S 式 `(proteus-guide (schema-version "1.0") (topic <sym>) (sections ...))` とし、Scheme / Lisp / 軽量パーサでそのまま `read` 可能にする。

### 4.2 構造化診断 S 式 `(diagnostic ...)` Protocol v1.1 規約（`docs/spec_diagnostic_protocol.md`, `src/core/diagnostic.scm`）

1. **スキーマ定義（後方互換維持）**:
   - 既存 [diagnostic.scm](../../src/core/diagnostic.scm) の `%build-diagnostic-sexpr` を正典ベースとし、`schema-version` フィールドを追加（任意・後方互換）：
     - **必須フィールド**: `code`, `cwe`, `level`, `location`, `message`, `notes`, `help`
     - **標準拡張フィールド**: `schema-version`（`"1.1"`）, `phase`, `dual-span`, `ast-path`, `counterexample`, `fix-hint`
2. **型付き `fix-hint` パッチ語彙の標準化**:
   - 自由文ではなく、AI エージェントが機械的に検証・適用できる最小アクション集合を定義する：
     - `(patch (replace-span (file "...") (line N) (col M) (end-col K) (text "...")) (rationale "..."))`
     - `(patch (insert-before (file "...") (line N) (col M) (text "...")) (rationale "..."))`
     - `(patch (rewrite-call (from <sexpr>) (to <sexpr>)) (rationale "..."))`
     - `(patch (remove-op (op <sym>)) (rationale "..."))`
     - `(patch (reject-candidate (reason <sym>)) (rationale "..."))`
     - `(patch (inspect (target <sym>)) (rationale "..."))`
3. **再現可能 `counterexample` 標準構造**:
   - Axiom BV ソルバ・Cogen 差動オラクル・将来の SRFI-252 PBT で共通利用できる形式を策定する：
     ```scheme
     (counterexample
       (inputs ((k1 . v1) (k2 . v2)))
       (expected <val>)
       (actual <val>)
       (repro-cmd "./bin/proteus ..."))
     ```
4. **段階的カバレッジ拡張ロードマップ**:
   - Phase 1（現行済）: Axiom / Cogen `--verify-oracle`
   - Phase 2: `scripts/lint_sexpr_core.scm` の自己ホスティング違反（例: `(+ a b c)` → `rewrite-call`）
   - Phase 3: Self-SAST（`src/core/sast.scm`）
   - Phase 4: フロントエンド構文／未定義シンボルエラー
5. **実装反映（最小差分・後方互換確認ポイント）**:
   - [src/core/diagnostic.scm](../../src/core/diagnostic.scm) line 695 の `%build-diagnostic-sexpr` を変更する場合は、既存の `tests/axiom/test_ai_repair_protocol.scm` の S 式アサーション（必須キー順序・`code`/`cwe`/`level`/`location`/`message`/`notes`/`help`/`phase`/`counterexample`/`fix-hint`）と完全互換を維持すること。
   - Protocol v1.1 の `schema-version` 出力はオプトインまたは既存パーサ互換を確認した上で最小限に留め、仕様書（`docs/spec_diagnostic_protocol.md`）を先行確定させる。

### 4.3 Zero-libc ELF 向け `seccomp-bpf` 自動サンドボックス設計書（`docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md`）

設計書は以下の 6 章構成とする：
1. **目的と閉世界（Closed-World）前提**: Zero-libc ELF ならではの利点と脅威モデル。
2. **2 系統の静的 Syscall 集計アルゴリズム**（LIR `(%syscall)` 定数伝播 ＋ `--gc-sections` 到達可能スタブ集合）。
3. **`_start` 注入タイミングと cBPF 命令列設計**（`prctl` / `seccomp` 呼出順序と `.rodata` レイアウト）。
4. **Fail-Closed 規約・`SECCOMP-DYNAMIC-SYSCALL` 診断・バイパス防御**（`AUDIT_ARCH` 検証・違反時アクション）。
5. **CLI 仕様**（`proteus audit --sandbox` / `proteus build --seccomp-sandbox`）。
6. **Phase 2 引数レベル W^X 制約・AArch64 対応・テスト計画**。

詳細要件：

1. **閉世界（Closed-World）静的 Syscall 集計パス**:
   - **収集ソース A（ユーザー／stdlib）**: LIR `(%syscall)` 命令（[129_lir_primitives.scm](../../src/lir/129_lir_primitives.scm)）直前の基本ブロック内定数伝播により、syscall 番号（x86-64: `%ret`/`rax`、AArch64: `x8`）を抽出する。
   - **収集ソース B（到達可能ランタイム／GC／起動スタブ）**: [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm)・[141_backend_x86_gc.scm](../../src/backends/x86_64/141_backend_x86_gc.scm)・[142_backend_x86_freestanding.scm](../../src/backends/x86_64/142_backend_x86_freestanding.scm)（および AArch64 相当）から、Issue #1183 の関数単位セクション分割・`--gc-sections` 生存シンボル集合と連動して実際に到達可能な syscall 番号テーブルのみを集計する。
   - **Fail-Closed 原則**: 非定数（動的）な syscall 番号を検出した場合は許可リストを黙って緩めず、診断 **`SECCOMP-DYNAMIC-SYSCALL`**（終了コード `3`）で拒否する。明示 `--allow-syscall=<num>` 指定時のみ許可リストへ追加可能とする。
2. **`_start` における注入タイミング**:
   - [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm) の `_start` で、`arch_prctl(ARCH_SET_FS)`（158）による TLS 初期化および `argc`/`argv`/`envp` 取得の**直後**、かつ `scheme_entry` 呼出の**直前**に cBPF フィルタを適用する。
   - これにより、起動時専用の `arch_prctl` 自体を実行フェーズの許可リストから除外できる。
3. **純粋アセンブリによる cBPF フィルタ構造とバイパス防御**:
   - `.rodata` にコンパイル時生成の `struct sock_filter[]` と `struct sock_fprog` を配置する。
   - `prctl(PR_SET_NO_NEW_PRIVS=38, 1, 0, 0, 0)`（非特権ユーザー・コンテナ内で `CAP_SYS_ADMIN` 不要）→ `seccomp(SECCOMP_SET_MODE_FILTER=1, 0, &fprog)`（x86-64: `317` / AArch64: `277`）の順に呼び出す。失敗時は即 `exit_group(126)`（Fail-Closed）。
   - **アーキテクチャ検証必須化**: フィルタ先頭で `seccomp_data.arch == AUDIT_ARCH_X86_64 (0xC000003E)`（AArch64 は `0xC00000B7`）を必ず検査し、32-bit `int 0x80` や x32 ABI ビットによる syscall 番号すり替え攻撃を遮断する。
   - 違反時アクションは既定 `SECCOMP_RET_KILL_PROCESS`、監査用途向けに `--sandbox=log` / `--sandbox=errno` を設計に含める。
4. **CLI 表面・監査出力**:
   - `proteus audit --sandbox <file.scm> [--diag-format=sexpr]`: 静的抽出した許可 syscall 一覧（番号・名称・発生元関数・動的 syscall の有無）を監査出力。
   - `proteus build --seccomp-sandbox <file.scm>`: 次フェーズ実装時の自動 cBPF 埋め込みビルドオプション仕様。
5. **Phase 2 引数レベル制約の拡張設計**:
   - 純粋計算 DSL バイナリにおいて、`write` の `fd` を `{1, 2}` に限定するルールや、`mmap`/`mprotect` での `PROT_EXEC` 付与を禁止する W^X 強制フィルタの拡張設計を併記する。

### 4.4 脅威モデルとセキュリティ要件

- **CWE-20（不適切な入力検証）**: `proteus guide` の `--format` / `--topic` は厳格なホワイトリスト検証とし、未知引数は終了コード `1` で拒否する。
- **CWE-400（無制御なリソース消費）**: `proteus guide` 出力は固定・有限かつ低トークン上限を維持し、動的ファイル読込・再帰走査を無制限に行わない。
- **CWE-250 / CWE-284（最小権限違反・権限昇格）**: `seccomp-bpf` 設計では `PR_SET_NO_NEW_PRIVS` 必須化、`AUDIT_ARCH` 先頭検査、動的 syscall の Fail-Closed 拒否（`SECCOMP-DYNAMIC-SYSCALL`, exit `3`）、およびフィルタ適用失敗時 `exit_group(126)` を必須要件とする。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `proteus guide`（既定 Markdown）、`proteus guide --format=sexpr`、および `--topic=all|dialect|libs|commands|diagnostics|selfhost` が実装・動作し、不正引数時に終了コード `1` を返すこと。
- [ ] `proteus guide --format=sexpr` の出力が有効な単一 S 式として `read` 可能であり、`--topic=all` の出力が簡潔（目安 800〜1,200 トークン以内）であること。
- [ ] `docs/spec_diagnostic_protocol.md`（Protocol v1.1、型付き `fix-hint` 語彙、`counterexample` 形式、`schema-version`）が作成されていること。
- [ ] `docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md`（閉世界静的 syscall 集計、`_start` 注入タイミング、`AUDIT_ARCH` 検証、Fail-Closed 規約、`audit --sandbox` CLI 仕様、Phase 2 W^X 拡張）が作成されていること。
- [ ] [docs/AI_AGENT_GUIDE.md](../AI_AGENT_GUIDE.md)・[CLAUDE.md](../../CLAUDE.md)・[docs/README.md](../README.md)・[docs/processes/MNG-01-document_ledger.md](../processes/MNG-01-document_ledger.md) が相対パスのみで同期更新されていること。
- [ ] `tests/compiler/test_proteus_guide.sh` が作成され、`Makefile` / `mk/test_compiler.mk` の `test_proteus_guide` ターゲットから実行可能であること。
- [ ] 以下の必須品質ゲートがすべて PASS すること:
  - [ ] `make verify_zero_gauche`
  - [ ] `make lint_sexpr` & `make test_lint_sexpr`
  - [ ] `make test_r7rs_traceability`
  - [ ] `make check_scheme_no_diff`（0 diff）
  - [ ] `./bootstrap.sh`（3-stage `stage2 == stage3` ビット完全一致）
  - [ ] `make -j4 jit cng vm`
  - [ ] `make test_proteus_guide`
  - [ ] `make test_ai_repair_protocol`
  - [ ] `make test_fast`
  - [ ] `bash .githooks/pre-commit`
