#!/usr/bin/env python3
"""Benchmark orchestrator comparing DSN-38 Proteus TCP/HTTP examples against
Erlang, Go, Rust, and Python across single-connection (M1) and concurrent (M2)
loopback keep-alive workloads.
"""

from __future__ import annotations

import argparse
import json
import os
import platform
import resource
import signal
import statistics
import subprocess
import sys
import time
from dataclasses import dataclass
from typing import Dict, List, Optional


ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
NET_DIR = os.path.join(ROOT, "benchmarks", "network")
SERVERS_DIR = os.path.join(NET_DIR, "servers")
BUILD_DIR = os.path.join(ROOT, "build", "bench_net")
RESULTS_JSON = os.path.join(BUILD_DIR, "results.json")
RESULTS_MD = os.path.join(NET_DIR, "RESULTS.md")
M2_CONCURRENCIES = [64, 256, 1000]


@dataclass
class TargetSpec:
    name: str
    kind: str  # "proteus-aot" | "proteus-interp" | "external"
    cmd: List[str]


def ensure_nofile_limit(min_soft: int = 8192) -> None:
    try:
        soft, hard = resource.getrlimit(resource.RLIMIT_NOFILE)
        target = min(min_soft, hard) if hard != resource.RLIM_INFINITY else min_soft
        if soft < target:
            resource.setrlimit(resource.RLIMIT_NOFILE, (target, hard))
    except OSError:
        pass


def run_build(cmd: List[str], label: str) -> None:
    print(f"[BUILD] {label}: {' '.join(cmd)}", flush=True)
    subprocess.run(cmd, cwd=ROOT, check=True)


def build_artifacts() -> Dict[str, str]:
    os.makedirs(BUILD_DIR, exist_ok=True)
    bins = {
        "loadgen": os.path.join(BUILD_DIR, "loadgen"),
        "echo_go": os.path.join(BUILD_DIR, "echo_go"),
        "http_go": os.path.join(BUILD_DIR, "http_go"),
        "http_concurrent_go": os.path.join(BUILD_DIR, "http_concurrent_go"),
        "echo_rs": os.path.join(BUILD_DIR, "echo_rs"),
        "http_rs": os.path.join(BUILD_DIR, "http_rs"),
        "http_concurrent_rs": os.path.join(BUILD_DIR, "http_concurrent_rs"),
        "echo_aot": os.path.join(BUILD_DIR, "echo_proteus_aot"),
        "http_aot": os.path.join(BUILD_DIR, "http_proteus_aot"),
        "http_concurrent_aot": os.path.join(BUILD_DIR, "http_concurrent_proteus_aot"),
    }
    run_build(["go", "build", "-o", bins["loadgen"], os.path.join(NET_DIR, "loadgen.go")], "loadgen (Go)")
    run_build(["go", "build", "-o", bins["echo_go"], os.path.join(SERVERS_DIR, "echo_server.go")], "echo_server.go")
    run_build(["go", "build", "-o", bins["http_go"], os.path.join(SERVERS_DIR, "http_server.go")], "http_server.go")
    run_build(["go", "build", "-o", bins["http_concurrent_go"], os.path.join(SERVERS_DIR, "http_server_concurrent.go")], "http_server_concurrent.go")
    run_build(["rustc", "-O", "-o", bins["echo_rs"], os.path.join(SERVERS_DIR, "echo_server.rs")], "echo_server.rs")
    run_build(["rustc", "-O", "-o", bins["http_rs"], os.path.join(SERVERS_DIR, "http_server.rs")], "http_server.rs")
    run_build(["rustc", "-O", "-o", bins["http_concurrent_rs"], os.path.join(SERVERS_DIR, "http_server_concurrent.rs")], "http_server_concurrent.rs")
    run_build(["erlc", "-o", BUILD_DIR, os.path.join(SERVERS_DIR, "echo_server.erl")], "echo_server.erl")
    run_build(["erlc", "-o", BUILD_DIR, os.path.join(SERVERS_DIR, "http_server.erl")], "http_server.erl")
    run_build(["erlc", "-o", BUILD_DIR, os.path.join(SERVERS_DIR, "http_server_concurrent.erl")], "http_server_concurrent.erl")
    run_build(
        [
            os.path.join(ROOT, "build", "proteus-modular"),
            "--target=elf",
            "-o",
            bins["echo_aot"],
            os.path.join(ROOT, "examples", "tcp", "minimal_echo_server.scm"),
        ],
        "minimal_echo_server.scm (AOT ELF)",
    )
    run_build(
        [
            os.path.join(ROOT, "build", "proteus-modular"),
            "--target=elf",
            "-o",
            bins["http_aot"],
            os.path.join(ROOT, "examples", "http", "minimal_http_server.scm"),
        ],
        "minimal_http_server.scm (AOT ELF)",
    )
    run_build(
        [
            os.path.join(ROOT, "build", "proteus-modular"),
            "--target=elf",
            "-o",
            bins["http_concurrent_aot"],
            os.path.join(ROOT, "examples", "http", "concurrent_http_server.scm"),
        ],
        "concurrent_http_server.scm (AOT ELF)",
    )
    return bins


