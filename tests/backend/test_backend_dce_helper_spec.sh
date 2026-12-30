#!/usr/bin/env bash
# =======================================================================
# Backend Output DCE Phase 3e: Runtime Helper Specialization
# (scm-cc? pruning/inlining, pf removal & return-type decode/print)
# (Issue #1353)
# =======================================================================
set -euo pipefail

BOOT="${BOOT:-./bin/proteus-boot}"
PVM="${PVM:-./bin/proteus-vm}"
PCC="${PCC:-./bin/proteus-cc}"
PREVIEW_WASM="${PREVIEW_WASM:-build/proteus-codegen-preview.wasm}"
TMP_DIR="build/tests/test_backend_dce_helper_spec"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

PASS=0
FAIL=0

ok() { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL + 1)); }

check_eq() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then ok "$label"; else fail "$label (got='$got', want='$want')"; fi
}
check_absent() {
  local label="$1" file="$2" pat="$3"
  if ! grep -qF "$pat" "$file"; then ok "$label"; else fail "$label (unexpected '$pat' in $file)"; fi
}
check_contains() {
  local label="$1" file="$2" pat="$3"
  if grep -qF "$pat" "$file"; then ok "$label"; else fail "$label (missing '$pat' in $file)"; fi
}
check_lt() {
  local label="$1" a="$2" b="$3"
  if [ "$a" -lt "$b" ]; then ok "$label ($a < $b)"; else fail "$label (expected $a < $b)"; fi
}

echo "=== [1/4] Fixnum-only decode/print specialization & scm-u8 removal ==="
for spec in "add:(+ 1 1):2" "sub:(- 10 3):7"; do
  IFS=: read -r name expr want <<< "$spec"
  printf '%s\n' "$expr" > "$TMP_DIR/${name}.scm"
  "$BOOT" --target=scheme --no-dce-output "$TMP_DIR/${name}.scm" -o "$TMP_DIR/${name}_off.scm"
  "$BOOT" --target=scheme --dce-output "$TMP_DIR/${name}.scm" -o "$TMP_DIR/${name}_on.scm"
  off_sz=$(wc -c < "$TMP_DIR/${name}_off.scm")
  on_sz=$(wc -c < "$TMP_DIR/${name}_on.scm")
  echo "  [INFO] ${name}/scheme: ${off_sz} B -> ${on_sz} B"
  check_lt "${name}/scheme shrunk" "$on_sz" "$off_sz"
  for sym in "scm-u8" "integer->char" "#f" "#t" "()" "(define (scm-decode-val "; do
    check_absent "${name}/scheme drops ${sym}" "$TMP_DIR/${name}_on.scm" "$sym"
  done
  check_eq "${name}/scheme proteus-vm=$want" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/${name}_on.scm" 2>/dev/null || true)" "$want"
  if command -v gosh >/dev/null 2>&1; then
    check_eq "${name}/scheme gosh=$want" "$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$TMP_DIR/${name}_on.scm" 2>/dev/null || true)" "$want"
  fi
done

if [ -f "$PREVIEW_WASM" ] && command -v node >/dev/null 2>&1; then
  PREVIEW_WASM="$PREVIEW_WASM" TMP_DIR="$TMP_DIR" node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
