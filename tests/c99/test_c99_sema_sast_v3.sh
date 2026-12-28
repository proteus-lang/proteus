#!/usr/bin/env bash
set -euo pipefail

PROTEUS_CC="${PROTEUS_CC:-./bin/proteus-cc}"
RUN_SCHEME="${RUN_SCHEME:-gosh}"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

PASS=0
FAIL=0

pass() {
  echo "  [PASS] $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "  [FAIL] $1: $2"
  FAIL=$((FAIL + 1))
}

check_sarif() {
  local sarif_file="$1"
  local expected_rule="$2"
  local label="$3"
  if [ ! -f "$sarif_file" ]; then
    fail "$label" "SARIF file not created: $sarif_file"
    return
  fi
  if python3 - "$sarif_file" "$expected_rule" <<'PY'
import json, sys
path, exp = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as f:
    doc = json.load(f)
assert "$schema" in doc and "sarif-2.1.0" in doc["$schema"], f"bad schema: {doc.get('$schema')}"
assert doc.get("version") == "2.1.0", f"bad version: {doc.get('version')}"
runs = doc.get("runs")
assert isinstance(runs, list) and len(runs) == 1, "bad runs"
drv = runs[0].get("tool", {}).get("driver", {})
assert drv.get("name") == "proteus-self-sast", f"bad driver name: {drv.get('name')}"
results = runs[0].get("results")
assert isinstance(results, list), "results not list"
rule_ids = [r.get("ruleId") for r in results]
if exp == "__EMPTY__":
    assert len(results) == 0, f"expected 0 results, got {rule_ids}"
else:
    assert exp in rule_ids, f"expected {exp} in {rule_ids}"
PY
  then
    pass "$label"
  else
    fail "$label" "SARIF validation failed for $expected_rule ($(cat "$sarif_file" 2>/dev/null | head -c 240))"
  fi
}

echo "===================================================================="
echo " C99 Post-Sema Typed AST & SAST / SARIF 2.1.0 Suite (Issue #1295)"
echo "===================================================================="

echo "--- Group 1: Positive Clean C99 Program (Struct/Union/ABI/Array) ---"
cat > "$TMPDIR/clean.c" <<'EOF'
struct Pair {
    int a;
    long b;
};

union Val {
    int i;
    double d;
};

int sum_pair(struct Pair p) {
    int arr[4];
    arr[0] = p.a;
    arr[1] = (int)p.b;
    arr[2] = arr[0] + arr[1];
    arr[3] = arr[2];
    return arr[3];
}

int main(void) {
    struct Pair p;
    union Val v;
    p.a = 10;
    p.b = 32;
    v.i = sum_pair(p);
    return v.i;
}
EOF

if "$PROTEUS_CC" --verify-ir=fast --sarif-out "$TMPDIR/clean_fast.sarif" "$TMPDIR/clean.c" -o "$TMPDIR/clean_fast" >/dev/null 2>"$TMPDIR/clean_fast.err"; then
  pass "clean.c compiles under --verify-ir=fast"
else
  fail "clean.c compiles under --verify-ir=fast" "$(cat "$TMPDIR/clean_fast.err")"
fi
check_sarif "$TMPDIR/clean_fast.sarif" "__EMPTY__" "clean.c --verify-ir=fast emits valid empty SARIF 2.1.0"

if "$PROTEUS_CC" --verify-ir=full --sarif-out "$TMPDIR/clean_full.sarif" "$TMPDIR/clean.c" -o "$TMPDIR/clean_full" >/dev/null 2>"$TMPDIR/clean_full.err"; then
  pass "clean.c compiles under --verify-ir=full"
else
  fail "clean.c compiles under --verify-ir=full" "$(cat "$TMPDIR/clean_full.err")"
fi
check_sarif "$TMPDIR/clean_full.sarif" "__EMPTY__" "clean.c --verify-ir=full emits valid empty SARIF 2.1.0"

echo "--- Group 2: Typed SAST Fail-Closed Negatives & SARIF 2.1.0 Rules ---"

