# DSN-38 Examples (TCP Echo / HTTP/1.1 M1 & Concurrent M2) Network Performance Benchmark (Issues #1122, #1127)

## 1. Benchmark Conditions & Environment
- **OS / Arch**: `Linux 6.18.58.1-microsoft-standard-WSL2 (x86_64)`
- **CPU**: `11th Gen Intel(R) Core(TM) i7-1165G7 @ 2.80GHz`
- **Toolchains**: `rustc 1.75.0 (82e1608df 2023-12-21) (built from a source tarball)`, `go version go1.22.2 linux/amd64`, `Erlang OTP 25`, `Python 3.12.3`
- **Proteus Sources**:
  - L4 TCP Echo (M1): [minimal_echo_server.scm](../../examples/tcp/minimal_echo_server.scm)
  - L7 HTTP/1.1 Keep-Alive (M1, `c = 1`): [minimal_http_server.scm](../../examples/http/minimal_http_server.scm)
  - L7 HTTP/1.1 Concurrent Keep-Alive (M2, SRFI 18 M:1 Green Threads + Non-Blocking SRFI 106 `epoll`): [concurrent_http_server.scm](../../examples/http/concurrent_http_server.scm)
- **Comparison Servers (Stdlib Only)**: [servers/](servers/) (`echo_server.{erl,go,rs,py}`, `http_server.{erl,go,rs,py}`, `http_server_concurrent.{erl,go,rs,py}`)
- **Load Generator**: [loadgen.go](loadgen.go) (`127.0.0.1`, `TCP_NODELAY`, persistent keep-alive connections: M1 `c = 1` 5 x 1000ms trials, M2 `c = 64 / 256 / 1000` 3 x 1500ms trials; median reported)

## 2. M1: L4 TCP Echo (`c = 1`, 64-Byte Payload Round-Trip)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Proteus tiered | proteus-interp | 10,365.7 | 90.5 | 145.3 | 209.3 | 5.8 | 10.9 | PASS |
| Proteus vm | proteus-interp | 10,332.7 | 90.8 | 144.2 | 197.1 | 2.4 | 7.0 | PASS |
| Rust 1.75.0 (-O) | external | 10,194.5 | 91.5 | 149.0 | 210.1 | 0.5 | 2.1 | PASS |
| Proteus cng | proteus-interp | 9,913.2 | 93.7 | 154.1 | 223.6 | 51.9 | 15.6 | PASS |
| Proteus AOT ELF | proteus-aot | 9,746.2 | 93.0 | 158.8 | 240.0 | 0.7 | 6.6 | PASS |
| Proteus trace | proteus-interp | 9,631.0 | 96.1 | 160.1 | 223.2 | 7.7 | 14.3 | PASS |
| Python 3.12.3 | external | 9,411.5 | 97.8 | 170.4 | 223.3 | 21.7 | 11.2 | PASS |
| Erlang OTP 25 | external | 9,084.9 | 99.1 | 173.3 | 256.2 | 157.3 | 48.4 | PASS |
| Go 1.22.2 | external | 9,030.7 | 102.0 | 186.5 | 231.8 | 13.2 | 4.0 | PASS |
| Proteus eval | proteus-interp | 8,071.6 | 100.0 | 204.4 | 279.4 | 6.1 | 14.5 | PASS |

## 3. M1: L7 HTTP/1.1 Keep-Alive (`c = 1`, `GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (-O) | external | 9,872.4 | 93.2 | 153.8 | 209.3 | 1.0 | 2.2 | PASS |
| Proteus AOT ELF | proteus-aot | 9,822.1 | 94.2 | 153.8 | 211.8 | 0.7 | 6.9 | PASS |
| Proteus cng | proteus-interp | 9,788.9 | 93.3 | 153.8 | 200.6 | 256.1 | 20.5 | PASS |
| Proteus tiered | proteus-interp | 8,818.5 | 100.3 | 180.7 | 236.3 | 8.2 | 15.4 | PASS |
| Go 1.22.2 | external | 7,657.1 | 119.1 | 194.5 | 259.4 | 10.4 | 8.9 | PASS |
| Python 3.12.3 | external | 7,484.0 | 119.6 | 201.7 | 265.5 | 37.5 | 13.0 | PASS |
| Proteus vm | proteus-interp | 6,122.3 | 155.6 | 238.1 | 326.2 | 5.1 | 6.6 | PASS |
| Erlang OTP 25 | external | 6,075.5 | 155.8 | 263.1 | 463.6 | 193.7 | 52.7 | PASS |
| Proteus trace | proteus-interp | 1,270.1 | 699.2 | 1281.7 | 2275.5 | 8.8 | 13.2 | PASS |
| Proteus eval | proteus-interp | 1,233.9 | 713.7 | 1316.2 | 2537.5 | 13.6 | 13.2 | PASS |

