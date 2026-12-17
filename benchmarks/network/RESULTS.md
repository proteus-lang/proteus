# DSN-38 Examples (TCP Echo / HTTP/1.1 M1, Concurrent M2 & SO_REUSEPORT Multi-Worker) Network Performance Benchmark (Issues #1122, #1127, #1128, #1129, #1130, #1131)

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
| Rust 1.75.0 (-O) | external | 15,029.7 | 67.4 | 86.9 | 112.4 | 0.6 | 2.1 | PASS |
| Proteus tiered | proteus-interp | 14,500.4 | 68.5 | 89.5 | 112.2 | 4.1 | 11.2 | PASS |
| Python 3.12.3 | external | 14,188.5 | 68.5 | 90.7 | 111.9 | 26.6 | 11.2 | PASS |
| Proteus vm | proteus-interp | 14,179.5 | 69.7 | 89.6 | 106.0 | 1.2 | 7.5 | PASS |
| Proteus trace | proteus-interp | 14,170.8 | 69.8 | 89.6 | 107.7 | 4.0 | 12.4 | PASS |
| Proteus cng | proteus-interp | 14,097.1 | 70.2 | 90.1 | 111.0 | 17.6 | 14.6 | PASS |
| Proteus AOT ELF | proteus-aot | 13,997.0 | 70.1 | 91.6 | 113.9 | 0.6 | 6.8 | PASS |
| Erlang OTP 25 | external | 13,754.4 | 72.0 | 91.4 | 121.1 | 111.9 | 48.6 | PASS |
| Proteus eval | proteus-interp | 13,703.6 | 72.3 | 96.4 | 116.8 | 4.4 | 12.4 | PASS |
| Go 1.22.2 | external | 12,853.1 | 76.6 | 105.1 | 128.4 | 6.6 | 4.1 | PASS |

## 3. M1: L7 HTTP/1.1 Keep-Alive (`c = 1`, `GET /health` -> `200 OK`, RFC 9110 `Date`, `Content-Length: 3`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Proteus cng | proteus-interp | 13,722.5 | 71.3 | 93.2 | 115.9 | 30.6 | 15.5 | PASS |
| Rust 1.75.0 (-O) | external | 13,582.2 | 71.9 | 95.0 | 117.9 | 0.6 | 2.1 | PASS |
| Proteus tiered | proteus-interp | 13,321.5 | 73.2 | 96.0 | 118.9 | 4.2 | 15.2 | PASS |
| Proteus AOT ELF | proteus-aot | 13,300.5 | 74.1 | 96.3 | 121.5 | 0.8 | 7.1 | PASS |
| Proteus eval | proteus-interp | 13,024.0 | 76.5 | 98.3 | 122.3 | 6.8 | 12.6 | PASS |
| Proteus trace | proteus-interp | 12,634.5 | 75.6 | 111.5 | 146.0 | 4.7 | 12.6 | PASS |
| Proteus vm | proteus-interp | 12,453.0 | 76.5 | 107.5 | 142.8 | 1.4 | 7.6 | PASS |
| Python 3.12.3 | external | 11,857.9 | 79.9 | 111.6 | 147.4 | 49.0 | 13.1 | PASS |
| Go 1.22.2 | external | 11,444.1 | 84.6 | 115.7 | 141.2 | 7.1 | 9.0 | PASS |
| Erlang OTP 25 | external | 10,458.7 | 83.7 | 148.8 | 178.7 | 120.5 | 54.9 | PASS |

## 4. M2: L7 HTTP/1.1 Concurrent Keep-Alive (`c = 64 / 256 / 1000`)

### 4.1 Concurrency `c = 64`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 217,117.8 | 21.7 | 1215.8 | 6460.4 | 0 | 0.6 | 4.0 | PASS |
| Go 1.22.2 (goroutine) | external | 165,210.5 | 260.8 | 968.0 | 2457.2 | 0 | 2.5 | 10.4 | PASS |
| Proteus cng (M2) | proteus-interp | 105,076.5 | 573.9 | 953.6 | 1242.7 | 0 | 41.5 | 31.1 | PASS |
| Proteus tiered (M2) | proteus-interp | 104,764.2 | 577.2 | 954.4 | 1291.2 | 0 | 4.7 | 31.6 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 101,919.2 | 596.6 | 978.0 | 1293.2 | 0 | 0.9 | 23.4 | PASS |
| Proteus vm (M2) | proteus-interp | 101,897.2 | 597.2 | 1021.7 | 1311.0 | 0 | 1.9 | 23.7 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 85,298.9 | 605.8 | 1749.7 | 3708.6 | 0 | 108.5 | 57.1 | PASS |
| Python 3.12.3 (selectors) | external | 83,038.4 | 695.0 | 1318.1 | 1789.4 | 0 | 27.3 | 13.2 | PASS |

