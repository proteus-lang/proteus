#!/usr/bin/env bash
# =======================================================================
# Backend Output DCE Phase 3d: Unused ABI State Arguments & Live Register
# Compaction (Issue #1352)
# Verifies:
#   1. Scheme integer/no-cmp programs drop fregs/flags/scm-make-fregs/
#      scm-make-flags/scm-cc?/scm-set-cmp! and compact scm-make-regs < 16.
#   2. Scheme recursive w/ cmp (fib10) drops fregs, retains flags, and
#      compacts scm-make-regs < 16.
#   3. Scheme FP, closure/indirect call, and C99 qsort/bsearch comparator
#      programs preserve required ABI state with zero arity mismatch.
#   4. External library (--target=scheme-lib --dce-output) trims unused
#      fregs/flags on pure-int libs and retains them on FP libs.
#   5. Portable C (--target=c --dce-output) splits GPR/FPR/cmp_s1/cmp_s2
#      units so unused registers/flags vanish; GCC/Clang -Werror UBSan PASS.
#   6. --no-dce-output byte-identity on Scheme and C.
# =======================================================================
set -euo pipefail

BOOT="${BOOT:-./bin/proteus-boot}"
PVM="${PVM:-./bin/proteus-vm}"
PCC="${PCC:-./bin/proteus-cc}"
PREVIEW_WASM="${PREVIEW_WASM:-build/proteus-codegen-preview.wasm}"
TMP_DIR="build/tests/test_backend_dce_abi_state_trim"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

PASS=0
FAIL=0

ok() {
  echo "  [PASS] $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "  [FAIL] $1"
  FAIL=$((FAIL + 1))
}

check_eq() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then
    ok "$label"
  else
    fail "$label (got='$got', want='$want')"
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

check_contains() {
  local label="$1" file="$2" pat="$3"
  if grep -qF "$pat" "$file"; then
    ok "$label"
  else
    fail "$label (missing '$pat' in $file)"
  fi
}

check_lt() {
  local label="$1" a="$2" b="$3"
  if [ "$a" -lt "$b" ]; then
    ok "$label ($a < $b)"
  else
    fail "$label (expected $a < $b)"
  fi
}

extract_reg_count() {
  python3 - "$1" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
m = re.search(r'\(scm-make-regs\s+(\d+)\)', s)
print(m.group(1) if m else "-1")
PY
}

echo "=== [1/5] Scheme pure integer / no-cmp ABI trimming & GPR compaction ==="
for spec in "add:(+ 1 1):2" "sub:(- 10 3):7"; do
  IFS=: read -r name expr want <<< "$spec"
  printf '%s\n' "$expr" > "$TMP_DIR/${name}.scm"
  "$BOOT" --target=scheme --no-dce-output "$TMP_DIR/${name}.scm" -o "$TMP_DIR/${name}_off.scm"
  "$BOOT" --target=scheme --dce-output "$TMP_DIR/${name}.scm" -o "$TMP_DIR/${name}_on.scm"
  off_sz=$(wc -c < "$TMP_DIR/${name}_off.scm")
  on_sz=$(wc -c < "$TMP_DIR/${name}_on.scm")
  echo "  [INFO] ${name}/scheme: ${off_sz} B -> ${on_sz} B"
  check_lt "${name}/scheme shrunk" "$on_sz" "$off_sz"
  for sym in "fregs" "flags" "scm-make-fregs" "scm-make-flags" "scm-cc?" "scm-set-cmp!"; do
    check_absent "${name}/scheme drops ${sym}" "$TMP_DIR/${name}_on.scm" "$sym"
  done
  rcnt="$(extract_reg_count "$TMP_DIR/${name}_on.scm")"
  check_lt "${name}/scheme scm-make-regs compacted" "$rcnt" "16"
  check_eq "${name}/scheme proteus-vm=$want" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/${name}_on.scm" 2>/dev/null || true)" "$want"
  if command -v gosh >/dev/null 2>&1; then
    check_eq "${name}/scheme gosh=$want" "$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$TMP_DIR/${name}_on.scm" 2>/dev/null || true)" "$want"
  fi
