use std::env;
use std::io::{Read, Write};
use std::net::{TcpListener, TcpStream};

fn serve_client(mut stream: TcpStream) {
    let _ = stream.set_nodelay(true);
    let mut buf = [0u8; 4096];
    loop {
        match stream.read(&mut buf) {
            Ok(0) | Err(_) => return,
            Ok(n) => {
                if stream.write_all(&buf[..n]).is_err() {
                    return;
                }
            }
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
            serve_client(stream);
        }
    }
}
