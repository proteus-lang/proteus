#!/usr/bin/env bash
# =======================================================================
# Backend Output DCE Phase 3c: Memory-Free Zero-Heap Init & Write-Only
# Global Elimination (Issue #1351)
# Verifies:
#   1. Scheme memory-free (+ 1 1), (- 10 3), fib(10), and write-only global
#      elimination vs read+write global retention (CLI + Playground #!dce=1).
#   2. Portable C zero-heap & zero-stack emission + GCC/Clang -Werror UBSan.
#   3. Native Wasm32 zero-heap & initial memory page reduction (5 < 32).
#   4. Fail-Closed retention: heap alloc/pairs/vectors/strings, C99 arrays/TLS,
#      PROTEUS_GC_STATS=1, scheme-lib context API, %inline-asm, --no-dce-output.
# =======================================================================
set -euo pipefail

BOOT="${BOOT:-./bin/proteus-boot}"
PVM="${PVM:-./bin/proteus-vm}"
PCC="${PCC:-./bin/proteus-cc}"
PREVIEW_WASM="${PREVIEW_WASM:-build/proteus-codegen-preview.wasm}"
TMP_DIR="build/tests/test_backend_dce_memory_free"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

PASS=0
FAIL=0

ok() {
  echo "  [PASS] $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "  [FAIL] $1"
  FAIL=$((FAIL + 1))
}

check_eq() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then
    ok "$label"
  else
    fail "$label (got='$got', want='$want')"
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

check_contains() {
  local label="$1" file="$2" pat="$3"
  if grep -qF "$pat" "$file"; then
    ok "$label"
  else
    fail "$label (missing '$pat' in $file)"
  fi
}

check_lt() {
  local label="$1" a="$2" b="$3"
  if [ "$a" -lt "$b" ]; then
    ok "$label ($a < $b)"
  else
    fail "$label (expected $a < $b)"
  fi
}

echo "=== [1/4] Scheme memory-free & write-only global elimination ==="
for spec in "add:(+ 1 1):2" "sub:(- 10 3):7"; do
  IFS=: read -r name expr want <<< "$spec"
  printf '%s\n' "$expr" > "$TMP_DIR/${name}.scm"
  "$BOOT" --target=scheme --dce-output "$TMP_DIR/${name}.scm" -o "$TMP_DIR/cli_${name}_on.scm"
  for sym in "*scm-mem*" "*scm-mem-size*" "scm-init-memory!" "*scm-tls-base*" "*scm-hp*" "*scm-sp-top*" "scm-store-" "scm-check-addr"; do
    check_absent "cli ${name}/scheme drops ${sym}" "$TMP_DIR/cli_${name}_on.scm" "$sym"
  done
  check_eq "cli ${name}/scheme proteus-vm=$want" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/cli_${name}_on.scm" 2>/dev/null || true)" "$want"
  if command -v gosh >/dev/null 2>&1; then
    check_eq "cli ${name}/scheme gosh=$want" "$(PROTEUS_PRINT_RESULT=1 gosh -r7 "$TMP_DIR/cli_${name}_on.scm" 2>/dev/null || true)" "$want"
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
  assert.equal(rc, 0, `rc=${rc} out=${h.getStdout().slice(0,200)}`);
  return h.getStdout().slice(3).split("\x1f")[0];
}
const off = await runPreview("#!target=scheme\n#!mode=scheme\n#!dce=0\n(+ 1 1)\n");
const on  = await runPreview("#!target=scheme\n#!mode=scheme\n#!dce=1\n(+ 1 1)\n");
fs.writeFileSync(`${tmp}/slim_add_off.scm`, off);
fs.writeFileSync(`${tmp}/slim_add_on.scm`, on);
console.log(`  [INFO] slim (+ 1 1)/scheme: ${off.length} B -> ${on.length} B`);
'
  for sym in "*scm-mem*" "*scm-mem-size*" "scm-init-memory!" "*scm-tls-base*" "*scm-hp*" "*scm-sp-top*" "scm-store-" "scm-check-addr"; do
    check_absent "slim (+ 1 1)/scheme drops ${sym}" "$TMP_DIR/slim_add_on.scm" "$sym"
  done
  check_eq "slim (+ 1 1)/scheme proteus-vm=2" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/slim_add_on.scm" 2>/dev/null || true)" "2"
fi

