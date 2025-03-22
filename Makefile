# rv32i-core Makefile
#
# Targets:
#   make lint    -- verilator --lint-only -Wall on all RTL (must be clean)
#   make smoke   -- build + run the toolchain smoke test
#   make test    -- build TB, run directed asm + rv32ui + lockstep ISS checks
#   make random  -- constrained-random instruction streams vs the ISS (N=...)
#   make cpi     -- run C benchmarks, report CPI per pipeline
#   make synth   -- yosys generic synthesis, cell/Fmax report
#   make clean   -- remove all build artifacts
#
# Toolchain: verilator, yosys, riscv64-elf-gcc (rv32i/ilp32). See README.

# ---- Tools ----------------------------------------------------------------
VERILATOR ?= verilator
YOSYS     ?= yosys
RISCV     ?= riscv64-elf
RVCC      := $(RISCV)-gcc
RVOBJCOPY := $(RISCV)-objcopy
RVOBJDUMP := $(RISCV)-objdump

# ---- Directories ----------------------------------------------------------
RTL_DIR   := rtl
TB_DIR    := tb
TEST_DIR  := tests
BUILD     := build

# ---- RTL sources ----------------------------------------------------------
# Package must come first for Verilator/yosys ordering.
PKG       := $(RTL_DIR)/rv32i_pkg.sv
CORE_RTL  := $(PKG) \
             $(RTL_DIR)/datapath_util.sv \
             $(RTL_DIR)/regfile.sv \
             $(RTL_DIR)/alu.sv \
             $(RTL_DIR)/imm_gen.sv \
             $(RTL_DIR)/control.sv \
             $(RTL_DIR)/core_single.sv \
             $(RTL_DIR)/core_pipeline.sv

# Existing-only subset so early scaffold lints before every module exists.
RTL_PRESENT := $(wildcard $(CORE_RTL))

# ---- riscv compile flags --------------------------------------------------
RVARCH    := -march=rv32i -mabi=ilp32
RVCFLAGS  := $(RVARCH) -nostdlib -ffreestanding -O2 -Wall -fno-builtin \
             -mstrict-align
RVLDFLAGS := $(RVARCH) -nostdlib -T $(TEST_DIR)/common/link.ld

# ---- Verilator flags ------------------------------------------------------
VFLAGS    := -Wall -Wno-fatal --cc --exe --build -O3 \
             -CFLAGS "-O2 -std=c++17 -I../$(TB_DIR)" \
             --x-assign 0 --x-initial 0 \
             -Mdir $(BUILD)/obj_smoke

# Trace flag toggled by `make ... TRACE=1`
ifeq ($(TRACE),1)
  VFLAGS += --trace
endif

# ===========================================================================
# Lint
# ===========================================================================
# Lint each core under its own top module (the repo has two legitimate tops,
# core_single and core_pipeline, so a combined lint would hit MULTITOP). Each
# pass pulls in its full module hierarchy.
SINGLE_LINT := $(PKG) $(RTL_DIR)/datapath_util.sv $(RTL_DIR)/regfile.sv \
               $(RTL_DIR)/alu.sv $(RTL_DIR)/imm_gen.sv $(RTL_DIR)/control.sv \
               $(RTL_DIR)/core_single.sv
PIPE_LINT   := $(PKG) $(RTL_DIR)/datapath_util.sv $(RTL_DIR)/regfile.sv \
               $(RTL_DIR)/alu.sv $(RTL_DIR)/imm_gen.sv $(RTL_DIR)/control.sv \
               $(RTL_DIR)/core_pipeline.sv

.PHONY: lint
lint:
	$(VERILATOR) --lint-only -Wall -Wno-DECLFILENAME --top-module core_single $(SINGLE_LINT)
	$(VERILATOR) --lint-only -Wall -Wno-DECLFILENAME --top-module core_pipeline $(PIPE_LINT)
	@echo "[lint] clean (both cores)"

