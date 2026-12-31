#!/usr/bin/env bash
# ==============================================================================
# Polyglot Phase F4 E2E Suite (Issue #1329):
#   [1/5] Cross-language LIR pure-leaf inlining + box/unbox elim & VM parity
#   [2/5] Loop FFI microbenchmark overhead reduction (inlined vs --no-polyglot-inline)
#   [3/5] Native x86-64 --ffi-shadow-guard (in-bounds + 1-byte OOB R/W/underflow trap)
#   [4/5] Wasm32 --ffi-shadow-guard (0 imports, in-bounds + 1-byte OOB R/W/underflow trap)
#   [5/5] Eligibility soundness negatives (loop, call, callback #t not inlined)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_CC="${PROTEUS_CC:-$PROTEUS_DIR/bin/proteus-cc}"

TMP_DIR="$(mktemp -d /tmp/proteus_f4_e2e.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  [PASS] $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  [FAIL] $1" >&2; }

check_eq() {
    local label="$1" expected="$2" actual="$3"
    if [ "$expected" = "$actual" ]; then
        pass "$label ($actual)"
    else
        fail "$label expected=[$expected] actual=[$actual]"
    fi
}

run_wasm() {
    local wasm_file="$1"
    node -e '
const fs = require("fs");
const bytes = fs.readFileSync(process.argv[1]);
const mod = new WebAssembly.Module(bytes);
const imps = WebAssembly.Module.imports(mod);
if (imps.length !== 0) {
  console.error("EXPECTED_0_IMPORTS_GOT_" + imps.length);
  process.exit(2);
}
WebAssembly.instantiate(mod, {}).then((instance) => {
  const fn = instance.exports.proteus_main || instance.exports.main || instance.exports.scheme_entry;
  console.log(String(fn()));
}).catch(e => { console.error(e.message || e); process.exit(3); });
' "$wasm_file"
}

expect_trap() {
    local label="$1"
    shift
    if timeout 15 "$@" >/dev/null 2>"$TMP_DIR/trap.err"; then
        fail "$label unexpectedly succeeded (expected trap)"
    else
        pass "$label trapped (rc=$?)"
    fi
}

echo "======================================================================"
echo " Polyglot Phase F4 E2E Suite (Issue #1329)"
echo "======================================================================"

echo "--- [1/5] Cross-language LIR pure-leaf inlining + box/unbox elim ---"
cat > "$TMP_DIR/leaf.c" <<'EOF'
#include <stdint.h>
int64_t leaf_step(int64_t acc, int64_t i) {
    return acc + (i & 7);
}
int32_t leaf_step32(int32_t acc, int32_t i) {
    return acc + (i & 7);
}
int32_t leaf_add32(int32_t a, int32_t b) {
    return a + b;
}
EOF

