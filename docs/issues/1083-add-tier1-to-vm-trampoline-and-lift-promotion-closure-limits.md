---
ID: 1083
種別: Feature
優先度: High
ステータス: Open (Blocked by #1091)
---

# [FEAT/ENH] Tier-1 → VM コールバック（呼び戻しスタブ）導入による高階関数の昇格 (ID: 1083)

## 1. 概要 / Summary
現行の `proteus --mode=tiered` は、`fib(36)`（`115.94 ms`, Gauche 比 `8.10x`）や `loop(100M)`（`182.01 ms`, Gauche 比 `11.24x`）で非常に高い性能を発揮する一方、高階関数や大規模コンパイラ実行では Tier-0 VM に取り残されるボトルネックを抱えている。

実測ベースライン（2026-12-11）:
- `closure(1M)`（高階関数反復）: `proteus --mode=tiered` **`199.59 ms`** vs `proteus-cng` **`12.34 ms`** / Gauche **`40.90 ms`**。
- Suite 2（`compiler_driver_in.scm` → x86-64 アセンブリ）: `proteus --mode=tiered` **`12.76 s`** vs Gauche **`9.12 s`**（`1.40x` 遅）。

原因は `%cng-collect-tier1-closure` が呼び出し先の全推移閉包を単一スラブ内へインライン展開する前提のため、`max-nodes = 180/300`・`max-fns = 6/8`・`gvars <= 12` 超過および高階クロージャ引数呼び出しをすべて `'tier1-disabled` として弾いている点にある。未昇格関数や高階クロージャをホスト `vm-apply-closure`（昇格済みなら Tier-1 エントリ直接ジャンプ）へディスパッチする軽量トランポリンを導入し、関数単体単位での昇格と上限緩和を実現する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-43: Futamura Projection Scheme Interpreter Architecture](../designs/DSN-33-43-proteus_futamura_projection_scheme_interpreter_synthesis_architecture.md)
  - [Issue #1031: 階層型 JIT 実装](closed/1000-1499/1031-implement-tiered-jit-from-bytecode-vm-to-cng-native.md)
  - [Issue #1078: Tiered JIT 昇格カバレッジ拡大](closed/1000-1499/1078-expand-tiered-jit-promotion-coverage-for-bootstrap-compiler.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [compile_and_go.scm](../../src/driver/compile_and_go.scm)
- [ ] [bytecode_vm.scm](../../src/vm/bytecode_vm.scm)
- [ ] [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)
- [ ] [jit.scm](../../src/driver/jit.scm)
- [ ] [test_bootstrap_diagnostics.sh](../../tests/compiler/test_bootstrap_diagnostics.sh)
- [ ] [Makefile](../../Makefile)（`test_unified_jit_toggle` ほか tiered 検証ターゲット）
- [ ] [Issue #1082](closed/1000-1499/1082-switch-proteus-jit-default-mode-from-trace-to-tiered.md)（tiered が既定となったため本 Issue の改善が全利用者に影響）

---

## 4. スコープの見直し（2026-12-12）
調査の結果、本 Issue は **「Tier-1 → VM 呼び戻しスタブ」のみ** に絞る。
- 上限（`max-nodes`/`max-fns`/gvars）の緩和は昇格に効かないことを実測で確認済み（緩和を試しても `promotions=0` のまま）。**撤廃は本 Issue の目的から外す。**
- 極小関数が昇格しない問題は別 Issue [#1092](1092-review-tier1-promotion-minimum-size-condition.md) に分離。
- Suite 2 ベースライン固定と昇格拒否理由の診断は先行 Issue [#1091](1091-establish-suite2-baseline-and-tier1-promotion-diagnostics.md) に分離。**#1091 完了後に着手する。**

## 5. 調査メモ・実装方針 / Notes and Implementation Plan
Target Branch: `feat/1083-add-tier1-to-vm-trampoline-and-lift-promotion-closure-limits`

**調査結果（現行コード）**
- 昇格器: `compile_and_go.scm` の `%cng-collect-tier1-closure`（L1173-）が、`max-nodes`=180（ループ有り 300）、`max-fns`=6（同 8）、gvars ≤ 12 を超えると `#f` を返し、呼び出し側（L1256-1345）が `'tier1-disabled` を設定する。
- VM 側: `bytecode_vm.scm` の `%vm-try-tier1-call`（L115-）が Tier-1 エントリへ直接ディスパッチ、フォールバックは `*vm-tier1-fallback-sentinel*`。`%vm-tier1-invalidate-transitive!` が `set!` 時の無効化を担う。


**着手時の調査メモ（2026-12-12）**
- 再現: compose した高階クロージャを 100 万回適用するスクリプトで、`--mode=tiered` は `promotions=0 dispatches=0`・約 1.69 s、`--mode=cng` は約 0.08 s（約 21 倍差）。
- ネイティブ（Tier-1 スラブ）から VM クロージャを呼び戻す既存のアップコール機構は、`compile_and_go.scm` / `bytecode_vm.scm` / `lir_interpreter.scm` に見当たらない（`host-call`/`callback` 系の定義なし）。実装手順 2〜3 は、CNG バックエンドへ新規にホスト呼び出しの命令列（レジスタ退避・GC ルート登録・スタック境界検査）を追加する作業となり、設計の確定が先に必要。
- 追加調査（段階的アプローチ, 2026-12-12）: `max-nodes`/`max-fns` を 900/1500・32/48 に緩めて再ビルドしても、10 段の関数チェーン（`/tmp/chain.scm` 相当）は `promotions=0` のまま変化なし。上限緩和は主因ではない。
- 観察: 同一チェーンで末端関数だけを大きな本体（`(if (< x 0) 0 (+ (* x 3) (- x 1) (quotient x 2) 7))`）にすると `promotions=1 dispatches=299969` となり昇格する。末端が `(+ x 1)` のような極小関数だと、ルートを大きくしても昇格しない。昇格器の BFS またはメタ収集に「極小な被呼び出し関数」を拒否する未特定の条件があると推定（`bytecode_compiler.scm` L661 `%vm-tier1-collect-callees-ctx` の gvar 上限 8 も別途要確認）。
- 境界実験: 末端 `f5` の本体が `(+ x 1)` のときのみ `promotions=0`、`(+ (* x 3) 1)` 等 3 ノード超では `promotions=1`。極小関数は昇格器の最小サイズ判定（`sz < 6`）かインライン化で除外されている疑いが強く、これは意図的な最適化の可能性がある（バグ断定は不可）。上限緩和・チェーン長は昇格可否に無関係と確認。
- バックエンド設計メモ（呼び戻しスタブ案）: 既存の前例は `backend/140e_x86_runtime_stubs.scm` の weak シンボル群（`proteus_alloc_slow_trampoline` 等、L577-、エクスポート表 L730）と、`backend/140a_x86_isel.scm` が `%raw-asm "call proteus_alloc_slow_trampoline"` で呼ぶ方式、およびホスト側 `*cng-host-export-map*`（`compile_and_go.scm` `%cng-host-gc-ready?`）。同形で `proteus_vm_upcall`（VM クロージャ＋引数バッファを受け `vm-apply-closure` を呼ぶ）を追加し、isel で未知クロージャ呼び出しを同スタブ呼びに lower する。要検討点: (1) スラブ ↔ ホスト間の r12（ヒープポインタ）同期、(2) 呼び戻し中の GC に対するスタックマップ/ルート、(3) 例外・fuel 超過の伝播、(4) `--stats` へのトランポリン回数追加、(5) ステージ 2/3 ブートストラップ固定点の維持。まず呼び戻し 1 回分の最小試作で実現性を確認する。
- Suite 2 再現の試行（未成功）: `bootstrap.sh` L657 の tiered 用コマンド（`proteus --mode=tiered --tier1-threshold=8192 --max-stack 524288 --fuel unlimited build/compiler_r7rs_expanded.scm < build/compiler_driver_in.scm`、`PROTEUS_GC_PROFILE=compiler PROTEUS_CNG_PROFILE=bootstrap`）を単体実行すると `define-language` 未束縛で 0.47 s で失敗する。Makefile の `$(STAGE1_COMPILE_CMD) < in > out`（L2116）経由の完全な前提（入力ファイル連結・環境変数）を再現する必要がある。
- 次の手順: `%cng-promote-vm-proto!` に `tier1-disabled` の理由コードを出す診断（`--stats` 連携）を足し、原因条件を特定してから修正する。再ビルドは約 8 分/回。

**実装手順**
1. ベースライン計測を固定: `closure(1M)`（199.59 ms）、Suite 2（12.76 s）、`fib(36)`・`loop(100M)` を `--stats` 付きで記録（退行検出用）。
2. `bytecode_vm.scm`: Tier-1 コードから呼べる「VM コールバック・トランポリン」を追加。未昇格の呼び出し先を `vm-apply-closure` 経由で実行し、昇格済みなら Tier-1 エントリへ直接ジャンプ。引数個数・スタック境界（`%vm-tier1-store-args!` と同等の CWE-787 チェック）、`--fuel`/`--max-stack` ガードを再帰深度でも維持。
3. `compile_and_go.scm`: `%cng-collect-tier1-closure` を「単体関数単位の昇格」に変更。上限超過の呼び出し先はインライン展開せず、トランポリン呼び出しスタブとして出力（`max-nodes`/`max-fns`/gvars ≤ 12 は閉包収集の上限から外し、単体関数サイズ上限のみ残す）。
4. 高階クロージャ引数呼び出しをトランポリン経由で許可し、`tier1-disabled` となる条件を縮小。
5. 無効化: トランポリン経由の呼び出し先 proto も `vm-tier1-register-transitive-proto!` に登録し、`set!` による再定義で確実に無効化・VM フォールバックすること。
6. GC 安全性: トランポリン往復中のライブ値が GC ルートに載ること（`PROTEUS_GC_PROFILE=standard` 4MB nursery で検証）。
7. `bytecode_compiler.scm` / `jit.scm`: 必要なメタ情報（callee/gvars）の受け渡しと `--stats` へのトランポリン回数追加。
8. テスト追加: `test_bootstrap_diagnostics.sh` に (a) 高階関数 `closure` 昇格（promotions≥1, 結果一致）、(b) 上限超過関数が単体昇格、(c) `set!` 再定義後の無効化、(d) GC 4MB nursery 下の正当性、(e) `--fuel` で無限再帰が停止、を追加。`proteus/Makefile` の tiered 検証にも反映。
9. 生成物 `build/*_combined.scm` は直接編集せず `make bin` で再生成。

**セキュリティ/リスク**
- 新規のネイティブ↔VM 境界が生まれるため、引数数・スタック・フレーム境界の検査（CWE-787/CWE-121）、W^X スラブの権限維持、無限再帰時の fuel/stack ガードを必須とする。
- 退行リスク: 既存の `fib`/`loop` 性能（Tier-1 直接ジャンプ）を悪化させない。トランポリンは非昇格経路のみ。
- 依存: Issue #1084（キャプチャ付きクロージャ昇格）と領域が重なるため、競合する場合は本 Issue を先に完了。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] 先行 Issue #1091 完了（Suite 2 ベースライン固定・昇格拒否理由の診断）。
- [ ] 最小試作（別ブランチ）: ネイティブ → VM 呼び戻し 1 回分で、r12 同期・GC 中の安全性・例外/fuel 超過の伝播を確認。成立しなければ設計を見直す。
- [ ] 高階クロージャ引数を呼ぶ関数が昇格し、`closure(1M)` が tiered で 199.59 ms → 50 ms 以下（目標: `proteus-cng` の 12 ms に近づける）。
- [ ] Suite 2 が #1091 のベースラインから改善（目標: Gauche 9.12 s 以下）。
- [ ] `fib(36)`・`loop(100M)` が現行値（115.94 ms / 182.01 ms）から 10% 超退行しない。
- [ ] `set!` 再定義後の無効化、GC 4MB nursery、`--fuel`/`--max-stack` ガードのテストが PASS。
- [ ] ステージ 2/3 ブートストラップ固定点を維持。R7RS スイートが退行なし（848/923 以上）。
- [ ] `make format`・`make static_analysis`・`make test`・`verify-quality-gates` が全 PASS。
