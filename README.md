# Asynchronous FIFO verification with SVA and functional coverage

A 16-deep, 8-bit dual-clock FIFO (Gray-code pointers, two-flop synchronizers) and a self-checking,
constrained-random SystemVerilog testbench. No UVM.

| Result | |
|---|---|
| Regression | 90 of 90 passed (5 tests x 6 clock pairs x 3 seeds) |
| Random seeds | 50 of 50 passed on every test (250 runs) |
| Functional coverage | 38 of 38 bins |
| Cover properties | 8 of 8 |
| RTL line, branch, expression, toggle | 100% |
| Injected bugs | 5 of 5 caught |

## Block diagram

![Block diagram of the FIFO and its testbench](docs/block_diagram.svg)

## Documents

- [Verification plan](docs/VERIFICATION_PLAN.md): each feature with its test, checker and cover point
- [Coverage report](docs/coverage_report.txt) and [code coverage gaps](docs/CODE_COVERAGE.md)
- [50-seed report](docs/seed_report.txt)
- [Bug log](docs/BUG_LOG.md): 5 planted and 4 real testbench bugs

## What is verified

| Scenario | Test | Evidence |
|---|---|---|
| Full, write while full | fill_drain, random | W3, W5, W6; `x_inc_full.<req,full>` |
| Empty, read while empty | fill_drain, random | R3, R5; `x_inc_empty.<req,empty>` |
| Pointer wrap-around, both sides | fill_drain, random, stream | `c_wptr_wrap`, `c_rptr_wrap` |
| Reset during traffic, when full, when partly full | reset_mid | W1, R1, scoreboard; `cg_reset` |
| Fast write, fast read, equal clocks | all tests | `cg_clocks` |
| Data values **and order** | all tests | Scoreboard queue; BUG_ORDER is caught only by it |

## Waveform

One fill and drain in GTKWave (10 ns write clock, 14 ns read clock).

![Waveform of one fill and drain](docs/waveform.png)

`wfull` rises at 226 ns with 16 words stored (`wbin` = 10 hex). `winc` stays high until 307 ns but `wbin` holds, so the
extra writes are refused. `rdata` then returns 50, 10, 99, 3D... in the order written, and `rempty` rises at 541 ns.

## Layout

    rtl/   async_fifo.sv, sync_2ff.sv      design, with optional BUG_* defines
    tb/    fifo_if.sv                      interface and clocking blocks
           fifo_pkg.sv                     stimulus, coverage, scoreboard, environment
           tb_top.sv                       clocks, DUT, bind, tests
    sva/   async_fifo_sva.sv               15 assertions, 8 cover properties
    sim/   Makefile, cov_report.py, run_questa.do, wave.gtkw
    docs/  plan, coverage, seeds, bug log, pictures
    eda_playground/                        same code merged into two files

## Run it (Ubuntu 24.04 or WSL)

    sudo apt install -y g++ make perl python3-venv python-is-python3 z3 gtkwave
    python3 -m venv ~/dv && ~/dv/bin/pip install verilator==5.54.0
    export PATH=$(echo ~/dv/lib/python3*/site-packages/verilator/bin):$PATH

    cd sim
    make run TEST=fill_drain WPER=5 RPER=20     # one test, clock periods in ns
    make cov                                    # regression and coverage report
    make seeds                                  # 50 seeds x 5 tests, about 10 minutes
    make bugs                                   # inject the bugs
    make run TEST="fill_drain +WAVE"            # record a waveform
    gtkwave wave.vcd wave.gtkw

Verilator older than 5.054 may reject the covergroups. `run_questa.do` is provided for Questa but has not been run.

## Limits
RTL simulation has no metastability. The assertions check the conditions that make the crossing safe,
but sign-off also needs a CDC analysis tool. Only width 8 and depth 16 were tested.
