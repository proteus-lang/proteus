#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PCC="$ROOT/bin/proteus-cc"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "=== [E2E Test Suite: GNU C Computed Goto (&&label / goto *, Issue #1260)] ==="

# 1. CPython configure probe (static void *targets[1] = { &&LABEL1 })
cat > "$TMP/conf_probe.c" <<'EOF'
int main(int argc, char **argv) {
    (void)argc; (void)argv;
    static void *targets[1] = { &&LABEL1 };
    goto LABEL2;
LABEL1:
    return 0;
LABEL2:
    goto *targets[0];
    return 1;
}
EOF
for OPT in -O0 -O; do
  "$PCC" "$OPT" -std=c11 "$TMP/conf_probe.c" -o "$TMP/conf_probe_${OPT}"
  "$TMP/conf_probe_${OPT}"
done
echo "[PASS] 1. CPython configure computed-goto probe passes (-O0/-O)"

# 2. Direct &&label variable + 256-entry static void *opcode_targets[256] bytecode loop
cat > "$TMP/vm256.c" <<'EOF'
#include <stdio.h>
#include <stdint.h>

__attribute__((noinline))
static int direct_jump_test(int sel) {
    void *p = sel == 0 ? &&L_ZERO : (sel == 1 ? &&L_ONE : &&L_OTHER);
    int acc = 10;
    goto *p;
L_ZERO:
    acc += 1;
    goto L_DONE;
L_ONE:
    acc += 20;
    goto L_DONE;
L_OTHER:
    acc += 300;
L_DONE:
    return acc;
}

__attribute__((noinline))
int eval_bytecode(const uint8_t *code, int init_acc) {
    static void *opcode_targets[256] = {
        [0 ... 255] = &&OP_HALT,
        [1] = &&OP_ADD1,
        [2] = &&OP_ADD5,
        [3] = &&OP_MUL3,
        [4] = &&OP_SUB2,
        [5] = &&OP_XOR7,
        [255] = &&OP_HALT
    };
    int acc = init_acc;
    const uint8_t *ip = code;
    goto *opcode_targets[*ip++];
OP_ADD1:
    acc += 1;
    goto *opcode_targets[*ip++];
OP_ADD5:
    acc += 5;
    goto *opcode_targets[*ip++];
OP_MUL3:
    acc *= 3;
    goto *opcode_targets[*ip++];
OP_SUB2:
    acc -= 2;
    goto *opcode_targets[*ip++];
OP_XOR7:
    acc ^= 7;
    goto *opcode_targets[*ip++];
OP_HALT:
    return acc;
}

int main(void) {
    static const uint8_t prog[] = { 1, 2, 3, 4, 5, 2, 3, 1, 0 };
    int d0 = direct_jump_test(0);
    int d1 = direct_jump_test(1);
    int d2 = direct_jump_test(2);
    int vm = eval_bytecode(prog, 4);
    printf("d=%d,%d,%d vm=%d\n", d0, d1, d2, vm);
    return 0;
}
EOF

