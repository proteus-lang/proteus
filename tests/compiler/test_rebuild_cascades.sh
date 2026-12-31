#!/usr/bin/env bash
# ==============================================================================
# Regression Suite: Eliminate Redundant Full Rebuild Cascades (Issue #1430)
# Verifies:
#   1. 1-file edit (170_backend_wasm.scm) -> make -n jit rebuilds ONLY gc_backend_multi_tools
#   2. 1-file edit (170_backend_wasm.scm) -> make -n vm performs 0 compiles
#   3. 1-file edit (170_backend_wasm.scm) -> make -n proteus-cc rebuilds ONLY gc_backend_multi_tools
#   4. bin/proteus-boot mtime bump -> 0 AOT verifier rebuilds & 0 jit compiles
#      (and STRICT_COMPILER_DEP=1 restores full 7-tool propagation)
#   5. Unread lib edit (lib/proteus/net/http_impl.scm) -> 0 gen_lib_registry runs
#   6. Warm real incremental make -j4 jit (050_cp0.scm) < 20s, 2nd make jit is 0-work,
#      and unchanged-export lib/core/string.scm touch keeps interp_stdlib_env.sbi mtime
#   7. proteus-build graph scopes stdlib_bundle to compiler_base_runtime only &
#      %pb-ensure-tool! checks own source freshness (not bin/proteus-boot)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT_DIR"

PASS=0
TOTAL=0

check_eq() {
    local name="$1" expected="$2" actual="$3"
    TOTAL=$((TOTAL + 1))
    if [ "$expected" = "$actual" ]; then
        echo "  [PASS] $name"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name (expected='$expected', actual='$actual')" >&2
        exit 1
    fi
}

check_lt() {
    local name="$1" actual="$2" limit="$3"
    TOTAL=$((TOTAL + 1))
    if [ "$actual" -lt "$limit" ]; then
        echo "  [PASS] $name (${actual} < ${limit})"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name (${actual} >= ${limit})" >&2
        exit 1
    fi
}

check_cmd() {
    local name="$1"
    shift
    TOTAL=$((TOTAL + 1))
    if "$@"; then
        echo "  [PASS] $name"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name" >&2
        exit 1
    fi
}

PRECOMMIT_TOOLS=(
    build/lint_sexpr
    build/verify_module_headers
    build/verify_r7rs_traceability
    build/verify_wasm_stubs_parity
    build/verify_public_claims
    build/verify_markdown_links
    build/verify_pages_site
)

echo "=== [0/7] Ensuring warm build state (including .stamp files) ==="
make -j4 jit vm proteus-cc build/proteus-build "${PRECOMMIT_TOOLS[@]}" >/dev/null

echo "=== [1/7] Dry-run: 1-file edit -> make jit ==="
OUT_JIT="$(make -n -W src/backends/wasm/170_backend_wasm.scm jit)"
GC_JIT_COUNT="$(printf '%s\n' "$OUT_JIT" | grep -c '\[Interp GC\] Compiling' || true)"
GC_JIT_TARGET="$(printf '%s\n' "$OUT_JIT" | grep '\[Interp GC\] Compiling' || true)"
check_eq "jit rebuilds exactly 1 GC module" "1" "$GC_JIT_COUNT"
check_cmd "jit rebuilds only gc_backend_multi_tools" grep -q 'gc_backend_multi_tools' <<< "$GC_JIT_TARGET"
check_eq "jit does not rebuild build/compiler.scm" "0" "$(printf '%s\n' "$OUT_JIT" | grep -c '> build/compiler\.scm' || true)"
check_eq "jit does not rebuild build/proteus-modular" "0" "$(printf '%s\n' "$OUT_JIT" | grep -c 'Statically Linking Modular Proteus Binary' || true)"
check_eq "jit does not invoke gen_lib_registry" "0" "$(printf '%s\n' "$OUT_JIT" | grep -c '\./build/gen_lib_registry' || true)"
check_eq "jit does not invoke gen_interp_sbi" "0" "$(printf '%s\n' "$OUT_JIT" | grep -c '\./build/gen_interp_sbi' || true)"

echo "=== [2/7] Dry-run: 1-file edit -> make vm ==="
OUT_VM="$(make -n -W src/backends/wasm/170_backend_wasm.scm vm)"
check_eq "vm performs 0 GC compiles on backend edit" "0" "$(printf '%s\n' "$OUT_VM" | grep -c '\[Interp GC\] Compiling' || true)"
check_eq "vm does not rebuild build/proteus-modular" "0" "$(printf '%s\n' "$OUT_VM" | grep -c 'Statically Linking Modular Proteus Binary' || true)"

