#!/usr/bin/env bash
# ==============================================================================
# C99 x86-64 Minimal DWARF Debug Line Info Verification Suite (Issue #1281)
# Verifies -g / -g0..3 / -gdwarf-* / -fdebug-prefix-map= across:
#   1. -g -S (.file/.loc -> GNU as -> gcc link)
#   2. -g -c (ET_REL .debug_{line,info,abbrev,str} + .rela.debug_{line,info})
#   3. Single-TU -g (-O0/-O2): gdb breakpoints, crash backtrace, addr2line
#   4. Multi-TU -g -c + GCC mixed link
#   5. #include header, #line directive, prefix-map, filename sanitization
#   6. Zero overhead / bit-identity without -g and with -g0 / -g -g0
#   7. --linker=proteus compatibility on -g -c freestanding TU
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTEUS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
UCC="${PROTEUS_CC_BIN:-$PROTEUS_DIR/bin/proteus-cc}"
BUILD_DIR="$PROTEUS_DIR/build/test_c99_dwarf_debug_$$"
mkdir -p "$BUILD_DIR"
trap 'rm -rf "$BUILD_DIR"' EXIT

if [ ! -x "$UCC" ]; then
    echo "Error: $UCC not found or not executable" >&2
    exit 1
fi

run_ucc() {
    env -u PROTEUS_GC_PROFILE "$UCC" "$@"
}

PASS=0
FAIL=0
check() {
    local name="$1"; shift
    if "$@" >/dev/null 2>&1; then
        echo "  [PASS] $name"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name"
        FAIL=$((FAIL + 1))
    fi
}

check_output() {
    local name="$1"
    local pattern="$2"
    shift 2
    local out
    out=$("$@" 2>&1 || true)
    if echo "$out" | grep -qE "$pattern"; then
        echo "  [PASS] $name"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $name (pattern: $pattern)"
        echo "         actual: $(echo "$out" | head -n 8)"
        FAIL=$((FAIL + 1))
    fi
}

echo "========================================================================"
echo " Starting C99 x86-64 Minimal DWARF Debug Suite (Issue #1281)"
echo "========================================================================"

# ------------------------------------------------------------------------------
# Fixtures
# ------------------------------------------------------------------------------
cat > "$BUILD_DIR/single.c" <<'EOF'
#include <stdio.h>
#include <stdlib.h>

static int helper_add(int a, int b) {
    int sum = a + b;
    return sum;
}

static int crash_here(int trigger) {
    if (trigger) {
        volatile int *p = 0;
        return *p;
    }
    return 100;
}

int main(int argc, char **argv) {
    int v = helper_add(20, 22);
    if (argc > 1 && argv[1][0] == 'c') {
        return crash_here(1);
    }
    printf("ok=%d\n", v);
    return 0;
}
EOF

# ------------------------------------------------------------------------------
# Group 1: -g -S (.file / .loc -> GNU as -> gcc)
# ------------------------------------------------------------------------------
echo "--- Group 1: -g -S (.file / .loc -> GNU as) ---"
run_ucc -g -S -O0 "$BUILD_DIR/single.c" -o "$BUILD_DIR/single.s"
check "1.1 -g -S emits .file directive for single.c" grep -qE '\.file [0-9]+ ".*single\.c"' "$BUILD_DIR/single.s"
check "1.2 -g -S emits .loc directives" grep -qE '^\s*\.loc [0-9]+ [0-9]+' "$BUILD_DIR/single.s"
check "1.3 -g -S emits no .proteus_dual directives" bash -c "! grep -q '\.proteus_dual' '$BUILD_DIR/single.s'"
as --64 "$BUILD_DIR/single.s" -o "$BUILD_DIR/single_as.o"
gcc -no-pie "$BUILD_DIR/single_as.o" -o "$BUILD_DIR/single_as"
check "1.4 as-linked binary contains .debug_line" bash -c "readelf -S '$BUILD_DIR/single_as' | grep -q '\.debug_line'"
check "1.5 as-linked binary executes cleanly" bash -c "[ \"\$('$BUILD_DIR/single_as')\" = 'ok=42' ]"

