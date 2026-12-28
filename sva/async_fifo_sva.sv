// Assertions, attached to async_fifo by the bind statement in tb_top (no RTL edits).
module async_fifo_sva #(parameter int ASIZE = 4) (
  input logic wclk, wrst_n, winc, wfull,
  input logic rclk, rrst_n, rinc, rempty,
  input logic [ASIZE:0] wbin, wptr, wq2_rptr, rbin, rptr, rq2_wptr
);
  localparam int DEPTH = 1 << ASIZE;
  // True occupancy. Reads both domains, which is fine in simulation only.
  logic [ASIZE:0] level;
  assign level = wbin - rbin;

  // Count failures so the testbench can include them in the PASS/FAIL verdict.
  int n_err = 0;
  function automatic void fail(string msg);
    n_err++;
    $error("%s", msg);
  endfunction

  // ---------- write domain ----------
  // W1: reset state
  a_wr_reset: assert property (@(posedge wclk) !wrst_n |-> (!wfull && wptr == 0 && wbin == 0))
    else fail("SVA W1: write side not cleared by reset");
  // W2: accepted write advances the pointer by one
  a_wr_advance: assert property (@(posedge wclk) disable iff (!wrst_n)
    (winc && !wfull) |=> (wbin == (ASIZE+1)'($past(wbin) + 1'b1)))
    else fail("SVA W2: write pointer did not advance");
  // W3: pointer holds when idle or full (overflow protection)
  a_wr_hold: assert property (@(posedge wclk) disable iff (!wrst_n)
    (!winc || wfull) |=> $stable(wbin))
    else fail("SVA W3: write pointer moved without an accepted write");
  // W4: pointer sent across the CDC changes at most one bit per clock
  a_wptr_gray: assert property (@(posedge wclk) disable iff (!wrst_n)
    ##1 $onehot0(wptr ^ $past(wptr)))
    else fail("SVA W4: wptr changed more than one bit");
  // W5: never more than DEPTH entries
  a_no_overflow: assert property (@(posedge wclk) disable iff (!wrst_n) level <= DEPTH)
    else fail("SVA W5: occupancy above DEPTH");
  // W6: a really full FIFO must say full
  a_full_when_full: assert property (@(posedge wclk) disable iff (!wrst_n)
    (level == DEPTH) |-> wfull)
    else fail("SVA W6: FIFO is full but wfull is low");
  // W7: full may be late to clear (synchronizer delay) but not stuck
  a_full_clears: assert property (@(posedge wclk) disable iff (!wrst_n)
    (wfull && level < DEPTH) |-> ##[1:4] !wfull)
    else fail("SVA W7: wfull stuck high");
  // W8: no X on control
  a_wr_known: assert property (@(posedge wclk) disable iff (!wrst_n) !$isunknown({winc, wfull}))
    else fail("SVA W8: X on write control");

  // ---------- read domain ----------
  a_rd_reset: assert property (@(posedge rclk) !rrst_n |-> (rempty && rptr == 0 && rbin == 0))
    else fail("SVA R1: read side not cleared by reset");
  a_rd_advance: assert property (@(posedge rclk) disable iff (!rrst_n)
    (rinc && !rempty) |=> (rbin == (ASIZE+1)'($past(rbin) + 1'b1)))
    else fail("SVA R2: read pointer did not advance");
  a_rd_hold: assert property (@(posedge rclk) disable iff (!rrst_n)
    (!rinc || rempty) |=> $stable(rbin))
    else fail("SVA R3: read pointer moved without an accepted read");
  a_rptr_gray: assert property (@(posedge rclk) disable iff (!rrst_n)
    ##1 $onehot0(rptr ^ $past(rptr)))
    else fail("SVA R4: rptr changed more than one bit");
  a_empty_when_empty: assert property (@(posedge rclk) disable iff (!rrst_n)
    (level == 0) |-> rempty)
    else fail("SVA R5: FIFO is empty but rempty is low");
  a_empty_clears: assert property (@(posedge rclk) disable iff (!rrst_n)
    (rempty && level != 0) |-> ##[1:4] !rempty)
    else fail("SVA R6: rempty stuck high");
  a_rd_known: assert property (@(posedge rclk) disable iff (!rrst_n) !$isunknown({rinc, rempty}))
    else fail("SVA R7: X on read control");

  // ---------- cover properties: did the interesting scenarios happen? ----------
  c_write_when_full:  cover property (@(posedge wclk) disable iff (!wrst_n) winc && wfull);
  c_read_when_empty:  cover property (@(posedge rclk) disable iff (!rrst_n) rinc && rempty);
  c_full_rises:       cover property (@(posedge wclk) disable iff (!wrst_n) !wfull ##1 wfull);
  c_full_falls:       cover property (@(posedge wclk) disable iff (!wrst_n) wfull ##1 !wfull);
  c_empty_rises:      cover property (@(posedge rclk) disable iff (!rrst_n) !rempty ##1 rempty);
  c_back2back_writes: cover property (@(posedge wclk) disable iff (!wrst_n)
                        (winc && !wfull) ##1 (winc && !wfull) ##1 (winc && !wfull));
  c_wptr_wrap:        cover property (@(posedge wclk) disable iff (!wrst_n) (&wbin) ##1 (wbin == 0));
  c_rptr_wrap:        cover property (@(posedge rclk) disable iff (!rrst_n) (&rbin) ##1 (rbin == 0));
endmodule