### 4.2 Concurrency `c = 256`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 194,154.1 | 22.4 | 8635.0 | 22016.0 | 0 | 0.6 | 6.3 | PASS |
| Go 1.22.2 (goroutine) | external | 175,152.0 | 1024.5 | 4622.9 | 7938.4 | 0 | 1.8 | 11.1 | PASS |
| Proteus tiered (M2) | proteus-interp | 100,477.1 | 2423.2 | 4342.2 | 5383.2 | 0 | 4.6 | 32.2 | PASS |
| Proteus cng (M2) | proteus-interp | 100,192.6 | 2398.2 | 4296.9 | 5485.2 | 0 | 36.1 | 31.9 | PASS |
| Proteus vm (M2) | proteus-interp | 98,093.9 | 2475.8 | 4473.5 | 5444.5 | 0 | 1.6 | 24.4 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 94,867.1 | 2552.6 | 4584.0 | 5556.4 | 0 | 1.1 | 24.1 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 83,500.0 | 2781.7 | 6608.9 | 9170.3 | 0 | 119.0 | 74.1 | PASS |
| Python 3.12.3 (selectors) | external | 76,665.7 | 3085.4 | 5765.1 | 7479.9 | 0 | 25.2 | 13.5 | PASS |

### 4.3 Concurrency `c = 1000`

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 199,291.2 | 19.5 | 29178.5 | 52192.0 | 0 | 0.6 | 16.0 | PASS |
| Go 1.22.2 (goroutine) | external | 164,194.1 | 5105.7 | 14148.9 | 20456.5 | 0 | 1.8 | 23.1 | PASS |
| Proteus cng (M2) | proteus-interp | 84,727.4 | 11459.6 | 16109.9 | 18853.8 | 0 | 78.7 | 34.5 | PASS |
| Proteus tiered (M2) | proteus-interp | 82,459.2 | 11694.6 | 17352.5 | 20734.9 | 0 | 4.7 | 35.0 | PASS |
| Proteus vm (M2) | proteus-interp | 82,349.6 | 11897.6 | 16341.7 | 19782.1 | 0 | 1.7 | 27.0 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 80,969.2 | 12037.8 | 16810.5 | 19532.8 | 0 | 0.8 | 26.8 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 78,783.7 | 11428.9 | 24997.8 | 33424.5 | 0 | 116.8 | 111.3 | PASS |
| Python 3.12.3 (selectors) | external | 77,812.1 | 12275.1 | 18449.7 | 22787.8 | 0 | 25.4 | 13.9 | PASS |

## 5. M2: Multi-Worker `SO_REUSEPORT` Scaling (`w = 4` vs `w = 1` & Multi-Core Runtimes)

### 5.1 Concurrency `c = 64` (`w = 4`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 217,117.8 | 21.7 | 1215.8 | 6460.4 | 0 | 0.6 | 4.0 | PASS |
| Proteus vm (M2, w=4) | proteus-interp | 171,148.8 | 163.9 | 1537.7 | 3487.3 | 0 | 7.2 | 40.9 | PASS |
| Proteus tiered (M2, w=4) | proteus-interp | 169,068.5 | 160.0 | 1534.3 | 4105.0 | 0 | 10.1 | 74.5 | PASS |
| Proteus cng (M2, w=4) | proteus-interp | 166,031.1 | 153.6 | 1498.1 | 4221.7 | 0 | 51.2 | 69.9 | PASS |
| Go 1.22.2 (goroutine) | external | 165,210.5 | 260.8 | 968.0 | 2457.2 | 0 | 2.5 | 10.4 | PASS |
| Proteus AOT ELF (M2, w=4) | proteus-aot | 163,553.9 | 160.7 | 1638.9 | 3537.3 | 0 | 6.3 | 43.8 | PASS |
| Proteus cng (M2) | proteus-interp | 105,076.5 | 573.9 | 953.6 | 1242.7 | 0 | 41.5 | 31.1 | PASS |
| Proteus tiered (M2) | proteus-interp | 104,764.2 | 577.2 | 954.4 | 1291.2 | 0 | 4.7 | 31.6 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 101,919.2 | 596.6 | 978.0 | 1293.2 | 0 | 0.9 | 23.4 | PASS |
| Proteus vm (M2) | proteus-interp | 101,897.2 | 597.2 | 1021.7 | 1311.0 | 0 | 1.9 | 23.7 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 85,298.9 | 605.8 | 1749.7 | 3708.6 | 0 | 108.5 | 57.1 | PASS |
| Python 3.12.3 (selectors) | external | 83,038.4 | 695.0 | 1318.1 | 1789.4 | 0 | 27.3 | 13.2 | PASS |

