// Two-flop synchronizer. Only ever feed it a Gray-coded (1-bit-change) bus.
module sync_2ff #(parameter int W = 5) (
  input  logic         clk, rst_n,
  input  logic [W-1:0] d,
  output logic [W-1:0] q
);
  logic [W-1:0] meta;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) {q, meta} <= '0;
    else        {q, meta} <= {meta, d};
endmodule
