# Issue #1105: `windows-latest` CI ジョブでのネイティブ Windows C99 バックエンドテスト修正

- **ID**: 1105
- **ステータス**: Closed
- **タイプ**: Fix / CI-CD
- **担当**: IT Service Manager / Software Quality Assurance Specialist / Project Manager
- **対象ファイル**:
  - `tests/backend/emit_c_backend_windows_cases.scm`
  - `tests/backend/run_windows_c99_native.py`
  - `mk/test_suites.mk`
  - `Makefile`
  - `.github/workflows/os_matrix.yml`
- **ブランチ**: `develop`

## 1. 背景と原因

`Multi-OS Cross-Platform Matrix CI (Linux, macOS, Windows)`（Run `49111877082` / Job `151073292419`）において、`C99 Backend (windows-latest - gcc)` の `Run Windows C99 Backend Tests` が exit code 2 で失敗した。

1. Windows ランナーに Chocolatey パッケージ `gauche` が存在しないため `choco install gauche --yes || true` で `gosh` が入らず、`make test_c_windows` が未実装の `ilisp` フォールバックに入って失敗していた。
2. `tests/backend/test_c_backend_windows.scm` は Linux 上のクロスツール（`x86_64-w64-mingw32-gcc` + `wine64`）を前提としており、Windows ランナー上でのネイティブ実行に対応していなかった。

## 2. 修正内容

1. [`tests/backend/emit_c_backend_windows_cases.scm`](../../../tests/backend/emit_c_backend_windows_cases.scm):
   - Windows C99 検証用 9 ケース（`01_arith.c` 〜 `09_gc_alloc.c`）を `build/windows_c99_cases/` へ生成する Scheme スクリプトを追加。
2. [`tests/backend/run_windows_c99_native.py`](../../../tests/backend/run_windows_c99_native.py):
   - 生成済み `.c` ファイルを Windows 上の MinGW GCC（標準候補パス自動検出対応）または `--cc x86_64-w64-mingw32-gcc --runner wine64` で `-O2 -Wall -Wextra -Werror` コンパイル＆実行検証するランナーを追加。
3. [`mk/test_suites.mk`](../../../mk/test_suites.mk) / [`Makefile`](../../../Makefile):
   - `emit_c_windows_cases` ターゲットを追加。
4. [`.github/workflows/os_matrix.yml`](../../../.github/workflows/os_matrix.yml):
   - `c99-backend-matrix` を Linux / macOS 向けに整理。
   - `emit-windows-c99` (`ubuntu-24.04`) で `make emit_c_windows_cases` を実行して `windows-c99-cases` アーティファクトをアップロードし、`c99-backend-windows` (`windows-latest`) でそれを取得して `python tests/backend/run_windows_c99_native.py build/windows_c99_cases` をネイティブ実行する構成へ刷新。

## 3. 完了条件 (Definition of Done)

- [x] `python3 -m py_compile tests/backend/run_windows_c99_native.py` PASS
- [x] `python3 scripts/lint_sexpr.py tests/backend/emit_c_backend_windows_cases.scm` PASS
- [x] `make emit_c_windows_cases` ＆ `run_windows_c99_native.py --cc x86_64-w64-mingw32-gcc --runner wine64` **9/9 PASS**
- [x] `.github/workflows/os_matrix.yml` の PyYAML 検証および `make verify_pages verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`・`bash .githooks/pre-commit` PASS
- [x] `docs/issues/README.md` および `docs/issues/closed/1000-1499/` へのクローズ・コミット完了