### 5.2 Concurrency `c = 256` (`w = 4`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 194,154.1 | 22.4 | 8635.0 | 22016.0 | 0 | 0.6 | 6.3 | PASS |
| Go 1.22.2 (goroutine) | external | 175,152.0 | 1024.5 | 4622.9 | 7938.4 | 0 | 1.8 | 11.1 | PASS |
| Proteus vm (M2, w=4) | proteus-interp | 168,905.1 | 756.0 | 5297.4 | 8723.5 | 0 | 8.1 | 70.3 | PASS |
| Proteus tiered (M2, w=4) | proteus-interp | 168,418.0 | 810.5 | 5358.0 | 8989.4 | 0 | 10.2 | 104.3 | PASS |
| Proteus cng (M2, w=4) | proteus-interp | 168,297.3 | 820.6 | 5190.1 | 8887.6 | 0 | 43.5 | 99.9 | PASS |
| Proteus AOT ELF (M2, w=4) | proteus-aot | 162,773.2 | 840.9 | 5336.2 | 9067.0 | 0 | 6.3 | 77.5 | PASS |
| Proteus tiered (M2) | proteus-interp | 100,477.1 | 2423.2 | 4342.2 | 5383.2 | 0 | 4.6 | 32.2 | PASS |
| Proteus cng (M2) | proteus-interp | 100,192.6 | 2398.2 | 4296.9 | 5485.2 | 0 | 36.1 | 31.9 | PASS |
| Proteus vm (M2) | proteus-interp | 98,093.9 | 2475.8 | 4473.5 | 5444.5 | 0 | 1.6 | 24.4 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 94,867.1 | 2552.6 | 4584.0 | 5556.4 | 0 | 1.1 | 24.1 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 83,500.0 | 2781.7 | 6608.9 | 9170.3 | 0 | 119.0 | 74.1 | PASS |
| Python 3.12.3 (selectors) | external | 76,665.7 | 3085.4 | 5765.1 | 7479.9 | 0 | 25.2 | 13.5 | PASS |

### 5.3 Concurrency `c = 1000` (`w = 4`)

| Target | Engine Kind | Req/s (Median) | p50 (us) | p95 (us) | p99 (us) | Errors | Startup (ms) | Peak RSS (MiB) | Status |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| Rust 1.75.0 (std::thread) | external | 199,291.2 | 19.5 | 29178.5 | 52192.0 | 0 | 0.6 | 16.0 | PASS |
| Go 1.22.2 (goroutine) | external | 164,194.1 | 5105.7 | 14148.9 | 20456.5 | 0 | 1.8 | 23.1 | PASS |
| Proteus tiered (M2, w=4) | proteus-interp | 152,800.6 | 5805.6 | 14821.0 | 23710.9 | 0 | 10.0 | 127.8 | PASS |
| Proteus vm (M2, w=4) | proteus-interp | 151,676.2 | 6052.2 | 14590.4 | 21276.6 | 0 | 7.1 | 96.2 | PASS |
| Proteus cng (M2, w=4) | proteus-interp | 149,430.7 | 6188.8 | 14789.0 | 22715.1 | 0 | 47.7 | 120.2 | PASS |
| Proteus AOT ELF (M2, w=4) | proteus-aot | 145,705.5 | 6167.6 | 15103.3 | 23287.7 | 0 | 6.3 | 99.6 | PASS |
| Proteus cng (M2) | proteus-interp | 84,727.4 | 11459.6 | 16109.9 | 18853.8 | 0 | 78.7 | 34.5 | PASS |
| Proteus tiered (M2) | proteus-interp | 82,459.2 | 11694.6 | 17352.5 | 20734.9 | 0 | 4.7 | 35.0 | PASS |
| Proteus vm (M2) | proteus-interp | 82,349.6 | 11897.6 | 16341.7 | 19782.1 | 0 | 1.7 | 27.0 | PASS |
| Proteus AOT ELF (M2) | proteus-aot | 80,969.2 | 12037.8 | 16810.5 | 19532.8 | 0 | 0.8 | 26.8 | PASS |
| Erlang OTP 25 (BEAM spawn) | external | 78,783.7 | 11428.9 | 24997.8 | 33424.5 | 0 | 116.8 | 111.3 | PASS |
| Python 3.12.3 (selectors) | external | 77,812.1 | 12275.1 | 18449.7 | 22787.8 | 0 | 25.4 | 13.9 | PASS |

## 6. Observations
- All targets ran against the identical compiled loopback driver (`loadgen`) using standard library networking primitives only.
- Proteus M2 uses non-blocking SRFI 106 sockets (`O_NONBLOCK` + `-EAGAIN` automatic fiber park via persistent demand-driven `EPOLLET` `epoll`) and SRFI 18 M:1 cooperative green threads with a single pre-allocated 256-event `epoll` buffer, O(1) FD waiter/ready tables, `sys-close` automatic unregistration, and an O(1)-depth root scheduler trampoline.
- Multi-worker Proteus M2 (`--workers N`, Issue #1131) preforks `N` Share-Nothing worker processes bound via `SO_REUSEPORT` with kernel load balancing, independent per-worker STW GC & `epoll` loops, `PR_SET_PDEATHSIG` orphan protection, and `signalfd4` lifecycle control. Peak RSS for multi-worker runs reports the summed process-tree `VmHWM` across master and all worker processes.
- Peak RSS (`VmHWM`), cold startup-to-`LISTENING` latency, aggregated throughput (req/s), p50/p95/p99 latency percentiles, and error counts are reported.
- To reproduce: `python3 benchmarks/network/run_network_bench.py` (artifacts placed strictly inside `build/bench_net/`).
