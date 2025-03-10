// memcpy.c -- byte/word copy benchmark.
//
// Fills a source buffer, copies it to a destination, and checksums the result.
// Heavy on loads and stores (and the load-use hazard when a loaded value feeds
// the next store/compute), plus address-increment dependency chains. Returns a
// checksum verified by lockstep + a0.

#define LEN 256

static unsigned char src[LEN];
static unsigned char dst[LEN];

// A simple word-at-a-time copy with a byte tail (LEN is a multiple of 4 here).
static void word_copy(unsigned char* d, const unsigned char* s, unsigned n) {
  unsigned* dw = (unsigned*)d;
  const unsigned* sw = (const unsigned*)s;
  unsigned words = n >> 2;
  for (unsigned i = 0; i < words; ++i) {
    dw[i] = sw[i];
  }
}

int main(void) {
  // Initialize source with a deterministic pattern.
  for (unsigned i = 0; i < LEN; ++i) {
    src[i] = (unsigned char)(i * 7 + 3);
  }
  // Copy and checksum.
  word_copy(dst, src, LEN);

  unsigned sum = 0;
  for (unsigned i = 0; i < LEN; ++i) {
    sum += dst[i];
  }
  return (int)sum;
}