const hostCode = fs.readFileSync("site/proteus-wasm-host.js", "utf8");
const { createProteusHost } = await import(
  "data:text/javascript;base64," + Buffer.from(hostCode).toString("base64")
);
const mod = await WebAssembly.compile(fs.readFileSync(process.env.PREVIEW_WASM));
const tmp = process.env.TMP_DIR;
async function runPreview(stdin) {
  const h = createProteusHost({ stdin, maxOutputBytes: 512 * 1024 });
  const inst = await WebAssembly.instantiate(mod, h.imports);
  h.setMemory(inst.exports.memory);
  const rc = Number(inst.exports.proteus_main());
  assert.equal(rc, 0, `rc=${rc}`);
  return h.getStdout().slice(3).split("\x1f")[0];
}
const off = await runPreview("#!target=scheme\n#!mode=scheme\n#!dce=0\n(+ 1 1)\n");
const on  = await runPreview("#!target=scheme\n#!mode=scheme\n#!dce=1\n(+ 1 1)\n");
fs.writeFileSync(`${tmp}/slim_add_on.scm`, on);
console.log(`  [INFO] slim (+ 1 1)/scheme: ${off.length} B -> ${on.length} B`);
'
  for sym in "scm-u8" "integer->char" "#f" "#t" "()" "(define (scm-decode-val "; do
    check_absent "slim (+ 1 1)/scheme drops ${sym}" "$TMP_DIR/slim_add_on.scm" "$sym"
  done
  check_absent "slim (+ 1 1)/scheme drops flags (make-vector 2 0)" "$TMP_DIR/slim_add_on.scm" "(make-vector 2 0)"
  check_absent "slim (+ 1 1)/scheme drops scm-set-cmp!" "$TMP_DIR/slim_add_on.scm" "scm-set-cmp!"
  check_eq "slim (+ 1 1)/scheme proteus-vm=2" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/slim_add_on.scm" 2>/dev/null || true)" "2"
fi

echo "=== [2/4] scm-cc? specialization, pf removal & inlining ==="
cat <<'EOF' > "$TMP_DIR/fib10.scm"
(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/fib10_on.scm"
echo "  [INFO] fib10/scheme: $(wc -c < "$TMP_DIR/fib10_on.scm") B"
check_contains "fib10/scheme 2-slot flags (no pf)" "$TMP_DIR/fib10_on.scm" "(make-vector 2 0)"
check_absent "fib10/scheme drops flags slot 2" "$TMP_DIR/fib10_on.scm" "(vector-ref flags 2)"
for sym in "((jl" "((jle" "((jb" "((jbe" "((ja" "((jae" "((jp" "((jnp" "scm-u8" "integer->char" "(define (scm-decode-val "; do
  check_absent "fib10/scheme drops ${sym}" "$TMP_DIR/fib10_on.scm" "$sym"
done
check_eq "fib10/scheme proteus-vm=55" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/fib10_on.scm" 2>/dev/null || true)" "55"
if command -v gosh >/dev/null 2>&1; then
  check_eq "fib10/scheme gosh=55" "$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$TMP_DIR/fib10_on.scm" 2>/dev/null || true)" "55"
fi

"$BOOT" --target=scheme-high --dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/fib10_hi.scm"
echo "  [INFO] fib10/scheme-high: $(wc -c < "$TMP_DIR/fib10_hi.scm") B"
for sym in "scm-u8" "integer->char" "((jl" "((jle" "((jb" "((ja" "((jp" "((jnp"; do
  check_absent "fib10/scheme-high drops ${sym}" "$TMP_DIR/fib10_hi.scm" "$sym"
done
check_eq "fib10/scheme-high proteus-vm=55" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/fib10_hi.scm" 2>/dev/null || true)" "55"
if command -v gosh >/dev/null 2>&1; then
  check_eq "fib10/scheme-high gosh=55" "$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$TMP_DIR/fib10_hi.scm" 2>/dev/null || true)" "55"
fi

# Small cc-count program (<= 6): scm-cc? completely inlined & dropped
cat <<'EOF' > "$TMP_DIR/max2.scm"
(define (max2 a b) (if (> a b) a b))
(max2 7 3)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/max2.scm" -o "$TMP_DIR/max2_on.scm"
check_absent "max2/scheme inlines and drops scm-cc?" "$TMP_DIR/max2_on.scm" "(define (scm-cc?"
check_absent "max2/scheme drops scm-u8" "$TMP_DIR/max2_on.scm" "scm-u8"
check_contains "max2/scheme 2-slot flags" "$TMP_DIR/max2_on.scm" "(make-vector 2 0)"
check_eq "max2/scheme proteus-vm=7" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/max2_on.scm" 2>/dev/null || true)" "7"
if command -v gosh >/dev/null 2>&1; then
  check_eq "max2/scheme gosh=7" "$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$TMP_DIR/max2_on.scm" 2>/dev/null || true)" "7"
fi

