// fib.c -- iterative Fibonacci benchmark.
//
// Computes Fibonacci numbers in a loop (lots of dependent adds and a tight
// backward branch -- stresses ALU forwarding and branch handling). Returns a
// checksum so correctness is verified via the a0 self-check and lockstep.

#define N 30

static unsigned fib(unsigned n) {
  unsigned a = 0, b = 1;
  for (unsigned i = 0; i < n; ++i) {
    unsigned t = a + b;
    a = b;
    b = t;
  }
  return a;
}

int main(void) {
  unsigned sum = 0;
  for (unsigned k = 0; k < N; ++k) {
    sum += fib(k);
  }
  // sum of fib(0..29). Return low byte-ish checksum; exact value checked by
  // lockstep regardless. fib(30)=832040; sum_{0..29} fib = fib(31)-1 = 1346268.
  return (int)sum;
}
