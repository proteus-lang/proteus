// Mini-C fixture 1: locals + nested if/else + arithmetic
fn main(x) {
  int a = 12;
  int b = 5;
  if (x > 0) {
    if (x > 5) {
      return (x + b) * 3 + a;
    } else {
      return x * b + a;
    }
  } else {
    return (0 - x) * 4 + 2;
  }
}
