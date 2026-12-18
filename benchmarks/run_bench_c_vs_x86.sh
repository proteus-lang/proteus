#!/bin/bash
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$DIR/.." && pwd)"
ROOT_DIR="$(cd "$PROTEUS_DIR/.." && pwd)"
cd "$PROTEUS_DIR"

if [ ! -x "$PROTEUS_DIR/bin/proteus" ]; then
    make -C "$PROTEUS_DIR" bin/proteus
fi
PROTEUS_BIN="$PROTEUS_DIR/bin/proteus"
if [ -x "$PROTEUS_DIR/bin/proteus-boot" ]; then
    BOOT_BIN="$PROTEUS_DIR/bin/proteus-boot"
else
    BOOT_BIN="$PROTEUS_BIN"
fi
COMPILER="build/compiler.scm"

BUILD_DIR="build/bench_c_x86"
mkdir -p "$BUILD_DIR"

echo "================================================================================"
echo " Proteus Performance Benchmark: x86-64 Native Bare-Metal vs Portable C (-O2)"
echo " OS: $(uname -s) $(uname -m), Compiler: gcc $(gcc -dumpversion)"
echo "================================================================================"

run_bench() {
    local name="$1"
    local expr="$2"
    local iters="${3:-5}"

    local s_file="$BUILD_DIR/${name}.s"
    local c_file="$BUILD_DIR/${name}.c"
    local bin_x86="$BUILD_DIR/${name}_x86"
    local bin_c="$BUILD_DIR/${name}_c"

    echo ""
    echo ">>> Workload: $name (Iterations: $iters)"

    # 1. Compile x86-64
    printf "%s\n" "$expr" | "$BOOT_BIN" "$COMPILER" > "$s_file"
    as --64 "$s_file" -o "${bin_x86}.o"
    ld -m elf_x86_64 -static --gc-sections "${bin_x86}.o" -o "$bin_x86"
    local x86_size=$(wc -c < "$bin_x86")

    # 2. Compile Portable C
    printf "(!target c)\n%s\n" "$expr" | "$BOOT_BIN" "$COMPILER" > "$c_file"
    gcc -Wall -Wextra -Werror -Wno-unused-label -O2 "$c_file" -o "$bin_c"
    local c_size=$(wc -c < "$bin_c")

    # Verify correctness
    local out_x86=$(PROTEUS_PRINT_RESULT=1 "$bin_x86")
    local out_c=$(PROTEUS_PRINT_RESULT=1 "$bin_c")
    if [ "$out_x86" != "$out_c" ]; then
        echo "ERROR: Output mismatch! x86='$out_x86' vs C='$out_c'"
        exit 1
    fi
    echo "    Output verified: $out_x86 (Binary Size: x86=${x86_size}B, C=${c_size}B)"

    # 3. Benchmark Execution using Proteus Scheme precision timer
    BENCH_X86_BIN="$bin_x86" BENCH_C_BIN="$bin_c" BENCH_ITERS="$iters" \
    "$PROTEUS_BIN" -l "$PROTEUS_DIR/benchmarks/bench_common.scm" -e '
(let* ((bin-x86 (get-environment-variable "BENCH_X86_BIN"))
       (bin-c (get-environment-variable "BENCH_C_BIN"))
       (iters (bench-parse-bounded-int (get-environment-variable "BENCH_ITERS") "BENCH_ITERS" 1 1000))
       (measure (lambda (path)
                  (let loop ((i 0) (acc (list)))
                    (if (>= i iters)
                        (let ((xs (reverse acc)))
                          (list (bench-mean xs) (bench-min xs) (bench-stdev xs)))
                        (let ((r (bench-run-checked (list path) (list (cons (quote timeout-ms) 60000)) path)))
                          (loop (+ i 1) (cons (inexact (process-result-elapsed-ms r)) acc)))))))
       (rx (measure bin-x86))
       (rc (measure bin-c))
       (mx (car rx))
       (mc (car rc))
       (ratio (if (> mx 0.0) (/ mc mx) 1.0))
       (winner (if (< ratio 1.0) "C is FASTER" "x86-64 is FASTER")))
  (display (string-append "    x86-64 Native:  " (bench-pad-left (bench-format-fixed mx 2) 8)
                          " ms (min: " (bench-pad-left (bench-format-fixed (cadr rx) 2) 8)
                          " ms, std: " (bench-pad-left (bench-format-fixed (caddr rx) 2) 5) " ms)\n"))
  (display (string-append "    Portable C:     " (bench-pad-left (bench-format-fixed mc 2) 8)
                          " ms (min: " (bench-pad-left (bench-format-fixed (cadr rc) 2) 8)
                          " ms, std: " (bench-pad-left (bench-format-fixed (caddr rc) 2) 5) " ms)\n"))
  (display (string-append "    => Ratio (C/x86): " (bench-format-fixed ratio 2) "x (" winner ")\n")))
'
}

# --- Workload Definitions ---

# 1. Fibonacci (fib 30) - Recursive branching and call-frame overhead
run_bench "fib_30" "(letrec ((fib (lambda (n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2))))))) (fib 30))" 3

# 2. Tail-Recursive Loop (10,000,000 iterations) - TCO, register allocation & loop speed
run_bench "loop_10m" "(letrec ((loop (lambda (i acc) (if (= i 10000000) acc (loop (+ i 1) (+ acc i)))))) (loop 0 0))" 5

# 3. Higher-Order Closures (1,000,000 calls) - First-class closure calls
run_bench "closure_1m" "(letrec ((iter (lambda (n f acc) (if (= n 0) acc (iter (- n 1) f (f acc)))))) (iter 1000000 (lambda (x) (+ x 1)) 0))" 5

# 4. List Allocation & Traversal (100,000 pairs) - Heap bump allocation and pointer traversal
run_bench "list_100k" "(letrec ((iota (lambda (n acc) (if (= n 0) acc (iota (- n 1) (cons n acc))))) (sum (lambda (lst acc) (if (pair? lst) (sum (cdr lst) (+ acc (car lst))) acc)))) (sum (iota 100000 ()) 0))" 5

echo ""
echo "================================================================================"
echo " Benchmark suite completed successfully!"
echo "================================================================================"


