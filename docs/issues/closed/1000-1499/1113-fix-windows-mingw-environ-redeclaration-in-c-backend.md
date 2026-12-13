# Issue #1113: Windows MinGW GCC 15.2.0 (`-Werror=attributes`) における `extern char **_environ;` 再宣言エラー修正

- **ID**: 1113
- **ステータス**: Closed
- **タイプ**: Fix / CI-CD
- **担当**: Software Development / IT Service Manager / Project Manager
- **対象ファイル**:
  - `src/backends/c/160_backend_c.scm`
- **ブランチ**: `develop`

## 1. 背景と原因

`windows-latest` CI ジョブ（`C99 Backend (windows-latest - gcc)`, MinGW-w64 GCC 15.2.0 / UCRT）において、生成された C99 ソース（`build/windows_c99_cases/*.c`）のコンパイルが全 9 ケースで以下のエラーにより失敗した。

```text
error: '__p__environ' redeclared without dllimport attribute: previous dllimport ignored [-Werror=attributes]
  810 | extern char **_environ;
```

- `src/backends/c/160_backend_c.scm` はファイル先頭で `#include <stdlib.h>` を出力しており、MinGW-w64 UCRT 環境の `<stdlib.h>` は `_environ` を `(* __p__environ())`（`_CRTIMP` / `dllimport` 属性付き）へ展開するマクロとして定義している。
- `main()` 内の `#ifdef _WIN32` ブロックで出力していた `extern char **_environ;` が `extern char **(* __p__environ());` にマクロ展開されることで、`dllimport` 属性なしの関数再宣言となり `-Werror=attributes` に抵触していた。

## 2. 修正方針

- `src/backends/c/160_backend_c.scm` の `main()` 内 `#ifdef _WIN32` ブロックから冗長な `(emit "    extern char **_environ;")` を削除し、`<stdlib.h>` が提供する `_environ` 定義をそのまま使用する。

## 3. 完了条件 (Definition of Done)

- [x] `make emit_c_windows_cases` 出力の `*.c` に `extern char **_environ` が含まれないこと
- [x] `x86_64-w64-mingw32-gcc` + `wine64` で `tests/backend/run_windows_c99_native.py` 全 9/9 PASS（通常ビルドおよび `-D_UCRT` ビルドでの `-Werror=attributes` ゼロ確認）
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr` PASS (393 files, 23 unit tests)
- [x] `make test_c` PASS (143/143 with `-Wall -Wextra -Werror`)
- [x] `./bootstrap.sh` (`stage2 == stage3`) PASS & `make check_scheme_no_diff` PASS (0 diff lines)
- [x] `docs/issues/closed/1000-1499/` への移動および `docs/issues/README.md` 更新