# Note: also test explicit 256-entry C11 initializer (exact CPython opcode_targets.h shape, no range designator)
python3 - "$TMP/vm256_explicit.c" <<'PY'
import sys
with open(sys.argv[1], "w") as f:
    f.write("#include <stdio.h>\n#include <stdint.h>\n\n")
    f.write("__attribute__((noinline))\nint eval256(const uint8_t *code, int init_acc) {\n")
    f.write("    static void *opcode_targets[256] = {\n")
    names = {0: "OP_HALT", 1: "OP_ADD1", 2: "OP_ADD5", 3: "OP_MUL3", 4: "OP_SUB2", 5: "OP_XOR7"}
    for i in range(256):
        lbl = names.get(i, "OP_HALT")
        f.write(f"        &&{lbl},\n")
    f.write("    };\n")
    f.write("    int acc = init_acc;\n    const uint8_t *ip = code;\n")
    f.write("    goto *opcode_targets[*ip++];\n")
    f.write("OP_ADD1: acc += 1; goto *opcode_targets[*ip++];\n")
    f.write("OP_ADD5: acc += 5; goto *opcode_targets[*ip++];\n")
    f.write("OP_MUL3: acc *= 3; goto *opcode_targets[*ip++];\n")
    f.write("OP_SUB2: acc -= 2; goto *opcode_targets[*ip++];\n")
    f.write("OP_XOR7: acc ^= 7; goto *opcode_targets[*ip++];\n")
    f.write("OP_HALT: return acc;\n}\n")
    f.write("int direct_sel(int s) { void *p = (s == 0) ? &&A : ((s == 1) ? &&B : &&C); goto *p; A: return 11; B: return 22; C: return 33; }\n")
    f.write("int main(void) {\n")
    f.write("    static const uint8_t prog[] = { 1, 2, 3, 4, 5, 2, 3, 1, 200 };\n")
    f.write('    printf("d=%d,%d,%d vm=%d\\n", direct_sel(0), direct_sel(1), direct_sel(9), eval256(prog, 4));\n')
    f.write("    return 0;\n}\n")
PY

gcc -O2 "$TMP/vm256_explicit.c" -o "$TMP/vm256_gcc"
REF_VM256="$("$TMP/vm256_gcc")"
for OPT in -O0 -O; do
  "$PCC" "$OPT" -std=c11 -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/vm256_explicit.c" -o "$TMP/vm256_${OPT}.o"
  gcc -O2 "$TMP/vm256_${OPT}.o" -o "$TMP/vm256_${OPT}"
  OUT="$("$TMP/vm256_${OPT}")"
  [ "$OUT" = "$REF_VM256" ] || { echo "[FAIL] 2. vm256 mismatch at $OPT: '$OUT' vs '$REF_VM256'"; exit 1; }
done
echo "[PASS] 2. Direct &&label + 256-entry static opcode_targets[256] matches GCC ($REF_VM256, -O0/-O)"

# 3. -fPIC -shared with static void *opcode_targets[256]: verify 0 TEXTREL + dlopen parity
python3 - <<PY
with open("$TMP/pic_cg_lib.c", "w") as f:
    f.write("#include <stdint.h>\n")
    f.write("int pic_eval256(const uint8_t *code, int init_acc) {\n")
    f.write("    static void *opcode_targets[256] = {\n")
    names = {0: "OP_HALT", 1: "OP_ADD1", 2: "OP_ADD5", 3: "OP_MUL3", 4: "OP_SUB2", 5: "OP_XOR7"}
    for i in range(256):
        f.write(f"        &&{names.get(i, 'OP_HALT')},\n")
    f.write("    };\n")
    f.write("    int acc = init_acc;\n    const uint8_t *ip = code;\n")
    f.write("    goto *opcode_targets[*ip++];\n")
    f.write("OP_ADD1: acc += 1; goto *opcode_targets[*ip++];\n")
    f.write("OP_ADD5: acc += 5; goto *opcode_targets[*ip++];\n")
    f.write("OP_MUL3: acc *= 3; goto *opcode_targets[*ip++];\n")
    f.write("OP_SUB2: acc -= 2; goto *opcode_targets[*ip++];\n")
    f.write("OP_XOR7: acc ^= 7; goto *opcode_targets[*ip++];\n")
    f.write("OP_HALT: return acc;\n}\n")
PY

cat > "$TMP/pic_cg_host.c" <<'EOF'
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
typedef int (*eval_fn)(const uint8_t *, int);
int main(int argc, char **argv) {
    if (argc < 2) return 1;
    void *h = dlopen(argv[1], RTLD_NOW);
    if (!h) { fprintf(stderr, "dlopen: %s\n", dlerror()); return 2; }
    eval_fn fn = (eval_fn)dlsym(h, "pic_eval256");
    if (!fn) { fprintf(stderr, "dlsym: %s\n", dlerror()); return 3; }
    static const uint8_t prog[] = { 1, 2, 3, 4, 5, 2, 3, 1, 0 };
    printf("pic_vm=%d\n", fn(prog, 4));
    dlclose(h);
    return 0;
}
EOF