def read_process_tree_peak_rss_kib(root_pid: int) -> Optional[int]:
    parent_map: Dict[int, List[int]] = {}
    hwm_map: Dict[int, int] = {}
    try:
        for name in os.listdir("/proc"):
            if not name.isdigit():
                continue
            p = int(name)
            try:
                with open(f"/proc/{p}/status", "r", encoding="utf-8") as fh:
                    ppid = None
                    hwm = None
                    rss = None
                    for line in fh:
                        if line.startswith("PPid:"):
                            ppid = int(line.split()[1])
                        elif line.startswith("VmHWM:"):
                            hwm = int(line.split()[1])
                        elif line.startswith("VmRSS:"):
                            rss = int(line.split()[1])
                    if ppid is not None:
                        parent_map.setdefault(ppid, []).append(p)
                    val = hwm if hwm is not None else rss
                    if val is not None:
                        hwm_map[p] = val
            except OSError:
                pass
    except OSError:
        return None
    if root_pid not in hwm_map:
        return None
    total = 0
    stack = [root_pid]
    seen = set()
    while stack:
        cur = stack.pop()
        if cur in seen:
            continue
        seen.add(cur)
        total += hwm_map.get(cur, 0)
        stack.extend(parent_map.get(cur, []))
    return total if total > 0 else None


def wait_for_listening(proc: subprocess.Popen, timeout_s: float = 30.0) -> tuple[int, float]:
    t0 = time.perf_counter()
    assert proc.stdout is not None
    deadline = t0 + timeout_s
    while time.perf_counter() < deadline:
        line = proc.stdout.readline()
        if not line:
            if proc.poll() is not None:
                stderr = proc.stderr.read() if proc.stderr else ""
                raise RuntimeError(f"server exited early rc={proc.returncode}: {stderr.strip()}")
            time.sleep(0.01)
            continue
        s = line.strip()
        if s.startswith("LISTENING "):
            port = int(s.split()[1])
            startup_ms = (time.perf_counter() - t0) * 1000.0
            return port, startup_ms
    raise TimeoutError("timed out waiting for LISTENING <port>")


def terminate_proc(proc: subprocess.Popen) -> None:
    if proc.poll() is not None:
        return
    try:
        os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
    except OSError:
        try:
            proc.terminate()
        except OSError:
            pass
    try:
        proc.wait(timeout=2.0)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
        except OSError:
            try:
                proc.kill()
            except OSError:
                pass
        proc.wait(timeout=2.0)


