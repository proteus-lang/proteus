// Mini-C fixture 2: statically-bounded while loop accumulating sum(0..9) = 45
fn main(offset) {
  int i = 0;
  int acc = 0;
  while (i < 10) {
    acc = acc + i;
    i = i + 1;
  }
  return acc + offset;
}
