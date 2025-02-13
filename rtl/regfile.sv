// regfile.sv
// 32x32 RISC-V general-purpose register file. x0 is hardwired to zero.
//
// Two asynchronous (combinational) read ports and one synchronous write port,
// the classic arrangement for a single-cycle / 5-stage RISC datapath. A write
// to x0 is ignored. Same-cycle read-during-write returns the OLD value here;
// the pipeline handles WB->ID visibility via a write-first regfile variant
// (parameter) plus forwarding, see below.

module regfile #(
    // When 1, a read in the same cycle as a write to the same address returns
    // the NEW data (transparent / write-first). The 5-stage pipeline enables
    // this so a WB-stage write is visible to an ID-stage read in one cycle,
    // which removes the need to forward all the way from WB to ID.
    parameter bit WRITE_FIRST = 1'b0
) (
    input  logic        clk,

    input  logic [4:0]  rs1_addr,
    input  logic [4:0]  rs2_addr,
    output logic [31:0] rs1_data,
    output logic [31:0] rs2_data,

    input  logic        we,
    input  logic [4:0]  rd_addr,
    input  logic [31:0] rd_data
);

  // 31 architectural registers; index 0 is never stored (x0 == 0).
  logic [31:0] xr [1:31];

  // Synchronous write; writes to x0 are dropped.
  always_ff @(posedge clk) begin
    if (we && rd_addr != 5'd0) begin
      xr[rd_addr] <= rd_data;
    end
  end

  // Combinational reads with x0 forced to zero.
  function automatic logic [31:0] read_reg(input logic [4:0] a);
    if (a == 5'd0) begin
      return 32'd0;
    end else if (WRITE_FIRST && we && (a == rd_addr) && (rd_addr != 5'd0)) begin
      return rd_data;  // transparent forward of this cycle's write
    end else begin
      return xr[a];
    end
  endfunction

  assign rs1_data = read_reg(rs1_addr);
  assign rs2_data = read_reg(rs2_addr);

endmodule : regfile