done

if [ -f "$PREVIEW_WASM" ] && command -v node >/dev/null 2>&1; then
  PREVIEW_WASM="$PREVIEW_WASM" TMP_DIR="$TMP_DIR" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
const hostCode = fs.readFileSync("site/proteus-wasm-host.js", "utf8");
const { createProteusHost } = await import(
  "data:text/javascript;base64," + Buffer.from(hostCode).toString("base64")
);
const mod = await WebAssembly.compile(fs.readFileSync(process.env.PREVIEW_WASM));
const tmp = process.env.TMP_DIR;
async function runPreview(stdin) {
  const h = createProteusHost({ stdin, maxOutputBytes: 512 * 1024 });
  const inst = await WebAssembly.instantiate(mod, h.imports);
  h.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  assert.equal(rc, 0, `rc=${rc}`);
  return h.getStdout().slice(3).split("\x1f")[0];
}
const off = await runPreview("#!target=scheme\n#!mode=scheme\n#!dce=0\n(+ 1 1)\n");
const on  = await runPreview("#!target=scheme\n#!mode=scheme\n#!dce=1\n(+ 1 1)\n");
fs.writeFileSync(`${tmp}/slim_add_off.scm`, off);
fs.writeFileSync(`${tmp}/slim_add_on.scm`, on);
console.log(`  [INFO] slim (+ 1 1)/scheme: ${off.length} B -> ${on.length} B`);
'
  for sym in "fregs" "scm-make-fregs" "scm-cc?"; do
    check_absent "slim (+ 1 1)/scheme drops ${sym}" "$TMP_DIR/slim_add_on.scm" "$sym"
  done
  # Note: slim preview pipeline retains a dead %cmp (removed in #1354 fixpoint DCE);
  # fregs, scm-make-fregs, scm-cc? are gone and regs is compacted (3 < 16).
  slim_rcnt="$(extract_reg_count "$TMP_DIR/slim_add_on.scm")"
  check_lt "slim (+ 1 1)/scheme scm-make-regs compacted" "$slim_rcnt" "16"
  check_eq "slim (+ 1 1)/scheme proteus-vm=2" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/slim_add_on.scm" 2>/dev/null || true)" "2"
fi

echo "=== [2/5] Scheme fib(10) (cmp yes, FP no) ==="
cat <<'EOF' > "$TMP_DIR/fib10.scm"
(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/fib10_on.scm"
check_absent "fib10/scheme drops fregs" "$TMP_DIR/fib10_on.scm" "fregs"
check_absent "fib10/scheme drops scm-make-fregs" "$TMP_DIR/fib10_on.scm" "scm-make-fregs"
check_contains "fib10/scheme retains flags" "$TMP_DIR/fib10_on.scm" "flags"
check_contains "fib10/scheme retains scm-cc?" "$TMP_DIR/fib10_on.scm" "scm-cc?"
fib_rcnt="$(extract_reg_count "$TMP_DIR/fib10_on.scm")"
echo "  [INFO] fib10/scheme scm-make-regs count=${fib_rcnt}"
check_lt "fib10/scheme scm-make-regs compacted" "$fib_rcnt" "16"
check_eq "fib10/scheme proteus-vm=55" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/fib10_on.scm" 2>/dev/null || true)" "55"
if command -v gosh >/dev/null 2>&1; then
  check_eq "fib10/scheme gosh=55" "$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$TMP_DIR/fib10_on.scm" 2>/dev/null || true)" "55"
fi

