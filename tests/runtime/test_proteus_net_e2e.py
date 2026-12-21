#!/usr/bin/env python3
"""E2E Regression Suite for (proteus net tcp) and (proteus net http) (#1133).

Verifies all 3 refactored network examples across all 5 execution modes:
  1. bin/proteus (default JIT)
  2. bin/proteus-vm
  3. bin/proteus-cng
  4. bin/proteus --mode=tiered
  5. AOT standalone ELF compiled with build/proteus-modular --target=elf
"""

from __future__ import annotations

import json
import os
import re
import signal
import socket
import subprocess
import sys
import time


ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ECHO_SCM = os.path.join(ROOT, "examples", "tcp", "minimal_echo_server.scm")
HTTP_M1_SCM = os.path.join(ROOT, "examples", "http", "minimal_http_server.scm")
HTTP_M2_SCM = os.path.join(ROOT, "examples", "http", "concurrent_http_server.scm")

ECHO_AOT = os.path.join(ROOT, "build", "minimal_echo_server_1133_aot")
HTTP_M1_AOT = os.path.join(ROOT, "build", "minimal_http_server_1133_aot")
HTTP_M2_AOT = os.path.join(ROOT, "build", "concurrent_http_server_1133_aot")

DATE_RE = re.compile(r"Date: [A-Z][a-z]{2}, [0-9]{2} [A-Z][a-z]{2} 20[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} GMT")


def make_runners(scm: str, aot_bin: str) -> list[tuple[str, list[str]]]:
    return [
        ("proteus", ["./bin/proteus", "--fuel", "unlimited", scm]),
        ("proteus-vm", ["./bin/proteus-vm", "--fuel", "unlimited", scm]),
        ("proteus-cng", ["./bin/proteus-cng", "--fuel", "unlimited", scm]),
        ("proteus --mode=tiered", ["./bin/proteus", "--mode=tiered", "--fuel", "unlimited", scm]),
        ("AOT ELF", [aot_bin]),
    ]


def wait_listening(proc: subprocess.Popen, timeout_s: float = 20.0) -> int:
    assert proc.stdout is not None
    deadline = time.perf_counter() + timeout_s
    while time.perf_counter() < deadline:
        line = proc.stdout.readline()
        if not line:
            if proc.poll() is not None:
                err = proc.stderr.read() if proc.stderr else ""
                raise RuntimeError(f"server exited early rc={proc.returncode}: {err}")
            time.sleep(0.02)
            continue
        if line.startswith("LISTENING "):
            return int(line.split()[1])
    raise TimeoutError("timed out waiting for LISTENING <port>")


def recv_http_response(sock: socket.socket) -> tuple[str, bytes, bytes]:
    buf = b""
    return recv_http_response_from_buf(sock, buf)


def recv_http_response_from_buf(sock: socket.socket, initial: bytes) -> tuple[str, bytes, bytes]:
    buf = initial
    while b"\r\n\r\n" not in buf:
        chunk = sock.recv(4096)
        if not chunk:
            raise RuntimeError(f"unexpected EOF while reading headers: {buf!r}")
        buf += chunk
    idx = buf.index(b"\r\n\r\n")
    head = buf[:idx].decode("ascii", errors="replace")
    rest = buf[idx + 4 :]
    clen = 0
    for line in head.split("\r\n")[1:]:
        if line.lower().startswith("content-length:"):
            clen = int(line.split(":", 1)[1].strip())
    while len(rest) < clen:
        chunk = sock.recv(4096)
        if not chunk:
            raise RuntimeError(f"unexpected EOF while reading body ({len(rest)}/{clen})")
        rest += chunk
    return head, rest[:clen], rest[clen:]


def start_server(cmd: list[str], max_conns: int) -> tuple[subprocess.Popen, int]:
    proc = subprocess.Popen(
        cmd + ["0", str(max_conns)],
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
    )
    port = wait_listening(proc)
    return proc, port


def cleanup_proc(proc: subprocess.Popen) -> None:
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=2.0)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait(timeout=2.0)


