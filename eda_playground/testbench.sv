`timescale 1ns/1ps
interface fifo_if #(parameter int DSIZE = 8, parameter int ASIZE = 4)
                   (input logic wclk, input logic rclk);
  logic             wrst_n, winc, wfull;
  logic [DSIZE-1:0] wdata;
  logic             rrst_n, rinc, rempty;
  logic [DSIZE-1:0] rdata;
  logic [ASIZE:0]   level;     // white-box probe, used for coverage only

  // Clocking blocks remove TB/DUT races: sample just before, drive just after.
  clocking wdrv_cb @(posedge wclk); default input #1step output #1; output winc, wdata; endclocking
  clocking rdrv_cb @(posedge rclk); default input #1step output #1; output rinc;        endclocking
  clocking wmon_cb @(posedge wclk); default input #1step; input wrst_n, winc, wdata, wfull, level; endclocking
  clocking rmon_cb @(posedge rclk); default input #1step; input rrst_n, rinc, rdata, rempty, level; endclocking
endinterface
package fifo_pkg;
  parameter int DSIZE = 8;
  parameter int ASIZE = 4;
  parameter int DEPTH = 1 << ASIZE;
  typedef virtual fifo_if #(DSIZE, ASIZE) vif_t;

  // ---------- stimulus items: one item = one clock cycle ----------
  class wr_item;
    int unsigned pct = 50;                 // chance of a write this cycle
    rand bit             en;
    rand bit [DSIZE-1:0] data;
    constraint c_en   { en dist {1 := pct, 0 := 100 - pct}; }
    constraint c_data { data dist {8'h00 := 5, 8'hFF := 5, [8'h01:8'hFE] :/ 90}; }
  endclass

  class rd_item;
    int unsigned pct = 50;
    rand bit en;
    constraint c_en { en dist {1 := pct, 0 := 100 - pct}; }
  endclass

  // ---------- functional coverage ----------
  class fifo_cov;
    covergroup cg_write with function sample(bit inc, bit full, bit [DSIZE-1:0] data, int lvl);
      cp_inc:   coverpoint inc  { bins idle = {0};     bins req  = {1}; }
      cp_full:  coverpoint full { bins not_full = {0}; bins full = {1}; }
      cp_level: coverpoint lvl  { bins empty = {0};        bins low  = {[1:4]};
                                  bins mid   = {[5:11]};   bins high = {[12:DEPTH-1]};
                                  bins full  = {DEPTH}; }
      cp_data:  coverpoint data iff (inc && !full) { bins zero = {8'h00};         bins ones = {8'hFF};
                                  bins lo   = {[8'h01:8'h7F]}; bins hi   = {[8'h80:8'hFE]}; }
      x_inc_full: cross cp_inc, cp_full;   // includes write-while-full
    endgroup
    covergroup cg_read with function sample(bit inc, bit empty, int lvl);
      cp_inc:   coverpoint inc   { bins idle = {0};      bins req   = {1}; }
      cp_empty: coverpoint empty { bins not_empty = {0}; bins empty = {1}; }
      cp_level: coverpoint lvl   { bins empty = {0};      bins low  = {[1:4]};
                                   bins mid   = {[5:11]}; bins high = {[12:DEPTH-1]};
                                   bins full  = {DEPTH}; }
      x_inc_empty: cross cp_inc, cp_empty; // includes read-while-empty
    endgroup
    covergroup cg_clocks with function sample(int wp, int rp);
      cp_ratio: coverpoint (wp < rp ? 0 : wp == rp ? 1 : 2) {
        bins write_faster = {0}; bins same = {1}; bins read_faster = {2}; }
    endgroup
    // Sampled at the moment reset is asserted.
    covergroup cg_reset with function sample(int lvl, bit traffic);
      cp_level:   coverpoint lvl { bins empty = {0}; bins partial = {[1:DEPTH-1]};
                                   bins full  = {DEPTH}; }
      cp_traffic: coverpoint traffic { bins stopped = {0}; bins running = {1}; }
    endgroup
    function new();
      cg_write = new(); cg_read = new(); cg_clocks = new(); cg_reset = new();
    endfunction
  endclass

  // ---------- scoreboard: a queue is the reference model ----------
  class scoreboard;
    bit [DSIZE-1:0] exp_q[$];
    int n_wr, n_rd, n_err;
    function void push(bit [DSIZE-1:0] d); exp_q.push_back(d); n_wr++; endfunction
    function void check(logic [DSIZE-1:0] d);   // logic, so an X is caught
      bit [DSIZE-1:0] e;
      n_rd++;
      if (exp_q.size() == 0) begin
        n_err++; $error("SB: read %02h but nothing was expected", d);
        return;
      end
      e = exp_q.pop_front();
      if (d !== e) begin n_err++; $error("SB: expected %02h, got %02h", e, d); end
    endfunction
    function void flush(); exp_q.delete(); endfunction
  endclass

  // ---------- environment: drivers + monitors ----------
  class fifo_env;
    vif_t      vif;
    scoreboard sb  = new();
    fifo_cov   cov = new();
    function new(vif_t v); vif = v; endfunction

    task drive_wr(int cycles, int pct);
      wr_item it = new();
      it.pct = pct;
      repeat (cycles) begin
        if (it.randomize() == 0) $fatal(1, "wr_item randomize failed");
        @(vif.wdrv_cb);
        vif.wdrv_cb.winc  <= it.en;
        vif.wdrv_cb.wdata <= it.data;
      end
      @(vif.wdrv_cb) vif.wdrv_cb.winc <= 1'b0;
    endtask

    task drive_rd(int cycles, int pct);
      rd_item it = new();
      it.pct = pct;
      repeat (cycles) begin
        if (it.randomize() == 0) $fatal(1, "rd_item randomize failed");
        @(vif.rdrv_cb) vif.rdrv_cb.rinc <= it.en;
      end
      @(vif.rdrv_cb) vif.rdrv_cb.rinc <= 1'b0;
    endtask

    // Monitors only observe pins. They decide what was really accepted.
    task mon_wr();
      forever begin
        @(vif.wmon_cb);
        if (vif.wmon_cb.wrst_n) begin
          cov.cg_write.sample(vif.wmon_cb.winc, vif.wmon_cb.wfull, vif.wmon_cb.wdata,
                              int'(vif.wmon_cb.level));
          if (vif.wmon_cb.winc && !vif.wmon_cb.wfull) sb.push(vif.wmon_cb.wdata);
        end
      end
    endtask
    task mon_rd();
      forever begin
        @(vif.rmon_cb);
        if (vif.rmon_cb.rrst_n) begin
          cov.cg_read.sample(vif.rmon_cb.rinc, vif.rmon_cb.rempty, int'(vif.rmon_cb.level));
          if (vif.rmon_cb.rinc && !vif.rmon_cb.rempty) sb.check(vif.rmon_cb.rdata);
        end
      end
    endtask
    task start(); fork mon_wr(); mon_rd(); join_none endtask

    // Assert both resets together, release each one in its own clock domain.
    task reset();
      cov.cg_reset.sample(int'(vif.level), vif.winc | vif.rinc);
      vif.wrst_n = 0; vif.rrst_n = 0;
      vif.winc = 0; vif.wdata = 0; vif.rinc = 0;
      sb.flush();
      fork
        begin repeat (4) @(negedge vif.wclk); vif.wrst_n = 1; end
        begin repeat (4) @(negedge vif.rclk); vif.rrst_n = 1; end
      join
    endtask

    // One phase: both sides run in parallel with their own activity level.
    task phase(int wcyc, int wpct, int rcyc, int rpct);
      fork drive_wr(wcyc, wpct); drive_rd(rcyc, rpct); join
    endtask
    task drain(); phase(1, 0, DEPTH + 10, 100); endtask
  endclass
endpackage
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
module tb_top;
  import fifo_pkg::*;

  int    wper = 10, rper = 14;          // clock periods in ns
  string test = "random";
  logic  wclk = 0, rclk = 0;

  initial begin
    void'($value$plusargs("WPER=%d", wper));
    void'($value$plusargs("RPER=%d", rper));
  end
  initial begin #1;   forever #(wper * 0.5) wclk = ~wclk; end
  initial begin #2.3; forever #(rper * 0.5) rclk = ~rclk; end   // phase offset

  fifo_if #(DSIZE, ASIZE) fif (.wclk, .rclk);
  async_fifo #(DSIZE, ASIZE) dut (
    .wclk, .wrst_n(fif.wrst_n), .winc(fif.winc), .wdata(fif.wdata), .wfull(fif.wfull),
    .rclk, .rrst_n(fif.rrst_n), .rinc(fif.rinc), .rdata(fif.rdata), .rempty(fif.rempty));
  assign fif.level = dut.wbin - dut.rbin;

  // .* connects the checker ports by name to the signals inside async_fifo.
  bind async_fifo async_fifo_sva #(.ASIZE(ASIZE)) u_sva (.*);

  initial if ($test$plusargs("WAVE")) begin $dumpfile("wave.vcd"); $dumpvars(0, tb_top); end
  fifo_env env;
  initial begin
    void'($value$plusargs("TEST=%s", test));
    env = new(fif);
    // Start high so that pulling reset low creates the falling edge the RTL needs.
    fif.wrst_n = 1; fif.rrst_n = 1; fif.winc = 0; fif.rinc = 0;
    #0.5 env.reset();
    env.start();
    env.cov.cg_clocks.sample(wper, rper);

    case (test)
      "smoke":      begin env.phase(8, 100, 1, 0); env.phase(1, 0, 30, 100); end
      "fill_drain": repeat (5) begin
                      env.phase(DEPTH + 8, 100, 1, 0);     // fill, then overflow attempts
                      env.phase(1, 0, DEPTH + 10, 100);    // drain, then underflow attempts
                    end
      "random":     begin
                      env.phase(1000, 50, 1000, 50);
                      env.phase(500, 90, 500, 20);         // stays near full
                      env.phase(500, 20, 500, 90);         // stays near empty
                    end
      "stream":     env.phase(1000, 100, 1000, 100);       // both sides flat out
      "reset_mid":  begin
                      // 1. Reset while both sides are still requesting.
                      // The 0.15 offset keeps reset away from every clock edge.
                      repeat (3) begin
                        fork
                          env.phase(80, 100, 80, 60);
                          begin #(wper * 25 + 0.15); env.reset(); end
                        join
                        env.phase(100, 60, 100, 60);
                      end
                      // 2. Reset with the FIFO full, then partly full, traffic stopped.
                      // (1.15: drivers release their requests 1 ns after the edge.)
                      env.phase(DEPTH + 4, 100, 1, 0);
                      #1.15 env.reset();
                      env.phase(100, 60, 100, 60);
                      env.drain();
                      env.phase(12, 100, 1, 0);
                      #1.15 env.reset();
                      env.phase(100, 60, 100, 60);
                    end
      default:      $fatal(1, "Unknown TEST=%s", test);
    endcase
    env.drain();

    if (env.sb.exp_q.size() != 0) begin
      env.sb.n_err++;
      $error("SB: %0d words never came out", env.sb.exp_q.size());
    end
    $display("%s: test=%s wper=%0d rper=%0d writes=%0d reads=%0d sb_errors=%0d sva_errors=%0d",
             (env.sb.n_err == 0 && dut.u_sva.n_err == 0) ? "PASS" : "FAIL", test, wper, rper,
             env.sb.n_wr, env.sb.n_rd, env.sb.n_err, dut.u_sva.n_err);
    $finish;
  end

  initial begin #1ms; $fatal(1, "TIMEOUT"); end
endmodule
