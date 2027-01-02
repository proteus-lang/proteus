// Mini-C fixture 3: helper function calls inlined by specialization
fn square(v) {
  return v * v;
}

fn clamp_add(a, b) {
  if (a > b) {
    return a + 10;
  } else {
    return b + 2;
  }
}

fn main(x) {
  return square(x) + clamp_add(x, 4);
}
