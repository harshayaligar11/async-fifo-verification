# Targets: make run | regress | seeds | cov | bugs | clean      Tools: Verilator >= 5.054, z3
TEST ?= random
WPER ?= 10
RPER ?= 14
SEED ?= 1
BUG  ?=
SRC   = ../tb/fifo_if.sv ../tb/fifo_pkg.sv ../rtl/sync_2ff.sv ../rtl/async_fifo.sv \
        ../sva/async_fifo_sva.sv ../tb/tb_top.sv
DIR   = obj_$(if $(BUG),$(BUG),clean)
EXE   = $(DIR)/Vtb_top
TESTS = smoke fill_drain random stream reset_mid
CLKS  = 10:10 5:20 20:5 10:14 13:7 3:50
SEEDS = 1 2 3

$(EXE): $(SRC)
	verilator --binary --trace-vcd --timing --assert --coverage -j 0 --timescale 1ns/1ps \
	  -CFLAGS -fcoroutines -Wno-WIDTHEXPAND -Wno-ZERODLY $(if $(BUG),+define+$(BUG)) \
	  --Mdir $(DIR) --top-module tb_top $(SRC) > $(DIR).log 2>&1 || (cat $(DIR).log; exit 1)

build: $(EXE)

run: $(EXE)
	./$(EXE) +TEST=$(TEST) +WPER=$(WPER) +RPER=$(RPER) +verilator+seed+$(SEED)

# One line per run: test wclk-period rclk-period seed. Runs 4 at a time.
regress: $(EXE)
	@rm -rf cov logs; mkdir -p cov logs
	@for t in $(TESTS); do for c in $(CLKS); do for s in $(SEEDS); do \
	  echo $$t $${c%:*} $${c#*:} $$s; done; done; done | \
	xargs -P 4 -L 1 sh -c './$(EXE) +TEST=$$0 +WPER=$$1 +RPER=$$2 +verilator+seed+$$3 \
	  +verilator+coverage+file+cov/$$0_$$1_$$2_$$3.dat > logs/$$0_$$1_$$2_$$3.log 2>&1 || true'
	@p=$$(grep -l '^PASS' logs/*.log | wc -l); n=$$(ls logs/*.log | wc -l); \
	grep -L '^PASS' logs/*.log | sed 's/^/FAILED: /'; \
	echo "REGRESSION: $$p of $$n passed"; test $$p -eq $$n

cov: regress
	python3 cov_report.py cov/*.dat

# 50 random seeds on every test. The clock pair changes with the seed. Runs 8 at a time.
NSEEDS = 50
seeds: $(EXE)
	@rm -rf seedlogs; mkdir -p seedlogs
	@set -- $(CLKS); for s in $$(seq 1 $(NSEEDS)); do c=$$1; shift; set -- "$$@" $$c; \
	  for t in $(TESTS); do echo $$t $${c%:*} $${c#*:} $$s; done; done | \
	xargs -P 8 -L 1 sh -c './$(EXE) +TEST=$$0 +WPER=$$1 +RPER=$$2 +verilator+seed+$$3 \
	  +verilator+coverage+file+/dev/null > seedlogs/$$0_$$3.log 2>&1 || true'
	@for t in $(TESTS); do echo "$$t: $$(grep -l '^PASS' seedlogs/$${t}_*.log | wc -l) of $(NSEEDS) seeds passed"; done
	@p=$$(grep -l '^PASS' seedlogs/*.log | wc -l); n=$$(ls seedlogs/*.log | wc -l); \
	grep -L '^PASS' seedlogs/*.log | sed 's/^/FAILED: /'; \
	echo "SEEDS: $$p of $$n runs passed"; test $$p -eq $$n

# Every injected bug must be caught, or the testbench has a hole.
bugs:
	@for b in BUG_FULL BUG_EMPTY BUG_OVERWRITE BUG_BIN_PTR BUG_ORDER; do \
	  $(MAKE) -s build BUG=$$b || exit 1; \
	  for t in fill_drain random; do \
	    ./obj_$$b/Vtb_top +TEST=$$t +verilator+error+limit+100000 \
	      +verilator+coverage+file+/dev/null > obj_$$b.$$t.txt 2>&1; \
	    if grep -q '^PASS' obj_$$b.$$t.txt; then echo "$$b $$t: ESCAPED"; \
	    else echo "$$b $$t: caught by $$(grep -oE 'SVA [WR][0-9]|SB' obj_$$b.$$t.txt | sort -u | tr '\n' ' ')"; fi; \
	  done; done

clean:
	rm -rf obj_* cov logs seedlogs coverage.dat
.PHONY: build run regress seeds cov bugs clean
