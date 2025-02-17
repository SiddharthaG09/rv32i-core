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
.PHONY: lint
lint:
	$(VERILATOR) --lint-only -Wall -Wno-DECLFILENAME $(RTL_PRESENT)
	@echo "[lint] clean"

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

# Directed assembly tests (per-instruction-class). Add a name here and drop a
# matching tests/asm/<name>.S to include it in the single-cycle test run.
ASM_TESTS := arith mem branch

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
