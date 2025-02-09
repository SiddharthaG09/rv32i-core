// iss.h
// Golden-model instruction-set simulator for RV32I (user level).
//
// This is an INDEPENDENT reference implementation. It shares no source with the
// SystemVerilog RTL: the lockstep testbench steps this model in parallel with
// the DUT and compares architectural effects (PC, register writeback, memory
// traffic) after every retired instruction. Any divergence is a DUT bug.
//
// Scope (matches the project's fixed decisions): RV32I base only, no CSRs, no
// interrupts/exceptions. ECALL/EBREAK stop the model (test halt). FENCE and
// FENCE.I are NOPs. Memory is little-endian, byte addressable.
//
// Decoding here is written from the RISC-V unprivileged spec field layout
// directly; it deliberately does not reuse the RTL package constants.

#ifndef RV32I_ISS_H
#define RV32I_ISS_H

#include <cstdint>
#include <vector>
#include <string>

namespace iss {

// Description of the side effects of one retired instruction, used by the
// lockstep checker to cross-validate the DUT.
struct Retire {
  uint32_t pc = 0;          // address of the instruction that retired
  uint32_t instr = 0;       // the raw 32-bit instruction word
  uint32_t next_pc = 0;     // architectural PC after this instruction

  bool     reg_we = false;  // did it write a GPR? (x0 writes report false)
  uint8_t  rd = 0;          // destination register index (valid if reg_we)
  uint32_t rd_val = 0;      // value written to rd (valid if reg_we)

  bool     mem_read = false;   // performed a load
  bool     mem_write = false;  // performed a store
  uint32_t mem_addr = 0;       // effective byte address of the access
  uint32_t mem_wdata = 0;      // store data (word-aligned, sub-word in low bits)
  uint8_t  mem_size = 0;       // 1, 2, or 4 bytes
  uint32_t mem_rdata = 0;      // sign/zero-extended load result (valid if read)

  bool     halt = false;    // ECALL/EBREAK reached
};

class Iss {
 public:
  // `mem_words` is the size of the flat memory in 32-bit words. `reset_pc` is
  // the initial program counter.
  explicit Iss(uint32_t mem_words, uint32_t reset_pc = 0);

  // ---- Memory access (little-endian) ------------------------------------
  // The harness loads the program through these so the model and the DUT see
  // identical memory images.
  uint32_t load_word(uint32_t addr) const;
  void     store_word(uint32_t addr, uint32_t data);
  uint8_t  load_byte(uint32_t addr) const;

  // ---- Register / PC inspection -----------------------------------------
  uint32_t reg(unsigned i) const { return (i == 0) ? 0u : x_[i]; }
  uint32_t pc() const { return pc_; }
  void     set_pc(uint32_t v) { pc_ = v; }

  // Execute exactly one instruction from the current PC. Returns its effects.
  Retire step();

  // Convenience: total memory size in bytes.
  uint32_t mem_bytes() const {
    return static_cast<uint32_t>(mem_.size()) * 4u;
  }

 private:
  std::vector<uint32_t> mem_;  // word-indexed flat memory
  uint32_t x_[32];             // GPRs; x_[0] forced 0 on read
  uint32_t pc_;

  // Sub-word access helpers built on the word memory.
  uint16_t load_half(uint32_t addr) const;
  void store_byte(uint32_t addr, uint8_t v);
  void store_half(uint32_t addr, uint16_t v);

  static inline uint32_t sext(uint32_t v, unsigned bits) {
    const uint32_t m = 1u << (bits - 1);
    return (v ^ m) - m;  // sign-extend the low `bits` bits to 32
  }
};

}  // namespace iss

#endif  // RV32I_ISS_H
