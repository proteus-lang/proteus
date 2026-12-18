#!/bin/bash
set -euo pipefail

# =======================================================================
# Unit Test Suite: Bootstrap Diagnostics & Fallback Trace (Issue #605)
# =======================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
ROOT_DIR="$PROTEUS_DIR"
TEST_TMP="$PROTEUS_DIR/build/test_diagnostics_tmp"

mkdir -p "$TEST_TMP"

TESTS_RUN=0
TESTS_PASSED=0

assert_true() {
    local label="$1"
    local condition="$2"
    TESTS_RUN=$((TESTS_RUN + 1))
    if [ "$condition" = "1" ]; then
        TESTS_PASSED=$((TESTS_PASSED + 1))
        echo -e "  \033[1;32m[PASS]\033[0m $label"
    else
        echo -e "  \033[1;31m[FAIL]\033[0m $label" >&2
        exit 1
    fi
}

echo "======================================================="
echo " Starting Issue #605 (Bootstrap Diagnostics) Test Suite"
echo "======================================================="

# Extract diagnose_stage_failure definition from bootstrap.sh to test in isolation
EXTRACTED_LIB="$TEST_TMP/diag_lib.sh"
cat << 'EOF' > "$EXTRACTED_LIB"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PROTEUS_DIR="$ROOT_DIR"
BUILD_DIR="$PROTEUS_DIR/build"
PYTHON_BIN="python3"
if [ -x "$ROOT_DIR/.venv/bin/python" ]; then
    PYTHON_BIN="$ROOT_DIR/.venv/bin/python"
fi
BOOT_BIN="$PROTEUS_DIR/bin/proteus-boot"
GOSH_BIN="$(command -v gosh 2>/dev/null || true)"
EOF

# Extract diagnose_stage_failure function from bootstrap.sh
sed -n '/^BOOTSTRAP_DIAGNOSE=/,/^check_asm_output()/p' "$PROTEUS_DIR/bootstrap.sh" | sed '$d' >> "$EXTRACTED_LIB"

# Prepare small sample Scheme input files
SAMPLE_INPUT="$TEST_TMP/sample_input.scm"
echo "(display 42)" > "$SAMPLE_INPUT"

SAMPLE_ERR_INPUT="$TEST_TMP/sample_err_input.scm"
echo "(undefined-variable-for-diag-test 1 2 3)" > "$SAMPLE_ERR_INPUT"

# --- Group 1: Advisory Banner & Error Classification ---
echo "--- Group 1: Advisory Banner & Error Classification ---"

# Test SIGSEGV classification (exit code 139)
OUT1="$TEST_TMP/out1.log"
(
    source "$EXTRACTED_LIB"
    export BOOTSTRAP_DIAGNOSE=1
    diagnose_stage_failure "Stage 2 (scheme-stage1)" "/dev/null" 139 "Crash during execution" "$SAMPLE_INPUT"
) > "$OUT1" 2>&1 || true

has_banner=$(grep -q "\[DIAGNOSTIC ADVISORY\] Bootstrap Stage Failure Detected!" "$OUT1" && echo 1 || echo 0)
assert_true "Advisory banner displayed on failure" "$has_banner"

has_sigsegv=$(grep -q "Segmentation fault (SIGSEGV)" "$OUT1" && echo 1 || echo 0)
assert_true "Exit code 139 classified as SIGSEGV" "$has_sigsegv"

# Test Scheme runtime exception classification
OUT2="$TEST_TMP/out2.log"
DUMMY_ERR_ASM="$TEST_TMP/dummy_err.s"
echo "*** ERROR: unbound variable: car" > "$DUMMY_ERR_ASM"
(
    source "$EXTRACTED_LIB"
    export BOOTSTRAP_DIAGNOSE=1
    diagnose_stage_failure "Stage 1 (native)" "$DUMMY_ERR_ASM" 0 "Runtime exception" "$SAMPLE_INPUT"
) > "$OUT2" 2>&1 || true

has_extracted=$(grep -q "\*\*\* ERROR: unbound variable: car" "$OUT2" && echo 1 || echo 0)
assert_true "Runtime error message extracted and displayed" "$has_extracted"

# --- Group 2: Suppression with BOOTSTRAP_DIAGNOSE=0 ---
echo "--- Group 2: Suppression with BOOTSTRAP_DIAGNOSE=0 ---"

OUT3="$TEST_TMP/out3.log"
(
    source "$EXTRACTED_LIB"
    export BOOTSTRAP_DIAGNOSE=0
    diagnose_stage_failure "Stage 2 (scheme-stage1)" "/dev/null" 139 "Crash" "$SAMPLE_INPUT"
) > "$OUT3" 2>&1 || true

is_suppressed=$([ ! -s "$OUT3" ] && echo 1 || echo 0)
assert_true "Diagnostics completely suppressed when BOOTSTRAP_DIAGNOSE=0" "$is_suppressed"

# --- Group 3: Recursion Guard ---
echo "--- Group 3: Recursion Guard ---"

OUT4="$TEST_TMP/out4.log"
(
    source "$EXTRACTED_LIB"
    export BOOTSTRAP_DIAGNOSE=1
    _DIAGNOSING=1
    diagnose_stage_failure "Stage 2" "/dev/null" 1 "Recursive call test" "$SAMPLE_INPUT"
) > "$OUT4" 2>&1 || true

is_recursion_guarded=$([ ! -s "$OUT4" ] && echo 1 || echo 0)
assert_true "Recursion guard (_DIAGNOSING=1) prevents repeated diagnosis" "$is_recursion_guarded"

# --- Group 4: Direct Fallback Command Output ---
echo "--- Group 4: Direct Fallback Command Output ---"

has_repro_cmd=$(grep -q "Direct Reproduction Command" "$OUT1" && echo 1 || echo 0)
assert_true "Direct reproduction command provided in output" "$has_repro_cmd"

# --- Group 5: Secondary Diagnostic Trace Execution ---
echo "--- Group 5: Secondary Diagnostic Trace Execution ---"

OUT5="$TEST_TMP/out5.log"
(
    source "$EXTRACTED_LIB"
    export BOOTSTRAP_DIAGNOSE=1
    diagnose_stage_failure "Stage 2 (scheme-stage1)" "/dev/null" 1 "Unbound variable error" "$SAMPLE_ERR_INPUT"
) > "$OUT5" 2>&1 || true

has_fallback_attempt=$(grep -E -q "Executing Secondary Diagnostic Fallback Trace" "$OUT5" && echo 1 || echo 0)
assert_true "Secondary diagnostic fallback execution triggered" "$has_fallback_attempt"

# --- Group 6: Proteus Interpreter Stage 1 Flags in --help (Issue #1072) ---
echo "--- Group 6: Proteus Interpreter Stage 1 Flags in --help (Issue #1072) ---"

HELP_OUT="$TEST_TMP/help.log"
bash "$PROTEUS_DIR/bootstrap.sh" --help > "$HELP_OUT" 2>&1
for flag in --with-proteus-vm --with-proteus --with-proteus-no-jit --with-proteus-cng; do
    has_flag=$(grep -q -- "$flag" "$HELP_OUT" && echo 1 || echo 0)
    assert_true "bootstrap.sh --help lists $flag" "$has_flag"
done

# --- Group 7: Mutually Exclusive Stage 1 Host Interpreter Validation (Issue #1072) ---
echo "--- Group 7: Mutually Exclusive Stage 1 Host Interpreter Validation (Issue #1072) ---"

check_mutex_conflict() {
    local desc="$1"
    shift
    local err_file="$TEST_TMP/mutex_$(echo "$desc" | tr ' /-' '___').log"
    local rc=0
    bash "$PROTEUS_DIR/bootstrap.sh" "$@" > "$err_file" 2>&1 || rc=$?
    local failed_cleanly=0
    if [ "$rc" -ne 0 ] && grep -qiE "mutually exclusive|conflict" "$err_file"; then
        failed_cleanly=1
    fi
    assert_true "Mutually exclusive flags fail closed ($desc)" "$failed_cleanly"
}

check_mutex_conflict "vm+gosh" --with-proteus-vm --with-gosh
check_mutex_conflict "vm+jit" --with-proteus-vm --with-proteus
check_mutex_conflict "jit+no-jit" --with-proteus --with-proteus-no-jit
check_mutex_conflict "cng+ilisp" --with-proteus-cng --from-ilisp

# --- Group 8: Proteus VM + R7RS Loader Smoke Compilation of 42 (Issue #1072) ---
echo "--- Group 8: Proteus VM + R7RS Loader Smoke Compilation of 42 (Issue #1072) ---"

if [ ! -x "$PROTEUS_DIR/bin/proteus-vm" ]; then
    make -C "$PROTEUS_DIR" bin/proteus-vm > "$TEST_TMP/build_vm.log" 2>&1
fi

SMOKE_ASM="$TEST_TMP/smoke_42.s"
SMOKE_OBJ="$TEST_TMP/smoke_42.o"
SMOKE_BIN="$TEST_TMP/smoke_42"
SMOKE_ERR="$TEST_TMP/smoke_42.err"
SMOKE_OUT=""
smoke_ok=0
if printf '42\n' | env PROTEUS_GC_PROFILE=compiler PROTEUS_VM_MAX_STACK=131072 PROTEUS_VM_FUEL=unlimited \
    PROTEUS_LOADER_COMPAT=1 PROTEUS_LOADER_SILENT=1 PROTEUS_LOADER_TARGET="$PROTEUS_DIR/build/compiler.scm" \
    "$PROTEUS_DIR/bin/proteus-vm" --max-stack 131072 --fuel unlimited \
    "$PROTEUS_DIR/tools/r7rs_define_macro_loader.scm" > "$SMOKE_ASM" 2> "$SMOKE_ERR"; then
    if as --64 "$SMOKE_ASM" -o "$SMOKE_OBJ" && \
       ld -m elf_x86_64 -static --gc-sections "$SMOKE_OBJ" -o "$SMOKE_BIN"; then
        SMOKE_OUT="$(PROTEUS_PRINT_RESULT=1 "$SMOKE_BIN" 2>/dev/null || true)"
        if [ "$SMOKE_OUT" = "42" ]; then
            smoke_ok=1
        fi
    fi
