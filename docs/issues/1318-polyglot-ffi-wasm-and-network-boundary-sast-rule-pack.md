---
ID: 1318
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Scheme / Polyglot FFI / Wasm / ネットワーク境界 SAST 対象拡大およびルールパック実装 (ID: 1318)

## 1. 概要 / Summary
現在の Stage 0a `--self-sast --audit-only` はコンパイラ本体（`$(PASSES)`）のみを監査対象としており、高リスク境界である **Polyglot FFI / 外部 `.sld`（`define-foreign`・`define-foreign-callback`）**、**ネットワーク／プロセス標準ライブラリ（`lib/proteus/net/`・`lib/proteus/process.sld`）**、および **Wasm32 0-import 境界** が SAST 対象外となっている。

SAST 監査対象をこれら境界領域へ拡大し、[Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) のルールエンジン上で専用ルールパックを実装する。

対象ルール群：
- `SAST-FFI-001-SLICE-LEN`（`bv-slice` 長さ引数が実長を超え得る未検証経路・CWE-125/787）
- `SAST-FFI-002-GC-RAW-PTR`（Moving GC 下で `c-ptr` 生ポインタを GC 誘発操作跨ぎで保持・CWE-416）
- `SAST-FFI-003-EVAL-SHELL`（未検証入力の `eval` / シェル経由コマンド連結・CWE-78/94）
- `SAST-WASM-001-IMPORT-LEAK`（0-import / `wasm-codegen-preview` 対象での未許可ホスト import 混入・CWE-284）
- `SAST-NET-001-UNBOUNDED-READ`（`lib/proteus/net/` での上限なしソケット／HTTP ヘッダ読込・CWE-400）

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§10.1, §10.2）
  - [Issue #1306 (Polyglot ドライバ統合・Wasm32 Dual-Mode・Phase F3 コールバック)](./closed/1000-1499/1306-polyglot-driver-unification-wasm32-dual-mode-and-f3-callbacks.md)
  - [Issue #1316 (宣言的 S 式 SAST ルールベースエンジン基盤)](./1316-declarative-sast-rule-engine-and-external-rule-packs.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sast.scm](../../src/core/sast.scm)
- [ ] [011_polyglot_ffi.scm](../../src/frontends/scheme/011_polyglot_ffi.scm)
- [ ] [124b_lir_foreign_call.scm](../../src/lir/124b_lir_foreign_call.scm)
- [ ] [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [tcp.sld](../../lib/proteus/net/tcp.sld)
- [ ] [http.sld](../../lib/proteus/net/http.sld)
- [ ] [process.sld](../../lib/proteus/process.sld)
- [ ] [test_self_sast.scm](../../tests/compiler/test_self_sast.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1318-polyglot-wasm-net-sast-rules`

> （`polish-issue` フェーズで詳細化予定）

1. [Issue #1316](./1316-declarative-sast-rule-engine-and-external-rule-packs.md) のルールパックとして `SAST-FFI-001〜003`・`SAST-WASM-001`・`SAST-NET-001` を定義する。
2. `lib/proteus/net/`・`lib/proteus/process.sld`・Polyglot 外部 `.sld` を監査対象ターゲットへ追加し、既存正当コードに誤検知が発生しないよう境界契約を確認する。
3. 違反時に SARIF 2.1.0 および `fix-hint`（例：`process-exec` への置換、`bv-slice` 事前長検査、明示読込上限追加）を出力するテストを整備する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `SAST-FFI-001〜003`・`SAST-WASM-001`・`SAST-NET-001` が実装され、正例/負例テストが PASS すること
- [ ] `lib/proteus/net/`・`lib/proteus/process.sld`・Polyglot 境界に対する監査で既存コード違反・誤検知が 0 件であること
- [ ] `make test_self_sast`・`make verify_kernel_boundary`・`make verify_wasm_stubs_parity`・`make lint_sexpr`・`BOOTSTRAP_JOBS=2 ./bootstrap.sh` が PASS すること
