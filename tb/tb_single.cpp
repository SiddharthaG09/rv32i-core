// tb_single.cpp
// Lockstep testbench for the single-cycle RV32I core.
//
// Usage: tb_single <program.hex> [max_instrs]
//
// Loads the Verilog-hex image into a flat memory (backing the DUT's combinational
// memory ports) and into the golden ISS, then runs the core, comparing every
// committed instruction against the model. Exit code 0 = all retired
// instructions matched and the program halted via ECALL/EBREAK.
//
// Single-cycle timing: instruction and data reads are combinational; stores
// commit on the clock edge. Each iteration we settle the datapath with the
// memory read data, sample the commit, lockstep-check it, apply any store, then
// pulse the clock to advance PC and the register file.

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

#include "Vcore_single.h"
#include "verilated.h"
#include "memory.h"
#include "iss.h"
#include "lockstep.h"

static const uint32_t kMemBytes = 64 * 1024;  // matches link.ld RAM length

// Drive combinational memory read data into the DUT, then settle.
// The data port is only read when the core asserts dmem_re; for every other
// instruction dmem_addr is just the ALU result and may point anywhere, so we
// must not fetch from it. Instruction fetch always uses a valid PC.
static void present_mem(Vcore_single* dut, const tb::Memory& mem) {
  // First settle so imem_addr / dmem_re / dmem_addr are valid for this PC.
  dut->imem_rdata = mem.read_word(dut->imem_addr);
  dut->eval();
  // Now fetch instruction and (only if a load) data, then settle the result.
  dut->imem_rdata = mem.read_word(dut->imem_addr);
  dut->dmem_rdata = dut->dmem_re ? mem.read_word(dut->dmem_addr) : 0u;
  dut->eval();
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);

  // Parse: <program.hex> [max_instrs] [--selfcheck]
  // --selfcheck enforces the rv32ui pass/fail convention on a0 at halt; the
  // pure directed asm tests (which leave arbitrary register state) omit it.
  std::string hex_path;
  uint64_t max_instrs = 2'000'000ULL;
  bool selfcheck = false;
  for (int i = 1; i < argc; ++i) {
    std::string arg = argv[i];
    if (arg == "--selfcheck") {
      selfcheck = true;
    } else if (hex_path.empty()) {
      hex_path = arg;
    } else {
      max_instrs = std::strtoull(arg.c_str(), nullptr, 0);
    }
  }
  if (hex_path.empty()) {
    std::fprintf(stderr, "usage: %s <program.hex> [max_instrs] [--selfcheck]\n",
                 argv[0]);
    return 2;
  }

  // Shared program image: load into TB memory and the ISS.
  tb::Memory mem(kMemBytes);
  if (!mem.load_verilog_hex(hex_path)) return 2;

  iss::Iss model(kMemBytes / 4, /*reset_pc=*/0);
  for (uint32_t a = 0; a < kMemBytes; a += 4) {
    model.store_word(a, mem.read_word(a));
  }

  Vcore_single* dut = new Vcore_single;
  tb::Lockstep lock(&model);

  // DUT-side shadow register file, updated only from the core's commit stream
  // (never from the ISS). Used to check the rv32ui self-test result code in a0
  // independently of the golden model, so the suite has an ISS-independent
  // backstop in addition to lockstep.
  uint32_t dut_x[32] = {0};

  // Reset: hold rst_n low across a couple of edges.
  dut->rst_n = 0;
  dut->clk = 0;
  present_mem(dut, mem);
  dut->clk = 1; dut->eval();
  dut->clk = 0; dut->eval();
  dut->rst_n = 1;

  int rc = 0;
  uint64_t steps = 0;
  uint64_t cycles = 0;   // clock edges executed after reset (for CPI)
  bool halted = false;

  while (steps < max_instrs) {
    // Settle combinational datapath with current memory read data.
    dut->clk = 0;
    present_mem(dut, mem);

    if (dut->halted) { halted = true; break; }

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

      // Peek whether the ISS thinks this instruction halts (ECALL/EBREAK):
      // the DUT's `halted` asserts on the cycle AFTER, so detect via opcode.
      const bool is_system = (c.instr & 0x7f) == 0x73;

      if (!lock.check(c)) {
        std::printf("[tb_single] FAIL at retire %llu\n",
                    static_cast<unsigned long long>(lock.retired()));
        rc = 1;
        break;
      }
      ++steps;

      // Update the DUT shadow regfile from the commit (x0 never written).
      if (c.reg_we && c.rd != 0) dut_x[c.rd] = c.rd_val;

      if (is_system) { halted = true; }

      // Apply store synchronously: the core presents we/strb/data this cycle.
      if (dut->dmem_we) {
        mem.write_word(dut->dmem_addr, dut->dmem_wdata,
                       static_cast<uint8_t>(dut->dmem_wstrb));
      }
    }

    if (halted) break;

    // Clock edge: advance PC and commit the register write.
    dut->clk = 1;
    dut->eval();
    ++cycles;
  }

  if (rc == 0) {
    if (!halted) {
      std::printf("[tb_single] FAIL: program did not halt within %llu instrs\n",
                  static_cast<unsigned long long>(max_instrs));
      rc = 1;
    } else {
      // rv32ui self-test convention: a0 (x10) == 0 means pass; nonzero encodes
      // (failing_test_num << 1) | 1. Enforced from the DUT shadow regfile, so a
      // shared DUT/ISS bug that lockstep cannot see is still caught here.
      const uint32_t a0 = dut_x[10];
      if (selfcheck && a0 != 0) {
        std::printf("[tb_single] FAIL: self-test a0=0x%08x (test #%u failed)\n",
                    a0, a0 >> 1);
        rc = 1;
      } else {
        const uint64_t ni = lock.retired();
        std::printf("[tb_single] PASS: %llu instructions, halted; a0=0x%08x\n",
                    static_cast<unsigned long long>(ni), a0);
        // Machine-readable CPI line (parsed by the cpi harness).
        std::printf("CPI single instrs=%llu cycles=%llu cpi=%.4f\n",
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
