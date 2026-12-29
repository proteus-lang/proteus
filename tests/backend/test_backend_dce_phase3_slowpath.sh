#!/usr/bin/env bash
# =======================================================================
# Backend Output DCE Phase 3a Test Suite (Issue #1349)
# Tests constant, interval, and tag-mask propagation in Pass 135
# (--dce-output / #!dce=1) for unreachable slow-path pruning:
#   1. Slim pipeline / Playground preview Wasm (#!dce=1):
#      (+ 1 1), (- 10 3), (* 6 7) across scheme / c / x86-64 / aarch64
#      -> zero bin_imm_slow / __proteus_slow_proteus_fn_num_ / slowpath store
#      -> exact runtime execution on proteus-vm.
#   2. CLI --dce-output constant & bounded-range fixnum folding:
#      acyclic leaf functions + bitwise/comparison + multi-backend parity
#      (scheme / c / x86-64 / aarch64 / wasm).
#   3. Fixnum boundary overflow preservation (CWE-190 Fail-Closed):
#      4 bignum-promotion boundary expressions + near-max leaf constant
#      -> slow-path stubs strictly PRESERVED & exact bignum outputs.
#   4. Fail-Closed & non-DCE default invariance:
#      --no-dce-output byte-identical to default, recursive fib(10),
#      dynamic branch function, and %inline-asm retention.
# =======================================================================
set -euo pipefail

BOOT="${PROTEUS_BOOT:-./bin/proteus-boot}"
PCC="${PROTEUS_CC:-./bin/proteus-cc}"
PVM="${PROTEUS_VM:-./bin/proteus-vm}"
PCNG="${PROTEUS_CNG:-./bin/proteus-cng}"
PREVIEW_WASM="${PROTEUS_PREVIEW_WASM:-build/proteus-codegen-preview.wasm}"

TMP_DIR="build/tests/test_backend_dce_phase3_slowpath"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

PASS=0
FAIL=0

ok()   { PASS=$((PASS + 1)); echo "  [PASS] $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  [FAIL] $1" >&2; }

check_eq() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then
    ok "$label"
  else
    fail "$label (got='$got' want='$want')"
  fi
}

check_contains() {
  local label="$1" file="$2" pat="$3"
  if grep -qF "$pat" "$file"; then
    ok "$label"
  else
    fail "$label (missing '$pat' in $file)"
  fi
}

check_absent() {
  local label="$1" file="$2" pat="$3"
  if ! grep -qF "$pat" "$file"; then
    ok "$label"
  else
    fail "$label (unexpected '$pat' in $file)"
  fi
}

check_files_identical() {
  local label="$1" f1="$2" f2="$3"
  if cmp -s "$f1" "$f2"; then
    ok "$label"
  else
    fail "$label (files differ: $f1 vs $f2)"
  fi
}

echo "=== [1/4] Slim pipeline / Playground preview Wasm (#!dce=1) ==="
if [ -f "$PREVIEW_WASM" ] && command -v node >/dev/null 2>&1; then
  PREVIEW_WASM="$PREVIEW_WASM" TMP_DIR="$TMP_DIR" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";

const hostCode = fs.readFileSync("site/proteus-wasm-host.js", "utf8");
const { createProteusHost } = await import(
  "data:text/javascript;base64," + Buffer.from(hostCode).toString("base64")
);
const bytes = fs.readFileSync(process.env.PREVIEW_WASM);
const mod = await WebAssembly.compile(bytes);
const tmp = process.env.TMP_DIR;

async function runPreview(stdin) {
  const h = createProteusHost({ stdin, maxOutputBytes: 512 * 1024 });
  const inst = await WebAssembly.instantiate(mod, h.imports);
  h.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  assert.equal(rc, 0, `preview rc=${rc} out=${h.getStdout().slice(0, 200)}`);
  assert.ok(h.getStdout().startsWith("OK\n"), "missing OK prefix");
  return h.getStdout().slice(3).split("\x1f")[0];
}