# ===========================================================================
# Smoke test (toolchain proof)
# ===========================================================================
.PHONY: smoke
smoke:
	@mkdir -p $(BUILD)/obj_smoke
	$(VERILATOR) -Wall -Wno-fatal --cc --exe --build -O3 \
	    -CFLAGS "-O2 -std=c++17" \
	    -Mdir $(BUILD)/obj_smoke \
	    $(PKG) $(RTL_DIR)/smoke_top.sv $(TB_DIR)/smoke_tb.cpp \
	    --top-module smoke_top -o Vsmoke
	./$(BUILD)/obj_smoke/Vsmoke

# ===========================================================================
# Golden ISS unit tests (host C++; no Verilator)
# ===========================================================================
CXX      ?= c++
CXXFLAGS ?= -O2 -std=c++17 -Wall -Wextra

.PHONY: iss-test
iss-test:
	@mkdir -p $(BUILD)
	$(CXX) $(CXXFLAGS) $(TB_DIR)/iss.cpp $(TB_DIR)/iss_test.cpp -o $(BUILD)/iss_test
	./$(BUILD)/iss_test

# ===========================================================================
# Test-program build rules (asm + C -> ELF -> Verilog hex)
# ===========================================================================
CRT0   := $(TEST_DIR)/common/crt0.S
LDLIB  := $(TEST_DIR)/common/link.ld
COMMON_DEPS := $(CRT0) $(LDLIB)

# A pure-asm test needs no crt0 (it provides its own _start at .text.init).
$(BUILD)/asm/%.elf: $(TEST_DIR)/asm/%.S $(LDLIB)
	@mkdir -p $(@D)
	$(RVCC) $(RVARCH) -nostdlib -ffreestanding -Wl,--no-warn-rwx-segments \
	    -T $(LDLIB) $< -o $@

# rv32ui per-instruction tests use the self-checking macros (need the include
# dir) and provide their own _start via TEST_SUITE_BEGIN; no crt0.
$(BUILD)/rv32ui/%.elf: $(TEST_DIR)/rv32ui/%.S $(TEST_DIR)/rv32ui/test_macros.h \
                       $(TEST_DIR)/rv32ui/scratch.S $(LDLIB)
	@mkdir -p $(@D)
	$(RVCC) $(RVARCH) -nostdlib -ffreestanding -I$(TEST_DIR)/rv32ui \
	    -Wl,--no-warn-rwx-segments -T $(LDLIB) \
	    $< $(TEST_DIR)/rv32ui/scratch.S -o $@

# A C test is linked with crt0 + libgcc (for __mulsi3 etc.).
$(BUILD)/c/%.elf: $(TEST_DIR)/c/%.c $(COMMON_DEPS)
	@mkdir -p $(@D)
	$(RVCC) $(RVCFLAGS) -Wl,--no-warn-rwx-segments -T $(LDLIB) \
	    $(CRT0) $< -lgcc -o $@

# ELF -> Verilog hex image for the testbench loader.
$(BUILD)/%.hex: $(BUILD)/%.elf
	$(RVOBJCOPY) -O verilog $< $@

# ===========================================================================
# Single-cycle lockstep testbench
# ===========================================================================
TB_SINGLE_BIN := $(BUILD)/obj_single/Vcore_single
SINGLE_RTL    := $(PKG) $(RTL_DIR)/datapath_util.sv $(RTL_DIR)/regfile.sv \
                 $(RTL_DIR)/alu.sv $(RTL_DIR)/imm_gen.sv $(RTL_DIR)/control.sv \
                 $(RTL_DIR)/core_single.sv

$(TB_SINGLE_BIN): $(SINGLE_RTL) $(TB_DIR)/tb_single.cpp $(TB_DIR)/iss.cpp \
                  $(TB_DIR)/iss.h $(TB_DIR)/memory.h $(TB_DIR)/lockstep.h
	@mkdir -p $(BUILD)/obj_single
	$(VERILATOR) -Wall -Wno-fatal -Wno-DECLFILENAME --cc --exe --build -O3 \
	    -CFLAGS "-O2 -std=c++17 -I$(abspath $(TB_DIR))" \
	    --x-assign 0 --x-initial 0 \
	    -Mdir $(BUILD)/obj_single --top-module core_single -o Vcore_single \
	    $(SINGLE_RTL) \
	    $(abspath $(TB_DIR)/tb_single.cpp) $(abspath $(TB_DIR)/iss.cpp)

