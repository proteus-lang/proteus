#!/usr/bin/env bash
set -euo pipefail

# =======================================================================
# E2E Test: Guest Dual Source Span -> ELF64 DWARF & Runtime Stack Unwind
# Issue #1142
# =======================================================================

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

PROTEUS="${PROTEUS:-bin/proteus}"
if [ ! -x "$PROTEUS" ]; then
    PROTEUS="build/proteus-modular"
fi

INTERP="examples/dsl/mini_rules/rules_interp.scm"
GRAMMAR="examples/dsl/mini_rules/rules.peg"

TMPDIR="$(mktemp -d "${TMPDIR:-/tmp}/proteus_dwarf_e2e.XXXXXX")"
trap 'rm -rf "$TMPDIR"' EXIT

# Copy paths into relative build/ dir so CWE-22 path checks pass cleanly
REL_DIR="build/test_guest_dwarf_e2e_$$"
mkdir -p "$REL_DIR"
trap 'rm -rf "$TMPDIR" "$REL_DIR"' EXIT

echo "=== [E2E Test: Guest Dual Source Span DWARF & Stack Unwinding (#1142)] ==="

# -----------------------------------------------------------------------
# Case 1: Multi-line mini_rules compiled with -g -> DWARF decodedline & info
# -----------------------------------------------------------------------
RULE1="$REL_DIR/test_multiline_rule.rules"
BIN1="$REL_DIR/test_guest_dwarf_bin"
cat > "$RULE1" << 'EOF'
(status >= 500 && latency > 200) ?
  2 :
  (port == 22 && is_external == 1) ? 1 : 0
EOF

"$PROTEUS" cogen -g "$INTERP" --grammar "$GRAMMAR" --input "$RULE1" -o "$BIN1"

check_exit() {
    local label="$1"
    local expected="$2"
    shift 2
    set +e
    "$@" >/dev/null 2>&1
    local got=$?
    set -e
    if [ "$got" -ne "$expected" ]; then
        echo "[FAIL] $label: expected exit $expected, got $got"
        exit 1
    fi
    echo "  [OK] $label -> exit $got"
}

check_exit "ALLOW (200 50 443 1)" 0 "$BIN1" 200 50 443 1
check_exit "DROP (200 50 22 1)"   1 "$BIN1" 200 50 22 1
check_exit "ALERT (503 250 443 1)" 2 "$BIN1" 503 250 443 1

if command -v readelf >/dev/null 2>&1; then
    DECODED="$(readelf --debug-dump=decodedline "$BIN1" 2>&1)"
    INFO="$(readelf --debug-dump=info "$BIN1" 2>&1)"
    if echo "$DECODED" | grep -qi "Warning:"; then
        echo "[FAIL] readelf decodedline emitted warnings:"
        echo "$DECODED"
        exit 1
    fi
    if echo "$INFO" | grep -qi "Warning:"; then
        echo "[FAIL] readelf info emitted warnings:"
        echo "$INFO"
        exit 1
    fi
    echo "$DECODED" | grep -q "test_multiline_rule.rules" || {
        echo "[FAIL] decodedline missing guest file test_multiline_rule.rules:"
        echo "$DECODED"
        exit 1
    }
    if echo "$DECODED" | grep -q "stdin.scm"; then
        echo "[FAIL] decodedline unexpectedly contains stdin.scm"
        exit 1
    fi
    echo "$INFO" | grep -q "test_multiline_rule.rules" || {
        echo "[FAIL] debug_info missing guest file test_multiline_rule.rules:"
        echo "$INFO"
        exit 1
    }
    DISTINCT_LINES="$(echo "$DECODED" | awk '/test_multiline_rule\.rules/{print $2}' | sort -u | wc -l)"
    if [ "$DISTINCT_LINES" -lt 2 ]; then
        echo "[FAIL] expected >= 2 distinct guest lines in decodedline, got $DISTINCT_LINES:"
        echo "$DECODED"
        exit 1
    fi
    echo "  [OK] readelf decodedline/info verified ($DISTINCT_LINES distinct guest lines, 0 warnings)"
else
    echo "  [SKIP] readelf not installed"
fi

# -----------------------------------------------------------------------
# Case 2: Runtime division-by-zero in -g compiled guest rule -> guest trace
# -----------------------------------------------------------------------
RULE2="$REL_DIR/test_divzero_rule.rules"
BIN2="$REL_DIR/test_guest_unwind_bin"
cat > "$RULE2" << 'EOF'
(status >= 500) ?
  (status / latency) :
  0
EOF

"$PROTEUS" cogen -g "$INTERP" --grammar "$GRAMMAR" --input "$RULE2" -o "$BIN2"

check_exit "divzero valid (503 250)" 2 "$BIN2" 503 250
check_exit "divzero skip (200 0)"    0 "$BIN2" 200 0

set +e
ERR_OUT="$("$BIN2" 503 0 2>&1 >/dev/null)"
ERR_RC=$?
set -e
echo "  [info] faulting exit=$ERR_RC"
echo "$ERR_OUT" | sed 's/^/    /'
if [ "$ERR_RC" -eq 0 ] || [ "$ERR_RC" -eq 139 ]; then
    echo "[FAIL] expected clean non-zero error exit (not 0 or SIGSEGV/139), got $ERR_RC"
    exit 1
fi
echo "$ERR_OUT" | grep -q "Guest stack trace (most recent call first):" || {
    echo "[FAIL] missing guest stack trace header"
    exit 1
}
echo "$ERR_OUT" | grep -q "test_divzero_rule.rules:2:" || {
    echo "[FAIL] missing guest source line 2 in stack trace"
    exit 1
}
echo "$ERR_OUT" | grep -q "\[via examples/dsl/mini_rules/rules_interp.scm:" || {
    echo "[FAIL] missing [via interp] context in stack trace"
    exit 1
}
echo "  [OK] runtime guest stack trace unwind verified"

# -----------------------------------------------------------------------
# Case 3: Non-debug build emits NO .debug_line section
# -----------------------------------------------------------------------
BIN3="$REL_DIR/test_guest_nodebug_bin"
"$PROTEUS" cogen "$INTERP" --grammar "$GRAMMAR" --input "$RULE1" -o "$BIN3"
check_exit "nodebug ALERT (503 250 443 1)" 2 "$BIN3" 503 250 443 1
if command -v readelf >/dev/null 2>&1; then
    if readelf -S "$BIN3" 2>/dev/null | grep -q "\.debug_line"; then
        echo "[FAIL] non-debug build unexpectedly emitted .debug_line"
        exit 1
    fi
    echo "  [OK] non-debug build omits .debug_line"
fi

echo "[PASS] Guest Dual Source Span DWARF & Stack Unwind E2E passed (3/3)!"