gcc -O2 "$TMP/pic_cg_host.c" -ldl -o "$TMP/pic_cg_host"
gcc -O2 -fPIC -shared "$TMP/pic_cg_lib.c" -o "$TMP/libpic_cg_gcc.so"
REF_PIC="$("$TMP/pic_cg_host" "$TMP/libpic_cg_gcc.so")"

for OPT in -O0 -O; do
  "$PCC" "$OPT" -std=c11 -fPIC -c -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/pic_cg_lib.c" -o "$TMP/pic_cg_lib_${OPT}.o"
  "$PCC" -shared "$TMP/pic_cg_lib_${OPT}.o" -o "$TMP/libpic_cg_${OPT}.so"
  if readelf -d "$TMP/libpic_cg_${OPT}.so" | grep -q "TEXTREL"; then
    echo "[FAIL] 3. TEXTREL detected in libpic_cg_${OPT}.so!"
    readelf -d "$TMP/libpic_cg_${OPT}.so"
    exit 1
  fi
  OUT_PIC="$("$TMP/pic_cg_host" "$TMP/libpic_cg_${OPT}.so")"
  [ "$OUT_PIC" = "$REF_PIC" ] || { echo "[FAIL] 3. -fPIC -shared dlopen mismatch at $OPT: '$OUT_PIC' vs '$REF_PIC'"; exit 1; }
done
echo "[PASS] 3. -fPIC -shared static opcode_targets[256] has 0 TEXTREL & matches GCC via dlopen ($REF_PIC)"

# 4. Negative Fail-Closed semantic checks (C99-SEMA-012)
cat > "$TMP/neg_out_of_fn.c" <<'EOF'
void *g_bad = &&L_OUTSIDE;
int main(void) { L_OUTSIDE: return g_bad != 0; }
EOF
if "$PCC" -std=c11 -c "$TMP/neg_out_of_fn.c" -o "$TMP/neg1.o" 2>"$TMP/neg1.err"; then
  echo "[FAIL] 4a. file-scope &&label should fail closed"
  exit 1
fi
grep -q "C99-SEMA-012" "$TMP/neg1.err" || { echo "[FAIL] 4a. expected C99-SEMA-012, got:"; cat "$TMP/neg1.err"; exit 1; }

cat > "$TMP/neg_undef_lbl.c" <<'EOF'
int main(void) {
    void *p = &&NO_SUCH_LABEL;
    goto *p;
    return 0;
}
EOF
if "$PCC" -std=c11 -c "$TMP/neg_undef_lbl.c" -o "$TMP/neg2.o" 2>"$TMP/neg2.err"; then
  echo "[FAIL] 4b. undefined &&label should fail closed"
  exit 1
fi
grep -q "C99-SEMA-012" "$TMP/neg2.err" || { echo "[FAIL] 4b. expected C99-SEMA-012, got:"; cat "$TMP/neg2.err"; exit 1; }

cat > "$TMP/neg_non_ptr.c" <<'EOF'
int main(void) {
    int x = 123;
    goto *x;
    return 0;
}
EOF
if "$PCC" -std=c11 -c "$TMP/neg_non_ptr.c" -o "$TMP/neg3.o" 2>"$TMP/neg3.err"; then
  echo "[FAIL] 4c. non-pointer goto *x should fail closed"
  exit 1
fi
grep -q "C99-SEMA-012" "$TMP/neg3.err" || { echo "[FAIL] 4c. expected C99-SEMA-012, got:"; cat "$TMP/neg3.err"; exit 1; }
echo "[PASS] 4. Negative Fail-Closed checks (out-of-fn / undef &&label / non-ptr goto *) emit C99-SEMA-012"