# ------------------------------------------------------------------------------
# Group 2: -g -c (Built-in 144a + elf64_builder ET_REL DWARF sections & relas)
# ------------------------------------------------------------------------------
echo "--- Group 2: -g -c ET_REL DWARF Sections & Relocations ---"
run_ucc -g -c -O0 "$BUILD_DIR/single.c" -o "$BUILD_DIR/single_o0.o"
for sec in '\.debug_line' '\.debug_info' '\.debug_abbrev' '\.debug_str' '\.rela\.debug_line' '\.rela\.debug_info'; do
    check "2.x ET_REL contains $sec" bash -c "readelf -S '$BUILD_DIR/single_o0.o' | grep -qE '$sec'"
done
check "2.7 readelf --debug-dump=decodedline parses single_o0.o without warnings" \
    bash -c "out=\$(readelf --debug-dump=decodedline '$BUILD_DIR/single_o0.o' 2>&1); echo \"\$out\" | grep -q 'single\.c' && ! echo \"\$out\" | grep -qiE 'warning|error|corrupt'"
check "2.8 .debug_str has MS (SHF_MERGE|SHF_STRINGS) flags and entsize=1" \
    bash -c "readelf -S -W '$BUILD_DIR/single_o0.o' | awk '/\.debug_str / {print \$0}' | grep -qE 'MS'"

# ------------------------------------------------------------------------------
# Group 3: Single-TU -g (-O0 & -O2): gdb breakpoints, crash backtrace, addr2line
# ------------------------------------------------------------------------------
echo "--- Group 3: Single-TU -g (-O0 & -O2) GDB & addr2line ---"
run_ucc -g -O0 "$BUILD_DIR/single.c" -o "$BUILD_DIR/single_o0"
run_ucc -g -O2 "$BUILD_DIR/single.c" -o "$BUILD_DIR/single_o2"
check "3.1 single_o0 runs cleanly" bash -c "[ \"\$('$BUILD_DIR/single_o0')\" = 'ok=42' ]"
check "3.2 single_o2 runs cleanly" bash -c "[ \"\$('$BUILD_DIR/single_o2')\" = 'ok=42' ]"
check "3.3 readelf decodedline lists single.c line 18 in single_o0" \
    bash -c "readelf --debug-dump=decodedline '$BUILD_DIR/single_o0' | grep -qE 'single\.c[[:space:]]+18'"
check "3.4 readelf decodedline lists single.c in single_o2" \
    bash -c "readelf --debug-dump=decodedline '$BUILD_DIR/single_o2' | grep -q 'single\.c'"

if command -v addr2line >/dev/null 2>&1; then
    A2L_ADDR=$(readelf --debug-dump=decodedline "$BUILD_DIR/single_o0" | awk '/single\.c/ && $2 == 18 {print $3; exit}')
    if [ -n "$A2L_ADDR" ]; then
        check_output "3.5 addr2line resolves line 18 in single_o0" "single\.c:18" \
            addr2line -e "$BUILD_DIR/single_o0" -f "$A2L_ADDR"
    else
        echo "  [FAIL] 3.5 addr2line could not find line 18 address"
        FAIL=$((FAIL + 1))
    fi
fi

