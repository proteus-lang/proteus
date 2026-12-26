---
ID: 1088
種別: Feature
優先度: Low
ステータス: Closed
---

# [FEAT/ENH] proteus-cng / Tier-1 JIT 向け軽量ベースライン・コンパイル経路（Fast-Compile Tier）導入 (ID: 1088)

## 1. 概要 / Summary

現在、`proteus-cng` および `--mode=tiered` の Tier-1 JIT スラブ生成は AOT コンパイラ向けの重量フロントエンド／アセンブリ文字列経由パスを通過しているため、コールドコンパイル時の所要時間（`build/compiler_r7rs_expanded.scm` で `~54.6–57.2 s`）およびピークメモリ使用量（Peak RSS `2.35–2.41 GB`、`code-bytes ~13.4 MB`）が大きい。

コードベース精査により、以下の 3 点が主要ボトルネックとして特定された：

1. **コールド CNG / Tier-1 でもフル `cp0-optimize` を実行 ([compile_and_go.scm](../../../../src/driver/compile_and_go.scm))**:
   - `%cng-compile-forms-to-asm-lines-with-fenv` が Whole-Module CNG (`r7rs-frontend-compile-to-core-anf`) でも Tier-1 (`*cng-tier1-fast-compile*`) でも常に [050_cp0.scm](../../../../src/frontends/scheme/050_cp0.scm) の `cp0-optimize`（`cp0-inline-accessors` + 固定点 `cp0-opt` + `dce-letrec`）を実行している。なお [pass_manager.scm](../../../../src/core/pass_manager.scm) 上では `pass-050-cp0` は既に `opt-level = 1`, `mandatory? = #f` であり、必須パスではない。
2. **文字列行リスト経由のアセンブリ再パース ([140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm) → [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm))**:
   - `compile_and_go.scm` が `(*emit-structured-mode* = #f)` を強制するため、`emit-x86-64` が約 150 万行以上の Intel 構文テキスト行を `lines-box` に蓄積し、`assemble-x86-lines-core-with-externs-relocs` が全行に対して `asm-expand-numeric-local-labels`・`asm-strip-comment`・`asm-trim-string`・`asm-tokenize-line`・オペランド文字列再パースを実行している。さらに `asm-lines` と Pass 1 の `text-ops` バイト表現リストが同時にヒープ上に滞留し、Peak RSS を押し上げている。
3. **2 層止まりの Tiered JIT（Tier-2 最適化昇格の欠如） ([bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm), [bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm))**:
   - 現行の `proteus --mode=tiered` は `Tier-0 VM → Tier-1 CNG`（`x86-peephole` 無効・LIR 最適化なし）の 2 層のみで、`vm-proto`（13 スロット）に Tier レベルおよび Tier-1 実行回数カウンタが存在しない。極めてホットな関数に対して [131_lower_managed_dialect.scm](../../../../src/lir/131_lower_managed_dialect.scm) + [133_lir_peephole.scm](../../../../src/lir/133_lir_peephole.scm)（`lir-peephole-optimize`: 定数畳み込み、ウィンドウ覗き穴、スタックスロット転送、CFG 広域 DSE、Linear-Scan レジスタ割付 `pass-133f`、レジスタ統合 `pass-133g`）+ `x86-peephole` を適用する Tier-2 昇格経路が未実装である。

