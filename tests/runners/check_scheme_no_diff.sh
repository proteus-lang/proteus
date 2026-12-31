#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
ROOT_DIR="$PROTEUS_DIR"
cd "$PROTEUS_DIR"

TMP_DIR="$PROTEUS_DIR/build/check_scheme_no_diff_$$"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

if [ -z "${RUN_SCHEME:-}" ]; then
  if command -v gosh >/dev/null 2>&1; then
    RUN_SCHEME="gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I $PROTEUS_DIR -I $ROOT_DIR"
  else
    PYTHON_BIN="${PYTHON:-python3}"
    RUN_SCHEME="PYTHONPATH=$ROOT_DIR $PYTHON_BIN -m ilisp"
  fi
fi

ENGINE_REQ="${PROTEUS_NO_DIFF_ENGINE:-auto}"
case "$ENGINE_REQ" in
  auto|native|gosh) ;;
  *)
    echo "[FAIL] check_scheme_no_diff: invalid PROTEUS_NO_DIFF_ENGINE='$ENGINE_REQ' (expected auto, native, or gosh)." >&2
    exit 1
    ;;
esac

# Representative Scheme suites (1: runtime + stdlib macros, 2: arith/control/closures/vectors)
RUNTIME_SMOKE_SCM="$TMP_DIR/runtime_smoke.scm"
{
  echo '(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)'
  cat lib/core/stdlib_macros.scm tests/runtime/test_scheme_runtime.scm
} > "$RUNTIME_SMOKE_SCM"

