#!/usr/bin/env bash
# =======================================================================
# Issue #1244: -fPIC (GOTPCREL), .rodata Relative JT & -shared E2E Suite
# Verifies with bin/proteus-cc:
#   1. Cross-.so global read/write, function pointer equality, and dense
#      16-case switch PIC jump table across libpic_a.so and libpic_b.so.
#   2. ELF relocation hygiene: R_X86_64_REX_GOTPCRELX & R_X86_64_PLT32
#      in .o; 0 TEXTREL, valid SONAME, and 0 implicit RPATH in .so.
#   3. Symbol interposition (LD_PRELOAD overriding exported fn & global).
#   4. Dynamic loading via dlopen / dlsym of a proteus-cc -fPIC -shared
#      plugin.
#   5. CWE-78 / CWE-22 CLI rejection on malformed -Wl, and -o flags.
# =======================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

TMPDIR_G5="build/test_c99_fpic_shared"
rm -rf "$TMPDIR_G5"
mkdir -p "$TMPDIR_G5"
trap 'rm -rf "$TMPDIR_G5"' EXIT

CC_BIN="$ROOT_DIR/bin/proteus-cc"
if [ ! -x "$CC_BIN" ]; then
  echo "ERROR: $CC_BIN not found or not executable" >&2
  exit 1
fi

SYS_INCS=(-isystem /usr/include/x86_64-linux-gnu -isystem /usr/include)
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

echo "=== [E2E Test Suite: -fPIC / GOTPCREL / -shared (Issue #1244)] ==="

# 1. Build libpic_a.so & libpic_b.so with bin/proteus-cc -fPIC -shared
cat > "$TMPDIR_G5/pic_a.c" <<'EOF'
int pic_global = 100;

static int local_secret = 7;

static int local_helper(int x) {
  return x + local_secret;
}

int pic_add(int x) {
  return x + pic_global + local_helper(0);
}

int pic_switch(int k) {
  switch (k) {
    case 0: return 100; case 1: return 101; case 2: return 102; case 3: return 103;
    case 4: return 104; case 5: return 105; case 6: return 106; case 7: return 107;
    case 8: return 108; case 9: return 109; case 10: return 110; case 11: return 111;
    case 12: return 112; case 13: return 113; case 14: return 114; case 15: return 115;
    default: return -9;
  }
}

int (*pic_get_local_fn(void))(int) {
  return local_helper;
}
EOF

cat > "$TMPDIR_G5/pic_b.c" <<'EOF'
extern int pic_global;
extern int pic_add(int x);
extern int pic_switch(int k);

int b_compute(int x) {
  pic_global += 5;
  return pic_add(x) + pic_switch(x & 15);
}

int (*b_get_pic_add_ptr(void))(int) {
  return pic_add;
}
EOF

cat > "$TMPDIR_G5/pic_main.c" <<'EOF'
#include <dlfcn.h>
#include <stdio.h>

extern int pic_global;
extern int pic_add(int x);
extern int pic_switch(int k);
extern int (*pic_get_local_fn(void))(int);
extern int b_compute(int x);
extern int (*b_get_pic_add_ptr(void))(int);

int main(void) {
  /* Cross-.so global mutation & call */
  int r = b_compute(3); /* pic_global: 100->105, pic_add(3)=115, pic_switch(3)=103 => 218 */
  if (pic_global != 105) { fprintf(stderr, "pic_global=%d\n", pic_global); return 1; }
  if (r != 218) { fprintf(stderr, "b_compute=%d\n", r); return 2; }

  /* Function pointer equality across .so via GOT */
  if (b_get_pic_add_ptr() != pic_add) return 3;

  /* Static helper stays valid and non-interposed */
  int (*lf)(int) = pic_get_local_fn();
  if (lf(5) != 12) return 4;

  /* Verify all 16 switch cases + default */
  for (int i = 0; i < 16; i++) {
    if (pic_switch(i) != 100 + i) return 5;
  }
  if (pic_switch(99) != -9) return 6;
  return 0;
}
EOF