echo "=== [3/5] Scheme FP, closure indirect call & C99 qsort/bsearch ==="
cat <<'EOF' > "$TMP_DIR/fp_prog.c"
#include <math.h>
double compute(double a, double b) { return sqrt(a * a + b * b); }
int main(void) { return (int)compute(3.0, 4.0); }
EOF
"$PCC" --target=scheme --dce-output "$TMP_DIR/fp_prog.c" -o "$TMP_DIR/fp_prog.scm"
check_contains "fp_prog/scheme retains fregs" "$TMP_DIR/fp_prog.scm" "fregs"
check_contains "fp_prog/scheme retains scm-make-fregs" "$TMP_DIR/fp_prog.scm" "scm-make-fregs"
set +e; "$PVM" "$TMP_DIR/fp_prog.scm" >/dev/null 2>&1; fp_rc=$?; set -e
check_eq "fp_prog/scheme exit=5" "$fp_rc" "5"

cat <<'EOF' > "$TMP_DIR/closure_prog.scm"
(let ((f (lambda (x) (+ x 10))))
  (f 32))
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/closure_prog.scm" -o "$TMP_DIR/closure_on.scm"
check_absent "closure_prog/scheme drops fregs" "$TMP_DIR/closure_on.scm" "fregs"
check_eq "closure_prog/scheme proteus-vm=42" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/closure_on.scm" 2>/dev/null || true)" "42"
if command -v gosh >/dev/null 2>&1; then
  check_eq "closure_prog/scheme gosh=42" "$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$TMP_DIR/closure_on.scm" 2>/dev/null || true)" "42"
fi

cat <<'EOF' > "$TMP_DIR/qsort_cb.c"
#include <stdlib.h>
static int cmp_int(const void *a, const void *b) {
    int x = *(const int *)a;
    int y = *(const int *)b;
    return (x > y) - (x < y);
}
int main(void) {
    int arr[4] = {40, 10, 30, 20};
    qsort(arr, 4, sizeof(int), cmp_int);
    return arr[0];
}
EOF
"$PCC" --target=scheme --dce-output "$TMP_DIR/qsort_cb.c" -o "$TMP_DIR/qsort_cb.scm"
check_contains "qsort_cb/scheme retains (regs fregs flags)" "$TMP_DIR/qsort_cb.scm" "regs fregs flags"
set +e; "$PVM" "$TMP_DIR/qsort_cb.scm" >/dev/null 2>&1; qs_rc=$?; set -e
check_eq "qsort_cb/scheme exit=10" "$qs_rc" "10"

echo "=== [4/5] External library (--target=scheme-lib --dce-output) ==="
cat <<'EOF' > "$TMP_DIR/int_lib.c"
#include <stdint.h>
int32_t add_mul(int32_t a, int32_t b) { return a * 10 + b; }
EOF
"$PCC" --target=scheme-lib --dce-output --scheme-lib-name=test.abi_int --scheme-lib-prefix=aint- "$TMP_DIR/int_lib.c" -o "$TMP_DIR/abi_int.sld"
check_absent "scheme-lib int drops fregs" "$TMP_DIR/abi_int.sld" "fregs"
check_absent "scheme-lib int drops scm-make-fregs" "$TMP_DIR/abi_int.sld" "scm-make-fregs"
mkdir -p "$TMP_DIR/libpath/test"
cp "$TMP_DIR/abi_int.sld" "$TMP_DIR/libpath/test/abi_int.sld"
cat <<'EOF' > "$TMP_DIR/use_int_lib.scm"
(import (scheme base) (scheme write) (test abi_int))
(display (aint-add-mul 4 2))
(newline)
EOF
check_eq "scheme-lib int proteus-vm=42" "$(PROTEUS_LIB_PATH="$TMP_DIR/libpath" "$PVM" "$TMP_DIR/use_int_lib.scm" 2>/dev/null | tail -n1 || true)" "42"
if command -v gosh >/dev/null 2>&1; then
  check_eq "scheme-lib int gosh=42" "$(gosh -r7 -I "$TMP_DIR/libpath" "$TMP_DIR/use_int_lib.scm" 2>/dev/null || true)" "42"