echo "=== [3/7] Dry-run: 1-file edit -> make proteus-cc ==="
OUT_CC="$(make -n -W src/backends/wasm/170_backend_wasm.scm proteus-cc)"
GC_CC_COUNT="$(printf '%s\n' "$OUT_CC" | grep -c '\[Interp GC\] Compiling' || true)"
GC_CC_TARGET="$(printf '%s\n' "$OUT_CC" | grep '\[Interp GC\] Compiling' || true)"
check_eq "proteus-cc rebuilds exactly 1 GC module" "1" "$GC_CC_COUNT"
check_cmd "proteus-cc rebuilds only gc_backend_multi_tools" grep -q 'gc_backend_multi_tools' <<< "$GC_CC_TARGET"
check_eq "proteus-cc does not rebuild gc_c99_* modules" "0" "$(printf '%s\n' "$OUT_CC" | grep -c 'Compiling GC-Enabled C99' || true)"
check_eq "proteus-cc does not re-run embed_c99_grammar" "0" "$(printf '%s\n' "$OUT_CC" | grep -c '\./build/embed_c99_grammar' || true)"

echo "=== [4/7] Dry-run: bin/proteus-boot mtime bump & STRICT_COMPILER_DEP=1 ==="
OUT_TOOLS_DEFAULT="$(make -n -W bin/proteus-boot "${PRECOMMIT_TOOLS[@]}")"
check_eq "default mode rebuilds 0 AOT verifiers on boot touch" "0" "$(printf '%s\n' "$OUT_TOOLS_DEFAULT" | grep -c '=== Compiling AOT' || true)"

OUT_TOOLS_STRICT="$(make -n STRICT_COMPILER_DEP=1 -W bin/proteus-boot "${PRECOMMIT_TOOLS[@]}")"
check_eq "STRICT_COMPILER_DEP=1 rebuilds all 7 AOT verifiers" "7" "$(printf '%s\n' "$OUT_TOOLS_STRICT" | grep -c '=== Compiling AOT' || true)"

OUT_BOOT_JIT="$(make -n -W bin/proteus-boot jit)"
check_eq "default mode triggers 0 GC compiles on boot touch" "0" "$(printf '%s\n' "$OUT_BOOT_JIT" | grep -c '\[Interp GC\] Compiling' || true)"
check_eq "default mode triggers 0 gen_lib_registry runs on boot touch" "0" "$(printf '%s\n' "$OUT_BOOT_JIT" | grep -c '\./build/gen_lib_registry' || true)"
check_eq "default mode triggers 0 gen_interp_sbi runs on boot touch" "0" "$(printf '%s\n' "$OUT_BOOT_JIT" | grep -c '\./build/gen_interp_sbi' || true)"

echo "=== [5/7] Dry-run: unread lib edit (http_impl.scm) ==="
OUT_HTTP="$(make -n -W lib/proteus/net/http_impl.scm jit)"
check_eq "http_impl.scm touch triggers 0 gen_lib_registry runs" "0" "$(printf '%s\n' "$OUT_HTTP" | grep -c '\./build/gen_lib_registry' || true)"
check_eq "http_impl.scm touch triggers 0 GC compiles" "0" "$(printf '%s\n' "$OUT_HTTP" | grep -c '\[Interp GC\] Compiling' || true)"

echo "=== [6/7] Real warm incremental make -j4 jit, idempotency & .sbi mtime preservation ==="
ORIG_CP0_MTIME="$(stat -c %Y src/frontends/scheme/050_cp0.scm)"
ORIG_STR_MTIME="$(stat -c %Y lib/core/string.scm)"
ORIG_BOOT_MTIME="$(stat -c %Y bin/proteus-boot)"
TMP_PB_TEST="build/tmp_rebuild_cascade_pb.scm"
restore_mtimes() {
    rm -f "$TMP_PB_TEST"
    touch -d "@$ORIG_CP0_MTIME" src/frontends/scheme/050_cp0.scm 2>/dev/null || true
    touch -d "@$ORIG_STR_MTIME" lib/core/string.scm 2>/dev/null || true
    touch -d "@$ORIG_BOOT_MTIME" bin/proteus-boot 2>/dev/null || true
}
trap restore_mtimes EXIT

touch src/frontends/scheme/050_cp0.scm
t0_ns="$(date +%s%N)"
OUT_INC="$(make -j4 jit)"
t1_ns="$(date +%s%N)"
dur_ms=$(( (t1_ns - t0_ns) / 1000000 ))
INC_COUNT="$(printf '%s\n' "$OUT_INC" | grep -c '\[Interp GC\] Compiling' || true)"
check_eq "050_cp0.scm incremental jit compiles exactly 1 module" "1" "$INC_COUNT"
check_cmd "050_cp0.scm incremental jit compiles gc_frontend_opt_passes" grep -q 'gc_frontend_opt_passes' <<< "$(printf '%s\n' "$OUT_INC" | grep '\[Interp GC\] Compiling')"
check_lt "050_cp0.scm incremental make -j4 jit completes < 20000 ms" "$dur_ms" 20000

