# Bug log

**Planted** bugs were added on purpose to test the testbench. **Real** bugs were mistakes found while building the project.
No real bug was found in the FIFO RTL. All real bugs were in the testbench or its scripts.

## Planted bugs (in the RTL)
Each one is a compile-time define in `rtl/async_fifo.sv`, off by default. Reproduce them with `cd sim && make bugs`.
Both fill_drain and random catch all five. Times are for fill_drain, 10 ns / 14 ns clocks, seed 1.

| ID | Label | Symptom | Cause | Fix | Caught by |
|---|---|---|---|---|---|
| P1 | Planted | 236 ns, W6: "FIFO is full but wfull is low" | BUG_FULL: the full comparison inverts only the top bit of the Gray pointer | Invert the top two bits | fill_drain, random: scoreboard, W5, W6, W7, R5 |
| P2 | Planted | 555 ns, R5: "FIFO is empty but rempty is low" | BUG_EMPTY: empty compares the current read pointer, so it is a cycle late | Compare the next read pointer | fill_drain, random: scoreboard, W5, W6, R5 |
| P3 | Planted | 331 ns, scoreboard: expected 50, got 35 | BUG_OVERWRITE: the memory is written on `winc` even when full | Write only when `winc & ~wfull` | fill_drain, random: scoreboard only |
| P4 | Planted | 96 ns, W4: "wptr changed more than one bit" | BUG_BIN_PTR: a binary pointer crosses the clock domains | Convert the pointer to Gray code first | fill_drain, random: W4 and R4 only |
| P5 | Planted | 331 ns, scoreboard: expected 50, got 10 | BUG_ORDER: the lowest read address bit is inverted, so neighbours swap | Use the read address unchanged | fill_drain, random: scoreboard only |

P3 and P5 keep the pointers and flags legal, so the assertions cannot see them. P4 returns correct data in simulation, so the scoreboard cannot see it.

## Real bugs (in the testbench)

| ID | Label | Symptom | Cause | Fix | Caught by |
|---|---|---|---|---|---|
| T1 | Real | R1 failed at 9 ns: "read side not cleared by reset" | Reset signals started at 0, so the RTL never saw a falling edge | Start resets high, then pull them low | smoke, assertion R1 |
| T2 | Real | BUG_BIN_PTR was reported as passing although W4 had failed | The PASS/FAIL verdict counted scoreboard errors only | Add the assertion error count to the verdict | `make bugs` (fill_drain and random) |
| T3 | Real | Data coverage counts were far higher than the number of writes | `cp_data` was sampled on idle cycles too | Sample only accepted writes | Review of the coverage report, not a test |
| T4 | Real | Reset during live traffic was never exercised | reset_mid stopped the drivers before asserting reset | Assert reset while both drivers run, and add `cg_reset` | Review against the plan, not a test |