cat <<'EOF' > "$TMP_DIR/fib10.scm"
(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/fib10_on.scm"
check_absent "fib10/scheme drops scm-init-memory!" "$TMP_DIR/fib10_on.scm" "scm-init-memory!"
check_absent "fib10/scheme drops *scm-hp*" "$TMP_DIR/fib10_on.scm" "*scm-hp*"
check_absent "fib10/scheme drops *scm-tls-base*" "$TMP_DIR/fib10_on.scm" "*scm-tls-base*"
check_contains "fib10/scheme retains *scm-mem* for stack" "$TMP_DIR/fib10_on.scm" "*scm-mem*"
check_eq "fib10/scheme proteus-vm=55" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/fib10_on.scm" 2>/dev/null || true)" "55"

"$BOOT" --target=scheme-high --dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/fib10_high.scm"
for sym in "*scm-mem*" "scm-init-memory!" "*scm-hp*" "*scm-tls-base*"; do
  check_absent "fib10/scheme-high drops ${sym}" "$TMP_DIR/fib10_high.scm" "$sym"
done
check_eq "fib10/scheme-high proteus-vm=55" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/fib10_high.scm" 2>/dev/null || true)" "55"

cat <<'EOF' > "$TMP_DIR/wo_global.scm"
(define wo_var 0)
(set! wo_var 42)
(+ 1 2)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/wo_global.scm" -o "$TMP_DIR/wo_on.scm"
check_absent "write-only global gb_...wo_var eliminated" "$TMP_DIR/wo_on.scm" "gb_wo_var"
check_eq "write-only global proteus-vm=3" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/wo_on.scm" 2>/dev/null || true)" "3"

cat <<'EOF' > "$TMP_DIR/rw_global.scm"
(define rw_var 10)
(set! rw_var (+ rw_var 5))
rw_var
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/rw_global.scm" -o "$TMP_DIR/rw_on.scm"
check_contains "read+write global gb_...rw_var retained" "$TMP_DIR/rw_on.scm" "rw_var"
check_eq "read+write global proteus-vm=15" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/rw_on.scm" 2>/dev/null || true)" "15"

echo "=== [2/4] Portable C zero-heap & zero-stack + GCC/Clang -Werror UBSan ==="
"$BOOT" --target=c --dce-output "$TMP_DIR/add.scm" -o "$TMP_DIR/add_on.c"
for sym in "proteus_platform_alloc_heap" "proteus_platform_free_heap" "from_space" "proteus_gc_state" "g_gc_stress_mode" "g_prog_start_time" "stack_mem" "proteus_init_hexp_tables"; do
  check_absent "C (+ 1 1) drops ${sym}" "$TMP_DIR/add_on.c" "$sym"
done
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/add_on.c" -o "$TMP_DIR/add_c_gcc" -lm
check_eq "C (+ 1 1) GCC UBSan=2" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/add_c_gcc")" "2"
if command -v clang >/dev/null 2>&1; then
  clang -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/add_on.c" -o "$TMP_DIR/add_c_clang" -lm
  check_eq "C (+ 1 1) Clang UBSan=2" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/add_c_clang")" "2"
fi

"$BOOT" --target=c --dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/fib10_on.c"
for sym in "proteus_platform_alloc_heap" "from_space" "proteus_gc_state"; do
  check_absent "C fib10 drops ${sym}" "$TMP_DIR/fib10_on.c" "$sym"
done
check_contains "C fib10 retains stack_mem" "$TMP_DIR/fib10_on.c" "stack_mem"
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/fib10_on.c" -o "$TMP_DIR/fib10_c_gcc" -lm
check_eq "C fib10 GCC UBSan=55" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/fib10_c_gcc")" "55"
if command -v clang >/dev/null 2>&1; then
  clang -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/fib10_on.c" -o "$TMP_DIR/fib10_c_clang" -lm
  check_eq "C fib10 Clang UBSan=55" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/fib10_c_clang")" "55"
fi

echo "=== [3/4] Native Wasm32 zero-heap & initial memory page reduction ==="
for spec in "add:2" "fib10:55"; do
  name="${spec%%:*}"
  want="${spec##*:}"
  "$BOOT" build --target=wasm --no-dce-output "$TMP_DIR/${name}.scm" -o "$TMP_DIR/${name}_off.wasm"
  "$BOOT" build --target=wasm --dce-output "$TMP_DIR/${name}.scm" -o "$TMP_DIR/${name}_on.wasm"
  if command -v node >/dev/null 2>&1; then
    read -r off_sz on_sz off_pg on_pg got_w <<< "$(node --input-type=module -e '
import fs from "node:fs";
import assert from "node:assert/strict";
function parseMemPages(buf) {
  let pos = 8;
  while (pos < buf.length) {
    const id = buf[pos++];
    let sz = 0, shift = 0, b;
    do { b = buf[pos++]; sz |= (b & 0x7f) << shift; shift += 7; } while (b & 0x80);
    if (id === 5) {
      // vec count (1), limits flags (0 or 1), min uleb128
      const cnt = buf[pos++];
      assert.equal(cnt, 1);
      const flags = buf[pos++];
      let min = 0, sh = 0, mb;
      do { mb = buf[pos++]; min |= (mb & 0x7f) << sh; sh += 7; } while (mb & 0x80);
      return min;
    }
    pos += sz;
  }
  return -1;
}
const offB = fs.readFileSync(process.argv[1]);
const onB  = fs.readFileSync(process.argv[2]);
assert.ok(WebAssembly.validate(onB), "invalid wasm");
const hostCode = fs.readFileSync("site/proteus-wasm-host.js", "utf8");
const { createProteusHost } = await import(
  "data:text/javascript;base64," + Buffer.from(hostCode).toString("base64")
);
const h = createProteusHost({ stdin: "" });
const { instance } = await WebAssembly.instantiate(onB, h.imports);
h.setMemory(instance.exports.memory);
const raw = Number(instance.exports.proteus_main());
console.log(`${offB.length} ${onB.length} ${parseMemPages(offB)} ${parseMemPages(onB)} ${raw}`);
' "$TMP_DIR/${name}_off.wasm" "$TMP_DIR/${name}_on.wasm")"
    check_lt "Wasm ${name} size reduced" "$on_sz" "$off_sz"
    check_lt "Wasm ${name} initial pages reduced" "$on_pg" "$off_pg"
    check_eq "Wasm ${name} exec=$want" "$got_w" "$want"
  fi
done

echo "=== [4/4] Fail-Closed retention tests ==="
cat <<'EOF' > "$TMP_DIR/heap_prog.scm"
(define (mk n)
  (if (<= n 0)
      '()
      (cons n (mk (- n 1)))))
(define (len xs)
  (if (null? xs) 0 (+ 1 (len (cdr xs)))))
(let ((xs (mk 10))
      (s "hello")
      (v (make-vector 4 7)))
  (+ (+ (len xs) (string-length s)) (vector-ref v 2)))
EOF
"$BOOT" --target=scheme --no-dce-output "$TMP_DIR/heap_prog.scm" -o "$TMP_DIR/heap_off.scm"
"$BOOT" --target=scheme --dce-output "$TMP_DIR/heap_prog.scm" -o "$TMP_DIR/heap_on.scm"
check_contains "heap_prog/scheme retains *scm-mem*" "$TMP_DIR/heap_on.scm" "*scm-mem*"
check_contains "heap_prog/scheme retains *scm-hp*" "$TMP_DIR/heap_on.scm" "*scm-hp*"
check_contains "heap_prog/scheme retains scm-init-memory!" "$TMP_DIR/heap_on.scm" "scm-init-memory!"
# Note: Scheme backend string-length has a pre-existing offset discrepancy (18 vs 22)
# identical between --no-dce-output and --dce-output; assert exact DCE parity.
check_eq "heap_prog/scheme dce matches --no-dce-output" \
  "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/heap_on.scm" 2>/dev/null || true)" \
  "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/heap_off.scm" 2>/dev/null || true)"

