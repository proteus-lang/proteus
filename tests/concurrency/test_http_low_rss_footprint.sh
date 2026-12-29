#!/bin/bash
set -euo pipefail

# =======================================================================
# Test Suite: HTTP Server Low-RSS Footprint & Lazy Buffers (Issue #1376)
#   1. Lazy HTTP header buffer (1KiB -> 2 -> 4 -> 8KiB+256), shrink on KA,
#      fragmented recv, 431 (>8192B headers), 413 (>65536B body)
#   2. PROTEUS_GC_PROFILE=low-rss & clamped PROTEUS_NURSERY_KB / PROTEUS_MATURE_MB
#      (CWE-190/CWE-400 safe parsing & clamping)
#   3. M2 w=4, c=1000 Keep-Alive RSS comparison (low-rss < server, errs=0)
#   4. Stress GC sanity (no crash / no corruption)
# =======================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROTEUS_BOOT="${PROTEUS_BOOT:-$ROOT_DIR/bin/proteus-boot}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/test_http_low_rss.XXXXXX")"

cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

SRV_BIN="$TMP_DIR/concurrent_http_server_aot"
echo "=== Building concurrent_http_server AOT ELF ==="
"$PROTEUS_BOOT" --target=elf -o "$SRV_BIN" "$ROOT_DIR/examples/http/concurrent_http_server.scm"

echo "=== Running Low-RSS Functional, Security & M2 w=4 c=1000 Benchmark Suite ==="
python3 - "$SRV_BIN" << 'PY'
import os, signal, socket, subprocess, sys, time

SRV_BIN = sys.argv[1]
passed = 0
total = 0

def check(cond, label, detail=""):
    global passed, total
    total += 1
    if cond:
        passed += 1
        print(f"  [PASS] {label}")
    else:
        print(f"  [FAIL] {label}: {detail}", file=sys.stderr)
        sys.exit(1)

def wait_listen(proc, timeout=15.0):
    deadline = time.perf_counter() + timeout
    while time.perf_counter() < deadline:
        line = proc.stdout.readline()
        if not line:
            raise RuntimeError(f"server exited early rc={proc.poll()} err={proc.stderr.read()}")
        if line.startswith("LISTENING "):
            return int(line.split()[1])
    raise TimeoutError("timed out waiting for LISTENING")

def child_pids(ppid):
    out = []
    for n in os.listdir("/proc"):
        if not n.isdigit():
            continue
        try:
            for l in open(f"/proc/{n}/status"):
                if l.startswith("PPid:") and int(l.split()[1]) == ppid:
                    out.append(int(n))
                    break
        except OSError:
            pass
    return sorted(out)

def proc_rss_kib(pid):
    try:
        for l in open(f"/proc/{pid}/status"):
            if l.startswith("VmRSS:"):
                return int(l.split()[1])
    except OSError:
        pass
    return 0

def recv_resp(sock):
    buf = b""
    while b"\r\n\r\n" not in buf:
        c = sock.recv(4096)
        if not c:
            break
        buf += c
    if b"\r\n\r\n" not in buf:
        return "", b""
    idx = buf.index(b"\r\n\r\n")
    head = buf[:idx].decode("ascii", errors="replace")
    rest = buf[idx + 4:]
    clen = 0
    for line in head.split("\r\n")[1:]:
        if line.lower().startswith("content-length:"):
            clen = int(line.split(":", 1)[1].strip())
    while len(rest) < clen:
        c = sock.recv(4096)
        if not c:
            break
        rest += c
    return head, rest[:clen]

def start_server(workers=1, env_extra=None):
    env = os.environ.copy()
    if env_extra:
        env.update(env_extra)
    p = subprocess.Popen(
        [SRV_BIN, "0", "--workers", str(workers)],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env
    )
    port = wait_listen(p)
    return p, port

def stop_server(p):
    p.send_signal(signal.SIGTERM)
    try:
        p.wait(timeout=5)
    except subprocess.TimeoutExpired:
        p.kill()
        p.wait(timeout=5)