fi

cat <<'EOF' > "$TMP_DIR/fp_lib.c"
double add_d(double a, double b) { return a + b; }
EOF
"$PCC" --target=scheme-lib --dce-output --scheme-lib-name=test.abi_fp --scheme-lib-prefix=afp- "$TMP_DIR/fp_lib.c" -o "$TMP_DIR/abi_fp.sld"
check_contains "scheme-lib fp retains fregs" "$TMP_DIR/abi_fp.sld" "fregs"
check_contains "scheme-lib fp retains scm-make-fregs" "$TMP_DIR/abi_fp.sld" "scm-make-fregs"
cp "$TMP_DIR/abi_fp.sld" "$TMP_DIR/libpath/test/abi_fp.sld"
cat <<'EOF' > "$TMP_DIR/use_fp_lib.scm"
(import (scheme base) (scheme write) (test abi_fp))
(display (afp-add-d 1.5 2.5))
(newline)
EOF
check_eq "scheme-lib fp proteus-vm=4.0" "$(PROTEUS_LIB_PATH="$TMP_DIR/libpath" "$PVM" "$TMP_DIR/use_fp_lib.scm" 2>/dev/null | tail -n1 || true)" "4.0"
if command -v gosh >/dev/null 2>&1; then
  check_eq "scheme-lib fp gosh=4.0" "$(gosh -r7 -I "$TMP_DIR/libpath" "$TMP_DIR/use_fp_lib.scm" 2>/dev/null || true)" "4.0"
fi

echo "=== [5/5] Portable C individual register/flag unit splitting & byte-identity ==="
"$BOOT" --target=c --dce-output "$TMP_DIR/add.scm" -o "$TMP_DIR/add_on.c"
check_contains "C (+ 1 1) retains reg_ret" "$TMP_DIR/add_on.c" "reg_ret"
for sym in "cmp_s1" "cmp_s2" "cmp_f1" "cmp_f2" "cmp_pf" "reg_f0" "reg_f15" "reg_arg0" "reg_tmp0" "reg_hp" "reg_sp"; do
  check_absent "C (+ 1 1) drops ${sym}" "$TMP_DIR/add_on.c" "$sym"
done
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/add_on.c" -o "$TMP_DIR/add_c_gcc" -lm
check_eq "C (+ 1 1) GCC UBSan=2" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/add_c_gcc")" "2"
if command -v clang >/dev/null 2>&1; then
  clang -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/add_on.c" -o "$TMP_DIR/add_c_clang" -lm
  check_eq "C (+ 1 1) Clang UBSan=2" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/add_c_clang")" "2"
fi

"$BOOT" --target=c --dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/fib10_on.c"
for sym in "cmp_s1" "cmp_s2" "reg_ret" "reg_sp"; do
  check_contains "C fib10 retains ${sym}" "$TMP_DIR/fib10_on.c" "$sym"
done
for sym in "reg_f0" "reg_f15" "reg_hp" "reg_env" "reg_hlim"; do
  check_absent "C fib10 drops ${sym}" "$TMP_DIR/fib10_on.c" "$sym"
done
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/fib10_on.c" -o "$TMP_DIR/fib10_c_gcc" -lm
check_eq "C fib10 GCC UBSan=55" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/fib10_c_gcc")" "55"
if command -v clang >/dev/null 2>&1; then
  clang -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/fib10_on.c" -o "$TMP_DIR/fib10_c_clang" -lm
  check_eq "C fib10 Clang UBSan=55" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/fib10_c_clang")" "55"
fi