.PHONY: build-single
build-single: $(TB_SINGLE_BIN)

# Directed assembly tests: per-instruction-class plus named pipeline-hazard
# cases. Add a name here and drop a matching tests/asm/<name>.S to include it.
ASM_TESTS := arith mem branch \
             raw_forward load_use branch_flush jalr_target back_to_back_deps

.PHONY: test-single
test-single: build-single $(addprefix $(BUILD)/asm/,$(addsuffix .hex,$(ASM_TESTS)))
	@echo "== single-cycle directed asm (lockstep vs ISS) =="
	@fail=0; for t in $(ASM_TESTS); do \
	  printf "  %-14s " "$$t"; \
	  if ./$(TB_SINGLE_BIN) $(BUILD)/asm/$$t.hex >$(BUILD)/$$t.single.log 2>&1; then \
	    tail -1 $(BUILD)/$$t.single.log; \
	  else \
	    echo "FAIL"; cat $(BUILD)/$$t.single.log; fail=1; \
	  fi; \
	done; \
	if [ $$fail -ne 0 ]; then echo "single-cycle: FAILURES"; exit 1; fi; \
	echo "single-cycle directed: ALL PASS"

# rv32ui per-instruction suite. The full RV32I user-level instruction set.
RV32UI_TESTS := \
    add addi sub and andi or ori xor xori \
    sll slli srl srli sra srai slt slti sltu sltiu \
    lui auipc \
    lb lbu lh lhu lw sb sh sw \
    beq bne blt bge bltu bgeu jal jalr

# Run the rv32ui suite against a given testbench binary.
#   $(1) = path to TB binary (single or pipeline)
#   $(2) = label
define RUN_RV32UI
	@echo "== rv32ui per-instruction suite ($(2)) =="
	@fail=0; pass=0; \
	for t in $(RV32UI_TESTS); do \
	  if ./$(1) $(BUILD)/rv32ui/$$t.hex --selfcheck >$(BUILD)/rv32ui/$$t.$(2).log 2>&1; then \
	    pass=$$((pass+1)); \
	  else \
	    printf "  %-8s FAIL\n" "$$t"; cat $(BUILD)/rv32ui/$$t.$(2).log; fail=1; \
	  fi; \
	done; \
	echo "  $$pass/$(words $(RV32UI_TESTS)) rv32ui tests passed ($(2))"; \
	if [ $$fail -ne 0 ]; then exit 1; fi
endef

RV32UI_HEX := $(addprefix $(BUILD)/rv32ui/,$(addsuffix .hex,$(RV32UI_TESTS)))

.PHONY: test-rv32ui-single
test-rv32ui-single: build-single $(RV32UI_HEX)
	$(call RUN_RV32UI,$(TB_SINGLE_BIN),single)

# ===========================================================================
# Constrained-random instruction streams (vs ISS)
# ===========================================================================
# N = number of generated instructions per run (default 150000; retires >100k).
# SEED = fixed seed for reproducibility (default: time-based, printed).
N    ?= 150000
SEED ?=
RAND_ARGS := --code $(N) $(if $(SEED),--seed $(SEED),)

TB_RAND_SINGLE := $(BUILD)/obj_rand_single/Vcore_single

$(TB_RAND_SINGLE): $(SINGLE_RTL) $(TB_DIR)/tb_random.cpp $(TB_DIR)/iss.cpp \
                   $(TB_DIR)/rand_gen.h $(TB_DIR)/memory.h $(TB_DIR)/lockstep.h \
                   $(TB_DIR)/iss.h
	@mkdir -p $(BUILD)/obj_rand_single
	$(VERILATOR) -Wall -Wno-fatal -Wno-DECLFILENAME --cc --exe --build -O3 \
	    -CFLAGS "-O2 -std=c++17 -DDUT_SINGLE -I$(abspath $(TB_DIR))" \
	    --x-assign 0 --x-initial 0 \
	    -Mdir $(BUILD)/obj_rand_single --top-module core_single -o Vcore_single \
	    $(SINGLE_RTL) \
	    $(abspath $(TB_DIR)/tb_random.cpp) $(abspath $(TB_DIR)/iss.cpp)