# 5. Portable C backend (--target=c) with strict -std=c99 -pedantic + UBSan
"$PCC" -std=c11 --target=c -S -isystem /usr/include/x86_64-linux-gnu -isystem /usr/include "$TMP/vm256_explicit.c" -o "$TMP/vm256_gen.c"
gcc -O1 -std=c99 -pedantic -fsanitize=undefined -fno-omit-frame-pointer "$TMP/vm256_gen.c" -o "$TMP/vm256_c_ubsan"
OUT_C="$("$TMP/vm256_c_ubsan")"
[ "$OUT_C" = "$REF_VM256" ] || { echo "[FAIL] 5. Portable C backend mismatch: '$OUT_C' vs '$REF_VM256'"; exit 1; }
echo "[PASS] 5. Portable C backend (-std=c99 -pedantic -fsanitize=undefined) matches GCC ($OUT_C)"

# 6. <lir-vm> parity (direct &&label + static jump table) + Fail-Closed invalid target trap
cat > "$TMP/vm_parity.c" <<'EOF'
int run_vm_test(int n) {
    static void *tbl[4] = { &&OP0, &&OP1, &&OP2, &&OP3 };
    int acc = 0;
    int i = 0;
    void *start = &&LOOP;
    goto *start;
LOOP:
    if (i >= n) return acc;
    goto *tbl[i & 3];
OP0: acc += 1; i++; goto LOOP;
OP1: acc += 3; i++; goto LOOP;
OP2: acc += 5; i++; goto LOOP;
OP3: acc += 7; i++; goto LOOP;
}
int main(void) { return run_vm_test(10); }
EOF
gcc -O2 "$TMP/vm_parity.c" -o "$TMP/vm_parity_gcc"
set +e
"$TMP/vm_parity_gcc"
RC_GCC=$?
"$PCC" -std=c11 --target=vm "$TMP/vm_parity.c"
RC_VM=$?
set -e
[ "$RC_VM" = "$RC_GCC" ] || { echo "[FAIL] 6a. <lir-vm> return code mismatch: $RC_VM vs GCC $RC_GCC"; exit 1; }

cat > "$TMP/vm_bad_target.c" <<'EOF'
int main(void) {
    void *ok = &&L1;
    void *bad = (void *)0;
    if (ok == 0) goto *ok;
    goto *bad;
L1:
    return 0;
}
EOF
if "$PCC" -std=c11 --target=vm "$TMP/vm_bad_target.c" 2>"$TMP/vm_trap.err"; then
  echo "[FAIL] 6b. <lir-vm> should trap on invalid NULL indirect branch target"
  exit 1
fi
grep -qi "invalid-indirect-branch\|trap" "$TMP/vm_trap.err" || { echo "[FAIL] 6b. expected trap message, got:"; cat "$TMP/vm_trap.err"; exit 1; }
echo "[PASS] 6. <lir-vm> parity (rc=$RC_VM == GCC $RC_GCC) & invalid target Fail-Closed trap verified"

# 7. Multi-TU identical local label names with static tables in one proteus-cc invocation
cat > "$TMP/tu_a.c" <<'EOF'
int eval_a(int x) {
    static void *t[2] = { &&L0, &&L1 };
    goto *t[x & 1];
L0: return 101;
L1: return 202;
}
EOF
cat > "$TMP/tu_b.c" <<'EOF'
extern int eval_a(int x);
int eval_b(int x) {
    static void *t[2] = { &&L0, &&L1 };
    goto *t[x & 1];
L0: return 10;
L1: return 20;
}
int main(void) {
    return (eval_a(0) == 101 && eval_a(1) == 202 && eval_b(0) == 10 && eval_b(1) == 20) ? 0 : 1;
}
EOF
"$PCC" -O -std=c11 "$TMP/tu_a.c" "$TMP/tu_b.c" -o "$TMP/multi_tu_cg"
"$TMP/multi_tu_cg"
echo "[PASS] 7. Multi-TU identical local label names with static tables pass"

