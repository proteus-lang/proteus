from email.utils import formatdate
import selectors
import socket
import sys
import time

_cached_sec = -1
_cached_date = ""


def get_date_str() -> str:
    global _cached_sec, _cached_date
    sec = int(time.time())
    if sec != _cached_sec:
        _cached_sec = sec
        _cached_date = formatdate(timeval=sec, usegmt=True)
    return _cached_date


def build_response(status: str, body: bytes, keep_alive: bool) -> bytes:
    conn_str = "keep-alive" if keep_alive else "close"
    date_str = get_date_str()
    hdr = (
        f"HTTP/1.1 {status}\r\n"
        f"Date: {date_str}\r\n"
        f"Server: Python-M2/0.1\r\n"
        f"Content-Type: text/plain; charset=utf-8\r\n"
        f"Content-Length: {len(body)}\r\n"
        f"Connection: {conn_str}\r\n\r\n"
    ).encode("ascii")
    return hdr + body


class ConnState:
    __slots__ = ("sock", "inbuf", "outbuf", "close_after_send")

    def __init__(self, sock: socket.socket) -> None:
        self.sock = sock
        self.inbuf = bytearray()
        self.outbuf = bytearray()
        self.close_after_send = False


def close_conn(sel: selectors.BaseSelector, st: ConnState) -> None:
    try:
        sel.unregister(st.sock)
    except Exception:
        pass
    try:
        st.sock.close()
    except OSError:
        pass


def process_requests(st: ConnState) -> None:
    while True:
        idx = st.inbuf.find(b"\r\n\r\n")
        if idx < 0:
            return
        head = bytes(st.inbuf[:idx]).decode("ascii", errors="replace")
        del st.inbuf[: idx + 4]
        lines = head.split("\r\n")
        parts = lines[0].split(" ", 2)
        if len(parts) < 3:
            st.outbuf.extend(build_response("400 Bad Request", b"Bad Request\n", False))
            st.close_after_send = True
            return
        method, target, version = parts
        want_close = version == "HTTP/1.0"
        for h in lines[1:]:
            hl = h.lower()
            if hl == "connection: close":
                want_close = True
            elif hl == "connection: keep-alive":
                want_close = False
        keep_alive = not want_close
        if method == "GET" and target == "/health":
            resp = build_response("200 OK", b"OK\n", keep_alive)
        elif method == "GET" and target == "/":
            resp = build_response("200 OK", b"Hello from Python Concurrent HTTP/1.1 Server!\n", keep_alive)
        else:
            resp = build_response("404 Not Found", b"Not Found\n", keep_alive)
        st.outbuf.extend(resp)
        if not keep_alive:
            st.close_after_send = True
            return


def main() -> None:
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 0
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.setblocking(False)
    srv.bind(("127.0.0.1", port))
    srv.listen(4096)
    actual_port = srv.getsockname()[1]
    print(f"LISTENING {actual_port}", flush=True)

    sel = selectors.DefaultSelector()
    sel.register(srv, selectors.EVENT_READ, data=None)

    while True:
        for key, mask in sel.select():
            if key.data is None:
                while True:
                    try:
                        conn, _ = srv.accept()
                    except BlockingIOError:
                        break
                    except OSError:
                        break
                    conn.setblocking(False)
                    try:
                        conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                    except OSError:
                        pass
                    st = ConnState(conn)
                    sel.register(conn, selectors.EVENT_READ, data=st)
                continue

            st = key.data
            if mask & selectors.EVENT_READ:
                try:
                    chunk = st.sock.recv(4096)
                except BlockingIOError:
                    chunk = None
                except OSError:
                    close_conn(sel, st)
                    continue
                if chunk == b"":
                    close_conn(sel, st)
                    continue
                if chunk:
                    st.inbuf.extend(chunk)
                    process_requests(st)
                    if st.outbuf:
                        try:
                            sent = st.sock.send(st.outbuf)
                            if sent > 0:
                                del st.inbuf[:0]
                                del st.outbuf[:sent]
                        except BlockingIOError:
                            pass
                        except OSError:
                            close_conn(sel, st)
                            continue
                    if st.close_after_send and not st.outbuf:
                        close_conn(sel, st)
                        continue
                    want_mask = selectors.EVENT_READ | (selectors.EVENT_WRITE if st.outbuf else 0)
                    sel.modify(st.sock, want_mask, data=st)
            if mask & selectors.EVENT_WRITE:
                if st.outbuf:
                    try:
                        sent = st.sock.send(st.outbuf)
                        if sent > 0:
                            del st.outbuf[:sent]
                    except BlockingIOError:
                        pass
                    except OSError:
                        close_conn(sel, st)
                        continue
                if st.close_after_send and not st.outbuf:
                    close_conn(sel, st)
                    continue
                if not st.outbuf:
                    sel.modify(st.sock, selectors.EVENT_READ, data=st)


if __name__ == "__main__":
    main()
