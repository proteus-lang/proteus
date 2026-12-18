# Contributing to Proteus

Thank you for your interest in contributing to **Proteus**!

---

## 1. Prerequisites

- **Linux x86-64** (primary native AOT / JIT target)
- `gcc`, `binutils` (`as`, `ld`, `objcopy`, `strip`)
- `python3` (used by S-expression lint, R7RS traceability, and benchmark verification scripts)
- **Gauche** (`gosh`, optional for everyday builds if using `bin/proteus-boot`, required if rebuilding from scratch via `./bootstrap.sh --with-gosh`)

For cross-platform Portable C99 usage (macOS / BSD / Windows), see [docs/guide_portable_build.md](docs/guide_portable_build.md).

---

## 2. Quick Development Setup

```bash
# Enable repository pre-commit hooks
git config core.hooksPath .githooks

# Build runtime binaries (bin/proteus, bin/proteus-cng, bin/proteus-vm)
make -j4 jit cng vm

# Run fast regression suite
make test_fast

# Run full 3-stage self-hosting fixed-point verification
./bootstrap.sh
```

---

## 3. Coding Constraints & Quality Gates

1. **Proteus Self-Hosting Scheme Subset**:
   - Compiler sources (`src/core/`, `src/frontends/scheme/`, `src/lir/`, `src/backends/`, `lib/proteus/synapse/passes/`) must satisfy `make lint_sexpr` (`scripts/lint_sexpr.scm`) constraints (binary `+` / `*` calls only, avoid first-class uses of `car` / `cdr`, keep parentheses balanced).
   - No unexpected host Gauche dependencies (`make verify_zero_gauche`).
   - Keep Scheme codegen invariant when adding C99-only optimizations (`make check_scheme_no_diff`).
2. **Mandatory Pre-Commit & CI Quality Gates**:
   ```bash
   make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability test_verify_regression
   bash .githooks/pre-commit
   ```
3. **Documentation & Relative Paths**:
   - Follow [docs/processes/MNG-01-document_ledger.md](docs/processes/MNG-01-document_ledger.md) and always use relative paths inside Markdown files (zero absolute filesystem paths).

---

## 4. Issue & Pull Request Workflow

- Register issues under `docs/issues/` and [docs/issues/README.md](docs/issues/README.md) before making substantial changes.
- Move completed issues (`Status: Closed`) into `docs/issues/closed/<bucket>/` (`0001-0499/`, `0500-0999/`, `1000-1499/`) with a matching update to [docs/issues/README.md](docs/issues/README.md).
- Reference `(ID: <issue-id>)` in Conventional Commit messages (`feat(...)`, `fix(...)`, `docs(...)`, `refactor(...)`).

---

## 5. License

By contributing to this repository, you agree that your contributions will be licensed under the MIT License ([LICENSE](LICENSE)).
