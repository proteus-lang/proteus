#!/usr/bin/env bash
# tests/c99/test_cpython_p4_ext_and_bench.sh
# Differential build, dynamic extension (.so), 0-TEXTREL, and computed-goto
# benchmark harness for CPython 3.12.12 Phase P4 (Issue #1260).
#
# Verifies:
#   1. SHA-256 pinning (CWE-494) & tar path-safety (CWE-22) on Python-3.12.12.tar.xz
#   2. `CC=bin/proteus-cc ./configure --with-computed-gotos` detects computed gotos
#      (`HAVE_COMPUTED_GOTOS 1`, `USE_COMPUTED_GOTOS 1`) and builds full `python` +
#      all available dynamic C extension `Modules/*.cpython-312-x86_64-linux-gnu.so`
#   3. Zero `TEXTREL` (`readelf -d`) across EVERY built `.so` extension module
#   4. 100% differential stdout & exit-code parity (`python_proteus_p4` vs `python_gcc_p4`)
#      across 40+ dynamic C extensions, multi-threaded TLS concurrency, and bytecode torture
#   5. Bytecode dispatch performance benchmark (`proteus` computed-goto vs switch vs `gcc`)

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PCC="$ROOT/bin/proteus-cc"
THIRD_PARTY="$ROOT/build/third_party"
TARBALL="$THIRD_PARTY/Python-3.12.12.tar.xz"
SRC_DIR="$THIRD_PARTY/Python-3.12.12"
EXPECTED_SHA256="fb85a13414b028c49ba18bbd523c2d055a30b56b18b92ce454ea2c51edc656c4"

GCC_P4_BUILD="$ROOT/build/cpython312_gcc_p4"
PCC_P4_BUILD="$ROOT/build/cpython312_proteus_p4"
GCC_P3_BUILD="$ROOT/build/cpython312_gcc_p3"
PCC_P3_BUILD="$ROOT/build/cpython312_proteus"

GCC_P4_PY="$GCC_P4_BUILD/python"
PCC_P4_PY="$PCC_P4_BUILD/python"
GCC_P3_PY="$GCC_P3_BUILD/python"
PCC_P3_PY="$PCC_P3_BUILD/python"

JOBS="${CPYTHON_P4_JOBS:-2}"
MEM_MAX="${CPYTHON_P4_MEM_MAX:-7500M}"
REBUILD="${CPYTHON_P4_REBUILD:-0}"
BENCH_RUNS="${CPYTHON_P4_BENCH_RUNS:-3}"

TMP="$(mktemp -d "$ROOT/build/test_cpython_p4.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

run_capped() {
  if command -v systemd-run >/dev/null 2>&1; then
    systemd-run --quiet --scope -p "MemoryMax=$MEM_MAX" -p MemorySwapMax=0 "$@"
  else
    "$@"
  fi
}

echo "=== [CPython 3.12.12 Phase P4 Dynamic Ext & Computed-Goto Harness (Issue #1260)] ==="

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

# 2. Ensure GCC P4 and Proteus P4 builds exist
if [ "$REBUILD" = "1" ] || [ ! -x "$GCC_P4_PY" ] || [ ! -f "$GCC_P4_BUILD/pybuilddir.txt" ]; then
  echo "[INFO] Building GCC P4 reference (--with-computed-gotos) in $GCC_P4_BUILD (-j$JOBS)..."
  mkdir -p "$GCC_P4_BUILD"
  (cd "$GCC_P4_BUILD" && "$SRC_DIR/configure" --with-computed-gotos --disable-test-modules --without-ensurepip > configure.log 2>&1 && make -j"$JOBS" build_all > make_p4.log 2>&1)
fi

