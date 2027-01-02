#!/usr/bin/env bash
set -euo pipefail

OUT_DIR="build/tests/test_cogen_r7rs_production_bridge"
mkdir -p "$OUT_DIR"

echo "=== [1/3] Running Direct Cogen R7RS Production Bridge Scheme Suite ==="
timeout 120 ${RUN_SCHEME:-./bin/proteus-vm} "$OUT_DIR/runner.scm"

echo "=== [2/3] Verifying 3-Way Parity: Now Oracle == Direct Cogen ELF == Handwritten AOT ==="

check_case() {
  local name="$1"
  local aot_src="$2"
  local exp_file="$OUT_DIR/${name}.expected"
  local cogen_bin="$OUT_DIR/${name}.cogen.elf"
  local aot_bin="$OUT_DIR/${name}.aot.elf"
  local src_file="$OUT_DIR/${name}.scm"

  test -x "$cogen_bin" || { echo "FAIL: missing executable Direct Cogen ELF $cogen_bin"; exit 1; }
  test -f "$exp_file" || { echo "FAIL: missing expected file $exp_file"; exit 1; }

  # Compile equivalent handwritten R7RS source via bin/proteus (AOT)
  printf '%s\n' "${aot_src}" > "$src_file"
  timeout 15 ./bin/proteus build "$src_file" -o "$aot_bin" >/dev/null

  local exp cogen_out aot_out
  exp="$(cat "$exp_file")"
  cogen_out="$(timeout 5 env PROTEUS_PRINT_RESULT=1 "$cogen_bin")"
  aot_out="$(timeout 5 env PROTEUS_PRINT_RESULT=1 "$aot_bin")"

  if [ "$cogen_out" != "$exp" ] || [ "$aot_out" != "$exp" ]; then
    echo "FAIL [$name]: expected='$exp' cogen_elf='$cogen_out' aot='$aot_out'"
    exit 1
  fi
  echo "  [PASS] $name: Now==CogenELF==AOT == $exp"
}

check_case "01_closure" '(let ((make-adder (lambda (k) (lambda (x) (+ x k))))) ((make-adder 10) 32))'
check_case "02_nested_closure" '(let ((base 120)) (let ((mk (lambda (a) (lambda (b) (+ (+ base a) b))))) ((mk 3) 4)))'
check_case "03_mutual_letrec" '(letrec ((even? (lambda (n) (if (= n 0) 1 (odd? (- n 1))))) (odd? (lambda (n) (if (= n 0) 0 (even? (- n 1)))))) (+ (* 10 (even? 10)) (odd? 7)))'
check_case "04_tail_sum" '(letrec ((sum (lambda (n acc) (if (<= n 0) acc (sum (- n 1) (+ acc n)))))) (sum 100 0))'
check_case "05_values" '(call-with-values (lambda () (values 17 25)) (lambda (a b) (+ a b)))'
check_case "06_let_values" '(let*-values (((x y) (values 6 7)) ((p q) (values (* x y) (- y x)))) (+ p q))'
check_case "07_mutable_box" '(let ((count 0)) (let ((inc (lambda (d) (set! count (+ count d)) count)) (get (lambda () count))) (inc 10) (inc 32) (get)))'
check_case "08_guard" '(guard (ex ((= ex 99) 42) (else 0)) (if (= 1 1) (raise 99) 0))'
check_case "09_nested_guard" '(guard (outer (else (+ outer 2))) (guard (inner ((= inner 1) 0)) (raise 40)))'
check_case "10_weh" '(with-exception-handler (lambda (e) (+ e 12)) (lambda () (raise 30)))'
check_case "11_callcc" '(+ 2 (call/cc (lambda (k) (+ 100 (k 40)))))'

echo "=== [3/3] Verifying (proteus workbench) R7RS stage builders ==="
timeout 15 ./bin/proteus-vm tests/workbench/test_proteus_workbench_libs.scm >/dev/null && echo "  [PASS] test_proteus_workbench_libs"

echo "=== PASS: All 11 R7RS Direct Cogen 3-Way Parity E2E checks PASSED ==="
