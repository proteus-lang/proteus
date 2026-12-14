package main

import (
	"fmt"
	"io"
	"net"
	"os"
)

func serveClient(conn net.Conn) {
	defer conn.Close()
	if tc, ok := conn.(*net.TCPConn); ok {
		_ = tc.SetNoDelay(true)
	}
	buf := make([]byte, 4096)
	for {
		n, err := conn.Read(buf)
		if n > 0 {
			if _, werr := conn.Write(buf[:n]); werr != nil {
				return
			}
		}
		if err != nil {
			if err != io.EOF {
				return
			}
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
		serveClient(conn)
	}
}
