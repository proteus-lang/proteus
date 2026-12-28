---
ID: 1324
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-28
---

# [BUG/SEC] Playground の C99「Hello + fib(10)」→「R7RS Scheme (Tier 1)」生成コードを「VM で実行」すると (scm-c-exit) / (exit) により proteus-vm.wasm が RuntimeError: unreachable で失敗する (ID: 1324)

## 1. 概要 / Summary
Browser Playground において、C99 プリセットの「Hello + fib(10) (printf/puts)」（`c99-hello`）でターゲット「R7RS Scheme (Tier 1)」（`target=scheme`）を生成し、「VM で実行」を実行するとエラーになっていた。

Node.js で Playground と同一の 3 段 Wasm パイプライン（`site/playground-assets/proteus-cc.wasm` → `proteus-codegen-preview.wasm` → `proteus-vm.wasm`）を再現した結果、`dce=false` / `dce=true` の双方で **100% 再現** していた：
- `fn_main` 自体は最後まで正常に実行され、stdout へ `"Hello from Proteus C99 in Wasm32!\nfib(10) = 55\n!\n"` を出力済み。
- その直後に呼ばれる `(scm-c-exit (vector-ref regs 0))`（`= (exit 55)`）で **`RuntimeError: unreachable`** トラップが発生していた。
- 一方、ネイティブ CLI（`./bin/proteus-cc --target=scheme` → `./bin/proteus-vm`）は `rc=55`・同一 stdout で正常終了していた。

---

## 2. 影響範囲と修正ファイル / Scope and Modified Files
- [x] [posix.scm](../../../../lib/core/posix.scm)（L70–88：既存の `*posix-close-hook*` と同型の Layer-0 `*posix-exit-hook*` / `%posix-set-exit-hook!` を追加し、`exit` / `emergency-exit` をフック経由 `(hk code #f)` / `(hk code #t)` で処理。ネイティブ CLI/AOT ではフック未設定のため従来どおり `sys-exit` を実行）
- [x] [exception.scm](../../../../lib/core/exception.scm)（L104–170：非偽造の新鮮ペア `*vm-exit-escape-tag*` と `%vm-exit-escape?` を追加し、`%r7rs-with-exception-handler` および `%r7rs-guard-call` でそのまま再送出してユーザー `guard` / `with-exception-handler` による握り潰しを防止）
- [x] [bytecode_vm.scm](../../../../src/vm/bytecode_vm.scm)（L3292–3323：`%vm-exit-fuel-error?` / `%vm-install-wasm-exit-hook!` / `%vm-clear-wasm-exit-hook!` 共通ヘルパーを追加。`exiting-box` 再入ガード付きで、通常 `exit` 時は Fuel 制限付き `(%vm-wind-to '() glob-env fb)`、`emergency-exit` 時は `(set-wind-chain! '())` のうえで `(raise (cons *vm-exit-escape-tag* code))` を送出）
- [x] [vm_wasm_main.scm](../../../../src/driver/vm_wasm_main.scm)（`%vm-wasm-eval-forms` で exit フックを設定・解除し、`vm-wasm-main` のトップレベル `guard` で `(%vm-exit-escape? ex)` を捕捉 → stdout フラッシュ → `\x1f` → `(write (cdr ex))` → フラッシュ → `0` を返却）
- [x] [net_wasm_main.scm](../../../../src/driver/net_wasm_main.scm)（`proteus-net-vm.wasm` とのパリティ維持のため同一の exit フック設定・解除と `(%vm-exit-escape? ex)` 捕捉を追加）
- [x] [playground-worker.js](../../../../site/playground-worker.js) / [playground.js](../../../../site/playground.js)（コード変更不要を確認済み）
- [x] [proteus-vm.wasm](../../../../site/playground-assets/proteus-vm.wasm), [proteus-vm.wat](../../../../site/playground-assets/proteus-vm.wat), [proteus-net-vm.wasm](../../../../site/playground-assets/proteus-net-vm.wasm), [proteus-net-vm.wat](../../../../site/playground-assets/proteus-net-vm.wat), [manifest.json](../../../../site/playground-assets/manifest.json) およびその他生成アセット（[build_playground_assets.sh](../../../../scripts/build_playground_assets.sh) で再生成・再同期）
- [x] [test_proteus_vm_wasm_e2e.sh](../../../../tests/backend/test_proteus_vm_wasm_e2e.sh)（Group 13 追加＋`#1304` 起因 Group 11f binary64 収束／厳密多倍長整数 Fuel 停止整合）
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（`site/playground-assets/*.wasm` に対する 3 段 `c99-hello` → `target=scheme`/`scheme-high` × `dce=0/1` → `proteus-vm.wasm` 実実行テスト追加）
- [x] [proteus-boot](../../../../bin/proteus-boot) / [VERIFIED_MANIFEST.md](../../../../benchmarks/VERIFIED_MANIFEST.md) / [README.md](../../../../README.md) / [SECURITY.md](../../../../SECURITY.md) / [index.html](../../../../site/index.html)（`BOOTSTRAP_JOBS=2 ./bootstrap.sh` ＆ `verify_public_claims.py --sync` 同期）

---

