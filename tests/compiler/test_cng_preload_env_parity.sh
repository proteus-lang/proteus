#!/usr/bin/env bash
# ==============================================================================
# Regression Suite: Issue #1436
# Verifies:
#   1. -l preload + --cng-whole-module --ucng-cache: miss -> hit -> invalidation
#      on -l file edit & file reorder.
#   2. cond-expand + (import (srfi 170)) current-directory resolution under
#      --mode=cng (non-whole-module), proteus-vm --load-ubc, and proteus --load-ubc.
#   3. bin/proteus-vm UTF-8 substring & string-copy parity with proteus CNG.
#   4. bin/proteus-vm -l verify_markdown_links_core.scm on docs/AI_AGENT_GUIDE.md
#      exits 0 with 0 false-positive MD-LINK-001 errors.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$PROTEUS_DIR"

TMP_DIR="$PROTEUS_DIR/build/test_cng_preload_1436_$$"
CACHE_DIR="$TMP_DIR/ucng_cache"
mkdir -p "$TMP_DIR" "$CACHE_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
TOTAL=0

check() {
  local name="$1"
  shift
  TOTAL=$((TOTAL + 1))
  if "$@"; then
    echo "  [PASS] $name"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $name" >&2
    exit 1
  fi
}

assert_eq() {
  local name="$1"
  local expected="$2"
  local actual="$3"
  TOTAL=$((TOTAL + 1))
  if [ "$expected" = "$actual" ]; then
    echo "  [PASS] $name"
    PASS=$((PASS + 1))
  else
    echo "  [FAIL] $name: expected=[$expected] actual=[$actual]" >&2
    exit 1
  fi
}

echo "=== [test_cng_preload_env_parity] Verifying Issue #1436 ==="

# 1. -l preload + --cng-whole-module --ucng-cache (miss -> hit -> stale/miss)
cat > "$TMP_DIR/lib_a.scm" <<'EOF'
(define (val-a) 10)
EOF
cat > "$TMP_DIR/lib_b.scm" <<'EOF'
(define (val-b) 32)
EOF
cat > "$TMP_DIR/main_ab.scm" <<'EOF'
(display (+ (val-a) (val-b)))
(newline)
EOF

LOG1="$TMP_DIR/run1.err"
OUT1="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$CACHE_DIR" --stats \
  -l "$TMP_DIR/lib_a.scm" -l "$TMP_DIR/lib_b.scm" "$TMP_DIR/main_ab.scm" 2>"$LOG1")"
assert_eq "1.1 -l + ucng-cache miss output == 42" "42" "$OUT1"
check "1.2 first run reports ucng-cache=miss" grep -q 'ucng-cache=miss' "$LOG1"

LOG2="$TMP_DIR/run2.err"
OUT2="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$CACHE_DIR" --stats \
  -l "$TMP_DIR/lib_a.scm" -l "$TMP_DIR/lib_b.scm" "$TMP_DIR/main_ab.scm" 2>"$LOG2")"
assert_eq "1.3 -l + ucng-cache hit output == 42" "42" "$OUT2"
check "1.4 second run reports ucng-cache=hit" grep -q 'ucng-cache=hit' "$LOG2"

# Reordering -l files must not hit the previous cache entry
LOG_REORD="$TMP_DIR/run_reord.err"
OUT_REORD="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$CACHE_DIR" --stats \
  -l "$TMP_DIR/lib_b.scm" -l "$TMP_DIR/lib_a.scm" "$TMP_DIR/main_ab.scm" 2>"$LOG_REORD")"
assert_eq "1.5 reordered -l output == 42" "42" "$OUT_REORD"
check "1.6 reordered -l causes ucng-cache=miss" grep -q 'ucng-cache=miss' "$LOG_REORD"

# Editing -l file must invalidate cache
cat > "$TMP_DIR/lib_a.scm" <<'EOF'
(define (val-a) 100)
EOF
LOG3="$TMP_DIR/run3.err"
OUT3="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$CACHE_DIR" --stats \
  -l "$TMP_DIR/lib_a.scm" -l "$TMP_DIR/lib_b.scm" "$TMP_DIR/main_ab.scm" 2>"$LOG3")"
assert_eq "1.7 modified -l invalidates cache and outputs 132" "132" "$OUT3"
check "1.8 modified -l reports ucng-cache=miss" grep -q 'ucng-cache=miss' "$LOG3"

# Real verify_markdown_links tool with -l + --ucng-cache (persists .ucng slab; script calls (exit 0))
VML_CACHE="$TMP_DIR/vml_cache"
mkdir -p "$VML_CACHE"
VML_OUT1="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$VML_CACHE" \
  -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm \
  --paths docs/AI_AGENT_GUIDE.md)"
