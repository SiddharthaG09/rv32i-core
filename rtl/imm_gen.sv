// imm_gen.sv
// Immediate generator: extracts and sign-extends the immediate for each RV32I
// instruction format (I, S, B, U, J) straight from the 32-bit instruction.
// The format is chosen from the opcode. Bit positions follow the spec's
// per-format scrambling exactly; B/J encode in units of 2 bytes with bit0=0.

module imm_gen
  import rv32i_pkg::*;
(
    input  logic [31:0] instr,
    output logic [31:0] imm
);

  logic [6:0] opcode;
  assign opcode = instr[6:0];

  // Pre-extract each format's immediate; mux at the end.
  logic [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;

  // I-type: instr[31:20], sign-extended.
  assign imm_i = {{20{instr[31]}}, instr[31:20]};

  // S-type: instr[31:25] | instr[11:7], sign-extended.
  assign imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};

  // B-type: {imm[12], imm[10:5], imm[4:1], imm[11], 0}, sign-extended.
  assign imm_b = {{19{instr[31]}}, instr[31], instr[7],
                  instr[30:25], instr[11:8], 1'b0};

  // U-type: instr[31:12] in the high bits, low 12 zero.
  assign imm_u = {instr[31:12], 12'b0};

  // J-type: {imm[20], imm[10:1], imm[11], imm[19:12], 0}, sign-extended.
  assign imm_j = {{11{instr[31]}}, instr[31], instr[19:12],
                  instr[20], instr[30:21], 1'b0};

  always_comb begin
    unique case (opcode)
      OP_JALR, OP_LOAD, OP_IMM: imm = imm_i;
      OP_STORE:                 imm = imm_s;
      OP_BRANCH:                imm = imm_b;
      OP_LUI, OP_AUIPC:         imm = imm_u;
      OP_JAL:                   imm = imm_j;
      default:                  imm = 32'd0;
    endcase
  end

endmodule : imm_gen
