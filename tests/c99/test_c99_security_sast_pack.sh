#!/usr/bin/env bash
# =======================================================================
# Issue #1317: C99 Security SAST Rule Pack E2E Suite (All 9 Rules + Lua)
# Tests positive detection, negative FP guards, SARIF 2.1.0 metadata,
# and zero false positives across Lua 5.4.7 core TUs & third_party libs.
# =======================================================================
set -euo pipefail

PROTEUS_CC="${PROTEUS_CC:-./bin/proteus-cc}"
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

check_sarif_hit() {
  local sarif="$1"
  local rule="$2"
  local cwe="$3"
  local label="$4"
  if [ ! -f "$sarif" ]; then
    fail "$label" "SARIF file missing: $sarif"
    return
  fi
  if python3 - "$sarif" "$rule" "$cwe" <<'PY'
import json, sys
path, exp_rule, exp_cwe = sys.argv[1], sys.argv[2], sys.argv[3]
with open(path, "r", encoding="utf-8") as f:
    doc = json.load(f)
assert doc.get("version") == "2.1.0", f"bad version: {doc.get('version')}"
results = doc["runs"][0]["results"]
hits = [r for r in results if r.get("ruleId") == exp_rule]
assert hits, f"expected {exp_rule} in {[r.get('ruleId') for r in results]}"
props = hits[0].get("properties", {})
assert props.get("cwe") == exp_cwe, f"expected cwe {exp_cwe}, got {props}"
assert props.get("astPath"), f"missing astPath in {props}"
assert props.get("fixHint"), f"missing fixHint in {props}"
PY
  then
    pass "$label"
  else
    fail "$label" "SARIF check failed for $rule/$cwe: $(head -c 300 "$sarif")"
  fi
}

check_sarif_absent() {
  local sarif="$1"
  local rule="$2"
  local label="$3"
  if [ ! -f "$sarif" ]; then
    fail "$label" "SARIF file missing: $sarif"
    return
  fi
  if python3 - "$sarif" "$rule" <<'PY'
import json, sys
path, bad_rule = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as f:
    doc = json.load(f)
results = doc["runs"][0]["results"]
if bad_rule == "__ALL__":
    assert len(results) == 0, f"expected 0 results, got {[r.get('ruleId') for r in results]}"
else:
    hits = [r.get("ruleId") for r in results if r.get("ruleId") == bad_rule]
    assert not hits, f"unexpected {bad_rule}: {[r for r in results if r.get('ruleId') == bad_rule]}"
PY
  then
    pass "$label"
  else
    fail "$label" "Unexpected diagnostic in $sarif: $(head -c 400 "$sarif")"
  fi
}

run_pos() {
  local name="$1"
  local rule="$2"
  local cwe="$3"
  local src="$4"
  local cfile="$TMPDIR/${name}.c"
  local sfile="$TMPDIR/${name}.sarif"
  printf '%s\n' "$src" > "$cfile"
  if "$PROTEUS_CC" --sast-only --sarif-out "$sfile" "$cfile" >/dev/null 2>"$TMPDIR/${name}.err"; then
    fail "$name exits non-zero ($rule)" "unexpected exit 0"
  else
    pass "$name exits non-zero ($rule)"
  fi
  check_sarif_hit "$sfile" "$rule" "$cwe" "$name SARIF has $rule ($cwe) + astPath + fixHint"
}

run_neg() {
  local name="$1"
  local rule="$2"
  local src="$3"
  local cfile="$TMPDIR/${name}.c"
  local sfile="$TMPDIR/${name}.sarif"
  printf '%s\n' "$src" > "$cfile"
  "$PROTEUS_CC" --sast-only --sarif-out "$sfile" "$cfile" >/dev/null 2>"$TMPDIR/${name}.err" || true
  check_sarif_absent "$sfile" "$rule" "$name produces 0 $rule findings"
}

echo "===================================================================="
echo " C99 Security SAST Rule Pack E2E Suite (9 Rules, Issue #1317)"
echo "===================================================================="

