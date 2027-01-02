// Mini-C fixture 4: fixed integer array with mutation and bounded loop sum
fn main(scale) {
  int w[4] = { 2, 5, 3, 7 };
  w[1] = 6;
  int i = 0;
  int total = 0;
  while (i < 4) {
    total = total + w[i];
    i = i + 1;
  }
  return total * scale;
}