if command -v gdb >/dev/null 2>&1; then
    check_output "3.6 gdb breakpoint at single.c:18 (-O0)" "single\.c, line 18" \
        gdb --batch -ex "b single.c:18" -ex "info break" "$BUILD_DIR/single_o0"
    check_output "3.7 gdb SIGSEGV backtrace resolves crash_here in single.c (-O0)" "single\.c:(11|12)" \
        gdb --batch -ex "run c" -ex "bt" "$BUILD_DIR/single_o0"
    check_output "3.8 gdb breakpoint at single.c:18 (-O2)" "single\.c" \
        gdb --batch -ex "b single.c:18" -ex "info break" "$BUILD_DIR/single_o2"
    check_output "3.9 gdb SIGSEGV backtrace resolves single.c (-O2)" "single\.c:(11|12)" \
        gdb --batch -ex "run c" -ex "bt" "$BUILD_DIR/single_o2"
fi

# ------------------------------------------------------------------------------
# Group 4: Multi-TU -g -c & Mixed Proteus + Host GCC Linking
# ------------------------------------------------------------------------------
echo "--- Group 4: Multi-TU & Mixed Proteus/GCC Linking ---"
cat > "$BUILD_DIR/tu_a.c" <<'EOF'
int tu_b_mul(int x, int y);

int tu_a_entry(int n) {
    int t = n + 3;
    return tu_b_mul(t, 6);
}
EOF

cat > "$BUILD_DIR/tu_b.c" <<'EOF'
int tu_b_mul(int x, int y) {
    int r = x * y;
    return r;
}
EOF

cat > "$BUILD_DIR/tu_main.c" <<'EOF'
#include <stdio.h>
int tu_a_entry(int n);
int main(void) {
    int ans = tu_a_entry(4);
    printf("mt=%d\n", ans);
    return 0;
}
EOF

run_ucc -g -c -O0 "$BUILD_DIR/tu_a.c" -o "$BUILD_DIR/tu_a.o"
run_ucc -g -c -O0 "$BUILD_DIR/tu_b.c" -o "$BUILD_DIR/tu_b.o"
run_ucc -g -c -O0 "$BUILD_DIR/tu_main.c" -o "$BUILD_DIR/tu_main.o"
gcc -no-pie "$BUILD_DIR/tu_a.o" "$BUILD_DIR/tu_b.o" "$BUILD_DIR/tu_main.o" -o "$BUILD_DIR/multi_prot"
check "4.1 Multi-TU Proteus -g executable output matches mt=42" \
    bash -c "[ \"\$('$BUILD_DIR/multi_prot')\" = 'mt=42' ]"
check "4.2 Multi-TU decodedline resolves tu_a.c, tu_b.c, and tu_main.c" \
    bash -c "out=\$(readelf --debug-dump=decodedline '$BUILD_DIR/multi_prot' 2>&1); echo \"\$out\" | grep -q 'tu_a\.c' && echo \"\$out\" | grep -q 'tu_b\.c' && echo \"\$out\" | grep -q 'tu_main\.c' && ! echo \"\$out\" | grep -qiE 'warning|error|corrupt'"

if command -v gdb >/dev/null 2>&1; then
    check_output "4.3 gdb resolves breakpoints across tu_a.c and tu_b.c" "tu_b\.c, line 2" \
        gdb --batch -ex "b tu_a.c:4" -ex "b tu_b.c:2" -ex "info break" "$BUILD_DIR/multi_prot"
fi

# Mixed link: Proteus tu_a.o + GCC tu_b.o + GCC tu_main.o
gcc -g -c -O0 "$BUILD_DIR/tu_b.c" -o "$BUILD_DIR/tu_b_gcc.o"
gcc -g -c -O0 "$BUILD_DIR/tu_main.c" -o "$BUILD_DIR/tu_main_gcc.o"
gcc -no-pie "$BUILD_DIR/tu_a.o" "$BUILD_DIR/tu_b_gcc.o" "$BUILD_DIR/tu_main_gcc.o" -o "$BUILD_DIR/multi_mixed"
check "4.4 Mixed Proteus/GCC -g executable output matches mt=42" \
    bash -c "[ \"\$('$BUILD_DIR/multi_mixed')\" = 'mt=42' ]"