"$CC_BIN" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMPDIR_G5/pic_a.c" -o "$TMPDIR_G5/pic_a.o"
"$CC_BIN" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMPDIR_G5/pic_b.c" -o "$TMPDIR_G5/pic_b.o"
"$CC_BIN" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMPDIR_G5/pic_main.c" -o "$TMPDIR_G5/pic_main.o"

# Verify relocations in pic_b.o (GOTPCREL / PLT32)
RELA_B="$(readelf -rW "$TMPDIR_G5/pic_b.o")"
if printf '%s\n' "$RELA_B" | grep -E 'R_X86_64_(REX_)?GOTPCRELX?' >/dev/null &&
   printf '%s\n' "$RELA_B" | grep -E 'R_X86_64_PLT32' >/dev/null; then
  pass "pic_b.o emits R_X86_64_REX_GOTPCRELX & R_X86_64_PLT32"
else
  echo "$RELA_B" >&2
  fail "pic_b.o missing expected GOTPCREL/PLT32 relocations"
fi

"$CC_BIN" -fPIC -shared -Wl,-soname,libpic_a.so.0 "$TMPDIR_G5/pic_a.o" -o "$TMPDIR_G5/libpic_a.so.0"
ln -sf libpic_a.so.0 "$TMPDIR_G5/libpic_a.so"
"$CC_BIN" -fPIC -shared -Wl,-soname,libpic_b.so.0 "$TMPDIR_G5/pic_b.o" -L"$TMPDIR_G5" -lpic_a -o "$TMPDIR_G5/libpic_b.so.0"
ln -sf libpic_b.so.0 "$TMPDIR_G5/libpic_b.so"

# Verify zero TEXTREL, valid SONAME, and zero implicit RPATH on .so files
for so in "$TMPDIR_G5/libpic_a.so.0" "$TMPDIR_G5/libpic_b.so.0"; do
  DYN="$(readelf -d "$so")"
  if printf '%s\n' "$DYN" | grep -E 'TEXTREL' >/dev/null; then
    fail "$so has forbidden DT_TEXTREL"
  elif ! printf '%s\n' "$DYN" | grep -E 'SONAME' >/dev/null; then
    fail "$so missing DT_SONAME"
  elif printf '%s\n' "$DYN" | grep -E '\((RPATH|RUNPATH)\)' >/dev/null; then
    fail "$so has unexpected implicit RPATH/RUNPATH"
  else
    pass "$(basename "$so"): 0 TEXTREL, valid SONAME, 0 implicit RPATH"
  fi
done

# Link and run main executable
"$CC_BIN" -fPIC "$TMPDIR_G5/pic_main.o" -L"$TMPDIR_G5" -lpic_b -lpic_a -Wl,-rpath,"$(pwd)/$TMPDIR_G5" -o "$TMPDIR_G5/pic_main"
if "$TMPDIR_G5/pic_main"; then
  pass "Cross-.so GOT global access, fn-ptr parity, and 16-case PIC jump table"
else
  fail "pic_main failed (rc=$?)"
fi

# 2. Symbol interposition via LD_PRELOAD
cat > "$TMPDIR_G5/interpose.c" <<'EOF'
int pic_global = 200;
int pic_add(int x) {
  return x + 9000;
}
EOF
cat > "$TMPDIR_G5/interpose_main.c" <<'EOF'
extern int b_compute(int x);
int main(void) {
  /* pic_add(3) interposed -> 9003, pic_switch(3) -> 103 => 9106 */
  return (b_compute(3) == 9106) ? 0 : 1;
}
EOF
"$CC_BIN" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMPDIR_G5/interpose.c" -o "$TMPDIR_G5/interpose.o"
"$CC_BIN" -fPIC -shared "$TMPDIR_G5/interpose.o" -o "$TMPDIR_G5/libinterpose.so"
"$CC_BIN" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMPDIR_G5/interpose_main.c" -o "$TMPDIR_G5/interpose_main.o"
"$CC_BIN" -fPIC "$TMPDIR_G5/interpose_main.o" -L"$TMPDIR_G5" -lpic_b -lpic_a -Wl,-rpath,"$(pwd)/$TMPDIR_G5" -o "$TMPDIR_G5/interpose_main"
if LD_LIBRARY_PATH="$(pwd)/$TMPDIR_G5" LD_PRELOAD="$(pwd)/$TMPDIR_G5/libinterpose.so" "$TMPDIR_G5/interpose_main"; then
  pass "LD_PRELOAD symbol interposition of exported GOT function"
