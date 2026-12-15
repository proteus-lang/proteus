use std::env;
use std::io::{BufRead, BufReader, Write};
use std::net::{TcpListener, TcpStream};
use std::thread;
use std::time::{SystemTime, UNIX_EPOCH};

fn rfc9110_date() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs() as i64;
    let days = secs.div_euclid(86400);
    let rem = secs.rem_euclid(86400);
    let h = rem / 3600;
    let m = (rem % 3600) / 60;
    let s = rem % 60;
    let wd_idx = (days + 4).rem_euclid(7) as usize;
    let wdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
    let z = days + 719468;
    let era = if z >= 0 { z } else { z - 146096 } / 146097;
    let doe = (z - era * 146097) as u64;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let y = (yoe as i64) + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let mo = if mp < 10 { mp + 3 } else { mp - 9 };
    let yr = y + if mo <= 2 { 1 } else { 0 };
    let months = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ];
    format!(
        "{}, {:02} {} {:04} {:02}:{:02}:{:02} GMT",
        wdays[wd_idx], d, months[(mo - 1) as usize], yr, h, m, s
    )
}

fn build_response(status: &str, body: &str, keep_alive: bool) -> String {
    let conn = if keep_alive { "keep-alive" } else { "close" };
    format!(
        "HTTP/1.1 {}\r\nDate: {}\r\nServer: Rust-M2/0.1\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: {}\r\nConnection: {}\r\n\r\n{}",
        status,
        rfc9110_date(),
        body.len(),
        conn,
        body
    )
}

fn serve_http(stream: TcpStream) {
    let _ = stream.set_nodelay(true);
    let mut writer = match stream.try_clone() {
        Ok(w) => w,
        Err(_) => return,
    };
    let mut reader = BufReader::with_capacity(4096, stream);
    let mut line = String::new();
    loop {
        line.clear();
        match reader.read_line(&mut line) {
            Ok(0) | Err(_) => return,
            Ok(_) => {}
        }
        let req = line.trim_end_matches(&['\r', '\n'][..]).to_string();
        let mut parts = req.splitn(3, ' ');
        let method = parts.next().unwrap_or("");
        let target = parts.next().unwrap_or("");
        let version = parts.next().unwrap_or("");
        if version.is_empty() {
            let r = build_response("400 Bad Request", "Bad Request\n", false);
            let _ = writer.write_all(r.as_bytes());
            return;
        }
        let mut close_conn = version == "HTTP/1.0";
        loop {
            line.clear();
            match reader.read_line(&mut line) {
                Ok(0) | Err(_) => return,
                Ok(_) => {}
            }
            let h = line.trim_end_matches(&['\r', '\n'][..]);
            if h.is_empty() {
                break;
            }
            if h.eq_ignore_ascii_case("connection: close") {
                close_conn = true;
            } else if h.eq_ignore_ascii_case("connection: keep-alive") {
                close_conn = false;
            }
        }
        let keep_alive = !close_conn;
        let resp = if method == "GET" && target == "/health" {
            build_response("200 OK", "OK\n", keep_alive)
        } else if method == "GET" && target == "/" {
            build_response("200 OK", "Hello from Rust Concurrent HTTP/1.1 Server!\n", keep_alive)
        } else {
            build_response("404 Not Found", "Not Found\n", keep_alive)
        };
        if writer.write_all(resp.as_bytes()).is_err() || !keep_alive {
            return;
        }
    }
}

fn main() {
    let port = env::args().nth(1).unwrap_or_else(|| "0".to_string());
    let listener = TcpListener::bind(format!("127.0.0.1:{}", port)).expect("bind failed");
    let local_port = listener.local_addr().expect("local_addr failed").port();
    println!("LISTENING {}", local_port);
    let _ = std::io::stdout().flush();
    for conn in listener.incoming() {
        if let Ok(stream) = conn {
            let _ = thread::Builder::new()
                .stack_size(256 * 1024)
                .spawn(move || serve_http(stream));
        }
    }
}