cat <<'EOF' > "$TMP_DIR/single_fp.c"
double f(double x) { return x + 1.0; }
int main(void) { return (int)f(4.0); }
EOF
"$PCC" -S --target=c --dce-output "$TMP_DIR/single_fp.c" -o "$TMP_DIR/single_fp_on.c"
check_contains "C single_fp retains reg_f0" "$TMP_DIR/single_fp_on.c" "reg_f0"
for sym in "reg_f8" "reg_f9" "reg_f10" "reg_f11" "reg_f12" "reg_f13" "reg_f14" "reg_f15"; do
  check_absent "C single_fp drops ${sym}" "$TMP_DIR/single_fp_on.c" "$sym"
done
gcc -O1 -Wall -Wextra -Werror -Wno-unused-label "$TMP_DIR/single_fp_on.c" -o "$TMP_DIR/single_fp_bin" -lm
set +e; "$TMP_DIR/single_fp_bin"; sfp_rc=$?; set -e
check_eq "C single_fp exit=5" "$sfp_rc" "5"

cat <<'EOF' > "$TMP_DIR/heap_gc.scm"
(define (mk n)
  (if (<= n 0)
      '()
      (cons n (mk (- n 1)))))
(define (len xs)
  (if (null? xs) 0 (+ 1 (len (cdr xs)))))
(let ((xs (mk 10))
      (v (make-vector 3 4)))
  (+ (len xs) (vector-ref v 1)))
EOF
"$BOOT" --target=c --dce-output "$TMP_DIR/heap_gc.scm" -o "$TMP_DIR/heap_gc_on.c"
check_contains "C heap_gc retains reg_hp" "$TMP_DIR/heap_gc_on.c" "reg_hp"
check_contains "C heap_gc retains from_space" "$TMP_DIR/heap_gc_on.c" "from_space"
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/heap_gc_on.c" -o "$TMP_DIR/heap_gc_bin" -lm
check_eq "C heap_gc GCC UBSan=14" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/heap_gc_bin")" "14"

cat <<'EOF' > "$TMP_DIR/gc_collect.lir"
(%lir-program
  (strings ())
  (stackmaps ())
  (%lir-functions)
  (%lir-main (frame-size 0)
    (body
      (%alloc %ret 24 1)
      (%mov %ret 8)
      (%return))))
EOF
"$BOOT" --target=c --dce-output "$TMP_DIR/gc_collect.lir" -o "$TMP_DIR/gc_collect_on.c"
check_contains "C gc_collect retains proteus_gc_collect" "$TMP_DIR/gc_collect_on.c" "proteus_gc_collect"
for sym in "reg_ret" "reg_tmp2" "reg_arg3" "reg_arg2" "reg_arg1" "reg_arg0" "reg_arg4" "reg_arg5" "reg_tmp0" "reg_tmp1" "reg_env" "reg_hlim" "reg_tmp3"; do
  check_contains "C gc_collect retains GC-scanned ${sym}" "$TMP_DIR/gc_collect_on.c" "$sym"
done
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/gc_collect_on.c" -o "$TMP_DIR/gc_collect_bin" -lm
check_eq "C gc_collect GCC UBSan=2" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/gc_collect_bin")" "2"

# --no-dce-output byte-identity
"$BOOT" --target=scheme "$TMP_DIR/fib10.scm" -o "$TMP_DIR/def.scm"
"$BOOT" --target=scheme --no-dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/nodce.scm"
cmp -s "$TMP_DIR/def.scm" "$TMP_DIR/nodce.scm" && ok "--no-dce-output byte-identical (scheme)" || fail "--no-dce-output byte-identical (scheme)"

"$BOOT" --target=c "$TMP_DIR/fib10.scm" -o "$TMP_DIR/def.c"
"$BOOT" --target=c --no-dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/nodce.c"
cmp -s "$TMP_DIR/def.c" "$TMP_DIR/nodce.c" && ok "--no-dce-output byte-identical (c)" || fail "--no-dce-output byte-identical (c)"

echo "=== Summary: PASS=${PASS} FAIL=${FAIL} ==="
[ "$FAIL" -eq 0 ]
