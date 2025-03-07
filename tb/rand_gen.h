// rand_gen.h
// Constrained-random RV32I instruction-stream generator for the lockstep
// testbenches. It emits a flat program of legal RV32I instructions into a
// memory image; the DUT and the golden ISS then execute it in lockstep.
//
// SAFETY CONSTRAINTS (so a random stream can't escape memory or loop forever):
//   - Only legal RV32I opcodes are emitted.
//   - One register (x31, "MEMBASE") is initialized once to a safe data-region
//     pointer and never written again. Every load/store uses base = x31 with a
//     bounded, aligned positive immediate, so every effective address lands in
//     the reserved data region regardless of other register values.
//   - Control flow is FORWARD-ONLY and short: conditional branches and JAL use
//     small positive byte offsets (a few instructions). The stream therefore
//     always makes progress and terminates at the trailing ECALL. JALR and
//     backward branches are excluded here (data-dependent targets are hard to
//     bound); they are covered by the directed and rv32ui suites instead.
//   - Shift amounts and immediates are masked to legal ranges.
//
// These constraints still produce dense register dependencies (RAW chains,
// load-use, back-to-back producers/consumers) and frequent taken/not-taken
// branches -- exactly the hazard pressure the 5-stage pipeline must survive.

#ifndef RV32I_TB_RAND_GEN_H
#define RV32I_TB_RAND_GEN_H

#include <cstdint>
#include <random>
#include "memory.h"

namespace tb {

class RandGen {
 public:
  // Layout inside the modeled memory:
  //   [0, code_bytes)                 : generated instructions
  //   [data_base, data_base+data_sz)  : load/store scratch region
  struct Config {
    uint32_t code_words = 120000;  // instrs generated (one forward pass)
    uint32_t data_size  = 0x1000;  // scratch region size (power of two)
    // data_base is derived in the ctor: just above the code region, page
    // aligned, so the load/store scratch never overlaps code.
    uint32_t data_base  = 0;
  };

  RandGen(uint64_t seed, const Config& cfg) : rng_(seed), cfg_(cfg) {
    // Place the data region one 4 KiB page past the end of the code region.
    uint32_t code_end = cfg_.code_words * 4;
    cfg_.data_base = (code_end + 0x1000 + 0xFFF) & ~0xFFFu;
  }

  // Minimum memory the generated image needs (code + data + slack).
  uint32_t required_bytes() const {
    return cfg_.data_base + cfg_.data_size + 0x1000;
  }

  // Generate the program into `mem`. Returns the address of the entry point
  // (always 0). The image ends with an ECALL that halts the run.
  uint32_t generate(Memory& mem) {
    addr_ = 0;

    // Prologue: load MEMBASE (x31) with data_base via LUI+ADDI (exact). x31 is
    // never used as a destination afterwards, so the data pointer is stable.
    emit_li(mem, 31, cfg_.data_base);

    // Body: emit instructions until the code region is (nearly) full.
    const uint32_t body_end = cfg_.code_words * 4;
    while (addr_ + 4 < body_end) {
      emit_random(mem, body_end);
    }

    // Epilogue: ECALL to halt.
    put(mem, 0x00000073);
    return 0;
  }

 private:
  std::mt19937_64 rng_;
  Config          cfg_;
  uint32_t        addr_ = 0;

  uint32_t rnd(uint32_t lo, uint32_t hi) {  // inclusive
    std::uniform_int_distribution<uint32_t> d(lo, hi);
    return d(rng_);
  }
  uint32_t reg_any()    { return rnd(0, 31); }
  uint32_t reg_nomem()  { uint32_t r; do { r = rnd(0, 31); } while (r == 31); return r; }

  void put(Memory& mem, uint32_t word) {
    mem.write_word(addr_, word, 0xF);
    addr_ += 4;
  }

