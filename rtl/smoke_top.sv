// smoke_top.sv
// Trivial module used only to prove the Verilator build/lint flow end to end
// before the real core exists. Counts cycles and raises `done` at `LIMIT`.
// Not part of the CPU; kept tiny and self-checking via the smoke TB.

module smoke_top #(
    parameter int unsigned LIMIT = 10
) (
    input  logic        clk,
    input  logic        rst_n,
    output logic [31:0] count,
    output logic        done
);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      count <= '0;
      done  <= 1'b0;
    end else if (!done) begin
      if (count == LIMIT - 1) begin
        done  <= 1'b1;
        count <= count + 1;
      end else begin
        count <= count + 1;
      end
    end
  end

endmodule : smoke_top
