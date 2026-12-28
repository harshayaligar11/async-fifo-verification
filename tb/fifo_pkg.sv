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
