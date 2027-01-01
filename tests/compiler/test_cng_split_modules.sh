#!/usr/bin/env bash
set -euo pipefail

# E2E Verification Suite for Issue #1440:
# Split-module .ucng caching & cross-slab chaining (--cng-split-modules)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

if [ ! -x ./bin/proteus ] || [ ! -x ./bin/proteus-boot ]; then
  echo "[SKIP] ./bin/proteus or ./bin/proteus-boot not present"
  exit 0
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_cng_split_1440.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM
UCNG="$TMP_DIR/ucng"
mkdir -p "$UCNG"

echo "=== [test_cng_split_modules] 1/5: 3-module cross-slab calls (cold miss + warm hit) ==="
cat > "$TMP_DIR/m1.scm" <<'EOF'
(define base-offset 10)
(define (add-base x) (+ x base-offset))
EOF
cat > "$TMP_DIR/m2.scm" <<'EOF'
(define (scale-and-add x) (* 2 (add-base x)))
EOF
cat > "$TMP_DIR/main.scm" <<'EOF'
(display (scale-and-add 11))
(display " ")
(display base-offset)
(newline)
EOF

python3 - "$UCNG" "$TMP_DIR/m1.scm" "$TMP_DIR/m2.scm" "$TMP_DIR/main.scm" <<'PY'
import glob, os, subprocess, sys, time
ucng, m1, m2, main = sys.argv[1:5]
cmd = ["./bin/proteus", "--mode=cng", "--cng-split-modules", "--ucng-cache", ucng, "--stats", "-l", m1, "-l", m2, main]
for label, expect_stats in [("cold", "hits=0 misses=3"), ("warm", "hits=3 misses=0")]:
    t0 = time.monotonic()
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    dt = (time.monotonic() - t0) * 1000.0
    if r.returncode != 0 or r.stdout.strip() != "42 10" or expect_stats not in r.stderr:
        print(f"FAIL ({label}): rc={r.returncode} stdout={r.stdout!r} stderr={r.stderr!r}", file=sys.stderr)
        sys.exit(1)
    print(f"  [PASS] 3-module {label}: {dt:.1f} ms ({expect_stats}, stdout='42 10')")
n_ucng = len(glob.glob(os.path.join(ucng, "*.ucng")))
n_exp = len(glob.glob(os.path.join(ucng, "*.ucng.exp")))
if n_ucng != 3 or n_exp != 2:
    print(f"FAIL: expected 3 .ucng and 2 .ucng.exp files, got {n_ucng} and {n_exp}", file=sys.stderr)
    sys.exit(1)
PY

echo "=== [test_cng_split_modules] 2/5: Upstream mutation invalidates downstream cache ==="
sed -i 's/10/20/' "$TMP_DIR/m1.scm"
out_mut="$(./bin/proteus --mode=cng --cng-split-modules --ucng-cache "$UCNG" --stats -l "$TMP_DIR/m1.scm" -l "$TMP_DIR/m2.scm" "$TMP_DIR/main.scm" 2>"$TMP_DIR/mut.err")"
if [ "$out_mut" != "62 20" ] || ! grep -q 'hits=0 misses=3' "$TMP_DIR/mut.err"; then
  echo "FAIL: upstream mutation did not invalidate downstream cache (out='$out_mut', err='$(cat "$TMP_DIR/mut.err")')" >&2
  exit 1
fi
echo "  [PASS] Upstream edit invalidated all downstream slabs (stdout='62 20', hits=0 misses=3)"

echo "=== [test_cng_split_modules] 3/5: Unresolved cross-module symbol rejected Fail-Closed ==="
cat > "$TMP_DIR/bad_main.scm" <<'EOF'
(display (nonexistent-cross-slab-fn 1))
(newline)
EOF
if ./bin/proteus --mode=cng --cng-split-modules --ucng-cache "$UCNG" -l "$TMP_DIR/m1.scm" "$TMP_DIR/bad_main.scm" >/dev/null 2>&1; then
  echo "FAIL: unresolved cross-module symbol should fail closed" >&2
  exit 1
fi
echo "  [PASS] Unresolved cross-module symbol rejected Fail-Closed"

echo "=== [test_cng_split_modules] 4/5: CWE-400 cumulative slab count bound (>32) ==="
many_args=()
for i in $(seq 1 33); do
  p="$TMP_DIR/s_${i}.scm"
  echo "(define v_${i} ${i})" > "$p"
  if [ "$i" -lt 33 ]; then
    many_args+=(-l "$p")
  else
    many_args+=("$p")
  fi
done
if ./bin/proteus --mode=cng --cng-split-modules --ucng-cache "$UCNG" "${many_args[@]}" >"$TMP_DIR/cwe400.out" 2>"$TMP_DIR/cwe400.err"; then
  echo "FAIL: >32 split modules should be rejected (CWE-400)" >&2
  exit 1
fi
if ! grep -q 'CWE-400' "$TMP_DIR/cwe400.err"; then
  echo "FAIL: expected CWE-400 diagnostic, got: $(cat "$TMP_DIR/cwe400.err")" >&2
  exit 1
fi
echo "  [PASS] Rejected 33 chained slabs (CWE-400)"

echo "=== [test_cng_split_modules] 5/5: Expanded Nanopass DSL split-module execution ==="
cat > "$TMP_DIR/dsl_m1.scm" <<'EOF'
(define-macro (ignored-host-only x) x)
(define (make-mem-check-from-clauses name clauses) (cons name clauses))
(define (register-mem-check! spec) spec)
(define-mem-check mem-check:split-demo (:cwe "CWE-121"))
(define (get-split-demo-tag) (if (eq? (car mem-check:split-demo) 'mem-check:split-demo) "ok" "bad"))
EOF
cat > "$TMP_DIR/dsl_main.scm" <<'EOF'
(display (get-split-demo-tag))
(newline)
EOF
./bin/proteus-boot --expand-dsl "$TMP_DIR/dsl_m1.scm" -o "$TMP_DIR/dsl_m1_exp.scm"
./bin/proteus-boot --expand-dsl "$TMP_DIR/dsl_main.scm" -o "$TMP_DIR/dsl_main_exp.scm"
out_dsl_cold="$(./bin/proteus --mode=cng --cng-split-modules --ucng-cache "$UCNG" --stats -l "$TMP_DIR/dsl_m1_exp.scm" "$TMP_DIR/dsl_main_exp.scm" 2>"$TMP_DIR/dsl1.err")"
out_dsl_warm="$(./bin/proteus --mode=cng --cng-split-modules --ucng-cache "$UCNG" --stats -l "$TMP_DIR/dsl_m1_exp.scm" "$TMP_DIR/dsl_main_exp.scm" 2>"$TMP_DIR/dsl2.err")"
if [ "$out_dsl_cold" != "ok" ] || [ "$out_dsl_warm" != "ok" ] || ! grep -q 'hits=2 misses=0' "$TMP_DIR/dsl2.err"; then
  echo "FAIL: expanded DSL split-module failed (cold='$out_dsl_cold' warm='$out_dsl_warm' err='$(cat "$TMP_DIR/dsl2.err")')" >&2
  exit 1
fi
echo "  [PASS] Expanded DSL split-module cold/warm passed (hits=2 misses=0)"

echo "[PASS] test_cng_split_modules (all 5 groups verified)"
