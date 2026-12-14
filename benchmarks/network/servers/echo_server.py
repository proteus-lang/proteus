import socket
import sys


def serve_client(conn: socket.socket) -> None:
    conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
    while True:
        data = conn.recv(4096)
        if not data:
            return
        conn.sendall(data)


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
            serve_client(conn)
        except OSError:
            pass
        finally:
            conn.close()


if __name__ == "__main__":
    main()
