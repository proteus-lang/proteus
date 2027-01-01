#!/usr/bin/env bash
set -euo pipefail

# Regression Suite for Issue #1441:
# Re-intern quoted symbol literals from .ucng.sym sidecar on warm reload
# so display/write/symbol->string/eq? match identically between Cold & Warm runs.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

if [ ! -x ./bin/proteus ]; then
  echo "[SKIP] ./bin/proteus not present"
  exit 0
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_ucng_sym_1441.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM
UCNG="$TMP_DIR/ucng"
mkdir -p "$UCNG"

echo "=== [test_ucng_symbol_reintern] 1/4: Minimal repro (Cold == Warm) ==="
cat > "$TMP_DIR/min.scm" <<'EOF'
(display (quote mem-check:demo-bounds))
(newline)
EOF
cold_min="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$UCNG" "$TMP_DIR/min.scm")"
warm_min="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$UCNG" "$TMP_DIR/min.scm")"
if [ "$cold_min" != "mem-check:demo-bounds" ] || [ "$warm_min" != "mem-check:demo-bounds" ]; then
  echo "FAIL: minimal repro mismatch (cold='$cold_min', warm='$warm_min')" >&2
  exit 1
fi
echo "  [PASS] Cold='$cold_min' Warm='$warm_min'"

echo "=== [test_ucng_symbol_reintern] 2/4: display/write/symbol->string/eq? parity ==="
cat > "$TMP_DIR/parity.scm" <<'EOF'
(define s1 (quote mem-check:demo-bounds))
(define s2 (quote ns::alpha/beta))
(define s3 (quote custom-sym-1441))
(display s1) (display "|")
(write s2) (display "|")
(display (symbol->string s3)) (display "|")
(display (eq? s1 (quote mem-check:demo-bounds)))
(newline)
EOF
cold_p="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$UCNG" "$TMP_DIR/parity.scm")"
warm_p="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$UCNG" "$TMP_DIR/parity.scm")"
expected_p="mem-check:demo-bounds|ns::alpha/beta|custom-sym-1441|#t"
if [ "$cold_p" != "$expected_p" ] || [ "$warm_p" != "$expected_p" ]; then
  echo "FAIL: parity mismatch (cold='$cold_p', warm='$warm_p', expected='$expected_p')" >&2
  exit 1
fi
echo "  [PASS] Cold == Warm == '$expected_p'"

echo "=== [test_ucng_symbol_reintern] 3/4: --emit-ucng / --load-ucng & --cng-split-modules ==="
./bin/proteus --mode=cng --emit-ucng "$TMP_DIR/emit.ucng" "$TMP_DIR/min.scm"
if [ ! -f "$TMP_DIR/emit.ucng.sym" ]; then
  echo "FAIL: expected emit.ucng.sym sidecar to be created" >&2
  exit 1
fi
load_out="$(./bin/proteus --mode=cng --load-ucng "$TMP_DIR/emit.ucng")"
if [ "$load_out" != "mem-check:demo-bounds" ]; then
  echo "FAIL: --load-ucng printed '$load_out' instead of 'mem-check:demo-bounds'" >&2
  exit 1
fi

cat > "$TMP_DIR/sm1.scm" <<'EOF'
(define (get-tag) (quote mem-check:split-1441))
EOF
cat > "$TMP_DIR/sm2.scm" <<'EOF'
(display (get-tag))
(newline)
EOF
sm_cold="$(./bin/proteus --mode=cng --cng-split-modules --ucng-cache "$UCNG" -l "$TMP_DIR/sm1.scm" "$TMP_DIR/sm2.scm")"
sm_warm="$(./bin/proteus --mode=cng --cng-split-modules --ucng-cache "$UCNG" -l "$TMP_DIR/sm1.scm" "$TMP_DIR/sm2.scm")"
if [ "$sm_cold" != "mem-check:split-1441" ] || [ "$sm_warm" != "mem-check:split-1441" ]; then
  echo "FAIL: split-module symbol mismatch (cold='$sm_cold', warm='$sm_warm')" >&2
  exit 1
fi
echo "  [PASS] --emit-ucng/--load-ucng and --cng-split-modules Cold/Warm parity verified"

echo "=== [test_ucng_symbol_reintern] 4/4: Corrupt .ucng.sym Fail-Closed & cache recovery ==="
printf '999999\tbad\n' > "$TMP_DIR/emit.ucng.sym"
if ./bin/proteus --mode=cng --load-ucng "$TMP_DIR/emit.ucng" >/dev/null 2>&1; then
  echo "FAIL: --load-ucng accepted corrupt .ucng.sym sidecar" >&2
  exit 1
fi
echo "  [PASS] --load-ucng rejected corrupt .ucng.sym (CWE-400 Fail-Closed)"

for f in "$UCNG"/*.ucng.sym; do
  printf '999999\tbad\n' > "$f"
done
rec_out="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$UCNG" "$TMP_DIR/min.scm")"
if [ "$rec_out" != "mem-check:demo-bounds" ]; then
  echo "FAIL: --ucng-cache failed to recover from corrupt .ucng.sym (got '$rec_out')" >&2
  exit 1
fi
echo "  [PASS] --ucng-cache safely recompiled on corrupt .ucng.sym"

echo "[PASS] test_ucng_symbol_reintern (all 4 groups verified)"
