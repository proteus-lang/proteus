# DSN-38 Examples (TCP Echo / HTTP/1.1 M1 & Concurrent M2) Network Performance Benchmark (Issues #1122, #1127, #1128)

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
| Rust 1.75.0 (-O) | external | 15,137.2 | 64.5 | 84.1 | 109.3 | 0.8 | 2.1 | PASS |
| Proteus AOT ELF | proteus-aot | 14,603.5 | 69.0 | 87.3 | 109.1 | 0.5 | 6.7 | PASS |
| Python 3.12.3 | external | 14,493.4 | 68.7 | 86.7 | 103.0 | 16.9 | 11.2 | PASS |
| Proteus cng | proteus-interp | 14,309.4 | 69.5 | 88.8 | 107.2 | 18.2 | 14.6 | PASS |
| Proteus eval | proteus-interp | 14,292.5 | 69.8 | 89.3 | 107.7 | 4.2 | 12.7 | PASS |
| Proteus trace | proteus-interp | 14,255.2 | 69.7 | 89.5 | 108.0 | 4.1 | 12.7 | PASS |
| Proteus tiered | proteus-interp | 14,236.5 | 68.9 | 89.3 | 107.8 | 4.0 | 11.3 | PASS |
| Proteus vm | proteus-interp | 14,160.8 | 69.9 | 90.0 | 107.3 | 1.3 | 7.5 | PASS |
| Erlang OTP 25 | external | 13,261.6 | 77.5 | 95.0 | 124.0 | 112.9 | 48.3 | PASS |
| Go 1.22.2 | external | 12,686.6 | 75.5 | 105.3 | 130.4 | 7.0 | 4.1 | PASS |

## 3. M1: L7 HTTP/1.1 Keep-Alive (`c = 1`, `GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Proteus vm | proteus-interp | 13,450.4 | 73.3 | 96.1 | 117.1 | 1.3 | 7.6 | PASS |
| Proteus cng | proteus-interp | 13,444.4 | 72.6 | 95.0 | 116.9 | 31.5 | 15.5 | PASS |
| Proteus AOT ELF | proteus-aot | 13,428.5 | 73.3 | 94.8 | 114.6 | 0.7 | 7.1 | PASS |
| Rust 1.75.0 (-O) | external | 13,413.9 | 73.8 | 95.5 | 113.9 | 0.6 | 2.2 | PASS |
| Proteus trace | proteus-interp | 13,287.2 | 73.7 | 95.2 | 119.2 | 4.4 | 12.8 | PASS |
| Proteus tiered | proteus-interp | 13,239.4 | 74.1 | 94.8 | 115.3 | 4.2 | 11.4 | PASS |
| Proteus eval | proteus-interp | 13,101.7 | 75.7 | 96.2 | 120.6 | 4.3 | 12.8 | PASS |
| Python 3.12.3 | external | 11,810.3 | 81.2 | 109.9 | 142.2 | 24.7 | 13.1 | PASS |
| Erlang OTP 25 | external | 11,566.5 | 81.2 | 111.0 | 141.6 | 121.0 | 52.7 | PASS |
| Go 1.22.2 | external | 11,530.7 | 84.1 | 116.1 | 141.7 | 7.6 | 9.3 | PASS |

## 4. M2: L7 HTTP/1.1 Concurrent Keep-Alive (`c = 64 / 256 / 1000`)