const cases = [
  ["add", "(+ 1 1)"],
  ["sub", "(- 10 3)"],
  ["mul", "(* 6 7)"],
];
const targets = ["scheme", "c", "x86-64", "aarch64"];
for (const [name, src] of cases) {
  for (const tgt of targets) {
    const offText = await runPreview(`#!target=${tgt}\n#!mode=scheme\n#!dce=0\n${src}\n`);
    const onText  = await runPreview(`#!target=${tgt}\n#!mode=scheme\n#!dce=1\n${src}\n`);
    fs.writeFileSync(`${tmp}/slim_${name}_${tgt}_off.txt`, offText);
    fs.writeFileSync(`${tmp}/slim_${name}_${tgt}_on.txt`, onText);
    assert.ok(onText.length < offText.length, `${name}/${tgt}: expected size reduction (${offText.length} -> ${onText.length})`);
    console.log(`  [INFO] slim ${name}/${tgt}: ${offText.length} B -> ${onText.length} B`);
  }
}
'
  for spec in "add:2" "sub:7" "mul:42"; do
    name="${spec%%:*}"
    want="${spec##*:}"
    for tgt in scheme c x86-64 aarch64; do
      f="$TMP_DIR/slim_${name}_${tgt}_on.txt"
      check_absent "slim ${name}/${tgt} no bin_imm_slow" "$f" "bin_imm_slow"
      check_absent "slim ${name}/${tgt} no add_slow" "$f" "add_slow"
      check_absent "slim ${name}/${tgt} no sub_slow" "$f" "sub_slow"
      check_absent "slim ${name}/${tgt} no mul_slow" "$f" "mul_slow"
      check_absent "slim ${name}/${tgt} no __proteus_slow_proteus_fn_num_" "$f" "__proteus_slow_proteus_fn_num_"
    done
    if [ "$name" = "mul" ]; then
      # (* 6 7) spills operand 6 into (%stack -8) BEFORE %mul-overflow in the entry block;
      # dead-store elimination of that pre-op spill is Issue #1354 (Phase 3f).
      # Verify zero slowpath stores remain (only <= 1 call site in entry block).
      mul_store_calls="$(grep -v "^(define " "$TMP_DIR/slim_mul_scheme_on.txt" | grep -cF "scm-store-u64!" || true)"
      if [ "$mul_store_calls" -le 1 ]; then
        ok "slim mul/scheme no slowpath scm-store-u64! (pre-op spill calls=$mul_store_calls, #1354 DSE pending)"
      else
        fail "slim mul/scheme unexpected scm-store-u64! call count=$mul_store_calls (expected <= 1)"
      fi
    else
      check_absent "slim ${name}/scheme no slowpath scm-store-u64!" "$TMP_DIR/slim_${name}_scheme_on.txt" "scm-store-u64!"
    fi
    got_vm="$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/slim_${name}_scheme_on.txt" 2>/dev/null || true)"
    check_eq "slim ${name}/scheme proteus-vm result" "$got_vm" "$want"
  done
else
  echo "  [SKIP] $PREVIEW_WASM or node unavailable"
fi

echo "=== [2/4] CLI --dce-output constant & bounded-range fixnum folding ==="
cat <<'EOF' > "$TMP_DIR/range_add.scm"
(define (f x) (+ x 1))
(+ (f 10) (f 20))
EOF

cat <<'EOF' > "$TMP_DIR/range_arith.scm"
(define (g a b) (+ (* a 2) (- b 1)))
(+ (g 10 5) (g 20 8))
EOF

cat <<'EOF' > "$TMP_DIR/range_neg_bit.scm"
(define (h x) (+ (bitwise-and x 255) 10))
(+ (h 300) (h 12))
EOF