run_neg_case() {
  local name="$1"
  local rule="$2"
  local src="$3"
  local cfile="$TMPDIR/${name}.c"
  local sfile="$TMPDIR/${name}.sarif"
  printf '%s\n' "$src" > "$cfile"
  if "$PROTEUS_CC" --verify-ir=fast --sarif-out "$sfile" "$cfile" -o "$TMPDIR/${name}_bin" >/dev/null 2>"$TMPDIR/${name}.err"; then
    fail "$name rejected fail-closed ($rule)" "unexpected exit 0"
  else
    pass "$name rejected fail-closed ($rule)"
  fi
  check_sarif "$sfile" "$rule" "$name SARIF contains $rule"
}

run_neg_case "cwe134" "SAST-CWE-134" '
int printf(const char *fmt, ...);
int main(void) {
    char *user = "hello";
    printf(user);
    return 0;
}
'

run_neg_case "macro001" "SAST-MACRO-001" '
char *strcpy(char *dst, const char *src);
int main(void) {
    char dst[16];
    strcpy(dst, "abc");
    return 0;
}
'

run_neg_case "cwe195" "SAST-CWE-195" '
int main(void) {
    unsigned int u = (unsigned int)(-5);
    return (int)u;
}
'

run_neg_case "cwe190" "SAST-CWE-190" '
int main(void) {
    int a = 1000;
    int b = 1000;
    short r = (short)(a * b);
    return (int)r;
}
'

run_neg_case "cwe20_neg_size" "SAST-CWE-20" '
void *memcpy(void *dst, const void *src, unsigned long n);
int main(void) {
    char a[8];
    char b[8];
    memcpy(a, b, -1);
    return 0;
}
'

run_neg_case "cwe20_oob_idx" "SAST-CWE-20" '
int main(void) {
    int arr[4];
    arr[10] = 7;
    return arr[0];
}
'