ARITH_CONTROL_SCM="$TMP_DIR/arith_control.scm"
cat <<'EOF' > "$ARITH_CONTROL_SCM"
(!gc none) (!allow-extern #t) (!disable-pass pass-synapse-inject-safepoints)
(define (fib n)
  (if (< n 2)
      n
      (+ (fib (- n 1)) (fib (- n 2)))))
(define (fact-acc n acc)
  (if (<= n 1)
      acc
      (fact-acc (- n 1) (* acc n))))
(define (make-adder k)
  (lambda (x) (+ x k)))
(define (sum-vec v)
  (let loop ((i 0) (acc 0))
    (if (= i (vector-length v))
        acc
        (loop (+ i 1) (+ acc (vector-ref v i))))))
(define (even-odd-test n)
  (letrec ((even? (lambda (k) (if (= k 0) #t (odd? (- k 1)))))
           (odd? (lambda (k) (if (= k 0) #f (even? (- k 1))))))
    (if (even? n) 1 0)))
(define (main)
  (let* ((add5 (make-adder 5))
         (v (vector 1 2 3 4 5))
         (q (quotient 47 5))
         (r (remainder 47 5))
         (xs (list 10 20 30)))
    (+ (fib 7)
       (fact-acc 5 1)
       (add5 10)
       (sum-vec v)
       (even-odd-test 12)
       q
       r
       (car xs)
       (cadr xs))))
EOF

SAMPLES=("runtime_smoke" "arith_control")
SAMPLE_FILES=("$RUNTIME_SMOKE_SCM" "$ARITH_CONTROL_SCM")

BASE_REF="${PROTEUS_BASELINE_REF:-HEAD}"
BASE_SHA="custom"
CACHE_DIR=""
ENGINE="gosh"
PASSES_LIST=""
BASELINE_COMPILER="${PROTEUS_BASELINE_COMPILER:-}"
CANDIDATE_COMPILER="${PROTEUS_CANDIDATE_COMPILER:-}"

resolve_passes_list() {
  if [ -n "$PASSES_LIST" ]; then
    return 0
  fi
  if [ -n "${PROTEUS_PASSES:-}" ]; then
    PASSES_LIST="$PROTEUS_PASSES"
  else
    PASSES_LIST="$(make -s -C "$PROTEUS_DIR" --no-print-directory -f - print-passes <<'MK'
include Makefile
print-passes:
	@echo $(PASSES)
MK
)"
  fi
}

can_use_native_engine() {
  # 1. No explicit compiler overrides; engine request must allow native
  if [ -n "$BASELINE_COMPILER" ] || [ -n "$CANDIDATE_COMPILER" ]; then
    return 1
  fi
  if [ "$ENGINE_REQ" = "gosh" ]; then
    return 1
  fi

  # 2. BASE_REF must resolve strictly to HEAD
  local head_full base_full
  head_full="$(git -C "$ROOT_DIR" rev-parse HEAD 2>/dev/null || true)"
  base_full="$(git -C "$ROOT_DIR" rev-parse "$BASE_REF" 2>/dev/null || true)"
  if [ -z "$head_full" ] || [ -z "$base_full" ] || [ "$head_full" != "$base_full" ]; then
    return 1
  fi

  # 3. Both native compiler binaries must exist and be executable
  if [ ! -x "$PROTEUS_DIR/bin/proteus-boot" ] || [ ! -x "$PROTEUS_DIR/build/proteus-modular" ]; then
    return 1
  fi

  # 4. bin/proteus-boot must be unmodified vs HEAD and promoted at or after latest compiler commit in HEAD
  if ! git -C "$ROOT_DIR" diff --quiet HEAD -- bin/proteus-boot 2>/dev/null; then
    return 1
  fi
  resolve_passes_list
  if [ -z "$PASSES_LIST" ]; then
    return 1
  fi
  # shellcheck disable=SC2086
  for f in $PASSES_LIST; do
    if [ ! -e "$f" ]; then
      return 1
    fi
  done
  local last_passes_sha last_boot_sha
  # shellcheck disable=SC2086
  last_passes_sha="$(git -C "$ROOT_DIR" log -1 --format=%H HEAD -- $PASSES_LIST 2>/dev/null || true)"
  last_boot_sha="$(git -C "$ROOT_DIR" log -1 --format=%H HEAD -- bin/proteus-boot 2>/dev/null || true)"
  if [ -z "$last_passes_sha" ] || [ -z "$last_boot_sha" ]; then
    return 1
  fi
  if ! git -C "$ROOT_DIR" merge-base --is-ancestor "$last_passes_sha" "$last_boot_sha" 2>/dev/null; then
    return 1
  fi

  # 5. build/proteus-modular must be strictly newer than every file in PASSES_LIST
  # shellcheck disable=SC2086
  if [ -n "$(find $PASSES_LIST -newer "$PROTEUS_DIR/build/proteus-modular" -print -quit 2>/dev/null)" ]; then
    return 1
  fi

  return 0
}

if [ -n "$BASELINE_COMPILER" ]; then
  ENGINE="custom"
  CACHE_DIR=""
  CANDIDATE_COMPILER="${CANDIDATE_COMPILER:-$RUN_SCHEME build/compiler.scm}"
else
  BASE_SHA="$(git -C "$ROOT_DIR" rev-parse --short "$BASE_REF")"
  if can_use_native_engine; then
    ENGINE="native"
    BASELINE_COMPILER="$PROTEUS_DIR/bin/proteus-boot"
    CANDIDATE_COMPILER="$PROTEUS_DIR/build/proteus-modular"
    CACHE_DIR="$PROTEUS_DIR/build/scheme_no_diff_cache/${BASE_SHA}_native"
  else
    if [ "$ENGINE_REQ" = "native" ]; then
      echo "[INFO] check_scheme_no_diff: native engine preconditions not met; falling back to gosh." >&2
    fi
    ENGINE="gosh"
    CACHE_DIR="$PROTEUS_DIR/build/scheme_no_diff_cache/${BASE_SHA}_gosh"
    CANDIDATE_COMPILER="${CANDIDATE_COMPILER:-$RUN_SCHEME build/compiler.scm}"
  fi
  mkdir -p "$CACHE_DIR"
fi

ensure_baseline_compiler() {
  if [ -n "$BASELINE_COMPILER" ]; then
    return 0
  fi
  if [ -f "$TMP_DIR/baseline_compiler.scm" ]; then
    return 0
  fi
  resolve_passes_list
  : > "$TMP_DIR/baseline_compiler.scm"
  local missing_in_base=0
  for f in $PASSES_LIST; do
    if ! git -C "$ROOT_DIR" cat-file -e "${BASE_REF}:${f}" 2>/dev/null; then
      missing_in_base=1
      break
    fi
  done
  if [ "$missing_in_base" -eq 1 ]; then
    cat build/compiler.scm > "$TMP_DIR/baseline_compiler.scm"
  else
    for f in $PASSES_LIST; do
      git -C "$ROOT_DIR" show "${BASE_REF}:${f}" >> "$TMP_DIR/baseline_compiler.scm"
    done
  fi
  BASELINE_COMPILER="$RUN_SCHEME $TMP_DIR/baseline_compiler.scm"
}

run_compiler_to_file() {
  local is_native="$1"
  local compiler_cmd="$2"
  local input_scm="$3"
  local output_s="$4"
  if [ "$is_native" -eq 1 ]; then
    "$compiler_cmd" < "$input_scm" > "$output_s"
  else
    eval "$compiler_cmd" < "$input_scm" > "$output_s"
  fi
}

# Pre-build baseline compiler once before spawning parallel jobs if any cache entry is missing
need_baseline=0
if [ -z "$CACHE_DIR" ]; then
  need_baseline=1
else
  for name in "${SAMPLES[@]}"; do
    if [ ! -f "$CACHE_DIR/${name}.s" ]; then
      need_baseline=1
      break
    fi
  done
fi
if [ "$need_baseline" -eq 1 ] && [ -z "$BASELINE_COMPILER" ]; then
  ensure_baseline_compiler
fi

is_native_flag=0
if [ "$ENGINE" = "native" ]; then
  is_native_flag=1
fi

PIDS=()
BASE_FILES=()
CAND_FILES=()

for idx in "${!SAMPLES[@]}"; do
  name="${SAMPLES[$idx]}"
  input_scm="${SAMPLE_FILES[$idx]}"
  cand_s="$TMP_DIR/cand_${name}.s"
  CAND_FILES+=("$cand_s")

  if [ -n "$CACHE_DIR" ]; then
    base_s="$CACHE_DIR/${name}.s"
    BASE_FILES+=("$base_s")
    if [ ! -f "$base_s" ]; then
      (
        tmp_cache_s="$CACHE_DIR/.tmp_${name}_$$.s"
        run_compiler_to_file "$is_native_flag" "$BASELINE_COMPILER" "$input_scm" "$tmp_cache_s"
        mv -f "$tmp_cache_s" "$base_s"
      ) &
      PIDS+=("$!")
    fi
  else
    base_s="$TMP_DIR/base_${name}.s"
    BASE_FILES+=("$base_s")
    run_compiler_to_file 0 "$BASELINE_COMPILER" "$input_scm" "$base_s" &
    PIDS+=("$!")
  fi

  run_compiler_to_file "$is_native_flag" "$CANDIDATE_COMPILER" "$input_scm" "$cand_s" &
  PIDS+=("$!")
done

job_rc=0
for pid in "${PIDS[@]}"; do
  if ! wait "$pid"; then
    job_rc=1
  fi
done
if [ "$job_rc" -ne 0 ]; then
  echo "[FAIL] check_scheme_no_diff: one or more compiler jobs failed (engine=${ENGINE})." >&2
  exit 1
fi

total_diff_lines=0
for idx in "${!SAMPLES[@]}"; do
  name="${SAMPLES[$idx]}"
  base_s="${BASE_FILES[$idx]}"
  cand_s="${CAND_FILES[$idx]}"
  diff_file="$TMP_DIR/diff_${name}.patch"
  diff -u "$base_s" "$cand_s" > "$diff_file" || true
  if [ -s "$diff_file" ]; then
    diff_lines=$(wc -l < "$diff_file")
    total_diff_lines=$((total_diff_lines + diff_lines))
    echo "[DIFF] Sample '$name' produced $diff_lines diff line(s) against baseline ($BASE_SHA, engine=${ENGINE}):"
    head -n 40 "$diff_file"
  fi
done

if [ "$total_diff_lines" -gt 0 ]; then
  if [ "${ALLOW_SCHEME_CODEGEN_DIFF:-0}" = "1" ]; then
    echo "[WARN] check_scheme_no_diff: $total_diff_lines diff line(s) detected, bypassed via ALLOW_SCHEME_CODEGEN_DIFF=1."
    exit 0
  fi
  echo "[FAIL] check_scheme_no_diff: Scheme codegen changed ($total_diff_lines diff line(s)). Set ALLOW_SCHEME_CODEGEN_DIFF=1 if intentional."
  exit 1
fi

echo "[PASS] check_scheme_no_diff: 0 diff lines across ${#SAMPLES[@]} Scheme suites (baseline=${BASE_SHA}, engine=${ENGINE})."