echo "--- 1. SAST-CWE-120-MEMCPY (overflow & sizeof(ptr)) ---"
run_pos "cwe120_overflow" "SAST-CWE-120-MEMCPY" "CWE-120" '
void *memcpy(void *d, const void *s, unsigned long n);
int main(void) {
    char dst[8];
    char src[32];
    memcpy(dst, src, 16);
    return 0;
}
'
run_pos "cwe120_sizeof_ptr" "SAST-CWE-120-MEMCPY" "CWE-120" '
void *memcpy(void *d, const void *s, unsigned long n);
int copy_str(char *dst, const char *src) {
    memcpy(dst, src, sizeof(src));
    return 0;
}
'
run_neg "cwe120_safe_arr" "SAST-CWE-120-MEMCPY" '
void *memcpy(void *d, const void *s, unsigned long n);
int main(void) {
    char dst[16];
    char src[16];
    memcpy(dst, src, sizeof(dst));
    return 0;
}
'
run_neg "cwe120_safe_deref" "SAST-CWE-120-MEMCPY" '
void *memcpy(void *d, const void *s, unsigned long n);
int copy_elem(int *dst, const int *src) {
    memcpy(dst, src, sizeof(*dst));
    return 0;
}
'
run_neg "cwe120_safe_ptr_to_ptr" "SAST-CWE-120-MEMCPY" '
void *memcpy(void *d, const void *s, unsigned long n);
int save_ptr(char **out, char *p) {
    memcpy(out, &p, sizeof(p));
    return 0;
}
'

echo "--- 2. SAST-CWE-476-NULL-DEREF ---"
run_pos "cwe476_malloc" "SAST-CWE-476-NULL-DEREF" "CWE-476" '
void *malloc(unsigned long n);
int main(void) {
    int *p = (int *)malloc(16);
    *p = 42;
    return *p;
}
'
run_pos "cwe476_fopen" "SAST-CWE-476-NULL-DEREF" "CWE-476" '
struct FILE;
struct FILE *fopen(const char *p, const char *m);
int fclose(struct FILE *f);
int main(void) {
    struct FILE *fp = fopen("test.txt", "r");
    fclose(fp);
    return 0;
}
'
run_neg "cwe476_checked_early" "SAST-CWE-476-NULL-DEREF" '
void *malloc(unsigned long n);
int main(void) {
    int *p = (int *)malloc(16);
    if (!p) return 1;
    *p = 42;
    return *p;
}
'
run_neg "cwe476_checked_land" "SAST-CWE-476-NULL-DEREF" '
void *malloc(unsigned long n);
int main(void) {
    int *p = (int *)malloc(16);
    if (p != 0 && *p == 0) return 0;
    return 1;
}
'

echo "--- 3. SAST-CWE-415-416-UAF (double-free & UAF) ---"
run_pos "cwe415_double_free" "SAST-CWE-415-416-UAF" "CWE-415/CWE-416" '
void *malloc(unsigned long n);
void free(void *p);
int main(void) {
    char *p = (char *)malloc(16);
    if (!p) return 1;
    free(p);
    free(p);
    return 0;
}
'
run_pos "cwe416_uaf_deref" "SAST-CWE-415-416-UAF" "CWE-415/CWE-416" '
void *malloc(unsigned long n);
void free(void *p);
int main(void) {
    int *p = (int *)malloc(16);
    if (!p) return 1;
    free(p);
    return *p;
}
'
run_pos "cwe416_uaf_call" "SAST-CWE-415-416-UAF" "CWE-415/CWE-416" '
void *malloc(unsigned long n);
void free(void *p);
int use_ptr(char *p);
int main(void) {
    char *p = (char *)malloc(16);
    if (!p) return 1;
    free(p);
    return use_ptr(p);
}
'
run_neg "cwe415_safe_null" "SAST-CWE-415-416-UAF" '
void *malloc(unsigned long n);
void free(void *p);
int main(void) {
    int *p = (int *)malloc(16);
    if (!p) return 1;
    free(p);
    p = 0;
    free(p);
    return 0;
}
'
run_neg "cwe416_safe_branch" "SAST-CWE-415-416-UAF" '
void *malloc(unsigned long n);
void free(void *p);
int f(int flag) {
    int *p = (int *)malloc(16);
    if (!p) return 1;
    if (flag) {
        free(p);
        return 0;
    }
    *p = 7;
    free(p);
    return 0;
}
'

