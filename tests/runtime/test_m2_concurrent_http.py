#!/usr/bin/env python3
"""E2E Regression Test for DSN-38 M2 Concurrent HTTP/1.1 Server (#1127).
Verifies non-blocking SRFI 106 sockets + SRFI 18 M:1 green threads + epoll
automatic fiber parking across AOT ELF, proteus-vm, proteus-cng, and
proteus --mode=tiered.
"""

from __future__ import annotations

import json
import os
import socket
import subprocess
import sys
import threading
import time


ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCM = os.path.join(ROOT, "examples", "http", "concurrent_http_server.scm")
AOT_BIN = os.path.join(ROOT, "build", "concurrent_http_server_aot")

RUNNERS = [
    ("AOT ELF", [AOT_BIN]),
    ("proteus-vm", ["./bin/proteus-vm", "--fuel", "unlimited", SCM]),
    ("proteus-cng", ["./bin/proteus-cng", "--fuel", "unlimited", SCM]),
    ("proteus --mode=tiered", ["./bin/proteus", "--mode=tiered", "--fuel", "unlimited", SCM]),
]


def recv_http_response(sock: socket.socket) -> tuple[str, bytes]:
    buf = b""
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
    return head, rest[:clen]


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


def run_one(label: str, cmd_prefix: list[str]) -> None:
    wave1_clients = 64
    wave2_clients = 32
    total_conns = wave1_clients + wave2_clients + 1  # 1 slow/idle + 64 wave1 + 32 wave2 (FD reuse)
    cmd = cmd_prefix + ["0", str(total_conns)]
    proc = subprocess.Popen(
        cmd,
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
    )
    slow_sock = None
    try:
        port = wait_listening(proc)

        # Open 1 deliberately slow/partial client BEFORE launching concurrent waves
        slow_sock = socket.create_connection(("127.0.0.1", port), timeout=10.0)
        slow_sock.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n")

        def run_wave(num_clients: int, wave_tag: str, ka_rounds: int) -> None:
            errors: list[str] = []
            err_lock = threading.Lock()
            barrier = threading.Barrier(num_clients)

            def client_worker(idx: int) -> None:
                try:
                    with socket.create_connection(("127.0.0.1", port), timeout=10.0) as s:
                        s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                        barrier.wait(timeout=10.0)

                        # 1) Repeated GET /health over the same Keep-Alive socket (persistent epoll)
                        for r in range(ka_rounds):
                            s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n")
                            h1, b1 = recv_http_response(s)
                            if "HTTP/1.1 200 OK" not in h1 or b1 != b"OK\n":
                                raise AssertionError(f"{wave_tag} client {idx} round {r} /health mismatch: {h1!r} {b1!r}")

                        # 2) GET /api/info
                        s.sendall(b"GET /api/info HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n")
                        h2, b2 = recv_http_response(s)
                        info = json.loads(b2.decode("utf-8"))
                        if "HTTP/1.1 200 OK" not in h2 or info.get("server") != "proteus-m2":
                            raise AssertionError(f"{wave_tag} client {idx} /api/info mismatch: {h2!r} {info!r}")

                        # 3) POST /echo + close
                        payload = f"echo-m2-{wave_tag}-{idx:03d}".encode("ascii")
                        req3 = (
                            f"POST /echo HTTP/1.1\r\nHost: localhost\r\n"
                            f"Content-Length: {len(payload)}\r\nConnection: close\r\n\r\n"
                        ).encode("ascii") + payload
                        s.sendall(req3)
                        h3, b3 = recv_http_response(s)
                        if "HTTP/1.1 200 OK" not in h3 or b3 != payload:
                            raise AssertionError(f"{wave_tag} client {idx} /echo mismatch: {h3!r} {b3!r}")
                except Exception as exc:
                    with err_lock:
                        errors.append(f"{wave_tag} worker {idx}: {exc}")

            threads = [threading.Thread(target=client_worker, args=(i,)) for i in range(num_clients)]
            for t in threads:
                t.start()
            for t in threads:
                t.join(timeout=30.0)

            assert not errors, f"{label} ({wave_tag}): concurrent errors: {errors[:5]}"

        # Wave 1: 64 concurrent keep-alive connections (10 /health + /api/info + /echo each)
        run_wave(wave1_clients, "w1", ka_rounds=10)
        # Wave 2: 32 fresh connections reusing closed FD numbers
        run_wave(wave2_clients, "w2", ka_rounds=5)

        # Verify slow_sock finishes cleanly AFTER all concurrent waves completed
        slow_sock.sendall(b"Connection: close\r\n\r\n")
        hs, bs = recv_http_response(slow_sock)
        assert "HTTP/1.1 200 OK" in hs and bs == b"OK\n", f"{label}: slow client failed: {hs!r} {bs!r}"
        slow_sock.close()
        slow_sock = None

        rc = proc.wait(timeout=10.0)
        assert rc == 0, f"{label}: server exit rc={rc}"
        print(f"  [PASS] {label} (1 slow + 64x12 + 32x7 keep-alive across FD reuse -> 0 errors, clean exit)", flush=True)
    finally:
        if slow_sock is not None:
            try:
                slow_sock.close()
            except OSError:
                pass
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=2.0)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=2.0)


def main() -> int:
    print("=== Running M2 Concurrent HTTP/1.1 Server E2E Suite (#1127) ===", flush=True)
    for label, cmd in RUNNERS:
        run_one(label, cmd)
    print("PASS: test_m2_concurrent_http", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
