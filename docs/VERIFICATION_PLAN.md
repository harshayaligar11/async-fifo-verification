# Verification plan

W and R numbers are the assertions in `sva/async_fifo_sva.sv`. Hit counts are from the 90-run regression.

| # | Feature | Test | Checker | Cover point | Hits | Status |
|---|---|---|---|---|---|---|
| 1 | Data comes out with the right value and order | all | Scoreboard queue | `cg_write.cp_data` (zero, ones, lo, hi) | all 4 bins | Done |
| 2 | FIFO reports full at 16 words | fill_drain, random, stream | W6 | `cg_write.cp_level.full`, `c_full_rises` | 4,045 rises | Done |
| 3 | Write while full is ignored | fill_drain, random, stream | W3, W5, scoreboard | `x_inc_full.<req,full>`, `c_write_when_full` | 25,747 | Done |
| 4 | Full clears after reads | fill_drain, random, stream | W7 | `c_full_falls` | 4,007 | Done |
| 5 | FIFO reports empty when drained | all | R5 | `cg_read.cp_level.empty`, `c_empty_rises` | 4,578 rises | Done |
| 6 | Read while empty is ignored | fill_drain, random | R3, scoreboard | `x_inc_empty.<req,empty>`, `c_read_when_empty` | 28,090 | Done |
| 7 | Empty clears after writes | all | R6 | `cg_read.cp_empty.not_empty` | 81,898 | Done |
| 8 | Accepted transfers advance the pointer by one | all | W2, R2 | `c_back2back_writes` | 12,111 | Done |
| 9 | Pointers wrap around correctly | fill_drain, random, stream | Scoreboard, W2, R2 | `c_wptr_wrap`, `c_rptr_wrap` | 658, 616 | Done |
| 10 | Pointers cross domains in Gray code | all | W4, R4 | `c_wptr_wrap`, `c_rptr_wrap` | 658, 616 | Done |
| 11 | Reset during live traffic | reset_mid | W1, R1, scoreboard | `cg_reset.cp_traffic.running` | 54 | Done |
| 12 | Reset when full and when partly full | reset_mid | W1, R1, scoreboard | `cg_reset.cp_level.full`, `.partial` | 34, 56 | Done |
| 13 | Fast write clock | all | All | `cg_clocks.cp_ratio.write_faster` | 45 runs | Done |
| 14 | Fast read clock | all | All | `cg_clocks.cp_ratio.read_faster` | 30 runs | Done |
| 15 | Equal clocks | all | All | `cg_clocks.cp_ratio.same` | 15 runs | Done |
| 16 | No unknown values on control signals | all | W8, R7 | None: always checked | | Limited: Verilator is two-state |

## Exit criteria

| Criterion | Result |
|---|---|
| 100% of planned functional coverage | Met: 38 of 38 bins, 8 of 8 cover properties |
| Code coverage reviewed and gaps explained | Met: see [CODE_COVERAGE.md](CODE_COVERAGE.md) |
| 50 random seeds passing | Met: 50 of 50 on each of 5 tests, 250 runs ([seed_report.txt](seed_report.txt)) |
| Injected bugs all caught | Met: 5 of 5 ([BUG_LOG.md](BUG_LOG.md)) |

## Not in the plan
- Metastability: RTL simulation cannot show it. It needs a CDC tool.
- Resetting only one side: both resets are always asserted together, and one-sided reset is not a supported use.
- Widths and depths other than 8 and 16.
