#!/usr/bin/env bash
# tests/c99/test_cpython_p3_build.sh
# Differential build & runtime regression harness for CPython 3.12.12 Phase P3 (Issue #1259)
#
# Verifies:
#   1. SHA-256 pinning (CWE-494) and tar path traversal safety (CWE-22) on Python-3.12.12.tar.xz
#   2. Static core build (`libpython3.12.a` + `python`) with `bin/proteus-cc` (`--without-computed-gotos`)
#      using resource-safe concurrency (`-j2`, systemd-run MemoryMax=7500M, MemorySwapMax=0 when available)
#   3. 100% differential stdout & exit-code parity (`python_proteus` vs `python_gcc`) across:
#      - Battery 1: Smoke (sys, os, json, core language/object/float/bignum/exception/closure/class)
#      - Battery 2: Static-core stdlib (re, collections, itertools, io, functools, dataclasses,
#                   operator, codecs, ast, symtable, difflib, enum, heapq, bisect, weakref, copy,
#                   string, pure-Python async/await coroutine scheduler)
#      - Battery 3: Multi-threaded `threading` TLS isolation (4+ threads, threading.local, recursion,
#                   exception isolation, gc.collect)
#      - Battery 4: Core `unittest` subset (TestCase, subTest, assertRaises, setUp/tearDown, TextTestRunner)
#
# Note: Dynamic C extension `.so` modules (math, _struct, binascii, _csv, _socket/asyncio, _sha2)
# are intentionally excluded from the static core build and tracked in Phase P4 (Issue #1260).

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PCC="$ROOT/bin/proteus-cc"
THIRD_PARTY="$ROOT/build/third_party"
TARBALL="$THIRD_PARTY/Python-3.12.12.tar.xz"
SRC_DIR="$THIRD_PARTY/Python-3.12.12"
EXPECTED_SHA256="fb85a13414b028c49ba18bbd523c2d055a30b56b18b92ce454ea2c51edc656c4"

GCC_BUILD="$ROOT/build/cpython312_gcc_p3"
PCC_BUILD="$ROOT/build/cpython312_proteus"
GCC_PY="$GCC_BUILD/python"
PCC_PY="$PCC_BUILD/python"

JOBS="${CPYTHON_P3_JOBS:-2}"
MEM_MAX="${CPYTHON_P3_MEM_MAX:-7500M}"
REBUILD="${CPYTHON_P3_REBUILD:-0}"

TMP="$(mktemp -d "$ROOT/build/test_cpython_p3.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

run_capped() {
  if command -v systemd-run >/dev/null 2>&1; then
    systemd-run --quiet --scope -p "MemoryMax=$MEM_MAX" -p MemorySwapMax=0 "$@"
  else
    "$@"
  fi
}

echo "=== [CPython 3.12.12 Phase P3 Differential Harness (Issue #1259)] ==="

# 1. Integrity & path-safety verification (CWE-494 / CWE-22)
[ -x "$PCC" ] || { echo "[FAIL] bin/proteus-cc missing"; exit 1; }
[ -f "$TARBALL" ] || { echo "[FAIL] $TARBALL missing"; exit 1; }
ACTUAL_SHA256="$(sha256sum "$TARBALL" | awk '{print $1}')"
if [ "$ACTUAL_SHA256" != "$EXPECTED_SHA256" ]; then
  echo "[FAIL] SHA-256 mismatch on $TARBALL: got $ACTUAL_SHA256 expected $EXPECTED_SHA256"
  exit 1
fi
if tar -tJf "$TARBALL" | grep -qE '(^/|^\.\./|/\.\./|/\.\.$)'; then
  echo "[FAIL] Unsafe path detected in $TARBALL (CWE-22)"
  exit 1
fi
echo "[PASS] 1. Tarball SHA-256 pinned & tar entries path-safe"

if [ ! -d "$SRC_DIR" ]; then
  tar -xJf "$TARBALL" -C "$THIRD_PARTY"
fi