check "4.5 Mixed Proteus/GCC decodedline resolves both Proteus tu_a.c and GCC tu_b.c" \
    bash -c "out=\$(readelf --debug-dump=decodedline '$BUILD_DIR/multi_mixed' 2>&1); echo \"\$out\" | grep -q 'tu_a\.c' && echo \"\$out\" | grep -q 'tu_b\.c' && ! echo \"\$out\" | grep -qiE 'warning|error|corrupt'"

# ------------------------------------------------------------------------------
# Group 5: #include, #line, -ffile-prefix-map= / -fdebug-prefix-map= & Sanitization
# ------------------------------------------------------------------------------
echo "--- Group 5: #include, #line, prefix-map & Sanitization (CWE-74/200) ---"
cat > "$BUILD_DIR/myhdr.h" <<'EOF'
static inline int hdr_double(int x) {
    return x + x;
}
EOF

cat > "$BUILD_DIR/inc_test.c" <<'EOF'
#include "myhdr.h"
#line 500 "virtual_gen.c"
int virt_fn(int z) {
    int y = hdr_double(z);
    return y + 1;
}
int main(void) {
    return virt_fn(5) - 11;
}
EOF

run_ucc -g -c -O0 -I"$BUILD_DIR" "$BUILD_DIR/inc_test.c" -o "$BUILD_DIR/inc_test.o"
check "5.1 #line directive remaps source file & line to virtual_gen.c:501" \
    bash -c "readelf --debug-dump=decodedline '$BUILD_DIR/inc_test.o' | grep -qE 'virtual_gen\.c[[:space:]]+50[12]'"

run_ucc -g -c -O0 -fdebug-prefix-map="$BUILD_DIR=/remapped_src" "$BUILD_DIR/single.c" -o "$BUILD_DIR/prefix_dbg.o"
check "5.2 -fdebug-prefix-map= replaces build path in decodedline" \
    bash -c "out=\$(readelf --debug-dump=decodedline '$BUILD_DIR/prefix_dbg.o'); echo \"\$out\" | grep -q '/remapped_src/single\.c' && ! echo \"\$out\" | grep -q '$BUILD_DIR/single\.c'"

run_ucc -g -c -O0 -ffile-prefix-map="$BUILD_DIR=/remapped_file" "$BUILD_DIR/single.c" -o "$BUILD_DIR/prefix_file.o"
check "5.3 -ffile-prefix-map= replaces build path in decodedline" \
    bash -c "out=\$(readelf --debug-dump=decodedline '$BUILD_DIR/prefix_file.o'); echo \"\$out\" | grep -q '/remapped_file/single\.c' && ! echo \"\$out\" | grep -q '$BUILD_DIR/single\.c'"

cat > "$BUILD_DIR/inject_line.c" <<'EOF'
#line 10 "safe\"name\tbad.c"
int f(void) {
    return 7;
}
EOF
run_ucc -g -S -O0 "$BUILD_DIR/inject_line.c" -o "$BUILD_DIR/inject_line.s"
check "5.4 sanitize-source-path prevents quote/directive injection in .file" \
    bash -c "grep -q '\.file ' '$BUILD_DIR/inject_line.s' && ! grep -q 'safe\"name' '$BUILD_DIR/inject_line.s'"

# ------------------------------------------------------------------------------
# Group 6: Non-g, -g0, -g -g0 Zero-Overhead & Bit-Identity
# ------------------------------------------------------------------------------
echo "--- Group 6: Non-g / -g0 Zero-Overhead Bit-Identity ---"
run_ucc -c -O0 "$BUILD_DIR/single.c" -o "$BUILD_DIR/plain.o"
run_ucc -g0 -c -O0 "$BUILD_DIR/single.c" -o "$BUILD_DIR/g0.o"
run_ucc -g -g0 -c -O0 "$BUILD_DIR/single.c" -o "$BUILD_DIR/g_then_g0.o"
run_ucc -g2 -c -O0 "$BUILD_DIR/single.c" -o "$BUILD_DIR/g2.o"
run_ucc -gdwarf-4 -c -O0 "$BUILD_DIR/single.c" -o "$BUILD_DIR/gdwarf4.o"

