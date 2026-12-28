#!/usr/bin/env bash
# ==============================================================================
# UB-Free Random C99 Differential & C-Level EMI Test Harness (Issues #1051 / #1283)
# Compares gcc -std=gnu11 -O2 vs proteus-cc across -O0 / -O / -O2 on:
#   Phase A: Permanent minimal regression cases in tests/c99/regressions/*.c
#   Phase B: Deterministic UB-free generated C99/C11 programs + EMI twins
#   Phase C: Fault-injection self-test (switch-spill & ternary-fallthrough)
# Uses PID-scoped temp dir (CWE-377) and saves reproducers to EMI_SAVE_DIR.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(dirname "$(dirname "$SCRIPT_DIR")")"
ROOT_DIR="$(dirname "$PROTEUS_DIR")"
BUILD_DIR="$PROTEUS_DIR/build/test_csmith_emi_$$"
DRIVER_RUNNER="$PROTEUS_DIR/build/c_driver_runner.scm"
SEED="${EMI_SEED:-1051}"
COUNT="${EMI_COUNT:-${NUM_CASES:-32}}"
OPT_LEVELS_STR="${EMI_OPT_LEVELS:--O0 -O -O2}"
SAVE_DIR="${EMI_SAVE_DIR:-$PROTEUS_DIR/build/emi_failures}"
REGR_DIR="$SCRIPT_DIR/regressions"
SELF_TEST_ONLY=0

for arg in "$@"; do
    case "$arg" in
        --self-test-fault-detection)
            SELF_TEST_ONLY=1
            ;;
        -h|--help)
            echo "Usage: test_csmith_emi_diff.sh [--self-test-fault-detection]"
            exit 0
            ;;
        *)
            echo "Unknown argument: $arg" >&2
            exit 1
            ;;
    esac
done

read -r -a OPT_LEVELS <<< "$OPT_LEVELS_STR"

if [ -x "$ROOT_DIR/.venv/bin/python" ]; then
    PYTHON="$ROOT_DIR/.venv/bin/python"
else
    PYTHON="python3"
fi

run_scheme_script() {
    if [ -x "$PROTEUS_DIR/bin/proteus" ]; then
        "$PROTEUS_DIR/bin/proteus" "$@"
    elif command -v gosh >/dev/null 2>&1; then
        gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context \
             -I "$PROTEUS_DIR" -I "$ROOT_DIR" "$@"
    else
        echo "[FAIL] Neither bin/proteus nor gosh is available to run Scheme script: $1" >&2
        exit 1
    fi
}

# Select Proteus C99 driver (prefer native bin/proteus-cc without GC profiling)
if [ -n "${PROTEUS_CC_BIN:-}" ] && [ -x "${PROTEUS_CC_BIN}" ]; then
    PCC_CMD=(env -u PROTEUS_GC_PROFILE "$PROTEUS_CC_BIN")
