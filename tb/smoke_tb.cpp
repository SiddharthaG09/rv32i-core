// smoke_tb.cpp
// Minimal Verilator C++ harness proving the toolchain flow: clock the
// smoke_top, wait for `done`, and check the cycle count. Exit code is the
// pass/fail signal (0 = pass) so `make` can gate on it.

#include <cstdio>
#include <cstdlib>
#include "Vsmoke_top.h"
#include "verilated.h"

static const unsigned kLimit = 10;

static void tick(Vsmoke_top* dut, vluint64_t& time) {
  dut->clk = 0;
  dut->eval();
  time++;
  dut->clk = 1;
  dut->eval();
  time++;
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  Vsmoke_top* dut = new Vsmoke_top;

  vluint64_t time = 0;

  // Reset for two cycles.
  dut->rst_n = 0;
  tick(dut, time);
  tick(dut, time);
  dut->rst_n = 1;

  // Run until done or a generous timeout.
  unsigned cycles = 0;
  const unsigned kTimeout = 1000;
  while (!dut->done && cycles < kTimeout) {
    tick(dut, time);
    cycles++;
  }

  int rc = 0;
  if (!dut->done) {
    std::printf("[smoke] FAIL: never asserted done within %u cycles\n", kTimeout);
    rc = 1;
  } else if (dut->count != kLimit) {
    std::printf("[smoke] FAIL: count=%u expected=%u\n", dut->count, kLimit);
    rc = 1;
  } else {
    std::printf("[smoke] PASS: done at count=%u\n", dut->count);
  }

  dut->final();
  delete dut;
  return rc;
}
