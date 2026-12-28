# Code coverage and its gaps

Every point that Verilator measured in the RTL was hit:

| Type | async_fifo | sync_2ff |
|---|---|---|
| Line | 3 of 3 | 1 of 1 |
| Branch | 6 of 6 | 2 of 2 |
| Expression | 10 of 10 | 2 of 2 |
| Toggle | 412 of 412 (256 are memory bits) | 34 of 34 |

There are no unhit points to waive. 100% of the measured points is still not everything, so these are the blind spots:

| Not measured | Why | How the risk is covered |
|---|---|---|
| Continuous `assign` statements in line coverage | Verilator counts procedural blocks, so line coverage has only 4 points | Toggle coverage on the assigned signals, plus W2 to W7 and R2 to R6 |
| The full and empty comparisons in expression coverage | Verilator breaks down only `wen`, `ren` and the reset conditions | Both outcomes of `wfull_next` and `rempty_next` toggle. Bugs P1 and P2 prove a wrong comparison is caught |
| FSM coverage | The design has no state machine | Not applicable |
| `BUG_*` code | Compiled out of the normal build on purpose | Run separately with `make bugs` |
| Testbench and assertion code | Left out of the report, which covers the RTL only | Bug injection tests the testbench itself |
| Unknown (X) values | Verilator is two-state, so W8 and R7 cannot fail there | Rerun on a four-state simulator, for example Questa. Not done yet |
| Metastability | No RTL simulator models it | Gray-code assertions W4 and R4. A CDC tool is needed for sign-off |