for spec in "range_add:32" "range_arith:71" "range_neg_bit:76"; do
  name="${spec%%:*}"
  want="${spec##*:}"
  src="$TMP_DIR/${name}.scm"

  "$BOOT" --target=scheme --dce-output "$src" -o "$TMP_DIR/${name}.scm.out"
  "$BOOT" --target=c --dce-output "$src" -o "$TMP_DIR/${name}.c"
  "$BOOT" --target=x86_64 --dce-output "$src" -o "$TMP_DIR/${name}.s"
  "$BOOT" --target=aarch64 --dce-output "$src" -o "$TMP_DIR/${name}.aarch64.s"

  for ext in scm.out c s aarch64.s; do
    f="$TMP_DIR/${name}.${ext}"
    check_absent "cli ${name}.${ext} no add_slow" "$f" "add_slow"
    check_absent "cli ${name}.${ext} no sub_slow" "$f" "sub_slow"
    check_absent "cli ${name}.${ext} no mul_slow" "$f" "mul_slow"
    check_absent "cli ${name}.${ext} no bin_imm_slow" "$f" "bin_imm_slow"
    check_absent "cli ${name}.${ext} no __proteus_slow_proteus_fn_num_" "$f" "__proteus_slow_proteus_fn_num_"
  done

  got_vm="$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/${name}.scm.out" 2>/dev/null || true)"
  check_eq "cli ${name} scheme proteus-vm" "$got_vm" "$want"

  if command -v gcc >/dev/null 2>&1; then
    gcc -O2 -Wall -Wextra -Werror "$TMP_DIR/${name}.c" -o "$TMP_DIR/${name}_c_bin"
    got_c="$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/${name}_c_bin" 2>/dev/null || true)"
    check_eq "cli ${name} C -Werror exec" "$got_c" "$want"
  fi

  if command -v as >/dev/null 2>&1 && command -v ld >/dev/null 2>&1; then
    as "$TMP_DIR/${name}.s" -o "$TMP_DIR/${name}.o"
    ld "$TMP_DIR/${name}.o" -o "$TMP_DIR/${name}_x86_bin"
    got_x86="$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/${name}_x86_bin" 2>/dev/null || true)"
    check_eq "cli ${name} x86-64 ELF exec" "$got_x86" "$want"
  fi

  if command -v aarch64-linux-gnu-as >/dev/null 2>&1 && command -v aarch64-linux-gnu-ld >/dev/null 2>&1 && command -v qemu-aarch64 >/dev/null 2>&1; then
    aarch64-linux-gnu-as "$TMP_DIR/${name}.aarch64.s" -o "$TMP_DIR/${name}.aarch64.o"
    aarch64-linux-gnu-ld "$TMP_DIR/${name}.aarch64.o" -o "$TMP_DIR/${name}_a64_bin"
    rc_a64=0
    qemu-aarch64 "$TMP_DIR/${name}_a64_bin" || rc_a64=$?
    check_eq "cli ${name} aarch64 qemu exit" "$rc_a64" "$want"
  fi

  "$BOOT" --target=wasm --dce-output "$src" -o "$TMP_DIR/${name}.wasm"
  if command -v node >/dev/null 2>&1; then
    got_wasm="$(node --input-type=module -e '
import fs from "node:fs";
const bytes = fs.readFileSync(process.argv[1]);
const inst = await WebAssembly.instantiate(bytes, {});
console.log(String(inst.instance.exports.proteus_main()));
' "$TMP_DIR/${name}.wasm" 2>/dev/null || true)"
    check_eq "cli ${name} wasm exec" "$got_wasm" "$want"
  fi
done

# Also test standalone (+ 1 1) through CLI --dce-output
cat <<'EOF' > "$TMP_DIR/min_add.scm"
(+ 1 1)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/min_add.scm" -o "$TMP_DIR/min_add.scm.out"
check_absent "cli min_add no bin_imm_slow" "$TMP_DIR/min_add.scm.out" "bin_imm_slow"
check_absent "cli min_add no __proteus_slow_" "$TMP_DIR/min_add.scm.out" "__proteus_slow_"
check_eq "cli min_add proteus-vm" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/min_add.scm.out" 2>/dev/null || true)" "2"

echo "=== [3/4] Fixnum boundary overflow preservation (CWE-190 Fail-Closed) ==="
cat <<'EOF' > "$TMP_DIR/ovf_add.scm"
(+ (- (expt 2 61) 1) 1)
EOF
cat <<'EOF' > "$TMP_DIR/ovf_sub.scm"
(- (- 0 (expt 2 61)) 1)
EOF
cat <<'EOF' > "$TMP_DIR/ovf_mul.scm"
(* (expt 2 31) (expt 2 31))
EOF
cat <<'EOF' > "$TMP_DIR/ovf_neg.scm"
(- 0 (- 0 (expt 2 61)))
EOF
cat <<'EOF' > "$TMP_DIR/ovf_near_max.scm"
(define (near-max) 2305843009213693951)
(+ (near-max) 1)
EOF

