# DSN-38 Examples (TCP Echo / HTTP/1.1) Network Performance Benchmark (Issue #1122)

## 1. Benchmark Conditions & Environment
- **OS / Arch**: `Linux 6.18.58.1-microsoft-standard-WSL2 (x86_64)`
- **CPU**: `11th Gen Intel(R) Core(TM) i7-1165G7 @ 2.80GHz`
- **Toolchains**: `rustc 1.75.0 (82e1608df 2023-12-21) (built from a source tarball)`, `go version go1.22.2 linux/amd64`, `Erlang OTP 25`, `Python 3.12.3`
- **Proteus Sources**:
  - L4 TCP Echo: [minimal_echo_server.scm](../../examples/tcp/minimal_echo_server.scm)
  - L7 HTTP/1.1 Keep-Alive: [minimal_http_server.scm](../../examples/http/minimal_http_server.scm)
- **Comparison Servers (Stdlib Only)**: [servers/](servers/) (`echo_server.{erl,go,rs,py}`, `http_server.{erl,go,rs,py}`)
- **Load Generator**: [loadgen.go](loadgen.go) (`127.0.0.1`, `TCP_NODELAY`, single persistent keep-alive connection, 300ms warmup + 5 x 1000ms sequential measurement trials; median reported; >=1 request per trial guaranteed)

## 2. L4 TCP Echo (64-Byte Payload Round-Trip)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (-O) | external | 15,581.5 | 65.0 | 81.1 | 100.3 | 0.8 | 2.1 | PASS |
| Proteus AOT ELF | proteus-aot | 15,577.8 | 65.1 | 80.2 | 98.2 | 0.4 | 6.6 | PASS |
| Python 3.12.3 | external | 15,129.5 | 65.9 | 83.9 | 105.2 | 19.1 | 11.2 | PASS |
| Proteus vm | proteus-interp | 15,054.0 | 66.0 | 85.3 | 107.0 | 1.3 | 7.6 | PASS |
| Proteus cng | proteus-interp | 14,855.5 | 65.4 | 83.2 | 102.9 | 26.0 | 15.4 | PASS |
| Proteus tiered | proteus-interp | 14,572.5 | 66.0 | 88.7 | 110.8 | 3.7 | 11.3 | PASS |
| Go 1.22.2 | external | 14,293.7 | 71.7 | 92.1 | 108.4 | 7.2 | 4.1 | PASS |
| Proteus trace | proteus-interp | 14,095.4 | 68.3 | 87.7 | 112.3 | 30.3 | 16.7 | PASS |
| Proteus eval | proteus-interp | 14,033.9 | 68.6 | 87.5 | 108.9 | 25.8 | 16.7 | PASS |
| Erlang OTP 25 | external | 13,777.3 | 71.7 | 88.5 | 125.3 | 110.1 | 48.4 | PASS |

## 3. L7 HTTP/1.1 Keep-Alive (`GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (-O) | external | 14,351.3 | 69.9 | 89.0 | 109.8 | 0.6 | 2.2 | PASS |
| Proteus AOT ELF | proteus-aot | 12,776.6 | 76.1 | 99.4 | 126.0 | 0.5 | 6.9 | PASS |
| Proteus cng | proteus-interp | 12,257.7 | 77.3 | 100.5 | 134.7 | 71.2 | 17.4 | PASS |
| Erlang OTP 25 | external | 12,253.6 | 78.2 | 101.9 | 127.2 | 117.7 | 53.6 | PASS |
| Go 1.22.2 | external | 12,136.3 | 80.9 | 107.8 | 129.3 | 7.2 | 9.2 | PASS |
| Python 3.12.3 | external | 12,108.6 | 79.1 | 103.5 | 138.3 | 25.0 | 13.1 | PASS |
| Proteus tiered | proteus-interp | 10,780.8 | 81.0 | 129.3 | 185.3 | 4.8 | 15.4 | PASS |
| Proteus vm | proteus-interp | 8,968.7 | 100.8 | 167.0 | 215.9 | 2.6 | 7.6 | PASS |
| Proteus eval | proteus-interp | 2,913.6 | 312.3 | 405.5 | 1340.3 | 104.1 | 20.2 | PASS |
| Proteus trace | proteus-interp | 2,829.5 | 326.2 | 410.3 | 1366.3 | 125.9 | 20.2 | PASS |

## 4. Observations
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Peak RSS (`VmHWM`) and cold startup-to-`LISTENING` latency are captured alongside request/s and p50/p95/p99 microseconds.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
