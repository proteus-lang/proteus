#!/usr/bin/env bash
# E2E Verification Suite for Scheme Backend Phase S0 (Issue #1284)
# Zero Gauche dependencies: uses bin/proteus-boot, bin/proteus-cc, bin/proteus-vm only.
set -euo pipefail

PROTEUS_AOT="${PROTEUS_AOT:-./bin/proteus-boot}"
PROTEUS_CC="${PROTEUS_CC:-./bin/proteus-cc}"
PROTEUS_VM="${PROTEUS_VM:-./bin/proteus-vm}"

TMP_DIR="build/test_scheme_s0_tmp"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

check_eq() {
    local name="$1"
    local got="$2"
    local want="$3"
    if [ "$got" = "$want" ]; then
        echo "  [PASS] $name ($got)"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name: got=[$got] want=[$want]"
        FAIL=$((FAIL + 1))
    fi
}

run_scheme_case() {
    local name="$1"
    local src="$TMP_DIR/${name}.scm"
    local emitted="$TMP_DIR/${name}_out.scm"
    local ref_bin="$TMP_DIR/${name}_ref"
    local rt_bin="$TMP_DIR/${name}_rt"
    cat > "$src"

    "$PROTEUS_AOT" --target=elf "$src" -o "$ref_bin"
    local ref_out
    ref_out="$(PROTEUS_PRINT_RESULT=1 "$ref_bin")"

    "$PROTEUS_AOT" --target=scheme "$src" -o "$emitted"

    local vm_out
    vm_out="$(PROTEUS_PRINT_RESULT=1 "$PROTEUS_VM" "$emitted")"
    check_eq "scheme/${name} vm == ref" "$vm_out" "$ref_out"

    "$PROTEUS_AOT" --target=elf "$emitted" -o "$rt_bin"
    local rt_out
    rt_out="$(PROTEUS_PRINT_RESULT=1 "$rt_bin")"
    check_eq "scheme/${name} aot-rt == ref" "$rt_out" "$ref_out"
}

run_c99_case() {
    local name="$1"
    local check_vm="${2:-1}"
    local src="$TMP_DIR/${name}.c"
    local emitted="$TMP_DIR/${name}_out.scm"
    local nat_bin="$TMP_DIR/${name}_nat"
    local rt_bin="$TMP_DIR/${name}_rt"
    cat > "$src"

    "$PROTEUS_CC" "$src" -o "$nat_bin"
    local nat_rc=0 nat_out=""
    nat_out="$("$nat_bin")" || nat_rc=$?

    if [ "$check_vm" = "1" ]; then
        local vm_rc=0 vm_out=""
        vm_out="$("$PROTEUS_CC" --target=vm "$src")" || vm_rc=$?
        check_eq "c99/${name} lir-vm rc == native" "$vm_rc" "$nat_rc"
    fi

    "$PROTEUS_CC" --target=scheme "$src" -o "$emitted"

    local sv_rc=0 sv_out=""
    sv_out="$("$PROTEUS_VM" "$emitted")" || sv_rc=$?
    check_eq "c99/${name} vm rc" "$sv_rc" "$nat_rc"
    check_eq "c99/${name} vm stdout" "$sv_out" "$nat_out"

    "$PROTEUS_AOT" --target=elf "$emitted" -o "$rt_bin"
    local rt_rc=0 rt_out=""
    rt_out="$("$rt_bin")" || rt_rc=$?
    check_eq "c99/${name} aot-rt rc" "$rt_rc" "$nat_rc"
    check_eq "c99/${name} aot-rt stdout" "$rt_out" "$nat_out"
}

echo "=== Scheme Backend Phase S0 E2E Tests ==="

# --- Scheme E2E ---
run_scheme_case "arith" <<'EOF'
(+ (* 6 7) (- 10 10))
EOF

run_scheme_case "cond" <<'EOF'
(if (< 3 7) (if (= 10 10) 99 1) 0)
EOF