"$BOOT" --target=scheme-high --dce-output "$TMP_DIR/max2.scm" -o "$TMP_DIR/max2_hi.scm"
check_absent "max2/scheme-high inlines and drops scm-cc?" "$TMP_DIR/max2_hi.scm" "(define (scm-cc?"
check_absent "max2/scheme-high drops scm-u8" "$TMP_DIR/max2_hi.scm" "scm-u8"
check_eq "max2/scheme-high proteus-vm=7" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/max2_hi.scm" 2>/dev/null || true)" "7"

echo "=== [3/4] Single/multi scalar tag specialization & Fail-Closed safety ==="
cat <<'EOF' > "$TMP_DIR/bool_dyn.scm"
(define (is0 x) (= x 0))
(is0 1)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/bool_dyn.scm" -o "$TMP_DIR/bool_on.scm"
check_absent "bool_dyn/scheme drops scm-u8" "$TMP_DIR/bool_on.scm" "scm-u8"
check_absent "bool_dyn/scheme drops integer->char" "$TMP_DIR/bool_on.scm" "integer->char"
check_eq "bool_dyn/scheme proteus-vm=#f" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/bool_on.scm" 2>/dev/null || true)" "#f"

printf '%s\n' '(<= 1 2)' > "$TMP_DIR/bool_t.scm"
"$BOOT" --target=scheme --dce-output "$TMP_DIR/bool_t.scm" -o "$TMP_DIR/bool_t_on.scm"
check_absent "bool_t/scheme drops scm-u8" "$TMP_DIR/bool_t_on.scm" "scm-u8"
check_eq "bool_t/scheme proteus-vm=#t" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/bool_t_on.scm" 2>/dev/null || true)" "#t"

printf '%s\n' '#\a' > "$TMP_DIR/char_only.scm"
"$BOOT" --target=scheme --dce-output "$TMP_DIR/char_only.scm" -o "$TMP_DIR/char_on.scm"
check_contains "char_only/scheme retains integer->char" "$TMP_DIR/char_on.scm" "integer->char"
check_contains "char_only/scheme retains scm-u8" "$TMP_DIR/char_on.scm" "scm-u8"
check_absent "char_only/scheme drops #f clause" "$TMP_DIR/char_on.scm" "#f"
check_eq "char_only/scheme proteus-vm=#\\a" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/char_on.scm" 2>/dev/null || true)" '#\a'

printf '%s\n' "(quote ())" > "$TMP_DIR/null_only.scm"
"$BOOT" --target=scheme --dce-output "$TMP_DIR/null_only.scm" -o "$TMP_DIR/null_on.scm"
check_absent "null_only/scheme drops scm-u8" "$TMP_DIR/null_on.scm" "scm-u8"
check_eq "null_only/scheme proteus-vm=()" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/null_on.scm" 2>/dev/null || true)" "()"

for spec in '0:1' '1:#\a'; do
  arg="${spec%%:*}"
  want="${spec#*:}"
  cat <<EOF > "$TMP_DIR/mix_${arg}.scm"