print("--- Group 1: Lazy Header Growth (1K->2K->4K->8K), Fragmented Recv & 431/413 ---")
p, port = start_server(workers=1, env_extra={"PROTEUS_GC_PROFILE": "low-rss"})
try:
    with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
        s.settimeout(5)
        # 1a: small request (< 1 KiB)
        s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n")
        h, b = recv_resp(s)
        check("200 OK" in h and b == b"OK\n", "small GET /health (<1KiB)", f"{h!r} {b!r}")

        # 1b: ~1.5 KiB header (forces 1024 -> 2048 growth)
        big1 = b"X-Pad: " + (b"a" * 1500) + b"\r\n"
        s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n" + big1 + b"Connection: keep-alive\r\n\r\n")
        h, b = recv_resp(s)
        check("200 OK" in h and b == b"OK\n", "1.5KiB header GET /health", f"{h!r} {b!r}")

        # 1c: ~5.5 KiB header (forces -> 8448 growth)
        big2 = b"X-Pad2: " + (b"b" * 5500) + b"\r\n"
        s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n" + big2 + b"Connection: keep-alive\r\n\r\n")
        h, b = recv_resp(s)
        check("200 OK" in h and b == b"OK\n", "5.5KiB header GET /health", f"{h!r} {b!r}")

        # 1d: follow-up small request on same KA connection (no leakage)
        s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n")
        h, b = recv_resp(s)
        check("200 OK" in h and b == b"OK\n", "post-shrink small GET /health", f"{h!r} {b!r}")

    # 1e: fragmented header across multiple small TCP writes
    with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
        s.settimeout(5)
        for chunk in [b"GET /hea", b"lth HTTP/1.1\r\n", b"Host: local", b"host\r\nConnection: close\r\n\r\n"]:
            s.sendall(chunk)
            time.sleep(0.01)
        h, b = recv_resp(s)
        check("200 OK" in h and b == b"OK\n", "fragmented header GET /health", f"{h!r} {b!r}")

    # 1f: oversized header (> 8192 B) -> 431
    with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
        s.settimeout(5)
        huge_hdr = b"X-Huge: " + (b"z" * 9000) + b"\r\n"
        s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n" + huge_hdr + b"\r\n")
        h, _ = recv_resp(s)
        check("431" in h, "oversized header returns 431 (CWE-400)", repr(h))

    # 1g: oversized Content-Length (> 65536 B) -> 413
    with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
        s.settimeout(5)
        s.sendall(b"POST /echo HTTP/1.1\r\nHost: localhost\r\nContent-Length: 100000\r\n\r\n")
        h, _ = recv_resp(s)
        check("413" in h, "oversized body returns 413 (CWE-400)", repr(h))
finally:
    stop_server(p)

print("--- Group 2: Env-Var Tuning Safe Clamping (CWE-190 / CWE-400) ---")
for label, env_extra in [
    ("PROTEUS_NURSERY_KB=512", {"PROTEUS_NURSERY_KB": "512"}),
    ("PROTEUS_NURSERY_KB=1 (clamped min)", {"PROTEUS_NURSERY_KB": "1"}),
    ("PROTEUS_NURSERY_KB=999999999 (clamped max)", {"PROTEUS_NURSERY_KB": "999999999"}),
    ("PROTEUS_NURSERY_KB=abc (ignored)", {"PROTEUS_NURSERY_KB": "abc"}),
    ("PROTEUS_NURSERY_KB=512xyz (ignored)", {"PROTEUS_NURSERY_KB": "512xyz"}),
    ("PROTEUS_MATURE_MB=8", {"PROTEUS_MATURE_MB": "8"}),
    ("PROTEUS_MATURE_MB=-5 (ignored)", {"PROTEUS_MATURE_MB": "-5"}),
    ("PROTEUS_MATURE_MB=99999 (clamped max)", {"PROTEUS_MATURE_MB": "99999"}),
    ("low-rss + GC_STATS", {"PROTEUS_GC_PROFILE": "low-rss", "PROTEUS_GC_STATS": "1"}),
]:
    p, port = start_server(workers=1, env_extra=env_extra)
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=5) as s:
            s.settimeout(5)
            s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
            h, b = recv_resp(s)
            check("200 OK" in h and b == b"OK\n", f"env {label}", f"{h!r} {b!r}")
    finally:
        stop_server(p)

print("--- Group 3: M2 w=4, c=1000 Keep-Alive Peak RSS Comparison ---")
def bench_m2(label, env_extra, n_conns=1000, rounds=15):
    p, port = start_server(workers=4, env_extra=env_extra)
    try:
        time.sleep(0.2)
        workers = child_pids(p.pid)
        socks = []
        errs = 0
        for _ in range(n_conns):
            try:
                s = socket.create_connection(("127.0.0.1", port), timeout=5)
                s.settimeout(5)
                socks.append(s)
            except OSError:
                errs += 1
        req = b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n"
        for _ in range(rounds):
            for s in socks:
                try:
                    s.sendall(req)
                except OSError:
                    errs += 1
            for s in socks:
                try:
                    h, b = recv_resp(s)
                    if "200 OK" not in h or b != b"OK\n":
                        errs += 1
                except OSError:
                    errs += 1
        per_w = [proc_rss_kib(pid) for pid in workers]
        total_kib = proc_rss_kib(p.pid) + sum(per_w)
        print(f"  [RSS] {label:10s}: workers={len(workers)} conns={len(socks)} reqs={len(socks)*rounds} errs={errs} master={proc_rss_kib(p.pid)}KiB per_w={per_w} total={total_kib/1024:.2f}MiB")
        for s in socks:
            s.close()
        return total_kib, errs
    finally:
        stop_server(p)