### 4.1 Concurrency `c = 64`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 182,318.9 | 26.6 | 1462.9 | 6831.5 | 0 | 0.6 | 4.0 | PASS |
| Go 1.22.2 (goroutine) | external | 178,421.0 | 256.9 | 876.2 | 2416.1 | 0 | 8.7 | 10.5 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 100,018.9 | 601.9 | 954.8 | 1358.6 | 0 | 0.9 | 33.5 | PASS |
| Proteus vm (M2) | proteus-interp | 99,745.2 | 609.6 | 1018.7 | 1313.0 | 0 | 1.4 | 31.6 | PASS |
| Proteus cng (M2) | proteus-interp | 97,931.8 | 584.6 | 1093.8 | 2239.2 | 0 | 36.4 | 38.7 | PASS |
| Proteus tiered (M2) | proteus-interp | 94,072.7 | 614.2 | 1128.3 | 2267.1 | 0 | 5.3 | 33.9 | PASS |
| Python 3.12.3 (selectors) | external | 85,224.3 | 691.0 | 1302.4 | 1735.6 | 0 | 25.4 | 13.2 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 83,600.0 | 652.5 | 1799.2 | 3578.1 | 0 | 125.1 | 55.2 | PASS |

### 4.2 Concurrency `c = 256`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 186,997.8 | 20.8 | 8620.0 | 22567.4 | 0 | 0.5 | 6.6 | PASS |
| Go 1.22.2 (goroutine) | external | 168,715.4 | 1023.6 | 5049.9 | 8537.4 | 0 | 1.6 | 11.7 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 100,355.6 | 2412.0 | 4366.7 | 5407.9 | 0 | 0.7 | 52.7 | PASS |
| Proteus cng (M2) | proteus-interp | 95,779.1 | 2375.4 | 4778.9 | 6320.6 | 0 | 39.5 | 60.3 | PASS |
| Proteus vm (M2) | proteus-interp | 94,284.3 | 2519.6 | 4546.2 | 6433.1 | 0 | 1.5 | 52.8 | PASS |
| Proteus tiered (M2) | proteus-interp | 91,236.3 | 2522.8 | 4776.9 | 6054.9 | 0 | 4.6 | 56.8 | PASS |
| Python 3.12.3 (selectors) | external | 87,412.8 | 2789.5 | 4906.4 | 6105.9 | 0 | 25.4 | 13.4 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 82,559.9 | 2930.7 | 6898.2 | 9833.3 | 0 | 114.7 | 78.1 | PASS |

### 4.3 Concurrency `c = 1000`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 196,683.6 | 19.2 | 32347.4 | 52446.6 | 0 | 0.6 | 16.0 | PASS |
| Go 1.22.2 (goroutine) | external | 156,745.0 | 5322.1 | 14752.7 | 23862.3 | 0 | 1.4 | 22.7 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 84,434.7 | 11734.1 | 15555.3 | 18315.1 | 0 | 0.6 | 55.5 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 82,123.6 | 10956.2 | 25073.8 | 33919.8 | 0 | 116.3 | 115.4 | PASS |
| Proteus cng (M2) | proteus-interp | 81,722.3 | 11956.4 | 16591.7 | 20753.8 | 0 | 36.5 | 62.1 | PASS |
| Proteus vm (M2) | proteus-interp | 80,709.4 | 12099.5 | 17254.0 | 26792.8 | 0 | 1.6 | 55.0 | PASS |
| Python 3.12.3 (selectors) | external | 79,440.4 | 12206.3 | 18666.8 | 23054.3 | 0 | 55.1 | 14.0 | PASS |
| Proteus tiered (M2) | proteus-interp | 78,113.4 | 12593.3 | 17120.2 | 22430.1 | 0 | 5.1 | 59.2 | PASS |

## 5. Observations
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Proteus M2 uses non-blocking SRFI 106 sockets (`O_NONBLOCK` + `-EAGAIN` automatic fiber park via persistent demand-driven `EPOLLET` `epoll`) and SRFI 18 M:1 cooperative green threads with a single pre-allocated 256-event `epoll` buffer, O(1) FD waiter/ready tables, `sys-close` automatic unregistration, and an O(1)-depth root scheduler trampoline.
- Peak RSS (`VmHWM`), cold startup-to-`LISTENING` latency, aggregated throughput (req/s), p50/p95/p99 latency percentiles, and error counts are reported.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
