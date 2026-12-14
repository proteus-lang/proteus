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
| Rust 1.75.0 (-O) | external | 15,406.0 | 65.2 | 80.6 | 99.2 | 0.7 | 2.1 | PASS |
| Proteus AOT ELF | proteus-aot | 14,601.5 | 66.4 | 87.2 | 107.8 | 0.5 | 6.6 | PASS |
| Python 3.12.3 | external | 14,546.8 | 68.8 | 86.2 | 107.3 | 19.3 | 11.2 | PASS |
| Proteus vm | proteus-interp | 14,525.5 | 68.5 | 87.1 | 107.9 | 2.0 | 7.6 | PASS |
| Proteus cng | proteus-interp | 14,366.9 | 67.0 | 87.8 | 105.3 | 28.0 | 15.4 | PASS |
| Proteus tiered | proteus-interp | 13,997.3 | 69.8 | 89.7 | 109.0 | 3.9 | 11.4 | PASS |
| Proteus trace | proteus-interp | 13,536.5 | 69.6 | 91.7 | 113.5 | 22.2 | 16.7 | PASS |
| Proteus eval | proteus-interp | 13,535.9 | 71.0 | 90.2 | 111.0 | 24.9 | 16.5 | PASS |
| Go 1.22.2 | external | 13,313.0 | 73.2 | 98.1 | 117.6 | 6.2 | 4.1 | PASS |
| Erlang OTP 25 | external | 10,119.8 | 93.6 | 135.5 | 159.7 | 123.6 | 48.7 | PASS |

## 3. L7 HTTP/1.1 Keep-Alive (`GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (-O) | external | 13,149.3 | 73.5 | 104.9 | 139.7 | 0.6 | 2.1 | PASS |
| Proteus cng | proteus-interp | 11,862.2 | 78.9 | 103.4 | 137.1 | 67.0 | 17.4 | PASS |
| Proteus AOT ELF | proteus-aot | 11,781.4 | 79.8 | 119.1 | 160.7 | 0.7 | 7.0 | PASS |
| Python 3.12.3 | external | 11,382.5 | 84.2 | 120.6 | 153.3 | 25.2 | 13.1 | PASS |
| Go 1.22.2 | external | 10,200.3 | 88.7 | 160.7 | 202.2 | 7.8 | 8.9 | PASS |
| Erlang OTP 25 | external | 10,145.6 | 88.9 | 152.7 | 181.5 | 139.4 | 54.1 | PASS |
| Proteus vm | proteus-interp | 10,034.2 | 90.1 | 137.0 | 167.8 | 2.2 | 7.7 | PASS |
| Proteus tiered | proteus-interp | 9,413.0 | 95.7 | 142.6 | 175.0 | 4.7 | 12.0 | PASS |
| Proteus eval | proteus-interp | 2,969.3 | 305.3 | 399.1 | 1300.3 | 86.0 | 20.3 | PASS |
| Proteus trace | proteus-interp | 2,927.1 | 312.1 | 405.8 | 1320.9 | 97.8 | 20.3 | PASS |

## 4. Observations
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Peak RSS (`VmHWM`) and cold startup-to-`LISTENING` latency are captured alongside request/s and p50/p95/p99 microseconds.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