def test_echo_server(label: str, cmd: list[str]) -> None:
    proc, port = start_server(cmd, max_conns=2)
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as s:
            s.sendall(b"PING-1\n")
            assert s.recv(64) == b"PING-1\n"
            s.sendall(b"KEEPALIVE-2\n")
            assert s.recv(64) == b"KEEPALIVE-2\n"
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as s2:
            s2.sendall(b"DISCONNECT-TEST")
            assert s2.recv(64) == b"DISCONNECT-TEST"
        rc = proc.wait(timeout=10.0)
        assert rc == 0, f"echo {label} exited rc={rc}"
        print(f"  [PASS] echo ({label})", flush=True)
    finally:
        cleanup_proc(proc)


def test_http_server(label: str, cmd: list[str], concurrent: bool) -> None:
    # 5 connections:
    # 1: sequential Keep-Alive + unread POST /unknown body drain -> GET /health
    # 2: pipelined POST /unknown (unread body) + GET /health in one sendall
    # 3: >8192B header -> 431
    # 4: >65536B Content-Length -> 413
    # 5: malformed request -> 400
    proc, port = start_server(cmd, max_conns=5)
    try:
        # 1. Keep-Alive + unread body drain + routing
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as s:
            s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)

            s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n\r\n")
            h, b, rem = recv_http_response(s)
            assert "HTTP/1.1 200 OK" in h and DATE_RE.search(h) and b == b"OK\n", (h, b)

            s.sendall(b"GET / HTTP/1.1\r\nHost: localhost\r\n\r\n")
            h, b, rem = recv_http_response_from_buf(s, rem)
            expected_root = (
                b"Hello from Proteus Concurrent HTTP/1.1 Server!\n"
                if concurrent
                else b"Hello from Proteus HTTP/1.1 Server!\n"
            )
            assert "HTTP/1.1 200 OK" in h and b == expected_root, (h, b)

            s.sendall(b"GET /json HTTP/1.1\r\nHost: localhost\r\n\r\n")
            h, b, rem = recv_http_response_from_buf(s, rem)
            j = json.loads(b.decode("utf-8"))
            assert j["status"] == "ok" and isinstance(j["nonce"], int), j
            if concurrent:
                assert j["server"] == "proteus-m2" and j["active_conns"] >= 1, j
            else:
                assert j["server"] == "proteus-m1", j

            if concurrent:
                s.sendall(b"GET /api/info HTTP/1.1\r\nHost: localhost\r\n\r\n")
                h, b, rem = recv_http_response_from_buf(s, rem)
                info = json.loads(b.decode("utf-8"))
                assert info["server"] == "proteus-m2" and info["active_conns"] >= 1, info

                payload = b"echo-payload-1133"
                req_echo = (
                    f"POST /echo HTTP/1.1\r\nHost: localhost\r\nContent-Length: {len(payload)}\r\n\r\n".encode("ascii")
                    + payload
                )
                s.sendall(req_echo)
                h, b, rem = recv_http_response_from_buf(s, rem)
                assert "HTTP/1.1 200 OK" in h and b == payload, (h, b)

            # Unread body on 404 must be drained before next request
            s.sendall(b"POST /unknown HTTP/1.1\r\nHost: localhost\r\nContent-Length: 11\r\n\r\nunread-body")
            h, b, rem = recv_http_response_from_buf(s, rem)
            assert "HTTP/1.1 404 Not Found" in h and b == b"Not Found\n", (h, b)

            s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
            h, b, rem = recv_http_response_from_buf(s, rem)
            assert "HTTP/1.1 200 OK" in h and b == b"OK\n", (h, b)

        # 2. Pipelined unread POST body + trailing GET /health in a single packet
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as s2:
            s2.sendall(
                b"POST /missing-pipe HTTP/1.1\r\nHost: localhost\r\nContent-Length: 13\r\n\r\npipeline-body"
                b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"
            )
            h1, b1, rem = recv_http_response(s2)
            assert "HTTP/1.1 404 Not Found" in h1 and b1 == b"Not Found\n", (h1, b1)
            h2, b2, _ = recv_http_response_from_buf(s2, rem)
            assert "HTTP/1.1 200 OK" in h2 and b2 == b"OK\n", (h2, b2)

        # 3. >8192B header -> 431
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as s3:
            s3.sendall(b"GET / HTTP/1.1\r\nX-Pad: " + b"A" * 8500 + b"\r\n\r\n")
            h3, _, _ = recv_http_response(s3)
            assert "431 Request Header Fields Too Large" in h3, h3

        # 4. >65536B Content-Length -> 413
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as s4:
            s4.sendall(b"POST /echo HTTP/1.1\r\nHost: localhost\r\nContent-Length: 70000\r\n\r\n")
            h4, _, _ = recv_http_response(s4)
            assert "413 Content Too Large" in h4, h4

        # 5. Malformed request line -> 400
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as s5:
            s5.sendall(b"BADREQUEST\r\n\r\n")
            h5, _, _ = recv_http_response(s5)
            assert "400 Bad Request" in h5, h5

        rc = proc.wait(timeout=10.0)
        assert rc == 0, f"http {label} exited rc={rc}"
        kind = "concurrent_http_server" if concurrent else "minimal_http_server"
        print(f"  [PASS] {kind} ({label})", flush=True)
    finally:
        cleanup_proc(proc)


