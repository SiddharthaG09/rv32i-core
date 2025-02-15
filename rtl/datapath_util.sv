// datapath_util.sv
// Small shared combinational datapath helpers used by both cores:
//   - branch_cmp:  evaluates the six RV32I branch conditions
//   - store_align: builds byte-enable + aligned write data for SB/SH/SW
//   - load_extend: aligns and sign/zero-extends SB/SH/SW load results
//
// All pure combinational; no state. Keeping these out of the cores avoids
// duplicating the sub-word memory logic between single-cycle and pipeline.

// --------------------------------------------------------------------------
// Branch comparator: take = (condition holds) for the given funct3.
// --------------------------------------------------------------------------
module branch_cmp
  import rv32i_pkg::*;
(
    input  logic [2:0]  funct3,
    input  logic [31:0] a,
    input  logic [31:0] b,
    output logic        take
);
  always_comb begin
    unique case (funct3)
      F3_BEQ:  take = (a == b);
      F3_BNE:  take = (a != b);
      F3_BLT:  take = ($signed(a) <  $signed(b));
      F3_BGE:  take = ($signed(a) >= $signed(b));
      F3_BLTU: take = (a <  b);
      F3_BGEU: take = (a >= b);
      default: take = 1'b0;
    endcase
  end
endmodule : branch_cmp

// --------------------------------------------------------------------------
// Store aligner: from funct3 (SB/SH/SW) and the low two address bits, produce
// a 4-bit byte-enable and the write data positioned into the correct lanes.
// --------------------------------------------------------------------------
module store_align
  import rv32i_pkg::*;
(
    input  logic [2:0]  funct3,
    input  logic [1:0]  addr_lo,
    input  logic [31:0] data_in,
    output logic [3:0]  wstrb,
    output logic [31:0] data_out
);
  always_comb begin
    wstrb    = 4'b0000;
    data_out = data_in;
    unique case (funct3)
      F3_SB: begin
        wstrb    = 4'b0001 << addr_lo;
        data_out = data_in << (8 * addr_lo);
      end
      F3_SH: begin
        // Halfword aligned to bit 1 of the address (lanes 0-1 or 2-3).
        wstrb    = addr_lo[1] ? 4'b1100 : 4'b0011;
        data_out = data_in << (8 * {addr_lo[1], 1'b0});
      end
      F3_SW: begin
        wstrb    = 4'b1111;
        data_out = data_in;
      end
      default: begin
        wstrb    = 4'b0000;
        data_out = data_in;
      end
    endcase
  end
endmodule : store_align

// --------------------------------------------------------------------------
// Load extender: align the raw memory word by address and apply the LB/LH/LW/
// LBU/LHU sign- or zero-extension rule.
// --------------------------------------------------------------------------
module load_extend
  import rv32i_pkg::*;
(
    input  logic [2:0]  funct3,
    input  logic [1:0]  addr_lo,
    input  logic [31:0] data_in,
    output logic [31:0] data_out
);
  logic [7:0]  b;   // selected byte for LB/LBU
  logic [15:0] h;   // selected halfword for LH/LHU

  // Byte select by addr_lo[1:0]; halfword select by addr_lo[1]. Explicit muxes
  // (rather than a 32-bit variable shift) so no intermediate bits go unused.
  always_comb begin
    unique case (addr_lo)
      2'b00: b = data_in[7:0];
      2'b01: b = data_in[15:8];
      2'b10: b = data_in[23:16];
      2'b11: b = data_in[31:24];
      default: b = data_in[7:0];
    endcase
    h = addr_lo[1] ? data_in[31:16] : data_in[15:0];

    unique case (funct3)
      F3_LB:  data_out = {{24{b[7]}},  b};
      F3_LH:  data_out = {{16{h[15]}}, h};
      F3_LW:  data_out = data_in;            // word is aligned
      F3_LBU: data_out = {24'b0, b};
      F3_LHU: data_out = {16'b0, h};
      default: data_out = data_in;
    endcase
  end
endmodule : load_extend
