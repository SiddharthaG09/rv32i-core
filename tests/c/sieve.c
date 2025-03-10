// sieve.c -- Sieve of Eratosthenes benchmark.
//
// Marks composites in a boolean array up to LIMIT, then counts primes. Mixes
// nested loops, multiplies-by-addition strides, loads/stores, and many
// branches -- a broad workload for both cores. Returns the prime count, which
// lockstep + a0 verify.

#define LIMIT 512

static unsigned char is_composite[LIMIT];

int main(void) {
  for (unsigned i = 0; i < LIMIT; ++i) is_composite[i] = 0;

  for (unsigned p = 2; p * p < LIMIT; ++p) {
    if (!is_composite[p]) {
      for (unsigned m = p * p; m < LIMIT; m += p) {
        is_composite[m] = 1;
      }
    }
  }

  unsigned count = 0;
  for (unsigned i = 2; i < LIMIT; ++i) {
    if (!is_composite[i]) ++count;
  }
  // Number of primes below 512 is 97.
  return (int)count;
}
