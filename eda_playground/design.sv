`timescale 1ns/1ps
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
// Asynchronous FIFO, Gray-pointer style, first-word-fall-through read.
// DEPTH = 2**ASIZE. Pointers carry one extra bit to tell full from empty.
// The BUG_* defines inject known bugs so you can prove the testbench finds them.
module async_fifo #(parameter int DSIZE = 8, parameter int ASIZE = 4) (
  input  logic             wclk, wrst_n, winc,
  input  logic [DSIZE-1:0] wdata,
  output logic             wfull,
  input  logic             rclk, rrst_n, rinc,
  output logic [DSIZE-1:0] rdata,
  output logic             rempty
);
  localparam int DEPTH = 1 << ASIZE;

  logic [DSIZE-1:0] mem [DEPTH];
  logic [ASIZE:0] wbin, wbin_next, wptr, wptr_next, wq2_rptr;
  logic [ASIZE:0] rbin, rbin_next, rptr, rptr_next, rq2_wptr;
  logic           wen, ren, wfull_next, rempty_next;

  // ---------------- clock domain crossing ----------------
  sync_2ff #(ASIZE+1) u_sync_r2w (.clk(wclk), .rst_n(wrst_n), .d(rptr), .q(wq2_rptr));
  sync_2ff #(ASIZE+1) u_sync_w2r (.clk(rclk), .rst_n(rrst_n), .d(wptr), .q(rq2_wptr));

  // ---------------- write domain ----------------
  assign wen       = winc & ~wfull;
  assign wbin_next = wbin + (ASIZE+1)'(wen);
`ifdef BUG_BIN_PTR            // binary pointer crosses the clock domains
  assign wptr_next  = wbin_next;
  assign wfull_next = (wptr_next == {~wq2_rptr[ASIZE], wq2_rptr[ASIZE-1:0]});
`else
  assign wptr_next  = (wbin_next >> 1) ^ wbin_next;
  `ifdef BUG_FULL             // only the MSB inverted: wrong for Gray code
  assign wfull_next = (wptr_next == {~wq2_rptr[ASIZE], wq2_rptr[ASIZE-1:0]});
  `else
  assign wfull_next = (wptr_next == {~wq2_rptr[ASIZE:ASIZE-1], wq2_rptr[ASIZE-2:0]});
  `endif
`endif

  always_ff @(posedge wclk or negedge wrst_n)
    if (!wrst_n) begin wbin <= '0; wptr <= '0; wfull <= 1'b0; end
    else         begin wbin <= wbin_next; wptr <= wptr_next; wfull <= wfull_next; end

  always_ff @(posedge wclk)
`ifdef BUG_OVERWRITE          // memory write not blocked when full
    if (winc) mem[wbin[ASIZE-1:0]] <= wdata;
`else
    if (wen)  mem[wbin[ASIZE-1:0]] <= wdata;
`endif

  // ---------------- read domain ----------------
  assign ren       = rinc & ~rempty;
  assign rbin_next = rbin + (ASIZE+1)'(ren);
`ifdef BUG_BIN_PTR
  assign rptr_next   = rbin_next;
`else
  assign rptr_next   = (rbin_next >> 1) ^ rbin_next;
`endif
`ifdef BUG_EMPTY              // compares the current pointer: empty is a cycle late
  assign rempty_next = (rptr == rq2_wptr);
`else
  assign rempty_next = (rptr_next == rq2_wptr);
`endif

  always_ff @(posedge rclk or negedge rrst_n)
    if (!rrst_n) begin rbin <= '0; rptr <= '0; rempty <= 1'b1; end
    else         begin rbin <= rbin_next; rptr <= rptr_next; rempty <= rempty_next; end

`ifdef BUG_ORDER              // neighbouring words come out swapped
  assign rdata = mem[rbin[ASIZE-1:0] ^ ASIZE'(1)];
`else
  assign rdata = mem[rbin[ASIZE-1:0]];
`endif
endmodule