echo "--- Group 3: verify-c99-typed-unit Fault-Injection Unit Checks ---"
cat > "$TMPDIR/typed_unit_faults.scm" <<'EOF'
(define *tu-pass* (cons 0 '()))
(define *tu-fail* (cons 0 '()))
(define (tu-assert name cond)
  (if cond
      (begin (set-car! *tu-pass* (+ (car *tu-pass*) 1)) (display "  [PASS] ") (display name) (newline))
      (begin (set-car! *tu-fail* (+ (car *tu-fail*) 1)) (display "  [FAIL] ") (display name) (newline))))

(let* ((good-unit (c99-analyze-program (parse-c99-string "struct S { int x; long y; }; int f(struct S s) { return s.x; }" "<tu_good>")))
       (bad-ty-unit '(c-typed-unit () ((c-typed-fn bad_ty i32 #f () (c-return (c-typed #f (c-const-val 1 "1"))))) #f ()))
       (bad-tdn-unit '(c-typed-unit () ((c-typed-fn bad_tdn i32 #f () (c-typedef-name Foo))) #f ()))
       (bad-lv-unit '(c-typed-unit () ((c-typed-fn bad_lv i32 #f () (c-expr-stmt (c-typed i32 (c-assign = (c-typed i32 (c-const-val 1 "1")) (c-typed i32 (c-const-val 2 "2"))))))) #f ()))
       (bad-lenv (make-c99-layout-env)))
  (c99-layout-env-set! bad-lenv 0 (%make-c-struct-layout 0 'struct 'BadAlign 8 3 '() '() #f #t #f))
  (c99-layout-env-alloc-tag-id! bad-lenv)
  (let ((bad-align-unit (list 'c-typed-unit '() '() bad-lenv '())))
    (tu-assert "verify-c99-ast accepts valid post-sema c-typed-unit" (verify-c99-ast good-unit))
    (tu-assert "verify-c99-typed-unit rejects #f resolved type" (not (verify-c99-typed-unit bad-ty-unit)))
    (tu-assert "verify-c99-typed-unit rejects unresolved c-typedef-name" (not (verify-c99-typed-unit bad-tdn-unit)))
    (tu-assert "verify-c99-typed-unit rejects invalid lvalue assignment target" (not (verify-c99-typed-unit bad-lv-unit)))
    (tu-assert "verify-c99-typed-unit rejects non-power-of-2 struct alignment" (not (verify-c99-typed-unit bad-align-unit)))))

(if (> (car *tu-fail*) 0) (exit 1))
EOF

if [ -f build/compiler_passes.scm ]; then
  cat build/compiler_passes.scm \
      src/peg/runtime.scm src/peg/compiler/ast.scm src/peg/compiler/optimizer.scm \
      src/peg/compiler/parser.scm src/peg/compiler/codegen.scm src/peg/compiler/emit_scheme.scm \
      src/peg/compiler/generated_meta_parser.scm src/peg/peg.scm \
      src/frontends/c99/c_lang.scm src/frontends/c99/float_ieee754.scm \
      src/frontends/c99/type_layout.scm src/frontends/c99/parser.scm \
      src/frontends/c99/generated_c99_parser.scm src/frontends/c99/lexer.scm \
      src/frontends/c99/preprocessor.scm src/frontends/c99/sema.scm \
      "$TMPDIR/typed_unit_faults.scm" > "$TMPDIR/tu_runner.scm"
  if $RUN_SCHEME "$TMPDIR/tu_runner.scm" 2>"$TMPDIR/tu.err"; then
    pass "verify-c99-typed-unit fault-injection unit suite"
  else
    fail "verify-c99-typed-unit fault-injection unit suite" "$(tail -n 20 "$TMPDIR/tu.err")"
  fi
fi

echo "--- Group 4: Declarative External Rule Pack CLI E2E (Issue #1316) ---"
cat > "$TMPDIR/custom_rules.sast" <<'EOF'
(sast-rule
  (id "SAST-CUSTOM-BAN-FOO")
  (cwe "CWE-676")
  (severity error)
  (target-ir c99-typed)
  (head-tags (c-call))
  (:match (c-call (c-fn-ref dangerous_foo) ?arg))
  (message "dangerous_foo called with ?arg")
  (fix-hint "Replace dangerous_foo with safe_foo"))
EOF

cat > "$TMPDIR/uses_foo.c" <<'EOF'
int dangerous_foo(int x);
int main(void) {
    return dangerous_foo(7);
}
EOF

cat > "$TMPDIR/clean_foo.c" <<'EOF'
int safe_foo(int x) {
    return x + 1;
}
int main(void) {
    return safe_foo(7);
}
EOF

if "$PROTEUS_CC" --sast-rules="$TMPDIR/custom_rules.sast" --sast-only --sarif-out "$TMPDIR/decl_hit.sarif" "$TMPDIR/uses_foo.c" -o "$TMPDIR/should_not_exist_1" >/dev/null 2>"$TMPDIR/decl_hit.err"; then
  fail "custom rule pack rejects uses_foo.c fail-closed" "unexpected exit 0"
else
  pass "custom rule pack rejects uses_foo.c fail-closed"
fi
if [ ! -e "$TMPDIR/should_not_exist_1" ]; then
  pass "--sast-only does not emit output binary on violation"
else
  fail "--sast-only does not emit output binary on violation" "binary was created"
fi
check_sarif "$TMPDIR/decl_hit.sarif" "SAST-CUSTOM-BAN-FOO" "decl_hit.sarif contains SAST-CUSTOM-BAN-FOO"
if python3 - "$TMPDIR/decl_hit.sarif" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    doc = json.load(f)
hits = [r for r in doc["runs"][0]["results"] if r.get("ruleId") == "SAST-CUSTOM-BAN-FOO"]
assert hits, "missing custom rule hit"
props = hits[0].get("properties", {})
assert props.get("cwe") == "CWE-676", f"bad cwe: {props}"
assert "astPath" in props and props["astPath"], f"missing astPath: {props}"
assert "fixHint" in props and "safe_foo" in props["fixHint"], f"bad fixHint: {props}"
PY
then
  pass "decl_hit.sarif includes cwe, astPath, and fixHint properties"
else
  fail "decl_hit.sarif includes cwe, astPath, and fixHint properties" "$(cat "$TMPDIR/decl_hit.sarif")"
fi

if "$PROTEUS_CC" --sast-rules="$TMPDIR/custom_rules.sast" --sast-only --sarif-out "$TMPDIR/decl_clean.sarif" "$TMPDIR/clean_foo.c" -o "$TMPDIR/should_not_exist_2" >/dev/null 2>"$TMPDIR/decl_clean.err"; then
  pass "custom rule pack accepts clean_foo.c under --sast-only"
else
  fail "custom rule pack accepts clean_foo.c under --sast-only" "$(cat "$TMPDIR/decl_clean.err")"
fi
if [ ! -e "$TMPDIR/should_not_exist_2" ]; then
  pass "--sast-only does not emit output binary on clean file"
else
  fail "--sast-only does not emit output binary on clean file" "binary was created"
fi
check_sarif "$TMPDIR/decl_clean.sarif" "__EMPTY__" "decl_clean.sarif emits valid empty SARIF 2.1.0"

# CWE-22 path traversal rejection
if "$PROTEUS_CC" --sast-rules="../bad_rules.scm" --sast-only --sarif-out "$TMPDIR/cwe22_1.sarif" "$TMPDIR/clean_foo.c" >/dev/null 2>"$TMPDIR/cwe22_1.err"; then
  fail "CWE-22 rejects --sast-rules=../bad_rules.scm" "unexpected exit 0"
else
  pass "CWE-22 rejects --sast-rules=../bad_rules.scm"
fi
check_sarif "$TMPDIR/cwe22_1.sarif" "SAST-RULE-003" "cwe22_1.sarif contains SAST-RULE-003"

# CWE-22 invalid extension rejection
echo "(sast-rule)" > "$TMPDIR/bad_ext.txt"
if "$PROTEUS_CC" --sast-rules="$TMPDIR/bad_ext.txt" --sast-only --sarif-out "$TMPDIR/cwe22_2.sarif" "$TMPDIR/clean_foo.c" >/dev/null 2>"$TMPDIR/cwe22_2.err"; then
  fail "CWE-22 rejects .txt rule pack extension" "unexpected exit 0"
else
  pass "CWE-22 rejects .txt rule pack extension"
fi
check_sarif "$TMPDIR/cwe22_2.sarif" "SAST-RULE-003" "cwe22_2.sarif contains SAST-RULE-003"

# CWE-94 unsafe external rule pack rejection
cat > "$TMPDIR/evil_rules.scm" <<'EOF'
(system "echo pwned")
EOF
if "$PROTEUS_CC" --sast-rules="$TMPDIR/evil_rules.scm" --sast-only --sarif-out "$TMPDIR/cwe94.sarif" "$TMPDIR/clean_foo.c" >/dev/null 2>"$TMPDIR/cwe94.err"; then
  fail "CWE-94 rejects unsafe external rule pack" "unexpected exit 0"
else
  pass "CWE-94 rejects unsafe external rule pack"
fi
check_sarif "$TMPDIR/cwe94.sarif" "SAST-RULE-001" "cwe94.sarif contains SAST-RULE-001"

echo "--- Group 5: Struct/Union Member Arrays, memcpy Src/Var-Len & Simple Loop Bounds (#1315) ---"

check_sarif_props() {
  local sarif_file="$1"
  local rule="$2"
  local expected_cwe="$3"
  local label="$4"
  if python3 - "$sarif_file" "$rule" "$expected_cwe" <<'PY'
import json, sys
path, rule, exp_cwe = sys.argv[1], sys.argv[2], sys.argv[3]
with open(path, "r", encoding="utf-8") as f:
    doc = json.load(f)
hits = [r for r in doc["runs"][0]["results"] if r.get("ruleId") == rule]
assert hits, f"missing {rule}"
props = hits[0].get("properties", {})
assert props.get("cwe") == exp_cwe, f"bad cwe: {props}"
assert props.get("astPath"), f"missing astPath: {props}"
assert props.get("fixHint"), f"missing fixHint: {props}"
PY
  then
    pass "$label"
  else
    fail "$label" "SARIF props check failed for $rule / $expected_cwe"
  fi
}

run_pos_1315() {
  local name="$1"
  local src="$2"
  local cfile="$TMPDIR/${name}.c"
  local sfile="$TMPDIR/${name}.sarif"
  printf '%s\n' "$src" > "$cfile"
  if "$PROTEUS_CC" --sast-only --sarif-out "$sfile" "$cfile" >/dev/null 2>"$TMPDIR/${name}.err"; then
    pass "$name accepted under --sast-only"
  else
    fail "$name accepted under --sast-only" "$(cat "$TMPDIR/${name}.err")"
  fi
  check_sarif "$sfile" "__EMPTY__" "$name SARIF is empty"
}

run_neg_1315() {
  local name="$1"
  local rule="$2"
  local cwe="$3"
  local src="$4"
  run_neg_case "$name" "$rule" "$src"
  check_sarif_props "$TMPDIR/${name}.sarif" "$rule" "$cwe" "$name SARIF has cwe/astPath/fixHint"
}

# Negatives
run_neg_1315 "m1315_struct_dot_oob" "SAST-CWE-20" "CWE-20" '
struct S { int buf[4]; };
int main(void) {
    struct S s;
    s.buf[4] = 1;
    return s.buf[0];
}
'

run_neg_1315 "m1315_struct_arrow_oob" "SAST-CWE-20" "CWE-20" '
struct S { int buf[4]; };
int f(struct S *p) {
    p->buf[4] = 1;
    return p->buf[0];
}
int main(void) { struct S s; return f(&s); }
'

run_neg_1315 "m1315_union_oob" "SAST-CWE-20" "CWE-20" '
union U { int buf[4]; double d; };
int main(void) {
    union U u;
    u.buf[4] = 7;
    return u.buf[0];
}
'

run_neg_1315 "m1315_memcpy_member_var_len" "SAST-CWE-120-MEMCPY" "CWE-120" '
void *memcpy(void *dst, const void *src, unsigned long n);
struct S { char buf[16]; };
int main(void) {
    struct S s;
    char src[64];
    int n = 32;
    memcpy(s.buf, src, n);
    return 0;
}
'

run_neg_1315 "m1315_memcpy_src_overread" "SAST-CWE-125-MEMCPY-SRC" "CWE-125" '
void *memcpy(void *dst, const void *src, unsigned long n);
int main(void) {
    char dst[32];
    char src[8];
    memcpy(dst, src, 16);
    return 0;
}
'

run_neg_1315 "m1315_memmove_member_src_var_len" "SAST-CWE-125-MEMCPY-SRC" "CWE-125" '
void *memmove(void *dst, const void *src, unsigned long n);
struct S { char src[8]; };
int main(void) {
    struct S s;
    char dst[32];
    int n = 16;
    memmove(dst, s.src, n);
    return 0;
}
'

run_neg_1315 "m1315_memcpy_str_overread" "SAST-CWE-125-MEMCPY-SRC" "CWE-125" '
void *memcpy(void *dst, const void *src, unsigned long n);
int main(void) {
    char dst[32];
    memcpy(dst, "hi", 10);
    return 0;
}
'

run_neg_1315 "m1315_for_off_by_one" "SAST-CWE-787-LOOP-OOB" "CWE-125/CWE-787" '
int main(void) {
    int arr[4];
    for (int i = 0; i <= 4; i++) {
        arr[i] = i;
    }
    return arr[0];
}
'

run_neg_1315 "m1315_while_off_by_one" "SAST-CWE-787-LOOP-OOB" "CWE-125/CWE-787" '
struct S { int buf[4]; };
int main(void) {
    struct S s;
    int j = 0;
    while (j <= 4) {
        s.buf[j] = j;
        j++;
    }
    return s.buf[0];
}
'

# Positives (zero FP)
run_pos_1315 "p1315_fam_compat" '
void *memcpy(void *dst, const void *src, unsigned long n);
struct F1 { int n; char data[1]; };
struct F2 { int n; char data[]; };
int f(struct F1 *p, struct F2 *q) {
    char src[8];
    p->data[5] = 0;
    q->data[5] = 0;
    memcpy(p->data, src, 8);
    return 0;
}
int main(void) { return 0; }
'

run_pos_1315 "p1315_clamped_len" '
void *memcpy(void *dst, const void *src, unsigned long n);
int main(void) {
    char dst[16];
    char src[32];
    int n = 32;
    if (n > 16) n = 16;
    memcpy(dst, src, n);
    if (n <= (int)sizeof(dst)) {
        memcpy(dst, src, n);
    }
    return 0;
}
'

run_pos_1315 "p1315_strncpy_str_lit" '
char *strncpy(char *dst, const char *src, unsigned long n);
int main(void) {
    char dst[32];
    strncpy(dst, "hi", 32);
    return 0;
}
'

run_pos_1315 "p1315_safe_loops_and_one_past" '
int main(void) {
    int arr[4];
    for (int i = 0; i < 4; i++) {
        arr[i] = i;
    }
    for (int i = 0; i <= 4; i++) {
        if (i < 4) arr[i] = i;
    }
    for (int i = 0; i <= 4; i++) {
        if (i == 4) break;
        arr[i] = i;
    }
    int *endp = &arr[4];
    return endp ? arr[0] : 1;
}
'

echo "===================================================================="
echo " Summary: PASS=$PASS FAIL=$FAIL"
echo "===================================================================="
[ "$FAIL" -eq 0 ]
