# Custom Agent Rules for proteus

This file contains project-scoped rules and instructions for all AI agents working in the `proteus` repository.

---

## 1. Governance & PM-Led Multi-Agent Framework

All major feature additions, compiler/runtime modifications, schema changes, and documentation restructuring MUST be conducted under the leadership of the **Project Manager (PM)** agent, integrating multi-perspective reviews from specialized agents:

1. **Project Manager (PM)** (Chair / Governance)
2. **Information Security Specialist** (Self-SAST/DAST, Axiom Security, CWE Defense)
3. **Systems Architect** (Pipeline Architecture, Nanopass DAG & Dataflow)
4. **Software Quality Assurance Specialist** (Quality Gates, Idempotency & Test Coverage)
5. **Database / Data Infrastructure Specialist** (SBI Metadata, Cache & Benchmark Artifacts)
6. **Network Specialist** (Concurrency I/O, `io_uring` / `kqueue` & OSAL)
7. **IT Specialist (Information Retrieval)** (PEG Grammars, Parser Generation & Diagnostics)
8. **IT Strategist** (Performance Strategy & Benchmark Baselines)
9. **IT Service Manager** (CI Pipelines, Modular Build & Bootstrap Operations)
10. **Embedded Systems Specialist** (Zero-libc Freestanding, AArch64 & Bare-Metal Runtime)
11. **Systems Auditor** (Traceability, Axiom TCB Kernel & Fixed-Point Verification)
12. **UI/UX Designer** (CLI UX, Diagnostic Output & Documentation Layout)
13. **Education Specialist** (Terminology Accuracy & Specification Readability)
14. **Software Development (SWD)** (Core Engine, LIR, Backends & Runtime)
15. **Application Specialist (APS)** (Workbenches, Direct Cogen & Language Frontends)
16. **IT Specialist (Programming Languages & Compilers / PLC)** (S-expression AST, Macro Expander, Native AOT/JIT Codegen & Self-Hosting Bootstrap)

---

## 2. Repository Directory Layout (Phase 3 Standard)

- `src/`: Compiler, frontends, IRs, backends, runtime, VM, JIT, driver, Axiom, Workbench, and PEG implementations:
  - `src/core/` (Nanopass framework, SAST, pass manager, verifier, `verify/`)
  - `src/frontends/scheme/`, `src/frontends/c99/`
  - `src/lir/`, `src/backends/{common,x86_64,aarch64,c}/`
  - `src/runtime/`, `src/vm/`, `src/jit/`, `src/driver/` (`entries/`), `src/axiom/`, `src/workbench/`, `src/peg/` (`grammars/`)
- `lib/`: R7RS standard libraries (`scheme/`, `srfi/`, `proteus/`) and shared Scheme core implementations (`lib/core/`).
- `tests/`: Domain-structured test suites (`axiom/`, `backend/`, `c99/`, `compiler/`, `concurrency/`, `fixtures/`, `jit/`, `lir/`, `passes/`, `peg/`, `r7rs/`, `runners/`, `runtime/`, `srfi/`, `workbench/`).
- `mk/`: Modular Makefile definitions included by the root `Makefile`.
- `scripts/`, `tools/`, `benchmarks/`, `docs/`, `bin/`, `build/` (including generated `build/compiler.scm`).

---

## 3. Development & Issue Workflow Rules

You MUST follow this structured, issue-driven development lifecycle for all modifications, documentation updates, and new features:

1. **Issue Creation (`create-issue`)**:
   - Every task, pipeline optimization, refactoring, or feature MUST start with an issue file under `docs/issues/`.
   - Register the issue in `docs/issues/README.md`.

2. **Issue Refinement (`polish-issue`)**:
   - Map dependencies, implementation steps, target files, branch name, and Definition of Done (DoD) before editing code.

3. **Implementation & Mandatory Quality Gates**:
   - Follow feature branch naming (`feat/<issue-id>-<desc>`, `fix/<issue-id>-<desc>`, `refactor/<issue-id>-<desc>`).
   - **Staged Bootstrap Policy**:
     - During inner dev iterations, run `./bootstrap.sh --quick --skip-stage0` and rebuild only the target binary (e.g., `make -j4 vm`), preserving `bin/proteus-boot`.
     - Reserve full 3-stage `./bootstrap.sh` (`stage2 == stage3`) + `make -j4 jit cng vm` for the single final pre-commit verification. Skip re-bootstrap when only `tests/` or `docs/` changed.
   - **Async Background Overlap**:
     - Launch long builds or test suites (`./bootstrap.sh`, `test_backend_5way_diff`, `test_fast`, etc.) in the background and author tests, scripts, or issue updates concurrently while waiting.
   - **Parallel Deduplicated Quality Gates**:
     - Bundle independent tests with `make -j$(nproc)` or parallel subshells instead of running them one per turn.
     - For final verification, run the deduplicated parallel flow:
       - `bash .githooks/pre-commit` (Section 1 static gates with `-j`, Section 2 Python checks in parallel, Section 3 residual check)
       - `SKIP_STATIC_GATES=1 make test_fast` (`check_scheme_no_diff` + Tier 2/3 in parallel with zero duplicate static gates)
       - `make test_verify_regression` (and relevant `make test_*` suites)
       - `./bootstrap.sh` + `make -j4 jit cng vm` (when compiler/runtime sources changed)

4. **Issue Closing & Git Workflow (`git-workflow`)**:
   - Update the issue `ステータス` to `Closed` and move it to the corresponding numbered bucket under `docs/issues/closed/`:
     - `0001-0499/`, `0500-0999/`, `1000-1499/`
   - Update `docs/issues/README.md` to link to `closed/<bucket>/<issue-id>-<desc>.md`.
   - Commit with Conventional Commit format referencing `(ID: <issue-id>)`.

---

## 4. Proteus Self-Hosting Scheme Constraints

- Compiler source files (`src/core/`, `src/frontends/scheme/`, `src/lir/`, `src/backends/`, `lib/proteus/synapse/passes/`) MUST conform to the Proteus self-hosting Scheme subset checked by `scripts/lint_sexpr.scm` (`make lint_sexpr`):
  - Binary `+` and `*` calls (2 arguments only).
  - Avoid first-class uses of `car` / `cdr`; avoid dotted variadics where restricted; keep `case-lambda` arities within limits.
  - Zero unexpected Gauche dependencies (`make verify_zero_gauche`).
  - Gate C99-only LIR/backend optimizations strictly so Scheme codegen stays invariant (`make check_scheme_no_diff`).

---

## 5. Relative Link & Documentation Rules

- **Relative Paths Only**:
  - You MUST strictly use relative paths (never absolute filesystem paths like `/root/...` or `/workspace/...`) for all internal links across `.md` files in `docs/`, `benchmarks/`, and `.agents/`.
- **Generated Artifacts**:
  - Generated monolith `build/compiler.scm`, objects, and test intermediates belong strictly inside `build/`, never in the repository root.