.PHONY: random
random: $(TB_RAND_SINGLE)
	./$(TB_RAND_SINGLE) $(RAND_ARGS)

# ===========================================================================
# 5-stage pipeline: lockstep testbench
# ===========================================================================
TB_PIPE_BIN := $(BUILD)/obj_pipe/Vcore_pipeline
PIPE_RTL    := $(PKG) $(RTL_DIR)/datapath_util.sv $(RTL_DIR)/regfile.sv \
               $(RTL_DIR)/alu.sv $(RTL_DIR)/imm_gen.sv $(RTL_DIR)/control.sv \
               $(RTL_DIR)/core_pipeline.sv

$(TB_PIPE_BIN): $(PIPE_RTL) $(TB_DIR)/tb_pipeline.cpp $(TB_DIR)/iss.cpp \
                $(TB_DIR)/iss.h $(TB_DIR)/memory.h $(TB_DIR)/lockstep.h
	@mkdir -p $(BUILD)/obj_pipe
	$(VERILATOR) -Wall -Wno-fatal -Wno-DECLFILENAME --cc --exe --build -O3 \
	    -CFLAGS "-O2 -std=c++17 -I$(abspath $(TB_DIR))" \
	    --x-assign 0 --x-initial 0 \
	    -Mdir $(BUILD)/obj_pipe --top-module core_pipeline -o Vcore_pipeline \
	    $(PIPE_RTL) \
	    $(abspath $(TB_DIR)/tb_pipeline.cpp) $(abspath $(TB_DIR)/iss.cpp)

.PHONY: build-pipeline
build-pipeline: $(TB_PIPE_BIN)

.PHONY: test-pipeline
test-pipeline: build-pipeline $(addprefix $(BUILD)/asm/,$(addsuffix .hex,$(ASM_TESTS)))
	@echo "== pipeline directed asm (lockstep vs ISS) =="
	@fail=0; for t in $(ASM_TESTS); do \
	  printf "  %-14s " "$$t"; \
	  if ./$(TB_PIPE_BIN) $(BUILD)/asm/$$t.hex >$(BUILD)/$$t.pipe.log 2>&1; then \
	    tail -1 $(BUILD)/$$t.pipe.log; \
	  else \
	    echo "FAIL"; cat $(BUILD)/$$t.pipe.log; fail=1; \
	  fi; \
	done; \
	if [ $$fail -ne 0 ]; then echo "pipeline directed: FAILURES"; exit 1; fi; \
	echo "pipeline directed: ALL PASS"

.PHONY: test-rv32ui-pipeline
test-rv32ui-pipeline: build-pipeline $(RV32UI_HEX)
	$(call RUN_RV32UI,$(TB_PIPE_BIN),pipe)

# Pipeline constrained-random (reuses tb_random with -DDUT_PIPELINE).
TB_RAND_PIPE := $(BUILD)/obj_rand_pipe/Vcore_pipeline

$(TB_RAND_PIPE): $(PIPE_RTL) $(TB_DIR)/tb_random.cpp $(TB_DIR)/iss.cpp \
                 $(TB_DIR)/rand_gen.h $(TB_DIR)/memory.h $(TB_DIR)/lockstep.h \
                 $(TB_DIR)/iss.h
	@mkdir -p $(BUILD)/obj_rand_pipe
	$(VERILATOR) -Wall -Wno-fatal -Wno-DECLFILENAME --cc --exe --build -O3 \
	    -CFLAGS "-O2 -std=c++17 -DDUT_PIPELINE -I$(abspath $(TB_DIR))" \
	    --x-assign 0 --x-initial 0 \
	    -Mdir $(BUILD)/obj_rand_pipe --top-module core_pipeline -o Vcore_pipeline \
	    $(PIPE_RTL) \
	    $(abspath $(TB_DIR)/tb_random.cpp) $(abspath $(TB_DIR)/iss.cpp)

.PHONY: random-pipeline
random-pipeline: $(TB_RAND_PIPE)
	./$(TB_RAND_PIPE) $(RAND_ARGS)