elif [ -x "$PROTEUS_DIR/bin/proteus-cc" ]; then
    PCC_CMD=(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-cc")
elif [ "${USE_GOSH:-0}" = "1" ] && command -v gosh >/dev/null 2>&1; then
    PCC_CMD=(gosh -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context
             -I "$PROTEUS_DIR" -I "$ROOT_DIR" "$DRIVER_RUNNER" --)
else
    PCC_CMD=(env "PYTHONPATH=$ROOT_DIR" "$PYTHON" -m ilisp "$DRIVER_RUNNER" --)
fi

SYS_INCS=(-I/usr/include -I/usr/include/x86_64-linux-gnu)

cleanup() {
    rm -rf "$BUILD_DIR"
}
trap cleanup EXIT

mkdir -p "$BUILD_DIR/src" "$BUILD_DIR/gcc_bin" "$BUILD_DIR/ucc_bin"

save_reproducer() {
    local name="$1"
    local opt="$2"
    local cfile="$3"
    local detail="$4"
    local dst="$SAVE_DIR/${name}_${opt#-}"
    mkdir -p "$dst"
    cp -f "$cfile" "$dst/repro.c"
    printf '%s\n' "$detail" > "$dst/diff.txt"
    cat > "$dst/repro.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
gcc -std=gnu11 -O2 -Wall -Wextra -Werror "$dst/repro.c" -o "$dst/gcc.out"
env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-cc" "$opt" -I/usr/include -I/usr/include/x86_64-linux-gnu "$dst/repro.c" -o "$dst/pcc.out"
echo "=== gcc ==="
"$dst/gcc.out" || echo "rc=\$?"
echo "=== proteus-cc $opt ==="
"$dst/pcc.out" || echo "rc=\$?"
EOF
    chmod +x "$dst/repro.sh"
    echo "[INFO] Saved failing reproducer to $dst" >&2
}

compile_and_compare() {
    local label="$1"
    local cfile="$2"
    local opt="$3"
    local gcc_bin="$4"
    local ucc_bin="$5"
    shift 5
    local extra_pcc_flags=("$@")

    "${PCC_CMD[@]}" "$opt" "${SYS_INCS[@]}" "${extra_pcc_flags[@]}" "$cfile" -o "$ucc_bin"

    local gcc_stdout="" ucc_stdout="" gcc_rc=0 ucc_rc=0
    set +e
    gcc_stdout="$(timeout 5 "$gcc_bin")"
    gcc_rc=$?
    ucc_stdout="$(timeout 5 "$ucc_bin")"
    ucc_rc=$?
    set -e

    if [ "$gcc_rc" -ne "$ucc_rc" ] || [ "$gcc_stdout" != "$ucc_stdout" ]; then
        return 1
    fi
    return 0
}

run_fault_injection_self_test() {
    local probe_dir="$BUILD_DIR/self_test"
    mkdir -p "$probe_dir"
    run_scheme_script "$PROTEUS_DIR/scripts/gen_ubfree_c99.scm" --seed "$SEED" --count 1 --out-dir "$probe_dir"
    local src="$probe_dir/fuzz_000.c"
    local ref_bin="$probe_dir/ref_gcc"
    local sw_bin="$probe_dir/fault_sw"
    local tn_bin="$probe_dir/fault_tn"

    gcc -std=gnu11 -O2 -Wall -Wextra -Werror "$src" -o "$ref_bin"

    if compile_and_compare "self_test_switch" "$src" "-O2" "$ref_bin" "$sw_bin" -DEMI_FAULT_INJECT_SWITCH; then
        echo "[FAIL] Fault-injection self-test did NOT detect injected switch-spill fault!" >&2
        exit 1
    fi
    echo "[PASS] Fault-injection self-test detected switch-spill fault (EMI_FAULT_INJECT_SWITCH)"

    if compile_and_compare "self_test_ternary" "$src" "-O2" "$ref_bin" "$tn_bin" -DEMI_FAULT_INJECT_TERNARY; then
        echo "[FAIL] Fault-injection self-test did NOT detect injected ternary-fallthrough fault!" >&2
        exit 1
    fi
    echo "[PASS] Fault-injection self-test detected ternary-fallthrough fault (EMI_FAULT_INJECT_TERNARY)"
}

if [ "$SELF_TEST_ONLY" -eq 1 ]; then
    run_fault_injection_self_test
    exit 0
fi

# ------------------------------------------------------------------------------
# Phase A: Permanent Minimal Regression Suite (tests/c99/regressions/*.c)
# ------------------------------------------------------------------------------
REGR_PASS=0
if [ -d "$REGR_DIR" ]; then
    echo "=== Phase A: Running minimal regression cases in tests/c99/regressions/ ==="
    for rfile in "$REGR_DIR"/*.c; do
        [ -e "$rfile" ] || continue
        rbase="$(basename "$rfile" .c)"
        rgcc="$BUILD_DIR/gcc_bin/regr_${rbase}"
        gcc -std=gnu11 -O2 -Wall -Wextra -Werror "$rfile" -o "$rgcc"
        for opt in "${OPT_LEVELS[@]}"; do
            rucc="$BUILD_DIR/ucc_bin/regr_${rbase}_${opt#-}"
            if ! compile_and_compare "regr_${rbase}" "$rfile" "$opt" "$rgcc" "$rucc"; then
                detail="Regression mismatch on $rbase at $opt vs gcc -O2"
                echo "[FAIL] $detail" >&2
                save_reproducer "regr_${rbase}" "$opt" "$rfile" "$detail"
                exit 1
            fi
            REGR_PASS=$((REGR_PASS + 1))
        done
        echo "  [PASS] regression $rbase (${OPT_LEVELS_STR} == gcc -O2)"
    done
fi

# ------------------------------------------------------------------------------
# Phase B: Multi-Opt-Level (-O0 / -O / -O2) vs GCC Differential Fuzz Matrix
# ------------------------------------------------------------------------------
echo "=== Phase B: Generating $COUNT deterministic UB-free C99 programs (seed=$SEED) ==="
run_scheme_script "$PROTEUS_DIR/scripts/gen_ubfree_c99.scm" --seed "$SEED" --count "$COUNT" --out-dir "$BUILD_DIR/src"

if command -v csmith >/dev/null 2>&1; then
    echo "INFO: external csmith detected at $(command -v csmith)"
else
    echo "INFO: running self-contained deterministic UB-free C99 generator (csmith optional)"
fi

C_FILES=()
for f in "$BUILD_DIR"/src/fuzz_*.c; do
    C_FILES+=("$f")
done

DIFF_PASS=0
for cfile in "${C_FILES[@]}"; do
    base="$(basename "$cfile" .c)"
    gcc_out_bin="$BUILD_DIR/gcc_bin/$base"
    gcc -std=gnu11 -O2 -Wall -Wextra -Werror "$cfile" -o "$gcc_out_bin"

    for opt in "${OPT_LEVELS[@]}"; do
        ucc_out_bin="$BUILD_DIR/ucc_bin/${base}_${opt#-}"
        if ! compile_and_compare "$base" "$cfile" "$opt" "$gcc_out_bin" "$ucc_out_bin"; then
            set +e
            g_out="$(timeout 5 "$gcc_out_bin")"; g_rc=$?
            u_out="$(timeout 5 "$ucc_out_bin")"; u_rc=$?
            set -e
            detail="$(printf 'base=%s opt=%s\ngcc -O2 rc=%s stdout=%q\nproteus-cc %s rc=%s stdout=%q' \
                "$base" "$opt" "$g_rc" "$g_out" "$opt" "$u_rc" "$u_out")"
            echo "[FAIL] Differential mismatch on $base ($opt):" >&2
            echo "$detail" >&2
            save_reproducer "$base" "$opt" "$cfile" "$detail"
            exit 1
        fi
        DIFF_PASS=$((DIFF_PASS + 1))
    done
done

# Verify C-level EMI twin equivalence at every optimization level
EMI_PASS=0
for emi_file in "$BUILD_DIR"/src/fuzz_*_emi.c; do
    base_name="$(basename "$emi_file" _emi.c)"
    for opt in "${OPT_LEVELS[@]}"; do
        opt_tag="${opt#-}"
        set +e
        orig_stdout="$(timeout 5 "$BUILD_DIR/ucc_bin/${base_name}_${opt_tag}")"
        orig_rc=$?
        emi_stdout="$(timeout 5 "$BUILD_DIR/ucc_bin/${base_name}_emi_${opt_tag}")"
        emi_rc=$?
        set -e
        if [ "$orig_rc" -ne "$emi_rc" ] || [ "$orig_stdout" != "$emi_stdout" ]; then
            detail="EMI mismatch on $base_name ($opt): orig(rc=$orig_rc)='$orig_stdout' emi(rc=$emi_rc)='$emi_stdout'"
            echo "[FAIL] $detail" >&2
            save_reproducer "${base_name}_emi" "$opt" "$emi_file" "$detail"
            exit 1
        fi
        EMI_PASS=$((EMI_PASS + 1))
    done
done

# ------------------------------------------------------------------------------
# Phase C: Fault-Injection Self-Test
# ------------------------------------------------------------------------------
echo "=== Phase C: Running fault-injection self-test ==="
run_fault_injection_self_test

echo " [RESULT] ub-free-c99-diff: $DIFF_PASS/$DIFF_PASS matched gcc -O2 across (${OPT_LEVELS_STR}), $REGR_PASS regression checks, $EMI_PASS EMI twin checks"