## 3. 根本原因分析 (RCA) とセキュリティ対策 / Root Cause Analysis & Mitigations
1. [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm) L344–352 は `main` 関数を持つ C99 翻訳単位の末尾に `(scm-c-exit (vector-ref regs 0))` を生成し、内部で R7RS `(exit code)` を呼ぶ。
2. [posix.scm](../../../../lib/core/posix.scm) の `sys-exit` は `(%raw-syscall *sys-exit* code ...)` を呼ぶため、ネイティブ環境では終了コード `55` を返すが、`proteus-vm.wasm` / `proteus-net-vm.wasm` 内では Wasm の `unreachable` 生トラップとなっていた。
3. **セキュリティ緩和策**:
   - **非偽造脱出タグ（CWE-704 / CWE-755）**: `*vm-exit-escape-tag*` を非エクスポートの新鮮なペアとし、ユーザーコードからの `(raise (cons '%vm-exit-escape 0))` が `guard` をバイパスできないことを Group 13 で検証済み。
   - **Fuel 制限付き `dynamic-wind` 巻き戻し（CWE-400）**: 通常 `exit` 時の `after` サンク実行はアクティブな Fuel ボックスを共有し、無限ループ時も `fuel limit exceeded` で停止。
   - **再入ガード（CWE-674）**: `exiting-box` により `after` サンク内の再入 `(exit 99)` も無限再帰せず安全に終了。
   - **Layer-0 カーネル境界の維持**: `verify_kernel_boundary` / `verify_compiler_kernel_boundary` とも 0 違反で通過。

---

## 4. 検証結果サマリー / Verification Summary

| コマンド / スイート | 結果 | 備考 |
| :--- | :---: | :--- |
| `make verify_zero_gauche` | PASS | 0 Gauche 依存 |
| `make lint_sexpr` / `make test_lint_sexpr` | PASS | 702 ファイル / `29/29` |
| `make test_r7rs_traceability` | PASS | 202 `.sld`, 86 `.scm` |
| `make verify_kernel_boundary` / `make verify_compiler_kernel_boundary` | PASS | `nm zero-embed: 0`, 0 Layer 1 symbols |
| `make verify_wasm_stubs_parity` | PASS | 21 / 30 / 3 シグネチャ + 11 slim passes 一致 |
| `make check_scheme_no_diff` | PASS | `0 diff lines`（baseline `8a1b79f`） |
| `bash scripts/build_playground_assets.sh` | PASS | `proteus-vm.wasm` `7,451,527 B` (`4 imports`), `proteus-net-vm.wasm` `4,372,728 B` (`4 imports`), `proteus-cc.wasm` `6,355,623 B` (`4 imports`), `proteus-codegen-preview.wasm` `7,531,813 B` (`7.18 MiB < 7.5 MiB`), `proteus-compiler.wasm` `9,316,735 B` |
| `make test_proteus_vm_wasm_e2e` | PASS | 全 13 グループ（Group 11f・Group 13 含む）＋ Playground snippet 2 件 PASS |
| `make test_proteus_net_vm_wasm_e2e` | PASS | 全 5 グループ PASS |
| `make test_proteus_codegen_preview_wasm_e2e` | PASS | 全 7 グループ PASS |
| `make test_playground_site_e2e` | PASS | 全 4 グループ（3 段 `c99-hello` → `scheme`/`scheme-high` × `dce=0/1` → `proteus-vm.wasm` stdout＋`55`、HTTP 200 × 25）PASS |
| `make verify_pages` | PASS | 3 HTML, 5 JS, 11 required assets, manifest verified |
| `make test_r7rs_vm_cng` | PASS | `923/923`（`bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm` 完全一致） |
| ネイティブ CLI `(exit 55)` | PASS | `rc=55`, `stdout="ok"`（不変） |
| `BOOTSTRAP_JOBS=2 ./bootstrap.sh` | PASS | `stage2-modular == stage3-modular`（SHA-256: `3fec6049bffc097e37c11942ad9ab00d38c3d3f974d909ec9bdb69d55cac9ce8`, `12,558,944 B`）、Stage 0a `0 violation(s)` / Stage 0b PASS / Stage 0c `49/49` |
| `bash .githooks/pre-commit` | PASS | Gate 1/3–3/3 全通過 |

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `lib/core/posix.scm`・`lib/core/exception.scm`・`src/vm/bytecode_vm.scm`・`src/driver/vm_wasm_main.scm`・`src/driver/net_wasm_main.scm` を実装し、ネイティブ CLI/AOT の `exit` / `emergency-exit` 挙動が不変であることを確認済み
- [x] Playground の 3 段パイプライン（`proteus-cc.wasm` → `proteus-codegen-preview.wasm` → `proteus-vm.wasm`）で `c99-hello`（`target=scheme` / `scheme-high`, `dce=0/1`）が `RuntimeError: unreachable` なしで完了し、stdout と終了コード `55` が正常返却されることを確認済み
- [x] ユーザー Scheme の `(exit)` / `(exit 0)` / `(exit 42)` / `(exit #t)` / `(exit #f)` / `(exit -1)` / `(exit "bad")`、`(import (scheme process-context))` + rename、`guard`/`with-exception-handler` 非捕捉、偽造タグ拒否、`dynamic-wind` `after` 実行／スキップ、再入・無限ループ Fuel 制限がすべて `proteus-vm.wasm` 上で PASS
- [x] `proteus-vm.wasm`（`< 8 MiB`, 4 imports）・`proteus-net-vm.wasm`・`manifest.json` を `scripts/build_playground_assets.sh` で再同期済み
- [x] 全指定検証ゲート・`BOOTSTRAP_JOBS=2 ./bootstrap.sh`・`bash .githooks/pre-commit` が 100% PASS