else
  fail "LD_PRELOAD symbol interposition failed (rc=$?)"
fi

# 3. dlopen / dlsym plugin loading
cat > "$TMPDIR_G5/plugin.c" <<'EOF'
int plugin_bias = 40;
int plugin_entry(int x) {
  return x + plugin_bias;
}
EOF
cat > "$TMPDIR_G5/dl_main.c" <<'EOF'
#include <dlfcn.h>
int main(int argc, char **argv) {
  if (argc < 2) return 1;
  void *h = dlopen(argv[1], RTLD_NOW);
  if (!h) return 2;
  int (*fn)(int) = (int (*)(int))dlsym(h, "plugin_entry");
  if (!fn) return 3;
  int *bias = (int *)dlsym(h, "plugin_bias");
  if (!bias || *bias != 40) return 4;
  *bias = 50;
  int r = fn(7);
  dlclose(h);
  return (r == 57) ? 0 : 5;
}
EOF
"$CC_BIN" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMPDIR_G5/plugin.c" -o "$TMPDIR_G5/plugin.o"
"$CC_BIN" -fPIC -shared "$TMPDIR_G5/plugin.o" -o "$TMPDIR_G5/libplugin.so"
"$CC_BIN" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMPDIR_G5/dl_main.c" -o "$TMPDIR_G5/dl_main.o"
"$CC_BIN" -fPIC "$TMPDIR_G5/dl_main.o" -ldl -o "$TMPDIR_G5/dl_main"
if "$TMPDIR_G5/dl_main" "$(pwd)/$TMPDIR_G5/libplugin.so"; then
  pass "dlopen / dlsym dynamic plugin loading & global write"
else
  fail "dlopen / dlsym failed (rc=$?)"
fi

# 4. Regression test: incoming pointer/va_list args live only inside dense PIC switch
cat > "$TMPDIR_G5/pic_sw_args.c" <<'EOF'
#include <stdarg.h>

static int sw_va_dispatch(int tag, const char *fmt, va_list ap) {
  int acc = 0;
  int i = 0;
  while (fmt[i] != '\0') {
    int c = (unsigned char)fmt[i++];
    switch (c) {
      case 'a': acc += va_arg(ap, int) + tag; break;
      case 'b': acc += va_arg(ap, int) * 2; break;
      case 'c': acc += va_arg(ap, int) + 3; break;
      case 'd': acc += va_arg(ap, int) + 4; break;
      case 'e': acc += va_arg(ap, int) + 5; break;
      case 'f': acc += va_arg(ap, int) + 6; break;
      case 'g': acc += va_arg(ap, int) + 7; break;
      case 'h': acc += va_arg(ap, int) + 8; break;
      case 'i': acc += va_arg(ap, int) + 9; break;
      case 'j': acc += va_arg(ap, int) + 10; break;
      case 'k': acc += va_arg(ap, int) + 11; break;
      case 'l': acc += va_arg(ap, int) + 12; break;
      default: break;
    }
  }
  return acc;
}

int pic_sw_varargs(int tag, const char *fmt, ...) {
  va_list ap;
  va_start(ap, fmt);
  int r = sw_va_dispatch(tag, fmt, ap);
  va_end(ap);
  return r;
}
EOF

