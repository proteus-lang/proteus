package main

import (
	"bufio"
	"fmt"
	"net"
	"os"
	"strings"
	"time"
)

func buildResponse(status, body string, keepAlive bool) []byte {
	connHdr := "close"
	if keepAlive {
		connHdr = "keep-alive"
	}
	dateStr := time.Now().UTC().Format("Mon, 02 Jan 2006 15:04:05") + " GMT"
	hdr := fmt.Sprintf(
		"HTTP/1.1 %s\r\nDate: %s\r\nServer: Go-M2/0.1\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %d\r\nConnection: %s\r\n\r\n%s",
		status, dateStr, len(body), connHdr, body,
	)
	return []byte(hdr)
}

func serveHTTP(conn net.Conn) {
	defer conn.Close()
	if tc, ok := conn.(*net.TCPConn); ok {
		_ = tc.SetNoDelay(true)
	}
	br := bufio.NewReaderSize(conn, 4096)
	for {
		reqLine, err := br.ReadString('\n')
		if err != nil {
			return
		}
		reqLine = strings.TrimRight(reqLine, "\r\n")
		parts := strings.SplitN(reqLine, " ", 3)
		if len(parts) < 3 {
			_, _ = conn.Write(buildResponse("400 Bad Request", "Bad Request\n", false))
			return
		}
		method, target, version := parts[0], parts[1], parts[2]
		closeConn := version == "HTTP/1.0"
		for {
			line, err := br.ReadString('\n')
			if err != nil {
				return
			}
			trimmed := strings.TrimRight(line, "\r\n")
			if trimmed == "" {
				break
			}
			lower := strings.ToLower(trimmed)
			if lower == "connection: close" {
				closeConn = true
			} else if lower == "connection: keep-alive" {
				closeConn = false
			}
		}
		keepAlive := !closeConn
		var resp []byte
		if method == "GET" && target == "/health" {
			resp = buildResponse("200 OK", "OK\n", keepAlive)
		} else if method == "GET" && target == "/" {
			resp = buildResponse("200 OK", "Hello from Go Concurrent HTTP/1.1 Server!\n", keepAlive)
		} else {
			resp = buildResponse("404 Not Found", "Not Found\n", keepAlive)
		}
		if _, err := conn.Write(resp); err != nil || !keepAlive {
			return
		}
	}
}

func main() {
	portArg := "0"
	if len(os.Args) > 1 {
		portArg = os.Args[1]
	}
	ln, err := net.Listen("tcp", "127.0.0.1:"+portArg)
	if err != nil {
		os.Exit(1)
	}
	defer ln.Close()
	addr := ln.Addr().(*net.TCPAddr)
	fmt.Printf("LISTENING %d\n", addr.Port)
	_ = os.Stdout.Sync()
	for {
		conn, err := ln.Accept()
		if err != nil {
			continue
		}
		go serveHTTP(conn)
	}
}