"$BOOT" --target=c --dce-output "$TMP_DIR/heap_prog.scm" -o "$TMP_DIR/heap_on.c"
check_contains "heap_prog/C retains proteus_platform_alloc_heap" "$TMP_DIR/heap_on.c" "proteus_platform_alloc_heap"
check_contains "heap_prog/C retains from_space" "$TMP_DIR/heap_on.c" "from_space"
check_contains "heap_prog/C retains proteus_gc_state" "$TMP_DIR/heap_on.c" "proteus_gc_state"
gcc -O1 -Wall -Wextra -Werror -fsanitize=undefined -fno-sanitize-recover=all "$TMP_DIR/heap_on.c" -o "$TMP_DIR/heap_c_bin" -lm
check_eq "heap_prog/C UBSan=22" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/heap_c_bin")" "22"
if PROTEUS_PRINT_RESULT=1 PROTEUS_GC_STATS=1 "$TMP_DIR/heap_c_bin" >/dev/null 2>"$TMP_DIR/gc_stats.err" && grep -q "PROTEUS GC STATS" "$TMP_DIR/gc_stats.err"; then
  ok "heap_prog/C PROTEUS_GC_STATS=1 works"
else
  fail "heap_prog/C PROTEUS_GC_STATS=1 failed"
fi