rss_server, err_server = bench_m2("server", {"PROTEUS_GC_PROFILE": "server"})
rss_default, err_default = bench_m2("default", {})
rss_low, err_low = bench_m2("low-rss", {"PROTEUS_GC_PROFILE": "low-rss"})

check(err_server == 0, "server w=4 c=1000 zero errors", f"errs={err_server}")
check(err_default == 0, "default w=4 c=1000 zero errors", f"errs={err_default}")
check(err_low == 0, "low-rss w=4 c=1000 zero errors", f"errs={err_low}")
check(rss_low < rss_server, f"low-rss RSS < server RSS ({rss_low/1024:.2f} MiB < {rss_server/1024:.2f} MiB)",
      f"low={rss_low} server={rss_server}")

print("--- Group 4: Sustaining Allocating /json Load (w=4, c=1000) ---")
def bench_m2_json(label, env_extra, n_conns=1000, rounds=30):
    p, port = start_server(workers=4, env_extra=env_extra)
    try:
        time.sleep(0.2)
        workers = child_pids(p.pid)
        socks = []
        errs = 0
        for _ in range(n_conns):
            try:
                s = socket.create_connection(("127.0.0.1", port), timeout=5)
                s.settimeout(5)
                socks.append(s)
            except OSError:
                errs += 1
        req = b"GET /json HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n"
        for _ in range(rounds):
            for s in socks:
                try:
                    s.sendall(req)
                except OSError:
                    errs += 1
            for s in socks:
                try:
                    h, b = recv_resp(s)
                    if "200 OK" not in h or b'"status"' not in b:
                        errs += 1
                except OSError:
                    errs += 1
        per_w = [proc_rss_kib(pid) for pid in workers]
        total_kib = proc_rss_kib(p.pid) + sum(per_w)
        print(f"  [RSS-JSON] {label:10s}: workers={len(workers)} conns={len(socks)} reqs={len(socks)*rounds} errs={errs} master={proc_rss_kib(p.pid)}KiB per_w={per_w} total={total_kib/1024:.2f}MiB")
        for s in socks:
            s.close()
        return total_kib, errs
    finally:
        stop_server(p)

j_srv, j_err_srv = bench_m2_json("server", {"PROTEUS_GC_PROFILE": "server"})
j_low, j_err_low = bench_m2_json("low-rss", {"PROTEUS_GC_PROFILE": "low-rss"})
check(j_err_srv == 0 and j_err_low == 0, "allocating /json w=4 c=1000 zero errors",
      f"srv={j_err_srv} low={j_err_low}")
check(j_low < j_srv, f"allocating /json low-rss < server ({j_low/1024:.2f} MiB < {j_srv/1024:.2f} MiB)",
      f"low={j_low} srv={j_srv}")

print(f"PASS: test_http_low_rss_footprint ({passed}/{total} assertions)")
PY

echo "=== Group 5: PROTEUS_GC_PROFILE Exact Selection Regression Guard ==="
cat > "$TMP_DIR/gc_prof_check.scm" << 'EOF'
(display (list (gc-current-profile) (gc-nursery-size)))
(newline)
EOF
cat "$ROOT_DIR/lib/core/stdlib_macros.scm" "$TMP_DIR/gc_prof_check.scm" > "$TMP_DIR/gc_prof_in.scm"
"$PROTEUS_BOOT" --target=elf -o "$TMP_DIR/gc_prof_bin" "$TMP_DIR/gc_prof_in.scm"

check_prof() {
    local label="$1"
    local val="$2"
    local expected="$3"
    local got
    if [ -z "$val" ]; then
        got="$(env -u PROTEUS_GC_PROFILE "$TMP_DIR/gc_prof_bin")"
    else
        got="$(env PROTEUS_GC_PROFILE="$val" "$TMP_DIR/gc_prof_bin")"
    fi
    if [ "$got" = "$expected" ]; then
        echo "  [PASS] $label -> $got"
    else
        echo "  [FAIL] $label: expected '$expected', got '$got'" >&2
        exit 1
    fi
}
check_prof "default profile" "" "(standard 4194304)"
check_prof "PROTEUS_GC_PROFILE=standard" "standard" "(standard 4194304)"
check_prof "PROTEUS_GC_PROFILE=server" "server" "(server 16777216)"
check_prof "PROTEUS_GC_PROFILE=low-rss" "low-rss" "(low-rss 524288)"
check_prof "PROTEUS_GC_PROFILE=compiler" "compiler" "(compiler 2147483648)"
echo "PASS: Group 5 GC profile selection verified (5/5)"
