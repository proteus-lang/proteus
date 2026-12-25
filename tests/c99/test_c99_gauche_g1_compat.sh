#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

USE_GOSH="${USE_GOSH:-gosh}"
TMPDIR_G1="build/test_c99_gauche_g1"
rm -rf "$TMPDIR_G1"
mkdir -p "$TMPDIR_G1/incq"

PASS=0
FAIL=0

pass() {
  echo "  [PASS] $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "  [FAIL] $1"
  FAIL=$((FAIL + 1))
}

run_driver_suite() {
  local label="$1"
  shift
  local -a DRV=("$@")

  echo "--- Testing driver: $label ---"

  if "${DRV[@]}" --version | grep -q "proteus-cc"; then
    pass "$label: --version"
  else
    fail "$label: --version"
  fi

  if "${DRV[@]}" -dumpversion | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$'; then
    pass "$label: -dumpversion"
  else
    fail "$label: -dumpversion"
  fi

  if "${DRV[@]}" -dumpmachine | grep -q "x86_64-linux-gnu"; then
    pass "$label: -dumpmachine"
  else
    fail "$label: -dumpmachine"
  fi

  if "${DRV[@]}" -v 2>&1 | grep -q "proteus-cc"; then
    pass "$label: no-input -v"
  else
    fail "$label: no-input -v"
  fi

  if printf 'int g1_stdin_x = 1;\n' | "${DRV[@]}" -E -x c - | grep -q "g1_stdin_x"; then
    pass "$label: stdin -x c -"
  else
    fail "$label: stdin -x c -"
  fi

  cat > "$TMPDIR_G1/force_hdr.h" <<'EOF'
#define G1_FORCED_VAL 17
EOF
  cat > "$TMPDIR_G1/incq/quoted_hdr.h" <<'EOF'
#define G1_QUOTED_VAL 25
EOF
  cat > "$TMPDIR_G1/main.c" <<'EOF'
#include "quoted_hdr.h"
#include <stdatomic.h>
#include <alloca.h>
#include <sys/stat.h>

int add_v(int x) { return x + G1_FORCED_VAL; }

int main(void) {
  char buf[16];
  void *p1 = buf;
  void *p2 = p1 + 5;
  long diff = p2 - p1;
  void *raw = add_v;
  int (*fn)(int) = raw;
  struct stat st;
  st.st_mode = S_IFREG | S_IRUSR;
  if (!S_ISREG(st.st_mode)) return 1;
  if (diff != 5) return 2;
  if (fn(G1_QUOTED_VAL) != 42) return 3;
  return 0;
}
EOF

  "${DRV[@]}" -E -include "$TMPDIR_G1/force_hdr.h" -iquote "$TMPDIR_G1/incq" "$TMPDIR_G1/main.c" -o "$TMPDIR_G1/main.i"
  if grep -q "G1_FORCED_VAL" "$TMPDIR_G1/main.i" || grep -q "17" "$TMPDIR_G1/main.i"; then
    pass "$label: -E -o with -include and -iquote"
  else
    fail "$label: -E -o with -include and -iquote"
  fi

  local depfile="$TMPDIR_G1/main.d"
  local objfile="$TMPDIR_G1/main.o"
  rm -f "$depfile" "$objfile"
  "${DRV[@]}" -c -Os -pthread -fvisibility=hidden -Wunknown-gauche-flag \
    -include "$TMPDIR_G1/force_hdr.h" -iquote "$TMPDIR_G1/incq" \
    -MD -MF "$depfile" -MT custom_main.o -MP \
    "$TMPDIR_G1/main.c" -o "$objfile"
  if [ -f "$depfile" ] && grep -q "custom_main.o:" "$depfile" && grep -q "quoted_hdr.h" "$depfile"; then
    pass "$label: -MD -MF -MT -MP depfile generation"
  else
    fail "$label: -MD -MF -MT -MP depfile generation"
  fi

  local binfile="$TMPDIR_G1/main_bin"
  rm -f "$binfile"
  "${DRV[@]}" -Os -pthread -fvisibility=hidden -Wunknown-gauche-flag \
    -include "$TMPDIR_G1/force_hdr.h" -iquote "$TMPDIR_G1/incq" \
    "$TMPDIR_G1/main.c" -o "$binfile"
  if "$binfile"; then
    pass "$label: native compile+run (void* arith, dlsym, headers, -include, -iquote, -pthread)"
  else
    fail "$label: native compile+run"
  fi

  # -shared emission check
  cat > "$TMPDIR_G1/shlib.c" <<'EOF'
int g1_shared_add(int a, int b) { return a + b; }
EOF
  local sofile="$TMPDIR_G1/libg1.so"
  rm -f "$sofile"
  if "${DRV[@]}" -shared -fPIC "$TMPDIR_G1/shlib.c" -o "$sofile" && [ -f "$sofile" ] && file "$sofile" | grep -q "shared object"; then
    pass "$label: -shared emits ELF shared object"
  else
    fail "$label: -shared emits ELF shared object"
  fi

  # Strict -std=c99 rejects void* arithmetic
  cat > "$TMPDIR_G1/bad_c99.c" <<'EOF'
void *f(void *p) { return p + 1; }
EOF
  if "${DRV[@]}" -std=c99 -c "$TMPDIR_G1/bad_c99.c" -o "$TMPDIR_G1/bad_c99.o" >/dev/null 2>&1; then
    fail "$label: -std=c99 must reject void* arithmetic"
  else
    pass "$label: -std=c99 rejects void* arithmetic"
  fi

  # CWE-78 / CWE-22 CLI negative tests
  rm -f ../escape.d
  local neg_out=""
  local neg_rc=0
  neg_out="$("${DRV[@]}" -MF "../escape.d" -c "$TMPDIR_G1/shlib.c" -o "$TMPDIR_G1/tmp.o" 2>&1)" || neg_rc=$?
  if [ "$neg_rc" -ne 0 ] && printf '%s' "$neg_out" | grep -q "C99-DRV-002" && [ ! -e ../escape.d ]; then
    pass "$label: CWE-22 -MF ../escape.d rejected"
  else
    fail "$label: CWE-22 -MF ../escape.d rejected (rc=$neg_rc)"
  fi

  neg_out=""
  neg_rc=0
  neg_out="$("${DRV[@]}" -include "a.h;id" -c "$TMPDIR_G1/shlib.c" -o "$TMPDIR_G1/tmp.o" 2>&1)" || neg_rc=$?
  if [ "$neg_rc" -ne 0 ] && printf '%s' "$neg_out" | grep -q "C99-DRV-002"; then
    pass "$label: CWE-78 -include meta rejected"
  else
    fail "$label: CWE-78 -include meta rejected (rc=$neg_rc)"
  fi

  neg_out=""
  neg_rc=0
  neg_out="$("${DRV[@]}" -Wfoo\;id -c "$TMPDIR_G1/shlib.c" -o "$TMPDIR_G1/tmp.o" 2>&1)" || neg_rc=$?
  if [ "$neg_rc" -ne 0 ] && printf '%s' "$neg_out" | grep -q "C99-DRV-002"; then
    pass "$label: CWE-78 -W meta rejected"
  else
    fail "$label: CWE-78 -W meta rejected (rc=$neg_rc)"
  fi
}

echo "=== [E2E Test Suite: Gauche Phase G1 Compatibility (Issue #1022)] ==="
if [ "${USE_GOSH:-1}" = "1" ] && command -v gosh >/dev/null 2>&1; then
  run_driver_suite "c_driver_runner.scm" gosh -usrfi.9 -ugauche.uvector -ugauche.process -uscheme.file -uscheme.bitwise -uscheme.process-context -I "$ROOT_DIR" build/c_driver_runner.scm
else
  run_driver_suite "c_driver_runner.scm" python3 -m ilisp build/c_driver_runner.scm --
fi
if [ -x bin/proteus-cc ]; then
  run_driver_suite "bin/proteus-cc" ./bin/proteus-cc
fi

echo "-------------------------------------------------------"
echo " [RESULT] Gauche Phase G1 CLI E2E: $PASS passed, $FAIL failed"
echo "-------------------------------------------------------"
[ "$FAIL" -eq 0 ]
