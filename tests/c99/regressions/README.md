# C99 Differential Fuzzing Minimal Regressions (Issue #1283)

`tests/c99/test_csmith_emi_diff.sh` automatically compiles and runs every `*.c` file in this directory with:
- `gcc -std=gnu11 -O2 -Wall -Wextra -Werror` (reference oracle)
- `bin/proteus-cc -O0`, `-O`, and `-O2`

Exact `stdout` and exit code parity is required across all optimization levels.

## 3-Step Minimal Reproducer Registration Workflow

1. **Capture failing artifact**: When `test_csmith_emi_diff.sh` detects a mismatch, it writes the failing source, diff output, and a standalone `repro.sh` into `${EMI_SAVE_DIR:-build/emi_failures}/<name>_<opt>/`.
2. **Reduce to minimal UB-free C**: Strip unrelated helpers/variables while preserving the exact mismatch against `gcc -std=gnu11 -O2 -Wall -Wextra -Werror` (and verify clean under `-fsanitize=undefined`).
3. **Register as permanent regression**: Save the reduced file here as `<issue-id>_<short_slug>.c` (for example `1259_switch_13case_arg_spill.c`) and re-run `env -u PROTEUS_GC_PROFILE make test_emi_csmith_diff`.
