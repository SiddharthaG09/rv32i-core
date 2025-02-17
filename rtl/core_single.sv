// core_single.sv
// Single-cycle RV32I core. Every instruction fetches, decodes, executes,
// accesses memory, and writes back within one clock cycle; the PC register is
// the only architectural sequential state besides the register file.
//
// Memory model (Harvard, hosted by the testbench):
//   - Instruction port: combinational read. imem_addr is a byte address;
//     imem_rdata returns the 32-bit word at that address.
//   - Data port: combinational read, synchronous write. dmem_addr is a byte
//     address; writes use a 4-bit byte-enable. Sub-word loads are aligned and
//     extended inside the core.
//
// Retire/commit observation (for the lockstep checker): because exactly one
// instruction commits per cycle, the commit_* outputs describe the instruction
// executing this cycle. The TB samples them every (non-stalled) cycle.

module core_single
  import rv32i_pkg::*;
(
    input  logic        clk,
    input  logic        rst_n,

    // Instruction memory (async read).
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,

    // Data memory (async read, sync write, byte-enabled).
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_wstrb,
    output logic        dmem_we,
    output logic        dmem_re,
    input  logic [31:0] dmem_rdata,

    // Commit observation for lockstep checking.
    output logic [31:0] commit_pc,
    output logic [31:0] commit_instr,
    output logic        commit_valid,    // an instruction commits this cycle
    output logic        commit_reg_we,   // it writes a GPR (x0 excluded)
    output logic [4:0]  commit_rd,
    output logic [31:0] commit_rd_val,
    output logic        commit_mem_read,
    output logic        commit_mem_write,
    output logic [31:0] commit_mem_addr,
    output logic        halted           // ECALL/EBREAK reached
);

  // ---- Program counter ----------------------------------------------------
  logic [31:0] pc, pc_next, pc_plus4;
  logic        halt_q;

  assign pc_plus4 = pc + 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      pc     <= 32'd0;
      halt_q <= 1'b0;
    end else if (!halt_q) begin
      pc <= pc_next;
      if (is_system) halt_q <= 1'b1;
    end
  end

  assign halted    = halt_q;
  assign imem_addr = pc;

  // ---- Instruction & decode ----------------------------------------------
  logic [31:0] instr;
  assign instr = imem_rdata;

  logic        reg_write, mem_read, mem_write, is_branch, is_jal, is_jalr;
  logic        is_system, illegal;
  logic [2:0]  funct3;
  wbsel_e      wb_sel;
  alu_op_e     alu_op;
  asel_e       alu_a_sel;
  bsel_e       alu_b_sel;

  control u_ctrl (
      .instr      (instr),
      .reg_write  (reg_write),
      .mem_read   (mem_read),
      .mem_write  (mem_write),
      .wb_sel     (wb_sel),
      .alu_op     (alu_op),
      .alu_a_sel  (alu_a_sel),
      .alu_b_sel  (alu_b_sel),
      .is_branch  (is_branch),
      .is_jal     (is_jal),
      .is_jalr    (is_jalr),
      .funct3     (funct3),
      .is_system  (is_system),
      .illegal    (illegal)
  );

  // ---- Immediate ----------------------------------------------------------
  logic [31:0] imm;
  imm_gen u_imm (.instr(instr), .imm(imm));

  // ---- Register file ------------------------------------------------------
  logic [4:0]  rs1_addr, rs2_addr, rd_addr;
  logic [31:0] rs1_data, rs2_data, rd_wdata;

  assign rs1_addr = instr[19:15];
  assign rs2_addr = instr[24:20];
  assign rd_addr  = instr[11:7];

  regfile #(.WRITE_FIRST(1'b0)) u_rf (
      .clk      (clk),
      .rs1_addr (rs1_addr),
      .rs2_addr (rs2_addr),
      .rs1_data (rs1_data),
      .rs2_data (rs2_data),
      .we       (reg_write && !halt_q),
      .rd_addr  (rd_addr),
      .rd_data  (rd_wdata)
  );

  // ---- ALU operand select & ALU ------------------------------------------
  logic [31:0] alu_a, alu_b, alu_y;

  always_comb begin
    unique case (alu_a_sel)
      ASEL_RS1:  alu_a = rs1_data;
      ASEL_PC:   alu_a = pc;
      ASEL_ZERO: alu_a = 32'd0;
      default:   alu_a = rs1_data;
    endcase
  end

  assign alu_b = (alu_b_sel == BSEL_IMM) ? imm : rs2_data;

  alu u_alu (.op(alu_op), .a(alu_a), .b(alu_b), .y(alu_y));

  // ---- Branch comparison --------------------------------------------------
  logic branch_taken;
  branch_cmp u_bcmp (
      .funct3 (funct3),
      .a      (rs1_data),
      .b      (rs2_data),
      .take   (branch_taken)
  );

  // ---- Next-PC logic ------------------------------------------------------
  // JAL/branch targets are PC-relative (pc + imm); JALR is (rs1 + imm) & ~1.
  logic [31:0] pc_target;     // for branches and JAL
  logic [31:0] jalr_target;
  assign pc_target   = pc + imm;
  assign jalr_target = (rs1_data + imm) & ~32'd1;

  always_comb begin
    if (is_jal) begin
      pc_next = pc_target;
    end else if (is_jalr) begin
      pc_next = jalr_target;
    end else if (is_branch && branch_taken) begin
      pc_next = pc_target;
    end else begin
      pc_next = pc_plus4;
    end
  end

  // ---- Data memory access (effective address from ALU) -------------------
  logic [31:0] dmem_addr_c;
  logic [3:0]  wstrb;
  logic [31:0] wdata_shifted;
  assign dmem_addr_c = alu_y;  // rs1 + imm

  // Build byte-enable and aligned store data from funct3 + address low bits.
  store_align u_st (
      .funct3 (funct3),
      .addr_lo(dmem_addr_c[1:0]),
      .data_in(rs2_data),
      .wstrb  (wstrb),
      .data_out(wdata_shifted)
  );

  assign dmem_addr  = dmem_addr_c;
  assign dmem_wdata = wdata_shifted;
  assign dmem_wstrb = wstrb;
  assign dmem_we    = mem_write && !halt_q;
  assign dmem_re    = mem_read;

  // ---- Load extension -----------------------------------------------------
  logic [31:0] load_result;
  load_extend u_ld (
      .funct3 (funct3),
      .addr_lo(dmem_addr_c[1:0]),
      .data_in(dmem_rdata),
      .data_out(load_result)
  );

  // ---- Writeback mux ------------------------------------------------------
  always_comb begin
    unique case (wb_sel)
      WB_ALU: rd_wdata = alu_y;
      WB_MEM: rd_wdata = load_result;
      WB_PC4: rd_wdata = pc_plus4;
      default: rd_wdata = alu_y;
    endcase
  end

  // ---- Commit observation -------------------------------------------------
  assign commit_pc        = pc;
  assign commit_instr     = instr;
  assign commit_valid     = !halt_q;            // one retire per active cycle
  assign commit_reg_we    = reg_write && (rd_addr != 5'd0) && !halt_q;
  assign commit_rd        = rd_addr;
  assign commit_rd_val    = rd_wdata;
  assign commit_mem_read  = mem_read  && !halt_q;
  assign commit_mem_write = mem_write && !halt_q;
  assign commit_mem_addr  = dmem_addr_c;

  // Keep `illegal` observable to avoid an unused-signal lint while reserving
  // it for TB assertions.
  // verilator lint_off UNUSEDSIGNAL
  wire _unused_illegal = illegal;
  // verilator lint_on UNUSEDSIGNAL

endmodule : core_single
