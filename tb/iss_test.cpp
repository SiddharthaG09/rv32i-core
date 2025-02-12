// iss_test.cpp
// Standalone unit tests for the golden ISS. Hand-encoded RV32I words with
// expected register / PC / memory effects, so the reference model is trusted
// on its own before the lockstep checker relies on it.
//
// Encodings below are written out by hand from the spec and cross-checked
// against riscv64-elf-gcc disassembly during development.

#include "iss.h"
#include <cstdio>
#include <cstdint>

static int g_fail = 0;
static int g_checks = 0;

#define CHECK(cond, ...)                                       \
  do {                                                         \
    ++g_checks;                                                \
    if (!(cond)) {                                             \
      std::printf("  FAIL: " __VA_ARGS__);                     \
      std::printf("   (at %s:%d)\n", __FILE__, __LINE__);      \
      ++g_fail;                                                \
    }                                                          \
  } while (0)

// ---- Instruction encoders (independent of the RTL) ------------------------
static uint32_t r_type(uint32_t f7, uint32_t rs2, uint32_t rs1, uint32_t f3,
                       uint32_t rd, uint32_t op) {
  return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op;
}
static uint32_t i_type(int32_t imm, uint32_t rs1, uint32_t f3, uint32_t rd,
                       uint32_t op) {
  return ((static_cast<uint32_t>(imm) & 0xfff) << 20) | (rs1 << 15) |
         (f3 << 12) | (rd << 7) | op;
}
static uint32_t s_type(int32_t imm, uint32_t rs2, uint32_t rs1, uint32_t f3,
                       uint32_t op) {
  uint32_t u = static_cast<uint32_t>(imm) & 0xfff;
  return ((u >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) |
         ((u & 0x1f) << 7) | op;
}
static uint32_t b_type(int32_t imm, uint32_t rs2, uint32_t rs1, uint32_t f3,
                       uint32_t op) {
  uint32_t u = static_cast<uint32_t>(imm);
  return (((u >> 12) & 1) << 31) | (((u >> 5) & 0x3f) << 25) | (rs2 << 20) |
         (rs1 << 15) | (f3 << 12) | (((u >> 1) & 0xf) << 8) |
         (((u >> 11) & 1) << 7) | op;
}
static uint32_t u_type(uint32_t imm20, uint32_t rd, uint32_t op) {
  return (imm20 << 12) | (rd << 7) | op;
}
static uint32_t j_type(int32_t imm, uint32_t rd, uint32_t op) {
  uint32_t u = static_cast<uint32_t>(imm);
  return (((u >> 20) & 1) << 31) | (((u >> 1) & 0x3ff) << 21) |
         (((u >> 11) & 1) << 20) | (((u >> 12) & 0xff) << 12) | (rd << 7) | op;
}

// Helper: seed up to two registers via ADDI prologues (so the test never pokes
// model internals), then run the instruction-under-test and return its effects.
// `set_val` must fit a 12-bit signed immediate unless seeded another way; the
// LUI-based seeds in the load/store and reg-reg tests are written inline.
static iss::Retire run1(uint32_t word, unsigned set_reg = 0,
                        uint32_t set_val = 0, unsigned set_reg2 = 0,
                        uint32_t set_val2 = 0) {
  iss::Iss mm(256, 0);  // pc starts at 0 and advances naturally per step()
  uint32_t pc = 0;
  auto seed = [&](unsigned rd, uint32_t val) {
    // Seed via LUI+ADDI so arbitrary 32-bit values land exactly. ADDI sign-
    // extends its 12-bit imm, so bump the upper part when bit 11 is set.
    uint32_t hi = (val + 0x800) & 0xfffff000u;
    int32_t  lo = static_cast<int32_t>(val) - static_cast<int32_t>(hi);
    mm.store_word(pc, u_type(hi >> 12, rd, 0x37)); pc += 4;
    mm.store_word(pc, i_type(lo, rd, 0x0, rd, 0x13)); pc += 4;
  };
  if (set_reg)  seed(set_reg,  set_val);
  if (set_reg2) seed(set_reg2, set_val2);
  mm.store_word(pc, word);
  // Run the prologue (pc flows from 0), then the instruction under test.
  while (mm.pc() < pc) mm.step();
  return mm.step();
}

static void test_lui_auipc() {
  std::printf("[iss] LUI/AUIPC\n");
  // LUI x5, 0x12345  -> x5 = 0x12345000
  auto r = run1(u_type(0x12345, 5, 0x37));
  CHECK(r.reg_we && r.rd == 5 && r.rd_val == 0x12345000u,
        "LUI x5 got 0x%08x\n", r.rd_val);

  // AUIPC x6, 0x1 at pc=0 -> 0 + 0x1000
  iss::Iss m(256, 0);
  m.store_word(0, u_type(0x1, 6, 0x17));
  auto a = m.step();
  CHECK(a.reg_we && a.rd == 6 && a.rd_val == 0x1000u, "AUIPC got 0x%08x\n",
        a.rd_val);
}

static void test_addi_arith() {
  std::printf("[iss] ADDI/arith-imm\n");
  // addi x1, x0, -1 -> 0xffffffff
  auto r = run1(i_type(-1, 0, 0x0, 1, 0x13));
  CHECK(r.rd_val == 0xffffffffu, "ADDI -1 got 0x%08x\n", r.rd_val);

  // x1=5; xori x2, x1, 0xff -> 0xfa
  r = run1(i_type(0xff, 1, 0x4, 2, 0x13), /*set*/1, 5);
  CHECK(r.rd_val == (5u ^ 0xffu), "XORI got 0x%08x\n", r.rd_val);

  // x1=0x80000000; srai x2, x1, 4 -> 0xf8000000
  r = run1(i_type((0x20 << 5) | 4, 1, 0x5, 2, 0x13), 1, 0x80000000u);
  CHECK(r.rd_val == 0xf8000000u, "SRAI got 0x%08x\n", r.rd_val);

  // x1=1; slli x2, x1, 31 -> 0x80000000
  r = run1(i_type(31, 1, 0x1, 2, 0x13), 1, 1);
  CHECK(r.rd_val == 0x80000000u, "SLLI got 0x%08x\n", r.rd_val);

  // sltiu x2, x0, 1 -> 1
  r = run1(i_type(1, 0, 0x3, 2, 0x13));
  CHECK(r.rd_val == 1u, "SLTIU got 0x%08x\n", r.rd_val);
}

static void test_reg_reg() {
  std::printf("[iss] reg-reg ALU\n");
  // x1=10, x2=3: sub x3,x1,x2 -> 7
  auto r = run1(r_type(0x20, 2, 1, 0x0, 3, 0x33), 1, 10, 2, 3);
  CHECK(r.rd_val == 7u, "SUB got 0x%08x\n", r.rd_val);

  // x1=0xffffffff, x2=1: sltu x3 -> 0 (unsigned: 0xffffffff > 1)
  r = run1(r_type(0, 2, 1, 0x3, 3, 0x33), 1, 0xffffffffu, 2, 1);
  CHECK(r.rd_val == 0u, "SLTU got 0x%08x\n", r.rd_val);

  // x1=0xffffffff (as -1), x2=1: slt x3 -> 1 (signed: -1 < 1)
  r = run1(r_type(0, 2, 1, 0x2, 3, 0x33), 1, 0xffffffffu, 2, 1);
  CHECK(r.rd_val == 1u, "SLT got 0x%08x\n", r.rd_val);

  // x1=0x80000000, x2=4: sra x3 -> 0xf8000000
  r = run1(r_type(0x20, 2, 1, 0x5, 3, 0x33), 1, 0x80000000u, 2, 4);
  CHECK(r.rd_val == 0xf8000000u, "SRA got 0x%08x\n", r.rd_val);
}

static void test_x0_immutable() {
  std::printf("[iss] x0 stays zero\n");
  // addi x0, x0, 5 -> no write reported, x0 still 0
  auto r = run1(i_type(5, 0, 0x0, 0, 0x13));
  CHECK(!r.reg_we, "x0 write should not be reported\n");
}

static void test_loads_stores() {
  std::printf("[iss] loads/stores + sub-word\n");
  iss::Iss m(256, 0);
  uint32_t pc = 0;
  auto emit = [&](uint32_t w) { m.store_word(pc, w); pc += 4; };
  // x1 = 0x40 (base), x2 = 0xaabbccdd
  emit(i_type(0x40, 0, 0x0, 1, 0x13));       // addi x1,x0,0x40
  emit(u_type(0xaabbc, 2, 0x37));            // lui  x2,0xaabbc -> 0xaabbc000
  emit(i_type(0x2dd, 2, 0x6, 2, 0x13));      // ori  x2,x2,0x2dd? keep simple
  // Just store a known word and read it back in pieces.
  emit(s_type(0, 2, 1, 0x2, 0x23));          // sw   x2,0(x1)
  emit(i_type(0, 1, 0x2, 3, 0x03));          // lw   x3,0(x1)
  emit(i_type(0, 1, 0x4, 4, 0x03));          // lbu  x4,0(x1)
  emit(i_type(1, 1, 0x0, 5, 0x03));          // lb   x5,1(x1)

  m.set_pc(0);
  m.step(); m.step();           // x1, x2(high)
  auto ori = m.step();          // x2 final
  uint32_t x2 = ori.rd_val;
  auto sw = m.step();
  CHECK(sw.mem_write && sw.mem_addr == 0x40 && sw.mem_size == 4 &&
            sw.mem_wdata == x2,
        "SW addr/size/data wrong (addr=0x%x size=%u)\n", sw.mem_addr, sw.mem_size);
  auto lw = m.step();
  CHECK(lw.mem_read && lw.rd_val == x2, "LW got 0x%08x want 0x%08x\n",
        lw.rd_val, x2);
  auto lbu = m.step();
  CHECK(lbu.rd_val == (x2 & 0xff), "LBU got 0x%08x\n", lbu.rd_val);
  auto lb = m.step();
  uint32_t byte1 = (x2 >> 8) & 0xff;
  uint32_t want = (byte1 & 0x80) ? (byte1 | 0xffffff00u) : byte1;
  CHECK(lb.rd_val == want, "LB sign-extend got 0x%08x want 0x%08x\n",
        lb.rd_val, want);
}

static void test_branches() {
  std::printf("[iss] branches\n");
  // beq x0,x0,+8 from pc=0 -> next_pc=8
  iss::Iss m(256, 0);
  m.store_word(0, b_type(8, 0, 0, 0x0, 0x63));
  auto r = m.step();
  CHECK(r.next_pc == 8u, "BEQ taken next_pc=0x%x\n", r.next_pc);

  // bne x0,x0,+8 -> not taken, next_pc=4
  iss::Iss m2(256, 0);
  m2.store_word(0, b_type(8, 0, 0, 0x1, 0x63));
  auto r2 = m2.step();
  CHECK(r2.next_pc == 4u, "BNE not-taken next_pc=0x%x\n", r2.next_pc);

  // x1=-1 (signed), x2=0: blt x1,x2,+12 -> taken (-1 < 0)
  iss::Iss m3(256, 0);
  m3.store_word(0, i_type(-1, 0, 0x0, 1, 0x13));   // x1=-1
  m3.store_word(4, b_type(12, 2, 1, 0x4, 0x63));   // blt x1,x2,+12 from pc=4
  m3.step();
  auto r3 = m3.step();
  CHECK(r3.next_pc == 4u + 12u, "BLT taken next_pc=0x%x\n", r3.next_pc);

  // bltu with same values: -1 is 0xffffffff unsigned > 0 -> not taken
  iss::Iss m4(256, 0);
  m4.store_word(0, i_type(-1, 0, 0x0, 1, 0x13));
  m4.store_word(4, b_type(12, 2, 1, 0x6, 0x63));   // bltu x1,x2
  m4.step();
  auto r4 = m4.step();
  CHECK(r4.next_pc == 8u, "BLTU not-taken next_pc=0x%x\n", r4.next_pc);
}

static void test_jumps() {
  std::printf("[iss] JAL/JALR\n");
  // jal x1, +16 from pc=0 -> x1=4, next_pc=16
  iss::Iss m(256, 0);
  m.store_word(0, j_type(16, 1, 0x6f));
  auto r = m.step();
  CHECK(r.reg_we && r.rd == 1 && r.rd_val == 4u && r.next_pc == 16u,
        "JAL link=0x%x next=0x%x\n", r.rd_val, r.next_pc);

  // x1 = 0x21; jalr x2, 0x10(x1) -> target=(0x21+0x10)&~1=0x30, x2=ret
  iss::Iss m2(256, 0);
  m2.store_word(0, i_type(0x21, 0, 0x0, 1, 0x13));     // x1=0x21
  m2.store_word(4, i_type(0x10, 1, 0x0, 2, 0x67));     // jalr x2,0x10(x1)
  m2.step();
  auto r2 = m2.step();
  CHECK(r2.next_pc == 0x30u && r2.rd_val == 8u,
        "JALR target=0x%x link=0x%x\n", r2.next_pc, r2.rd_val);
}

static void test_halt() {
  std::printf("[iss] ECALL halt\n");
  iss::Iss m(256, 0);
  m.store_word(0, 0x00000073);  // ecall
  auto r = m.step();
  CHECK(r.halt, "ECALL should halt\n");
}

static void test_sum_program() {
  std::printf("[iss] small program: sum 1..10\n");
  // Compute 1+2+...+10 = 55 in x3 using a loop.
  // x1 = counter (1..10), x2 = limit 11, x3 = accumulator
  iss::Iss m(256, 0);
  uint32_t pc = 0;
  auto emit = [&](uint32_t w) { m.store_word(pc, w); pc += 4; };
  emit(i_type(1, 0, 0x0, 1, 0x13));      // 0:  addi x1,x0,1
  emit(i_type(11, 0, 0x0, 2, 0x13));     // 4:  addi x2,x0,11
  emit(i_type(0, 0, 0x0, 3, 0x13));      // 8:  addi x3,x0,0
  // loop (pc=12):
  emit(r_type(0, 1, 3, 0x0, 3, 0x33));   // 12: add  x3,x3,x1
  emit(i_type(1, 1, 0x0, 1, 0x13));      // 16: addi x1,x1,1
  emit(b_type(-8, 2, 1, 0x1, 0x63));     // 20: bne  x1,x2,-8 (back to 12)
  emit(0x00000073);                      // 24: ecall

  m.set_pc(0);
  for (int i = 0; i < 1000; ++i) {
    auto r = m.step();
    if (r.halt) break;
  }
  CHECK(m.reg(3) == 55u, "sum 1..10 = %u (want 55)\n", m.reg(3));
  CHECK(m.reg(1) == 11u, "counter ended at %u (want 11)\n", m.reg(1));
}

int main() {
  std::printf("=== ISS unit tests ===\n");
  test_lui_auipc();
  test_addi_arith();
  test_reg_reg();
  test_x0_immutable();
  test_loads_stores();
  test_branches();
  test_jumps();
  test_halt();
  test_sum_program();

  std::printf("---\n%d checks, %d failures\n", g_checks, g_fail);
  if (g_fail == 0) {
    std::printf("ISS: ALL PASS\n");
    return 0;
  }
  std::printf("ISS: FAILED\n");
  return 1;
}