def bench_target(
    loadgen_bin: str,
    mode: str,
    spec: TargetSpec,
    concurrency: int = 1,
    trials: int = 5,
    warmup_ms: int = 300,
    duration_ms: int = 1000,
) -> Dict:
    print(f"[BENCH] ({mode} c={concurrency}) {spec.name} ...", flush=True)
    env = dict(os.environ)
    env["ERL_CRASH_DUMP"] = "/dev/null"
    proc = subprocess.Popen(
        spec.cmd,
        cwd=ROOT,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
        start_new_session=True,
    )
    try:
        port, startup_ms = wait_for_listening(proc, timeout_s=30.0)
        trial_results = []
        for idx in range(trials):
            cur_warm = str(warmup_ms if idx == 0 else min(warmup_ms, 200 if concurrency > 1 else 0))
            lg_cmd = [
                loadgen_bin,
                "-mode",
                mode,
                "-addr",
                f"127.0.0.1:{port}",
                "-concurrency",
                str(concurrency),
                "-warmup-ms",
                cur_warm,
                "-duration-ms",
                str(duration_ms),
                "-payload-bytes",
                "64",
            ]
            res = subprocess.run(
                lg_cmd,
                cwd=ROOT,
                capture_output=True,
                text=True,
                timeout=60.0,
                check=True,
            )
            data = json.loads(res.stdout.strip().splitlines()[-1])
            trial_results.append(data)
        rss_kib = read_process_tree_peak_rss_kib(proc.pid)
        reqs = [t["req_per_sec"] for t in trial_results]
        p50s = [t["p50_us"] for t in trial_results]
        p95s = [t["p95_us"] for t in trial_results]
        p99s = [t["p99_us"] for t in trial_results]
        total_errors = sum(int(t.get("errors", 0)) for t in trial_results)
        status = "PASS" if total_errors == 0 else "FAIL"
        out = {
            "name": spec.name,
            "kind": spec.kind,
            "concurrency": concurrency,
            "status": status,
            "errors": total_errors,
            "startup_ms": round(startup_ms, 2),
            "peak_rss_kib": rss_kib,
            "trials": trial_results,
            "median_req_per_sec": round(statistics.median(reqs), 2),
            "median_p50_us": round(statistics.median(p50s), 2),
            "median_p95_us": round(statistics.median(p95s), 2),
            "median_p99_us": round(statistics.median(p99s), 2),
        }
        print(
            f"  [{status}] {spec.name} (c={concurrency}): {out['median_req_per_sec']:.1f} req/s | "
            f"p50={out['median_p50_us']:.1f}us p99={out['median_p99_us']:.1f}us | "
            f"errors={total_errors} startup={out['startup_ms']:.1f}ms rss={rss_kib} KiB",
            flush=True,
        )
        return out
    except Exception as exc:
        print(f"  [FAIL] {spec.name} (c={concurrency}): {exc}", flush=True)
        return {
            "name": spec.name,
            "kind": spec.kind,
            "concurrency": concurrency,
            "status": "FAIL",
            "errors": -1,
            "error": str(exc),
        }
    finally:
        terminate_proc(proc)


def make_targets(bins: Dict[str, str], proto: str) -> List[TargetSpec]:
    if proto == "tcp-echo":
        scm = os.path.join("examples", "tcp", "minimal_echo_server.scm")
        aot_bin = bins["echo_aot"]
        go_bin = bins["echo_go"]
        rs_bin = bins["echo_rs"]
        erl_mod = "echo_server"
        py_script = os.path.join("benchmarks", "network", "servers", "echo_server.py")
    else:
        scm = os.path.join("examples", "http", "minimal_http_server.scm")
        aot_bin = bins["http_aot"]
        go_bin = bins["http_go"]
        rs_bin = bins["http_rs"]
        erl_mod = "http_server"
        py_script = os.path.join("benchmarks", "network", "servers", "http_server.py")

    return [
        TargetSpec("Rust 1.75.0 (-O)", "external", [rs_bin, "0"]),
        TargetSpec("Go 1.22.2", "external", [go_bin, "0"]),
        TargetSpec("Proteus AOT ELF", "proteus-aot", [aot_bin, "0"]),
        TargetSpec("Erlang OTP 25", "external", ["erl", "-noshell", "-pa", BUILD_DIR, "-s", erl_mod, "main", "0"]),
        TargetSpec("Python 3.12.3", "external", [sys.executable, py_script, "0"]),
        TargetSpec("Proteus cng", "proteus-interp", [os.path.join(".", "bin", "proteus-cng"), "--fuel", "unlimited", scm, "0"]),
        TargetSpec("Proteus tiered", "proteus-interp", [os.path.join(".", "bin", "proteus"), "--mode=tiered", "--fuel", "unlimited", scm, "0"]),
        TargetSpec("Proteus vm", "proteus-interp", [os.path.join(".", "bin", "proteus-vm"), "--fuel", "unlimited", scm, "0"]),
        TargetSpec("Proteus trace", "proteus-interp", [os.path.join(".", "bin", "proteus"), "--mode=trace", scm, "0"]),
        TargetSpec("Proteus eval", "proteus-interp", [os.path.join(".", "bin", "proteus"), "--mode=eval", scm, "0"]),
    ]


