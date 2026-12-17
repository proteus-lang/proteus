#!/usr/bin/env python3
"""E2E Regression Test for SO_REUSEPORT Multi-Worker Parallelism (#1131).

Verifies across all 5 Proteus execution engines (proteus, proteus-vm,
proteus-cng, proteus --mode=tiered, AOT ELF):
  1. Single LISTENING <port> line on ephemeral port 0 with --workers 4.
  2. Kernel SO_REUSEPORT distributes concurrent Keep-Alive connections across
     multiple distinct worker PIDs with errors=0 and unique per-worker PRNGs.
  3. Bounded worker FD count (anchor socket, pipe ends, and master signalfd
     are closed in workers).
  4. SIGTERM and SIGINT sent strictly to master PID yield rc=0 with 0 orphans.
  5. SIGKILL to master PID triggers PR_SET_PDEATHSIG leaving 0 orphan workers.
  6. Invalid --workers arguments fail-closed with non-zero exit status.
"""

from __future__ import annotations

import json
import os
import signal
import socket
import subprocess
import sys
import threading
import time


ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCM = os.path.join(ROOT, "examples", "http", "concurrent_http_server.scm")
AOT_BIN = os.path.join(ROOT, "build", "concurrent_http_server_aot")

RUNNERS = [
    ("proteus", ["./bin/proteus", "--fuel", "unlimited", SCM]),
    ("proteus-vm", ["./bin/proteus-vm", "--fuel", "unlimited", SCM]),
    ("proteus-cng", ["./bin/proteus-cng", "--fuel", "unlimited", SCM]),
    ("proteus --mode=tiered", ["./bin/proteus", "--mode=tiered", "--fuel", "unlimited", SCM]),
    ("AOT ELF", [AOT_BIN]),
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


def wait_listening(proc: subprocess.Popen, timeout_s: float = 30.0) -> int:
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


def list_child_pids(ppid: int) -> list[int]:
    children: list[int] = []
    for name in os.listdir("/proc"):
        if not name.isdigit():
            continue
        p = int(name)
        try:
            with open(f"/proc/{p}/status", "r", encoding="utf-8") as fh:
                for line in fh:
                    if line.startswith("PPid:"):
                        if int(line.split()[1]) == ppid:
                            children.append(p)
                        break
        except OSError:
            pass
    return sorted(children)


def wait_all_pids_gone(pids: list[int], timeout_s: float = 5.0) -> None:
    deadline = time.perf_counter() + timeout_s
    remaining = set(pids)
    while remaining and time.perf_counter() < deadline:
        alive = set()
        for p in remaining:
            try:
                with open(f"/proc/{p}/status", "r", encoding="utf-8") as fh:
                    txt = fh.read()
                if "State:\tZ" not in txt:
                    alive.add(p)
            except OSError:
                pass
        remaining = alive
        if remaining:
            time.sleep(0.05)
    assert not remaining, f"orphan worker PIDs remained alive: {sorted(remaining)}"


def run_signal_and_distribution_suite(label: str, cmd_prefix: list[str]) -> None:
    workers = 4
    cmd = cmd_prefix + ["0", "--workers", str(workers)]
    proc = subprocess.Popen(
        cmd,
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
    )
    worker_pids: list[int] = []
    try:
        port = wait_listening(proc)
        worker_pids = list_child_pids(proc.pid)
        assert len(worker_pids) == workers, f"{label}: expected {workers} workers, got {worker_pids}"

        # Check bounded FDs in each worker (no leaked anchor srv0 / pipe / master signalfd)
        for wp in worker_pids:
            fd_count = len(os.listdir(f"/proc/{wp}/fd"))
            assert fd_count <= 16, f"{label}: worker {wp} leaked FDs (count={fd_count})"

        # 32 concurrent clients querying /health, /api/info, and POST /echo
        num_clients = 32
        errors: list[str] = []
        seen_pids: set[int] = set()
        nonces_by_pid: dict[int, set[int]] = {}
        lock = threading.Lock()
        barrier = threading.Barrier(num_clients)

        def worker_req(idx: int) -> None:
            try:
                with socket.create_connection(("127.0.0.1", port), timeout=10.0) as s:
                    s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                    barrier.wait(timeout=10.0)

                    s.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n")
                    h1, b1 = recv_http_response(s)
                    if "HTTP/1.1 200 OK" not in h1 or b1 != b"OK\n":
                        raise AssertionError(f"/health mismatch: {h1!r} {b1!r}")

                    s.sendall(b"GET /api/info HTTP/1.1\r\nHost: localhost\r\nConnection: keep-alive\r\n\r\n")
                    h2, b2 = recv_http_response(s)
                    info = json.loads(b2.decode("utf-8"))
                    if info.get("server") != "proteus-m2":
                        raise AssertionError(f"/api/info mismatch: {info!r}")
                    wpid = int(info["worker_pid"])
                    nonce = int(info["nonce"])

                    payload = f"mw-{idx:03d}".encode("ascii")
                    req3 = (
                        f"POST /echo HTTP/1.1\r\nHost: localhost\r\n"
                        f"Content-Length: {len(payload)}\r\nConnection: close\r\n\r\n"
                    ).encode("ascii") + payload
                    s.sendall(req3)
                    h3, b3 = recv_http_response(s)
                    if "HTTP/1.1 200 OK" not in h3 or b3 != payload:
                        raise AssertionError(f"/echo mismatch: {h3!r} {b3!r}")

                    with lock:
                        seen_pids.add(wpid)
                        nonces_by_pid.setdefault(wpid, set()).add(nonce)
            except Exception as exc:
                with lock:
                    errors.append(f"client {idx}: {exc}")

        threads = [threading.Thread(target=worker_req, args=(i,)) for i in range(num_clients)]
        for t in threads:
            t.start()
        for t in threads:
            t.join(timeout=30.0)

        assert not errors, f"{label}: request errors: {errors[:5]}"
        assert seen_pids.issubset(set(worker_pids)), f"{label}: unexpected PIDs {seen_pids} vs {worker_pids}"
        assert len(seen_pids) >= 2, f"{label}: SO_REUSEPORT did not spread connections: {seen_pids}"
        all_nonces = set().union(*nonces_by_pid.values())
        assert len(all_nonces) >= 2, f"{label}: worker PRNG nonces collided: {nonces_by_pid}"

        # Send SIGTERM strictly to master PID -> must exit rc=0 and leave 0 orphans
        os.kill(proc.pid, signal.SIGTERM)
        rc = proc.wait(timeout=10.0)
        assert rc == 0, f"{label}: SIGTERM master exited rc={rc}"
        assert proc.stdout is not None
        extra_lines = [ln.strip() for ln in proc.stdout.read().splitlines() if ln.strip()]
        assert not extra_lines, f"{label}: unexpected extra stdout lines after LISTENING: {extra_lines}"
        wait_all_pids_gone(worker_pids)
        print(
            f"  [PASS] {label}: 4 workers ({len(seen_pids)} hit across 32 conns), "
            f"unique PRNG nonces={len(all_nonces)}, clean SIGTERM exit",
            flush=True,
        )
    finally:
        for p in worker_pids:
            try:
                os.kill(p, signal.SIGKILL)
            except OSError:
                pass
        if proc.poll() is None:
            proc.kill()
            proc.wait(timeout=2.0)


def run_sigint_and_sigkill_pdeathsig_tests(label: str, cmd_prefix: list[str]) -> None:
    # 1. SIGINT graceful shutdown
    p_int = subprocess.Popen(
        cmd_prefix + ["0", "--workers=2"],
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
    )
    pids_int: list[int] = []
    try:
        wait_listening(p_int)
        pids_int = list_child_pids(p_int.pid)
        assert len(pids_int) == 2, f"{label}: SIGINT expected 2 workers, got {pids_int}"
        os.kill(p_int.pid, signal.SIGINT)
        rc = p_int.wait(timeout=10.0)
        assert rc == 0, f"{label}: SIGINT master exited rc={rc}"
        wait_all_pids_gone(pids_int)
    finally:
        for p in pids_int:
            try:
                os.kill(p, signal.SIGKILL)
            except OSError:
                pass
        if p_int.poll() is None:
            p_int.kill()
            p_int.wait(timeout=2.0)

    # 2. Master SIGKILL -> PR_SET_PDEATHSIG kills workers with 0 orphans
    p_kill = subprocess.Popen(
        cmd_prefix + ["0", "--workers=2"],
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
    )
    pids_kill: list[int] = []
    try:
        wait_listening(p_kill)
        pids_kill = list_child_pids(p_kill.pid)
        assert len(pids_kill) == 2, f"{label}: SIGKILL expected 2 workers, got {pids_kill}"
        os.kill(p_kill.pid, signal.SIGKILL)
        p_kill.wait(timeout=5.0)
        wait_all_pids_gone(pids_kill, timeout_s=5.0)
        print(f"  [PASS] {label}: SIGINT rc=0 + SIGKILL PR_SET_PDEATHSIG 0 orphans", flush=True)
    finally:
        for p in pids_kill:
            try:
                os.kill(p, signal.SIGKILL)
            except OSError:
                pass
        if p_kill.poll() is None:
            p_kill.kill()
            p_kill.wait(timeout=2.0)


def run_fail_closed_cli_tests() -> None:
    bad_args_list = [
        ["--workers", "0"],
        ["--workers", "-2"],
        ["--workers", "65"],
        ["--workers", "abc"],
        ["--workers"],
        ["0", "--unknown-flag"],
    ]
    for extra in bad_args_list:
        res = subprocess.run(
            [AOT_BIN] + extra,
            cwd=ROOT,
            capture_output=True,
            text=True,
            timeout=5.0,
        )
        assert res.returncode != 0, f"fail-closed CLI unexpectedly succeeded for {extra}"
    print("  [PASS] fail-closed CLI validation rejected all invalid --workers / flag inputs", flush=True)


def main() -> int:
    print("=== Running M2 Multi-Worker SO_REUSEPORT HTTP Server E2E Suite (#1131) ===", flush=True)
    for label, cmd in RUNNERS:
        run_signal_and_distribution_suite(label, cmd)
        run_sigint_and_sigkill_pdeathsig_tests(label, cmd)
    run_fail_closed_cli_tests()
    print("PASS: test_m2_multiworker_http (5 modes + signals + PR_SET_PDEATHSIG + fail-closed)", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