cat > "$TMPDIR_G5/pic_sw_args_main.c" <<'EOF'
extern int pic_sw_varargs(int tag, const char *fmt, ...);
int main(void) {
  /* a(10)+7=17, b(5)*2=10, c(1)+3=4, l(2)+12=14 => 45 */
  return (pic_sw_varargs(7, "abcl", 10, 5, 1, 2) == 45) ? 0 : 1;
}
EOF

"$CC_BIN" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMPDIR_G5/pic_sw_args.c" -o "$TMPDIR_G5/pic_sw_args.o"
"$CC_BIN" -fPIC -shared "$TMPDIR_G5/pic_sw_args.o" -o "$TMPDIR_G5/libpic_sw_args.so"
"$CC_BIN" -O2 -fPIC "${SYS_INCS[@]}" -c "$TMPDIR_G5/pic_sw_args_main.c" -o "$TMPDIR_G5/pic_sw_args_main.o"
"$CC_BIN" -fPIC "$TMPDIR_G5/pic_sw_args_main.o" -L"$TMPDIR_G5" -lpic_sw_args -Wl,-rpath,"$(pwd)/$TMPDIR_G5" -o "$TMPDIR_G5/pic_sw_args_main"
if "$TMPDIR_G5/pic_sw_args_main"; then
  pass "Incoming ptr/va_list args preserved across -fPIC .rodata switch jump table (jmp r11)"
else
  fail "pic_sw_args_main failed (rc=$?)"
fi

# 5. Positional -Wl,--whole-archive / -Wl,--no-whole-archive link ordering (#1322)
cat > "$TMPDIR_G5/wa_lib.c" <<'EOF'
int exported_from_whole_archive(int x) { return x * 3 + 7; }
EOF
cat > "$TMPDIR_G5/wa_entry.c" <<'EOF'
int wa_entry_ping(void) { return 42; }
EOF
"$CC_BIN" -O -fPIC -c "$TMPDIR_G5/wa_lib.c" -o "$TMPDIR_G5/wa_lib.o"
"$CC_BIN" -O -fPIC -c "$TMPDIR_G5/wa_entry.c" -o "$TMPDIR_G5/wa_entry.o"
ar rcs "$TMPDIR_G5/libwa_test.a" "$TMPDIR_G5/wa_lib.o"
"$CC_BIN" -shared "$TMPDIR_G5/wa_entry.o" -Wl,--whole-archive "$TMPDIR_G5/libwa_test.a" -Wl,--no-whole-archive -o "$TMPDIR_G5/libwa_out.so"
if nm -D "$TMPDIR_G5/libwa_out.so" | grep -q ' T exported_from_whole_archive$'; then
  pass "Positional -Wl,--whole-archive lib.a -Wl,--no-whole-archive preserves archive export (#1322)"
else
  fail "Positional -Wl,--whole-archive failed to export exported_from_whole_archive"
fi

# 6. CWE-78 / CWE-22 CLI negative tests
if ! "$CC_BIN" -shared -Wl, "$TMPDIR_G5/pic_a.o" -o "$TMPDIR_G5/bad.so" 2>/dev/null &&
   ! "$CC_BIN" -shared -Wl,-rpath,foo\;id "$TMPDIR_G5/pic_a.o" -o "$TMPDIR_G5/bad.so" 2>/dev/null &&
   ! "$CC_BIN" -shared -Wl,-soname,../evil.so "$TMPDIR_G5/pic_a.o" -o "$TMPDIR_G5/bad.so" 2>/dev/null &&
   ! "$CC_BIN" -shared "$TMPDIR_G5/pic_a.o" -o ../evil.so 2>/dev/null; then
  pass "CWE-78 / CWE-22 negative CLI checks rejected safely"
else
  fail "CWE-78 / CWE-22 negative CLI check unexpectedly succeeded"
fi

echo "-------------------------------------------------------"
echo " [RESULT] -fPIC / GOTPCREL / -shared E2E: $PASS passed, $FAIL failed"
echo "-------------------------------------------------------"
[ "$FAIL" -eq 0 ]