for spec in \
  "ovf_add:2305843009213693952:#(bignum 1 #(0 0 2))" \
  "ovf_sub:-2305843009213693953:#(bignum -1 #(1 0 2))" \
  "ovf_mul:4611686018427387904:#(bignum 1 #(0 0 4))" \
  "ovf_neg:2305843009213693952:#(bignum 1 #(0 0 2))" \
  "ovf_near_max:2305843009213693952:#(bignum 1 #(0 0 2))"; do
  name="${spec%%:*}"
  rest="${spec#*:}"
  want="${rest%%:*}"
  want_vec="${rest#*:}"
  src="$TMP_DIR/${name}.scm"

  # 1. Verify slowpath stays preserved in --dce-output IR/Scheme emission
  "$BOOT" --target=scheme --dce-output "$src" -o "$TMP_DIR/${name}.scm.out"
  check_contains "boundary ${name} preserves __proteus_slow_proteus_fn_num_" "$TMP_DIR/${name}.scm.out" "__proteus_slow_proteus_fn_num_"

  # 2. Verify exact bignum promotion result with Proteus runtime (proteus/vm/cng)
  if [ -x ./bin/proteus ]; then
    got_aot="$(./bin/proteus -p "$src" 2>/dev/null || true)"
    check_eq "boundary ${name} proteus bignum result" "$got_aot" "$want"
  fi
  got_vm="$("$PVM" -p "$src" 2>/dev/null || true)"
  check_eq "boundary ${name} VM bignum result" "$got_vm" "$want"
  got_cng="$("$PCNG" -p "$src" 2>/dev/null || true)"
  check_eq "boundary ${name} CNG bignum result" "$got_cng" "$want"

  # 3. Verify --dce-output native compilation with stdlib returns exact bignum vector
  if [ -f build/proteus_stdlib_gc.o ]; then
    "$BOOT" --allow-extern --target=x86_64 --dce-output "$src" -o "$TMP_DIR/${name}.s"
    if command -v as >/dev/null 2>&1 && command -v ld >/dev/null 2>&1; then
      as "$TMP_DIR/${name}.s" -o "$TMP_DIR/${name}.o"
      ld "$TMP_DIR/${name}.o" build/proteus_stdlib_gc.o -o "$TMP_DIR/${name}_bin"
      got_bin="$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/${name}_bin" 2>/dev/null || true)"
      check_eq "boundary ${name} --dce-output ELF bignum result" "$got_bin" "$want_vec"
    fi
  fi
done

echo "=== [4/4] Fail-Closed & non-DCE default invariance ==="
cat <<'EOF' > "$TMP_DIR/dyn_fib.scm"
(define (fib n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))
(define (h p x) (if p (+ x 1) (- x 1)))
(+ (fib 10) (h #t 10))
EOF

"$BOOT" --target=scheme "$TMP_DIR/dyn_fib.scm" -o "$TMP_DIR/dyn_def.scm"
"$BOOT" --target=scheme --no-dce-output "$TMP_DIR/dyn_fib.scm" -o "$TMP_DIR/dyn_nodce.scm"
check_files_identical "--no-dce-output byte-identical to default" "$TMP_DIR/dyn_def.scm" "$TMP_DIR/dyn_nodce.scm"

"$BOOT" --target=c --dce-output "$TMP_DIR/dyn_fib.scm" -o "$TMP_DIR/dyn_fib.c"
if command -v gcc >/dev/null 2>&1; then
  gcc -O2 -Wall -Wextra -Werror "$TMP_DIR/dyn_fib.c" -o "$TMP_DIR/dyn_fib_bin"
  got_dyn="$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/dyn_fib_bin" 2>/dev/null || true)"
  check_eq "dyn_fib C --dce-output result" "$got_dyn" "66"
fi

cat <<'EOF' > "$TMP_DIR/inline_asm_c.c"
static int dead_helper(int x) { return x + 99; }
int main(void) {
  int v = 42;
  __asm__ volatile("" : "+r"(v));
  return v;
}
EOF
"$PCC" --target=c -S --dce-output "$TMP_DIR/inline_asm_c.c" -o "$TMP_DIR/inline_asm_c.out.c"
check_contains "%inline-asm Fail-Closed retains dead_helper" "$TMP_DIR/inline_asm_c.out.c" "dead_helper"

echo "=== Summary: PASS=$PASS FAIL=$FAIL ==="
[ "$FAIL" -eq 0 ]
