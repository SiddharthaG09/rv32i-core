// core_pipeline.sv
// Classic 5-stage in-order RV32I pipeline: IF / ID / EX / MEM / WB.
//
//   IF  : fetch instruction at PC (async imem read), compute pc+4
//   ID  : decode, read regfile (write-first so WB is visible same cycle),
//         generate immediate
//   EX  : ALU, branch comparison, branch/jump target + resolution
//   MEM : data memory access (async read, sync byte-enabled write)
//   WB  : write result back to the regfile; this is the retire/commit point
//
// HAZARD HANDLING
//   - Forwarding to EX operands from EX/MEM (the ALU result one stage ahead)
//     and from MEM/WB (two stages ahead). A producer's rd is bypassed to a
//     consumer's rs1/rs2 when it writes a register and rd != x0.
//   - Load-use stall: a load in EX whose rd feeds the instruction in ID cannot
//     be forwarded in time (data arrives only after MEM). Detected in ID; we
//     stall IF/ID one cycle and inject a bubble into EX.
//   - Control hazards: branches and JALR/JAL resolve in EX. The pipeline
//     predicts not-taken (PC just advances); on a taken branch or any jump the
//     two younger instructions already in IF and ID are flushed (turned into
//     bubbles) and the PC is redirected. Penalty = 2 cycles.
//   - WB->ID in the same cycle is covered by the write-first regfile, so no
//     separate WB->ID forwarding path is needed.
//
// Kept in a yosys-friendly synthesizable subset: only `logic`, always_ff/
// always_comb, enums and localparams; pipeline-register fields are plain
// signals (no packed structs) so the same RTL synthesizes cleanly.