def make_m2_targets(bins: Dict[str, str]) -> List[TargetSpec]:
    scm = os.path.join("examples", "http", "concurrent_http_server.scm")
    py_script = os.path.join("benchmarks", "network", "servers", "http_server_concurrent.py")
    return [
        TargetSpec("Rust 1.75.0 (std::thread)", "external", [bins["http_concurrent_rs"], "0"]),
        TargetSpec("Go 1.22.2 (goroutine)", "external", [bins["http_concurrent_go"], "0"]),
        TargetSpec("Erlang OTP 25 (BEAM spawn)", "external", ["erl", "+P", "131072", "-noshell", "-pa", BUILD_DIR, "-s", "http_server_concurrent", "main", "0"]),
        TargetSpec("Python 3.12.3 (selectors)", "external", [sys.executable, py_script, "0"]),
        TargetSpec("Proteus AOT ELF (M2)", "proteus-aot", [bins["http_concurrent_aot"], "0"]),
        TargetSpec("Proteus cng (M2)", "proteus-interp", [os.path.join(".", "bin", "proteus-cng"), "--fuel", "unlimited", scm, "0"]),
        TargetSpec("Proteus tiered (M2)", "proteus-interp", [os.path.join(".", "bin", "proteus"), "--mode=tiered", "--fuel", "unlimited", scm, "0"]),
        TargetSpec("Proteus vm (M2)", "proteus-interp", [os.path.join(".", "bin", "proteus-vm"), "--fuel", "unlimited", scm, "0"]),
    ]


def make_m2_multiworker_targets(bins: Dict[str, str], workers: int) -> List[TargetSpec]:
    scm = os.path.join("examples", "http", "concurrent_http_server.scm")
    w = str(workers)
    return [
        TargetSpec(f"Proteus AOT ELF (M2, w={w})", "proteus-aot", [bins["http_concurrent_aot"], "0", "--workers", w]),
        TargetSpec(f"Proteus cng (M2, w={w})", "proteus-interp", [os.path.join(".", "bin", "proteus-cng"), "--fuel", "unlimited", scm, "0", "--workers", w]),
        TargetSpec(f"Proteus tiered (M2, w={w})", "proteus-interp", [os.path.join(".", "bin", "proteus"), "--mode=tiered", "--fuel", "unlimited", scm, "0", "--workers", w]),
        TargetSpec(f"Proteus vm (M2, w={w})", "proteus-interp", [os.path.join(".", "bin", "proteus-vm"), "--fuel", "unlimited", scm, "0", "--workers", w]),
    ]


def fmt_table(rows: List[Dict], include_errors: bool = False) -> List[str]:
    if include_errors:
        lines = [
            "| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |",
            "| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |",
        ]
    else:
        lines = [
            "| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |",
            "| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |",
        ]
    sorted_rows = sorted(
        rows,
        key=lambda r: (0 if r.get("status") == "PASS" else 1, -(r.get("median_req_per_sec") or 0.0)),
    )
    for r in sorted_rows:
        if r.get("status") != "PASS" and not r.get("median_req_per_sec"):
            if include_errors:
                lines.append(f"| {r['name']} | {r['kind']} | - | - | - | - | {r.get('errors', '-')} | - | - | FAIL |")
            else:
                lines.append(f"| {r['name']} | {r['kind']} | - | - | - | - | - | - | FAIL |")
            continue
        rss_mib = f"{r['peak_rss_kib'] / 1024.0:.1f}" if r.get("peak_rss_kib") else "-"
        status_str = r.get("status", "PASS")
        if include_errors:
            lines.append(
                f"| {r['name']} | {r['kind']} | {r['median_req_per_sec']:,.1f} | "
                f"{r['median_p50_us']:.1f} | {r['median_p95_us']:.1f} | {r['median_p99_us']:.1f} | "
                f"{r.get('errors', 0)} | {r['startup_ms']:.1f} | {rss_mib} | {status_str} |"
            )
        else:
            lines.append(
                f"| {r['name']} | {r['kind']} | {r['median_req_per_sec']:,.1f} | "
                f"{r['median_p50_us']:.1f} | {r['median_p95_us']:.1f} | {r['median_p99_us']:.1f} | "
                f"{r['startup_ms']:.1f} | {rss_mib} | {status_str} |"
            )
    return lines


