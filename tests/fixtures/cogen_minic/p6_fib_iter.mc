// Mini-C fixture 6: iterative fibonacci(10) = 55 + helper mix + dynamic arg
fn mix(a, b) {
  return a + b * 2;
}

fn main(k) {
  int a = 0;
  int b = 1;
  int i = 0;
  while (i < 10) {
    int next = a + b;
    a = b;
    b = next;
    i = i + 1;
  }
  return mix(a, k);
}