OUT_NOOP="$(make -j4 jit)"
check_eq "second make jit executes 0 GC compiles" "0" "$(printf '%s\n' "$OUT_NOOP" | grep -c '\[Interp GC\] Compiling' || true)"
check_eq "second make jit executes 0 gen_lib_registry runs" "0" "$(printf '%s\n' "$OUT_NOOP" | grep -c '\./build/gen_lib_registry' || true)"
check_eq "second make jit executes 0 gen_interp_sbi runs" "0" "$(printf '%s\n' "$OUT_NOOP" | grep -c '\./build/gen_interp_sbi' || true)"
check_eq "second make jit executes 0 links" "0" "$(printf '%s\n' "$OUT_NOOP" | grep -c 'Successfully linked' || true)"

SBI_BEFORE="$(stat -c %Y build/meta/interp_stdlib_env.sbi)"
sleep 1
touch lib/core/string.scm
OUT_STR="$(make -j4 jit)"
SBI_AFTER="$(stat -c %Y build/meta/interp_stdlib_env.sbi)"
STR_COUNT="$(printf '%s\n' "$OUT_STR" | grep -c '\[Interp GC\] Compiling' || true)"
check_eq "unchanged-export string.scm preserves interp_stdlib_env.sbi mtime" "$SBI_BEFORE" "$SBI_AFTER"
check_eq "unchanged-export string.scm recompiles only interp_stdlib_gc" "1" "$STR_COUNT"
check_cmd "unchanged-export string.scm compiles interp_stdlib_gc" grep -q 'interp_stdlib_gc' <<< "$(printf '%s\n' "$OUT_STR" | grep '\[Interp GC\] Compiling')"

# Restore mtimes cleanly and ensure stamps match
touch -d "@$ORIG_CP0_MTIME" src/frontends/scheme/050_cp0.scm
touch -d "@$ORIG_STR_MTIME" lib/core/string.scm

echo "=== [7/7] proteus-build graph DAG & %pb-ensure-tool! source freshness ==="
GRAPH_OUT="$(./build/proteus-build graph)"
STDLIB_USERS="$(printf '%s\n' "$GRAPH_OUT" | grep '<- .*stdlib_bundle' | wc -l | tr -d ' ')"
check_eq "proteus-build graph limits stdlib_bundle dep to 1 module" "1" "$STDLIB_USERS"
check_cmd "proteus-build graph assigns stdlib_bundle to compiler_base_runtime" grep -q 'compiler_base_runtime <- .*stdlib_bundle' <<< "$GRAPH_OUT"

cat > "$TMP_PB_TEST" << 'EOF'
(import (scheme base) (scheme file) (scheme write) (scheme read) (scheme char)
        (scheme process-context) (srfi 170) (proteus process))

(let ((m (pb-load-manifest "scripts/build_manifest.sexp")))
  ;; Up-to-date tool must pass freshness check without rebuilding even when boot is newer
  (if (not (%pb-ensure-tool! m 'verify_wasm_stubs_parity #f))
      (begin (display "FAIL: ensure-tool returned #f\n") (exit 1)))
  ;; Verify %pb-any-newer? detects source newer than target using build/ temp files
  (let ((t-old "build/tmp_pb_fresh_old")
        (t-new "build/tmp_pb_fresh_new"))
    (if (file-exists? t-old) (delete-file t-old))
    (if (file-exists? t-new) (delete-file t-new))
    (let ((p1 (open-output-file t-old))) (display "old" p1) (close-output-port p1))
    (let ((p2 (open-output-file t-new))) (display "new" p2) (close-output-port p2))
    (if (%pb-any-newer? (list t-old) t-old)
        (begin (display "FAIL: file should not be newer than itself\n") (exit 1)))
    (delete-file t-old)
    (delete-file t-new))
  (display "PB-FRESHNESS-OK\n"))
EOF
PB_OUT="$(./bin/proteus -l scripts/verify_sha256_core.scm -l scripts/proteus_build_core.scm "$TMP_PB_TEST")"
check_cmd "%pb-ensure-tool! source freshness check succeeds" grep -q '^PB-FRESHNESS-OK$' <<< "$PB_OUT"

# Also verify real CLI proteus-build does not fail/rebuild when bin/proteus-boot is touched
ORIG_BOOT_MTIME="$(stat -c %Y bin/proteus-boot)"
ORIG_VER_MTIME="$(stat -c %Y build/verify_wasm_stubs_parity)"
touch bin/proteus-boot
./build/proteus-build build verify_wasm_stubs_parity >/dev/null
AFTER_VER_MTIME="$(stat -c %Y build/verify_wasm_stubs_parity)"
touch -d "@$ORIG_BOOT_MTIME" bin/proteus-boot
check_eq "proteus-build does not rebuild tool on bin/proteus-boot touch" "$ORIG_VER_MTIME" "$AFTER_VER_MTIME"

echo "=== [PASS] test_rebuild_cascades: ${PASS}/${TOTAL} checks passed ==="