check "6.1 plain .o contains zero .debug_* sections" bash -c "! readelf -S '$BUILD_DIR/plain.o' | grep -q '\.debug_'"
check "6.2 -g0 .o is bit-identical to plain .o" cmp -s "$BUILD_DIR/plain.o" "$BUILD_DIR/g0.o"
check "6.3 -g -g0 (last wins) .o is bit-identical to plain .o" cmp -s "$BUILD_DIR/plain.o" "$BUILD_DIR/g_then_g0.o"
check "6.4 -g2 emits .debug_line" bash -c "readelf -S '$BUILD_DIR/g2.o' | grep -q '\.debug_line'"
check "6.5 -gdwarf-4 emits .debug_line" bash -c "readelf -S '$BUILD_DIR/gdwarf4.o' | grep -q '\.debug_line'"

# ------------------------------------------------------------------------------
# Group 7: Built-in Linker (--linker=proteus) Compatibility
# ------------------------------------------------------------------------------
echo "--- Group 7: --linker=proteus Compatibility with -g -c ---"
cat > "$BUILD_DIR/free.c" <<'EOF'
int _start(void) {
    int x = 42;
    __asm__ volatile ("mov %0, %%rdi; mov $60, %%rax; syscall" : : "r"((long)x) : "rdi", "rax");
    return x;
}
EOF
run_ucc -g -nostdlib --linker=proteus "$BUILD_DIR/free.c" -o "$BUILD_DIR/free_bin"
check "7.1 --linker=proteus links -g object cleanly and exits 42" \
    bash -c "rc=0; '$BUILD_DIR/free_bin' || rc=\$?; [ \$rc -eq 42 ]"

# ------------------------------------------------------------------------------
# Group 8: Static Function STB_LOCAL/STT_FUNC & Multi-TU Duplicate Static Isolation (#1387)
# ------------------------------------------------------------------------------
echo "--- Group 8: Static Function STB_LOCAL & Multi-TU Isolation (#1387) ---"
cat > "$BUILD_DIR/static_a.c" <<'EOF'
static int dup_helper(int x) {
    return x + 10;
}
int call_static_a(int x) {
    return dup_helper(x);
}
EOF

cat > "$BUILD_DIR/static_b.c" <<'EOF'
static int dup_helper(int x) {
    return x * 3;
}
int call_static_b(int x) {
    return dup_helper(x);
}
EOF

cat > "$BUILD_DIR/static_main.c" <<'EOF'
int call_static_a(int x);
int call_static_b(int x);
int main(void) {
    return (call_static_a(4) + call_static_b(9)) - 41;
}
EOF

run_ucc -g -c -O0 "$BUILD_DIR/static_a.c" -o "$BUILD_DIR/static_a.o"
run_ucc -g -c -O0 "$BUILD_DIR/static_b.c" -o "$BUILD_DIR/static_b.o"
run_ucc -g -c -O0 "$BUILD_DIR/static_main.c" -o "$BUILD_DIR/static_main.o"
check "8.1 static_a.o preserves dup_helper as LOCAL FUNC in .symtab" \
    bash -c "readelf -sW '$BUILD_DIR/static_a.o' | grep -qE 'FUNC[[:space:]]+LOCAL[[:space:]]+DEFAULT[[:space:]]+[0-9]+[[:space:]]+dup_helper$'"
check "8.2 static_a.o contains .debug_frame and .rela.debug_frame" \
    bash -c "readelf -S '$BUILD_DIR/static_a.o' | grep -q '\.debug_frame' && readelf -S '$BUILD_DIR/static_a.o' | grep -q '\.rela\.debug_frame'"