fi
assert_true "bin/proteus-vm + r7rs_define_macro_loader + build/compiler.scm compiles 42 -> 42" "$smoke_ok"

# --- Group 9: Forced 4 MB Nursery Minor GC Compilation (PROTEUS_GC_PROFILE=standard, Issue #1076) ---
echo "--- Group 9: Forced 4 MB Nursery Minor GC Compilation (Issue #1076) ---"

STD_ASM="$TEST_TMP/std_42.s"
STD_OBJ="$TEST_TMP/std_42.o"
STD_BIN="$TEST_TMP/std_42"
STD_ERR="$TEST_TMP/std_42.err"
STD_OUT=""
std_ok=0
if printf '42\n' | env PROTEUS_GC_PROFILE=standard PROTEUS_VM_MAX_STACK=131072 PROTEUS_VM_FUEL=unlimited \
    PROTEUS_LOADER_COMPAT=1 PROTEUS_LOADER_SILENT=1 PROTEUS_LOADER_TARGET="$PROTEUS_DIR/build/compiler.scm" \
    "$PROTEUS_DIR/bin/proteus-vm" --max-stack 131072 --fuel unlimited \
    "$PROTEUS_DIR/tools/r7rs_define_macro_loader.scm" > "$STD_ASM" 2> "$STD_ERR"; then
    if ! grep -q "unbound variable" "$STD_ERR" && \
       as --64 "$STD_ASM" -o "$STD_OBJ" && \
       ld -m elf_x86_64 -static --gc-sections "$STD_OBJ" -o "$STD_BIN"; then
        STD_OUT="$(PROTEUS_PRINT_RESULT=1 "$STD_BIN" 2>/dev/null || true)"
        if [ "$STD_OUT" = "42" ]; then
            std_ok=1
        fi
    fi
fi
assert_true "bin/proteus-vm under PROTEUS_GC_PROFILE=standard (4MB nursery) compiles 42 -> 42 cleanly" "$std_ok"

# --- Group 10: Precompiled .ubc Bytecode Cache Round-Trip & Tamper Rejection (Issue #1079) ---
echo "--- Group 10: Precompiled .ubc Bytecode Cache Round-Trip & Tamper Rejection (Issue #1079) ---"

UBC_SRC="$TEST_TMP/ubc_prog.scm"
UBC_FILE="$TEST_TMP/ubc_prog.ubc"
UBC_ERR="$TEST_TMP/ubc_err.log"
cat << 'EOF' > "$UBC_SRC"
(define (ubc-helper x y) (list x (+ x y) (string-append "k" "v")))
(ubc-helper 10 32)
EOF

ubc_roundtrip_ok=0
if "$PROTEUS_DIR/bin/proteus-vm" --emit-ubc "$UBC_FILE" "$UBC_SRC" > /dev/null 2> "$UBC_ERR" && [ -s "$UBC_FILE" ]; then
    UBC_OUT="$("$PROTEUS_DIR/bin/proteus-vm" -p --load-ubc "$UBC_FILE" 2> "$UBC_ERR" || true)"
    if [ "$UBC_OUT" = '(10 42 "kv")' ]; then
        ubc_roundtrip_ok=1
    fi
fi
assert_true "bin/proteus-vm --emit-ubc / --load-ubc round-trip executes cleanly" "$ubc_roundtrip_ok"

# Tamper check 1: invalid magic header
UBC_BAD_MAGIC="$TEST_TMP/bad_magic.ubc"
sed 's/proteus-ubc-v1/evil-magic-v9/' "$UBC_FILE" > "$UBC_BAD_MAGIC"
bad_magic_rejected=0
if ! "$PROTEUS_DIR/bin/proteus-vm" --load-ubc "$UBC_BAD_MAGIC" > "$TEST_TMP/bad1.out" 2> "$TEST_TMP/bad1.err"; then
    if [ ! -s "$TEST_TMP/bad1.out" ] && grep -qi "verification failed" "$TEST_TMP/bad1.err"; then
        bad_magic_rejected=1
    fi
fi
assert_true ".ubc tamper rejected on invalid magic header" "$bad_magic_rejected"

# Tamper check 2: mismatched ISA op-max version
UBC_BAD_ISA="$TEST_TMP/bad_isa.ubc"
sed 's/(proteus-ubc-v1 [0-9]\+/(proteus-ubc-v1 999/' "$UBC_FILE" > "$UBC_BAD_ISA"
bad_isa_rejected=0
if ! "$PROTEUS_DIR/bin/proteus-vm" --load-ubc "$UBC_BAD_ISA" > "$TEST_TMP/bad2.out" 2> "$TEST_TMP/bad2.err"; then
    if [ ! -s "$TEST_TMP/bad2.out" ] && grep -qi "verification failed" "$TEST_TMP/bad2.err"; then
        bad_isa_rejected=1
    fi
fi
assert_true ".ubc tamper rejected on mismatched ISA op-max version" "$bad_isa_rejected"

# Tamper check 3: corrupt code vector caught by verify-bytecode-proto (#(15) -> #(99 15))
UBC_BAD_OP="$TEST_TMP/bad_op.ubc"
sed 's/#(15)/#(99 15)/' "$UBC_FILE" > "$UBC_BAD_OP"
# Fallback if no #(15) occurred: inject illegal opcode 999 at any code vector #(
if cmp -s "$UBC_FILE" "$UBC_BAD_OP"; then
    python3 -c '
s = open("'"$UBC_FILE"'").read()
i = s.find("(p ")
j = s.find("#(", i)
open("'"$UBC_BAD_OP"'", "w").write(s[:j+2] + "999 " + s[j+2:])
'
fi
bad_op_rejected=0
if ! "$PROTEUS_DIR/bin/proteus-vm" --load-ubc "$UBC_BAD_OP" > "$TEST_TMP/bad3.out" 2> "$TEST_TMP/bad3.err"; then
    if [ ! -s "$TEST_TMP/bad3.out" ] && grep -qi "verification failed" "$TEST_TMP/bad3.err"; then
        bad_op_rejected=1
    fi
fi
assert_true ".ubc tamper rejected on invalid opcode via verify-bytecode-proto" "$bad_op_rejected"

echo "--- Group 11: Tiered JIT External Symbol & Pure Named-Let Promotion (Issue #1078) ---"
TIER1_SRC="$TEST_TMP/tier1_cov.scm"
TIER1_ERR="$TEST_TMP/tier1_err.log"
cat << 'EOF' > "$TIER1_SRC"
(define (hot-tier1-fn xs target s)
  (let loop ((cur xs) (idx 0) (acc 0))
    (if (null? cur)
        (if (and (equal? target (cadddr xs))
                 (assq 'b '((a . 1) (b . 2)))
                 (pair? (memq 'y '(x y z)))
                 (string=? s "kv")
                 (= (length xs) 4)
                 (eqv? (caddr xs) 3))
            acc
            -1)
        (loop (cdr cur) (+ idx 1) (+ acc (car cur))))))

(let lp ((k 0) (res 0))
  (if (= k 80)
      res
      (let ((tmp (list 1 2 3 (+ 4 0))))
        (lp (+ k 1) (hot-tier1-fn tmp 4 "kv")))))
EOF

tier1_ok=0
tier1_stats_ok=0
TIER1_OUT="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats -p "$TIER1_SRC" 2> "$TIER1_ERR" || true)"
if [ "$TIER1_OUT" = "10" ] && ! grep -q "Unbound Symbol" "$TIER1_ERR"; then
    tier1_ok=1
fi
if grep -qE "promotions=[1-9][0-9]* dispatches=[1-9][0-9]*" "$TIER1_ERR"; then
    tier1_stats_ok=1
fi
DEF_OUT="$("$PROTEUS_DIR/bin/proteus" --stats -p -e "42" 2>"$TEST_TMP/def_mode_err.log" || true)"
def_ok=0
if [ "$DEF_OUT" = "42" ] && grep -q "Tiered JIT Stats" "$TEST_TMP/def_mode_err.log"; then def_ok=1; fi
assert_true "bin/proteus defaults to --mode=tiered (Issue #1082)" "$def_ok"
assert_true "bin/proteus --mode=tiered resolves equal?/memq/assq/named-let with 0 Unbound Symbol errors" "$tier1_ok"
assert_true "bin/proteus --mode=tiered reports promotions>=1 and dispatches>=1" "$tier1_stats_ok"

tier1_gc_ok=0
TIER1_GC_OUT="$(PROTEUS_GC_PROFILE=standard "$PROTEUS_DIR/bin/proteus" --mode=tiered -p "$TIER1_SRC" 2> "$TEST_TMP/tier1_gc_err.log" || true)"
if [ "$TIER1_GC_OUT" = "10" ] && ! grep -q "Unbound Symbol" "$TEST_TMP/tier1_gc_err.log"; then
    tier1_gc_ok=1
fi
assert_true "bin/proteus --mode=tiered survives PROTEUS_GC_PROFILE=standard (4MB nursery) under host allocation stress" "$tier1_gc_ok"