if [ "$REBUILD" = "1" ] || [ ! -x "$PCC_P4_PY" ] || [ ! -f "$PCC_P4_BUILD/pybuilddir.txt" ]; then
  echo "[INFO] Building Proteus P4 (--with-computed-gotos + dynamic .so) in $PCC_P4_BUILD (-j$JOBS)..."
  mkdir -p "$PCC_P4_BUILD"
  if [ "$REBUILD" = "1" ] || [ ! -f "$PCC_P4_BUILD/Makefile" ]; then
    (cd "$PCC_P4_BUILD" && "$SRC_DIR/configure" CC="$PCC" \
      CPPFLAGS="-isystem /usr/include/x86_64-linux-gnu -isystem /usr/include" \
      CFLAGS="-std=c11" \
      --with-computed-gotos --disable-test-modules --without-ensurepip > configure.log 2>&1)
  fi
  run_capped bash -c "cd '$PCC_P4_BUILD' && make -j'$JOBS' \
    LIBMPDEC_CFLAGS='-I\$(srcdir)/Modules/_decimal/libmpdec -DCONFIG_64=1 -DANSI=1 \$(PY_STDMODULE_CFLAGS) \$(CCSHARED)' \
    MODULE__DECIMAL_CFLAGS='-I\$(srcdir)/Modules/_decimal/libmpdec -DCONFIG_64=1 -DANSI=1' \
    build_all > make_p4.log 2>&1"
fi

# 3. Verify computed-goto macros in pyconfig.h
grep -q '^#define HAVE_COMPUTED_GOTOS 1$' "$PCC_P4_BUILD/pyconfig.h" || {
  echo "[FAIL] HAVE_COMPUTED_GOTOS 1 not set in $PCC_P4_BUILD/pyconfig.h"
  exit 1
}
grep -q '^#define USE_COMPUTED_GOTOS 1$' "$PCC_P4_BUILD/pyconfig.h" || {
  echo "[FAIL] USE_COMPUTED_GOTOS 1 not set in $PCC_P4_BUILD/pyconfig.h"
  exit 1
}
echo "[PASS] 2. pyconfig.h confirms HAVE_COMPUTED_GOTOS=1 & USE_COMPUTED_GOTOS=1"

