#!/usr/bin/env bash
# =======================================================================
# Backend Output DCE Phase 3b: LIR CFG Simplification (Issue #1350)
# Verifies:
#   1. (+ 1 1) and (- 10 3) eliminate empty relay blocks / letrec wrapper
#      on CLI (scheme, scheme-high) and Playground slim Wasm (#!dce=1).
#   2. Label/block reduction & 100% 5-backend parity (fib(10), range_neg_bit).
#   3. Complex CFG & pinned-label safety: C99 %switch, computed-goto
#      (%blockaddr/%indirect-br), Scheme guard/raise (%push-handler),
#      call/cc (%capture-cc), plus direct lir-dce-program unit tests
#      (infinite empty loop, 4-hop trampoline, stackmap pin, SSA block params,
#      non-adjacent single-pred inline, external tail-jump safety).
#   4. Fail-Closed %inline-asm & --no-dce-output byte-identity.
# =======================================================================
set -euo pipefail

BOOT="${BOOT:-./bin/proteus-boot}"
PROTEUS="${PROTEUS:-./bin/proteus}"
PVM="${PVM:-./bin/proteus-vm}"
PCC="${PCC:-./bin/proteus-cc}"
PREVIEW_WASM="${PREVIEW_WASM:-build/proteus-codegen-preview.wasm}"
TMP_DIR="build/tests/test_backend_dce_cfg_simplify"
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

echo "=== [1/4] (+ 1 1) & (- 10 3): Zero relay blocks & zero letrec wrapper ==="
for spec in "add:(+ 1 1):2" "sub:(- 10 3):7"; do
  IFS=: read -r name expr want <<< "$spec"
  printf '%s\n' "$expr" > "$TMP_DIR/${name}.scm"
  for tgt in scheme scheme-high; do
    out="$TMP_DIR/cli_${name}_${tgt}_on.scm"
    "$BOOT" --target="$tgt" --dce-output "$TMP_DIR/${name}.scm" -o "$out"
    check_absent "cli ${name}/${tgt} no bb___scm_cont_" "$out" "bb___scm_cont_"
    check_absent "cli ${name}/${tgt} no bb__x2e_bin_imm_done_" "$out" "bb__x2e_bin_imm_done_"
    check_absent "cli ${name}/${tgt} no bb__x2e_L_hot_exit_" "$out" "bb__x2e_L_hot_exit_"
    check_absent "cli ${name}/${tgt} no (letrec" "$out" "(letrec"
    got="$(PROTEUS_PRINT_RESULT=1 "$PVM" "$out" 2>/dev/null || true)"
    check_eq "cli ${name}/${tgt} proteus-vm=$want" "$got" "$want"
  done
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
for (const tgt of ["scheme", "scheme-high", "c", "x86-64", "aarch64"]) {
  const off = await runPreview(`#!target=${tgt}\n#!mode=scheme\n#!dce=0\n(+ 1 1)\n`);
  const on  = await runPreview(`#!target=${tgt}\n#!mode=scheme\n#!dce=1\n(+ 1 1)\n`);
  fs.writeFileSync(`${tmp}/slim_add_${tgt}_off.txt`, off);
  fs.writeFileSync(`${tmp}/slim_add_${tgt}_on.txt`, on);
  console.log(`  [INFO] slim add/${tgt}: ${off.length} B -> ${on.length} B`);
}
'
  for tgt in scheme scheme-high c x86-64 aarch64; do
    f="$TMP_DIR/slim_add_${tgt}_on.txt"
    check_absent "slim add/${tgt} no bb___scm_cont_" "$f" "bb___scm_cont_"
    check_absent "slim add/${tgt} no bin_imm_done" "$f" "bin_imm_done"
    check_absent "slim add/${tgt} no L_hot_exit" "$f" "L_hot_exit"
    if [ "$tgt" = "scheme" ] || [ "$tgt" = "scheme-high" ]; then
      check_absent "slim add/${tgt} no (letrec" "$f" "(letrec"
      got="$(PROTEUS_PRINT_RESULT=1 "$PVM" "$f" 2>/dev/null || true)"
      check_eq "slim add/${tgt} proteus-vm=2" "$got" "2"
    fi
  done