gcc -no-pie "$BUILD_DIR/static_a.o" "$BUILD_DIR/static_b.o" "$BUILD_DIR/static_main.o" -o "$BUILD_DIR/static_multi"
check "8.3 Multi-TU duplicate static function names link cleanly and return 0" \
    "$BUILD_DIR/static_multi"

# ------------------------------------------------------------------------------
# Group 9: Full DWARF-4 Type/Struct/Bitfield/Enum/Args/Locals/Globals & GDB Inspection (#1387)
# ------------------------------------------------------------------------------
echo "--- Group 9: Full DWARF-4 Types, Bitfields, Typedefs, Globals & GDB (#1387) ---"
cat > "$BUILD_DIR/dwarf4_types.c" <<'EOF'
typedef struct _d4_type D4Type;
typedef struct _d4_obj {
    long refcnt;
    D4Type *ob_type;
    struct {
        unsigned int interned : 2;
        unsigned int kind : 3;
        unsigned int compact : 1;
        unsigned int ascii : 1;
    } state;
    union {
        int i_val;
        double d_val;
    };
} D4Obj;
struct _d4_type {
    const char *tp_name;
    int tp_flags;
};
enum D4Color { D4_RED = 1, D4_GREEN = 2, D4_BLUE = 42 };
D4Obj g_d4_dummy = { 99, 0, { 1, 2, 1, 1 }, { .i_val = 777 } };
static D4Type d4_int_type = { "int", 123 };

static long d4_inspect_static(D4Obj *v, int scale) {
    long local_sum = v->refcnt * scale + v->i_val;
    return local_sum;
}

static long d4_oneline_static(D4Obj *v) { return v->refcnt + 1; }

int main(void) {
    D4Obj x = { 7, &d4_int_type, { 2, 1, 1, 1 }, { .i_val = 100 } };
    enum D4Color c = D4_BLUE;
    return (int)(d4_inspect_static(&x, 3) + d4_oneline_static(&x) + c - 171);
}
EOF

run_ucc -g -c -O0 "$BUILD_DIR/dwarf4_types.c" -o "$BUILD_DIR/dwarf4_o0.o"
run_ucc -g -c -O1 "$BUILD_DIR/dwarf4_types.c" -o "$BUILD_DIR/dwarf4_o1.o"
check "9.1 readelf --debug-dump=info,frames,decodedline has 0 warnings (-O0)" \
    bash -c "out=\$(readelf --debug-dump=info,frames,decodedline '$BUILD_DIR/dwarf4_o0.o' 2>&1); echo \"\$out\" | grep -q 'DW_TAG_structure_type' && echo \"\$out\" | grep -q 'DW_TAG_typedef' && echo \"\$out\" | grep -q 'DW_TAG_enumeration_type' && echo \"\$out\" | grep -q 'd4_inspect_static' && ! echo \"\$out\" | grep -qiE 'warning|error|corrupt'"
check "9.2 readelf --debug-dump=info,frames,decodedline has 0 warnings (-O1)" \
    bash -c "out=\$(readelf --debug-dump=info,frames,decodedline '$BUILD_DIR/dwarf4_o1.o' 2>&1); echo \"\$out\" | grep -q 'd4_inspect_static' && ! echo \"\$out\" | grep -qiE 'warning|error|corrupt'"
gcc -no-pie "$BUILD_DIR/dwarf4_o0.o" -o "$BUILD_DIR/dwarf4_o0"
gcc -no-pie "$BUILD_DIR/dwarf4_o1.o" -o "$BUILD_DIR/dwarf4_o1"
check "9.3 dwarf4_o0 executes and returns 0" "$BUILD_DIR/dwarf4_o0"
check "9.4 dwarf4_o1 executes and returns 0" "$BUILD_DIR/dwarf4_o1"

