// tb_pipeline.cpp
// Lockstep testbench for the 5-stage pipelined RV32I core.
//
// Usage: tb_pipeline <program.hex> [max_instrs] [--selfcheck]
//
// Same contract as tb_single (loads a Verilog-hex image into a flat memory
// backing the DUT's combinational ports and into the golden ISS, compares
// every retired instruction), but for the pipeline the commit point is the WB
// stage: instructions retire several cycles after fetch and at most one per
// cycle. The TB drives instruction fetch from the IF-stage PC and data access
// from the MEM-stage address every cycle; stores commit on the clock edge.

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

#include "Vcore_pipeline.h"
#include "verilated.h"
#include "memory.h"
#include "iss.h"
#include "lockstep.h"

static const uint32_t kMemBytes = 64 * 1024;

static void present_mem(Vcore_pipeline* dut, const tb::Memory& mem) {
  // Settle so imem_addr (IF PC) and dmem_addr/dmem_re (MEM stage) are valid.
  dut->imem_rdata = mem.read_word(dut->imem_addr);
  dut->eval();
  dut->imem_rdata = mem.read_word(dut->imem_addr);
  dut->dmem_rdata = dut->dmem_re ? mem.read_word(dut->dmem_addr) : 0u;
  dut->eval();
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);

  std::string hex_path;
  uint64_t max_instrs = 2'000'000ULL;
  bool selfcheck = false;
  for (int i = 1; i < argc; ++i) {
    std::string arg = argv[i];
    if (arg == "--selfcheck") selfcheck = true;
    else if (hex_path.empty()) hex_path = arg;
    else max_instrs = std::strtoull(arg.c_str(), nullptr, 0);
  }
  if (hex_path.empty()) {
    std::fprintf(stderr, "usage: %s <program.hex> [max_instrs] [--selfcheck]\n",
                 argv[0]);
    return 2;
  }

  tb::Memory mem(kMemBytes);
  if (!mem.load_verilog_hex(hex_path)) return 2;

  iss::Iss model(kMemBytes / 4, 0);
  for (uint32_t a = 0; a < kMemBytes; a += 4) model.store_word(a, mem.read_word(a));

  Vcore_pipeline* dut = new Vcore_pipeline;
  tb::Lockstep lock(&model);
  uint32_t dut_x[32] = {0};

  // Reset.
  dut->rst_n = 0;
  dut->clk = 0;
  present_mem(dut, mem);
  dut->clk = 1; dut->eval();
  dut->clk = 0; dut->eval();
  dut->rst_n = 1;

  int rc = 0;
  bool halted = false;
  uint64_t cycles = 0;
  // The pipeline retires at most one instruction/cycle; allow generous slack
  // for fill/stall/flush bubbles on top of the instruction cap.
  const uint64_t kCycleCap = max_instrs * 8 + 1000;

  while (cycles++ < kCycleCap) {
    dut->clk = 0;
    present_mem(dut, mem);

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
        std::printf("[tb_pipeline] FAIL at retire %llu\n",
                    static_cast<unsigned long long>(lock.retired()));
        rc = 1;
        break;
      }
      if (c.reg_we && c.rd != 0) dut_x[c.rd] = c.rd_val;
      if (is_system) { halted = true; }
    }

    // Apply a store presented by the MEM stage this cycle (sync write on edge).
    if (dut->dmem_we) {
      mem.write_word(dut->dmem_addr, dut->dmem_wdata,
                     static_cast<uint8_t>(dut->dmem_wstrb));
    }

    if (halted) break;

    dut->clk = 1;
    dut->eval();
  }

  if (rc == 0) {
    if (!halted) {
      std::printf("[tb_pipeline] FAIL: no halt within %llu cycles\n",
                  static_cast<unsigned long long>(kCycleCap));
      rc = 1;
    } else {
      const uint32_t a0 = dut_x[10];
      if (selfcheck && a0 != 0) {
        std::printf("[tb_pipeline] FAIL: self-test a0=0x%08x (test #%u)\n",
                    a0, a0 >> 1);
        rc = 1;
      } else {
        const uint64_t ni = lock.retired();
        std::printf("[tb_pipeline] PASS: %llu instructions, halted; a0=0x%08x\n",
                    static_cast<unsigned long long>(ni), a0);
        // Machine-readable CPI line (parsed by the cpi harness). `cycles`
        // counts every clock edge from reset to halt, including pipeline fill.
        std::printf("CPI pipeline instrs=%llu cycles=%llu cpi=%.4f\n",
                    static_cast<unsigned long long>(ni),
                    static_cast<unsigned long long>(cycles),
                    ni ? static_cast<double>(cycles) / static_cast<double>(ni)
                       : 0.0);
      }
    }
  }

  dut->final();
  delete dut;
  return rc;
}