  // ---- instruction encoders (independent of the RTL) --------------------
  static uint32_t enc_r(uint32_t f7, uint32_t rs2, uint32_t rs1, uint32_t f3,
                        uint32_t rd, uint32_t op) {
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op;
  }
  static uint32_t enc_i(int32_t imm, uint32_t rs1, uint32_t f3, uint32_t rd,
                        uint32_t op) {
    return ((static_cast<uint32_t>(imm) & 0xfff) << 20) | (rs1 << 15) |
           (f3 << 12) | (rd << 7) | op;
  }
  static uint32_t enc_s(int32_t imm, uint32_t rs2, uint32_t rs1, uint32_t f3,
                        uint32_t op) {
    uint32_t u = static_cast<uint32_t>(imm) & 0xfff;
    return ((u >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) |
           ((u & 0x1f) << 7) | op;
  }
  static uint32_t enc_b(int32_t imm, uint32_t rs2, uint32_t rs1, uint32_t f3,
                        uint32_t op) {
    uint32_t u = static_cast<uint32_t>(imm);
    return (((u >> 12) & 1) << 31) | (((u >> 5) & 0x3f) << 25) | (rs2 << 20) |
           (rs1 << 15) | (f3 << 12) | (((u >> 1) & 0xf) << 8) |
           (((u >> 11) & 1) << 7) | op;
  }
  static uint32_t enc_u(uint32_t imm20, uint32_t rd, uint32_t op) {
    return (imm20 << 12) | (rd << 7) | op;
  }
  static uint32_t enc_j(int32_t imm, uint32_t rd, uint32_t op) {
    uint32_t u = static_cast<uint32_t>(imm);
    return (((u >> 20) & 1) << 31) | (((u >> 1) & 0x3ff) << 21) |
           (((u >> 11) & 1) << 20) | (((u >> 12) & 0xff) << 12) | (rd << 7) | op;
  }

  // Materialize a 32-bit constant into rd with LUI + ADDI (exact).
  void emit_li(Memory& mem, uint32_t rd, uint32_t val) {
    uint32_t hi = (val + 0x800) & 0xfffff000u;
    int32_t  lo = static_cast<int32_t>(val) - static_cast<int32_t>(hi);
    put(mem, enc_u(hi >> 12, rd, 0x37));        // LUI  rd, hi
    put(mem, enc_i(lo, rd, 0x0, rd, 0x13));     // ADDI rd, rd, lo
  }

  // ---- the random instruction chooser -----------------------------------
  void emit_random(Memory& mem, uint32_t body_end) {
    const uint32_t klass = rnd(0, 99);

    if (klass < 30) {
      // Reg-reg ALU (30%): add/sub/sll/slt/sltu/xor/srl/sra/or/and.
      static const uint32_t f3s[] = {0,0,1,2,3,4,5,5,6,7};
      uint32_t i = rnd(0, 9);
      uint32_t f3 = f3s[i];
      uint32_t f7 = 0;
      if ((i == 1) || (i == 7)) f7 = 0x20;  // SUB or SRA
      put(mem, enc_r(f7, reg_any(), reg_any(), f3, reg_nomem(), 0x33));
    } else if (klass < 60) {
      // Reg-imm ALU (30%): addi/slti/sltiu/xori/ori/andi/slli/srli/srai.
      uint32_t which = rnd(0, 8);
      int32_t imm = static_cast<int32_t>(rnd(0, 0xfff)) - 2048;  // [-2048,2047]
      uint32_t rd = reg_nomem(), rs1 = reg_any();
      switch (which) {
        case 0: put(mem, enc_i(imm, rs1, 0x0, rd, 0x13)); break;        // ADDI
        case 1: put(mem, enc_i(imm, rs1, 0x2, rd, 0x13)); break;        // SLTI
        case 2: put(mem, enc_i(imm, rs1, 0x3, rd, 0x13)); break;        // SLTIU
        case 3: put(mem, enc_i(imm, rs1, 0x4, rd, 0x13)); break;        // XORI
        case 4: put(mem, enc_i(imm, rs1, 0x6, rd, 0x13)); break;        // ORI
        case 5: put(mem, enc_i(imm, rs1, 0x7, rd, 0x13)); break;        // ANDI
        case 6: put(mem, enc_i(rnd(0,31), rs1, 0x1, rd, 0x13)); break;  // SLLI
        case 7: put(mem, enc_i(rnd(0,31), rs1, 0x5, rd, 0x13)); break;  // SRLI
        case 8: put(mem, enc_i((0x20<<5)|rnd(0,31), rs1, 0x5, rd, 0x13)); break; // SRAI
        default: break;
      }
    } else if (klass < 70) {
      // LUI / AUIPC (10%).
      if (rnd(0, 1)) put(mem, enc_u(rnd(0, 0xfffff), reg_nomem(), 0x37));   // LUI
      else           put(mem, enc_u(rnd(0, 0xfffff), reg_nomem(), 0x17));   // AUIPC
    } else if (klass < 85) {
      // Loads/stores (15%) -- base = MEMBASE(x31), bounded aligned offset.
      uint32_t sz = rnd(0, 2);  // 0=byte,1=half,2=word
      uint32_t off = rnd(0, (cfg_.data_size >> 2) - 1) << 2;  // word-aligned
      // For sub-word, allow finer offsets within bounds.
      if (sz == 1) off |= (rnd(0, 1) << 1);
      if (sz == 0) off |= rnd(0, 3);
      if (rnd(0, 1)) {
        // store: SB/SH/SW
        uint32_t f3 = (sz == 0) ? 0 : (sz == 1) ? 1 : 2;
        put(mem, enc_s(static_cast<int32_t>(off), reg_any(), 31, f3, 0x23));
      } else {
        // load: LB/LH/LW/LBU/LHU
        static const uint32_t lf3[] = {0,1,2,4,5};
        uint32_t f3 = (sz == 0) ? (rnd(0,1) ? 0 : 4)
                    : (sz == 1) ? (rnd(0,1) ? 1 : 5)
                                : 2;
        (void)lf3;
        put(mem, enc_i(static_cast<int32_t>(off), 31, f3, reg_nomem(), 0x03));
      }
    } else {
      // Forward control flow (15%): branch or JAL skipping 1..6 instrs.
      uint32_t skip_instrs = rnd(1, 6);
      int32_t off = static_cast<int32_t>(skip_instrs * 4 + 4);  // past self
      // Keep the target inside the body.
      if (addr_ + off + 4 >= body_end) {
        // Too close to the end: emit a harmless ADDI instead.
        put(mem, enc_i(0, 0, 0x0, reg_nomem(), 0x13));
        return;
      }
      if (rnd(0, 3) == 0) {
        // JAL (unconditional) writes a link register.
        put(mem, enc_j(off, reg_nomem(), 0x6f));
      } else {
        // Conditional branch (all six conditions).
        static const uint32_t bf3[] = {0,1,4,5,6,7};
        uint32_t f3 = bf3[rnd(0, 5)];
        put(mem, enc_b(off, reg_any(), reg_any(), f3, 0x63));
      }
    }
  }
};

}  // namespace tb

#endif  // RV32I_TB_RAND_GEN_H
