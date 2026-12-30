#!/usr/bin/env bash
# ==============================================================================
# Issue #1373 Verification Suite:
#   Group 1: Single-thread auto-elision (0-byte verification, elf & asm)
#   Group 2: Fail-Closed auto-detection (module, obj, synapse-planes, symbols)
#   Group 3: Cold outlining (flag 2-inst + budget fs:[56] 2-inst, native-export fallback)
#   Group 4: CWE-20 CLI & directive allowlist validation
#   Group 5: Runtime 14-GPR preservation, preemption, & 4-thread MT-STW GC
#   Group 6: Hot-loop microbenchmark (code size & wall-clock ms)
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

COMPILER="${PROTEUS_BIN:-./build/proteus-modular}"
if [ ! -x "$COMPILER" ]; then
  COMPILER="./bin/proteus-boot"
fi
AS="${AS:-as}"
ASFLAGS="${ASFLAGS:---64}"
LD="${LD:-ld}"
LDFLAGS="${LDFLAGS:--m elf_x86_64 -static --gc-sections}"
TMP_DIR="$(mktemp -d /tmp/proteus_1373.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS_CNT=0
FAIL_CNT=0
pass() { PASS_CNT=$((PASS_CNT + 1)); echo "  [PASS] $1"; }
fail() { FAIL_CNT=$((FAIL_CNT + 1)); echo "  [FAIL] $1" >&2; }

echo "=== [Issue #1373] Safepoint Elision, Cold Outlining & Budget Poll Suite ==="
echo "  compiler: $COMPILER"

disasm_fn() {
  local bin="$1"
  local sym="$2"
  objdump -d --disassemble="$sym" "$bin" 2>/dev/null || true
}

# ------------------------------------------------------------------------------
# Group 1: Single-thread Auto-Elision (0-byte verification, --keep-symtab)
# ------------------------------------------------------------------------------
echo "--- Group 1: Single-thread Auto-Elision ---"

cat > "$TMP_DIR/single_loop.scm" <<'EOF'
(define (hot-sum n acc)
  (if (<= n 0)
      acc
      (hot-sum (- n 1) (+ acc n))))
(display (hot-sum 10000 0))
(newline)
EOF

cat > "$TMP_DIR/single_loop_pure.scm" <<'EOF'
(define (hot-sum n acc)
  (if (<= n 0)
      acc
      (hot-sum (- n 1) (+ acc n))))
(hot-sum 10000 0)
EOF

for mode_name in default auto off; do
  if [ "$mode_name" = "default" ]; then
    flag_args=()
  else
    flag_args=("--safepoint-mode=$mode_name")
  fi
  bin_elf="$TMP_DIR/single_${mode_name}_elf"
  asm_s="$TMP_DIR/single_${mode_name}.s"

  "$COMPILER" "${flag_args[@]}" --keep-symtab --target=elf -o "$bin_elf" "$TMP_DIR/single_loop.scm"
  out="$("$bin_elf")"
  if [ "$out" = "50005000" ]; then
    pass "single_loop ($mode_name, elf) output == 50005000"
  else
    fail "single_loop ($mode_name, elf) expected 50005000, got '$out'"
  fi

  dis_hot="$(disasm_fn "$bin_elf" "proteus_fn_hot_sum")"
  dis_entry="$(disasm_fn "$bin_elf" "scheme_entry")"
  # Ensure disassembly is non-empty (non-vacuous check!)
  if [ -z "$dis_hot" ] || ! printf '%s' "$dis_hot" | grep -q "proteus_fn_hot_sum"; then
    fail "single_loop ($mode_name, elf) failed to disassemble proteus_fn_hot_sum"
  else
    sp_hits=$(printf '%s\n%s\n' "$dis_hot" "$dis_entry" | grep -cE "proteus_safepoint_flag|proteus_safepoint_slow_trampoline|proteus_safepoint_budget_slow_trampoline|fs:0x38" || true)
    if [ "$sp_hits" -eq 0 ]; then
      pass "single_loop ($mode_name, elf) 0 safepoint instructions in hot_sum + scheme_entry"
    else
      fail "single_loop ($mode_name, elf) found $sp_hits safepoint references"
      printf '%s\n' "$dis_hot" | head -n 30 >&2
    fi
  fi

  "$COMPILER" "${flag_args[@]}" --target=x86_64 "$TMP_DIR/single_loop_pure.scm" > "$asm_s"
  call_hits=$(grep -cE "call[[:space:]]+proteus_safepoint" "$asm_s" || true)
  if [ "$call_hits" -eq 0 ]; then
    pass "single_loop ($mode_name, asm) 0 safepoint call instructions"
  else
    fail "single_loop ($mode_name, asm) found $call_hits safepoint calls"
  fi
