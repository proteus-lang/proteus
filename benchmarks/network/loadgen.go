package main

import (
	"bufio"
	"bytes"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"net"
	"os"
	"sort"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

type BenchResult struct {
	Requests    int     `json:"requests"`
	Concurrency int     `json:"concurrency"`
	ElapsedS    float64 `json:"elapsed_s"`
	ReqPerSec   float64 `json:"req_per_sec"`
	P50Us       float64 `json:"p50_us"`
	P95Us       float64 `json:"p95_us"`
	P99Us       float64 `json:"p99_us"`
	Errors      int     `json:"errors"`
}

func percentile(sorted []int64, p float64) float64 {
	if len(sorted) == 0 {
		return 0
	}
	idx := int(float64(len(sorted)-1) * p)
	return float64(sorted[idx]) / 1000.0
}

func doEcho(conn net.Conn, req []byte, resp []byte) error {
	if _, err := conn.Write(req); err != nil {
		return err
	}
	if _, err := io.ReadFull(conn, resp); err != nil {
		return err
	}
	if !bytes.Equal(req, resp) {
		return fmt.Errorf("echo payload mismatch")
	}
	return nil
}

func doHTTP(conn net.Conn, br *bufio.Reader, reqBytes []byte, bodyBuf *[8]byte) error {
	if _, err := conn.Write(reqBytes); err != nil {
		return err
	}
	statusLine, err := br.ReadString('\n')
	if err != nil {
		return err
	}
	if !strings.HasPrefix(statusLine, "HTTP/1.1 200") {
		return fmt.Errorf("unexpected status: %q", strings.TrimSpace(statusLine))
	}
	contentLen := -1
	for {
		line, err := br.ReadString('\n')
		if err != nil {
			return err
		}
		trimmed := strings.TrimRight(line, "\r\n")
		if trimmed == "" {
			break
		}
		lower := strings.ToLower(trimmed)
		if strings.HasPrefix(lower, "content-length:") {
			val := strings.TrimSpace(trimmed[len("content-length:"):])
			n, err := strconv.Atoi(val)
			if err != nil {
				return err
			}
			contentLen = n
		}
	}
	if contentLen < 0 {
		return fmt.Errorf("missing Content-Length")
	}
	var body []byte
	if contentLen <= len(bodyBuf) {
		body = bodyBuf[:contentLen]
	} else {
		body = make([]byte, contentLen)
	}
	if _, err := io.ReadFull(br, body); err != nil {
		return err
	}
	if !bytes.Equal(body, []byte("OK\n")) {
		return fmt.Errorf("unexpected body: %q", string(body))
	}
	return nil
}

func runSingle(mode, addr string, warmupMs, durationMs, payloadBytes int) {
	conn, err := net.DialTimeout("tcp", addr, 5*time.Second)
	if err != nil {
		fmt.Fprintf(os.Stderr, "dial failed: %v\n", err)
		os.Exit(1)
	}
	defer conn.Close()
	if tc, ok := conn.(*net.TCPConn); ok {
		_ = tc.SetNoDelay(true)
	}

	var echoReq, echoResp []byte
	var httpReq []byte
	var br *bufio.Reader
	var bodyBuf [8]byte
	if mode == "tcp-echo" {
		echoReq = bytes.Repeat([]byte("A"), payloadBytes)
		echoResp = make([]byte, payloadBytes)
	} else {
		httpReq = []byte(fmt.Sprintf("GET /health HTTP/1.1\r\nHost: %s\r\nConnection: keep-alive\r\n\r\n", addr))
		br = bufio.NewReaderSize(conn, 8192)
	}

	step := func() error {
		if mode == "tcp-echo" {
			return doEcho(conn, echoReq, echoResp)
		}
		return doHTTP(conn, br, httpReq, &bodyBuf)
	}

	if warmupMs > 0 {
		wEnd := time.Now().Add(time.Duration(warmupMs) * time.Millisecond)
		for time.Now().Before(wEnd) {
			if err := step(); err != nil {
				fmt.Fprintf(os.Stderr, "warmup error: %v\n", err)
				os.Exit(1)
			}
		}
	}

	latencies := make([]int64, 0, 8192)
	errors := 0
	start := time.Now()
	deadline := start.Add(time.Duration(durationMs) * time.Millisecond)
	for len(latencies) == 0 || time.Now().Before(deadline) {
		t0 := time.Now()
		err := step()
		dt := time.Since(t0).Nanoseconds()
		if err != nil {
			errors++
			break
		}
		latencies = append(latencies, dt)
	}
	elapsed := time.Since(start).Seconds()
	sort.Slice(latencies, func(i, j int) bool { return latencies[i] < latencies[j] })

	res := BenchResult{
		Requests:    len(latencies),
		Concurrency: 1,
		ElapsedS:    elapsed,
		ReqPerSec:   float64(len(latencies)) / elapsed,
		P50Us:       percentile(latencies, 0.50),
		P95Us:       percentile(latencies, 0.95),
		P99Us:       percentile(latencies, 0.99),
		Errors:      errors,
	}
	enc, _ := json.Marshal(res)
	fmt.Println(string(enc))
}

func runConcurrent(mode, addr string, concurrency, warmupMs, durationMs, payloadBytes int) {
	httpReq := []byte(fmt.Sprintf("GET /health HTTP/1.1\r\nHost: %s\r\nConnection: keep-alive\r\n\r\n", addr))
	echoReq := bytes.Repeat([]byte("A"), payloadBytes)

	conns := make([]net.Conn, concurrency)
	dialSem := make(chan struct{}, 64)
	var dialWG sync.WaitGroup
	var errCount atomic.Int64

	for i := 0; i < concurrency; i++ {
		dialWG.Add(1)
		go func(idx int) {
			defer dialWG.Done()
			dialSem <- struct{}{}
			c, err := net.DialTimeout("tcp", addr, 10*time.Second)
			<-dialSem
			if err != nil {
				errCount.Add(1)
				return
			}
			if tc, ok := c.(*net.TCPConn); ok {
				_ = tc.SetNoDelay(true)
			}
			conns[idx] = c
		}(i)
	}
	dialWG.Wait()

	defer func() {
		for _, c := range conns {
			if c != nil {
				_ = c.Close()
			}
		}
	}()

	workersLats := make([][]int64, concurrency)

	if warmupMs > 0 {
		var warmWG sync.WaitGroup
		warmEnd := time.Now().Add(time.Duration(warmupMs) * time.Millisecond)
		for i := 0; i < concurrency; i++ {
			if conns[i] == nil {
				continue
			}
			warmWG.Add(1)
			go func(idx int) {
				defer warmWG.Done()
				c := conns[idx]
				var br *bufio.Reader
				var echoResp []byte
				var bodyBuf [8]byte
				if mode == "tcp-echo" {
					echoResp = make([]byte, payloadBytes)
				} else {
					br = bufio.NewReaderSize(c, 4096)
				}
				for time.Now().Before(warmEnd) {
					var err error
					if mode == "tcp-echo" {
						err = doEcho(c, echoReq, echoResp)
					} else {
						err = doHTTP(c, br, httpReq, &bodyBuf)
					}
					if err != nil {
						errCount.Add(1)
						_ = c.Close()
						conns[idx] = nil
						return
					}
				}
			}(i)
		}
		warmWG.Wait()
	}

	var measWG sync.WaitGroup
	start := time.Now()
	deadline := start.Add(time.Duration(durationMs) * time.Millisecond)
	for i := 0; i < concurrency; i++ {
		if conns[i] == nil {
			continue
		}
		measWG.Add(1)
		go func(idx int) {
			defer measWG.Done()
			c := conns[idx]
			var br *bufio.Reader
			var echoResp []byte
			var bodyBuf [8]byte
			if mode == "tcp-echo" {
				echoResp = make([]byte, payloadBytes)
			} else {
				br = bufio.NewReaderSize(c, 4096)
			}
			lats := make([]int64, 0, 256)
			for len(lats) == 0 || time.Now().Before(deadline) {
				t0 := time.Now()
				var err error
				if mode == "tcp-echo" {
					err = doEcho(c, echoReq, echoResp)
				} else {
					err = doHTTP(c, br, httpReq, &bodyBuf)
				}
				dt := time.Since(t0).Nanoseconds()
				if err != nil {
					errCount.Add(1)
					break
				}
				lats = append(lats, dt)
			}
			workersLats[idx] = lats
		}(i)
	}
	measWG.Wait()
	elapsed := time.Since(start).Seconds()

	totalReqs := 0
	for _, s := range workersLats {
		totalReqs += len(s)
	}
	allLats := make([]int64, 0, totalReqs)
	for _, s := range workersLats {
		allLats = append(allLats, s...)
	}
	sort.Slice(allLats, func(i, j int) bool { return allLats[i] < allLats[j] })

	res := BenchResult{
		Requests:    totalReqs,
		Concurrency: concurrency,
		ElapsedS:    elapsed,
		ReqPerSec:   float64(totalReqs) / elapsed,
		P50Us:       percentile(allLats, 0.50),
		P95Us:       percentile(allLats, 0.95),
		P99Us:       percentile(allLats, 0.99),
		Errors:      int(errCount.Load()),
	}
	enc, _ := json.Marshal(res)
	fmt.Println(string(enc))
}

func main() {
	mode := flag.String("mode", "tcp-echo", "tcp-echo or http")
	addr := flag.String("addr", "127.0.0.1:8080", "target host:port")
	concurrency := flag.Int("concurrency", 1, "number of concurrent keep-alive connections")
	warmupMs := flag.Int("warmup-ms", 300, "warmup duration in ms")
	durationMs := flag.Int("duration-ms", 1000, "measurement duration in ms")
	payloadBytes := flag.Int("payload-bytes", 64, "tcp-echo payload bytes")
	flag.Parse()

	if *mode != "tcp-echo" && *mode != "http" {
		fmt.Fprintf(os.Stderr, "unknown mode: %s\n", *mode)
		os.Exit(1)
	}
	if *concurrency <= 1 {
		runSingle(*mode, *addr, *warmupMs, *durationMs, *payloadBytes)
	} else {
		runConcurrent(*mode, *addr, *concurrency, *warmupMs, *durationMs, *payloadBytes)
	}
}