# 4. Audit dynamic extension .so count and enforce 0 TEXTREL across ALL built .so modules
SO_COUNT=0
TEXTREL_COUNT=0
for so in "$PCC_P4_BUILD"/Modules/*.cpython-312-x86_64-linux-gnu.so; do
  [ -f "$so" ] || continue
  SO_COUNT=$((SO_COUNT + 1))
  if readelf -d "$so" | grep -q 'TEXTREL'; then
    echo "[FAIL] TEXTREL detected in $so"
    TEXTREL_COUNT=$((TEXTREL_COUNT + 1))
  fi
done
if [ "$SO_COUNT" -lt 10 ]; then
  echo "[FAIL] Expected >= 10 dynamic .so extensions, found $SO_COUNT"
  exit 1
fi
if [ "$TEXTREL_COUNT" -ne 0 ]; then
  echo "[FAIL] $TEXTREL_COUNT .so modules contain forbidden TEXTREL"
  exit 1
fi
echo "[PASS] 3. Dynamic C extensions built: $SO_COUNT .so modules, 0 TEXTREL"

diff_py() {
  local name="$1"
  local script="$2"
  local gcc_out="$TMP/${name}_gcc.out"
  local pcc_out="$TMP/${name}_pcc.out"
  local gcc_err="$TMP/${name}_gcc.err"
  local pcc_err="$TMP/${name}_pcc.err"
  local gcc_rc=0
  local pcc_rc=0

  timeout --kill-after=3 60 "$GCC_P4_PY" -B "$script" >"$gcc_out" 2>"$gcc_err" || gcc_rc=$?
  timeout --kill-after=3 60 "$PCC_P4_PY" -B "$script" >"$pcc_out" 2>"$pcc_err" || pcc_rc=$?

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

# Battery 1: 40+ Dynamic C Extension Modules Functional Differential Parity
cat > "$TMP/b1_dynamic_exts.py" <<'EOF'
import array
import asyncio
import binascii
import bisect
import bz2
import cmath
import contextvars
import csv
import ctypes
import datetime
import decimal
import fcntl
import grp
import hashlib
import heapq
import io
import json
import math
import mmap
import opcode
import pickle
import queue
import random
import resource
import select
import socket
import ssl
import statistics
import struct
import unicodedata
import xml.etree.ElementTree as ET
import zlib
import zoneinfo

# Ensure extensions are loaded as actual C .so modules
import _asyncio, _bisect, _blake2, _bz2, _codecs_jp, _contextvars, _csv, _ctypes
import _datetime, _decimal, _elementtree, _hashlib, _heapq, _json, _lsprof
import _md5, _multibytecodec, _opcode, _pickle, _queue, _random, _sha1, _sha2
import _sha3, _socket, _ssl, _statistics, _struct, pyexpat

print("ext_loaded", all(hasattr(m, "__file__") and m.__file__.endswith(".so") for m in [
    math, cmath, _struct, binascii, zlib, _bz2, _random, _json, _csv, _bisect,
    _heapq, array, _datetime, unicodedata, _pickle, _md5, _sha1, _sha2, _sha3,
    _hashlib, _blake2, _socket, select, _statistics, _decimal, pyexpat, _ctypes, _ssl
]))

# math & cmath
print("math", round(math.sin(1.0), 12), round(math.cos(1.0), 12), math.gcd(48, 180), math.isqrt(10**12 + 7))
z = cmath.exp(1j * math.pi)
print("cmath", round(z.real, 12), round(z.imag, 12))

# _struct & array
packed = struct.pack(">iHfQd", -42, 65000, 1.5, 0x123456789ABCDEF0, 3.25)
print("struct", struct.unpack(">iHfQd", packed))
a = array.array("i", [10, 20, 30, 40])
a.reverse()
print("array", list(a), a.itemsize)

# binascii, zlib, bz2
raw = b"proteus-cpython-3.12-phase-p4-computed-goto!" * 12
print("binascii", binascii.crc32(raw), binascii.hexlify(b"\xde\xad\xbe\xef").decode())
zdata = zlib.compress(raw, level=6)
bdata = bz2.compress(raw, compresslevel=5)
print("compress", zlib.decompress(zdata) == raw, bz2.decompress(bdata) == raw, len(zdata), len(bdata))

# _json, _csv, _pickle
obj = {"k": [1, 2, 3, -99, True, None, "日本語"], "nested": {"x": 2.5}}
print("json", json.loads(json.dumps(obj, sort_keys=True)) == obj)
buf = io.StringIO()
w = csv.writer(buf)
w.writerow(["a", "b,c", '"q"'])
w.writerow(["1", "2", "3"])
buf.seek(0)
print("csv", list(csv.reader(buf)))
for proto in range(0, pickle.HIGHEST_PROTOCOL + 1):
    blob = pickle.dumps(obj, protocol=proto)
    assert pickle.loads(blob) == obj
print("pickle_all_protos", pickle.HIGHEST_PROTOCOL)

# _random, _bisect, _heapq, _statistics, _decimal
rng = random.Random(20261229)
print("random", [rng.randint(0, 1000) for _ in range(8)])
xs = [1, 3, 5, 7, 9]
print("bisect", bisect.bisect_left(xs, 5), bisect.bisect_right(xs, 5))
h = [9, 2, 7, 1, 5]
heapq.heapify(h)
print("heapq", [heapq.heappop(h) for _ in range(5)])
print("stats", round(statistics.mean([1.0, 2.5, 4.0, 8.5]), 9), round(statistics.pstdev([2, 4, 4, 4, 5, 5, 7, 9]), 9))
with decimal.localcontext() as ctx:
    ctx.prec = 34
    d = (decimal.Decimal("1") / decimal.Decimal("7")) * decimal.Decimal("7")
    print("decimal", decimal.Decimal("1.1") + decimal.Decimal("2.2"), str(d)[:20])

# _datetime, _zoneinfo, unicodedata, _codecs_jp
dt = datetime.datetime(2026, 12, 29, 12, 34, 56, tzinfo=zoneinfo.ZoneInfo("UTC"))
print("datetime", dt.isoformat(), (dt + datetime.timedelta(days=10)).date().isoformat())
print("unicode", unicodedata.name("λ"), unicodedata.normalize("NFC", "e\u0301") == "\u00e9")
jp = "日本語テスト"
print("codecs_jp", jp.encode("euc_jp").decode("euc_jp") == jp, jp.encode("shift_jis").decode("shift_jis") == jp)

# hashlib (_md5, _sha1, _sha2, _sha3, _blake2, _hashlib)
msg = b"Proteus CPython 3.12 Phase P4"
print("md5", hashlib.md5(msg).hexdigest())
print("sha1", hashlib.sha1(msg).hexdigest())
print("sha256", hashlib.sha256(msg).hexdigest())
print("sha512", hashlib.sha512(msg).hexdigest()[:32])
print("sha3_256", hashlib.sha3_256(msg).hexdigest())
print("blake2b", hashlib.blake2b(msg, digest_size=16).hexdigest())

# pyexpat & _elementtree
root = ET.fromstring('<doc ver="4"><item id="1">alpha</item><item id="2">beta</item></doc>')
print("xml", root.attrib["ver"], [(el.attrib["id"], el.text) for el in root.findall("item")])

# _socket, select, _asyncio, _contextvars, _queue, _ctypes, _ssl, _opcode, mmap
s1, s2 = socket.socketpair()
s1.sendall(b"ping-p4")
rlist, _, _ = select.select([s2], [], [], 1.0)
got = rlist[0].recv(16)
s1.close(); s2.close()
print("socketpair", got)

cv = contextvars.ContextVar("cv", default=0)
async def coro_main():
    cv.set(42)
    q = queue.SimpleQueue()
    q.put(cv.get() + 1)
    await asyncio.sleep(0)
    return q.get()
print("asyncio", asyncio.run(coro_main()))

arr_c = (ctypes.c_int32 * 4)(10, 20, 30, 40)
print("ctypes", list(arr_c), ctypes.sizeof(arr_c))
print("ssl_ver_ok", isinstance(ssl.OPENSSL_VERSION, str) and len(ssl.OPENSSL_VERSION) > 0)
print("opcode_ok", "RETURN_VALUE" in opcode.opmap)

mm = mmap.mmap(-1, 64)
mm.write(b"mmap-ok")
mm.seek(0)
print("mmap", mm.read(7))
mm.close()
EOF
diff_py "b1_dynamic_exts" "$TMP/b1_dynamic_exts.py"

# Battery 2: Multi-threaded TLS + Dynamic Extensions Concurrency
cat > "$TMP/b2_mt_ext_tls.py" <<'EOF'
import decimal
import hashlib
import json
import math
import threading
import zlib

tls = threading.local()
out = [None] * 4

def worker(tid):
    tls.acc = 0
    for i in range(1, 51):
        v = (tid + 1) * i
        h = hashlib.sha256(f"{tid}:{i}".encode()).digest()
        c = zlib.crc32(h)
        d = decimal.Decimal(v) / decimal.Decimal(3)
        j = json.loads(json.dumps({"t": tid, "i": i, "c": c & 0xFFFF}))
        tls.acc = (tls.acc + j["c"] + int(math.isqrt(v * 100)) + int(d * 3)) & 0x7FFFFFFF
    out[tid] = tls.acc

threads = [threading.Thread(target=worker, args=(t,)) for t in range(4)]
for th in threads:
    th.start()
for th in threads:
    th.join()
print("mt_tls_ext", out)
EOF
diff_py "b2_mt_ext_tls" "$TMP/b2_mt_ext_tls.py"

# Battery 3: Computed-Goto Bytecode Dispatch Torture
cat > "$TMP/b3_bytecode_torture.py" <<'EOF'
# Exercise diverse CPython 3.12 opcodes under computed-goto dispatch
def eval_vm(program):
    stack = []
    pc = 0
    n = len(program)
    while pc < n:
        op = program[pc]
        match op:
            case ("PUSH", v):
                stack.append(v)
            case ("ADD",):
                b = stack.pop(); a = stack.pop(); stack.append(a + b)
            case ("SUB",):
                b = stack.pop(); a = stack.pop(); stack.append(a - b)
            case ("MUL",):
                b = stack.pop(); a = stack.pop(); stack.append(a * b)
            case ("DUP",):
                stack.append(stack[-1])
            case ("XOR",):
                b = stack.pop(); a = stack.pop(); stack.append(a ^ b)
            case _:
                raise ValueError(op)
        pc += 1
    return stack[-1]

prog = [("PUSH", 7), ("DUP",), ("MUL",), ("PUSH", 13), ("ADD",), ("PUSH", 5), ("SUB",), ("PUSH", 3), ("XOR",)]
print("match_vm", eval_vm(prog))

# Generator send/throw, comprehensions, closures, exception chaining
def running_avg():
    total = 0
    count = 0
    while True:
        try:
            x = yield (total // count if count else 0)
            total += x
            count += 1
        except ZeroDivisionError:
            total = 0
            count = 0

g = running_avg()
next(g)
vals = [g.send(v) for v in (10, 20, 30, 40)]
g.throw(ZeroDivisionError)
vals.append(g.send(100))
print("gen_send_throw", vals)

table = {k: sum(i * i for i in range(k)) for k in range(1, 20) if k % 2 == 1}
print("comp", sorted(table.items()))
EOF
diff_py "b3_bytecode_torture" "$TMP/b3_bytecode_torture.py"

# 5. Bytecode Dispatch Performance Benchmark (proteus P4 vs P3 vs gcc P4 vs P3)
cat > "$TMP/bench_dispatch.py" <<'EOF'
import time

def bench_loop_arith():
    s = 0
    for i in range(400000):
        s = (s + (i * 3) - (i >> 1)) & 0x3FFFFFFF
    return s

def bench_fib_rec():
    def fib(n):
        if n < 2:
            return n
        return fib(n - 1) + fib(n - 2)
    return fib(26)

def bench_state_machine():
    acc = 1
    state = 0
    for i in range(300000):
        if state == 0:
            acc = (acc + i + 3) & 0xFFFFFF
            state = 1
        elif state == 1:
            acc = (acc ^ (i << 1)) & 0xFFFFFF
            state = 2
        elif state == 2:
            acc = (acc - (i >> 2) + 7) & 0xFFFFFF
            state = 3
        else:
            acc = (acc + (acc >> 3) + 1) & 0xFFFFFF
            state = 0
    return acc

def bench_comprehension():
    total = 0
    for r in range(80):
        xs = [((i * 7 + r) ^ (i >> 1)) & 255 for i in range(2500)]
        total += sum(xs)
    return total

cases = [
    ("loop_arith", bench_loop_arith),
    ("fib_26", bench_fib_rec),
    ("state_machine", bench_state_machine),
    ("comprehension", bench_comprehension),
]

out = []
for name, fn in cases:
    t0 = time.perf_counter()
    res = fn()
    dt = (time.perf_counter() - t0) * 1000.0
    out.append(f"{name}:{res}:{dt:.2f}")
print(" ".join(out))
EOF

echo ""
echo "=== [Bytecode Dispatch Performance Benchmark (median of $BENCH_RUNS runs, ms)] ==="
run_bench_median() {
  local label="$1"
  local pybin="$2"
  local runs_file="$TMP/bench_${label}.txt"
  : > "$runs_file"
  for _ in $(seq 1 "$BENCH_RUNS"); do
    "$pybin" -B "$TMP/bench_dispatch.py" >> "$runs_file"
  done
  "$GCC_P4_PY" -B - "$label" "$runs_file" <<'PY'
import statistics, sys
label, path = sys.argv[1], sys.argv[2]
rows = [line.strip().split() for line in open(path) if line.strip()]
by_name = {}
checksums = {}
for row in rows:
    for item in row:
        name, res, ms = item.split(":")
        by_name.setdefault(name, []).append(float(ms))
        checksums[name] = res
parts = [f"{k}={statistics.median(v):.1f}ms" for k, v in by_name.items()]
total = sum(statistics.median(v) for v in by_name.values())
chk = ",".join(f"{k}={checksums[k]}" for k in by_name)
print(f"  {label:<22s} total={total:6.1f}ms | {'  '.join(parts)}")
print(f"CHECKSUM {label} {chk}", file=sys.stderr)
PY
}

CHK_FILE="$TMP/bench_checksums.txt"
: > "$CHK_FILE"
run_bench_median "proteus_p4_cgoto" "$PCC_P4_PY" 2>>"$CHK_FILE"
if [ -x "$PCC_P3_PY" ]; then
  run_bench_median "proteus_p3_switch" "$PCC_P3_PY" 2>>"$CHK_FILE"
fi
run_bench_median "gcc_p4_cgoto" "$GCC_P4_PY" 2>>"$CHK_FILE"
if [ -x "$GCC_P3_PY" ]; then
  run_bench_median "gcc_p3_switch" "$GCC_P3_PY" 2>>"$CHK_FILE"
fi

# Verify all benchmarked binaries produced bit-identical checksums
UNIQ_CHK="$(awk '{print $3}' "$CHK_FILE" | sort -u | wc -l)"
if [ "$UNIQ_CHK" -ne 1 ]; then
  echo "[FAIL] Benchmark checksum mismatch across binaries:"
  cat "$CHK_FILE"
  exit 1
fi
echo "[PASS] 4. All benchmarked binaries produced identical checksums ($(head -n1 "$CHK_FILE" | awk '{print $3}'))"
echo ""
echo "ALL CPython 3.12 Phase P4 dynamic extension & computed-goto checks PASSED!"
