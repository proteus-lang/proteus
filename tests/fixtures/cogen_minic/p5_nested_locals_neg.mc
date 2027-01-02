// Mini-C fixture 5: negatives, division, modulo, boolean logic, nested branches
fn main(x, y) {
  int base = 25;
  int q = base / 4;
  int r = base % 4;
  if (x < 0 && !(y == 0)) {
    return (0 - x) + q * 10 + r + y;
  } else {
    if (x == 0 || y < 0) {
      return base - r;
    } else {
      return x + y + q;
    }
  }
}
