from email.utils import formatdate
import socket
import sys


def build_response(status: str, body: bytes, keep_alive: bool) -> bytes:
    conn_str = "keep-alive" if keep_alive else "close"
    date_str = formatdate(usegmt=True)
    hdr = (
        f"HTTP/1.1 {status}\r\n"
        f"Date: {date_str}\r\n"
        f"Server: Python-M1/0.1\r\n"
        f"Content-Type: text/plain; charset=utf-8\r\n"
        f"Content-Length: {len(body)}\r\n"
        f"Connection: {conn_str}\r\n\r\n"
    ).encode("ascii")
    return hdr + body


def serve_http(conn: socket.socket) -> None:
    conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
    buf = b""
    while True:
        while b"\r\n\r\n" not in buf:
            chunk = conn.recv(4096)
            if not chunk:
                return
            buf += chunk
        idx = buf.index(b"\r\n\r\n")
        head = buf[:idx].decode("ascii", errors="replace")
        buf = buf[idx + 4 :]
        lines = head.split("\r\n")
        parts = lines[0].split(" ", 2)
        if len(parts) < 3:
            conn.sendall(build_response("400 Bad Request", b"Bad Request\n", False))
            return
        method, target, version = parts
        close_conn = version == "HTTP/1.0"
        for h in lines[1:]:
            hl = h.lower()
            if hl == "connection: close":
                close_conn = True
            elif hl == "connection: keep-alive":
                close_conn = False
        keep_alive = not close_conn
        if method == "GET" and target == "/health":
            resp = build_response("200 OK", b"OK\n", keep_alive)
        elif method == "GET" and target == "/":
            resp = build_response("200 OK", b"Hello from Python HTTP/1.1 Server!\n", keep_alive)
        else:
            resp = build_response("404 Not Found", b"Not Found\n", keep_alive)
        conn.sendall(resp)
        if not keep_alive:
            return


def main() -> None:
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 0
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("127.0.0.1", port))
    srv.listen(128)
    actual_port = srv.getsockname()[1]
    print(f"LISTENING {actual_port}", flush=True)
    while True:
        conn, _ = srv.accept()
        try:
            serve_http(conn)
        except OSError:
            pass
        finally:
            conn.close()


if __name__ == "__main__":
    main()
