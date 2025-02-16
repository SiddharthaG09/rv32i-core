// control.sv
// Main decoder for RV32I. Pure combinational: given the 32-bit instruction it
// emits every datapath control signal the single-cycle core and the pipeline
// both consume. No architectural state lives here.
//
// Control outputs:
//   reg_write    : instruction writes a GPR (rd)
//   mem_read     : data-memory load
//   mem_write    : data-memory store
//   mem_to_reg   : writeback source is memory (load)
//   wb_sel       : writeback mux (ALU / MEM / PC+4)
//   alu_op       : ALU operation
//   alu_a_sel    : ALU operand-A source (RS1 / PC / zero)
//   alu_b_sel    : ALU operand-B source (RS2 / immediate)
//   is_branch    : conditional branch
//   is_jal       : JAL  (unconditional, PC-relative)
//   is_jalr      : JALR (unconditional, register+imm, LSB cleared)
//   is_load/store: surfaced for the pipeline's hazard logic
//   funct3       : passed through for branch compare and load/store size
//   is_system    : ECALL/EBREAK -> halt signal to the TB
//   illegal      : opcode not in RV32I (used by assertions / TB)

module control
  import rv32i_pkg::*;
(
    input  logic [31:0] instr,

    output logic        reg_write,
    output logic        mem_read,
    output logic        mem_write,
    output wbsel_e      wb_sel,
    output alu_op_e     alu_op,
    output asel_e       alu_a_sel,
    output bsel_e       alu_b_sel,
    output logic        is_branch,
    output logic        is_jal,
    output logic        is_jalr,
    output logic [2:0]  funct3,
    output logic        is_system,
    output logic        illegal
);

  logic [6:0] opcode;
  logic [2:0] f3;

  assign opcode = instr[6:0];
  assign f3     = instr[14:12];
  assign funct3 = f3;

  // control decodes only opcode, funct3, and instr[30] (the ADD/SUB & SRL/SRA
  // selector). rs1/rs2/rd and the rest of funct7 are extracted in the core /
  // pipeline, not here; reduce the unused bits into a sink so -Wall stays clean.
  // verilator lint_off UNUSEDSIGNAL
  wire _unused = &{1'b0, instr[31], instr[29:25], instr[24:15], instr[11:7]};
  // verilator lint_on UNUSEDSIGNAL

  // Decode the ALU operation for OP-IMM / OP (reg-reg). instr[30] selects
  // SUB vs ADD and SRA vs SRL; for OP-IMM, ADD has no SUB form (instr[30]
  // is part of the immediate), so only the shift-right family checks it.
  function automatic alu_op_e decode_alu(input logic is_reg);
    unique case (f3)
      F3_ADD_SUB: decode_alu = (is_reg && instr[30]) ? ALU_SUB : ALU_ADD;
      F3_SLL:     decode_alu = ALU_SLL;
      F3_SLT:     decode_alu = ALU_SLT;
      F3_SLTU:    decode_alu = ALU_SLTU;
      F3_XOR:     decode_alu = ALU_XOR;
      F3_SR:      decode_alu = instr[30] ? ALU_SRA : ALU_SRL;
      F3_OR:      decode_alu = ALU_OR;
      F3_AND:     decode_alu = ALU_AND;
      default:    decode_alu = ALU_ADD;
    endcase
  endfunction

  always_comb begin
    // Safe defaults (NOP-like): no writes, ALU add of rs1+imm.
    reg_write = 1'b0;
    mem_read  = 1'b0;
    mem_write = 1'b0;
    wb_sel    = WB_ALU;
    alu_op    = ALU_ADD;
    alu_a_sel = ASEL_RS1;
    alu_b_sel = BSEL_IMM;
    is_branch = 1'b0;
    is_jal    = 1'b0;
    is_jalr   = 1'b0;
    is_system = 1'b0;
    illegal   = 1'b0;

    unique case (opcode)
      OP_LUI: begin
        reg_write = 1'b1;
        alu_op    = ALU_PASSB;   // y = imm
        alu_a_sel = ASEL_ZERO;
        alu_b_sel = BSEL_IMM;
      end

      OP_AUIPC: begin
        reg_write = 1'b1;
        alu_op    = ALU_ADD;     // y = pc + imm
        alu_a_sel = ASEL_PC;
        alu_b_sel = BSEL_IMM;
      end

      OP_JAL: begin
        reg_write = 1'b1;
        is_jal    = 1'b1;
        wb_sel    = WB_PC4;      // rd = pc + 4
        alu_a_sel = ASEL_PC;     // target = pc + imm (computed in datapath)
        alu_b_sel = BSEL_IMM;
        alu_op    = ALU_ADD;
      end

      OP_JALR: begin
        reg_write = 1'b1;
        is_jalr   = 1'b1;
        wb_sel    = WB_PC4;      // rd = pc + 4
        alu_a_sel = ASEL_RS1;    // target = (rs1 + imm) & ~1
        alu_b_sel = BSEL_IMM;
        alu_op    = ALU_ADD;
      end

      OP_BRANCH: begin
        is_branch = 1'b1;
        alu_a_sel = ASEL_RS1;    // comparison done by dedicated branch logic
        alu_b_sel = BSEL_RS2;
        alu_op    = ALU_SUB;     // not strictly needed; keeps ALU defined
      end

      OP_LOAD: begin
        reg_write = 1'b1;
        mem_read  = 1'b1;
        wb_sel    = WB_MEM;
        alu_a_sel = ASEL_RS1;    // addr = rs1 + imm
        alu_b_sel = BSEL_IMM;
        alu_op    = ALU_ADD;
      end

      OP_STORE: begin
        mem_write = 1'b1;
        alu_a_sel = ASEL_RS1;    // addr = rs1 + imm
        alu_b_sel = BSEL_IMM;
        alu_op    = ALU_ADD;
      end

      OP_IMM: begin
        reg_write = 1'b1;
        alu_a_sel = ASEL_RS1;
        alu_b_sel = BSEL_IMM;
        alu_op    = decode_alu(1'b0);
      end

      OP_REG: begin
        reg_write = 1'b1;
        alu_a_sel = ASEL_RS1;
        alu_b_sel = BSEL_RS2;
        alu_op    = decode_alu(1'b1);
      end

      OP_FENCE: begin
        // FENCE / FENCE.I -> architectural NOP (no state, no writeback).
      end

      OP_SYSTEM: begin
        // ECALL / EBREAK -> halt. Treat any SYSTEM as halt (no CSRs in scope).
        is_system = 1'b1;
      end

      default: begin
        illegal = 1'b1;
      end
    endcase
  end

endmodule : control