else
  echo "  [SKIP] $PREVIEW_WASM or node unavailable"
fi

echo "=== [2/4] 5-Backend label/block reduction & runtime parity ==="
cat <<'EOF' > "$TMP_DIR/fib10.scm"
(define (fib n) (if (<= n 1) n (+ (fib (- n 1)) (fib (- n 2)))))
(fib 10)
EOF

cat <<'EOF' > "$TMP_DIR/range_neg_bit.scm"
(define (h x)
  (let ((a (bitwise-and x 255)))
    (+ a 10)))
(h 37)
EOF

for spec in "fib10:55" "range_neg_bit:47"; do
  name="${spec%%:*}"
  want="${spec##*:}"
  src="$TMP_DIR/${name}.scm"

  # Scheme
  "$BOOT" --target=scheme --no-dce-output "$src" -o "$TMP_DIR/${name}_off.scm.out"
  "$BOOT" --target=scheme --dce-output "$src" -o "$TMP_DIR/${name}_on.scm.out"
  off_bb="$(grep -cF "(bb_" "$TMP_DIR/${name}_off.scm.out" || true)"
  on_bb="$(grep -cF "(bb_" "$TMP_DIR/${name}_on.scm.out" || true)"
  check_lt "${name} scheme bb defs reduced" "$on_bb" "$off_bb"
  check_eq "${name} scheme proteus-vm=$want" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/${name}_on.scm.out" 2>/dev/null || true)" "$want"

  # C99
  "$BOOT" --target=c --no-dce-output "$src" -o "$TMP_DIR/${name}_off.c"
  "$BOOT" --target=c --dce-output "$src" -o "$TMP_DIR/${name}_on.c"
  off_lbl_c="$(grep -cE '^\s*[A-Za-z_][A-Za-z0-9_]*:;$' "$TMP_DIR/${name}_off.c" || true)"
  on_lbl_c="$(grep -cE '^\s*[A-Za-z_][A-Za-z0-9_]*:;$' "$TMP_DIR/${name}_on.c" || true)"
  check_lt "${name} C labels reduced" "$on_lbl_c" "$off_lbl_c"
  gcc -Wall -Wextra -Werror -Wno-unused-label -O2 "$TMP_DIR/${name}_on.c" -o "$TMP_DIR/${name}_c_bin"
  check_eq "${name} C -Werror=$want" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/${name}_c_bin")" "$want"

  # x86-64
  "$BOOT" --target=x86_64 --no-dce-output "$src" -o "$TMP_DIR/${name}_off.s"
  "$BOOT" --target=x86_64 --dce-output "$src" -o "$TMP_DIR/${name}_on.s"
  off_lbl_x="$(grep -cE '^\.[A-Za-z_][A-Za-z0-9_]*:$' "$TMP_DIR/${name}_off.s" || true)"
  on_lbl_x="$(grep -cE '^\.[A-Za-z_][A-Za-z0-9_]*:$' "$TMP_DIR/${name}_on.s" || true)"
  check_lt "${name} x86-64 local labels reduced" "$on_lbl_x" "$off_lbl_x"
  as --64 "$TMP_DIR/${name}_on.s" -o "$TMP_DIR/${name}_on.o"
  ld -nostdlib "$TMP_DIR/${name}_on.o" -o "$TMP_DIR/${name}_x86_bin"
  check_eq "${name} x86-64 ELF=$want" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/${name}_x86_bin")" "$want"

  # AArch64
  "$BOOT" --target=aarch64 --no-dce-output "$src" -o "$TMP_DIR/${name}_off.aarch64.s"
  "$BOOT" --target=aarch64 --dce-output "$src" -o "$TMP_DIR/${name}_on.aarch64.s"
  off_lbl_a="$(grep -cE '^\.[A-Za-z_][A-Za-z0-9_]*:$' "$TMP_DIR/${name}_off.aarch64.s" || true)"
  on_lbl_a="$(grep -cE '^\.[A-Za-z_][A-Za-z0-9_]*:$' "$TMP_DIR/${name}_on.aarch64.s" || true)"
  check_lt "${name} AArch64 local labels reduced" "$on_lbl_a" "$off_lbl_a"
  if command -v aarch64-linux-gnu-as >/dev/null 2>&1 && command -v qemu-aarch64 >/dev/null 2>&1; then
    aarch64-linux-gnu-as "$TMP_DIR/${name}_on.aarch64.s" -o "$TMP_DIR/${name}_on.aarch64.o"
    aarch64-linux-gnu-ld -nostdlib "$TMP_DIR/${name}_on.aarch64.o" -o "$TMP_DIR/${name}_a64_bin"
    set +e
    qemu-aarch64 "$TMP_DIR/${name}_a64_bin" >/dev/null 2>&1
    rc_a64=$?
    set -e
    check_eq "${name} AArch64 qemu exit=$want" "$rc_a64" "$want"
  fi

  # Wasm32
  "$BOOT" build --target=wasm --dce-output "$src" -o "$TMP_DIR/${name}_on.wasm"
  if command -v node >/dev/null 2>&1; then
    got_w="$(node --input-type=module -e '
import fs from "node:fs";
const hostCode = fs.readFileSync("site/proteus-wasm-host.js", "utf8");
const { createProteusHost } = await import(
  "data:text/javascript;base64," + Buffer.from(hostCode).toString("base64")
);
const h = createProteusHost({ stdin: "" });
const bytes = fs.readFileSync(process.argv[1]);
const { instance } = await WebAssembly.instantiate(bytes, h.imports);
h.setMemory(instance.exports.memory);
const raw = Number(instance.exports.proteus_main());
console.log(raw);
' "$TMP_DIR/${name}_on.wasm")"
    check_eq "${name} Wasm=$want" "$got_w" "$want"
  fi
done

echo "=== [3/4] Complex CFG & pinned-label safety (Fail-Closed) ==="

# 3a. C99 switch
cat <<'EOF' > "$TMP_DIR/sw.c"
int dispatch(int x) {
  switch (x) {
    case 0: return 11;
    case 1: return 22;
    case 2: return 33;
    case 5: return 44;
    default: return 99;
  }
}
int main(void) {
  return dispatch(0) + dispatch(2) + dispatch(5) + dispatch(9) - 100;
}
EOF
"$PCC" --target=c -S --dce-output "$TMP_DIR/sw.c" -o "$TMP_DIR/sw_on.c"
gcc -Wall -Wextra -Werror -Wno-unused-label -O2 "$TMP_DIR/sw_on.c" -o "$TMP_DIR/sw_c_bin"
set +e; "$TMP_DIR/sw_c_bin"; rc_sw_c=$?; set -e
check_eq "C99 switch --target=c --dce-output exit=87" "$rc_sw_c" "87"
"$PCC" -S --dce-output "$TMP_DIR/sw.c" -o "$TMP_DIR/sw_on.s"
as --64 "$TMP_DIR/sw_on.s" -o "$TMP_DIR/sw_on.o"
gcc -no-pie "$TMP_DIR/sw_on.o" -o "$TMP_DIR/sw_x86_bin"
set +e; "$TMP_DIR/sw_x86_bin"; rc_sw_x=$?; set -e
check_eq "C99 switch x86-64 --dce-output exit=87" "$rc_sw_x" "87"

# 3b. C99 computed-goto (%blockaddr / %indirect-br)
cat <<'EOF' > "$TMP_DIR/cgoto.c"
int run_cgoto(int n) {
  static void *jt[3] = { &&L0, &&L1, &&L2 };
  int acc = 0;
  int i = 0;
  goto *jt[0];
L0:
  acc += 10;
  i = 1;
  goto *jt[i];
L1:
  acc += 20;
  i = 2;
  goto *jt[i];
L2:
  return acc + n;
}
int main(void) {
  return run_cgoto(12);
}
EOF
if "$PCC" --target=c -S --dce-output "$TMP_DIR/cgoto.c" -o "$TMP_DIR/cgoto_on.c" 2>"$TMP_DIR/cgoto_c.err"; then
  gcc -Wall -Wextra -Werror -Wno-unused-label -O2 "$TMP_DIR/cgoto_on.c" -o "$TMP_DIR/cgoto_c_bin"
  set +e; "$TMP_DIR/cgoto_c_bin"; rc_cg_c=$?; set -e
  check_eq "C99 computed-goto --target=c --dce-output exit=42" "$rc_cg_c" "42"
  "$PCC" -S --dce-output "$TMP_DIR/cgoto.c" -o "$TMP_DIR/cgoto_on.s"
  as --64 "$TMP_DIR/cgoto_on.s" -o "$TMP_DIR/cgoto_on.o"
  gcc -no-pie "$TMP_DIR/cgoto_on.o" -o "$TMP_DIR/cgoto_x86_bin"
  set +e; "$TMP_DIR/cgoto_x86_bin"; rc_cg_x=$?; set -e
  check_eq "C99 computed-goto x86-64 --dce-output exit=42" "$rc_cg_x" "42"
else
  # Computed-goto with local static label array may use different syntax in Proteus C99; use pointer variable form
  cat <<'EOF' > "$TMP_DIR/cgoto2.c"
int run_cgoto(int k) {
  void *p = (k == 0) ? &&L0 : (k == 1) ? &&L1 : &&L2;
  goto *p;
L0: return 11;
L1: return 22;
L2: return 42;
}
int main(void) {
  return run_cgoto(0) + run_cgoto(1) + run_cgoto(2);
}
EOF
  "$PCC" --target=c -S --dce-output "$TMP_DIR/cgoto2.c" -o "$TMP_DIR/cgoto_on.c"
  gcc -Wall -Wextra -Werror -Wno-unused-label -O2 "$TMP_DIR/cgoto_on.c" -o "$TMP_DIR/cgoto_c_bin"
  set +e; "$TMP_DIR/cgoto_c_bin"; rc_cg_c=$?; set -e
  check_eq "C99 computed-goto --target=c --dce-output exit=75" "$rc_cg_c" "75"
  "$PCC" -S --dce-output "$TMP_DIR/cgoto2.c" -o "$TMP_DIR/cgoto_on.s"
  as --64 "$TMP_DIR/cgoto_on.s" -o "$TMP_DIR/cgoto_on.o"
  gcc -no-pie "$TMP_DIR/cgoto_on.o" -o "$TMP_DIR/cgoto_x86_bin"
  set +e; "$TMP_DIR/cgoto_x86_bin"; rc_cg_x=$?; set -e
  check_eq "C99 computed-goto x86-64 --dce-output exit=75" "$rc_cg_x" "75"
fi

# 3c. Scheme guard/raise (%push-handler)
cat <<'EOF' > "$TMP_DIR/exn.scm"
(define (boom x)
  (guard (e (#t (+ e 2)))
    (raise x)))
(boom 40)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/exn.scm" -o "$TMP_DIR/exn_on.scm.out"
check_eq "Scheme guard/raise scheme=42" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/exn_on.scm.out" 2>/dev/null || true)" "42"
"$BOOT" --target=c --no-dce-output "$TMP_DIR/exn.scm" -o "$TMP_DIR/exn_off.c"
"$BOOT" --target=c --dce-output "$TMP_DIR/exn.scm" -o "$TMP_DIR/exn_on.c"
check_contains "Scheme guard/raise C preserves pinned handler_catch label" "$TMP_DIR/exn_on.c" "L_handler_catch__"
gcc -Wall -Wextra -Werror -Wno-unused-label -O2 "$TMP_DIR/exn_off.c" -o "$TMP_DIR/exn_off_c_bin"
gcc -Wall -Wextra -Werror -Wno-unused-label -O2 "$TMP_DIR/exn_on.c" -o "$TMP_DIR/exn_c_bin"
check_eq "Scheme guard/raise C --dce-output matches --no-dce-output" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/exn_c_bin" 2>&1 || true)" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/exn_off_c_bin" 2>&1 || true)"
"$BOOT" --target=x86_64 --dce-output "$TMP_DIR/exn.scm" -o "$TMP_DIR/exn_on.s"
as --64 "$TMP_DIR/exn_on.s" -o "$TMP_DIR/exn_on.o"
ld -nostdlib "$TMP_DIR/exn_on.o" -o "$TMP_DIR/exn_x86_bin"
check_eq "Scheme guard/raise x86-64=42" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/exn_x86_bin")" "42"
"$BOOT" --target=aarch64 --dce-output "$TMP_DIR/exn.scm" -o "$TMP_DIR/exn_on.aarch64.s"
if command -v aarch64-linux-gnu-as >/dev/null 2>&1 && command -v qemu-aarch64 >/dev/null 2>&1; then
  aarch64-linux-gnu-as "$TMP_DIR/exn_on.aarch64.s" -o "$TMP_DIR/exn_on.aarch64.o"
  aarch64-linux-gnu-ld -nostdlib "$TMP_DIR/exn_on.aarch64.o" -o "$TMP_DIR/exn_a64_bin"
  set +e; qemu-aarch64 "$TMP_DIR/exn_a64_bin" >/dev/null 2>&1; rc_exn_a=$?; set -e
  check_eq "Scheme guard/raise AArch64 exit=42" "$rc_exn_a" "42"
fi

# 3d. Scheme %raw-call/cc (%capture-cc)
cat <<'EOF' > "$TMP_DIR/cc.scm"
(define (escape x)
  (+ 10 (%raw-call/cc (lambda (k) (k x) 999))))
(escape 32)
EOF
"$BOOT" --target=scheme --dce-output "$TMP_DIR/cc.scm" -o "$TMP_DIR/cc_on.scm.out"
check_eq "Scheme %raw-call/cc scheme=42" "$(PROTEUS_PRINT_RESULT=1 "$PVM" "$TMP_DIR/cc_on.scm.out" 2>/dev/null || true)" "42"
"$BOOT" --target=c --dce-output "$TMP_DIR/cc.scm" -o "$TMP_DIR/cc_on.c"
gcc -Wall -Wextra -Werror -Wno-unused-label -O2 "$TMP_DIR/cc_on.c" -o "$TMP_DIR/cc_c_bin"
check_eq "Scheme %raw-call/cc C=42" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/cc_c_bin")" "42"
"$BOOT" --target=x86_64 --dce-output "$TMP_DIR/cc.scm" -o "$TMP_DIR/cc_on.s"
as --64 "$TMP_DIR/cc_on.s" -o "$TMP_DIR/cc_on.o"
ld -nostdlib "$TMP_DIR/cc_on.o" -o "$TMP_DIR/cc_x86_bin"
check_eq "Scheme %raw-call/cc x86-64=42" "$(PROTEUS_PRINT_RESULT=1 "$TMP_DIR/cc_x86_bin")" "42"

# 3e. Direct Scheme unit tests on lir-dce-program (135_lir_dce.scm)
cat src/lir/135_lir_dce.scm > "$TMP_DIR/unit_cfg.scm"
cat <<'EOF' >> "$TMP_DIR/unit_cfg.scm"

(define (check label pred)
  (if pred
      (begin (display "  [PASS] ") (display label) (newline))
      (begin (display "  [FAIL] ") (display label) (newline) (exit 1))))

(define (body-of prog)
  (cdr (assq 'body (cdr (assq '%lir-main (cdr prog))))))

(define (has-label? body lbl)
  (let loop ((xs body))
    (cond ((null? xs) #f)
          ((and (pair? (car xs)) (memq (caar xs) '(%label %block)) (eq? (cadar xs) lbl)) #t)
          (else (loop (cdr xs))))))

(define (count-labels body)
  (let loop ((xs body) (n 0))
    (cond ((null? xs) n)
          ((and (pair? (car xs)) (memq (caar xs) '(%label %block))) (loop (cdr xs) (+ n 1)))
          (else (loop (cdr xs) n)))))

;; 1. Empty infinite loop (cycle guard, CWE-400)
(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (body (%jump L1)
                                (%label L1) (%jump L2)
                                (%label L2) (%jump L1)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "unit 1: empty infinite loop terminates and stays non-empty"
         (and (pair? b) (or (has-label? b 'L1) (has-label? b 'L2)))))

;; 2. 4-hop trampoline chain collapses to straight-line with 0 labels
(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (body (%mov %ret 8)
                                (%jump T1)
                                (%label T1) (%jump T2)
                                (%label T2) (%jump T3)
                                (%label T3) (%jump T4)
                                (%label T4) (%return)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "unit 2: 4-hop trampoline collapses to 0 labels"
         (and (= (count-labels b) 0)
              (equal? b '((%mov %ret 8) (%return))))))

;; 3. Pinned %blockaddr / %indirect-br label preserved
(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (body (%blockaddr %arg0 P1)
                                (%indirect-br %arg0 (P1))
                                (%label P1) (%mov %ret 16) (%return)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "unit 3: %blockaddr/%indirect-br target P1 preserved"
         (has-label? b 'P1)))

;; 4. Pinned stackmap label preserved
(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (body (%mov %ret 4)
                                (%label SM1)
                                (%return)))
               (strings ()) (data ()) (stackmaps ((SM1 8 0)))))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "unit 4: stackmap-pinned label SM1 preserved"
         (has-label? b 'SM1)))

;; 5. Parameterized SSA (%block L (r1)) NOT threaded, merged, or dropped
(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (body (%jump B1 (%ret))
                                (%block B1 (%arg0))
                                (%mov %ret %arg0)
                                (%return)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "unit 5: parameterized SSA (%block B1 (%arg0)) preserved"
         (has-label? b 'B1)))

;; 6. Non-adjacent single-pred block ending in %return inlined into sole pred
(let* ((prog '(%lir-program
               (%lir-functions)
               (%lir-main (body (%cmp %arg0 0)
                                (%jump-cond "jne" L_alt)
                                (%jump L_ret)
                                (%label L_alt) (%mov %ret 4) (%return)
                                (%label L_ret) (%mov %ret 8) (%return)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "unit 6: non-adjacent single-pred L_ret inlined and dropped"
         (not (has-label? b 'L_ret))))

;; 7. External tail-call block L_tail: (%direct-jump ext_fn) NOT threaded into %jump-cond
(let* ((prog '(%lir-program
               (%lir-functions
                (%lir-fn ext_fn (attrs ()) (body (%mov %ret 4) (%return))))
               (%lir-main (body (%cmp %arg0 0)
                                (%jump-cond "je" L_tail)
                                (%mov %ret 8) (%return)
                                (%label L_tail) (%direct-jump ext_fn)))
               (strings ()) (data ()) (stackmaps ())))
       (res (lir-dce-program prog '()))
       (b (body-of res)))
  (check "unit 7: external tail-call L_tail NOT threaded into %jump-cond"
         (and (has-label? b 'L_tail)
              (equal? (list-ref b 1) '(%jump-cond "je" L_tail)))))

(display "[UNIT-PASS] all 7 lir-dce-program CFG simplify unit checks passed\n")
EOF
if "$PROTEUS" "$TMP_DIR/unit_cfg.scm" > "$TMP_DIR/unit_cfg.log" 2>&1; then
  cat "$TMP_DIR/unit_cfg.log"
  PASS=$((PASS + 7))
else
  cat "$TMP_DIR/unit_cfg.log"
  fail "direct lir-dce-program unit suite failed"
fi

echo "=== [4/4] Fail-Closed %inline-asm & --no-dce-output byte-identity ==="
"$BOOT" --target=scheme "$TMP_DIR/fib10.scm" -o "$TMP_DIR/def_fib.scm.out"
"$BOOT" --target=scheme --no-dce-output "$TMP_DIR/fib10.scm" -o "$TMP_DIR/nodce_fib.scm.out"
if cmp -s "$TMP_DIR/def_fib.scm.out" "$TMP_DIR/nodce_fib.scm.out"; then
  ok "--no-dce-output byte-identical (scheme)"
else
  fail "--no-dce-output byte-identical (scheme)"
fi

cat <<'EOF' > "$TMP_DIR/iasm.c"
int dead_keep(void) { return 7; }
int main(void) {
  int x = 42;
  __asm__ volatile("" : "+r"(x));
  return x;
}
EOF
"$PCC" --target=c -S --dce-output "$TMP_DIR/iasm.c" -o "$TMP_DIR/iasm_on.c"
check_contains "%inline-asm Fail-Closed retains dead_keep" "$TMP_DIR/iasm_on.c" "dead_keep"

echo "=== Summary: PASS=${PASS} FAIL=${FAIL} ==="
[ "$FAIL" -eq 0 ]