echo "--- 4. SAST-CWE-401-REALLOC ---"
run_pos "cwe401_realloc_leak" "SAST-CWE-401-REALLOC" "CWE-401" '
void *realloc(void *p, unsigned long n);
void f(void *p) {
    p = realloc(p, 64);
}
'
run_neg "cwe401_realloc_safe" "SAST-CWE-401-REALLOC" '
void *realloc(void *p, unsigned long n);
void free(void *p);
void *grow(void *p, unsigned long n) {
    void *tmp = realloc(p, n);
    if (!tmp) {
        free(p);
        return 0;
    }
    p = tmp;
    return p;
}
'

echo "--- 5. SAST-CWE-369-DIVZERO ---"
# Literal a / 0 is rejected even earlier by sema.scm (C99-SEMA-005); verify fail-closed
printf '%s\n' 'int main(void) { int a = 10; return a / 0; }' > "$TMPDIR/cwe369_const_zero.c"
if "$PROTEUS_CC" --sast-only --sarif-out "$TMPDIR/cwe369_const_zero.sarif" "$TMPDIR/cwe369_const_zero.c" >/dev/null 2>"$TMPDIR/cwe369_const_zero.err"; then
  fail "cwe369_const_zero exits non-zero" "unexpected exit 0"
else
  pass "cwe369_const_zero rejected fail-closed (C99-SEMA-005 / SAST-CWE-369-DIVZERO)"
fi
python3 - "$TMPDIR/cwe369_const_zero.sarif" <<'PY' && pass "cwe369_const_zero SARIF flags div-by-zero" || fail "cwe369_const_zero SARIF flags div-by-zero" "missing C99-SEMA-005/SAST-CWE-369-DIVZERO"
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    doc = json.load(f)
ids = {r.get("ruleId") for r in doc["runs"][0]["results"]}
assert ids & {"C99-SEMA-005", "SAST-CWE-369-DIVZERO"}, ids
PY
run_pos "cwe369_tainted_div" "SAST-CWE-369-DIVZERO" "CWE-369" '
int atoi(const char *s);
int main(int argc, char **argv) {
    int d = atoi(argv[1]);
    return 100 / d;
}
'
run_neg "cwe369_checked_div" "SAST-CWE-369-DIVZERO" '
int atoi(const char *s);
int main(int argc, char **argv) {
    int d = atoi(argv[1]);
    if (d == 0) return 1;
    return 100 / d;
}
'
run_neg "cwe369_float_div" "SAST-CWE-369-DIVZERO" '
double f(double x) {
    return x / 0.0;
}
'

echo "--- 6. SAST-CWE-457-UNINIT ---"
run_pos "cwe457_uninit" "SAST-CWE-457-UNINIT" "CWE-457" '
int f(void) {
    int x;
    return x + 1;
}
'
run_neg "cwe457_init" "SAST-CWE-457-UNINIT" '
int f(void) {
    int x = 0;
    return x + 1;
}
'
run_neg "cwe457_addr_taken" "SAST-CWE-457-UNINIT" '
void fill(int *p);
int f(void) {
    int x;
    fill(&x);
    return x;
}
'
run_neg "cwe457_static" "SAST-CWE-457-UNINIT" '
int f(void) {
    static int x;
    return x;
}
'

echo "--- 7. SAST-CWE-190-ALLOC-MUL ---"
run_pos "cwe190_malloc_mul" "SAST-CWE-190-ALLOC-MUL" "CWE-190" '
void *malloc(unsigned long n);
void *alloc_n(unsigned long n) {
    return malloc(n * sizeof(int));
}
'
run_neg "cwe190_calloc" "SAST-CWE-190-ALLOC-MUL" '
void *calloc(unsigned long n, unsigned long sz);
void *alloc_n(unsigned long n) {
    return calloc(n, sizeof(int));
}
'
run_neg "cwe190_checked_mul" "SAST-CWE-190-ALLOC-MUL" '
void *malloc(unsigned long n);
void *alloc_n(unsigned long n) {
    if (n > 1000000UL) return 0;
    return malloc(n * sizeof(int));
}
'

echo "--- 8. SAST-CWE-78-CMD-INJ ---"
run_pos "cwe78_system_var" "SAST-CWE-78-CMD-INJ" "CWE-78" '
int system(const char *cmd);
int run(const char *cmd) {
    return system(cmd);
}
'
run_neg "cwe78_system_lit" "SAST-CWE-78-CMD-INJ" '
int system(const char *cmd);
int run(void) {
    return system("echo ok");
}
'