# 2. Ensure GCC baseline and Proteus builds exist
if [ "$REBUILD" = "1" ] || [ ! -x "$GCC_PY" ] || [ ! -f "$GCC_BUILD/libpython3.12.a" ]; then
  echo "[INFO] Building GCC baseline in $GCC_BUILD (-j$JOBS)..."
  mkdir -p "$GCC_BUILD"
  (cd "$GCC_BUILD" && "$SRC_DIR/configure" --without-computed-gotos --disable-test-modules --without-ensurepip > configure.log 2>&1 && make -j"$JOBS" libpython3.12.a python > make.log 2>&1)
fi

if [ "$REBUILD" = "1" ] || [ ! -x "$PCC_PY" ] || [ ! -f "$PCC_BUILD/libpython3.12.a" ]; then
  echo "[INFO] Building Proteus CPython core in $PCC_BUILD (-j$JOBS, MemoryMax=$MEM_MAX)..."
  mkdir -p "$PCC_BUILD"
  if [ "$REBUILD" = "1" ] || [ ! -f "$PCC_BUILD/Makefile" ]; then
    (cd "$PCC_BUILD" && "$SRC_DIR/configure" CC="$PCC" --without-computed-gotos --disable-test-modules --without-ensurepip > configure.log 2>&1)
  fi
  run_capped bash -c "cd '$PCC_BUILD' && make -j'$JOBS' libpython3.12.a python > make_p3_full.log 2>&1"
fi

GCC_OBJS="$(ar t "$GCC_BUILD/libpython3.12.a" | wc -l)"
PCC_OBJS="$(ar t "$PCC_BUILD/libpython3.12.a" | wc -l)"
if [ "$PCC_OBJS" -ne "$GCC_OBJS" ]; then
  echo "[FAIL] libpython3.12.a object count mismatch: proteus=$PCC_OBJS gcc=$GCC_OBJS"
  exit 1
fi
echo "[PASS] 2. libpython3.12.a ($PCC_OBJS/$GCC_OBJS objects) & python binaries ready"

diff_py() {
  local name="$1"
  local script="$2"
  local gcc_out="$TMP/${name}_gcc.out"
  local pcc_out="$TMP/${name}_pcc.out"
  local gcc_err="$TMP/${name}_gcc.err"
  local pcc_err="$TMP/${name}_pcc.err"
  local gcc_rc=0
  local pcc_rc=0

  timeout --kill-after=3 60 "$GCC_PY" -B "$script" >"$gcc_out" 2>"$gcc_err" || gcc_rc=$?
  timeout --kill-after=3 60 "$PCC_PY" -B "$script" >"$pcc_out" 2>"$pcc_err" || pcc_rc=$?

  if [ "$gcc_rc" -ne "$pcc_rc" ]; then
    echo "[FAIL] $name: exit code mismatch (proteus=$pcc_rc gcc=$gcc_rc)"
    echo "--- gcc stderr ---"; head -n 30 "$gcc_err"
    echo "--- proteus stderr ---"; head -n 30 "$pcc_err"
    exit 1
  fi
  if ! diff -u "$gcc_out" "$pcc_out"; then
    echo "[FAIL] $name: stdout mismatch (proteus vs gcc)"
    echo "--- gcc stderr ---"; head -n 30 "$gcc_err"
    echo "--- proteus stderr ---"; head -n 30 "$pcc_err"
    exit 1
  fi
  echo "[PASS] $name (exit=$pcc_rc, $(wc -l < "$pcc_out") lines exact match)"
}

# Battery 1: Smoke (sys, os, json, core language semantics)
cat > "$TMP/b1_smoke.py" <<'EOF'
import json, os, sys

print("ver", sys.version_info[:3])
payload = {
    "nums": [1, -2, 3, 2**100 + 7],
    "nested": {"a": True, "b": None, "c": 3.5, "s": "日本語-ok"},
}
encoded = json.dumps(payload, sort_keys=True, ensure_ascii=False)
decoded = json.loads(encoded)
print("json_roundtrip", decoded == payload, encoded)

