// tb_random.cpp
// Constrained-random lockstep testbench. Generates a legal RV32I instruction
// stream (see rand_gen.h), runs it on the DUT and the golden ISS in lockstep,
// and checks every retired instruction. On ANY mismatch the failing seed is
// printed so the exact stream can be reproduced.
//
// Usage: tb_random [--seed S] [--code N] [--max M]
//   --seed S : RNG seed (default: time-based, printed at start)
//   --code N : number of generated instructions (default 120000)
//   --max  M : safety cap on executed instructions
//
// The same source builds against either core. The TB only touches the shared
// commit_* / memory-port interface, which both cores expose identically. Select
// the DUT with -DDUT_SINGLE or -DDUT_PIPELINE at compile time.

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <string>

#if defined(DUT_PIPELINE)
  #include "Vcore_pipeline.h"
  using Dut = Vcore_pipeline;
  static const char* kCoreName = "pipeline";
#else
  #include "Vcore_single.h"
  using Dut = Vcore_single;
  static const char* kCoreName = "single";
#endif

#include "verilated.h"
#include "memory.h"
#include "iss.h"
#include "lockstep.h"
#include "rand_gen.h"

// Present combinational memory read data; only fetch data on an asserted load.
static void present_mem(Dut* dut, const tb::Memory& mem) {
  dut->imem_rdata = mem.read_word(dut->imem_addr);
  dut->eval();
  dut->imem_rdata = mem.read_word(dut->imem_addr);
  dut->dmem_rdata = dut->dmem_re ? mem.read_word(dut->dmem_addr) : 0u;
  dut->eval();
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);

  uint64_t seed = static_cast<uint64_t>(std::time(nullptr)) ^ 0x9e3779b97f4a7c15ULL;
  uint32_t code_words = 120000;
  uint64_t max_instrs = 0;  // 0 => derive from code size

  for (int i = 1; i < argc; ++i) {
    std::string a = argv[i];
    if (a == "--seed" && i + 1 < argc) seed = std::strtoull(argv[++i], nullptr, 0);
    else if (a == "--code" && i + 1 < argc) code_words = std::strtoul(argv[++i], nullptr, 0);
    else if (a == "--max" && i + 1 < argc) max_instrs = std::strtoull(argv[++i], nullptr, 0);
  }
  if (max_instrs == 0) max_instrs = static_cast<uint64_t>(code_words) + 16;

  tb::RandGen::Config cfg;
  cfg.code_words = code_words;
  tb::RandGen gen(seed, cfg);

  const uint32_t mem_bytes = gen.required_bytes();
  tb::Memory mem(mem_bytes);
  gen.generate(mem);

  // Seed the ISS with the identical image.
  iss::Iss model(mem_bytes / 4, /*reset_pc=*/0);
  for (uint32_t addr = 0; addr < mem_bytes; addr += 4) {
    model.store_word(addr, mem.read_word(addr));
  }

  std::printf("[tb_random:%s] seed=0x%016llx code=%u mem=%uKiB\n",
              kCoreName, static_cast<unsigned long long>(seed), code_words,
              mem_bytes / 1024);

  Dut* dut = new Dut;
  tb::Lockstep lock(&model);

  // Reset.
  dut->rst_n = 0;
  dut->clk = 0;
  present_mem(dut, mem);
  dut->clk = 1; dut->eval();
  dut->clk = 0; dut->eval();
  dut->rst_n = 1;

  int rc = 0;
  uint64_t guard = 0;
  bool halted = false;
  const uint64_t kGuardMax = max_instrs * 4 + 1000;  // cycles, generous

  while (guard++ < kGuardMax) {
    dut->clk = 0;
    present_mem(dut, mem);

    bool stop = false;
    if (dut->commit_valid) {
      tb::Commit c;
      c.pc        = dut->commit_pc;
      c.instr     = dut->commit_instr;
      c.reg_we    = dut->commit_reg_we;
      c.rd        = dut->commit_rd;
      c.rd_val    = dut->commit_rd_val;
      c.mem_read  = dut->commit_mem_read;
      c.mem_write = dut->commit_mem_write;
      c.mem_addr  = dut->commit_mem_addr;

      const bool is_system = (c.instr & 0x7f) == 0x73;

      if (!lock.check(c)) {
        std::printf("[tb_random:%s] FAIL: seed=0x%016llx retire=%llu\n"
                    "  reproduce with: --seed 0x%016llx --code %u\n",
                    kCoreName, static_cast<unsigned long long>(seed),
                    static_cast<unsigned long long>(lock.retired()),
                    static_cast<unsigned long long>(seed), code_words);
        rc = 1;
        break;
      }
      if (is_system) { halted = true; stop = true; }
    }

    // Apply a store presented by the MEM stage THIS cycle, independent of
    // whether anything retires in WB. In the pipeline the store and the WB
    // commit are different instructions; gating the store on commit_valid
    // would silently drop stores on bubble cycles.
    if (dut->dmem_we) {
      mem.write_word(dut->dmem_addr, dut->dmem_wdata,
                     static_cast<uint8_t>(dut->dmem_wstrb));
    }

    if (stop) break;

    dut->clk = 1;
    dut->eval();
  }

  if (rc == 0) {
    if (!halted) {
      std::printf("[tb_random:%s] FAIL: no halt; guard=%llu seed=0x%016llx\n",
                  kCoreName, static_cast<unsigned long long>(guard),
                  static_cast<unsigned long long>(seed));
      rc = 1;
    } else {
      std::printf("[tb_random:%s] PASS: %llu instructions retired in lockstep "
                  "(seed=0x%016llx)\n",
                  kCoreName, static_cast<unsigned long long>(lock.retired()),
                  static_cast<unsigned long long>(seed));
    }
  }

  dut->final();
  delete dut;
  return rc;
}
