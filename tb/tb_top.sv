`timescale 1ns/1ps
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