(define (pick x) (if (= x 0) 1 #\\a))
(pick ${arg})
EOF
  "$BOOT" --target=scheme --dce-output "$TMP_DIR/mix_${arg}.scm" -o "$TMP_DIR/mix_${arg}_on.scm"
  if [ "$arg" = "1" ]; then
    check_contains "mix(${arg})/scheme retains integer->char" "$TMP_DIR/mix_${arg}_on.scm" "integer->char"
  else
    check_absent "mix(${arg})/scheme folds to fixnum (drops integer->char)" "$TMP_DIR/mix_${arg}_on.scm" "integer->char"
  fi
  check_absent "mix(${arg})/scheme drops #f clause" "$TMP_DIR/mix_${arg}_on.scm" "#f"
  check_eq "mix(${arg})/scheme proteus-vm=${want}" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/mix_${arg}_on.scm" 2>/dev/null || true)" "$want"
done

# True dynamic multi-type scalar via non-constant global (mask = FIXNUM | CHAR = 9)
cat <<'EOF' > "$TMP_DIR/dyn_mix.scm"
(define (pick x) (if (= x 0) 1 #\a))
(define (call-both a b)
  (if (= a b) (pick 0) (pick 1)))
(define (test-it x)
  (if (= x 0) (call-both 0 0) (call-both 0 1)))
(test-it 1)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/dyn_mix.scm" -o "$TMP_DIR/dyn_mix_on.scm"
check_eq "dyn_mix/scheme proteus-vm=#\\a" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/dyn_mix_on.scm" 2>/dev/null || true)" '#\a'
cat <<'EOF' > "$TMP_DIR/dyn_mix_rt.scm"
(define (pick x) (if (= x 0) 1 #\a))
(pick (if (= (let ((x 0)) (set! x 1) x) 0) 0 1))
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/dyn_mix_rt.scm" -o "$TMP_DIR/dyn_mix_rt_on.scm"
check_eq "dyn_mix_rt/scheme proteus-vm=#\\a" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/dyn_mix_rt_on.scm" 2>/dev/null || true)" '#\a'

cat <<'EOF' > "$TMP_DIR/mix_str.scm"
(define (pick2 x) (if (= x 0) 1 "hi"))
(pick2 0)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/mix_str.scm" -o "$TMP_DIR/mix_str_on.scm"
check_contains "mix_str/scheme Fail-Closed retains scm-decode-val" "$TMP_DIR/mix_str_on.scm" "scm-decode-val"
check_eq "mix_str/scheme proteus-vm=1" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/mix_str_on.scm" 2>/dev/null || true)" "1"

cat <<'EOF' > "$TMP_DIR/disp_fix.scm"
(display "ok")
(newline)
42
EOF
"$BOOT" --allow-extern --target=scheme --dce-output "$TMP_DIR/disp_fix.scm" -o "$TMP_DIR/disp_fix_on.scm"
check_contains "disp_fix/scheme retains full scm-decode-val for display" "$TMP_DIR/disp_fix_on.scm" "scm-decode-val"
check_eq "disp_fix/scheme output=ok/42" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/disp_fix_on.scm" 2>/dev/null || true)" $'ok\n42'

echo "=== [4/4] IEEE-754 NaN fcmp preservation & non-DCE byte-identity ==="
cat <<'EOF' > "$TMP_DIR/nan_cmp.c"
int main(void) {
    volatile double z = 0.0;
    double nan = z / z;
    int r = 0;
    if (nan < 1.0)  r |= 1;
    if (nan == nan) r |= 2;
    if (nan != nan) r |= 4;
    if (nan <= 1.0) r |= 8;
    return r;
}
EOF
"$PCC" --target=scheme --dce-output "$TMP_DIR/nan_cmp.c" -o "$TMP_DIR/nan_cmp_on.scm"
check_contains "nan_cmp/scheme retains 3-slot flags" "$TMP_DIR/nan_cmp_on.scm" "(make-vector 3 0)"
check_contains "nan_cmp/scheme retains pf check" "$TMP_DIR/nan_cmp_on.scm" "(vector-ref flags 2)"
set +e; "$PVM" "$TMP_DIR/nan_cmp_on.scm" >/dev/null 2>&1; nan_rc=$?; set -e
check_eq "nan_cmp/scheme IEEE-754 exit=4" "$nan_rc" "4"

"$BOOT" --target=scheme "$TMP_DIR/fib10.scm" -o "$TMP_DIR/def.scm"
"$BOOT" --target=scheme --no-dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/nodce.scm"
cmp -s "$TMP_DIR/def.scm" "$TMP_DIR/nodce.scm" && ok "--no-dce-output byte-identical (scheme)" || fail "--no-dce-output byte-identical (scheme)"

"$BOOT" --target=scheme-high "$TMP_DIR/fib10.scm" -o "$TMP_DIR/def_hi.scm"
"$BOOT" --target=scheme-high --no-dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/nodce_hi.scm"
cmp -s "$TMP_DIR/def_hi.scm" "$TMP_DIR/nodce_hi.scm" && ok "--no-dce-output byte-identical (scheme-high)" || fail "--no-dce-output byte-identical (scheme-high)"

echo "=== Summary: PASS=${PASS} FAIL=${FAIL} ==="
[ "$FAIL" -eq 0 ]