run_scheme_case "fib10" <<'EOF'
(define (fib n)
  (if (< n 2)
      n
      (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF

run_scheme_case "tail_sum" <<'EOF'
(define (sum-loop n acc)
  (if (= n 0)
      acc
      (sum-loop (- n 1) (+ acc n))))
(sum-loop 100 0)
EOF

# --- C99 E2E ---
run_c99_case "c_arith_bit" 0 <<'EOF'
int main(void) {
    int a = 123;
    int b = 45;
    int c = (a * 3 - b) / 4;
    int d = (a % 7) + ((b & 15) | 8) + ((b ^ 3) << 1);
    int e = (c >> 1);
    return (c + d + e) & 255;
}
EOF

run_c99_case "c_loop" <<'EOF'
int main(void) {
    int s = 0;
    for (int i = 1; i <= 10; i++) {
        if ((i & 1) == 0) {
            s += i * 2;
        } else {
            s += i;
        }
    }
    return s & 255;
}
EOF

run_c99_case "c_fib" <<'EOF'
int fib(int n) {
    if (n < 2) return n;
    return fib(n - 1) + fib(n - 2);
}
int main(void) {
    return fib(10);
}
EOF

run_c99_case "c_array_ptr" <<'EOF'
int main(void) {
    int a[8];
    int *p = a;
    for (int i = 0; i < 8; i++) {
        p[i] = i * i;
    }
    int sum = 0;
    for (int i = 0; i < 8; i++) {
        sum += a[i];
    }
    return sum & 255;
}
EOF

run_c99_case "c_io" 0 <<'EOF'
extern int putchar(int c);
extern int puts(const char *s);
int main(void) {
    putchar('O');
    putchar('K');
    putchar('\n');
    puts("hello-scheme");
    return 7;
}
EOF

# --- Multi-TU C99 E2E ---
cat > "$TMP_DIR/mtu_a.c" <<'EOF'
int add_mul(int x, int y) {
    return x * 3 + y;
}
EOF
cat > "$TMP_DIR/mtu_b.c" <<'EOF'
extern int add_mul(int x, int y);
int main(void) {
    return add_mul(10, 12);
}
EOF
"$PROTEUS_CC" --target=scheme "$TMP_DIR/mtu_a.c" "$TMP_DIR/mtu_b.c" -o "$TMP_DIR/mtu.scm"
mtu_rc=0
"$PROTEUS_VM" "$TMP_DIR/mtu.scm" || mtu_rc=$?
check_eq "c99/multi-tu vm rc" "$mtu_rc" "42"
"$PROTEUS_AOT" --target=elf "$TMP_DIR/mtu.scm" -o "$TMP_DIR/mtu_rt"
mtu_rt_rc=0
"$TMP_DIR/mtu_rt" || mtu_rt_rc=$?
check_eq "c99/multi-tu aot-rt rc" "$mtu_rt_rc" "42"

# --- CWE-119 NULL deref trap test ---
cat > "$TMP_DIR/null_deref.c" <<'EOF'
int main(void) {
    volatile int *p = (volatile int *)0;
    return *p;
}
EOF
"$PROTEUS_CC" --target=scheme "$TMP_DIR/null_deref.c" -o "$TMP_DIR/null_deref.scm"
nd_rc=0
"$PROTEUS_VM" "$TMP_DIR/null_deref.scm" >/dev/null 2>&1 || nd_rc=$?
if [ "$nd_rc" -ne 0 ]; then
    echo "  [PASS] c99/null-deref trapped (rc=$nd_rc)"
    PASS=$((PASS + 1))
else
    echo "  [FAIL] c99/null-deref did not trap!"
    FAIL=$((FAIL + 1))
fi

# --- CWE-22 unsafe -o path test ---
cwe22_rc=0
"$PROTEUS_CC" --target=scheme "$TMP_DIR/c_fib.c" -o "$TMP_DIR/../escape_s0.scm" >/dev/null 2>&1 || cwe22_rc=$?
if [ "$cwe22_rc" -ne 0 ] && [ ! -e "build/escape_s0.scm" ]; then
    echo "  [PASS] c99/cwe-22 rejected unsafe -o (rc=$cwe22_rc)"
    PASS=$((PASS + 1))
else
    echo "  [FAIL] c99/cwe-22 did not reject unsafe -o!"
    FAIL=$((FAIL + 1))
fi

cwe22_scm_rc=0
"$PROTEUS_AOT" --target=scheme "$TMP_DIR/arith.scm" -o "$TMP_DIR/../escape_scm_s0.scm" >/dev/null 2>&1 || cwe22_scm_rc=$?
if [ "$cwe22_scm_rc" -ne 0 ] && [ ! -e "build/escape_scm_s0.scm" ]; then
    echo "  [PASS] scheme/cwe-22 rejected unsafe -o (rc=$cwe22_scm_rc)"
    PASS=$((PASS + 1))
else
    echo "  [FAIL] scheme/cwe-22 did not reject unsafe -o!"
    FAIL=$((FAIL + 1))
fi

echo "Result: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