# 8. Compact stack frame across 32 computed-goto handlers with leading labels & nested switch (#1322)
#    Regression for CPython Python/ceval.c _PyEval_EvalFrameDefault deep recursion (test_call / test_isinstance).
cat > "$TMP/ceval_frame_cg.c" <<'EOF'
static void touch(long *p) { *p += 1; }

#define OP_HANDLER(K) \
L_OP_##K: { \
    PRED_##K: ; \
    long v0 = (K), v1 = (K) + 1, v2 = (K) + 2, v3 = (K) + 3; \
    touch(&v0); touch(&v1); touch(&v2); touch(&v3); \
    switch (v0 & 3) { \
        case 0: acc += v0 + v1; break; \
        case 1: acc += v1 + v2; break; \
        case 2: acc += v2 + v3; break; \
        default: acc += v3 + v0; break; \
    } \
    pc++; \
    goto *tbl[prog[pc]]; \
}

static long eval_cg(const int *prog, int depth) {
    static void *tbl[33] = {
        &&L_OP_0,  &&L_OP_1,  &&L_OP_2,  &&L_OP_3,
        &&L_OP_4,  &&L_OP_5,  &&L_OP_6,  &&L_OP_7,
        &&L_OP_8,  &&L_OP_9,  &&L_OP_10, &&L_OP_11,
        &&L_OP_12, &&L_OP_13, &&L_OP_14, &&L_OP_15,
        &&L_OP_16, &&L_OP_17, &&L_OP_18, &&L_OP_19,
        &&L_OP_20, &&L_OP_21, &&L_OP_22, &&L_OP_23,
        &&L_OP_24, &&L_OP_25, &&L_OP_26, &&L_OP_27,
        &&L_OP_28, &&L_OP_29, &&L_OP_30, &&L_OP_31,
        &&L_HALT
    };
    int pc = 0;
    long acc = (depth > 0) ? eval_cg(prog, depth - 1) : 0;
    goto *tbl[prog[pc]];
    OP_HANDLER(0)  OP_HANDLER(1)  OP_HANDLER(2)  OP_HANDLER(3)
    OP_HANDLER(4)  OP_HANDLER(5)  OP_HANDLER(6)  OP_HANDLER(7)
    OP_HANDLER(8)  OP_HANDLER(9)  OP_HANDLER(10) OP_HANDLER(11)
    OP_HANDLER(12) OP_HANDLER(13) OP_HANDLER(14) OP_HANDLER(15)
    OP_HANDLER(16) OP_HANDLER(17) OP_HANDLER(18) OP_HANDLER(19)
    OP_HANDLER(20) OP_HANDLER(21) OP_HANDLER(22) OP_HANDLER(23)
    OP_HANDLER(24) OP_HANDLER(25) OP_HANDLER(26) OP_HANDLER(27)
    OP_HANDLER(28) OP_HANDLER(29) OP_HANDLER(30) OP_HANDLER(31)
L_HALT:
    return acc;
}

int main(void) {
    int prog[5] = { 0, 7, 19, 31, 32 };
    long r = eval_cg(prog, 4000);
    return (r > 0) ? 0 : 1;
}
EOF
gcc -O2 "$TMP/ceval_frame_cg.c" -o "$TMP/ceval_frame_cg_gcc"
"$PCC" -O -std=c11 "$TMP/ceval_frame_cg.c" -o "$TMP/ceval_frame_cg_pcc"
"$TMP/ceval_frame_cg_gcc"
"$TMP/ceval_frame_cg_pcc"
echo "[PASS] 8. Compact stack frame across 32 leading-label computed-goto handlers & 4000-deep recursion (#1322)"

echo "=== [PASS] All E2E Computed Goto tests passed ==="
