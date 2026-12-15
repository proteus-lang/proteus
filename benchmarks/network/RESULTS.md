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
| Proteus cng | proteus-interp | 15,504.5 | 65.1 | 81.0 | 100.1 | 25.1 | 15.7 | PASS |
| Proteus AOT ELF | proteus-aot | 15,411.4 | 65.3 | 80.9 | 98.1 | 0.6 | 6.6 | PASS |
| Rust 1.75.0 (-O) | external | 15,362.0 | 65.9 | 82.6 | 103.0 | 0.7 | 2.1 | PASS |
| Python 3.12.3 | external | 15,263.6 | 66.1 | 82.4 | 104.0 | 18.1 | 11.2 | PASS |
| Proteus vm | proteus-interp | 14,845.5 | 67.8 | 85.4 | 107.3 | 1.5 | 7.2 | PASS |
| Proteus tiered | proteus-interp | 14,736.9 | 65.3 | 91.1 | 109.8 | 4.0 | 11.5 | PASS |
| Proteus eval | proteus-interp | 14,629.5 | 67.6 | 86.1 | 111.7 | 4.5 | 16.0 | PASS |
| Proteus trace | proteus-interp | 14,583.9 | 68.2 | 86.5 | 110.9 | 4.0 | 15.9 | PASS |
| Go 1.22.2 | external | 13,744.6 | 72.2 | 92.3 | 108.1 | 11.3 | 4.0 | PASS |
| Erlang OTP 25 | external | 11,076.0 | 87.8 | 119.9 | 144.0 | 111.8 | 48.5 | PASS |

## 3. M1: L7 HTTP/1.1 Keep-Alive (`c = 1`, `GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (-O) | external | 14,354.2 | 68.7 | 88.4 | 108.7 | 0.5 | 2.2 | PASS |
| Proteus cng | proteus-interp | 14,238.8 | 69.4 | 89.8 | 110.8 | 177.5 | 24.4 | PASS |
| Proteus AOT ELF | proteus-aot | 14,140.5 | 69.6 | 91.4 | 116.8 | 0.8 | 6.9 | PASS |
| Proteus tiered | proteus-interp | 13,421.0 | 74.0 | 92.4 | 117.5 | 7.0 | 24.7 | PASS |
| Erlang OTP 25 | external | 12,293.8 | 77.5 | 100.4 | 138.0 | 111.8 | 54.7 | PASS |
| Python 3.12.3 | external | 12,212.9 | 79.8 | 109.1 | 145.1 | 23.1 | 13.1 | PASS |
| Proteus vm | proteus-interp | 10,642.0 | 86.3 | 133.0 | 172.2 | 3.1 | 6.8 | PASS |
| Go 1.22.2 | external | 10,346.7 | 92.1 | 148.1 | 181.6 | 21.0 | 9.2 | PASS |
| Proteus eval | proteus-interp | 1,749.8 | 523.2 | 734.8 | 1857.0 | 5.6 | 14.2 | PASS |
| Proteus trace | proteus-interp | 1,736.9 | 525.1 | 722.4 | 1895.5 | 6.1 | 14.1 | PASS |

## 4. M2: L7 HTTP/1.1 Concurrent Keep-Alive (`c = 64 / 256 / 1000`)

### 4.1 Concurrency `c = 64`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 209,761.5 | 23.2 | 1217.1 | 5802.2 | 0 | 0.6 | 4.2 | PASS |
| Go 1.22.2 (goroutine) | external | 184,342.5 | 257.1 | 835.7 | 2128.8 | 0 | 21.7 | 10.5 | PASS |
| Python 3.12.3 (selectors) | external | 88,354.2 | 649.6 | 1228.0 | 1603.9 | 0 | 52.0 | 13.2 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 86,907.5 | 610.7 | 1700.1 | 3086.5 | 0 | 121.6 | 55.4 | PASS |
| Proteus cng (M2) | proteus-interp | 84,421.6 | 586.3 | 1735.8 | 3829.7 | 0 | 253.6 | 61.3 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 81,373.6 | 550.4 | 1125.5 | 6686.9 | 0 | 0.5 | 37.5 | PASS |
| Proteus tiered (M2) | proteus-interp | 33,001.1 | 1057.8 | 9863.4 | 13352.2 | 0 | 8.5 | 67.2 | PASS |
| Proteus vm (M2) | proteus-interp | 14,714.6 | 3537.5 | 12435.0 | 14079.3 | 0 | 4.0 | 50.1 | PASS |

### 4.2 Concurrency `c = 256`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 212,232.1 | 20.6 | 7675.1 | 20396.7 | 0 | 0.6 | 6.5 | PASS |
| Go 1.22.2 (goroutine) | external | 190,271.1 | 940.6 | 4354.4 | 6981.2 | 0 | 1.6 | 11.5 | PASS |
| Python 3.12.3 (selectors) | external | 92,224.9 | 2651.4 | 4633.5 | 5600.4 | 0 | 24.2 | 13.5 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 89,818.4 | 2713.0 | 6099.8 | 8868.1 | 0 | 116.2 | 68.1 | PASS |
| Proteus cng (M2) | proteus-interp | 77,900.0 | 2767.1 | 6497.7 | 9133.3 | 0 | 236.2 | 62.7 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 77,228.9 | 2352.5 | 9534.1 | 13803.5 | 0 | 0.6 | 52.4 | PASS |
| Proteus tiered (M2) | proteus-interp | 27,460.8 | 5357.7 | 20513.5 | 35959.7 | 0 | 7.8 | 76.2 | PASS |
| Proteus vm (M2) | proteus-interp | 13,972.2 | 14977.7 | 28541.8 | 42529.5 | 0 | 3.9 | 65.2 | PASS |

### 4.3 Concurrency `c = 1000`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 217,166.4 | 18.2 | 26907.1 | 51363.0 | 0 | 0.6 | 16.0 | PASS |
| Go 1.22.2 (goroutine) | external | 181,045.8 | 4641.9 | 12962.2 | 19438.2 | 0 | 1.5 | 22.5 | PASS |
| Python 3.12.3 (selectors) | external | 82,695.9 | 11821.9 | 17418.0 | 21554.8 | 0 | 23.8 | 13.9 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 78,711.6 | 11639.4 | 27359.8 | 39700.1 | 0 | 105.3 | 113.2 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 64,792.1 | 13779.4 | 25080.5 | 30543.1 | 0 | 0.7 | 56.0 | PASS |
| Proteus cng (M2) | proteus-interp | 50,991.0 | 17391.1 | 32854.8 | 39823.3 | 0 | 250.8 | 68.0 | PASS |
| Proteus tiered (M2) | proteus-interp | 13,290.4 | 68022.2 | 136477.5 | 175631.9 | 0 | 34.5 | 158.6 | PASS |
| Proteus vm (M2) | proteus-interp | 9,491.5 | 93801.4 | 147285.2 | 179567.6 | 0 | 5.1 | 148.7 | PASS |

## 5. Observations
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Proteus M2 uses non-blocking SRFI 106 sockets (`O_NONBLOCK` + `-EAGAIN` automatic fiber park via persistent demand-driven `EPOLLET` `epoll`) and SRFI 18 M:1 cooperative green threads with a single pre-allocated 256-event `epoll` buffer, O(1) FD waiter/ready tables, `sys-close` automatic unregistration, and an O(1)-depth root scheduler trampoline.
- Peak RSS (`VmHWM`), cold startup-to-`LISTENING` latency, aggregated throughput (req/s), p50/p95/p99 latency percentiles, and error counts are reported.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
