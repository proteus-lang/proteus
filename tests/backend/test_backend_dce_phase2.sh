#!/usr/bin/env bash
# =======================================================================
# Backend Output DCE Phase 2 Test Suite (Issue #1309)
# Tests fine-grained runtime tree-shaking for:
#   1. Portable C99 (--target=c): Scheme pure/alloc+GC/IO, C99 c-tu,
#      Wasm-via-C / c-lib exports; GCC -Wall -Wextra -Werror + UBSan + Clang.
#   2. x86-64 GAS (--target=x86_64): Scheme pure/alloc+GC/IO & C99 c-tu;
#      size reduction, stub pruning, standalone ELF execution & GC stats.
#   3. AArch64 GAS (--target=aarch64): Scheme pure/IO & C99 c-tu;
#      size reduction, stub pruning, cross-assemble & qemu-aarch64 parity.
#   4. Fail-Closed negatives & byte-identical --no-dce-output default:
#      --module-mode, (!emit-host-exports #t), __asm__/top-asm.
# =======================================================================
set -euo pipefail

BOOT="${PROTEUS_BOOT:-./bin/proteus-boot}"
PCC="${PROTEUS_CC:-./bin/proteus-cc}"
PROTEUS="${PROTEUS_BIN:-./bin/proteus}"

TMP_DIR="$(mktemp -d /tmp/proteus_dce_p2.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

ok()   { PASS=$((PASS + 1)); echo "  [PASS] $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  [FAIL] $1" >&2; }

check_eq() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then
    ok "$label"
  else
    fail "$label (got='$got' want='$want')"
  fi
}

check_contains() {
  local label="$1" file="$2" pat="$3"
  if grep -qF "$pat" "$file"; then
    ok "$label"
  else
    fail "$label (missing '$pat' in $file)"
  fi
}

check_absent() {
  local label="$1" file="$2" pat="$3"
  if ! grep -qF "$pat" "$file"; then
    ok "$label"
  else
    fail "$label (unexpected '$pat' in $file)"
  fi
}

check_reduction() {
  local label="$1" off_file="$2" on_file="$3" min_pct="$4"
  python3 - "$label" "$off_file" "$on_file" "$min_pct" <<'PY'
import os, sys
label, off_p, on_p, min_pct = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4])
off_sz = os.path.getsize(off_p)
on_sz  = os.path.getsize(on_p)
pct = (off_sz - on_sz) * 100.0 / off_sz if off_sz > 0 else 0.0
print(f"  [INFO] {label}: {off_sz:,} B -> {on_sz:,} B (-{pct:.1f}%)")
assert on_sz < off_sz and pct >= min_pct, f"{label}: expected >= {min_pct:.1f}% reduction, got {pct:.1f}%"
PY
  ok "$label (>= ${min_pct}% smaller)"
}

check_files_identical() {
  local label="$1" f1="$2" f2="$3"
  if cmp -s "$f1" "$f2"; then
    ok "$label"
  else
    fail "$label (files differ: $f1 vs $f2)"
  fi
}