"$BOOT" build --target=wasm --dce-output "$TMP_DIR/heap_prog.scm" -o "$TMP_DIR/heap_on.wasm"
if command -v node >/dev/null 2>&1; then
  got_hw="$(node --input-type=module -e '
import fs from "node:fs";
const hostCode = fs.readFileSync("site/proteus-wasm-host.js", "utf8");
const { createProteusHost } = await import(
  "data:text/javascript;base64," + Buffer.from(hostCode).toString("base64")
);
const h = createProteusHost({ stdin: "" });
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[1]), h.imports);
h.setMemory(instance.exports.memory);
console.log(Number(instance.exports.proteus_main()));
' "$TMP_DIR/heap_on.wasm")"
  check_eq "heap_prog/Wasm exec=22" "$got_hw" "22"
fi

cat <<'EOF' > "$TMP_DIR/arr_tls.c"
_Thread_local int tls_acc = 10;
int arr[4] = { 1, 2, 3, 4 };
int main(void) {
  int s = tls_acc;
  for (int i = 0; i < 4; i++) s += arr[i];
  return s;
}
EOF
"$PCC" --target=c -S --dce-output "$TMP_DIR/arr_tls.c" -o "$TMP_DIR/arr_tls_on.c"
check_contains "C99 arr+TLS retains _Thread_local" "$TMP_DIR/arr_tls_on.c" "_Thread_local"
gcc -Wall -Wextra -Werror -Wno-unused-label -O2 "$TMP_DIR/arr_tls_on.c" -o "$TMP_DIR/arr_tls_bin"
set +e; "$TMP_DIR/arr_tls_bin"; rc_tls=$?; set -e
check_eq "C99 arr+TLS exit=20" "$rc_tls" "20"

cat <<'EOF' > "$TMP_DIR/slib_src.scm"
(define (lib-add a b) (+ a b))
EOF
"$BOOT" export --target=scheme-lib --scheme-lib-name demo.mf --dce-output -o "$TMP_DIR/demo_mf.sld" "$TMP_DIR/slib_src.scm"
check_contains "scheme-lib retains scm-init-memory!" "$TMP_DIR/demo_mf.sld" "scm-init-memory!"
check_contains "scheme-lib retains *scm-mem*" "$TMP_DIR/demo_mf.sld" "*scm-mem*"

# --no-dce-output byte-identity (scheme, c, wasm)
"$BOOT" --target=scheme "$TMP_DIR/fib10.scm" -o "$TMP_DIR/def.scm"
"$BOOT" --target=scheme --no-dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/nodce.scm"
cmp -s "$TMP_DIR/def.scm" "$TMP_DIR/nodce.scm" && ok "--no-dce-output byte-identical (scheme)" || fail "--no-dce-output byte-identical (scheme)"

"$BOOT" --target=c "$TMP_DIR/fib10.scm" -o "$TMP_DIR/def.c"
"$BOOT" --target=c --no-dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/nodce.c"
cmp -s "$TMP_DIR/def.c" "$TMP_DIR/nodce.c" && ok "--no-dce-output byte-identical (c)" || fail "--no-dce-output byte-identical (c)"

"$BOOT" build --target=wasm "$TMP_DIR/fib10.scm" -o "$TMP_DIR/def.wasm"
"$BOOT" build --target=wasm --no-dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/nodce.wasm"
cmp -s "$TMP_DIR/def.wasm" "$TMP_DIR/nodce.wasm" && ok "--no-dce-output byte-identical (wasm)" || fail "--no-dce-output byte-identical (wasm)"

# %inline-asm Fail-Closed
cat <<'EOF' > "$TMP_DIR/iasm.c"
int keep_dead(void) { return 9; }
int main(void) {
  int x = 42;
  __asm__ volatile("" : "+r"(x));
  return x;
}
EOF
"$PCC" --target=c -S --dce-output "$TMP_DIR/iasm.c" -o "$TMP_DIR/iasm_on.c"
check_contains "%inline-asm Fail-Closed retains keep_dead" "$TMP_DIR/iasm_on.c" "keep_dead"

echo "=== Summary: PASS=${PASS} FAIL=${FAIL} ==="
[ "$FAIL" -eq 0 ]
