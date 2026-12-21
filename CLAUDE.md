# CLAUDE.md — Using Proteus with AI Agents (External User Kit)

This file guides AI coding agents **using** Proteus to build verified DSLs, specialized compilers, and native Zero-libc binaries.
*(For governance rules on contributing to the Proteus compiler itself, see [.agents/AGENTS.md](.agents/AGENTS.md).)*

## Quick Commands

```bash
# Print compact AI-agent self-description guide (Markdown or S-expression)
./bin/proteus guide
./bin/proteus guide --format=sexpr --topic=diagnostics

# Run Scheme / DSL evaluator (tiered JIT/VM/CNG)
./bin/proteus run examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules -- 503 250 443 1

# Derive Zero-libc ELF with automatic differential oracle verification
./bin/proteus cogen examples/dsl/mini_rules/rules_interp.scm \
  --grammar examples/dsl/mini_rules/rules.peg \
  --input examples/dsl/mini_rules/sample.rules \
  --verify-oracle --fuzz-cases 100 \
  --diag-format=sexpr \
  -o build/mini_rules_bin

# Audited Axiom equivalence -> optional benchmark gate -> patch apply
./bin/proteus verify superopt bundle.sexpr --diag-format=sexpr
```

## Standardized Exit Codes (`0..4`)

Always branch on exit code first instead of regex-parsing human stderr messages:

| Exit Code | Meaning | Recommended Agent Action |
| :---: | :--- | :--- |
| `0` | Success (all checks/proofs passed) | Proceed to next step |
| `1` | Syntax / macro / type / general compile error | Read `(location ...)` and `(help ...)` and fix source |
| `2` | Axiom equivalence or Cogen differential oracle failure | Read `(counterexample ...)` and `(fix-hint ...)` and repair logic |
| `3` | Self-SAST / constant-time / CWE security policy violation | Remove unsafe or secret-dependent op per `(cwe ...)` |
| `4` | Model boundary exceeded / budget or benchmark gate failure | Simplify CFG, adjust fuel/budget, or optimize candidate |

## Structured S-Expression Diagnostics (`--diag-format=sexpr`)

```scheme
(diagnostic
  (code AXIOM-EQUIV-CEX)
  (cwe "CWE-...")
  (level error)
  (location (file "...") (line 1) (col 1))
  (message "...")
  (notes ())
  (help ("..."))
  (phase axiom-bv-solver)
  (ast-path (equiv ...))
  (counterexample (inputs ((x 0))))
  (fix-hint (patch reject-unsafe-opt)))
```

## Key References

- Full AI Agent Protocol & Autonomous Repair Loop: [docs/AI_AGENT_GUIDE.md](docs/AI_AGENT_GUIDE.md)
- Diagnostic Protocol v1.0 Formal Spec: [docs/spec_diagnostic_protocol.md](docs/spec_diagnostic_protocol.md)
- Zero-libc `seccomp-bpf` Sandbox Design (`DSN-33-48`): [docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md](docs/designs/DSN-33-48-proteus_zero_libc_seccomp_bpf_sandbox_architecture.md)
- 30-Minute Verified DSL Tutorial (`mini_rules`): [docs/guide_dsl_workbench.md](docs/guide_dsl_workbench.md)
- Verified Public Evidence & Hashes: [benchmarks/VERIFIED_MANIFEST.md](benchmarks/VERIFIED_MANIFEST.md)
- Architecture Overview (`DSN-33-25`): [docs/designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md](docs/designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