def get_runtime_versions() -> Dict[str, str]:
    out = {
        "os": f"{platform.system()} {platform.release()} ({platform.machine()})",
        "cpu": platform.processor() or "x86_64",
        "python": platform.python_version(),
    }
    try:
        with open("/proc/cpuinfo", "r", encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("model name"):
                    out["cpu"] = line.split(":", 1)[1].strip()
                    break
    except OSError:
        pass
    out["go"] = subprocess.check_output(["go", "version"], text=True).strip()
    out["rustc"] = subprocess.check_output(["rustc", "--version"], text=True).strip()
    out["erlang"] = subprocess.check_output(
        ["erl", "-eval", 'io:format("OTP ~s", [erlang:system_info(otp_release)]), halt().', "-noshell"],
        text=True,
    ).strip()
    return out


def write_markdown_report(
    versions: Dict[str, str],
    tcp_rows: List[Dict],
    http_rows: List[Dict],
    m2_results: Dict[int, List[Dict]],
    m2_mw_results: Dict[int, List[Dict]],
    m2_workers: int,
) -> None:
    md: List[str] = [
        "# DSN-38 Examples (TCP Echo / HTTP/1.1 M1, Concurrent M2 & SO_REUSEPORT Multi-Worker) Network Performance Benchmark (Issues #1122, #1127, #1128, #1129, #1130, #1131)",
        "",
        "## 1. Benchmark Conditions & Environment",
        f"- **OS / Arch**: `{versions['os']}`",
        f"- **CPU**: `{versions['cpu']}`",
        f"- **Toolchains**: `{versions['rustc']}`, `{versions['go']}`, `Erlang {versions['erlang']}`, `Python {versions['python']}`",
        "- **Proteus Sources**:",
        "  - L4 TCP Echo (M1): [minimal_echo_server.scm](../../examples/tcp/minimal_echo_server.scm)",
        "  - L7 HTTP/1.1 Keep-Alive (M1, `c = 1`): [minimal_http_server.scm](../../examples/http/minimal_http_server.scm)",
        "  - L7 HTTP/1.1 Concurrent Keep-Alive (M2, SRFI 18 M:1 Green Threads + Non-Blocking SRFI 106 `epoll`): [concurrent_http_server.scm](../../examples/http/concurrent_http_server.scm)",
        "- **Comparison Servers (Stdlib Only)**: [servers/](servers/) (`echo_server.{erl,go,rs,py}`, `http_server.{erl,go,rs,py}`, `http_server_concurrent.{erl,go,rs,py}`)",
        "- **Load Generator**: [loadgen.go](loadgen.go) (`127.0.0.1`, `TCP_NODELAY`, persistent keep-alive connections: M1 `c = 1` 5 x 1000ms trials, M2 `c = 64 / 256 / 1000` 3 x 1500ms trials; median reported)",
        "",
        "## 2. M1: L4 TCP Echo (`c = 1`, 64-Byte Payload Round-Trip)",
        "",
    ]
    md.extend(fmt_table(tcp_rows))
    md.extend([
        "",
        "## 3. M1: L7 HTTP/1.1 Keep-Alive (`c = 1`, `GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)",
        "",
    ])
    md.extend(fmt_table(http_rows))
    md.extend([
        "",
        "## 4. M2: L7 HTTP/1.1 Concurrent Keep-Alive (`c = 64 / 256 / 1000`)",
        "",
    ])
    for conc in M2_CONCURRENCIES:
        rows = m2_results.get(conc, [])
        if rows:
            md.extend([f"### 4.{M2_CONCURRENCIES.index(conc) + 1} Concurrency `c = {conc}`", ""])
            md.extend(fmt_table(rows, include_errors=True))
            md.append("")
    if m2_mw_results:
        md.extend([
            f"## 5. M2: Multi-Worker `SO_REUSEPORT` Scaling (`w = {m2_workers}` vs `w = 1` & Multi-Core Runtimes)",
            "",
        ])
        for conc in M2_CONCURRENCIES:
            mw_rows = m2_mw_results.get(conc, [])
            if mw_rows:
                combined = mw_rows + m2_results.get(conc, [])
                md.extend([f"### 5.{M2_CONCURRENCIES.index(conc) + 1} Concurrency `c = {conc}` (`w = {m2_workers}`)", ""])
                md.extend(fmt_table(combined, include_errors=True))
                md.append("")
    obs_num = 6 if m2_mw_results else 5
    md.extend([
        f"## {obs_num}. Observations",
        "- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.",
        "- Proteus M2 uses non-blocking SRFI 106 sockets (`O_NONBLOCK` + `-EAGAIN` automatic fiber park via persistent demand-driven `EPOLLET` `epoll`) and SRFI 18 M:1 cooperative green threads with a single pre-allocated 256-event `epoll` buffer, O(1) FD waiter/ready tables, `sys-close` automatic unregistration, and an O(1)-depth root scheduler trampoline.",
        "- Multi-worker Proteus M2 (`--workers N`, Issue #1131) preforks `N` Share-Nothing worker processes bound via `SO_REUSEPORT` with kernel load balancing, independent per-worker STW GC & `epoll` loops, `PR_SET_PDEATHSIG` orphan protection, and `signalfd4` lifecycle control. Peak RSS for multi-worker runs reports the summed process-tree `VmHWM` across master and all worker processes.",
        "- Peak RSS (`VmHWM`), cold startup-to-`LISTENING` latency, aggregated throughput (req/s), p50/p95/p99 latency percentiles, and error counts are reported.",
        "- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).",
        "",
    ])
    with open(RESULTS_MD, "w", encoding="utf-8") as fh:
        fh.write("\n".join(md))


def main() -> int:
    parser = argparse.ArgumentParser(description="DSN-38 M1 & M2 Network Benchmark")
    parser.add_argument("--m2-only", action="store_true", help="Run only M2 concurrent benchmarks (reuses prior M1 rows if present)")
    parser.add_argument("--m2-workers", type=int, default=4, help="Worker count for M2 SO_REUSEPORT multi-worker targets (0 to disable)")
    args = parser.parse_args()

    ensure_nofile_limit(8192)
    bins = build_artifacts()
    versions = get_runtime_versions()

    tcp_rows: List[Dict] = []
    http_rows: List[Dict] = []
    if args.m2_only and os.path.exists(RESULTS_JSON):
        with open(RESULTS_JSON, "r", encoding="utf-8") as fh:
            prev = json.load(fh)
        tcp_rows = prev.get("tcp_echo", [])
        http_rows = prev.get("http_keepalive", [])
    if not args.m2_only:
        tcp_rows = [bench_target(bins["loadgen"], "tcp-echo", spec, concurrency=1, trials=5) for spec in make_targets(bins, "tcp-echo")]
        http_rows = [bench_target(bins["loadgen"], "http", spec, concurrency=1, trials=5) for spec in make_targets(bins, "http")]

    m2_targets = make_m2_targets(bins)
    m2_results: Dict[int, List[Dict]] = {}
    for conc in M2_CONCURRENCIES:
        m2_results[conc] = [
            bench_target(
                bins["loadgen"],
                "http",
                spec,
                concurrency=conc,
                trials=3,
                warmup_ms=400,
                duration_ms=1500,
            )
            for spec in m2_targets
        ]

    m2_mw_results: Dict[int, List[Dict]] = {}
    if args.m2_workers > 1:
        mw_targets = make_m2_multiworker_targets(bins, args.m2_workers)
        for conc in M2_CONCURRENCIES:
            m2_mw_results[conc] = [
                bench_target(
                    bins["loadgen"],
                    "http",
                    spec,
                    concurrency=conc,
                    trials=3,
                    warmup_ms=400,
                    duration_ms=1500,
                )
                for spec in mw_targets
            ]

    payload = {
        "versions": versions,
        "tcp_echo": tcp_rows,
        "http_keepalive": http_rows,
        "http_concurrent_m2": {str(k): v for k, v in m2_results.items()},
        "http_concurrent_m2_multiworker": {str(k): v for k, v in m2_mw_results.items()},
        "m2_workers": args.m2_workers,
    }
    with open(RESULTS_JSON, "w", encoding="utf-8") as fh:
        json.dump(payload, fh, indent=2)
    write_markdown_report(versions, tcp_rows, http_rows, m2_results, m2_mw_results, args.m2_workers)

    all_rows = (
        tcp_rows
        + http_rows
        + [r for rows in m2_results.values() for r in rows]
        + [r for rows in m2_mw_results.values() for r in rows]
    )
    failures = [r for r in all_rows if r.get("status") != "PASS"]
    print(f"\n[DONE] Report written to {os.path.relpath(RESULTS_MD, ROOT)} | failures={len(failures)}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