done

# Verify !safepoint-mode directive works (with --keep-symtab)
cat > "$TMP_DIR/single_dir_flag.scm" <<'EOF'
(!safepoint-mode flag)
(define (hot-sum n acc)
  (if (<= n 0) acc (hot-sum (- n 1) (+ acc n))))
(display (hot-sum 100 0))
(newline)
EOF
"$COMPILER" --keep-symtab --target=elf -o "$TMP_DIR/single_dir_flag" "$TMP_DIR/single_dir_flag.scm"
dir_dis="$(disasm_fn "$TMP_DIR/single_dir_flag" "proteus_fn_hot_sum")"
if [ "$(printf '%s\n' "$dir_dis" | grep -cE "proteus_safepoint_flag|proteus_safepoint_slow_trampoline" || true)" -gt 0 ]; then
  pass "(!safepoint-mode flag) directive forces safepoint poll"
else
  fail "(!safepoint-mode flag) directive did not retain safepoint poll"
fi

# ------------------------------------------------------------------------------
# Group 2: Fail-Closed Auto-Detection
# ------------------------------------------------------------------------------
echo "--- Group 2: Fail-Closed Auto-Detection ---"

# 2a. --module-mode (via (!module #t))
cat > "$TMP_DIR/fc_mod.scm" <<'EOF'
(!module #t)
(define (mod-loop n acc)
  (if (<= n 0) acc (mod-loop (- n 1) (+ acc n))))
EOF
"$COMPILER" --safepoint-mode=auto --target=x86_64 "$TMP_DIR/fc_mod.scm" > "$TMP_DIR/fc_mod.s"
if [ "$(grep -c "proteus_safepoint_flag" "$TMP_DIR/fc_mod.s" || true)" -gt 0 ]; then
  pass "Fail-Closed: (!module #t) keeps safepoint poll under auto"
else
  fail "Fail-Closed: (!module #t) erroneously elided safepoint poll"
fi

# 2b. --target=obj (standalone object compilation)
"$COMPILER" --safepoint-mode=auto --target=obj -o "$TMP_DIR/fc_obj.o" "$TMP_DIR/single_loop_pure.scm"
obj_dr="$(objdump -dr "$TMP_DIR/fc_obj.o")"
if [ "$(printf '%s\n' "$obj_dr" | grep -c "proteus_safepoint_flag" || true)" -gt 0 ]; then
  pass "Fail-Closed: --target=obj keeps safepoint poll under auto"
else
  fail "Fail-Closed: --target=obj erroneously elided safepoint poll"
fi

# 2c. --enable-synapse-planes
"$COMPILER" --safepoint-mode=auto --keep-symtab --enable-synapse-planes --target=elf -o "$TMP_DIR/fc_syn" "$TMP_DIR/single_loop.scm"
syn_dis="$(disasm_fn "$TMP_DIR/fc_syn" "proteus_fn_hot_sum")"
if [ "$(printf '%s\n' "$syn_dis" | grep -cE "proteus_safepoint_flag|proteus_safepoint_slow_trampoline" || true)" -gt 0 ]; then
  pass "Fail-Closed: --enable-synapse-planes keeps safepoint poll under auto"
else
  fail "Fail-Closed: --enable-synapse-planes erroneously elided safepoint poll"
fi

# 2d. Concurrency symbol references
for csym in "set-safepoint-flag!" "thread-spawn" "make-budgeted-task"; do
  cat > "$TMP_DIR/fc_sym.scm" <<EOF
(!allow-extern #t)
(define (hot-loop n acc)
  (if (<= n 0) acc (hot-loop (- n 1) (+ acc n))))
(define (touch x) (if (= x 999999) ($csym x) 0))
(+ (hot-loop 10 0) (touch 0))
EOF
  "$COMPILER" --safepoint-mode=auto --target=x86_64 "$TMP_DIR/fc_sym.scm" > "$TMP_DIR/fc_sym.s"
  if [ "$(grep -c "proteus_safepoint_flag" "$TMP_DIR/fc_sym.s" || true)" -gt 0 ] && \
     [ "$(grep -c "call proteus_safepoint_slow_trampoline" "$TMP_DIR/fc_sym.s" || true)" -gt 0 ]; then
    pass "Fail-Closed: symbol '$csym' keeps safepoint poll under auto"
  else
    fail "Fail-Closed: symbol '$csym' erroneously elided safepoint poll"
  fi
done

# ------------------------------------------------------------------------------
# Group 3: Cold Outlining (flag & budget) + native-export-mode? Fallback
# ------------------------------------------------------------------------------
echo "--- Group 3: Cold Outlining & native-export Fallback ---"

"$COMPILER" --safepoint-mode=flag --target=elf -o "$TMP_DIR/out_flag" "$TMP_DIR/single_loop.scm"
"$COMPILER" --safepoint-mode=budget --target=elf -o "$TMP_DIR/out_budget" "$TMP_DIR/single_loop.scm"
"$COMPILER" --safepoint-mode=flag --target=x86_64 "$TMP_DIR/single_loop_pure.scm" > "$TMP_DIR/out_flag.s"
"$COMPILER" --safepoint-mode=budget --target=x86_64 "$TMP_DIR/single_loop_pure.scm" > "$TMP_DIR/out_budget.s"

python3 - "$TMP_DIR/out_flag.s" "$TMP_DIR/out_budget.s" <<'PY'
import re, sys

def check_outlined(path, mode, expected_hot, expected_call):
    txt = open(path).read()
    m = re.search(r"proteus_fn_hot_sum:(.*?)(?=\n    \.section |\n    \.globl |\Z)", txt, re.S)
    assert m, f"Could not find proteus_fn_hot_sum in {path}"
    body = m.group(1)
    ret_idx = body.find("\n    ret")
    call_idx = body.find(expected_call)
    hot_idx = body.find(expected_hot)
    assert hot_idx != -1, f"[{mode}] missing hot op '{expected_hot}'\n{body}"
    assert call_idx != -1, f"[{mode}] missing cold call '{expected_call}'\n{body}"
    assert ret_idx != -1, f"[{mode}] missing ret\n{body}"
    assert hot_idx < ret_idx, f"[{mode}] hot op not before ret"
    assert call_idx > ret_idx, f"[{mode}] cold call was NOT outlined after ret (call={call_idx}, ret={ret_idx})\n{body}"
    print(f"  [PASS] {mode}: hot op before ret, '{expected_call.strip()}' outlined after ret")

check_outlined(sys.argv[1], "flag", "cmp byte ptr [rip + proteus_safepoint_flag], 0", "call proteus_safepoint_slow_trampoline")
check_outlined(sys.argv[2], "budget", "dec qword ptr fs:[56]", "call proteus_safepoint_budget_slow_trampoline")
PY
PASS_CNT=$((PASS_CNT + 2))

if [ "$("$TMP_DIR/out_flag")" = "50005000" ] && [ "$("$TMP_DIR/out_budget")" = "50005000" ]; then
  pass "outlined flag & budget ELF binaries both output 50005000"
else
  fail "outlined flag/budget output mismatch"
fi

# Check native-export-mode? (--target=o with define-export) never emits fs:[56] under budget mode
cat > "$TMP_DIR/export_budget.scm" <<'EOF'
(define-export (exported-sum n)
  (let loop ((i n) (acc 0))
    (if (<= i 0) acc (loop (- i 1) (+ acc i)))))
EOF
"$COMPILER" --safepoint-mode=budget --target=obj -o "$TMP_DIR/export_budget.o" "$TMP_DIR/export_budget.scm"
exp_dis="$(objdump -d "$TMP_DIR/export_budget.o")"
if [ "$(printf '%s\n' "$exp_dis" | grep -c "fs:0x38" || true)" -gt 0 ]; then
  fail "native-export-mode? emitted forbidden fs:[0x38] under --safepoint-mode=budget"
else
  pass "native-export-mode? safely falls back from budget (zero fs:[0x38])"
fi

# ------------------------------------------------------------------------------
# Group 4: CWE-20 CLI & Directive Validation
# ------------------------------------------------------------------------------
echo "--- Group 4: CWE-20 CLI & Directive Validation ---"

for bad in "--safepoint-mode=bogus" "--safepoint-mode=" "--safepoint-mode"; do
  if "$COMPILER" $bad --target=x86_64 "$TMP_DIR/single_loop_pure.scm" > /dev/null 2> "$TMP_DIR/cwe20.err"; then
    fail "CWE-20: '$bad' should have exited non-zero"
  else
    pass "CWE-20: '$bad' rejected with non-zero exit"
  fi
done

cat > "$TMP_DIR/bad_dir.scm" <<'EOF'
(!safepoint-mode bogus)
0
EOF
if "$COMPILER" --target=x86_64 "$TMP_DIR/bad_dir.scm" > /dev/null 2> "$TMP_DIR/cwe20_dir.err"; then
  fail "CWE-20: (!safepoint-mode bogus) should have exited non-zero"
else
  pass "CWE-20: (!safepoint-mode bogus) rejected with non-zero exit"
fi

# ------------------------------------------------------------------------------
# Group 5: 14-GPR Preservation, Preemption & 4-Thread MT-STW GC
# ------------------------------------------------------------------------------
echo "--- Group 5: GPR Preservation, Preemption & MT-STW GC ---"

# 5a. 14 live variables across 200,000 iterations (~200 budget refills)
cat > "$TMP_DIR/gpr_budget.scm" <<'EOF'
(define (gpr-stress n a b c d e f g h i j k l m)
  (if (<= n 0)
      (+ (+ (+ (+ a b) (+ c d)) (+ (+ e f) (+ g h)))
         (+ (+ (+ i j) (+ k l)) m))
      (gpr-stress (- n 1)
                  (+ a 1) (+ b 2) (+ c 3) (+ d 4)
                  (+ e 5) (+ f 6) (+ g 7) (+ h 8)
                  (+ i 9) (+ j 10) (+ k 11) (+ l 12) (+ m 13))))
(display (gpr-stress 200000 1 2 3 4 5 6 7 8 9 10 11 12 13))
(newline)
EOF
"$COMPILER" --safepoint-mode=budget --target=elf -o "$TMP_DIR/gpr_budget" "$TMP_DIR/gpr_budget.scm"
gpr_out="$("$TMP_DIR/gpr_budget")"
if [ "$gpr_out" = "18200091" ]; then
  pass "14-GPR preservation under budget mode (200,000 iters, ~200 refills) == 18200091"
else
  fail "14-GPR preservation under budget mode expected 18200091, got '$gpr_out'"
fi

# 5b. Preemption under flag mode (sets proteus_safepoint_flag) and budget mode (cooperative hook only)
cat > "$TMP_DIR/preempt_flag_test.scm" <<'EOF'
(define *stop-flag* (vector #f))
(define *iters* (vector 0))
(define (%synapse-safepoint-poll!)
  (declare (no-safepoints))
  (if (vector-ref *stop-flag* 0)
      (begin
        (%raw-store! (%get-safepoint-flag-ptr) 0 (%to-raw 0))
        (display (vector-ref *iters* 0))
        (newline)
        (exit 0))
      #t))
(define (spin n)
  (let loop ((i 0))
    (if (< i n)
        (begin
          (vector-set! *iters* 0 i)
          (if (= i 10)
              (begin
                (vector-set! *stop-flag* 0 #t)
                (%raw-store! (%get-safepoint-flag-ptr) 0 (%to-raw 1)))
              #f)
          (loop (+ i 1)))
        (begin
          (display n)
          (newline)))))
(spin 1000000)
EOF

cat > "$TMP_DIR/preempt_budget_test.scm" <<'EOF'
(define *stop-flag* (vector #f))
(define *iters* (vector 0))
(define (%synapse-safepoint-poll!)
  (declare (no-safepoints))
  (if (vector-ref *stop-flag* 0)
      (begin
        (display (vector-ref *iters* 0))
        (newline)
        (exit 0))
      #t))
(define (spin n)
  (let loop ((i 0))
    (if (< i n)
        (begin
          (vector-set! *iters* 0 i)
          (if (= i 10) (vector-set! *stop-flag* 0 #t) #f)
          (loop (+ i 1)))
        (begin
          (display n)
          (newline)))))
(spin 1000000)
EOF

"$COMPILER" --safepoint-mode=flag --target=elf -o "$TMP_DIR/preempt_flag" "$TMP_DIR/preempt_flag_test.scm"
p_flag_iters="$(PROTEUS_PRINT_RESULT=0 "$TMP_DIR/preempt_flag")"
if [ "$p_flag_iters" -lt 100 ] 2>/dev/null; then
  pass "preemption (flag mode) stopped immediately at iter=$p_flag_iters"
else
  fail "preemption (flag mode) did not stop early: iters=$p_flag_iters"
fi

"$COMPILER" --safepoint-mode=budget --target=elf -o "$TMP_DIR/preempt_budget" "$TMP_DIR/preempt_budget_test.scm"
p_budget_iters="$(PROTEUS_PRINT_RESULT=0 "$TMP_DIR/preempt_budget")"
if [ "$p_budget_iters" -gt 10 ] 2>/dev/null && [ "$p_budget_iters" -le 2048 ] 2>/dev/null; then
  pass "preemption (budget mode) stopped within bounded budget at iter=$p_budget_iters"
else
  fail "preemption (budget mode) out of bounds: iters=$p_budget_iters"
fi

# 5c. 4-OS-thread MT-STW GC stress under flag AND budget modes (tiny 256 KiB nursery)
make -s build/context.o build/thread.o build/futex.o build/proteus_stdlib_gc.o
cat > "$TMP_DIR/mt_stw_input.scm" <<'EOF'
(!allow-extern #t)
EOF
cat lib/core/stdlib_macros.scm \
    src/runtime/concurrency/atomic.scm \
    src/runtime/concurrency/arena.scm \
    src/runtime/concurrency/queue.scm \
    src/runtime/concurrency/channel.scm \
    src/runtime/concurrency/context.scm \
    src/runtime/concurrency/deque.scm \
    src/runtime/concurrency/thread.scm \
    src/runtime/concurrency/futex.scm \
    >> "$TMP_DIR/mt_stw_input.scm"
cat >> "$TMP_DIR/mt_stw_input.scm" <<'EOF'
(let* ((n-workers 4)
       (iters 600)
       (done (make-atomic-box 0))
       (sum-box (make-atomic-box 0))
       (mature-shared (make-vector 16 #f))
       (worker-fn
        (lambda (wid)
          (let loop ((i 0) (acc 0) (anchor '()))
            (if (< i iters)
                (let* ((bv (make-bytevector 64 (modulo (+ i wid) 251)))
                       (v (vector i wid (bytevector-u8-ref bv 0))))
                  (vector-set! mature-shared (modulo (+ i wid) 16) v)
                  (loop (+ i 1)
                        (+ acc (+ i (bytevector-u8-ref bv 0)))
                        (if (= (modulo i 8) 0) (list v bv) anchor)))
                (begin
                  (atomic-fetch-add! sum-box acc)
                  (atomic-fetch-add! done 1)
                  #t))))))
  (spawn-native-thread worker-fn 1)
  (spawn-native-thread worker-fn 2)
  (spawn-native-thread worker-fn 3)
  (worker-fn 0)
  (let wait-w ((s 0))
    (if (and (< (atomic-ref done) n-workers) (< s 20000000))
        (begin (%sys-cpu-pause 16) (wait-w (+ s 1)))))
  (let ((expected
         (let wl ((w 0) (tot 0))
           (if (>= w n-workers) tot
               (wl (+ w 1)
                   (let il ((i 0) (s tot))
                     (if (>= i iters) s
                         (il (+ i 1) (+ s (+ i (modulo (+ i w) 251)))))))))))
    (if (and (= (atomic-ref done) n-workers) (= (atomic-ref sum-box) expected))
        (begin (display "MT_STW_OK") (newline))
        (begin (display "MT_STW_FAIL") (newline) (exit 1)))))
EOF

for spm in flag budget; do
  "$COMPILER" --safepoint-mode="$spm" --target=x86_64 "$TMP_DIR/mt_stw_input.scm" > "$TMP_DIR/mt_stw_${spm}.s"
  $AS $ASFLAGS "$TMP_DIR/mt_stw_${spm}.s" -o "$TMP_DIR/mt_stw_${spm}.o"
  $LD $LDFLAGS "$TMP_DIR/mt_stw_${spm}.o" build/proteus_stdlib_gc.o build/context.o build/thread.o build/futex.o -o "$TMP_DIR/mt_stw_${spm}"
  mt_out="$(timeout 20 env PROTEUS_NURSERY_KB=256 "$TMP_DIR/mt_stw_${spm}")"
  if [ "$mt_out" = "MT_STW_OK" ]; then
    pass "4-OS-thread MT-STW GC stress ($spm mode, 256 KiB nursery) == MT_STW_OK"
  else
    fail "4-OS-thread MT-STW GC stress ($spm mode) failed: '$mt_out'"
  fi
done

# ------------------------------------------------------------------------------
# Group 6: Hot-Loop Microbenchmark (50M iterations, --keep-symtab for nm -S)
# ------------------------------------------------------------------------------
echo "--- Group 6: Hot-Loop Microbenchmark (50M iterations) ---"

cat > "$TMP_DIR/bench_loop.scm" <<'EOF'
(define (tight-loop n acc)
  (if (<= n 0)
      acc
      (tight-loop (- n 1) (+ acc (bitwise-and n 255)))))
(display (tight-loop 50000000 0))
(newline)
EOF

for spm in flag budget auto; do
  bbin="$TMP_DIR/bench_${spm}"
  bobj="$TMP_DIR/bench_${spm}.o"
  "$COMPILER" --safepoint-mode="$spm" --target=elf -o "$bbin" "$TMP_DIR/bench_loop.scm"
  "$COMPILER" --safepoint-mode="$spm" --target=obj -o "$bobj" "$TMP_DIR/bench_loop.scm"
  fn_bytes="$(python3 -c "
import subprocess
out = subprocess.check_output(['objdump', '-h', '$bobj'], text=True)
for line in out.splitlines():
    parts = line.split()
    if len(parts) >= 3 and parts[1] == '.text.proteus_fn_tight_loop':
        print(int(parts[2], 16))
        break
")"
  ms="$(python3 -c "
import subprocess, time
times = []
for _ in range(3):
    t0 = time.perf_counter()
    subprocess.check_output(['$bbin'], text=True)
    times.append((time.perf_counter() - t0) * 1000.0)
print(f'{min(times):.1f}')
")"
  echo "  [BENCH] mode=$spm  proteus_fn_tight_loop=${fn_bytes:-?}B  best3_wall=${ms}ms"
done

echo "=== Summary: PASS=$PASS_CNT FAIL=$FAIL_CNT ==="
if [ "$FAIL_CNT" -gt 0 ]; then
  exit 1
fi
