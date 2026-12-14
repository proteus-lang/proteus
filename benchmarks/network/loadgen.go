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
	"time"
)

type BenchResult struct {
	Requests  int     `json:"requests"`
	ElapsedS  float64 `json:"elapsed_s"`
	ReqPerSec float64 `json:"req_per_sec"`
	P50Us     float64 `json:"p50_us"`
	P95Us     float64 `json:"p95_us"`
	P99Us     float64 `json:"p99_us"`
	Errors    int     `json:"errors"`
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

func doHTTP(conn net.Conn, br *bufio.Reader, reqBytes []byte) error {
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
	body := make([]byte, contentLen)
	if _, err := io.ReadFull(br, body); err != nil {
		return err
	}
	if !bytes.Equal(body, []byte("OK\n")) {
		return fmt.Errorf("unexpected body: %q", string(body))
	}
	return nil
}

func main() {
	mode := flag.String("mode", "tcp-echo", "tcp-echo or http")
	addr := flag.String("addr", "127.0.0.1:8080", "target host:port")
	warmupMs := flag.Int("warmup-ms", 300, "warmup duration in ms")
	durationMs := flag.Int("duration-ms", 1000, "measurement duration in ms")
	payloadBytes := flag.Int("payload-bytes", 64, "tcp-echo payload bytes")
	flag.Parse()

	conn, err := net.DialTimeout("tcp", *addr, 5*time.Second)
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
	if *mode == "tcp-echo" {
		echoReq = bytes.Repeat([]byte("A"), *payloadBytes)
		echoResp = make([]byte, *payloadBytes)
	} else if *mode == "http" {
		httpReq = []byte(fmt.Sprintf("GET /health HTTP/1.1\r\nHost: %s\r\nConnection: keep-alive\r\n\r\n", *addr))
		br = bufio.NewReaderSize(conn, 8192)
	} else {
		fmt.Fprintf(os.Stderr, "unknown mode: %s\n", *mode)
		os.Exit(1)
	}

	step := func() error {
		if *mode == "tcp-echo" {
			return doEcho(conn, echoReq, echoResp)
		}
		return doHTTP(conn, br, httpReq)
	}

	if *warmupMs > 0 {
		wEnd := time.Now().Add(time.Duration(*warmupMs) * time.Millisecond)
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
	deadline := start.Add(time.Duration(*durationMs) * time.Millisecond)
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
		Requests:  len(latencies),
		ElapsedS:  elapsed,
		ReqPerSec: float64(len(latencies)) / elapsed,
		P50Us:     percentile(latencies, 0.50),
		P95Us:     percentile(latencies, 0.95),
		P99Us:     percentile(latencies, 0.99),
		Errors:    errors,
	}
	b, _ := json.Marshal(res)
	fmt.Println(string(b))
	if errors > 0 || len(latencies) == 0 {
		os.Exit(1)
	}
}