check "1.9 verify_markdown_links -l ucng-cache run 1 passes" \
  grep -q '^\[PASS\] Markdown link audit passed (1 files, 0 errors)' <<< "$VML_OUT1"
UCNG_CNT1="$(find "$VML_CACHE" -maxdepth 1 -name '*.ucng' | wc -l | tr -d ' ')"
assert_eq "1.10 verify_markdown_links -l ucng-cache persisted 1 .ucng slab" "1" "$UCNG_CNT1"
UCNG_MTIME1="$(stat -c '%i:%Y' "$VML_CACHE"/*.ucng)"

VML_OUT2="$(./bin/proteus --mode=cng --cng-whole-module --ucng-cache "$VML_CACHE" \
  -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm \
  --paths docs/AI_AGENT_GUIDE.md)"
check "1.11 verify_markdown_links -l ucng-cache run 2 passes" \
  grep -q '^\[PASS\] Markdown link audit passed (1 files, 0 errors)' <<< "$VML_OUT2"
UCNG_MTIME2="$(stat -c '%i:%Y' "$VML_CACHE"/*.ucng)"
assert_eq "1.12 verify_markdown_links -l ucng-cache reused same .ucng slab" "$UCNG_MTIME1" "$UCNG_MTIME2"

# 2. cond-expand + (import (srfi 170)) current-directory parity
cat > "$TMP_DIR/srfi170_core.scm" <<'EOF'
(cond-expand
  (gauche (use scheme.base))
  (else (import (scheme base) (scheme write) (srfi 170))))
(define (get-cwd-len)
  (string-length (current-directory)))
EOF
cat > "$TMP_DIR/srfi170_main.scm" <<'EOF'
(display (if (> (get-cwd-len) 0) "CWD-OK" "CWD-BAD"))
(newline)
EOF

assert_eq "2.1 --mode=cng resolves current-directory via cond-expand import" \
  "CWD-OK" \
  "$(./bin/proteus --mode=cng -l "$TMP_DIR/srfi170_core.scm" "$TMP_DIR/srfi170_main.scm")"

./bin/proteus-vm --emit-ubc "$TMP_DIR/srfi170.ubc" \
  -l "$TMP_DIR/srfi170_core.scm" "$TMP_DIR/srfi170_main.scm"
assert_eq "2.2 proteus-vm --load-ubc resolves current-directory" \
  "CWD-OK" \
  "$(./bin/proteus-vm --load-ubc "$TMP_DIR/srfi170.ubc")"
assert_eq "2.3 proteus --load-ubc resolves current-directory" \
  "CWD-OK" \
  "$(./bin/proteus --load-ubc "$TMP_DIR/srfi170.ubc")"

# 3. UTF-8 substring & string-copy code-point semantics in bin/proteus-vm (R7RS §6.7)
UTF8_EXPR='(let ((s "設計仕様: [a](b)"))
  (display (list (string-length s)
                 (substring s 0 6)
                 (string-ref s 6)
                 (substring s 6 12)
                 (substring s 12 12)
                 (string-copy s 2 5)
                 (string-copy s 6)))
  (newline))'
VM_UTF8="$(./bin/proteus-vm -e "$UTF8_EXPR")"
EXPECTED_UTF8='(12 設計仕様:  [ [a](b)  仕様: [a](b))'
assert_eq "3.1 VM UTF-8 substring/string-copy uses code-point offsets" "$EXPECTED_UTF8" "$VM_UTF8"

# Out-of-range substring must fail closed
BAD_RC=0
./bin/proteus-vm -e '(substring "設計" 0 3)' >/dev/null 2>&1 || BAD_RC=$?
check "3.2 VM UTF-8 substring out-of-range fails closed" test "$BAD_RC" -ne 0

# 4. bin/proteus-vm verify_markdown_links zero false positives on docs/AI_AGENT_GUIDE.md & full repo
VML_VM_OUT="$(./bin/proteus-vm -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm \
  --paths docs/AI_AGENT_GUIDE.md 2>&1)"
check "4.1 proteus-vm verify_markdown_links passes on docs/AI_AGENT_GUIDE.md" \
  grep -q '^\[PASS\] Markdown link audit passed (1 files, 0 errors)' <<< "$VML_VM_OUT"
VML_VM_ALL="$(./bin/proteus-vm -l scripts/verify_markdown_links_core.scm scripts/verify_markdown_links.scm \
  --check 2>&1)"
check "4.2 proteus-vm verify_markdown_links --check passes on full repo" \
  grep -qE '^\[PASS\] Markdown link audit passed \([0-9]+ files, 0 errors\)' <<< "$VML_VM_ALL"

echo "=== [PASS] test_cng_preload_env_parity: ${PASS}/${TOTAL} checks passed ==="