# ===========================================================================
# Umbrella: ISS unit tests + directed asm + rv32ui on BOTH cores, plus a
# short constrained-random smoke on each (the full >100k runs are `make
# random` / `make random-pipeline`).
# ===========================================================================
.PHONY: test
test: iss-test \
      test-single test-rv32ui-single \
      test-pipeline test-rv32ui-pipeline \
      random-smoke
	@echo ""
	@echo "==================================================="
	@echo " ALL TESTS PASSED (single-cycle + pipeline)"
	@echo "==================================================="

# A quick fixed-seed random pass on each core for the default `make test`.
.PHONY: random-smoke
random-smoke: $(TB_RAND_SINGLE) $(TB_RAND_PIPE)
	@echo "== constrained-random smoke (10k, fixed seed) =="
	@./$(TB_RAND_SINGLE) --code 10000 --seed 0x1234abcd | tail -1
	@./$(TB_RAND_PIPE)   --code 10000 --seed 0x1234abcd | tail -1

# ===========================================================================
# CPI measurement: C benchmarks on both cores
# ===========================================================================
CPI_BENCHES := fib memcpy sieve
CPI_HEX := $(addprefix $(BUILD)/c/,$(addsuffix .hex,$(CPI_BENCHES)))

.PHONY: cpi
cpi: build-single build-pipeline $(CPI_HEX)
	@echo "== CPI: C benchmarks (riscv64-elf-gcc -O2, rv32i/ilp32) =="
	@echo "   (cyc_ratio = pipe_cycles / single_cycles; >1 since the pipeline"
	@echo "    trades higher CPI for a much shorter critical path -- see SYNTH.md"
	@echo "    for Fmax, where time = cycles x clock period decides real speed.)"
	@printf "%-10s %12s %12s %8s %12s %8s %10s\n" \
	    bench s_instrs s_cycles s_cpi p_cycles p_cpi cyc_ratio
	@for b in $(CPI_BENCHES); do \
	  sl=$$(./$(TB_SINGLE_BIN) $(BUILD)/c/$$b.hex | grep '^CPI single'); \
	  pl=$$(./$(TB_PIPE_BIN)   $(BUILD)/c/$$b.hex | grep '^CPI pipeline'); \
	  si=$$(echo "$$sl" | sed -n 's/.*instrs=\([0-9]*\).*/\1/p'); \
	  sc=$$(echo "$$sl" | sed -n 's/.*cycles=\([0-9]*\).*/\1/p'); \
	  scpi=$$(echo "$$sl" | sed -n 's/.*cpi=\([0-9.]*\).*/\1/p'); \
	  pc=$$(echo "$$pl" | sed -n 's/.*cycles=\([0-9]*\).*/\1/p'); \
	  pcpi=$$(echo "$$pl" | sed -n 's/.*cpi=\([0-9.]*\).*/\1/p'); \
	  ratio=$$(awk "BEGIN{printf \"%.2fx\", $$pc/$$sc}"); \
	  printf "%-10s %12s %12s %8s %12s %8s %10s\n" \
	    "$$b" "$$si" "$$sc" "$$scpi" "$$pc" "$$pcpi" "$$ratio"; \
	done

# ===========================================================================
# yosys generic synthesis (both cores) -> docs/SYNTH.md
# ===========================================================================
# Requires sv2v (SystemVerilog -> Verilog-2005) since yosys 0.66 lacks SV
# package support. Install with: HOMEBREW_NO_AUTO_UPDATE=1 brew install sv2v
.PHONY: synth
synth:
	@command -v sv2v >/dev/null || { \
	  echo "synth needs sv2v: HOMEBREW_NO_AUTO_UPDATE=1 brew install sv2v"; \
	  exit 1; }
	@mkdir -p $(BUILD)/synth docs
	bash synth/run_synth.sh $(BUILD) $(RTL_DIR) docs/SYNTH.md

# ===========================================================================
# Clean
# ===========================================================================
.PHONY: clean
clean:
	rm -rf $(BUILD)
	rm -f *.vcd *.fst verilator.log
	find $(TEST_DIR) -name '*.elf' -o -name '*.hex' -o -name '*.dump' \
	    -o -name '*.bin' 2>/dev/null | xargs rm -f 2>/dev/null || true
	@echo "[clean] done"