echo "--- 9. SAST-CWE-22-PATH-TRAV ---"
run_pos "cwe22_fopen_argv" "SAST-CWE-22-PATH-TRAV" "CWE-22" '
struct FILE;
struct FILE *fopen(const char *p, const char *m);
int main(int argc, char **argv) {
    struct FILE *fp = fopen(argv[1], "r");
    if (!fp) return 1;
    return 0;
}
'
run_neg "cwe22_fopen_lit" "SAST-CWE-22-PATH-TRAV" '
struct FILE;
struct FILE *fopen(const char *p, const char *m);
int main(int argc, char **argv) {
    struct FILE *fp = fopen("config.ini", "r");
    if (!fp) return 1;
    return 0;
}
'
run_neg "cwe22_fopen_sanitized" "SAST-CWE-22-PATH-TRAV" '
struct FILE;
struct FILE *fopen(const char *p, const char *m);
char *strstr(const char *h, const char *n);
int main(int argc, char **argv) {
    char *path = argv[1];
    if (strstr(path, "..") != 0) return 1;
    struct FILE *fp = fopen(path, "r");
    if (!fp) return 1;
    return 0;
}
'

echo "--- 10. Real C99 Codebase Zero-FP Audit (Lua 5.4.7 & third_party/c_libs) ---"
NEW_RULES=(
  "SAST-CWE-120-MEMCPY"
  "SAST-CWE-125-MEMCPY-SRC"
  "SAST-CWE-787-LOOP-OOB"
  "SAST-CWE-476-NULL-DEREF"
  "SAST-CWE-415-416-UAF"
  "SAST-CWE-401-REALLOC"
  "SAST-CWE-369-DIVZERO"
  "SAST-CWE-457-UNINIT"
  "SAST-CWE-190-ALLOC-MUL"
  "SAST-CWE-78-CMD-INJ"
  "SAST-CWE-22-PATH-TRAV"
)

check_no_new_fp() {
  local src="$1"
  shift
  local base
  base="$(basename "$src" .c)"
  local sfile="$TMPDIR/fp_${base}.sarif"
  "$PROTEUS_CC" --sast-only --sarif-out "$sfile" "$@" "$src" >/dev/null 2>"$TMPDIR/fp_${base}.err" || true
  if [ ! -f "$sfile" ]; then
    fail "zero-FP $src" "SARIF missing: $(head -c 200 "$TMPDIR/fp_${base}.err")"
    return
  fi
  if python3 - "$sfile" "${NEW_RULES[@]}" <<'PY'
import json, sys
path = sys.argv[1]
new_rules = set(sys.argv[2:])
with open(path, "r", encoding="utf-8") as f:
    doc = json.load(f)
fps = [r for r in doc["runs"][0]["results"] if r.get("ruleId") in new_rules]
if fps:
    for r in fps:
        print(f"FP: {r['ruleId']}: {r['message']['text']} @ {r.get('properties', {}).get('astPath', '')}", file=sys.stderr)
    sys.exit(1)
PY
  then
    pass "zero-FP $src"
  else
    fail "zero-FP $src" "unexpected finding(s) from #1317 rules"
  fi
}

LUA_SRC="build/third_party/lua-5.4.7/src"
if [ -d "$LUA_SRC" ]; then
  for tu in lapi lcode lctype ldebug ldo ldump lfunc lgc llex lmem lobject lopcodes lparser lstate lstring ltable ltm lundump lvm lzio; do
    check_no_new_fp "$LUA_SRC/${tu}.c" -DLUA_USE_POSIX -I "$LUA_SRC"
  done
else
  echo "  [INFO] Lua 5.4.7 sources not cached at $LUA_SRC; skipping Lua audit."
fi

for libsrc in third_party/c_libs/sha256/sha256.c third_party/c_libs/lz4/lz4_block.c third_party/c_libs/json/json_scan.c; do
  if [ -f "$libsrc" ]; then
    check_no_new_fp "$libsrc" -I "$(dirname "$libsrc")"
  fi
done

echo "===================================================================="
echo " Summary: PASS=$PASS FAIL=$FAIL"
echo "===================================================================="
[ "$FAIL" -eq 0 ]