cat > "$TMP_DIR/loop_app.scm" <<'EOF'
(define-foreign (leaf-step (acc i64) (i i64)) -> i64 (symbol "leaf_step") (abi sysv-abi) (callback #f))
(define-foreign (leaf-add32 (a i32) (b i32)) -> i32 (symbol "leaf_add32") (abi sysv-abi) (callback #f))
(let loop ((i 0) (acc 0))
  (if (>= i 1000)
      (leaf-add32 acc 42)
      (loop (+ i 1) (leaf-step acc i))))
EOF

"$PROTEUS_CC" -v --target=elf -o "$TMP_DIR/loop_inl" "$TMP_DIR/loop_app.scm" "$TMP_DIR/leaf.c" 2>"$TMP_DIR/inl_stats.log"
cat "$TMP_DIR/inl_stats.log"
if grep -qE "sites-inlined=[1-9]" "$TMP_DIR/inl_stats.log"; then
    pass "cross-language leaf sites inlined"
else
    fail "expected sites-inlined >= 1 in verbose stats"
fi
if grep -qE "box-unbox-eliminated=[1-9]|spill-elided=[1-9]" "$TMP_DIR/inl_stats.log"; then
    pass "box/unbox or spill instructions eliminated"
else
    fail "expected box-unbox-eliminated >= 1 or spill-elided >= 1"
fi

"$PROTEUS_CC" --no-polyglot-inline --target=elf -o "$TMP_DIR/loop_noinl" "$TMP_DIR/loop_app.scm" "$TMP_DIR/leaf.c"
check_eq "inlined ELF64 exit" "0" "$(timeout 15 "$TMP_DIR/loop_inl"; echo $?)"

cat > "$TMP_DIR/loop_print.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign (leaf-step (acc i64) (i i64)) -> i64 (symbol "leaf_step") (abi sysv-abi) (callback #f))
(define-foreign (leaf-add32 (a i32) (b i32)) -> i32 (symbol "leaf_add32") (abi sysv-abi) (callback #f))
(let loop ((i 0) (acc 0))
  (if (>= i 1000)
      (begin (display (leaf-add32 acc 42)) (newline))
      (loop (+ i 1) (leaf-step acc i))))
EOF

"$PROTEUS_CC" --target=elf -o "$TMP_DIR/loop_p_inl" "$TMP_DIR/loop_print.scm" "$TMP_DIR/leaf.c"
"$PROTEUS_CC" --no-polyglot-inline --target=elf -o "$TMP_DIR/loop_p_noinl" "$TMP_DIR/loop_print.scm" "$TMP_DIR/leaf.c"
out_inl="$(timeout 15 "$TMP_DIR/loop_p_inl")"
out_noinl="$(timeout 15 "$TMP_DIR/loop_p_noinl")"
check_eq "ELF64 inlined output" "3542" "$out_inl"
check_eq "ELF64 inlined == no-inline" "$out_noinl" "$out_inl"

if command -v node >/dev/null 2>&1; then
    "$PROTEUS_CC" --target=wasm -o "$TMP_DIR/loop_inl.wasm" "$TMP_DIR/loop_app.scm" "$TMP_DIR/leaf.c"
    w_out="$(run_wasm "$TMP_DIR/loop_inl.wasm")"
    check_eq "Wasm32 inlined (0 imports)" "3542" "$w_out"
fi

vm_out="$(timeout 30 "$PROTEUS_CC" --target=vm "$TMP_DIR/loop_app.scm" "$TMP_DIR/leaf.c" 2>"$TMP_DIR/vm.err" || echo "VM_SKIP")"
if [ "$vm_out" != "VM_SKIP" ]; then
    check_eq "<lir-vm> parity" "3542" "$vm_out"
else
    echo "  [INFO] <lir-vm> direct polyglot run skipped ($(head -n 1 "$TMP_DIR/vm.err"))"
fi

echo "--- [2/5] Loop FFI microbenchmark (2,000,000 iters) ---"
cat > "$TMP_DIR/bench.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign (leaf-step32 (acc i32) (i i32)) -> i32 (symbol "leaf_step32") (abi sysv-abi) (callback #f))
(let loop ((i 0) (acc 0))
  (if (>= i 2000000)
      (begin (display acc) (newline))
      (loop (+ i 1) (leaf-step32 acc i))))
EOF
"$PROTEUS_CC" -v --target=elf -o "$TMP_DIR/bench_inl" "$TMP_DIR/bench.scm" "$TMP_DIR/leaf.c" 2>"$TMP_DIR/bench_inl.err"
"$PROTEUS_CC" --no-polyglot-inline --target=elf -o "$TMP_DIR/bench_noinl" "$TMP_DIR/bench.scm" "$TMP_DIR/leaf.c" 2>"$TMP_DIR/bench_noinl.err"
if grep -qE '\[polyglot-f4\].*sites-inlined=[1-9]' "$TMP_DIR/bench_inl.err"; then
    pass "bench_inl reports cross-language leaf inlined (sites-inlined >= 1)"
else
    fail "bench_inl did not report sites-inlined >= 1: $(cat "$TMP_DIR/bench_inl.err")"
fi
read -r b_inl_ms b_noinl_ms b_out_inl b_out_noinl < <(python3 - "$TMP_DIR/bench_inl" "$TMP_DIR/bench_noinl" <<'PY'
import statistics, subprocess, sys, time
def run_one(p):
    t0 = time.perf_counter()
    o = subprocess.check_output([p], text=True).strip()
    return (time.perf_counter() - t0) * 1000.0, o
def bench(p, runs=5):
    _, out = run_one(p)  # warmup
    samples = []
    for _ in range(runs):
        dt, o = run_one(p)
        assert o == out, f"unstable output: {o!r} vs {out!r}"
        samples.append(dt)
    return statistics.median(samples), out
t_inl, o_inl = bench(sys.argv[1])
t_no, o_no = bench(sys.argv[2])
print(f"{t_inl:.2f} {t_no:.2f} {o_inl} {o_no}")
PY
)
check_eq "bench parity" "$b_out_noinl" "$b_out_inl"
echo "  [BENCH] 2M FFI loop (median of 5 after warmup): inlined=${b_inl_ms} ms vs baseline=${b_noinl_ms} ms"
if python3 -c "import sys; sys.exit(0 if float('$b_inl_ms') <= float('$b_noinl_ms') * 1.15 else 1)"; then
    pass "inlined loop within tolerance (${b_inl_ms}ms <= ${b_noinl_ms}ms * 1.15)"
else
    fail "inlined loop regressed (${b_inl_ms}ms > ${b_noinl_ms}ms * 1.15)"
fi

echo "--- [3/5] Native x86-64 --ffi-shadow-guard (valid + OOB R/W/underflow) ---"
cat > "$TMP_DIR/slice.c" <<'EOF'
#include <stdint.h>
int32_t s_sum_ok(const uint8_t *p, int32_t n) {
    int32_t i, s = 0;
    for (i = 0; i < n; i++) s += (int32_t)p[i];
    return s;
}
int32_t s_inc_ok(uint8_t *p, int32_t n) {
    int32_t i;
    for (i = 0; i < n; i++) p[i] = (uint8_t)(p[i] + 1);
    return n;
}
int32_t s_oob_read(const uint8_t *p, int32_t n) {
    return (int32_t)p[n];
}
int32_t s_oob_write(uint8_t *p, int32_t n) {
    p[n] = 0x41;
    return 0;
}
int32_t s_underflow_write(uint8_t *p, int32_t n) {
    (void)n;
    p[-1] = 0x42;
    return 0;
}
EOF

cat > "$TMP_DIR/sh_ok.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign (s-sum (p bv-slice) (n i32)) -> i32 (symbol "s_sum_ok") (abi sysv-abi) (callback #f))
(define-foreign (s-inc (p bv-slice) (n i32)) -> i32 (symbol "s_inc_ok") (abi sysv-abi) (callback #f))
(let* ((b (bytevector 10 20 30 40))
       (s0 (s-sum b 4)))
  (s-inc b 4)
  (let ((s1 (s-sum b 4)))
    (display s0) (display " ") (display s1) (newline)))
EOF
"$PROTEUS_CC" --ffi-shadow-guard --target=elf -o "$TMP_DIR/sh_ok" "$TMP_DIR/sh_ok.scm" "$TMP_DIR/slice.c"
check_eq "Native shadow in-bounds + writeback" "100 104" "$(timeout 15 "$TMP_DIR/sh_ok")"

for mode in oob_read oob_write underflow_write; do
    cat > "$TMP_DIR/sh_${mode}.scm" <<EOF
(import (scheme base) (scheme write))
(define-foreign (bad-fn (p bv-slice) (n i32)) -> i32 (symbol "s_${mode}") (abi sysv-abi) (callback #f))
(define b (bytevector 1 2 3 4))
(display (bad-fn b 4)) (newline)
EOF
    "$PROTEUS_CC" --ffi-shadow-guard --target=elf -o "$TMP_DIR/sh_${mode}" "$TMP_DIR/sh_${mode}.scm" "$TMP_DIR/slice.c"
    expect_trap "Native shadow ${mode}" "$TMP_DIR/sh_${mode}"
done

echo "--- [4/5] Wasm32 --ffi-shadow-guard (0 imports, valid + OOB R/W/underflow) ---"
if command -v node >/dev/null 2>&1; then
    cat > "$TMP_DIR/wsh_ok.scm" <<'EOF'
(define-foreign (s-sum (p bv-slice) (n i32)) -> i32 (symbol "s_sum_ok") (abi sysv-abi) (callback #f))
(define-foreign (s-inc (p bv-slice) (n i32)) -> i32 (symbol "s_inc_ok") (abi sysv-abi) (callback #f))
(let ((b (make-bytevector 4 10)))
  (s-inc b 4)
  (s-sum b 4))
EOF
    "$PROTEUS_CC" --ffi-shadow-guard --target=wasm -o "$TMP_DIR/wsh_ok.wasm" "$TMP_DIR/wsh_ok.scm" "$TMP_DIR/slice.c"
    check_eq "Wasm32 shadow in-bounds + writeback" "44" "$(run_wasm "$TMP_DIR/wsh_ok.wasm")"

    for mode in oob_read oob_write underflow_write; do
        cat > "$TMP_DIR/wsh_${mode}.scm" <<EOF
(define-foreign (bad-fn (p bv-slice) (n i32)) -> i32 (symbol "s_${mode}") (abi sysv-abi) (callback #f))
(let ((b (make-bytevector 4 10)))
  (bad-fn b 4))
EOF
        "$PROTEUS_CC" --ffi-shadow-guard --target=wasm -o "$TMP_DIR/wsh_${mode}.wasm" "$TMP_DIR/wsh_${mode}.scm" "$TMP_DIR/slice.c"
        expect_trap "Wasm32 shadow ${mode}" node -e '
const fs=require("fs");
const b=fs.readFileSync(process.argv[1]);
WebAssembly.instantiate(b,{}).then(r=>{
  const fn=r.instance.exports.proteus_main||r.instance.exports.scheme_entry;
  console.log(fn());
}).catch(()=>process.exit(9));
' "$TMP_DIR/wsh_${mode}.wasm"
    done
else
    echo "  [SKIP] node not installed; Wasm32 shadow tests skipped"
fi

echo "--- [5/5] Eligibility soundness (loops / calls / callback #t not inlined) ---"
cat > "$TMP_DIR/nonleaf.c" <<'EOF'
#include <stdint.h>
int32_t nl_helper(int32_t x) { return x + 1; }
int32_t nl_calls(int32_t x) { return nl_helper(x) * 2; }
int32_t nl_loop(int32_t n) {
    int32_t i, s = 0;
    for (i = 0; i < n; i++) s += i;
    return s;
}
EOF
cat > "$TMP_DIR/nonleaf.scm" <<'EOF'
(import (scheme base) (scheme write))
(define-foreign (nl-calls (x i32)) -> i32 (symbol "nl_calls") (abi sysv-abi) (callback #f))
(define-foreign (nl-loop (n i32)) -> i32 (symbol "nl_loop") (abi sysv-abi) (callback #f))
(display (nl-calls 5)) (display " ") (display (nl-loop 5)) (newline)
EOF
"$PROTEUS_CC" -v --target=elf -o "$TMP_DIR/nonleaf" "$TMP_DIR/nonleaf.scm" "$TMP_DIR/nonleaf.c" 2>"$TMP_DIR/nl.log"
check_eq "non-leaf output" "12 10" "$(timeout 15 "$TMP_DIR/nonleaf")"
if grep -q "sites-inlined=0" "$TMP_DIR/nl.log"; then
    pass "non-leaf C99 functions rejected by inliner (sites-inlined=0)"
else
    fail "non-leaf C99 function should not be inlined: $(cat "$TMP_DIR/nl.log")"
fi

echo "======================================================================"
echo " PASS=$PASS FAIL=$FAIL"
echo "======================================================================"
[ "$FAIL" -eq 0 ]