# Fixtures
cat <<'EOF' > "$TMP_DIR/fib.scm"
(define (fib n)
  (if (<= n 1)
      n
      (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF

cat <<'EOF' > "$TMP_DIR/alloc_gc.scm"
(define (make-adder k)
  (lambda (y) (+ k y)))
(define (apply-all fns x)
  (if (null? fns)
      x
      (apply-all (cdr fns) ((car fns) x))))
(define (mk-adders n acc)
  (if (<= n 0)
      acc
      (mk-adders (- n 1) (cons (make-adder n) acc))))
(apply-all (mk-adders 20 '()) 10)
EOF

cat <<'EOF' > "$TMP_DIR/io_prog.scm"
(write-string "dce=")
(write-char #\O)
(write-char #\K)
(write-char #\newline)
42
EOF

cat <<'EOF' > "$TMP_DIR/fib_c.c"
int fib(int n) {
  if (n <= 1) return n;
  return fib(n - 1) + fib(n - 2);
}
int main(void) {
  return fib(10);
}
EOF

cat <<'EOF' > "$TMP_DIR/inline_asm_c.c"
int helper(int x) {
  int y = x;
  __asm__ volatile("add $1, %0" : "+r"(y));
  return y;
}
int main(void) {
  return helper(41);
}
EOF

cat <<'EOF' > "$TMP_DIR/hexp.scm"
(!emit-host-exports #t)
(define (my-add x y) (+ x y))
(my-add 20 22)
EOF

cat <<'EOF' > "$TMP_DIR/mod_only.scm"
(define (mod-fn x) (+ x 1))
EOF

cat <<'EOF' > "$TMP_DIR/c_lib_export.scm"
(define-export (add-pair (a i64) (b i64)) -> i64
  (+ a b))
EOF

echo "=== [1/4] Portable C99 (--target=c) runtime tree-shaking & UBSan parity ==="

# 1a. Scheme pure fib(10)
"$BOOT" --target=c "$TMP_DIR/fib.scm" -o "$TMP_DIR/fib_off.c"
"$BOOT" --target=c --dce-output "$TMP_DIR/fib.scm" -o "$TMP_DIR/fib_on.c"
check_reduction "C99 Scheme fib(10)" "$TMP_DIR/fib_off.c" "$TMP_DIR/fib_on.c" 45
check_absent "C99 fib(10) drops proteus_gc_collect" "$TMP_DIR/fib_on.c" "static void proteus_gc_collect("
check_absent "C99 fib(10) drops proteus_continuation_invoke" "$TMP_DIR/fib_on.c" "static void proteus_continuation_invoke("
check_absent "C99 fib(10) drops proteus_read_char" "$TMP_DIR/fib_on.c" "static uint64_t proteus_read_char("
check_absent "C99 fib(10) drops proteus_bswap64" "$TMP_DIR/fib_on.c" "proteus_bswap64("
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/fib_off.c" -o "$TMP_DIR/fib_off_bin" -lm
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/fib_on.c" -o "$TMP_DIR/fib_on_bin" -lm
out_off="$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/fib_off_bin")"
out_on="$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/fib_on_bin")"
check_eq "C99 Scheme fib(10) UBSan parity (off=55)" "$out_off" "55"
check_eq "C99 Scheme fib(10) UBSan parity (on=55)" "$out_on" "55"
if command -v clang >/dev/null 2>&1; then
  clang -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/fib_on.c" -o "$TMP_DIR/fib_on_clang" -lm
  check_eq "C99 Scheme fib(10) Clang UBSan parity" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/fib_on_clang")" "55"
fi

# 1b. Scheme alloc+GC (inline bump allocation in C99)
"$BOOT" --target=c "$TMP_DIR/alloc_gc.scm" -o "$TMP_DIR/alloc_off.c"
"$BOOT" --target=c --dce-output "$TMP_DIR/alloc_gc.scm" -o "$TMP_DIR/alloc_on.c"
check_contains "C99 alloc+GC retains from_space" "$TMP_DIR/alloc_on.c" "from_space"
check_contains "C99 alloc+GC retains reg_hp" "$TMP_DIR/alloc_on.c" "reg_hp"
check_contains "C99 alloc+GC retains proteus_gc_state" "$TMP_DIR/alloc_on.c" "proteus_gc_state"
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/alloc_off.c" -o "$TMP_DIR/alloc_off_bin" -lm
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/alloc_on.c" -o "$TMP_DIR/alloc_on_bin" -lm
check_eq "C99 alloc+GC UBSan parity" "$(PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STRESS=1 "$TMP_DIR/alloc_on_bin")" "$(PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STRESS=1 "$TMP_DIR/alloc_off_bin")"

# 1c. Scheme I/O
"$BOOT" --target=c "$TMP_DIR/io_prog.scm" -o "$TMP_DIR/io_off.c"
"$BOOT" --target=c --dce-output "$TMP_DIR/io_prog.scm" -o "$TMP_DIR/io_on.c"
check_contains "C99 I/O retains proteus_write_string" "$TMP_DIR/io_on.c" "static uint64_t proteus_write_string("
check_contains "C99 I/O retains proteus_write_char" "$TMP_DIR/io_on.c" "static uint64_t proteus_write_char("
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/io_off.c" -o "$TMP_DIR/io_off_bin" -lm
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/io_on.c" -o "$TMP_DIR/io_on_bin" -lm
check_eq "C99 I/O UBSan parity" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/io_on_bin")" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/io_off_bin")"

# 1d. C99 c-tu via proteus-cc
"$PCC" --target=c -S "$TMP_DIR/fib_c.c" -o "$TMP_DIR/fib_ctu_off.c"
"$PCC" --target=c -S --dce-output "$TMP_DIR/fib_c.c" -o "$TMP_DIR/fib_ctu_on.c"
check_reduction "C99 c-tu fib(10)" "$TMP_DIR/fib_ctu_off.c" "$TMP_DIR/fib_ctu_on.c" 70
check_absent "C99 c-tu drops proteus_symbol_table" "$TMP_DIR/fib_ctu_on.c" "proteus_symbol_table"
check_absent "C99 c-tu drops proteus_c99_jmp_pool" "$TMP_DIR/fib_ctu_on.c" "proteus_c99_jmp_pool"
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/fib_ctu_on.c" -o "$TMP_DIR/fib_ctu_on_bin" -lm
rc_ctu=0
"$TMP_DIR/fib_ctu_on_bin" || rc_ctu=$?
check_eq "C99 c-tu fib(10) UBSan exit=55" "$rc_ctu" "55"

# 1e. c-lib export wrapper mode (--target=c-lib)
"$BOOT" export --target=c-lib --module-name dce_lib --dce-output -o "$TMP_DIR/dce_lib_on.c" "$TMP_DIR/c_lib_export.scm"
check_contains "C99 c-lib retains exported wrapper" "$TMP_DIR/dce_lib_on.c" "dce_lib_add_pair"
gcc -O1 -shared -fPIC -Wall -Wextra -Werror "$TMP_DIR/dce_lib_on.c" -o "$TMP_DIR/libdce_lib.so" -lm
ok "C99 c-lib shared library compiles cleanly with -Werror"

echo "=== [2/4] x86-64 GAS (--target=x86_64) stub tree-shaking & ELF execution ==="

# 2a. Scheme pure fib(10)
"$BOOT" --target=x86_64 "$TMP_DIR/fib.scm" -o "$TMP_DIR/fib_x86_off.s"
"$BOOT" --target=x86_64 --dce-output "$TMP_DIR/fib.scm" -o "$TMP_DIR/fib_x86_on.s"
check_reduction "x86-64 Scheme fib(10)" "$TMP_DIR/fib_x86_off.s" "$TMP_DIR/fib_x86_on.s" 65
check_absent "x86-64 fib(10) drops proteus_gc_collect" "$TMP_DIR/fib_x86_on.s" "proteus_gc_collect:"
check_absent "x86-64 fib(10) drops proteus_host_export_table" "$TMP_DIR/fib_x86_on.s" "proteus_host_export_table:"
check_absent "x86-64 fib(10) drops proteus_read_char" "$TMP_DIR/fib_x86_on.s" "proteus_read_char:"
as --64 "$TMP_DIR/fib_x86_on.s" -o "$TMP_DIR/fib_x86_on.o"
ld -nostdlib "$TMP_DIR/fib_x86_on.o" -o "$TMP_DIR/fib_x86_on_bin"
check_eq "x86-64 fib(10) ELF result=55" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/fib_x86_on_bin")" "55"
if PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STATS=1 "$TMP_DIR/fib_x86_on_bin" >/dev/null 2>"$TMP_DIR/gc_stats.err" && grep -q "PROTEUS GC STATS" "$TMP_DIR/gc_stats.err"; then
  ok "x86-64 fib(10) PROTEUS_GC_STATS=1 works"
else
  fail "x86-64 fib(10) PROTEUS_GC_STATS=1 failed"
fi

# 2b. Scheme alloc+GC
"$BOOT" --target=x86_64 "$TMP_DIR/alloc_gc.scm" -o "$TMP_DIR/alloc_x86_off.s"
"$BOOT" --target=x86_64 --dce-output "$TMP_DIR/alloc_gc.scm" -o "$TMP_DIR/alloc_x86_on.s"
check_contains "x86-64 alloc+GC retains proteus_gc_collect" "$TMP_DIR/alloc_x86_on.s" "proteus_gc_collect:"
if grep -qE 'proteus_alloc_slow_trampoline(_chk[0-9]+)?:' "$TMP_DIR/alloc_x86_on.s"; then
  ok "x86-64 alloc+GC retains proteus_alloc_slow_trampoline"
else
  fail "x86-64 alloc+GC retains proteus_alloc_slow_trampoline (missing proteus_alloc_slow_trampoline[_chkN]: in $TMP_DIR/alloc_x86_on.s)"
fi
check_contains "x86-64 alloc+GC retains __proteus_stackmap_table" "$TMP_DIR/alloc_x86_on.s" "__proteus_stackmap_table:"
as --64 "$TMP_DIR/alloc_x86_off.s" -o "$TMP_DIR/alloc_x86_off.o"
ld -nostdlib "$TMP_DIR/alloc_x86_off.o" -o "$TMP_DIR/alloc_x86_off_bin"
as --64 "$TMP_DIR/alloc_x86_on.s" -o "$TMP_DIR/alloc_x86_on.o"
ld -nostdlib "$TMP_DIR/alloc_x86_on.o" -o "$TMP_DIR/alloc_x86_on_bin"
check_eq "x86-64 alloc+GC ELF parity" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/alloc_x86_on_bin")" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/alloc_x86_off_bin")"

# 2c. Scheme I/O
"$BOOT" --target=x86_64 "$TMP_DIR/io_prog.scm" -o "$TMP_DIR/io_x86_off.s"
"$BOOT" --target=x86_64 --dce-output "$TMP_DIR/io_prog.scm" -o "$TMP_DIR/io_x86_on.s"
check_contains "x86-64 I/O retains proteus_write_string" "$TMP_DIR/io_x86_on.s" "proteus_write_string:"
check_contains "x86-64 I/O retains proteus_write_char" "$TMP_DIR/io_x86_on.s" "proteus_write_char:"
as --64 "$TMP_DIR/io_x86_off.s" -o "$TMP_DIR/io_x86_off.o"
ld -nostdlib "$TMP_DIR/io_x86_off.o" -o "$TMP_DIR/io_x86_off_bin"
as --64 "$TMP_DIR/io_x86_on.s" -o "$TMP_DIR/io_x86_on.o"
ld -nostdlib "$TMP_DIR/io_x86_on.o" -o "$TMP_DIR/io_x86_on_bin"
check_eq "x86-64 I/O ELF parity" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/io_x86_on_bin")" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/io_x86_off_bin")"

# 2d. C99 c-tu x86-64
"$PCC" -S --dce-output "$TMP_DIR/fib_c.c" -o "$TMP_DIR/fib_ctu_x86_on.s"
gcc -no-pie "$TMP_DIR/fib_ctu_x86_on.s" -o "$TMP_DIR/fib_ctu_x86_bin"
rc_x86_ctu=0
"$TMP_DIR/fib_ctu_x86_bin" || rc_x86_ctu=$?
check_eq "x86-64 C99 c-tu fib(10) exit=55" "$rc_x86_ctu" "55"

echo "=== [3/4] AArch64 GAS (--target=aarch64) stub tree-shaking & qemu-aarch64 parity ==="

# 3a. Scheme pure fib(10)
"$BOOT" --target=aarch64 "$TMP_DIR/fib.scm" -o "$TMP_DIR/fib_arm_off.s"
"$BOOT" --target=aarch64 --dce-output "$TMP_DIR/fib.scm" -o "$TMP_DIR/fib_arm_on.s"
check_reduction "AArch64 Scheme fib(10)" "$TMP_DIR/fib_arm_off.s" "$TMP_DIR/fib_arm_on.s" 50
check_absent "AArch64 fib(10) drops proteus_continuation_invoke" "$TMP_DIR/fib_arm_on.s" "proteus_continuation_invoke:"
check_absent "AArch64 fib(10) drops proteus_read_char" "$TMP_DIR/fib_arm_on.s" "proteus_read_char:"
check_absent "AArch64 fib(10) drops proteus_peek_buf" "$TMP_DIR/fib_arm_on.s" "proteus_peek_buf:"
if command -v aarch64-linux-gnu-as >/dev/null 2>&1 && command -v aarch64-linux-gnu-ld >/dev/null 2>&1 && command -v qemu-aarch64 >/dev/null 2>&1; then
  aarch64-linux-gnu-as "$TMP_DIR/fib_arm_on.s" -o "$TMP_DIR/fib_arm_on.o"
  aarch64-linux-gnu-ld -nostdlib "$TMP_DIR/fib_arm_on.o" -o "$TMP_DIR/fib_arm_on_bin"
  rc_arm=0
  qemu-aarch64 "$TMP_DIR/fib_arm_on_bin" || rc_arm=$?
  check_eq "AArch64 fib(10) qemu-aarch64 exit=55" "$rc_arm" "55"

  # 3b. Scheme I/O
  "$BOOT" --target=aarch64 "$TMP_DIR/io_prog.scm" -o "$TMP_DIR/io_arm_off.s"
  "$BOOT" --target=aarch64 --dce-output "$TMP_DIR/io_prog.scm" -o "$TMP_DIR/io_arm_on.s"
  check_contains "AArch64 I/O retains proteus_write_string" "$TMP_DIR/io_arm_on.s" "proteus_write_string:"
  check_contains "AArch64 I/O retains proteus_write_char" "$TMP_DIR/io_arm_on.s" "proteus_write_char:"
  aarch64-linux-gnu-as "$TMP_DIR/io_arm_off.s" -o "$TMP_DIR/io_arm_off.o"
  aarch64-linux-gnu-ld -nostdlib "$TMP_DIR/io_arm_off.o" -o "$TMP_DIR/io_arm_off_bin"
  aarch64-linux-gnu-as "$TMP_DIR/io_arm_on.s" -o "$TMP_DIR/io_arm_on.o"
  aarch64-linux-gnu-ld -nostdlib "$TMP_DIR/io_arm_on.o" -o "$TMP_DIR/io_arm_on_bin"
  check_eq "AArch64 I/O qemu-aarch64 stdout parity" "$(qemu-aarch64 "$TMP_DIR/io_arm_on_bin" || true)" "$(qemu-aarch64 "$TMP_DIR/io_arm_off_bin" || true)"
else
  echo "  [SKIP] AArch64 cross toolchain / qemu-aarch64 not installed"
fi

# 3c. Scheme alloc+GC (heap-escaping closures) AArch64 qemu parity
"$BOOT" --target=aarch64 "$TMP_DIR/alloc_gc.scm" -o "$TMP_DIR/alloc_arm_off.s"
"$BOOT" --target=aarch64 --dce-output "$TMP_DIR/alloc_gc.scm" -o "$TMP_DIR/alloc_arm_on.s"
check_contains "AArch64 alloc+GC emits mk-adders" "$TMP_DIR/alloc_arm_on.s" "mk_adders"
if command -v aarch64-linux-gnu-as >/dev/null 2>&1 && command -v aarch64-linux-gnu-ld >/dev/null 2>&1 && command -v qemu-aarch64 >/dev/null 2>&1; then
  aarch64-linux-gnu-as "$TMP_DIR/alloc_arm_off.s" -o "$TMP_DIR/alloc_arm_off.o"
  aarch64-linux-gnu-ld -nostdlib "$TMP_DIR/alloc_arm_off.o" -o "$TMP_DIR/alloc_arm_off_bin"
  aarch64-linux-gnu-as "$TMP_DIR/alloc_arm_on.s" -o "$TMP_DIR/alloc_arm_on.o"
  aarch64-linux-gnu-ld -nostdlib "$TMP_DIR/alloc_arm_on.o" -o "$TMP_DIR/alloc_arm_on_bin"
  rc_arm_a_off=0; qemu-aarch64 "$TMP_DIR/alloc_arm_off_bin" || rc_arm_a_off=$?
  rc_arm_a_on=0; qemu-aarch64 "$TMP_DIR/alloc_arm_on_bin" || rc_arm_a_on=$?
  check_eq "AArch64 alloc+GC qemu-aarch64 exit parity" "$rc_arm_a_on" "$rc_arm_a_off"
fi

echo "=== [4/4] Fail-Closed negatives & byte-identical --no-dce-output default ==="

# 4a. --no-dce-output matches default byte-for-byte across c, x86_64, aarch64
for tgt in c x86_64 aarch64; do
  "$BOOT" --target="$tgt" "$TMP_DIR/fib.scm" -o "$TMP_DIR/def_${tgt}"
  "$BOOT" --target="$tgt" --no-dce-output "$TMP_DIR/fib.scm" -o "$TMP_DIR/nodce_${tgt}"
  check_files_identical "--no-dce-output byte-identical (${tgt})" "$TMP_DIR/def_${tgt}" "$TMP_DIR/nodce_${tgt}"
done

# 4b. --module-name=<id> (module-mode?) retains runtime stubs (Fail-Closed)
"$BOOT" --target=x86_64 --module-name=mod_only --dce-output "$TMP_DIR/mod_only.scm" -o "$TMP_DIR/mod_x86_on.s"
check_contains "x86-64 --module-name Fail-Closed retains proteus_fn_mod_fn" "$TMP_DIR/mod_x86_on.s" "proteus_fn_mod_fn:"
check_contains "x86-64 --module-name Fail-Closed retains proteus_read_char" "$TMP_DIR/mod_x86_on.s" "proteus_read_char:"
check_contains "x86-64 --module-name Fail-Closed retains proteus_continuation_invoke" "$TMP_DIR/mod_x86_on.s" "proteus_continuation_invoke:"

"$BOOT" --target=aarch64 --module-name=mod_only --dce-output "$TMP_DIR/mod_only.scm" -o "$TMP_DIR/mod_arm_on.s"
check_contains "AArch64 --module-name Fail-Closed retains proteus_fn_mod_fn" "$TMP_DIR/mod_arm_on.s" "proteus_fn_mod_fn:"
check_contains "AArch64 --module-name Fail-Closed retains proteus_read_char" "$TMP_DIR/mod_arm_on.s" "proteus_read_char:"
check_contains "AArch64 --module-name Fail-Closed retains proteus_continuation_invoke" "$TMP_DIR/mod_arm_on.s" "proteus_continuation_invoke:"

# 4c. (!emit-host-exports #t) retains host export table (Fail-Closed)
"$BOOT" --target=x86_64 --dce-output "$TMP_DIR/hexp.scm" -o "$TMP_DIR/hexp_x86_on.s"
check_contains "x86-64 (!emit-host-exports #t) retains proteus_hexp_sec" "$TMP_DIR/hexp_x86_on.s" "proteus_hexp_sec"
check_contains "x86-64 (!emit-host-exports #t) retains proteus_host_export_table" "$TMP_DIR/hexp_x86_on.s" "proteus_host_export_table:"

# 4d. __asm__ / inline-asm skips runtime tree-shaking Fail-Closed on C99 and x86-64
"$PCC" --target=c -S "$TMP_DIR/inline_asm_c.c" -o "$TMP_DIR/asm_c_off.c"
"$PCC" --target=c -S --dce-output "$TMP_DIR/inline_asm_c.c" -o "$TMP_DIR/asm_c_on.c"
check_files_identical "C99 inline-asm Fail-Closed retains full header" "$TMP_DIR/asm_c_off.c" "$TMP_DIR/asm_c_on.c"
gcc -O1 -Wall -Wextra -Werror "$TMP_DIR/asm_c_on.c" -o "$TMP_DIR/asm_c_bin" -lm
rc_asm_c=0
"$TMP_DIR/asm_c_bin" || rc_asm_c=$?
check_eq "C99 inline-asm Fail-Closed exit=42" "$rc_asm_c" "42"

"$PCC" -S --dce-output "$TMP_DIR/inline_asm_c.c" -o "$TMP_DIR/asm_x86_on.s"
gcc -no-pie "$TMP_DIR/asm_x86_on.s" -o "$TMP_DIR/asm_x86_bin"
rc_asm_x86=0
"$TMP_DIR/asm_x86_bin" || rc_asm_x86=$?
check_eq "x86-64 inline-asm Fail-Closed exit=42" "$rc_asm_x86" "42"

echo "-------------------------------------------------------"
echo " [RESULT] Backend DCE Phase 2 (#1309): $PASS passed, $FAIL failed (Total: $((PASS + FAIL)))"
echo "-------------------------------------------------------"
[ "$FAIL" -eq 0 ]
