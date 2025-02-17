// lockstep.h
// Lockstep comparison between a DUT commit and the golden ISS retirement.
//
// The testbench samples the core's commit_* outputs for each retired
// instruction, builds a Commit, and calls check() which steps the ISS one
// instruction and compares architectural effects. Any mismatch prints a full
// diff and returns false; the harness aborts the program on the first one.

#ifndef RV32I_TB_LOCKSTEP_H
#define RV32I_TB_LOCKSTEP_H

#include <cstdint>
#include <cstdio>
#include "iss.h"

namespace tb {

// What the DUT reports for one committed instruction.
struct Commit {
  uint32_t pc = 0;
  uint32_t instr = 0;
  bool     reg_we = false;
  uint8_t  rd = 0;
  uint32_t rd_val = 0;
  bool     mem_read = false;
  bool     mem_write = false;
  uint32_t mem_addr = 0;
};

class Lockstep {
 public:
  explicit Lockstep(iss::Iss* model) : iss_(model) {}

  uint64_t retired() const { return retired_; }

  // Step the ISS by one and compare against the DUT commit. Returns true on
  // match. On mismatch, prints a diff and returns false.
  bool check(const Commit& c) {
    iss::Retire r = iss_->step();
    ++retired_;

    bool ok = true;
    auto fail = [&](const char* what, uint32_t dut, uint32_t iss) {
      if (ok) {
        std::printf("\n[LOCKSTEP MISMATCH] after %llu retired, at DUT pc=0x%08x "
                    "instr=0x%08x\n",
                    static_cast<unsigned long long>(retired_), c.pc, c.instr);
      }
      std::printf("  %-12s DUT=0x%08x  ISS=0x%08x\n", what, dut, iss);
      ok = false;
    };

    // Program counter of the retiring instruction must agree.
    if (c.pc != r.pc) fail("pc", c.pc, r.pc);

    // The fetched instruction word must agree (catches I-fetch/PC bugs).
    if (c.instr != r.instr) fail("instr", c.instr, r.instr);

    // Register writeback: presence, target, and value.
    if (c.reg_we != r.reg_we) fail("reg_we", c.reg_we, r.reg_we);
    if (c.reg_we && r.reg_we) {
      if (c.rd != r.rd) fail("rd", c.rd, r.rd);
      if (c.rd_val != r.rd_val) fail("rd_val", c.rd_val, r.rd_val);
    }

    // Memory traffic: a load or store must match the model's access kind and
    // effective address.
    if (c.mem_read != r.mem_read) fail("mem_read", c.mem_read, r.mem_read);
    if (c.mem_write != r.mem_write) fail("mem_write", c.mem_write, r.mem_write);
    if ((c.mem_read || c.mem_write) && (r.mem_read || r.mem_write)) {
      if (c.mem_addr != r.mem_addr) fail("mem_addr", c.mem_addr, r.mem_addr);
    }

    return ok;
  }

  // True once the ISS reports halt for the last stepped instruction.
  bool halted() const { return halted_; }

  // Convenience: step the model once WITHOUT a DUT comparison (not normally
  // used; the DUT drives stepping via check()).
  void note_halt(bool h) { halted_ = h; }

 private:
  iss::Iss* iss_;
  uint64_t  retired_ = 0;
  bool      halted_ = false;
};

}  // namespace tb

#endif  // RV32I_TB_LOCKSTEP_H