TIER1_TRANS_SRC="$TEST_TMP/tier1_trans.scm"
cat <<'EOF' > "$TIER1_TRANS_SRC"
(define (pure-leaf a b)
  (if (even? a) (+ a b) (- a b)))

(define (pure-caller x y)
  (if (positive? x)
      (+ (pure-leaf x y) (pure-leaf (+ x 1) y))
      0))

(define first-sum
  (let lp ((k 0) (acc 0))
    (if (= k 60)
        acc
        (lp (+ k 1) (+ acc (pure-caller 4 1))))))

(set! pure-leaf (lambda (a b) (+ (* a b) 10)))

(define second-val (pure-caller 4 1))
(+ first-sum second-val)
EOF

tier1_trans_ok=0
TIER1_TRANS_OUT="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats -p "$TIER1_TRANS_SRC" 2> "$TEST_TMP/tier1_trans_err.log" || true)"
if [ "$TIER1_TRANS_OUT" = "569" ] && \
   ! grep -q "Unbound Symbol" "$TEST_TMP/tier1_trans_err.log" && \
   grep -qE "promotions=[1-9][0-9]* dispatches=[1-9][0-9]*" "$TEST_TMP/tier1_trans_err.log"; then
    tier1_trans_ok=1
fi
assert_true "bin/proteus --mode=tiered promotes transitive pure callees and invalidates on set!" "$tier1_trans_ok"

