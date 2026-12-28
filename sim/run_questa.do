# From sim/:  vsim -c -do run_questa.do      (written for Questa; not run by the author)
vlib work
vlog -sv -timescale 1ns/1ps +cover=bcesft ../rtl/sync_2ff.sv ../rtl/async_fifo.sv
vlog -sv -timescale 1ns/1ps ../tb/fifo_if.sv ../tb/fifo_pkg.sv ../sva/async_fifo_sva.sv ../tb/tb_top.sv
set i 0
foreach t {smoke fill_drain random stream reset_mid} {
  foreach {w r} {10 10  5 20  20 5  10 14} {
    incr i
    vsim -quiet -coverage -voptargs=+acc -onfinish stop -sv_seed $i work.tb_top +TEST=$t +WPER=$w +RPER=$r
    run -all
    coverage save run_$i.ucdb
    quit -sim
  }
}
vcover merge -out merged.ucdb {*}[glob run_*.ucdb]
vcover report -details merged.ucdb -output coverage.txt
quit -f