def test_resilience_e2e(label: str, cmd: list[str]) -> None:
    # 1. Chunked POST /echo + CWE-444 CL+TE smuggling rejection
    proc, port = start_server(cmd, max_conns=2)
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as s:
            s.sendall(
                b"POST /echo HTTP/1.1\r\nHost: localhost\r\n"
                b"Transfer-Encoding: chunked\r\n\r\n"
                b"5\r\nCHUN-\r\n4\r\nKED!\r\n0\r\n\r\n"
            )
            h, b, _ = recv_http_response(s)
            assert "HTTP/1.1 200 OK" in h and b == b"CHUN-KED!", (h, b)
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as s2:
            s2.sendall(
                b"POST /echo HTTP/1.1\r\nHost: localhost\r\n"
                b"Content-Length: 4\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n"
            )
            h2, _, _ = recv_http_response(s2)
            assert "400 Bad Request" in h2, h2
        rc = proc.wait(timeout=10.0)
        assert rc == 0, f"chunked/smuggling {label} exited rc={rc}"
    finally:
        cleanup_proc(proc)

    # 2. SIGINT graceful drain on persistent server (single-worker Data Plane)
    proc_sig = subprocess.Popen(
        cmd + ["0"],
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
    )
    try:
        sig_port = wait_listening(proc_sig)
        with socket.create_connection(("127.0.0.1", sig_port), timeout=5.0) as s:
            s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n\r\n")
            h, b, _ = recv_http_response(s)
            assert "HTTP/1.1 200 OK" in h and b == b"OK\n", (h, b)
            proc_sig.send_signal(signal.SIGINT)
            time.sleep(0.15)
            # In-flight Keep-Alive request should complete cleanly
            s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
            h2, b2, _ = recv_http_response(s)
            assert "HTTP/1.1 200 OK" in h2 and b2 == b"OK\n", (h2, b2)
        rc = proc_sig.wait(timeout=10.0)
        assert rc == 0, f"SIGINT drain {label} exited rc={rc}"
        print(f"  [PASS] resilience/chunked/CWE-444/SIGINT ({label})", flush=True)
    finally:
        cleanup_proc(proc_sig)


def main() -> int:
    print("=== Running (proteus net tcp/http) 5-Mode E2E Suite (#1133 / #1145) ===", flush=True)
    for label, cmd in make_runners(ECHO_SCM, ECHO_AOT):
        test_echo_server(label, cmd)
    for label, cmd in make_runners(HTTP_M1_SCM, HTTP_M1_AOT):
        test_http_server(label, cmd, concurrent=False)
    for label, cmd in make_runners(HTTP_M2_SCM, HTTP_M2_AOT):
        test_http_server(label, cmd, concurrent=True)
        test_resilience_e2e(label, cmd)
    print("PASS: test_proteus_net_e2e (3 servers x 5 modes + resilience)", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