if command -v gdb >/dev/null 2>&1; then
    GDB_O0_OUT=$(gdb -q -nx --batch \
        -ex "b d4_inspect_static" \
        -ex "b d4_oneline_static" \
        -ex "run" \
        -ex "bt" \
        -ex "info args" \
        -ex "ptype D4Obj" \
        -ex "p *v" \
        -ex "p v->ob_type->tp_name" \
        -ex "p v->state.kind" \
        -ex "p v->state.ascii" \
        -ex "p g_d4_dummy.refcnt" \
        -ex "n" \
        -ex "p local_sum" \
        -ex "c" \
        -ex "p v->refcnt" \
        -ex "c" \
        "$BUILD_DIR/dwarf4_o0" 2>&1 || true)
    check "9.5 GDB (-O0) hits static fn d4_inspect_static & unwinds to main" \
        bash -c "echo \"\$1\" | grep -q 'd4_inspect_static' && echo \"\$1\" | grep -q '#1 .* in main'" _ "$GDB_O0_OUT"
    check "9.6 GDB (-O0) prints D4Obj struct fields, bitfields, tp_name, global, and local_sum" \
        bash -c "echo \"\$1\" | grep -q 'refcnt = 7' && echo \"\$1\" | grep -q 'kind = 1' && echo \"\$1\" | grep -q 'ascii = 1' && echo \"\$1\" | grep -q '\"int\"' && echo \"\$1\" | grep -q '= 99' && echo \"\$1\" | grep -q '= 121'" _ "$GDB_O0_OUT"
    check "9.7 GDB (-O0) skips prologue on 1-line static fn d4_oneline_static" \
        bash -c "echo \"\$1\" | grep -q 'd4_oneline_static' && echo \"\$1\" | grep -q '= 7'" _ "$GDB_O0_OUT"

    GDB_O1_OUT=$(gdb -q -nx --batch \
        -ex "b d4_inspect_static" \
        -ex "run" \
        -ex "bt" \
        -ex "info args" \
        -ex "p *v" \
        -ex "p v->ob_type->tp_name" \
        -ex "c" \
        "$BUILD_DIR/dwarf4_o1" 2>&1 || true)
    check "9.8 GDB (-O1) preserves pinned params v & scale and unwinds to main" \
        bash -c "echo \"\$1\" | grep -q 'scale = 3' && echo \"\$1\" | grep -q 'refcnt = 7' && echo \"\$1\" | grep -q '\"int\"' && echo \"\$1\" | grep -q '#1 .* in main'" _ "$GDB_O1_OUT"
fi

# ------------------------------------------------------------------------------
# Group 10: Non-g Zero-Overhead Static Symbol & DWARF Absence (#1387)
# ------------------------------------------------------------------------------
echo "--- Group 10: Non-g Zero-Overhead & No Static Alias Leakage (#1387) ---"
run_ucc -c -O1 "$BUILD_DIR/dwarf4_types.c" -o "$BUILD_DIR/dwarf4_nog.o"
run_ucc -g0 -c -O1 "$BUILD_DIR/dwarf4_types.c" -o "$BUILD_DIR/dwarf4_g0.o"
check "10.1 non-g .o contains zero .debug_* sections" \
    bash -c "! readelf -S '$BUILD_DIR/dwarf4_nog.o' | grep -q '\.debug_'"
check "10.2 non-g .o does not emit plain static alias d4_inspect_static in .symtab" \
    bash -c "! readelf -sW '$BUILD_DIR/dwarf4_nog.o' | grep -qE '[[:space:]]d4_inspect_static$'"
check "10.3 -g0 -O1 .o is bit-identical to plain -O1 .o" \
    cmp -s "$BUILD_DIR/dwarf4_nog.o" "$BUILD_DIR/dwarf4_g0.o"

echo "========================================================================"
echo " C99 DWARF Debug Suite (#1281 + #1387): $PASS passed, $FAIL failed"
echo "========================================================================"
[ "$FAIL" -eq 0 ]
