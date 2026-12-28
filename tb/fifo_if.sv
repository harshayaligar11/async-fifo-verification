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