# Closures, generators, classes, inheritance, descriptors, exceptions
def make_acc(init):
    val = init
    def add(x):
        nonlocal val
        val += x
        return val
    return add

acc = make_acc(10)
print("closure", [acc(i) for i in range(1, 6)])

def fib_gen(n):
    a, b = 0, 1
    for _ in range(n):
        yield a
        a, b = b, a + b

print("fib", list(fib_gen(12)))

class Base:
    def __init__(self, x):
        self.x = x
    def compute(self):
        return self.x * 2

class Child(Base):
    def compute(self):
        return super().compute() + 1

try:
    raise KeyError("boom")
except KeyError as exc:
    print("exc", type(exc).__name__, exc.args)
finally:
    print("finally_ok")

print("oop", Child(21).compute(), os.path.join("a", "b", "c"))
print("bignum", (1 << 200) // (1 << 100) == (1 << 100), pow(3, 50, 97))
EOF
diff_py "b1_smoke" "$TMP/b1_smoke.py"

# Battery 2: Static-core stdlib battery
cat > "$TMP/b2_stdlib.py" <<'EOF'
import ast
import bisect
import codecs
import collections
import copy
import dataclasses
import difflib
import enum
import functools
import heapq
import io
import itertools
import operator
import re
import string
import symtable
import weakref

# re
pat = re.compile(r"(?P<key>[a-z]+)=(?P<val>\d+)")
print("re", [(m.group("key"), int(m.group("val"))) for m in pat.finditer("x=10 foo=25 z=7")])

# collections
dq = collections.deque([1, 2, 3])
dq.appendleft(0)
dq.rotate(-1)
cnt = collections.Counter("abracadabra")
dd = collections.defaultdict(list)
for k, v in [("a", 1), ("b", 2), ("a", 3)]:
    dd[k].append(v)
od = collections.OrderedDict([("k1", 1), ("k2", 2)])
od.move_to_end("k1")
Pt = collections.namedtuple("Pt", "x y")
print("collections", list(dq), cnt.most_common(3), dict(dd), list(od.items()), Pt(3, 4))

# itertools + functools + operator
print("itertools", list(itertools.islice(itertools.accumulate(range(1, 6)), 5)))
print("product", list(itertools.product([1, 2], ["a", "b"])))
print("groupby", [(k, list(g)) for k, g in itertools.groupby("aaabbc")])
print("reduce", functools.reduce(operator.mul, range(1, 7), 1))

# io
sio = io.StringIO()
sio.write("hello\nworld\n")
sio.seek(0)
bio = io.BytesIO(b"abcdef")
bio.seek(2)
print("io", sio.readlines(), bio.read(3))

# dataclasses + enum
@dataclasses.dataclass(frozen=True)
class Item:
    name: str
    qty: int

class Color(enum.Enum):
    RED = 1
    GREEN = 2

print("dc_enum", Item("pen", 3), Color.GREEN.name, Color.GREEN.value)

# codecs, ast, symtable, difflib, heapq, bisect, copy, string, weakref
raw = "hello-utf8-✓"
print("codecs", codecs.decode(codecs.encode(raw, "utf-8"), "utf-8") == raw)
tree = ast.parse("def f(x):\n    y = x + 1\n    return y * 2\n")
print("ast", [type(n).__name__ for n in ast.walk(tree)][:8])
st = symtable.symtable("def g(a):\n    b = a + 1\n    return b\n", "<t>", "exec")
print("symtable", st.get_identifiers(), [c.get_name() for c in st.get_children()])
print("difflib", list(difflib.unified_diff(["a\n", "b\n"], ["a\n", "c\n"], lineterm="")))
heap = [5, 1, 9, 3, 2]
heapq.heapify(heap)
print("heapq", [heapq.heappop(heap) for _ in range(5)])
arr = [10, 20, 30, 40]
print("bisect", bisect.bisect_left(arr, 25), bisect.bisect_right(arr, 30))
print("copy", copy.deepcopy({"x": [1, {"y": 2}]}))
print("template", string.Template("$who=$val").substitute(who="ok", val=42))

class Obj:
    pass

o = Obj()
r = weakref.ref(o)
alive = r() is o
del o
print("weakref", alive, r() is None)

# Pure-Python cooperative async/await coroutine scheduler (no _socket required)
class YieldTick:
    def __await__(self):
        yield None

async def worker(tag, n, log):
    for i in range(n):
        log.append(f"{tag}:{i}")
        await YieldTick()
    return f"{tag}=done"

def run_loop(coros):
    queue = collections.deque(coros)
    results = []
    while queue:
        c = queue.popleft()
        try:
            c.send(None)
            queue.append(c)
        except StopIteration as stop:
            results.append(stop.value)
    return results

alog = []
ares = run_loop([worker("A", 3, alog), worker("B", 3, alog)])
print("coro", alog, ares)
EOF
diff_py "b2_stdlib" "$TMP/b2_stdlib.py"

# Battery 3: Multi-threaded TLS isolation + gc.collect
cat > "$TMP/b3_threading_tls.py" <<'EOF'
import gc
import threading

tls = threading.local()
results = []
lock = threading.Lock()
barrier = threading.Barrier(6)

def rec_sum(n):
    if n <= 0:
        return 0
    return n + rec_sum(n - 1)

def run_worker(tid):
    tls.tid = tid
    tls.buf = []
    barrier.wait()
    for step in range(25):
        tls.buf.append(tls.tid * 100 + step)
        if step == 12:
            try:
                raise ValueError(f"err-{tid}")
            except ValueError as e:
                tls.err = str(e)
        if step % 5 == 0:
            barrier.wait()
    s = rec_sum(40)
    ok_tid = (tls.tid == tid)
    ok_len = (len(tls.buf) == 25)
    ok_sum = (sum(tls.buf) == 25 * tid * 100 + (24 * 25 // 2))
    ok_err = (tls.err == f"err-{tid}")
    with lock:
        results.append((tid, ok_tid, ok_len, ok_sum, ok_err, s))

threads = [threading.Thread(target=run_worker, args=(i,)) for i in range(6)]
for t in threads:
    t.start()
for t in threads:
    t.join()

gc.collect()
for row in sorted(results):
    print("thread", row)
print("all_ok", len(results) == 6 and all(r[1] and r[2] and r[3] and r[4] and r[5] == 820 for r in results))
EOF
diff_py "b3_threading_tls" "$TMP/b3_threading_tls.py"

# Battery 4: Core unittest subset
cat > "$TMP/b4_unittest.py" <<'EOF'
import io
import unittest

class CoreSuite(unittest.TestCase):
    def setUp(self):
        self.base = [1, 2, 3, 4]

    def tearDown(self):
        self.base = None

    def test_arithmetic_and_collections(self):
        self.assertEqual(sum(self.base), 10)
        self.assertIn(3, self.base)
        self.assertDictEqual({"a": 1, "b": 2}, dict([("b", 2), ("a", 1)]))

    def test_subtests(self):
        for n in range(1, 6):
            with self.subTest(n=n):
                self.assertEqual(n * n, sum(2 * k + 1 for k in range(n)))

    def test_exceptions(self):
        with self.assertRaises(ZeroDivisionError):
            _ = 1 // 0
        with self.assertRaisesRegex(ValueError, "invalid literal"):
            int("not-an-int")

    def test_float_and_slicing(self):
        self.assertAlmostEqual(0.1 + 0.2, 0.3, places=12)
        self.assertEqual(self.base[::-1], [4, 3, 2, 1])

suite = unittest.defaultTestLoader.loadTestsFromTestCase(CoreSuite)
buf = io.StringIO()
runner = unittest.TextTestRunner(stream=buf, verbosity=0)
res = runner.run(suite)
print("tests_run", res.testsRun, "failures", len(res.failures), "errors", len(res.errors), "ok", res.wasSuccessful())
EOF
diff_py "b4_unittest" "$TMP/b4_unittest.py"

echo "=== [PASS] All CPython 3.12.12 Phase P3 differential tests passed ==="