本 Issue では以下を実装し、コールドコンパイル速度・RSS の大幅改善と真の 3 層実行階層（`Tier-0 VM → Tier-1 Fast CNG → Tier-2 Opt CNG`）を確立する：
1. **構造化直接マシンコード・ストリーミング経路**: `140d_x86_emit.scm` の `*emit-structured-mode*` 完全対応（`%ir-inst` / `%ir-lbl` / `%ir-align` / `%ir-sec`）＋ `144a_x86_assembler.scm` のストリーミング機械語直接エンコード（テキスト生成／トークン化ゼロ）。
2. **Fast-Compile Baseline Tier (`--cng-tier=fast|opt|auto`)**: `cp0-optimize` および重量最適化を省略するベースラインコンパイル経路を `compile_and_go.scm` / `cli_common.scm` / `jit.scm` に導入し、[Issue #1087](1087-implement-persistent-relocatable-slab-cache-ucng.md) の `.ucng` キャッシュと tier 単位で安全に分離連携する。
3. **3 層 Tiered JIT (`VM → Tier-1 Fast CNG → Tier-2 Opt CNG`)**: `Tier-1` には Fast Baseline を用いて昇格遅延を極小化し、`--tier2-threshold` 到達後に `lower-managed-dialect` + `lir-peephole-optimize` + `x86-peephole` による Tier-2 最適化スラブへ安全に昇格させる。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [Issue #1077: `bin/proteus-cng` Whole-Module ＆ バッチブートストラップ](1077-implement-whole-module-cng-batch-bootstrap-to-beat-gauche.md)
  - [Issue #1078: Tiered JIT 昇格カバレッジ拡大](1078-expand-tiered-jit-promotion-coverage-for-bootstrap-compiler.md)
  - [Issue #1087: `.ucng` 永続化リロケータブル・スラブキャッシュ](1087-implement-persistent-relocatable-slab-cache-ucng.md)
  - [Issue #1124: Bytevector / 文字列 / SRFI ホスト呼び出し関数の Tier-1 JIT 昇格拡大](1124-expand-tiered-jit-tier1-promotion-for-bytevector-string-and-srfi.md)
  - [Issue #1130: `Proteus tiered` / `Proteus vm` の M2 並行 HTTP/1.1 スループット ＆ RSS 改善](../../1130-optimize-tiered-jit-and-vm-m2-concurrent-http-throughput-and-rss.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [140d_x86_emit.scm](../../../../src/backends/x86_64/140d_x86_emit.scm) — `*emit-structured-mode* = #t` 時の全命令・疑似命令（`%ir-inst` / `%ir-lbl` / `%ir-align` / `%ir-sec` / `x86-asm-opnd->ir` + `[rip + sym]` 直接構造化、シンボルニーモニック化、プレアロケート済みレジスタ定数）実装（`*emit-structured-mode* = #f` 時の AOT テキスト出力は完全不変）
- [x] [140e_x86_runtime_stubs.scm](../../../../src/backends/x86_64/140e_x86_runtime_stubs.scm) — `emit-x86-asm-program-prologue` / `emit-x86-asm-program-epilogue` 抽出および `gc-mode` 引数受け渡し整合
- [x] [144a_x86_assembler.scm](../../../../src/backends/x86_64/144a_x86_assembler.scm) — 構造化アイテム高速経路＋140d シンク直結ストリーミング・ネイティブアセンブラ（`make-x86-streaming-assembler` / `x86-stream-feed!` / `x86-stream-finalize!`、live-base および `'relocatable` 両対応、CWE-400 サイズ上限逐次監視）
- [x] [140_backend_x86_64.scm](../../../../src/backends/x86_64/140_backend_x86_64.scm) — 関数単位ストリーミング lowering/emit (`emit-x86-64-streaming`) 追加（AOT 経路の出力完全不変）
- [x] [072_r7rs_frontend_ssot.scm](../../../../src/frontends/scheme/072_r7rs_frontend_ssot.scm) — `cp0-optimize` を省略する `r7rs-frontend-compile-to-core-anf-fast` 追加および空マクロ環境マップ回避最適化
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm) ＆ [module_header.scm](../../../../src/core/module_header.scm) — 新規公開フロントエンド／バックエンド／ストリーミングアセンブラ API のモジュールヘッダ宣言追加
- [x] [compile_and_go.scm](../../../../src/driver/compile_and_go.scm) — `*cng-compile-tier*`（`'fast` / `'opt`）、Fast Baseline vs Opt コンパイル経路分離、構造化ストリーミングスラブ構築、`%cng-promote-vm-proto-tier2!`、旧 Tier-1 スラブ安全遅延解放（`%cng-retire-tier1-slab!` / `cng-close-session!`）、15 スロット `vm-proto` 長チェック更新
- [x] [cli_common.scm](../../../../src/driver/cli_common.scm) — `--cng-tier=fast|opt|auto`、`--tier2-threshold <N>`、`PROTEUS_CNG_TIER` フェイルクローズ検証・ヘルプ追記
- [x] [jit.scm](../../../../src/driver/jit.scm) — `--cng-tier` / `--tier2-threshold` 配線、`*vm-tier2-promoter*` 登録、`--stats` 出力拡張（`tier=fast|opt`, `tier2-promotions=`, `tier2-dispatches=`）、`.ucng` fast/opt フラグおよびキー分離連携
- [x] [ucng_cache.scm](../../../../src/driver/ucng_cache.scm) — `.ucng` ヘッダ `flags` bit 2（`4` = `*ucng-flag-fast-tier*`）追加・`(< 8)` フラグ検証・ソースキーへのコンパイル層識別子混入（`ucng-compute-source-key-sha256*-with-tier`）
- [x] [bytecode_isa.scm](../../../../src/vm/bytecode_isa.scm) — `vm-proto` 15 スロット化（スロット 13: `tier-level`、スロット 14: `tier1-dispatches`）、アクセサ／ミューテータ・`vm-proto?` 長検査更新
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm) — `*vm-tier2-promoter*` / `*vm-tier2-threshold*` / `*vm-tier2-promotions*` / `*vm-tier2-dispatches*`、インライン `OP_CALL` / `OP_TAILCALL` ＆ `%vm-try-tier1-call` での Tier-2 昇格遷移、`GSET`/`GDEF` 推移無効化の Tier-1/Tier-2 両対応
- [x] [test_fast_baseline_tier.sh](../../../../tests/jit/test_fast_baseline_tier.sh)（新規）、[test_runtime.mk](../../../../mk/test_runtime.mk) — `test_fast_baseline_tier` ターゲット追加（Groups 1–5、36 アサーション全 PASS）；`bytecode_compiler.scm`・`test_bootstrap_diagnostics.sh` は既存互換のまま回帰検証完了

---

## 4. セキュリティ脅威分析・防御要件 / Threat Model & Security Requirements

| CWE / 分類 | 脅威シナリオ | 必須対策 / 不変条件 |
| :--- | :--- | :--- |
| **CWE-416**<br>Use-After-Free on Tier-1 → Tier-2 Slab Swap | 再帰呼出やコールバックの途中で Tier-1 関数が Tier-2 へ昇格した際、旧 Tier-1 スラブを即座に `sys-munmap` すると、戻りアドレスが解放済みページを指し SIGSEGV / UAF を起こす。 | `vm-proto-set-tier1-entry!` でポインタを差し替える際、旧 Tier-1 スラブは即時 `sys-munmap` **せず** セッション管理リスト（`*cng-retired-slabs*` またはセッションキャッシュ）に保持し、`cng-close-session!` で一括解放する。 |
| **W^X 違反 / メモリリーク** | ストリーミングアセンブラが途中失敗・例外・サイズ超過を起こした際、`RW` `mmap` スラブが解放されずリークする、あるいは `RWX` 状態が残る。 | `sys-mmap-32bit` (`RW`) → 命令バイト書込・リロケーション完了後に `sys-mprotect(..., 5)` (`RX`) へ厳格遷移（`W+X` 禁止）。全てのエラーパス・`guard` 節で確実に `sys-munmap` を実行する。 |
| **CWE-400**<br>リソース枯渇・無限再昇格 | 巨大な関数でストリーミングバッファが肥大化する、あるいは Tier-2 昇格失敗後に毎回コンパイルを再試行して CPU/メモリを枯渇させる。 | ストリーミング中も `cng-max-code-bytes` / `cng-max-slab-bytes` 境界を逐次検査し超過時は即停止する。Tier-2 昇格失敗時は `tier-level` を恒久的に `'tier2-disabled` に設定し（既存の健全な Tier-1 実行は維持）、再試行を防ぐ。`--cng-tier`・`--tier2-threshold`・`PROTEUS_CNG_TIER` はフェイルクローズ検証する。 |
| **CWE-787 / CWE-119 / CWE-829**<br>引数バッファ・外部シンボル解決 | Fast Tier や Tier-2 昇格で `*cng-tier1-arg-buf*` の境界チェックや `*cng-host-export-map*` / `*cng-tier1-unsafe-host-externs*` チェックが抜けると、バッファ溢れや任意外部関数呼出・`call/cc` スタック破損に繋がる。 | `0 <= argc <= 8` チェック、`host-extern-symbol?` 許可リスト、`*cng-tier1-unsafe-host-externs*` 拒否リストを Tier-1/Tier-2 共通ゲートで強制し、ストリーミングアセンブラでも未解決外部シンボル（`%asm-unresolved-symbol`）・32-bit 変位溢れ（`%asm-reloc-overflow`）を厳格拒否する。 |
| **CWE-345**<br>`.ucng` キャッシュ層衝突・改ざん | `--cng-tier=fast` と `opt` が同一パスに同じキャッシュ名を生成し、意図しない最適化層のスラブを誤ロードする。あるいは不正フラグ値を通過させる。 | `.ucng` ソースキー計算（`ucng-compute-source-key-sha256*`）にコンパイル層（`fast` / `opt`）を混入させてファイル名を分離し、`.ucng` ヘッダ `flags` bit 2 (`4`) に fast-tier ビットを記録、未知フラグビットはフェイルクローズで拒否する。 |
| **CWE-703**<br>意味論的等価性・再定義無効化漏れ | `cp0-optimize` 省略や `lir-peephole-optimize` 適用により R7RS 意味論が変化する、あるいは `GSET`/`GDEF` 実行時に Tier-2 スラブが無効化されない。 | Tier-1 / Tier-2 ともに推移的 callee・ホスト外部参照を含む場合は `vm-tier1-register-transitive-proto!` へ登録し、`GSET`/`GDEF` 時に両方とも確実に無効化する。全 923 R7RS テストおよび `cmp -s` で等価性を検証する。 |
| **セルフホスト制約 ＆ AOT 不変性** | 3 引数 `+`/`*` や非許容構文の混入、または AOT コンパイラの出力 `.s` 変化。 | `scripts/lint_sexpr.py`（全対象ファイル）と `make verify_zero_gauche`、`make check_scheme_no_diff`（AOT `.s` 差分 0）を絶対ゲートとする。 |

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1088-add-fast-baseline-codegen-tier-for-proteus-cng-and-jit`

### Phase 0: コールドコンパイル内訳計測（ベースラインプロファイル確立）
1. `build/compiler_r7rs_expanded.scm`・`build/compiler_driver_in.scm`・`lib/list.scm` を対象に、`bin/proteus-cng --cng-whole-module --stats` 実行時の区間別時間・ピーク RSS（フロントエンド展開/`cp0-optimize`・ANF/Closure/LIR 生成・`140d` 行出力・`144a` Pass 1/Pass 2 アセンブル・GC 回収回数）を計測し、実測ベースライン表を作成する。

### Phase 1: ゼロテキスト・ストリーミング構造化 x86-64 アセンブリ経路 (`140d` + `144a`)
1. **`src/backends/x86_64/140d_x86_emit.scm` の `*emit-structured-mode*` 完全対応**:
   - 現在一部の分岐（ラベル・アライン・分岐・`ret`/`cqo`/`syscall`/`cld`）しか `%ir-*` を出力していない箇所を全命令（`mov`/`movzx`/`lea`/`add`/`sub`/`imul`/`and`/`or`/`xor`/`shl`/`shr`/`sar`/`neg`/`not`/`cmp`/`test`/`set`/`jmp`/`jcc`/`call`/`push`/`pop`/`idiv`/`div`/`inc`/`dec`/`rep-movsb`・浮動小数点／データセクション擬似命令等）に拡張する。
   - オペランドを直接構造化データへ変換するヘルパ `asm-opnd->ir-opnd`（レジスタ・即値・`[base + disp]` メモリ・`rel-sym`/`rip_disp32`）を実装する。
   - `*emit-structured-mode* = #f` のときは既存の文字列エミットが **1 バイトも変わらない** ことを保証する（`make check_scheme_no_diff`）。
2. **`src/backends/x86_64/144a_x86_assembler.scm` の構造化アイテム直結 ＆ ストリーミングエンコーダ**:
   - `assemble-x86-lines-core-with-externs-relocs` で要素が `pair?`（`%ir-lbl` / `%ir-inst` / `%ir-align` / `%ir-sec` / `%ir-data-*`）の場合は `asm-expand-numeric-local-labels`・文字列トリム・トークナイザを完全スキップする高速パスを追加する。
   - さらに `lines-box` へ全命令リストを蓄積せず、`with-emit-line-sink` から直接エンコード・バイトバッファへ書き込むストリーミングアセンブラ API（`make-x86-streaming-assembler`, `x86-stream-feed!`, `x86-stream-finalize!`）を実装する。
   - ストリーミング中も `text`/`rodata`/`data`/`bss` 長を追跡し、`cng-max-code-bytes` / `cng-max-slab-bytes` 超過時は即時中断（fail-closed）し、`finalize` 時に live-base モードおよび `.ucng` 用 `'relocatable` モードの双方で同一のリロケーション・シンボル解決を実行する。
   - 新規エクスポート関数を `src/core/c_driver_module_header.scm`（必要に応じ `src/core/module_header.scm`）へ登録する。

### Phase 2: Fast-Compile Baseline Tier 導入 (`compile_and_go.scm` / `cli_common.scm` / `jit.scm` / `ucng_cache.scm`)
1. **`compile_and_go.scm` のコンパイル層制御 (`*cng-compile-tier*`)**:
   - `*cng-compile-tier*`（`'fast` / `'opt`、既定は CLI/環境変数から解決：`--mode=tiered` の Tier-1 は `'fast`、Tier-2 は `'opt`、CNG `--cng-tier` 未指定時の `'auto` 挙動を定義）を導入する。
   - **Fast Baseline 構成 (`'fast`)**:
     - `%cng-compile-forms-to-asm-lines-with-fenv` / `%cng-build-native-slab-core` において、構造化ストリーミングモード（`*emit-structured-mode* = #t` + `make-x86-streaming-assembler`）を使用し、文字列生成・再パースを全廃する。
     - `cp0-optimize` をスキップ（`rewrite-top-level -> desugar-all -> scope-resolve-all -> anf-all -> closure-convert -> generate-lir`；既存の `r7rs-frontend-compile-to-core-anf` のうちライブラリ/DSL/マクロ展開部は保持し、`cp0-optimize` のみバイパス）し、`x86-peephole` を無効化する。
     - **実装上の注意**: `cp0-optimize` 省略時に `anf-all` / `closure-convert` / `generate-lir` が未畳み込みコア AST で問題なく動作することを 923 R7RS 全テストおよび `compiler_r7rs_expanded.scm` で検証し、必要最小限の正規化（例: `begin` 平坦化や定数判定の前提チェック）のみ軽量ヘルパで担保する。
   - **Optimized Tier 構成 (`'opt`)**:
     - `r7rs-frontend-compile-to-core-anf`（`cp0-optimize` 込み）＋ `closure-convert` ＋ `generate-lir` の後、`(lower-managed-dialect scheme-lir)` 経由で `lir-peephole-optimize`（Pass 133a〜133g: 定数畳み込み、ウィンドウ覗き穴、スタック転送、DSE、Linear-Scan レジスタ割付、レジスタ統合）を実行し、さらに `x86-peephole` を有効にして `emit-x86-64` ＋ ストリーミングアセンブラへ流す。
     - **実装上の注意**: `lir-peephole-optimize` は `lower-managed-dialect` 済み Core LIR を前提とするため、必ず `lower-managed-dialect` を先行させ、`140c_x86_layout.scm` の `x86-match-lowered-bump-alloc` との整合（GC チェックの正常展開）をテストで検証する。
2. **CLI ＆ 環境変数 (`cli_common.scm`, `jit.scm`)**:
   - `--cng-tier=fast|opt|auto` / `--cng-tier <fast|opt|auto>`、`--tier2-threshold <N>`（正整数、既定値例 `512`）、環境変数 `PROTEUS_CNG_TIER`（`fast|opt|auto`）を追加し、無効値に対してはフェイルクローズ（非ゼロ終了＋明確なエラーメッセージ）とする。
   - `--stats` 出力にコンパイル層（`tier=fast` / `tier=opt`）と Tier-2 統計（`tier2-promotions=` / `tier2-dispatches=`）を含める。
3. **`.ucng` キャッシュ連携 (`ucng_cache.scm`, `jit.scm`)**:
   - `.ucng` キャッシュキー（`ucng-compute-source-key-sha256*`）にコンパイル層識別タグを含め、`--cng-tier=fast` と `--cng-tier=opt` のキャッシュ衝突を完全に防止する。
   - `.ucng` ヘッダ `flags` bit 2（値 `4`）を fast-baseline tier フラグとして定義・記録し、デコーダ側で許容フラグビットの検証を維持する。

### Phase 3: 3 層 Tiered JIT (`VM → Tier-1 Fast CNG → Tier-2 Opt CNG`) の実装
1. **プロトタイプ拡張 (`src/vm/bytecode_isa.scm`, `src/vm/bytecode_compiler.scm`, `src/driver/compile_and_go.scm`)**:
   - `vm-proto` を 13 スロット → **15 スロット** に拡張（スロット 13: `tier-level` = `0` (VM) / `1` (Tier-1 Fast) / `2` (Tier-2 Opt) / `'tier2-disabled`、スロット 14: `tier1-dispatches` カウンタ）。
   - `bytecode_isa.scm` の `vm-proto?` および `compile_and_go.scm` の `%cng-promote-vm-proto!` にあるハードコードされた `(= (vector-length proto) 13)` を **15** に同期更新し、`.ubc` デコーダ（`vm-make-proto` 呼び出し）との整合を確認する。
2. **Tier-1 → Tier-2 昇格ディスパッチ (`src/vm/bytecode_vm.scm`, `src/driver/compile_and_go.scm`, `src/driver/jit.scm`)**:
   - `%vm-try-tier1-call` で Tier-1 実行ごとに `vm-proto-tier1-dispatches` をインクリメントし、`tier-level == 1` かつカウント >= `*vm-tier2-threshold*` に達したプロトタイプに対して `*vm-tier2-promoter*`（`%cng-promote-vm-proto-tier2!`）を呼び出す。
   - `%cng-promote-vm-proto-tier2!` は `'opt` ティア（`cp0-optimize` + `lower-managed-dialect` + `lir-peephole-optimize` + `x86-peephole`）で高品質ネイティブスラブを生成し、成功時は `tier-level = 2`・`tier1-entry` を新スラブへ更新し、`*vm-tier2-promotions*` を増加させる。失敗時は `tier-level = 'tier2-disabled` とし Tier-1 スラブを継続利用する。
   - **重要（CWE-416 対策）**: Tier-2 昇格で置き換えられた旧 Tier-1 スラブは、セッション内の退避リストに保持して即時 `sys-munmap` を行わず、`cng-close-session!` で一括解放する。
   - `GSET` / `GDEF` による `%vm-tier1-invalidate-transitive!` 発火時は、`tier1-entry` 無効化に加えて `tier-level = 0`・`tier1-dispatches = 0` をリセットし、再定義後に誤って旧 Tier-2 スラブが使われないよう保証する。

### Phase 4: 回帰テスト・ベンチマーク・全品質ゲート検証
1. **新規テストスイート `tests/jit/test_fast_baseline_tier.sh` ＆ Makefile 登録 (`mk/test_runtime.mk`)**:
   - **Group 1**: `--cng-tier=fast` vs `opt` の意味論一致、Whole-Module CNG 生成 `.s` の `build/proteus-modular` との `cmp -s` 一致（`compiler_driver_in.scm` 等）、4 MB Nursery (`PROTEUS_GC_PROFILE=standard`) アロケート耐性。
   - **Group 2**: 構造化ストリーミングアセンブラの live-base / `'relocatable` 出力一致（分岐・ジャンプ・外部シンボル・データセクション・`--cng-batch` 含む）および `cng-max-code-bytes` 超過時のリークゼロ失敗。
   - **Group 3**: 3 層 JIT ライフサイクル（`Tier-0 VM → Tier-1 Fast → Tier-2 Opt` 昇格、`--tier2-threshold` 反応、再帰関数途中の Tier-2 昇格で UAF/SIGSEGV ゼロ、`GSET` グローバル再定義無効化、Tier-2 失敗時の `'tier2-disabled` フォールバック）。
   - **Group 4**: `.ucng` キャッシュの `fast`/`opt` ティア分離とヘッダフラグ検証（`test_ucng_cache.sh` 49/49 と併用）。
   - **Group 5**: CLI・環境変数フェイルクローズ検証（不正な `--cng-tier=invalid`, `--tier2-threshold=0`, `PROTEUS_CNG_TIER=bad`）。
2. **ベンチマーク比較計測**:
   - `build/compiler_r7rs_expanded.scm`（Cold Compile 時間・Peak RSS）、`lib/list.scm`、`build/compiler_driver_in.scm`、および計算集約ホットループ（Fibonacci / Tak / Sieve 等、Tier-1 Fast vs Tier-2 Opt 実行速度）を計測し、改善前後比較表を Section 7 へ記録する。
3. **全品質ゲート実行**:
   - `make verify_zero_gauche && make lint_sexpr && make test_lint_sexpr && make test_r7rs_traceability && make check_scheme_no_diff`
   - `./bootstrap.sh`（3 段階 `stage2 == stage3` ELF SHA-256 ビット一致）
   - `make -j4 jit cng vm`
   - `make test_fast_baseline_tier test_ucng_cache test_bootstrap_diagnostics test_tiered_tier1_srfi_promotion test_r7rs_jit_cng test_r7rs_aot test_fast`
   - `bash .githooks/pre-commit`

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] `bin/proteus-cng --cng-whole-module --cng-tier=fast` による `build/compiler_r7rs_expanded.scm` のコールドコンパイル時間およびピーク RSS がベースライン（`66.33 s` / `4.34 GB`、バッチ `73.10 s` / `compile-ms=70387` / `2.87 GB`）から `37.06 s`（`1.79×` 高速化、`compile-ms=36641` `1.92×`）・Peak RSS `2.67 GB`（`−38.4%`）へ改善し、`build/proteus-modular` との `cmp -s` ビット完全一致を検証済み。また `build/proteus_vm_combined.scm` (1.2 MB) で `5.81 s`（Opt 比 `2.54×` / AOT 比 `2.82×` 高速化）、`lib/core/list.scm` で `0.16 s`（Opt 比 `2.63×` 高速化・RSS `−28.5%`）を達成（※ 5.2 MB 一体型ソースの `< 12 s` / `< 1.2 GB` 目標はフロントエンド・LIR AST 全走査コストに律速されるため今後の関数単位インクリメンタルコンパイル課題として Section 7 に明記）
- [x] `140d_x86_emit.scm` (`*emit-structured-mode* = #t`) ＋ `144a_x86_assembler.scm` ストリーミング経路がテキスト生成・再トークン化ゼロで動作し、かつ `make check_scheme_no_diff`（AOT `.s` 差分 0）を 100% 維持
- [x] `bin/proteus --mode=tiered` で 3 層実行階層（`Tier-0 VM → Tier-1 Fast CNG → Tier-2 Opt CNG`）が動作し、`--stats` で `promotions > 0`・`tier2-promotions > 0`・`tier2-dispatches > 0` を観測、ホットループ（`fib(31) x 25`：`0.27 s → 0.24 s`, `−11.1%`）および再帰・遅延解放での UAF ゼロを検証
- [x] `--cng-tier=fast|opt|auto`、`--tier2-threshold <N>`、`PROTEUS_CNG_TIER` の正常系およびフェイルクローズ異常系を検証し、`.ucng` キャッシュが `fast`（`flags=7`）と `opt`（`flags=3`）で衝突分離されることを検証
- [x] 新設 `make test_fast_baseline_tier`（36/36 PASS）および全品質ゲート（`verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `check_scheme_no_diff`, `./bootstrap.sh` `stage2 == stage3`, `test_ucng_cache` 49/49, `test_bootstrap_diagnostics` 51/51, `test_tiered_tier1_srfi_promotion`, `test_interpreter_cli_common`, `test_interpreter_resource_limits`, `test_unified_jit_toggle`, `test_r7rs_jit_cng` 923/923×4, `test_r7rs_aot` 923/923, `test_differential_elf` 13/13, `test_fast`, `bash .githooks/pre-commit`）が 100% PASS
- [x] 変更前後ベンチマーク比較表を Section 7 へ記録し、`closed/1000-1499/` 移動および [README.md](../../README.md) 更新を含め、すべての `.md` ファイルに絶対パス・壊れた相対リンクが含まれないことを検証

---

## 7. 変更前後ベンチマーク比較 ＆ 検証結果 / Benchmarks & Verification

### 7.1 ベンチマーク比較表 (Linux x86-64)

| ワークロード | 変更前（ベースライン） | 変更後 (`--cng-tier=fast`) | 変更後 (`--cng-tier=opt` / 3-Tier) | 改善効果 / 備考 |
| :--- | :--- | :--- | :--- | :--- |
| **`build/compiler_r7rs_expanded.scm`** (5.2 MB)<br>`--cng-whole-module < build/compiler_driver_in.scm` | Elapsed: `66.33 s`<br>Peak RSS: `4,545,980 KB` (`4.34 GB`) | Elapsed: `37.06 s`<br>Peak RSS: `2,801,596 KB` (`2.67 GB`)<br>`cmp -s == mod_driver.s` MATCH | — | **`1.79×` 高速化**<br>**Peak RSS `−38.4%`** |
| **`build/compiler_r7rs_expanded.scm`** (5.2 MB)<br>`--cng-batch --cng-jobs 1` | Elapsed: `73.10 s` (`compile-ms=70387`)<br>Peak RSS: `3,010,572 KB` (`2.87 GB`) | Elapsed: `39.14 s` (`compile-ms=36641`)<br>Peak RSS: `2,801,724 KB` (`2.67 GB`)<br>`cmp -s == mod_driver.s` MATCH | — | **`1.92×` コンパイル高速化**<br>`14.12 MB` コード生成 |
| **`build/proteus_vm_combined.scm`** (1.2 MB)<br>`--cng-whole-module --emit-ucng` | Modular AOT: `16.39 s`<br>RSS: `1,483,488 KB` | Elapsed: `5.81 s` (`compile-ms=5557`)<br>`code-bytes=3,804,276`<br>Peak RSS: `1,980,340 KB` | Elapsed: `14.36 s` (`compile-ms=14134`)<br>`code-bytes=3,217,663`<br>Peak RSS: `2,254,524 KB` | **Opt 比 `2.54×` / AOT 比 `2.82×` 高速**<br>Opt でコードサイズ **`−15.4%`** |
| **`lib/core/list.scm`**<br>`--cng-whole-module` | — | Elapsed: `0.16 s` (`compile-ms=150`)<br>`code-bytes=143,747` / RSS: `23,484 KB` | Elapsed: `0.41 s` (`compile-ms=395`)<br>`code-bytes=123,469` / RSS: `32,828 KB` | **Opt 比 `2.63×` 高速・RSS `−28.5%`**<br>Opt でコードサイズ **`−14.1%`** |
| **ホットループ `fib(31) x 25`**<br>(`--mode=tiered --tier1-threshold=4`) | Tier-1 Fast のみ: `0.27 s`<br>(`code-bytes=2,734`, RSS: `10,932 KB`) | — | 3-Tier (`--tier2-threshold=8`): `0.24 s`<br>`promotions=1 tier2-promotions=1 tier2-dispatches=20`<br>(`code-bytes=5,380`, RSS: `17,660 KB`) | **Tier-2 Opt 実行 `−11.1%` 短縮**<br>(`cp0` + LIR/x86 peephole 効果) |

> [!NOTE]
> `build/compiler_r7rs_expanded.scm`（5.2 MB 単一拡張済みモノリス）の残り約 36 秒・2.67 GB はフロントエンド／ミドルエンド（`desugar-all` / `scope-resolve-all` / `anf-all` / `closure-convert` / `generate-lir`）および `select-instructions-function` による AST/IR 全走査に由来しており、`< 12 s` / `< 1.2 GB` のさらなる短縮は今後の関数単位インクリメンタル分割コンパイル化に委ねられる。

### 7.2 検証ゲート結果 (All Gates Passed)

- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability check_scheme_no_diff`: **PASS**（404 ファイル括弧均衡、23 lint 単体テスト OK、119 `.sld` + 56 `.scm` トレーサビリティ 100%、AOT `.s` 差分 **0**）
- `./bootstrap.sh`: **PASS**（Stage 1–3 全 14 モジュール + `proteus_stdlib` + 最終 ELF SHA-256 ビット完全一致: `4331a16309c5b2515d2868bb03638cb362af0d105f4b6858637e4e5a2518f264`）
- `make test_fast_baseline_tier`: **36 / 36 PASS**
- `make test_ucng_cache`: **49 / 49 PASS**
- `make test_bootstrap_diagnostics`: **51 / 51 PASS**
- `make test_tiered_tier1_srfi_promotion`, `test_interpreter_cli_common`, `test_interpreter_resource_limits`, `test_unified_jit_toggle`: **PASS**
- `make test_r7rs_jit_cng`: **923 / 923 × 4 エンジン（`proteus`, `proteus-cng`, `--no-jit`, `proteus-vm`）PASS**（0 FAIL）
- `make test_r7rs_aot`: **923 / 923 (`cng --pure-aot`) PASS**
- `make test_differential_elf`: **13 / 13 PASS**
- `make test_fast`: **PASS**（1035 LIR/パス、159 Nanopass、27 pure-scheme-runtime 等全 PASS）
- `bash .githooks/pre-commit`: **PASS**