module core_pipeline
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

    // Commit observation at WB (for lockstep checking).
    output logic [31:0] commit_pc,
    output logic [31:0] commit_instr,
    output logic        commit_valid,
    output logic        commit_reg_we,
    output logic [4:0]  commit_rd,
    output logic [31:0] commit_rd_val,
    output logic        commit_mem_read,
    output logic        commit_mem_write,
    output logic [31:0] commit_mem_addr,
    output logic        halted
);

  // =========================================================================
  // Stage control: stalls and flushes
  // =========================================================================
  logic stall_load_use;   // bubble EX, freeze IF/ID for one cycle
  logic redirect;         // a taken branch/jump in EX redirects the PC
  logic [31:0] redirect_pc;

  // A SYSTEM (ECALL/EBREAK) instruction in EX: it is the halt point. We freeze
  // the front end (stop fetching) and flush the two younger instructions in
  // IF/ID so nothing past the ECALL commits; the ECALL itself flows to WB and
  // retires, where halt latches. Defined after EX-stage signals exist.
  logic ex_halt_req;

  // PC freezes on a load-use stall or once an ECALL is in flight (ex_halt_req)
  // or the machine has halted.
  logic pc_stall;
  assign pc_stall = stall_load_use | ex_halt_req;

  // =========================================================================
  // IF stage
  // =========================================================================
  logic [31:0] pc_if, pc_if_next, pc_plus4_if;
  logic        halt_q;

  assign pc_plus4_if = pc_if + 32'd4;

  always_comb begin
    if (redirect)        pc_if_next = redirect_pc;
    else                 pc_if_next = pc_plus4_if;
  end

  // halt_set (asserted when a SYSTEM instruction retires in WB) is defined in
  // the WB stage below.
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      pc_if  <= 32'd0;
      halt_q <= 1'b0;
    end else begin
      // Advance the PC unless halted or stalled.
      if (!halt_q && !pc_stall) begin
        pc_if <= pc_if_next;
      end
      // Latch halt once the halting instruction reaches WB.
      if (halt_set) begin
        halt_q <= 1'b1;
      end
    end
  end

  assign imem_addr = pc_if;
  assign halted    = halt_q;

  // Instruction seen by ID next cycle; flushed to NOP on redirect or while
  // halted. A bubble is encoded as all-zero (which decodes to a harmless
  // ADDI x0,x0,0 -> no architectural effect, commit_valid forced low).
  logic [31:0] if_instr;
  assign if_instr = imem_rdata;

  // =========================================================================
  // IF/ID pipeline register
  // =========================================================================
  logic [31:0] id_pc, id_instr;
  logic        id_valid;       // 0 => bubble

  // IF/ID update has three modes with this priority:
  //   flush (redirect or ECALL-in-flight or halted) -> insert a bubble
  //   hold  (load-use stall)                        -> keep current contents
  //   normal                                        -> latch the fetched instr
  logic if_id_flush, if_id_hold;
  assign if_id_flush = redirect | ex_halt_req | halt_q;
  assign if_id_hold  = stall_load_use & ~if_id_flush;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      id_pc    <= 32'd0;
      id_instr <= 32'd0;
      id_valid <= 1'b0;
    end else if (if_id_flush) begin
      id_instr <= 32'd0;
      id_valid <= 1'b0;
    end else if (if_id_hold) begin
      // hold current IF/ID contents (load-use stall)
    end else begin
      id_pc    <= pc_if;
      id_instr <= if_instr;
      id_valid <= 1'b1;
    end
  end

  // =========================================================================
  // ID stage: decode + regfile read + immediate
  // =========================================================================
  logic        id_reg_write, id_mem_read, id_mem_write;
  logic        id_is_branch, id_is_jal, id_is_jalr, id_is_system, id_illegal;
  logic [2:0]  id_funct3;
  wbsel_e      id_wb_sel;
  alu_op_e     id_alu_op;
  asel_e       id_alu_a_sel;
  bsel_e       id_alu_b_sel;

  control u_ctrl (
      .instr     (id_instr),
      .reg_write (id_reg_write),
      .mem_read  (id_mem_read),
      .mem_write (id_mem_write),
      .wb_sel    (id_wb_sel),
      .alu_op    (id_alu_op),
      .alu_a_sel (id_alu_a_sel),
      .alu_b_sel (id_alu_b_sel),
      .is_branch (id_is_branch),
      .is_jal    (id_is_jal),
      .is_jalr   (id_is_jalr),
      .funct3    (id_funct3),
      .is_system (id_is_system),
      .illegal   (id_illegal)
  );

  logic [31:0] id_imm;
  imm_gen u_imm (.instr(id_instr), .imm(id_imm));

  logic [4:0]  id_rs1, id_rs2, id_rd;
  logic [31:0] rf_rs1, rf_rs2;
  assign id_rs1 = id_instr[19:15];
  assign id_rs2 = id_instr[24:20];
  assign id_rd  = id_instr[11:7];

  // Regfile written from WB (write-first: same-cycle write visible to reads).
  logic        wb_reg_we;
  logic [4:0]  wb_rd;
  logic [31:0] wb_value;

  regfile #(.WRITE_FIRST(1'b1)) u_rf (
      .clk      (clk),
      .rs1_addr (id_rs1),
      .rs2_addr (id_rs2),
      .rs1_data (rf_rs1),
      .rs2_data (rf_rs2),
      .we       (wb_reg_we),
      .rd_addr  (wb_rd),
      .rd_data  (wb_value)
  );

  // =========================================================================
  // ID/EX pipeline register
  // =========================================================================
  logic [31:0] ex_pc, ex_imm, ex_rs1_val, ex_rs2_val;
  logic [4:0]  ex_rs1, ex_rs2, ex_rd;
  logic [2:0]  ex_funct3;
  logic        ex_reg_write, ex_mem_read, ex_mem_write;
  logic        ex_is_branch, ex_is_jal, ex_is_jalr, ex_is_system;
  logic        ex_valid;
  wbsel_e      ex_wb_sel;
  alu_op_e     ex_alu_op;
  asel_e       ex_alu_a_sel;
  bsel_e       ex_alu_b_sel;
  logic [31:0] ex_instr;

  // Bubble into EX when: redirect (younger instr killed), load-use stall, the
  // ID slot is itself a bubble, or an ECALL is in flight (younger instruction
  // in ID must be squashed so nothing past the halt point executes).
  logic ex_bubble;
  assign ex_bubble = redirect | stall_load_use | ~id_valid | ex_halt_req;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ex_valid     <= 1'b0;
      ex_reg_write <= 1'b0;
      ex_mem_read  <= 1'b0;
      ex_mem_write <= 1'b0;
      ex_is_branch <= 1'b0;
      ex_is_jal    <= 1'b0;
      ex_is_jalr   <= 1'b0;
      ex_is_system <= 1'b0;
      ex_rd        <= 5'd0;
      ex_instr     <= 32'd0;
    end else begin
      if (ex_bubble) begin
        ex_valid     <= 1'b0;
        ex_reg_write <= 1'b0;
        ex_mem_read  <= 1'b0;
        ex_mem_write <= 1'b0;
        ex_is_branch <= 1'b0;
        ex_is_jal    <= 1'b0;
        ex_is_jalr   <= 1'b0;
        ex_is_system <= 1'b0;
        ex_rd        <= 5'd0;
        ex_instr     <= 32'd0;
      end else begin
        ex_valid     <= 1'b1;
        ex_pc        <= id_pc;
        ex_imm       <= id_imm;
        ex_rs1_val   <= rf_rs1;
        ex_rs2_val   <= rf_rs2;
        ex_rs1       <= id_rs1;
        ex_rs2       <= id_rs2;
        ex_rd        <= id_rd;
        ex_funct3    <= id_funct3;
        ex_reg_write <= id_reg_write;
        ex_mem_read  <= id_mem_read;
        ex_mem_write <= id_mem_write;
        ex_is_branch <= id_is_branch;
        ex_is_jal    <= id_is_jal;
        ex_is_jalr   <= id_is_jalr;
        ex_is_system <= id_is_system;
        ex_wb_sel    <= id_wb_sel;
        ex_alu_op    <= id_alu_op;
        ex_alu_a_sel <= id_alu_a_sel;
        ex_alu_b_sel <= id_alu_b_sel;
        ex_instr     <= id_instr;
      end
    end
  end

  // =========================================================================
  // EX stage: forwarding, ALU, branch/jump resolution
  // =========================================================================
  // Forwarding mux selects, computed by the hazard unit below.
  logic [1:0] fwd_a, fwd_b;  // 0=reg, 1=from EX/MEM, 2=from MEM/WB

  logic [31:0] mem_alu_result;  // EX/MEM stage ALU result (one ahead)
  // wb_value is the MEM/WB writeback value (two ahead).

  logic [31:0] ex_op1, ex_op2;  // operands after forwarding (register values)
  always_comb begin
    unique case (fwd_a)
      2'd1:    ex_op1 = mem_alu_result;
      2'd2:    ex_op1 = wb_value;
      default: ex_op1 = ex_rs1_val;
    endcase
    unique case (fwd_b)
      2'd1:    ex_op2 = mem_alu_result;
      2'd2:    ex_op2 = wb_value;
      default: ex_op2 = ex_rs2_val;
    endcase
  end

  // ALU operand A/B selection (PC / zero / immediate) on top of forwarding.
  logic [31:0] alu_a, alu_b, alu_y;
  always_comb begin
    unique case (ex_alu_a_sel)
      ASEL_RS1:  alu_a = ex_op1;
      ASEL_PC:   alu_a = ex_pc;
      ASEL_ZERO: alu_a = 32'd0;
      default:   alu_a = ex_op1;
    endcase
  end
  assign alu_b = (ex_alu_b_sel == BSEL_IMM) ? ex_imm : ex_op2;

  alu u_alu (.op(ex_alu_op), .a(alu_a), .b(alu_b), .y(alu_y));

  // Branch comparison uses the forwarded register operands (not the ALU mux).
  logic ex_branch_taken;
  branch_cmp u_bcmp (
      .funct3 (ex_funct3),
      .a      (ex_op1),
      .b      (ex_op2),
      .take   (ex_branch_taken)
  );

  // Branch/jump targets.
  logic [31:0] ex_pc_plus4, ex_target, ex_jalr_target;
  assign ex_pc_plus4   = ex_pc + 32'd4;
  assign ex_target     = ex_pc + ex_imm;                 // branch / JAL
  assign ex_jalr_target = (ex_op1 + ex_imm) & ~32'd1;    // JALR

  // Resolution: redirect the PC when a valid EX instruction is a taken branch
  // or any jump. Predict-not-taken => only taken/jumps redirect.
  logic ex_take_branch_or_jump;
  assign ex_take_branch_or_jump =
      ex_valid & ((ex_is_branch & ex_branch_taken) | ex_is_jal | ex_is_jalr);

  always_comb begin
    redirect    = ex_take_branch_or_jump;
    if (ex_is_jalr) redirect_pc = ex_jalr_target;
    else            redirect_pc = ex_target;
  end

  // ECALL/EBREAK in EX is the halt point (freezes the front end, squashes
  // younger instructions). The instruction still flows to WB and retires.
  assign ex_halt_req = ex_valid & ex_is_system;

  // Result that travels to MEM/WB: ALU output, or PC+4 for JAL/JALR link.
  logic [31:0] ex_result;
  always_comb begin
    if (ex_is_jal | ex_is_jalr) ex_result = ex_pc_plus4;
    else                        ex_result = alu_y;
  end

  // =========================================================================
  // EX/MEM pipeline register
  // =========================================================================
  logic [31:0] mem_pc, mem_result, mem_store_data, mem_addr_c, mem_instr;
  logic [4:0]  mem_rd;
  logic [2:0]  mem_funct3;
  logic        mem_reg_write, mem_mem_read, mem_mem_write, mem_is_system;
  logic        mem_valid;
  wbsel_e      mem_wb_sel;

  assign mem_alu_result = mem_result;  // forwarding source (EX/MEM)

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mem_valid     <= 1'b0;
      mem_reg_write <= 1'b0;
      mem_mem_read  <= 1'b0;
      mem_mem_write <= 1'b0;
      mem_is_system <= 1'b0;
      mem_rd        <= 5'd0;
      mem_instr     <= 32'd0;
    end else begin
      // EX always advances (no stall sinks below EX in this design); on an EX
      // bubble the valid bit is simply 0.
      mem_valid     <= ex_valid;
      mem_pc        <= ex_pc;
      mem_result    <= ex_result;
      mem_store_data<= ex_op2;          // forwarded rs2 for stores
      mem_addr_c    <= alu_y;           // effective address (rs1+imm)
      mem_rd        <= ex_rd;
      mem_funct3    <= ex_funct3;
      mem_reg_write <= ex_reg_write & ex_valid;
      mem_mem_read  <= ex_mem_read  & ex_valid;
      mem_mem_write <= ex_mem_write & ex_valid;
      mem_is_system <= ex_is_system & ex_valid;
      mem_wb_sel    <= ex_wb_sel;
      mem_instr     <= ex_valid ? ex_instr : 32'd0;
    end
  end

  // =========================================================================
  // MEM stage: data memory access
  // =========================================================================
  logic [3:0]  mem_wstrb;
  logic [31:0] mem_wdata_aligned, mem_load_result;

  store_align u_st (
      .funct3  (mem_funct3),
      .addr_lo (mem_addr_c[1:0]),
      .data_in (mem_store_data),
      .wstrb   (mem_wstrb),
      .data_out(mem_wdata_aligned)
  );

  load_extend u_ld (
      .funct3  (mem_funct3),
      .addr_lo (mem_addr_c[1:0]),
      .data_in (dmem_rdata),
      .data_out(mem_load_result)
  );

  assign dmem_addr  = mem_addr_c;
  assign dmem_wdata = mem_wdata_aligned;
  assign dmem_wstrb = mem_wstrb;
  assign dmem_we    = mem_mem_write;
  assign dmem_re    = mem_mem_read;

  // =========================================================================
  // MEM/WB pipeline register
  // =========================================================================
  logic [31:0] wb_pc, wb_alu_result, wb_load_result, wb_instr;
  logic [4:0]  wb_rd_q;
  logic        wb_reg_write_q, wb_is_system, wb_valid;
  logic        wb_mem_read, wb_mem_write;
  logic [31:0] wb_mem_addr;
  wbsel_e      wb_wb_sel;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      wb_valid       <= 1'b0;
      wb_reg_write_q <= 1'b0;
      wb_is_system   <= 1'b0;
      wb_rd_q        <= 5'd0;
      wb_instr       <= 32'd0;
      wb_mem_read    <= 1'b0;
      wb_mem_write   <= 1'b0;
    end else begin
      wb_valid       <= mem_valid;
      wb_pc          <= mem_pc;
      wb_alu_result  <= mem_result;
      wb_load_result <= mem_load_result;
      wb_rd_q        <= mem_rd;
      wb_reg_write_q <= mem_reg_write;
      wb_is_system   <= mem_is_system;
      wb_wb_sel      <= mem_wb_sel;
      wb_instr       <= mem_instr;
      wb_mem_read    <= mem_mem_read;
      wb_mem_write   <= mem_mem_write;
      wb_mem_addr    <= mem_addr_c;
    end
  end

  // =========================================================================
  // WB stage: writeback select + commit
  // =========================================================================
  always_comb begin
    unique case (wb_wb_sel)
      WB_ALU: wb_value = wb_alu_result;
      WB_MEM: wb_value = wb_load_result;
      WB_PC4: wb_value = wb_alu_result; // link value already placed in result
      default: wb_value = wb_alu_result;
    endcase
  end

  assign wb_reg_we = wb_reg_write_q & wb_valid;
  assign wb_rd     = wb_rd_q;

  // Halt: when a SYSTEM instruction reaches WB, latch halt (after it retires).
  logic halt_set;
  assign halt_set = wb_valid & wb_is_system;

  // Commit observation (retire = leaving WB).
  assign commit_pc        = wb_pc;
  assign commit_instr     = wb_instr;
  assign commit_valid     = wb_valid;
  assign commit_reg_we    = wb_reg_we & (wb_rd_q != 5'd0);
  assign commit_rd        = wb_rd_q;
  assign commit_rd_val    = wb_value;
  assign commit_mem_read  = wb_mem_read;
  assign commit_mem_write = wb_mem_write;
  assign commit_mem_addr  = wb_mem_addr;

  // =========================================================================
  // Hazard / forwarding unit
  // =========================================================================
  // Forward to EX operands. Priority: the closer (EX/MEM) stage wins over the
  // farther (MEM/WB) stage when both produce the same register.
  always_comb begin
    // rs1 forwarding
    if (mem_reg_write && (mem_rd != 5'd0) && (mem_rd == ex_rs1))
      fwd_a = 2'd1;                                   // EX/MEM -> EX
    else if (wb_reg_we && (wb_rd_q != 5'd0) && (wb_rd_q == ex_rs1))
      fwd_a = 2'd2;                                   // MEM/WB -> EX
    else
      fwd_a = 2'd0;

    // rs2 forwarding
    if (mem_reg_write && (mem_rd != 5'd0) && (mem_rd == ex_rs2))
      fwd_b = 2'd1;
    else if (wb_reg_we && (wb_rd_q != 5'd0) && (wb_rd_q == ex_rs2))
      fwd_b = 2'd2;
    else
      fwd_b = 2'd0;
  end

  // Load-use stall: a load currently in EX whose destination is read by the
  // instruction in ID. The load's data is not available until after MEM, so a
  // single-cycle stall is required (forwarding alone cannot cover it).
  logic id_uses_rs1, id_uses_rs2;
  // Conservatively: ID reads rs1 unless it is LUI/AUIPC/JAL (which don't use
  // rs1); ID reads rs2 only for OP (reg-reg), STORE, and BRANCH.
  logic [6:0] id_opcode;
  assign id_opcode = id_instr[6:0];
  assign id_uses_rs1 = id_valid &&
      (id_opcode != OP_LUI) && (id_opcode != OP_AUIPC) &&
      (id_opcode != OP_JAL);
  assign id_uses_rs2 = id_valid &&
      ((id_opcode == OP_REG) || (id_opcode == OP_STORE) ||
       (id_opcode == OP_BRANCH));

  always_comb begin
    stall_load_use = 1'b0;
    if (ex_valid && ex_mem_read && (ex_rd != 5'd0)) begin
      if ((id_uses_rs1 && (id_rs1 == ex_rd)) ||
          (id_uses_rs2 && (id_rs2 == ex_rd)))
        stall_load_use = 1'b1;
    end
  end

  // Keep illegal observable (TB assertions) without an unused-signal warning.
  // verilator lint_off UNUSEDSIGNAL
  wire _unused = &{1'b0, id_illegal, ex_instr[0]};
  // verilator lint_on UNUSEDSIGNAL

endmodule : core_pipeline