## 4. M2: L7 HTTP/1.1 Concurrent Keep-Alive (`c = 64 / 256 / 1000`)

### 4.1 Concurrency `c = 64`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 116,319.9 | 39.4 | 2939.8 | 8865.3 | 0 | 0.8 | 4.0 | PASS |
| Go 1.22.2 (goroutine) | external | 97,264.4 | 470.7 | 1751.7 | 3911.0 | 0 | 12.4 | 10.5 | PASS |
| Python 3.12.3 (selectors) | external | 53,567.2 | 1073.3 | 2124.2 | 2855.5 | 0 | 40.0 | 13.2 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 51,440.2 | 1075.0 | 2209.8 | 6273.7 | 0 | 0.7 | 24.5 | PASS |
| Proteus cng (M2) | proteus-interp | 47,980.2 | 1096.3 | 2517.4 | 5368.1 | 0 | 352.5 | 61.5 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 46,460.1 | 1232.1 | 3129.6 | 5007.4 | 0 | 225.7 | 58.0 | PASS |
| Proteus tiered (M2) | proteus-interp | 19,633.6 | 1958.0 | 13645.5 | 24676.1 | 0 | 12.6 | 62.7 | PASS |
| Proteus vm (M2) | proteus-interp | 9,730.1 | 5548.9 | 14206.8 | 16374.7 | 0 | 6.0 | 36.3 | PASS |

### 4.2 Concurrency `c = 256`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 83,921.1 | 57.0 | 16542.0 | 28391.4 | 0 | 0.7 | 6.1 | PASS |
| Go 1.22.2 (goroutine) | external | 82,827.5 | 2212.3 | 9017.9 | 14021.6 | 0 | 2.7 | 11.6 | PASS |
| Python 3.12.3 (selectors) | external | 30,605.2 | 7741.6 | 14334.3 | 17848.7 | 0 | 70.1 | 13.5 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 29,470.2 | 6537.6 | 23344.6 | 34478.3 | 0 | 1.0 | 52.5 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 26,117.0 | 7511.6 | 25637.5 | 36115.6 | 0 | 188.0 | 73.9 | PASS |
| Proteus cng (M2) | proteus-interp | 21,992.8 | 9686.6 | 22579.2 | 32388.8 | 0 | 503.6 | 62.9 | PASS |
| Proteus tiered (M2) | proteus-interp | 9,532.2 | 19286.0 | 66366.7 | 94061.5 | 0 | 11.6 | 74.2 | PASS |
| Proteus vm (M2) | proteus-interp | 9,096.0 | 24916.1 | 45970.7 | 48163.0 | 0 | 7.4 | 65.2 | PASS |

### 4.3 Concurrency `c = 1000`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Go 1.22.2 (goroutine) | external | 84,156.9 | 10005.7 | 25958.5 | 37720.4 | 0 | 3.4 | 22.6 | PASS |
| Rust 1.75.0 (std::thread) | external | 80,726.4 | 39.6 | 48738.9 | 71748.6 | 0 | 0.8 | 15.9 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 46,676.2 | 19499.8 | 37914.7 | 50295.6 | 0 | 197.6 | 97.4 | PASS |
| Python 3.12.3 (selectors) | external | 33,544.1 | 28658.5 | 40915.8 | 51399.6 | 0 | 45.4 | 13.9 | PASS |
| Proteus cng (M2) | proteus-interp | 33,240.0 | 27911.4 | 48668.7 | 76596.0 | 0 | 674.0 | 67.3 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 21,702.2 | 41360.8 | 96253.8 | 114458.7 | 0 | 1.2 | 55.8 | PASS |
| Proteus tiered (M2) | proteus-interp | 8,537.9 | 97956.8 | 252688.9 | 291588.0 | 0 | 10.9 | 157.0 | PASS |
| Proteus vm (M2) | proteus-interp | 7,617.2 | 121362.4 | 200368.6 | 243338.4 | 0 | 7.3 | 144.6 | PASS |

## 5. Observations
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Proteus M2 uses non-blocking SRFI 106 sockets (`O_NONBLOCK` + `-EAGAIN` automatic fiber park via `epoll`) and SRFI 18 M:1 cooperative green threads with a single pre-allocated 256-event `epoll` buffer, O(1) FD waiter dispatch, and an O(1)-depth root scheduler trampoline.
- Peak RSS (`VmHWM`), cold startup-to-`LISTENING` latency, aggregated throughput (req/s), p50/p95/p99 latency percentiles, and error counts are reported.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
