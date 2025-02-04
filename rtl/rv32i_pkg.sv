// rv32i_pkg.sv
// Shared constants and enums for the RV32I core.
//
// Synthesizable subset only: localparams + plain enums. No packed structs are
// used in synthesizable RTL (kept out so the same sources pass yosys 0.66).
// Opcode/funct encodings follow the RISC-V unprivileged ISA spec (RV32I base).

package rv32i_pkg;

  // A constants package legitimately defines symbols that not every consumer
  // (and not the standalone-linted package) references. Silence UNUSEDPARAM
  // for the constant block only; -Wall stays fully on everywhere else.
  /* verilator lint_off UNUSEDPARAM */

  // ---- Major opcodes (instr[6:0]) ----------------------------------------
  localparam logic [6:0] OP_LUI    = 7'b0110111;
  localparam logic [6:0] OP_AUIPC  = 7'b0010111;
  localparam logic [6:0] OP_JAL    = 7'b1101111;
  localparam logic [6:0] OP_JALR   = 7'b1100111;
  localparam logic [6:0] OP_BRANCH = 7'b1100011;
  localparam logic [6:0] OP_LOAD   = 7'b0000011;
  localparam logic [6:0] OP_STORE  = 7'b0100011;
  localparam logic [6:0] OP_IMM    = 7'b0010011; // ALU reg-imm
  localparam logic [6:0] OP_REG    = 7'b0110011; // ALU reg-reg
  localparam logic [6:0] OP_FENCE  = 7'b0001111; // FENCE / FENCE.I -> NOP
  localparam logic [6:0] OP_SYSTEM = 7'b1110011; // ECALL / EBREAK -> halt

  // ---- funct3 for branches ----------------------------------------------
  localparam logic [2:0] F3_BEQ  = 3'b000;
  localparam logic [2:0] F3_BNE  = 3'b001;
  localparam logic [2:0] F3_BLT  = 3'b100;
  localparam logic [2:0] F3_BGE  = 3'b101;
  localparam logic [2:0] F3_BLTU = 3'b110;
  localparam logic [2:0] F3_BGEU = 3'b111;

  // ---- funct3 for loads --------------------------------------------------
  localparam logic [2:0] F3_LB  = 3'b000;
  localparam logic [2:0] F3_LH  = 3'b001;
  localparam logic [2:0] F3_LW  = 3'b010;
  localparam logic [2:0] F3_LBU = 3'b100;
  localparam logic [2:0] F3_LHU = 3'b101;

  // ---- funct3 for stores -------------------------------------------------
  localparam logic [2:0] F3_SB = 3'b000;
  localparam logic [2:0] F3_SH = 3'b001;
  localparam logic [2:0] F3_SW = 3'b010;

  // ---- funct3 for ALU ops (reg-imm and reg-reg) -------------------------
  localparam logic [2:0] F3_ADD_SUB = 3'b000; // ADD/SUB, ADDI
  localparam logic [2:0] F3_SLL     = 3'b001;
  localparam logic [2:0] F3_SLT     = 3'b010;
  localparam logic [2:0] F3_SLTU    = 3'b011;
  localparam logic [2:0] F3_XOR     = 3'b100;
  localparam logic [2:0] F3_SR      = 3'b101; // SRL/SRA, SRLI/SRAI
  localparam logic [2:0] F3_OR      = 3'b110;
  localparam logic [2:0] F3_AND     = 3'b111;

  // ---- SYSTEM funct12 (instr[31:20]) ------------------------------------
  localparam logic [11:0] F12_ECALL  = 12'h000;
  localparam logic [11:0] F12_EBREAK = 12'h001;

  /* verilator lint_on UNUSEDPARAM */

  // ---- ALU operations ----------------------------------------------------
  // One-hot-free compact enum; decoded in control, executed in the ALU.
  typedef enum logic [3:0] {
    ALU_ADD  = 4'd0,
    ALU_SUB  = 4'd1,
    ALU_SLL  = 4'd2,
    ALU_SLT  = 4'd3,
    ALU_SLTU = 4'd4,
    ALU_XOR  = 4'd5,
    ALU_SRL  = 4'd6,
    ALU_SRA  = 4'd7,
    ALU_OR   = 4'd8,
    ALU_AND  = 4'd9,
    ALU_PASSB = 4'd10 // pass operand B straight through (used by LUI)
  } alu_op_e;

  // ---- ALU operand-A select ---------------------------------------------
  typedef enum logic [1:0] {
    ASEL_RS1 = 2'd0,
    ASEL_PC  = 2'd1, // AUIPC, JAL/JALR target add
    ASEL_ZERO = 2'd2 // LUI (0 + imm via PASSB anyway, kept for clarity)
  } asel_e;

  // ---- ALU operand-B select ---------------------------------------------
  typedef enum logic [0:0] {
    BSEL_RS2 = 1'd0,
    BSEL_IMM = 1'd1
  } bsel_e;

  // ---- Writeback source select ------------------------------------------
  typedef enum logic [1:0] {
    WB_ALU  = 2'd0,
    WB_MEM  = 2'd1,
    WB_PC4  = 2'd2 // return address for JAL/JALR
  } wbsel_e;

endpackage : rv32i_pkg