TIER1_ALLOC_SRC="$TEST_TMP/tier1_alloc_gc.scm"
cat <<'EOF' > "$TIER1_ALLOC_SRC"
(define (make-pair-chain n)
  (let loop ((i 0) (acc '()))
    (if (= i n)
        (car (car acc))
        (loop (+ i 1) (cons (list i (+ i 1)) acc)))))

(let outer ((k 0) (sum 0))
  (if (= k 400)
      sum
      (outer (+ k 1) (+ sum (make-pair-chain 700)))))
EOF

tier1_alloc_gc_ok=0
TIER1_ALLOC_OUT="$(PROTEUS_GC_PROFILE=standard "$PROTEUS_DIR/bin/proteus" --mode=tiered --tier1-threshold=16 --stats -p "$TIER1_ALLOC_SRC" 2> "$TEST_TMP/tier1_alloc_err.log" || true)"
if [ "$TIER1_ALLOC_OUT" = "279600" ] && \
   ! grep -q "Unbound Symbol" "$TEST_TMP/tier1_alloc_err.log" && \
   grep -qE "promotions=[1-9][0-9]* dispatches=[1-9][0-9]*" "$TEST_TMP/tier1_alloc_err.log"; then
    tier1_alloc_gc_ok=1
fi
assert_true "bin/proteus --mode=tiered allocating cons/list survives 4MB nursery GC (>19MB allocs)" "$tier1_alloc_gc_ok"

TIER1_GVAR_SRC="$TEST_TMP/tier1_gvar_sym.scm"
cat <<'EOF' > "$TIER1_GVAR_SRC"
(define *gbox* (cons 10 '()))
(define *gmult* 2)

(define (use-gvar-and-sym sym)
  (+ (* (car *gbox*) *gmult*)
     (string-length (symbol->string sym))))

(define p1
  (let lp ((k 0) (acc 0))
    (if (= k 50)
        acc
        (lp (+ k 1) (+ acc (use-gvar-and-sym 'alpha))))))

(set-car! *gbox* 20)
(set! *gmult* 3)
(define p2 (use-gvar-and-sym 'beta))
(+ p1 p2)
EOF

tier1_gvar_ok=0
TIER1_GVAR_OUT="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --tier1-threshold=16 --stats -p "$TIER1_GVAR_SRC" 2> "$TEST_TMP/tier1_gvar_err.log" || true)"
if [ "$TIER1_GVAR_OUT" = "1314" ] && \
   ! grep -q "Unbound Symbol" "$TEST_TMP/tier1_gvar_err.log" && \
   grep -qE "promotions=[1-9][0-9]* dispatches=[1-9][0-9]*" "$TEST_TMP/tier1_gvar_err.log"; then
    tier1_gvar_ok=1
fi
assert_true "bin/proteus --mode=tiered promotes global reads + symbol->string with live updates" "$tier1_gvar_ok"

# ---------------------------------------------------------
# Group 12: Whole-Module CNG & CoW Batch Execution (Issue #1077)
# ---------------------------------------------------------
echo ""
echo "[Group 12] Testing bin/proteus-cng --cng-whole-module & --cng-batch (Issue #1077)..."

CNG_WM_OUT="$(PROTEUS_GC_PROFILE=standard "$PROTEUS_DIR/bin/proteus-cng" --cng-whole-module --stats -p -e '(define *g* (cons 0 (quote ()))) (let loop ((i 0)) (if (= i 100000) (car *g*) (begin (set-car! *g* (+ (car *g*) 1)) (let ((tmp (list i (+ i 1)))) (loop (+ i 1))))))' 2> "$TEST_TMP/cng_wm_err.log" || true)"
cng_wm_ok=0
if [ "$CNG_WM_OUT" = "100000" ] && grep -q "CNG Whole-Module Stats" "$TEST_TMP/cng_wm_err.log"; then
    cng_wm_ok=1
fi
assert_true "bin/proteus-cng --cng-whole-module executes with cooperative 4MB nursery GC" "$cng_wm_ok"

CNG_BATCH_PROG="$TEST_TMP/cng_batch_prog.scm"
cat <<'EOF' > "$CNG_BATCH_PROG"
(define (sum-stream)
  (let loop ((acc 0))
    (let ((x (read)))
      (if (eof-object? x)
          (begin
            (display acc)
            (newline))
          (loop (+ acc x))))))
(sum-stream)
EOF
printf "10\n20\n12\n" > "$TEST_TMP/cng_in1.txt"
printf "100\n23\n" > "$TEST_TMP/cng_in2.txt"
cat <<EOF > "$TEST_TMP/cng_batch_manifest.scm"
("$TEST_TMP/cng_in1.txt" "$TEST_TMP/cng_out1.txt")
("$TEST_TMP/cng_in2.txt" "$TEST_TMP/cng_out2.txt")
EOF
cng_batch_ok=0
if "$PROTEUS_DIR/bin/proteus-cng" --cng-whole-module --cng-batch "$TEST_TMP/cng_batch_manifest.scm" --cng-jobs 2 --stats "$CNG_BATCH_PROG" 2> "$TEST_TMP/cng_batch_err.log"; then
    out1="$(tr -d '\r\n' < "$TEST_TMP/cng_out1.txt")"
    out2="$(tr -d '\r\n' < "$TEST_TMP/cng_out2.txt")"
    if [ "$out1" = "42" ] && [ "$out2" = "123" ] && grep -q "jobs=2 workers=2" "$TEST_TMP/cng_batch_err.log"; then
        cng_batch_ok=1
    fi
fi
assert_true "bin/proteus-cng --cng-batch --cng-jobs 2 runs CoW workers accurately" "$cng_batch_ok"

cng_neg_jobs0=0
if ! "$PROTEUS_DIR/bin/proteus-cng" --cng-jobs 0 -p -e "(+ 1 1)" >/dev/null 2>&1; then
    cng_neg_jobs0=1
fi
assert_true "bin/proteus-cng --cng-jobs 0 fails closed" "$cng_neg_jobs0"

cng_neg_jobs99=0
if ! "$PROTEUS_DIR/bin/proteus-cng" --cng-jobs 99 -p -e "(+ 1 1)" >/dev/null 2>&1; then
    cng_neg_jobs99=1
fi
assert_true "bin/proteus-cng --cng-jobs 99 fails closed" "$cng_neg_jobs99"

cng_neg_arena=0
if ! PROTEUS_CNG_WORKER_ARENA_MB=99999 "$PROTEUS_DIR/bin/proteus-cng" --cng-whole-module -p -e "(+ 1 1)" >/dev/null 2>&1; then
    cng_neg_arena=1
fi
assert_true "PROTEUS_CNG_WORKER_ARENA_MB=99999 fails closed" "$cng_neg_arena"

cng_neg_missing=0
if ! "$PROTEUS_DIR/bin/proteus-cng" --cng-batch "$TEST_TMP/no_such_manifest.scm" "$CNG_BATCH_PROG" >/dev/null 2>&1; then
    cng_neg_missing=1
fi
assert_true "bin/proteus-cng --cng-batch with missing manifest fails closed" "$cng_neg_missing"

cat <<EOF > "$TEST_TMP/cng_fail_manifest.scm"
("$TEST_TMP/no_such_input_file.txt" "$TEST_TMP/cng_fail_out.txt")
EOF
cng_neg_worker=0
if ! "$PROTEUS_DIR/bin/proteus-cng" --cng-whole-module --cng-batch "$TEST_TMP/cng_fail_manifest.scm" --cng-jobs 1 "$CNG_BATCH_PROG" >/dev/null 2>&1; then
    cng_neg_worker=1
fi
assert_true "bin/proteus-cng --cng-batch propagates worker failure exit code" "$cng_neg_worker"

echo "--- Group 13: Cooperative Host GC & Large-Object Nursery Expansion (Issue #1081) ---"
LIST100K_PROG="$TEST_TMP/g13_list100k.scm"
cat <<'EOF' > "$LIST100K_PROG"
(define (iota n acc) (if (= n 0) acc (iota (- n 1) (cons n acc))))
(define (sum-list lst acc) (if (pair? lst) (sum-list (cdr lst) (+ acc (car lst))) acc))
(display (sum-list (iota 100000 '()) 0))
(newline)
EOF

LIST300K_PROG="$TEST_TMP/g13_list300k.scm"
cat <<'EOF' > "$LIST300K_PROG"
(define (iota n acc) (if (= n 0) acc (iota (- n 1) (cons n acc))))
(define (sum-list lst acc) (if (pair? lst) (sum-list (cdr lst) (+ acc (car lst))) acc))
(display (sum-list (iota 300000 '()) 0))
(newline)
EOF

SIEVE1M_PROG="$TEST_TMP/g13_sieve1m.scm"
cat <<'EOF' > "$SIEVE1M_PROG"
(define (sieve limit)
  (let ((flags (make-vector (+ limit 1) #t)))
    (define (mark j step) (if (<= j limit) (begin (vector-set! flags j #f) (mark (+ j step) step))))
    (define (outer i count)
      (if (> i limit) count
          (if (vector-ref flags i)
              (begin (if (<= (* i i) limit) (mark (* i i) i)) (outer (+ i 1) (+ count 1)))
              (outer (+ i 1) count))))
    (outer 2 0)))
(display (sieve 1000000))
(newline)
EOF

REPLARGE_PROG="$TEST_TMP/g13_rep_large.scm"
cat <<'EOF' > "$REPLARGE_PROG"
(define (run-rep n acc)
  (if (= n 0) acc
      (let ((v (make-vector 1000001 1)))
        (vector-set! v 0 n)
        (vector-set! v 1000000 n)
        (run-rep (- n 1) (+ acc (+ (vector-ref v 0) (vector-ref v 1000000)))))))
(display (run-rep 20 0))
(newline)
EOF

CROSSWB_PROG="$TEST_TMP/g13_cross_wb.scm"
cat <<'EOF' > "$CROSSWB_PROG"
(define v (make-vector 100 0))
(define (burn n acc) (if (= n 0) acc (burn (- n 1) (+ acc (car (cons n 1))))))
(burn 250000 0)
(vector-set! v 0 (cons 40 2))
(burn 250000 0)
(display (+ (car (vector-ref v 0)) (cdr (vector-ref v 0))))
(newline)
EOF

g13_tiered_100k=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus" --mode=tiered --max-stack 524288 --fuel unlimited "$LIST100K_PROG" 2>/dev/null | tr -d '\r\n')" = "5000050000" ]; then
    g13_tiered_100k=1
fi
assert_true "default GC: proteus --mode=tiered completes list(100k)" "$g13_tiered_100k"

g13_cng_100k=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-cng" --max-stack 524288 --fuel unlimited "$LIST100K_PROG" 2>/dev/null | tr -d '\r\n')" = "5000050000" ]; then
    g13_cng_100k=1
fi
assert_true "default GC: proteus-cng completes list(100k)" "$g13_cng_100k"

g13_tiered_300k=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus" --mode=tiered --max-stack 524288 --fuel unlimited "$LIST300K_PROG" 2>/dev/null | tr -d '\r\n')" = "45000150000" ]; then
    g13_tiered_300k=1
fi
assert_true "default GC: proteus --mode=tiered completes list(300k) with Minor GC" "$g13_tiered_300k"

g13_cng_300k=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-cng" --max-stack 524288 --fuel unlimited "$LIST300K_PROG" 2>/dev/null | tr -d '\r\n')" = "45000150000" ]; then
    g13_cng_300k=1
fi
assert_true "default GC: proteus-cng completes list(300k) with Minor GC" "$g13_cng_300k"

g13_vm_sieve=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-vm" --max-stack 524288 --fuel unlimited "$SIEVE1M_PROG" 2>/dev/null | tr -d '\r\n')" = "78498" ]; then
    g13_vm_sieve=1
fi
assert_true "default GC: proteus-vm completes sieve(1M) (>4MB vector)" "$g13_vm_sieve"

g13_tiered_sieve=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus" --mode=tiered --max-stack 524288 --fuel unlimited "$SIEVE1M_PROG" 2>/dev/null | tr -d '\r\n')" = "78498" ]; then
    g13_tiered_sieve=1
fi
assert_true "default GC: proteus --mode=tiered completes sieve(1M) (>4MB vector)" "$g13_tiered_sieve"

g13_cng_sieve=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-cng" --max-stack 524288 --fuel unlimited "$SIEVE1M_PROG" 2>/dev/null | tr -d '\r\n')" = "78498" ]; then
    g13_cng_sieve=1
fi
assert_true "default GC: proteus-cng completes sieve(1M) (>4MB vector)" "$g13_cng_sieve"

g13_cng_wm_sieve=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-cng" --cng-whole-module --max-stack 524288 --fuel unlimited "$SIEVE1M_PROG" 2>/dev/null | tr -d '\r\n')" = "78498" ]; then
    g13_cng_wm_sieve=1
fi
assert_true "default GC: proteus-cng --cng-whole-module completes sieve(1M) (>4MB vector)" "$g13_cng_wm_sieve"

g13_rep_cng=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-cng" --max-stack 524288 --fuel unlimited "$REPLARGE_PROG" 2>/dev/null | tr -d '\r\n')" = "420" ]; then
    g13_rep_cng=1
fi
assert_true "default GC: proteus-cng reclaims 20x 8MB vectors (160MB cumulative) without OOM" "$g13_rep_cng"

g13_rep_vm=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-vm" --max-stack 524288 --fuel unlimited "$REPLARGE_PROG" 2>/dev/null | tr -d '\r\n')" = "420" ]; then
    g13_rep_vm=1
fi
assert_true "default GC: proteus-vm reclaims 20x 8MB vectors (160MB cumulative) without OOM" "$g13_rep_vm"

g13_wb_cng=0
if [ "$(env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-cng" --max-stack 524288 --fuel unlimited "$CROSSWB_PROG" 2>/dev/null | tr -d '\r\n')" = "42" ]; then
    g13_wb_cng=1
fi
assert_true "default GC: proteus-cng preserves cross-form mature write-barrier + Minor GC" "$g13_wb_cng"

g13_cwe400_cng=0
if ! env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-cng" -e "(display (vector-length (make-vector 100000000 #t)))" >/dev/null 2>&1; then
    g13_cwe400_cng=1
fi
assert_true "default GC: proteus-cng fails closed on >512MB vector allocation (CWE-400)" "$g13_cwe400_cng"

g13_cwe400_vm=0
if ! env -u PROTEUS_GC_PROFILE "$PROTEUS_DIR/bin/proteus-vm" -e "(display (vector-length (make-vector 100000000 #t)))" >/dev/null 2>&1; then
    g13_cwe400_vm=1
fi
assert_true "default GC: proteus-vm fails closed on >512MB vector allocation (CWE-400)" "$g13_cwe400_vm"

# -----------------------------------------------------------------------
# Group 14: Persistent Relocatable CNG Slab Cache (.ucng) Diagnostics (#1087)
# -----------------------------------------------------------------------
echo "--- Group 14: .ucng Persistent Relocatable Slab Cache (#1087) ---"

g14_help=0
if "$PROTEUS_DIR/bin/proteus-cng" -h 2>/dev/null | grep -q -- "--emit-ucng" && \
   "$PROTEUS_DIR/bin/proteus-cng" -h 2>/dev/null | grep -q -- "--load-ucng" && \
   "$PROTEUS_DIR/bin/proteus-cng" -h 2>/dev/null | grep -q -- "--ucng-cache"; then
    g14_help=1
fi
assert_true ".ucng CLI options exposed in proteus-cng -h" "$g14_help"

UCNG_DIAG_DIR="$TEST_TMP/ucng_diag"
mkdir -p "$UCNG_DIAG_DIR"
cat << 'EOF' > "$UCNG_DIAG_DIR/diag_mod.scm"
(import (scheme base) (scheme write))
(display (+ 40 2))
(newline)
EOF

g14_roundtrip=0
if "$PROTEUS_DIR/bin/proteus-cng" --emit-ucng "$UCNG_DIAG_DIR/diag.ucng" "$UCNG_DIAG_DIR/diag_mod.scm" >/dev/null 2>&1 && \
   [ "$("$PROTEUS_DIR/bin/proteus-cng" --load-ucng "$UCNG_DIAG_DIR/diag.ucng" 2>/dev/null | tr -d '\r\n')" = "42" ]; then
    g14_roundtrip=1
fi
assert_true "proteus-cng --emit-ucng / --load-ucng roundtrip executes natively" "$g14_roundtrip"

printf 'BADUCNG' > "$UCNG_DIAG_DIR/corrupt.ucng"
g14_corrupt_err=$("$PROTEUS_DIR/bin/proteus-cng" --load-ucng "$UCNG_DIAG_DIR/corrupt.ucng" 2>&1 >/dev/null || true)
g14_fail_closed=0
if ! "$PROTEUS_DIR/bin/proteus-cng" --load-ucng "$UCNG_DIAG_DIR/corrupt.ucng" >/dev/null 2>&1 && \
   echo "$g14_corrupt_err" | grep -q "failed to load .ucng slab"; then
    g14_fail_closed=1
fi
assert_true "proteus-cng --load-ucng fails closed with clear diagnostic on corrupt .ucng" "$g14_fail_closed"

echo "--- Group 15: Tier-1 Promotion Rejection Diagnostics (#1091) ---"

DIAG_DIR="$TEST_TMP/tier1_rejects_diag"
mkdir -p "$DIAG_DIR"

# 15.1 --stats emits [Tiered JIT Rejects] on stderr only, leaving stdout clean; without --stats no stats emitted
cat << 'EOF' > "$DIAG_DIR/clean_hot.scm"
(import (scheme base) (scheme write))
(define (fib n)
  (if (< n 2)
      n
      (+ (fib (- n 1)) (fib (- n 2)))))
(display (fib 15))
(newline)
EOF

g15_nostats_err="$("$PROTEUS_DIR/bin/proteus" --mode=tiered "$DIAG_DIR/clean_hot.scm" 2>&1 >/dev/null || true)"
g15_nostats_ok=0
if ! echo "$g15_nostats_err" | grep -q "Tiered JIT"; then
    g15_nostats_ok=1
fi
assert_true "tiered mode without --stats emits no Tiered JIT diagnostic lines" "$g15_nostats_ok"

g15_clean_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$DIAG_DIR/clean_hot.scm" 2>"$DIAG_DIR/clean_hot.err")"
g15_clean_ok=0
if [ "$g15_clean_out" = "610" ] && \
   grep -q "^ \[Tiered JIT Stats\] tier=" "$DIAG_DIR/clean_hot.err" && \
   grep -q "promotions=[1-9]" "$DIAG_DIR/clean_hot.err" && \
   grep -q "^ \[Tiered JIT Rejects\] total=0" "$DIAG_DIR/clean_hot.err"; then
    g15_clean_ok=1
fi
assert_true "tiered --stats preserves [Tiered JIT Stats] and reports [Tiered JIT Rejects] total=0 on clean hot fib" "$g15_clean_ok"

# 15.2 too-small rejection reason
cat << 'EOF' > "$DIAG_DIR/too_small.scm"
(import (scheme base) (scheme write))
(define (inc x) (+ x 1))
(let lp ((i 0) (s 0))
  (if (< i 80)
      (lp (+ i 1) (+ s (inc i)))
      (begin (display s) (newline))))
EOF
g15_small_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$DIAG_DIR/too_small.scm" 2>"$DIAG_DIR/too_small.err")"
g15_small_ok=0
if [ "$g15_small_out" = "3240" ] && grep -qE '\[Tiered JIT Rejects\] total=[1-9][0-9]* .*too-small=[1-9]' "$DIAG_DIR/too_small.err"; then
    g15_small_ok=1
fi
assert_true "tiered --stats reports too-small rejection for tiny leaf helper" "$g15_small_ok"

# 15.3 meta-missing rejection reason (9-arg function exceeds tier1-meta arity cap)
cat << 'EOF' > "$DIAG_DIR/arity9.scm"
(import (scheme base) (scheme write))
(define (sum9 a b c d e f g h i)
  (+ (+ (+ a b) (+ c d)) (+ (+ e f) (+ g (+ h i)))))
(let lp ((i 0) (s 0))
  (if (< i 80)
      (lp (+ i 1) (+ s (sum9 1 1 1 1 1 1 1 1 1)))
      (begin (display s) (newline))))
EOF
g15_meta_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$DIAG_DIR/arity9.scm" 2>"$DIAG_DIR/arity9.err")"
g15_meta_ok=0
if [ "$g15_meta_out" = "720" ] && grep -qE '\[Tiered JIT Rejects\] total=[1-9][0-9]* .*meta-missing=[1-9]' "$DIAG_DIR/arity9.err"; then
    g15_meta_ok=1
fi
assert_true "tiered --stats reports meta-missing rejection for >8-arg proc" "$g15_meta_ok"

# 15.4 callee-unsafe-extern rejection reason
cat << 'EOF' > "$DIAG_DIR/unsafe_extern.scm"
(import (scheme base) (scheme write) (srfi 106))
(define (use-io x)
  (let ((a (+ x 1))
        (b (+ x 2)))
    (if #f (socket-recv x 8) (+ a b))))
(let lp ((i 0) (s 0))
  (if (< i 80)
      (lp (+ i 1) (+ s (use-io i)))
      (begin (display s) (newline))))
EOF
g15_unsafe_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$DIAG_DIR/unsafe_extern.scm" 2>"$DIAG_DIR/unsafe_extern.err")"
g15_unsafe_ok=0
if [ "$g15_unsafe_out" = "6560" ] && grep -qE '\[Tiered JIT Rejects\] total=[1-9][0-9]* .*callee-unsafe-extern=[1-9]' "$DIAG_DIR/unsafe_extern.err"; then
    g15_unsafe_ok=1
fi
assert_true "tiered --stats reports callee-unsafe-extern rejection for unsafe host call" "$g15_unsafe_ok"

# 15.5 callee-captured rejection reason
cat << 'EOF' > "$DIAG_DIR/callee_captured.scm"
(import (scheme base) (scheme write))
(define cap-fn (let ((k 7)) (lambda (x) (+ x k))))
(define (call-cap x)
  (+ (cap-fn x) (+ (cap-fn (+ x 1)) 1)))
(let lp ((i 0) (s 0))
  (if (< i 80)
      (lp (+ i 1) (+ s (call-cap i)))
      (begin (display s) (newline))))
EOF
g15_cap_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$DIAG_DIR/callee_captured.scm" 2>"$DIAG_DIR/callee_captured.err")"
g15_cap_ok=0
if [ "$g15_cap_out" = "7600" ] && grep -qE '\[Tiered JIT Rejects\] total=[1-9][0-9]* .*callee-captured=[1-9]' "$DIAG_DIR/callee_captured.err"; then
    g15_cap_ok=1
fi
assert_true "tiered --stats reports callee-captured rejection for captured-closure callee" "$g15_cap_ok"

# 15.6 invalidated rejection reason after set! mutation of a tracked global variable
cat << 'EOF' > "$DIAG_DIR/invalidated.scm"
(import (scheme base) (scheme write))
(define *k* 10)
(define (f x) (+ (* x 3) (+ (- x 1) *k*)))
(let lp ((i 0))
  (if (< i 60)
      (begin (f i) (lp (+ i 1)))))
(define r1 (f 5))
(set! *k* 20)
(define r2 (f 5))
(display (list r1 r2))
(newline)
EOF
g15_inv_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$DIAG_DIR/invalidated.scm" 2>"$DIAG_DIR/invalidated.err")"
g15_inv_ok=0
if [ "$g15_inv_out" = "(29 39)" ] && grep -qE '\[Tiered JIT Rejects\] total=[1-9][0-9]* .*invalidated=[1-9]' "$DIAG_DIR/invalidated.err"; then
    g15_inv_ok=1
fi
assert_true "tiered --stats reports invalidated count after set! mutation" "$g15_inv_ok"

# 15.7 --stats still emits both lines when guest script calls (exit 0)
g15_exit_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats -e '(display "bye") (newline) (exit 0)' 2>"$DIAG_DIR/exit_stats.err")"
g15_exit_ok=0
if [ "$g15_exit_out" = "bye" ] && \
   grep -q "^ \[Tiered JIT Stats\] tier=" "$DIAG_DIR/exit_stats.err" && \
   grep -q "^ \[Tiered JIT Rejects\] total=0" "$DIAG_DIR/exit_stats.err"; then
    g15_exit_ok=1
fi
assert_true "tiered --stats emits stats and rejects when guest calls (exit 0)" "$g15_exit_ok"

echo "--- Group 16: Transitive Closure Promotion & Minimum-Size / Shadowing Guards (#1092) ---"

G16_DIR="$TEST_TMP/tier1_transitive_1092"
mkdir -p "$G16_DIR"

# 16.1 5-step chain with tiny leaf (+ x 1): caller f0 transitively inlines f1..f5
cat << 'EOF' > "$G16_DIR/chain_tiny.scm"
(import (scheme base) (scheme write))
(define (f5 x) (+ x 1))
(define (f4 x) (+ (f5 x) 1))
(define (f3 x) (+ (f4 x) 1))
(define (f2 x) (+ (f3 x) 1))
(define (f1 x) (+ (f2 x) 1))
(define (f0 x) (+ (f1 x) 1))
(let lp ((i 0) (acc 0))
  (if (= i 200)
      (begin (display acc) (newline))
      (lp (+ i 1) (+ acc (f0 i)))))
EOF
g16_tiny_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$G16_DIR/chain_tiny.scm" 2>"$G16_DIR/chain_tiny.err")"
g16_tiny_ok=0
if [ "$g16_tiny_out" = "21100" ] && \
   grep -qE 'promotions=[1-9][0-9]* dispatches=[1-9][0-9]*' "$G16_DIR/chain_tiny.err" && \
   ! grep -q "callee-captured=" "$G16_DIR/chain_tiny.err"; then
    g16_tiny_ok=1
fi
assert_true "5-step chain with tiny leaf (+ x 1) transitively promotes with 0 callee-captured rejects" "$g16_tiny_ok"

# 16.2 5-step chain with larger leaf (+ (* x 3) 1): caller f0 transitively promotes
cat << 'EOF' > "$G16_DIR/chain_larger.scm"
(import (scheme base) (scheme write))
(define (f5 x) (+ (* x 3) 1))
(define (f4 x) (+ (f5 x) 1))
(define (f3 x) (+ (f4 x) 1))
(define (f2 x) (+ (f3 x) 1))
(define (f1 x) (+ (f2 x) 1))
(define (f0 x) (+ (f1 x) 1))
(let lp ((i 0) (acc 0))
  (if (= i 200)
      (begin (display acc) (newline))
      (lp (+ i 1) (+ acc (f0 i)))))
EOF
g16_larger_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$G16_DIR/chain_larger.scm" 2>"$G16_DIR/chain_larger.err")"
g16_larger_ok=0
if [ "$g16_larger_out" = "60900" ] && \
   grep -qE 'promotions=[1-9][0-9]* dispatches=[1-9][0-9]*' "$G16_DIR/chain_larger.err" && \
   ! grep -q "callee-captured=" "$G16_DIR/chain_larger.err"; then
    g16_larger_ok=1
fi
assert_true "5-step chain with larger leaf (+ (* x 3) 1) transitively promotes with 0 callee-captured rejects" "$g16_larger_ok"

# 16.3 Transitive callee set! invalidation across 5-step chain
cat << 'EOF' > "$G16_DIR/chain_inval.scm"
(import (scheme base) (scheme write))
(define (f5 x) (+ x 1))
(define (f4 x) (+ (f5 x) 1))
(define (f3 x) (+ (f4 x) 1))
(define (f2 x) (+ (f3 x) 1))
(define (f1 x) (+ (f2 x) 1))
(define (f0 x) (+ (f1 x) 1))
(let lp ((i 0))
  (if (< i 60)
      (begin (f0 i) (lp (+ i 1)))))
(define r1 (f0 5))
(set! f5 (lambda (x) (+ x 100)))
(define r2 (f0 5))
(display (list r1 r2))
(newline)
EOF
g16_inv_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$G16_DIR/chain_inval.scm" 2>"$G16_DIR/chain_inval.err")"
g16_inv_ok=0
if [ "$g16_inv_out" = "(11 110)" ] && \
   grep -qE '\[Tiered JIT Rejects\] total=[1-9][0-9]* .*invalidated=[1-9]' "$G16_DIR/chain_inval.err"; then
    g16_inv_ok=1
fi
assert_true "5-step transitive Tier-1 chain invalidates cleanly on set! of leaf callee" "$g16_inv_ok"

# 16.4 Internal define shadowing a global variable must never misbind to the global cell
cat << 'EOF' > "$G16_DIR/shadow_guard.scm"
(import (scheme base) (scheme write))
(define k 999)
(let ((k 7))
  (define (inner x) (+ (* x 3) (+ (- x 1) k)))
  (let lp ((i 0) (s 0))
    (if (< i 60)
        (lp (+ i 1) (+ s (inner i)))
        (begin (display s) (newline)))))
EOF
g16_shadow_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered "$G16_DIR/shadow_guard.scm")"
g16_shadow_ok=0
if [ "$g16_shadow_out" = "7440" ]; then
    g16_shadow_ok=1
fi
assert_true "internal define shadowing global variable uses lexical binding cleanly" "$g16_shadow_ok"

echo "--- Group 17: Tier-1 to VM Upcall Trampoline & Higher-Order Promotion (#1083) ---"

G17_DIR="$TEST_TMP/tier1_upcall_1083"
mkdir -p "$G17_DIR"

# 17.1 Higher-order iter with VM lambda callback
cat << 'EOF' > "$G17_DIR/ho_iter.scm"
(import (scheme base) (scheme write))
(define (iter n f acc)
  (if (= n 0)
      acc
      (iter (- n 1) f (f acc))))
(display (iter 10000 (lambda (x) (+ x 1)) 0))
(newline)
EOF
g17_iter_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$G17_DIR/ho_iter.scm" 2>"$G17_DIR/ho_iter.err")"
g17_iter_ok=0
if [ "$g17_iter_out" = "10000" ] && \
   grep -qE 'promotions=[1-9][0-9]* .*upcalls=[1-9][0-9]*' "$G17_DIR/ho_iter.err" && \
   grep -q "^ \[Tiered JIT Rejects\] total=0" "$G17_DIR/ho_iter.err"; then
    g17_iter_ok=1
fi
assert_true "higher-order iter promotes to Tier-1 with upcalls and 0 rejects" "$g17_iter_ok"

# 17.2 Higher-order iter with lexical-capturing closure callback
cat << 'EOF' > "$G17_DIR/ho_capture.scm"
(import (scheme base) (scheme write))
(define (iter n f acc)
  (if (= n 0)
      acc
      (iter (- n 1) f (f acc))))
(define add-k (let ((k 3)) (lambda (x) (+ x k))))
(display (iter 500 add-k 0))
(newline)
EOF
g17_cap_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$G17_DIR/ho_capture.scm" 2>"$G17_DIR/ho_capture.err")"
g17_cap_ok=0
if [ "$g17_cap_out" = "1500" ] && \
   grep -qE 'promotions=[1-9][0-9]* .*upcalls=[1-9][0-9]*' "$G17_DIR/ho_capture.err"; then
    g17_cap_ok=1
fi
assert_true "higher-order iter handles lexical-capturing closure across Tier-1 -> VM upcall" "$g17_cap_ok"

# 17.3 Higher-order iter with native host procedure (abs)
cat << 'EOF' > "$G17_DIR/ho_host.scm"
(import (scheme base) (scheme write))
(define (iter n f acc)
  (if (= n 0)
      acc
      (iter (- n 1) f (f acc))))
(display (iter 200 abs -42))
(newline)
EOF
g17_host_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$G17_DIR/ho_host.scm" 2>"$G17_DIR/ho_host.err")"
g17_host_ok=0
if [ "$g17_host_out" = "42" ] && \
   grep -qE 'promotions=[1-9][0-9]* .*upcalls=[1-9][0-9]*' "$G17_DIR/ho_host.err"; then
    g17_host_ok=1
fi
assert_true "higher-order iter invokes host procedure across Tier-1 -> VM upcall" "$g17_host_ok"

# 17.4 Exception unwind across Tier-1 -> upcall -> VM boundary and subsequent depth integrity
cat << 'EOF' > "$G17_DIR/upcall_exc.scm"
(import (scheme base) (scheme write))
(define (iter n f acc)
  (if (= n 0)
      acc
      (iter (- n 1) f (f acc))))
(define r1
  (guard (ex (else (list 'caught ex)))
    (iter 100 (lambda (x) (if (= x 80) (raise 'boom) (+ x 1))) 0)))
(define r2 (iter 100 (lambda (x) (+ x 2)) 0))
(display (list r1 r2))
(newline)
EOF
g17_exc_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered "$G17_DIR/upcall_exc.scm")"
g17_exc_ok=0
if [ "$g17_exc_out" = "((caught boom) 200)" ]; then
    g17_exc_ok=1
fi
assert_true "exception across Tier-1 -> VM upcall unwinds cleanly and restores depth" "$g17_exc_ok"

# 17.5 Fuel limit and stack-depth limit safety across Tier-1 <-> VM recursion
cat << 'EOF' > "$G17_DIR/upcall_fuel.scm"
(import (scheme base))
(define (spin n f acc)
  (if (= n 0)
      acc
      (spin (- n 1) f (f acc))))
(spin 10000 (lambda (x) (+ x 1)) 0)
EOF
g17_fuel_rc=0
set +e
g17_fuel_err="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --fuel 2000 "$G17_DIR/upcall_fuel.scm" 2>&1 >/dev/null)"
g17_fuel_rc=$?
set -e
g17_fuel_ok=0
if [ "$g17_fuel_rc" -ne 0 ] && echo "$g17_fuel_err" | grep -q "fuel limit exceeded"; then
    g17_fuel_ok=1
fi
assert_true "fuel limit aborts Tier-1 upcall recursion cleanly" "$g17_fuel_ok"

cat << 'EOF' > "$G17_DIR/upcall_depth.scm"
(import (scheme base))
(define (ping n f)
  (if (= n 0) 0 (+ 1 (f (- n 1)))))
(define (pong m)
  (let ((dummy (+ m 1)))
    (if (= m 0) 0 (ping m pong))))
(pong 20000)
EOF
g17_depth_rc=0
set +e
g17_depth_err="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --tier1-threshold=8 --max-stack 512 --fuel unlimited "$G17_DIR/upcall_depth.scm" 2>&1 >/dev/null)"
g17_depth_rc=$?
set -e
g17_depth_ok=0
if [ "$g17_depth_rc" -ne 0 ] && echo "$g17_depth_err" | grep -q "call stack depth limit exceeded"; then
    g17_depth_ok=1
fi
assert_true "max-stack limit aborts mutual Tier-1 <-> VM upcall recursion cleanly" "$g17_depth_ok"

# 17.6 Uninlinable global VM callee (9-arg meta-missing) promotes via live-cell upcall and honors set!
cat << 'EOF' > "$G17_DIR/global_upcall_inval.scm"
(import (scheme base) (scheme write))
(define (big9 a b c d e f g h i)
  (+ (+ (+ a b) (+ c d)) (+ (+ e f) (+ g (+ h i)))))
(define (call-big x)
  (+ (* x 2) (big9 1 1 1 1 1 1 1 1 x)))
(define r1
  (let lp ((i 0) (s 0))
    (if (< i 60)
        (lp (+ i 1) (+ s (call-big i)))
        s)))
(define (big9-v2 a b c d e f g h i) (+ 1000 i))
(set! big9 big9-v2)
(define r2 (call-big 5))
(display (list r1 r2))
(newline)
EOF
g17_glob_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --stats "$G17_DIR/global_upcall_inval.scm" 2>"$G17_DIR/global_upcall_inval.err")"
g17_glob_ok=0
if [ "$g17_glob_out" = "(5790 1015)" ] && \
   grep -qE 'promotions=[1-9][0-9]* .*upcalls=[1-9][0-9]*' "$G17_DIR/global_upcall_inval.err"; then
    g17_glob_ok=1
fi
assert_true "uninlinable 9-arg global VM callee promotes via live-cell upcall and honors set!" "$g17_glob_ok"

# 17.7 Live-cell table (> 64 entries) resize integrity in %cng-register-live-val!
{
  echo "(import (scheme base) (scheme write))"
  for i in $(seq 1 80); do
    echo "(define *gv_$i* $i)"
    echo "(define (fn_$i x) (let ((a (+ x 1)) (b (+ x 2))) (+ a (+ b *gv_$i*))))"
  done
  echo "(define tot 0)"
  for i in $(seq 1 80); do
    echo "(let lp ((k 0)) (if (< k 40) (begin (set! tot (+ tot (fn_$i k))) (lp (+ k 1)))))"
  done
  echo "(display (fn_80 10))"
  echo "(newline)"
} > "$G17_DIR/live_cell_resize.scm"
g17_resize_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered "$G17_DIR/live_cell_resize.scm")"
g17_resize_ok=0
if [ "$g17_resize_out" = "103" ]; then
    g17_resize_ok=1
fi
assert_true "live-cell env vector resizes cleanly past 64 promoted entries without type-error" "$g17_resize_ok"

echo ""
echo "--- Group 18: Captured Closure Promotion & Loop Back-Edge OSR (#1084) ---"
G18_DIR="$TEST_TMP/g18"
mkdir -p "$G18_DIR"

# 18.1 Multi-instance captured closure polymorphism (make-adder)
cat << 'EOF' > "$G18_DIR/make_adder_poly.scm"
(import (scheme base) (scheme write))
(define (make-adder n)
  (lambda (x) (+ (+ x n) (* n 0))))
(define (sum-fn f n)
  (let lp ((i 0) (s 0))
    (if (= i n) s (lp (+ i 1) (+ s (f i))))))
(define a1 (make-adder 10))
(define a2 (make-adder 150))
(define r1
  (let lp ((k 0) (s 0))
    (if (= k 40) s (lp (+ k 1) (+ s (sum-fn a1 20))))))
(define r2 (sum-fn a2 1000))
(display (list r1 r2))
(newline)
EOF
g18_adder_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --fuel unlimited --stats "$G18_DIR/make_adder_poly.scm" 2>"$G18_DIR/make_adder_poly.err")"
g18_adder_ok=0
if [ "$g18_adder_out" = "(15600 649500)" ] && \
   grep -qE 'promotions=([2-9]|[1-9][0-9]+)' "$G18_DIR/make_adder_poly.err" && \
   grep -qE 'upcalls=[1-9][0-9]*' "$G18_DIR/make_adder_poly.err" && \
   grep -q '\[Tiered JIT Rejects\] total=0' "$G18_DIR/make_adder_poly.err"; then
    g18_adder_ok=1
fi
assert_true "make-adder multi-instance captured closure promotes polymorphically with 0 rejects" "$g18_adder_ok"

# 18.2 Captured closure calling captured closures (compose)
cat << 'EOF' > "$G18_DIR/compose_caps.scm"
(import (scheme base) (scheme write))
(define (compose f g)
  (lambda (x) (+ (f (g x)) 0)))
(define (sum-comp h n)
  (let lp ((i 0) (s 0))
    (if (= i n) s (lp (+ i 1) (+ s (h 1))))))
(define h1 (compose (lambda (x) (+ x (+ 1 0))) (lambda (x) (+ (* x 2) 0))))
(display (sum-comp h1 1000))
(newline)
EOF
g18_comp_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --fuel unlimited --stats "$G18_DIR/compose_caps.scm" 2>"$G18_DIR/compose_caps.err")"
g18_comp_ok=0
if [ "$g18_comp_out" = "3000" ] && \
   grep -qE 'promotions=([2-9]|[1-9][0-9]+)' "$G18_DIR/compose_caps.err" && \
   grep -qE 'upcalls=[1-9][0-9]*' "$G18_DIR/compose_caps.err" && \
   grep -q '\[Tiered JIT Rejects\] total=0' "$G18_DIR/compose_caps.err"; then
    g18_comp_ok=1
fi
assert_true "compose captured closures promote and upcall captured f/g with 0 rejects" "$g18_comp_ok"

# 18.3 Internal define closures (sieve n=10000 -> 1229)
cat << 'EOF' > "$G18_DIR/sieve_internal_def.scm"
(import (scheme base) (scheme write))
(define (sieve n)
  (let ((v (make-bytevector n 0)))
    (define (mark k step)
      (when (< k n)
        (bytevector-u8-set! v k 1)
        (mark (+ k step) step)))
    (define (lp i cnt)
      (if (= i n)
          cnt
          (if (= (bytevector-u8-ref v i) 0)
              (begin
                (mark (* i 2) i)
                (lp (+ i 1) (+ cnt 1)))
              (lp (+ i 1) cnt))))
    (lp 2 0)))
(display (sieve 10000))
(newline)
EOF
g18_idef_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --fuel unlimited --stats "$G18_DIR/sieve_internal_def.scm" 2>"$G18_DIR/sieve_internal_def.err")"
g18_idef_ok=0
if [ "$g18_idef_out" = "1229" ] && \
   grep -qE 'promotions=([2-9]|[1-9][0-9]+)' "$G18_DIR/sieve_internal_def.err" && \
   grep -qE 'upcalls=[1-9][0-9]*' "$G18_DIR/sieve_internal_def.err" && \
   grep -q '\[Tiered JIT Rejects\] total=0' "$G18_DIR/sieve_internal_def.err"; then
    g18_idef_ok=1
fi
assert_true "internal define sieve closures promote and match 1229 with 0 rejects" "$g18_idef_ok"

# 18.4 Named-let loop back-edge OSR (sieve n=10000 & single-call loop)
cat << 'EOF' > "$G18_DIR/osr_named_let.scm"
(import (scheme base) (scheme write))
(define (sieve n)
  (let ((v (make-bytevector n 0)))
    (let lp ((i 2) (cnt 0))
      (if (= i n)
          cnt
          (if (= (bytevector-u8-ref v i) 0)
              (begin
                (let mark ((k (* i 2)))
                  (when (< k n)
                    (bytevector-u8-set! v k 1)
                    (mark (+ k i))))
                (lp (+ i 1) (+ cnt 1)))
              (lp (+ i 1) cnt))))))
(define (single-loop n)
  (let lp ((i 0) (s 0))
    (if (= i n) s (lp (+ i 1) (+ s 1)))))
(display (list (sieve 10000) (single-loop 100000)))
(newline)
EOF
g18_osr_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --fuel unlimited --stats "$G18_DIR/osr_named_let.scm" 2>"$G18_DIR/osr_named_let.err")"
g18_osr_ok=0
if [ "$g18_osr_out" = "(1229 100000)" ] && \
   grep -qE 'osr-promotions=[1-9][0-9]*' "$G18_DIR/osr_named_let.err" && \
   grep -qE 'osr-dispatches=[1-9][0-9]*' "$G18_DIR/osr_named_let.err" && \
   grep -q '\[Tiered JIT Rejects\] total=0' "$G18_DIR/osr_named_let.err"; then
    g18_osr_ok=1
fi
assert_true "named-let sieve and single-call loop promote via loop back-edge OSR" "$g18_osr_ok"

# 18.5 Nested named-let escape to outer loop + non-tail named-let stack preservation
cat << 'EOF' > "$G18_DIR/osr_nested_nontail.scm"
(import (scheme base) (scheme write))
(define (nested-escape)
  (let outer ((i 0) (tot 0))
    (if (= i 20)
        tot
        (let inner ((j 0))
          (if (= j 500)
              (outer (+ i 1) (+ tot j))
              (inner (+ j 1)))))))
(define (non-tail-osr)
  (+ 10
     (let lp ((i 0))
       (if (= i 1000) 5 (lp (+ i 1))))))
(display (list (nested-escape) (non-tail-osr)))
(newline)
EOF
g18_nest_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --fuel unlimited --stats "$G18_DIR/osr_nested_nontail.scm" 2>"$G18_DIR/osr_nested_nontail.err")"
g18_nest_ok=0
if [ "$g18_nest_out" = "(10000 15)" ] && \
   grep -qE 'osr-promotions=[1-9][0-9]*' "$G18_DIR/osr_nested_nontail.err" && \
   grep -qE 'osr-dispatches=[1-9][0-9]*' "$G18_DIR/osr_nested_nontail.err"; then
    g18_nest_ok=1
fi
assert_true "nested named-let outer escape and non-tail OSR preserve VM stack cleanly" "$g18_nest_ok"

# 18.6 Mutated outer lexical capture accuracy + GC nursery stress inside OSR loop
cat << 'EOF' > "$G18_DIR/set_mutated_and_gc_osr.scm"
(import (scheme base) (scheme write))
(define (test-mutated)
  (let ((acc 0))
    (let ((bump (lambda (x) (+ (+ x acc) (* x 0)))))
      (define (sum-bump n)
        (let lp ((i 0) (s 0))
          (if (= i n)
              s
              (begin
                (when (= i 50) (set! acc 100))
                (lp (+ i 1) (+ s (bump 1)))))))
      (sum-bump 100))))
(define (test-gc-osr)
  (let lp ((i 0) (last #f))
    (if (= i 20000)
        (car last)
        (lp (+ i 1) (cons i (make-vector 32 i))))))
(display (list (test-mutated) (test-gc-osr)))
(newline)
EOF
g18_gc_out="$(PROTEUS_GC_PROFILE=standard "$PROTEUS_DIR/bin/proteus" --mode=tiered --fuel unlimited --stats "$G18_DIR/set_mutated_and_gc_osr.scm" 2>"$G18_DIR/set_mutated_and_gc_osr.err")"
g18_gc_ok=0
if [ "$g18_gc_out" = "(5100 19999)" ] && \
   grep -q 'meta-missing=2' "$G18_DIR/set_mutated_and_gc_osr.err" && \
   grep -qE 'osr-promotions=[1-9][0-9]*' "$G18_DIR/set_mutated_and_gc_osr.err"; then
    g18_gc_ok=1
fi
assert_true "set!-mutated lexical capture stays excluded and GC nursery allocation inside OSR loop stays exact" "$g18_gc_ok"

# 18.7 Fuel limit abort & exception unwinding inside OSR loops
cat << 'EOF' > "$G18_DIR/osr_fuel_infinite.scm"
(import (scheme base))
(let lp ((i 0))
  (if (= i 1000000) i (lp (+ i 1))))
EOF
g18_fuel_rc=0
set +e
g18_fuel_err="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --fuel 50000 "$G18_DIR/osr_fuel_infinite.scm" 2>&1 >/dev/null)"
g18_fuel_rc=$?
set -e
cat << 'EOF' > "$G18_DIR/osr_with_fuel_and_exn.scm"
(import (scheme base) (scheme write))
(define (boom x) (raise x))
(define r1
  (guard (e ((fuel-exhausted-error? e) 'fuel-caught)
            (else 'other))
    (with-fuel-limit 50000
      (lambda ()
        (let lp ((i 0))
          (if (= i 1000000) i (lp (+ i 1))))))))
(define r2
  (guard (e ((eq? e 'osr-boom) 'exn-caught)
            (else 'other))
    (let lp ((i 0))
      (if (= i 1000)
          (boom 'osr-boom)
          (lp (+ i 1))))))
(display (list r1 r2))
(newline)
EOF
g18_exn_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered --fuel unlimited --stats "$G18_DIR/osr_with_fuel_and_exn.scm" 2>"$G18_DIR/osr_with_fuel_and_exn.err")"
g18_fuel_exn_ok=0
if [ "$g18_fuel_rc" -ne 0 ] && \
   echo "$g18_fuel_err" | grep -q "fuel limit exceeded" && \
   [ "$g18_exn_out" = "(fuel-caught exn-caught)" ] && \
   grep -qE 'osr-promotions=[1-9][0-9]*' "$G18_DIR/osr_with_fuel_and_exn.err"; then
    g18_fuel_exn_ok=1
fi
assert_true "fuel limit abort, with-fuel-limit, and guard/raise unwind OSR loops cleanly" "$g18_fuel_exn_ok"

echo ""
echo "--- Group 19: Native Jump Table Dispatch for proteus-vm & Dense R7RS case (#1085) ---"
G19_DIR="$TEST_TMP/g19"
mkdir -p "$G19_DIR"

# 19.1 Verify proteus_vm.s emits read-only .rodata jump table and direct-threaded indirect jmp
g19_asm_ok=1
if [ -f "$PROTEUS_DIR/build/proteus_vm.s" ]; then
    g19_asm_ok=0
    g19_jt_cnt="$(grep -c 'jmp qword ptr \[r11 +' "$PROTEUS_DIR/build/proteus_vm.s" || true)"
    if grep -q '    \.section \.rodata\.\.L_jt_' "$PROTEUS_DIR/build/proteus_vm.s" && [ "$g19_jt_cnt" -ge 50 ]; then
        g19_asm_ok=1
    fi
fi
assert_true "build/proteus_vm.s emits .rodata..L_jt_* jump table and >=50 direct-threaded indirect jmps" "$g19_asm_ok"

# 19.2 Dense R7RS integer case parity across VM, Tiered, CNG, .ucng, --target-elf, --emit-obj, and -b c
cat << 'EOF' > "$G19_DIR/dense_case.scm"
(define (classify x)
  (case x
    ((0) 100)
    ((1) 101)
    ((2 3) 230)
    ((2) 9999)
    ((4) 104)
    ((5) 105)
    ((6) 106)
    ((7) 107)
    ((8) 108)
    ((9) 109)
    ((10) 110)
    ((11) 111)
    ((12 13) 250)
    ((14) 114)
    ((15) 115)
    (else -7)))
(display (list (classify 0) (classify 2) (classify 3) (classify 7)
               (classify 12) (classify 15) (classify -1) (classify 99)
               (classify 0.0) (classify 100000000000000000000)
               (classify 'foo) (classify #f) (classify "0")))
(newline)
EOF
g19_expected="(100 230 230 107 250 115 -7 -7 -7 -7 -7 -7 -7)"
g19_vm_out="$("$PROTEUS_DIR/bin/proteus-vm" "$G19_DIR/dense_case.scm")"
g19_tiered_out="$("$PROTEUS_DIR/bin/proteus" --mode=tiered "$G19_DIR/dense_case.scm")"
g19_cng_out="$("$PROTEUS_DIR/bin/proteus-cng" "$G19_DIR/dense_case.scm")"
"$PROTEUS_DIR/bin/proteus-cng" --emit-ucng "$G19_DIR/dense_case.ucng" "$G19_DIR/dense_case.scm" >/dev/null
g19_ucng_out="$("$PROTEUS_DIR/bin/proteus-cng" --load-ucng "$G19_DIR/dense_case.ucng")"
"$PROTEUS_DIR/build/proteus-modular" --target-elf "$G19_DIR/dense_case.scm" -o "$G19_DIR/dense_case_elf"
g19_elf_out="$("$G19_DIR/dense_case_elf")"
"$PROTEUS_DIR/build/proteus-modular" --emit-obj "$G19_DIR/dense_case.scm" -o "$G19_DIR/dense_case.o"
ld -m elf_x86_64 -static --gc-sections "$G19_DIR/dense_case.o" "$PROTEUS_DIR/build/proteus_stdlib.o" -o "$G19_DIR/dense_case_obj_bin"
g19_obj_out="$("$G19_DIR/dense_case_obj_bin")"
g19_parity_ok=0
if [ "$g19_vm_out" = "$g19_expected" ] && \
   [ "$g19_tiered_out" = "$g19_expected" ] && \
   [ "$g19_cng_out" = "$g19_expected" ] && \
   [ "$g19_ucng_out" = "$g19_expected" ] && \
   [ "$g19_elf_out" = "$g19_expected" ] && \
   [ "$g19_obj_out" = "$g19_expected" ]; then
    g19_parity_ok=1
fi
assert_true "dense 16-arm R7RS case matches across vm, tiered, cng, .ucng, --target-elf, and --emit-obj" "$g19_parity_ok"

cat << 'EOF' > "$G19_DIR/dense_case_c.scm"
(define (classify x)
  (case x
    ((0) 11) ((1) 13) ((2 3) 23) ((2) 999) ((4) 17) ((5) 19) ((6) 29) ((7) 31)
    ((8) 37) ((9) 41) ((10) 43) ((11) 47) ((12 13) 53) ((14) 59) ((15) 61)
    (else 7)))
(let ((res (+ (classify 0)
              (+ (classify 2)
                 (+ (classify 12)
                    (+ (classify -1)
                       (+ (classify 99)
                          (+ (classify 'foo) (classify #f)))))))))
  (write-char (integer->char (- res 50))))
EOF
g19_c_ok=0
"$PROTEUS_DIR/build/proteus-modular" -b c "$G19_DIR/dense_case_c.scm" -o "$G19_DIR/dense_case.c"
CC_BIN="${CC:-cc}"
if "$CC_BIN" -std=c99 -O2 "$G19_DIR/dense_case.c" -o "$G19_DIR/dense_case_c_bin" 2>/dev/null; then
    g19_c_out="$("$G19_DIR/dense_case_c_bin")"
    g19_c_vm_out="$("$PROTEUS_DIR/bin/proteus-vm" "$G19_DIR/dense_case_c.scm")"
    if [ "$g19_c_out" = "A" ] && [ "$g19_c_vm_out" = "A" ]; then
        g19_c_ok=1
    fi
fi
assert_true "dense 16-arm R7RS case parity holds on C99 backend (-b c) vs bin/proteus-vm" "$g19_c_ok"

# 19.3 Out-of-range (*vm-op-max* + 1) and negative (-1) VM opcodes in tampered .ubc fail closed
cat << 'EOF' > "$G19_DIR/ubc_base.scm"
(display (+ 20 22))
EOF
"$PROTEUS_DIR/bin/proteus-vm" --emit-ubc "$G19_DIR/ubc_base.ubc" "$G19_DIR/ubc_base.scm" >/dev/null
python3 - << EOF
import re
s = open("$G19_DIR/ubc_base.ubc").read()
m = re.search(r'\(proteus-ubc-v1\s+([0-9]+)', s)
op_max = int(m.group(1)) if m else 63
i = s.find("(p ")
j = s.find("#(", i)
open("$G19_DIR/ubc_neg.ubc", "w").write(s[:j+2] + "-1 " + s[j+2:])
open("$G19_DIR/ubc_hi.ubc", "w").write(s[:j+2] + str(op_max + 1) + " " + s[j+2:])
EOF
g19_neg_rc=0
set +e
"$PROTEUS_DIR/bin/proteus-vm" --load-ubc "$G19_DIR/ubc_neg.ubc" > "$G19_DIR/ubc_neg.out" 2> "$G19_DIR/ubc_neg.err"
g19_neg_rc=$?
g19_hi_rc=0
"$PROTEUS_DIR/bin/proteus-vm" --load-ubc "$G19_DIR/ubc_hi.ubc" > "$G19_DIR/ubc_hi.out" 2> "$G19_DIR/ubc_hi.err"
g19_hi_rc=$?
set -e
g19_tamper_ok=0
if [ "$g19_neg_rc" -ne 0 ] && [ "$g19_hi_rc" -ne 0 ] && \
   [ ! -s "$G19_DIR/ubc_neg.out" ] && [ ! -s "$G19_DIR/ubc_hi.out" ]; then
    g19_tamper_ok=1
fi
assert_true "negative (-1) and out-of-range (*vm-op-max* + 1) VM opcodes in .ubc fail closed" "$g19_tamper_ok"

# Cleanup temporary test files
rm -rf "$TEST_TMP"

echo "======================================================="
echo " Test Suite Results: $TESTS_PASSED / $TESTS_RUN Passed"
echo "======================================================="
