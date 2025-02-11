// iss.cpp
// Implementation of the golden RV32I instruction-set simulator. See iss.h.
//
// Written directly from the RISC-V unprivileged ISA (RV32I base integer
// instruction set). Immediate construction follows the spec's per-format bit
// scrambling exactly. This file shares no code with the RTL.

#include "iss.h"
#include <cstdio>
#include <cstdlib>

namespace iss {

Iss::Iss(uint32_t mem_words, uint32_t reset_pc)
    : mem_(mem_words, 0u), pc_(reset_pc) {
  for (int i = 0; i < 32; ++i) x_[i] = 0;
}

// ---- Memory ---------------------------------------------------------------

uint32_t Iss::load_word(uint32_t addr) const {
  uint32_t idx = (addr >> 2);
  if (idx >= mem_.size()) {
    std::fprintf(stderr, "[iss] load_word OOB addr=0x%08x\n", addr);
    std::abort();
  }
  return mem_[idx];
}

void Iss::store_word(uint32_t addr, uint32_t data) {
  uint32_t idx = (addr >> 2);
  if (idx >= mem_.size()) {
    std::fprintf(stderr, "[iss] store_word OOB addr=0x%08x\n", addr);
    std::abort();
  }
  mem_[idx] = data;
}

uint8_t Iss::load_byte(uint32_t addr) const {
  uint32_t w = load_word(addr & ~3u);
  return static_cast<uint8_t>(w >> ((addr & 3u) * 8));
}

uint16_t Iss::load_half(uint32_t addr) const {
  uint32_t w = load_word(addr & ~3u);
  unsigned sh = (addr & 2u) * 8;  // 0 or 16
  return static_cast<uint16_t>(w >> sh);
}

void Iss::store_byte(uint32_t addr, uint8_t v) {
  uint32_t w = load_word(addr & ~3u);
  unsigned sh = (addr & 3u) * 8;
  uint32_t mask = 0xFFu << sh;
  w = (w & ~mask) | ((static_cast<uint32_t>(v) << sh) & mask);
  store_word(addr & ~3u, w);
}

void Iss::store_half(uint32_t addr, uint16_t v) {
  uint32_t w = load_word(addr & ~3u);
  unsigned sh = (addr & 2u) * 8;  // 0 or 16
  uint32_t mask = 0xFFFFu << sh;
  w = (w & ~mask) | ((static_cast<uint32_t>(v) << sh) & mask);
  store_word(addr & ~3u, w);
}

// ---- Step -----------------------------------------------------------------

Retire Iss::step() {
  Retire r;
  r.pc = pc_;
  const uint32_t instr = load_word(pc_);
  r.instr = instr;
  r.next_pc = pc_ + 4;  // default; overridden by branches/jumps

  const uint32_t opcode = instr & 0x7f;
  const unsigned rd  = (instr >> 7) & 0x1f;
  const unsigned f3  = (instr >> 12) & 0x7;
  const unsigned rs1 = (instr >> 15) & 0x1f;
  const unsigned rs2 = (instr >> 20) & 0x1f;
  const unsigned f7  = (instr >> 25) & 0x7f;

  const uint32_t a = reg(rs1);
  const uint32_t b = reg(rs2);

  // Immediate decodes (spec field layouts).
  const uint32_t imm_i = sext(instr >> 20, 12);
  const uint32_t imm_s =
      sext(((instr >> 25) << 5) | ((instr >> 7) & 0x1f), 12);
  const uint32_t imm_b = sext(
      (((instr >> 31) & 1) << 12) | (((instr >> 7) & 1) << 11) |
          (((instr >> 25) & 0x3f) << 5) | (((instr >> 8) & 0xf) << 1),
      13);
  const uint32_t imm_u = instr & 0xfffff000u;
  const uint32_t imm_j = sext(
      (((instr >> 31) & 1) << 20) | (((instr >> 12) & 0xff) << 12) |
          (((instr >> 20) & 1) << 11) | (((instr >> 21) & 0x3ff) << 1),
      21);

  uint32_t result = 0;
  bool write_rd = false;

  switch (opcode) {
    case 0x37:  // LUI
      result = imm_u;
      write_rd = true;
      break;

    case 0x17:  // AUIPC
      result = pc_ + imm_u;
      write_rd = true;
      break;

    case 0x6f: {  // JAL
      result = pc_ + 4;
      write_rd = true;
      r.next_pc = pc_ + imm_j;
      break;
    }

    case 0x67: {  // JALR
      result = pc_ + 4;
      write_rd = true;
      r.next_pc = (a + imm_i) & ~1u;  // clear LSB per spec
      break;
    }

    case 0x63: {  // BRANCH
      bool take = false;
      switch (f3) {
        case 0x0: take = (a == b); break;                              // BEQ
        case 0x1: take = (a != b); break;                              // BNE
        case 0x4: take = (static_cast<int32_t>(a) <
                          static_cast<int32_t>(b)); break;             // BLT
        case 0x5: take = (static_cast<int32_t>(a) >=
                          static_cast<int32_t>(b)); break;             // BGE
        case 0x6: take = (a < b); break;                               // BLTU
        case 0x7: take = (a >= b); break;                              // BGEU
        default: break;
      }
      if (take) r.next_pc = pc_ + imm_b;
      break;
    }

    case 0x03: {  // LOAD
      uint32_t addr = a + imm_i;
      r.mem_read = true;
      r.mem_addr = addr;
      switch (f3) {
        case 0x0: result = sext(load_byte(addr), 8);  r.mem_size = 1; break; // LB
        case 0x1: result = sext(load_half(addr), 16); r.mem_size = 2; break; // LH
        case 0x2: result = load_word(addr);           r.mem_size = 4; break; // LW
        case 0x4: result = load_byte(addr);           r.mem_size = 1; break; // LBU
        case 0x5: result = load_half(addr);           r.mem_size = 2; break; // LHU
        default: break;
      }
      r.mem_rdata = result;
      write_rd = true;
      break;
    }

    case 0x23: {  // STORE
      uint32_t addr = a + imm_s;
      r.mem_write = true;
      r.mem_addr = addr;
      r.mem_wdata = b;
      switch (f3) {
        case 0x0: store_byte(addr, static_cast<uint8_t>(b));  r.mem_size = 1; break; // SB
        case 0x1: store_half(addr, static_cast<uint16_t>(b)); r.mem_size = 2; break; // SH
        case 0x2: store_word(addr, b);                        r.mem_size = 4; break; // SW
        default: break;
      }
      break;
    }

    case 0x13: {  // OP-IMM
      const uint32_t shamt = rs2;  // imm[4:0]
      switch (f3) {
        case 0x0: result = a + imm_i; break;                              // ADDI
        case 0x2: result = (static_cast<int32_t>(a) <
                            static_cast<int32_t>(imm_i)) ? 1 : 0; break;  // SLTI
        case 0x3: result = (a < imm_i) ? 1 : 0; break;                    // SLTIU
        case 0x4: result = a ^ imm_i; break;                              // XORI
        case 0x6: result = a | imm_i; break;                              // ORI
        case 0x7: result = a & imm_i; break;                              // ANDI
        case 0x1: result = a << shamt; break;                             // SLLI
        case 0x5:
          if (f7 & 0x20)  // SRAI (imm[10] set)
            result = static_cast<uint32_t>(static_cast<int32_t>(a) >> shamt);
          else            // SRLI
            result = a >> shamt;
          break;
        default: break;
      }
      write_rd = true;
      break;
    }

    case 0x33: {  // OP (reg-reg)
      const bool alt = (f7 & 0x20) != 0;  // bit 30 -> SUB / SRA
      switch (f3) {
        case 0x0: result = alt ? (a - b) : (a + b); break;                // ADD/SUB
        case 0x1: result = a << (b & 0x1f); break;                        // SLL
        case 0x2: result = (static_cast<int32_t>(a) <
                            static_cast<int32_t>(b)) ? 1 : 0; break;      // SLT
        case 0x3: result = (a < b) ? 1 : 0; break;                        // SLTU
        case 0x4: result = a ^ b; break;                                  // XOR
        case 0x5:
          if (alt)  // SRA
            result = static_cast<uint32_t>(static_cast<int32_t>(a) >> (b & 0x1f));
          else      // SRL
            result = a >> (b & 0x1f);
          break;
        case 0x6: result = a | b; break;                                  // OR
        case 0x7: result = a & b; break;                                  // AND
        default: break;
      }
      write_rd = true;
      break;
    }

    case 0x0f:  // FENCE / FENCE.I -> NOP
      break;

    case 0x73: {  // SYSTEM: ECALL / EBREAK -> halt
      r.halt = true;
      r.next_pc = pc_;  // stay put
      break;
    }

    default:
      std::fprintf(stderr, "[iss] illegal instruction 0x%08x at pc=0x%08x\n",
                   instr, pc_);
      std::abort();
  }

  if (write_rd && rd != 0) {
    x_[rd] = result;
    r.reg_we = true;
    r.rd = static_cast<uint8_t>(rd);
    r.rd_val = result;
  }

  pc_ = r.next_pc;
  return r;
}

}  // namespace iss
