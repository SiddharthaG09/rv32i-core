# rv32i-core

A from-scratch **RV32I RISC-V CPU** in synthesizable SystemVerilog: a
single-cycle implementation first, then a classic **5-stage pipeline**
(IF/ID/EX/MEM/WB) with full forwarding, load-use stalls, and branch flush. Both
cores are verified the same way — a Verilator C++ testbench runs **every retired
instruction in lockstep against a built-in golden-model ISS**, backed by an
`rv32ui` per-instruction suite and constrained-random instruction streams. I
also measured CPI on real C benchmarks and ran both cores through yosys.

This is one project in a portfolio; the repo is fully self-contained and builds
offline.

## Why I built it

I wanted to actually *close the loop* on a processor: not just write RTL that
"looks right," but prove it executes the ISA correctly under adversarial
conditions, then quantify the single-cycle-vs-pipeline tradeoff with numbers
instead of hand-waving. The interesting engineering is in two places:

1. **The pipeline hazard logic** — forwarding, the load-use stall, and branch
   resolution/flush are where a 5-stage core is actually hard, and where bugs
   hide until a specific instruction interleaving hits them.
2. **The verification** — a lockstep co-simulator that checks *every*
   instruction against an independent reference catches those bugs precisely,
   and constrained-random streams find the interleavings I'd never write by
   hand. (It worked: random testing flushed out a real bug during bring-up.)

## What's here

```
rtl/    rv32i_pkg.sv        shared opcodes/funct/ALU enums (no packed structs)
        datapath_util.sv    branch compare, store-align, load-extend (shared)
        regfile.sv alu.sv imm_gen.sv control.sv
        core_single.sv      single-cycle core
        core_pipeline.sv    5-stage pipeline (forwarding/stall/flush)
tb/     iss.{h,cpp}         independent golden RV32I ISS (~300 lines)
        iss_test.cpp        ISS unit tests (hand-encoded words)
        lockstep.h          per-instruction DUT-vs-ISS comparison
        memory.h            flat memory model + Verilog-hex loader
        rand_gen.h          constrained-random instruction generator
        tb_single.cpp tb_pipeline.cpp tb_random.cpp
tests/  asm/                directed asm (per class + named hazard cases)
        rv32ui/             self-checking per-instruction suite (all 37)
        c/                  fib / memcpy / sieve benchmarks
        common/             crt0.S + linker script
synth/  run_synth.sh        sv2v + yosys generic synthesis -> docs/SYNTH.md
docs/   PERF.md SYNTH.md    measured CPI and synthesis numbers
```

## Quickstart

Requires `verilator`, `riscv64-elf-gcc` (with rv32i/ilp32 multilib), and a C++17
host compiler; `yosys` + `sv2v` only for `make synth`.

```sh
make lint     # verilator --lint-only -Wall on both cores (clean)
make test     # ISS unit tests + directed asm + all rv32ui + random smoke,
              # on BOTH cores, every instruction lockstep-checked vs the ISS
make random              # >100k constrained-random instrs, single-cycle vs ISS
make random-pipeline     # same, against the pipeline
make cpi      # CPI of fib/memcpy/sieve on both cores
make synth    # yosys cell + critical-path report -> docs/SYNTH.md
```

`make random N=<count> SEED=<hex>` controls the random run; the seed is printed
and, on any mismatch, the failing seed + a full architectural diff are reported
so the exact stream reproduces.

## Scope (fixed decisions)

- **User-level RV32I only.** No CSRs, no interrupts/exceptions. `ECALL`/`EBREAK`
  halt the simulation (the test exit mechanism); `FENCE`/`FENCE.I` are NOPs.
- **Harvard memories**, hosted by the testbench: separate I/D ports, async read,
  synchronous byte-enabled write, no caches. Sub-word loads/stores are aligned
  and sign/zero-extended in the core.
- Verification is **C++ (Verilator), not cocotb**, so the lockstep co-sim is
  fast and has zero Python glue. The golden ISS shares no source with the RTL.

## The 5-stage pipeline

```
            IF              ID             EX              MEM            WB
       +----------+   +-----------+   +-----------+   +-----------+  +----------+
 PC -->| imem rd  |-->| decode    |-->| ALU       |-->| dmem rd/wr|->| wb mux   |
       | pc+4     |   | regfile rd|   | br compare|   | load ext  |  | regfile  |
       |          |   | imm gen   |   | br/jmp tgt|   | store algn|  |  write   |
       +----------+   +-----------+   +-----------+   +-----------+  +----------+
            |  IF/ID  ^     |  ID/EX  ^     |  EX/MEM ^     | MEM/WB  ^   (commit
            v         |     v         |     v         |     v        |    point)
       [flush on      |  [bubble on   |  forward <----+-----+--------+
        redirect/     |   load-use /  |  EX/MEM->EX, MEM/WB->EX
        ECALL]        |   redirect]   |
                      |               |
              redirect PC <-----------+  (taken branch / JAL / JALR resolve here)
```

Data flows left-to-right through five pipeline registers. Three feedback paths
make it correct under hazards:

- **Forwarding to EX.** A producer's result is bypassed to a consumer's EX
  operands from **EX/MEM** (one stage ahead) and **MEM/WB** (two ahead); the
  closer stage wins. This covers ordinary read-after-write dependencies with no
  stall.
- **Load-use stall.** A load's data isn't ready until after MEM, so if the
  instruction right behind it in ID reads that register, forwarding can't help
  in time. The hazard unit detects this in ID, **stalls IF/ID one cycle and
  injects a bubble into EX**, then forwards MEM/WB->EX the next cycle.
- **Branch/jump flush.** Branches and `JAL`/`JALR` resolve in **EX** (so the
  comparison uses forwarded operands and `JALR` gets a forwarded base). The
  policy is predict-not-taken: the PC just advances, and on a taken branch or
  any jump the **two younger instructions already in IF/ID are flushed** and the
  PC is redirected. Penalty = 2 cycles.
- **WB->ID** in the same cycle is handled by a **write-first register file**
  (a WB-stage write is visible to an ID-stage read that cycle), so no separate
  WB->ID forwarding path is needed.
- **ECALL/EBREAK** is treated as the halt point at EX: the front end freezes and
  the two younger instructions are squashed so nothing past the halt commits;
  the ECALL itself flows to WB, retires, and latches halt.

Each hazard has a directed test named after it in `tests/asm/`: `raw_forward`,
`load_use`, `branch_flush`, `jalr_target`, `back_to_back_deps`.

## Verification methodology — why lockstep against an ISS

The core idea: a bug is anything where the hardware and an **independent**
reference disagree. So the testbench carries a second, separately-written RV32I
implementation — a ~300-line C++ interpreter (`tb/iss.{h,cpp}`) decoded straight
from the spec, sharing no code with the RTL — and steps it one instruction at a
time alongside the DUT. After every instruction the DUT retires, the harness
compares **PC, the fetched instruction word, register writeback (which register
and what value), and load/store kind + effective address**. The first mismatch
prints a full diff and stops.

This gives three layers of coverage, all on both cores:

1. **Directed asm tests** — one per instruction class, plus the named hazard
   cases above. Good for targeted, readable scenarios.
2. **`rv32ui` per-instruction suite** — a self-checking program for each of the
   37 RV32I instructions, in the style of the official `riscv-tests` macros but
   reimplemented from scratch so it builds offline (provenance documented in
   `tests/rv32ui/test_macros.h`). Each program *also* signals pass/fail in `a0`,
   which the testbench checks from a DUT-derived shadow register file — an
   **ISS-independent** backstop in addition to lockstep.
3. **Constrained-random streams** — a generator emits legal-only RV32I (bounded
   memory addresses via a pinned base register, forward-only short branches so
   the stream always terminates) and runs **>100k instructions** per seed
   against the ISS, printing the seed for reproducibility.

Why this paid off, concretely:
- The independent `a0` self-check caught three wrong *expected-value constants*
  in my own `rv32ui` tests that lockstep alone passed (the DUT and ISS agreed;
  my test math was wrong).
- The pipeline random run surfaced a load reading stale memory — which turned
  out to be a **testbench** store-ordering bug (stores were dropped on pipeline
  bubble cycles), not RTL. Lockstep located it exactly; the fix is its own
  commit. The RTL was right, and the failing seed reproduced it every time.

## Results

**Correctness:** ISS unit tests (25 checks) + 8 directed asm programs + 37
`rv32ui` programs, all passing in lockstep on **both** cores, plus >100k
constrained-random instructions per seed with zero mismatches. For a given
program both cores retire the identical instruction sequence (verified) — only
cycle counts differ.

**CPI** (`make cpi`, C benchmarks, lockstep-verified runs):

| Benchmark | Single-cycle CPI | Pipeline CPI |
|-----------|-----------------:|-------------:|
| fib       | 1.00             | 1.37         |
| memcpy    | 1.00             | 1.49         |
| sieve     | 1.00             | 1.47         |

Single-cycle is CPI 1.0 by construction. The pipeline's CPI > 1 comes from the
2-cycle predict-not-taken branch flush (these benchmarks are branch-heavy) and
load-use stalls — see `docs/PERF.md` for the full breakdown.

**Synthesis** (`make synth`, yosys generic mapping; no PDK so no absolute Fmax):

| Metric           | Single-cycle | 5-stage pipeline |
|------------------|-------------:|-----------------:|
| Cells            | 10271        | 11593            |
| Flip-flops       | 1025         | 1634             |
| Logic depth (proxy) | 88        | 80               |

The pipeline costs ~13% more cells and ~600 more flip-flops (the stage
registers) but has the shorter critical path (80 vs 88 mapped levels) — the
classic area-for-frequency trade. Since execution time is `cycles x clock
period`, the pipeline's higher CPI is offset by a faster clock; details and the
honest caveats (the ALU dominates both paths; a real PDK with SRAM timing would
widen the gap) are in `docs/SYNTH.md`.

## What's next

- **Resolve branches in ID, or add a small branch predictor.** This is the
  biggest CPI lever — it would cut the dominant taken-branch penalty on the
  benchmarks above.
- **A privileged subset** (a handful of CSRs, `mcycle`/`minstret`, trap entry)
  so the official `riscv-tests` machine-mode framework runs unmodified instead
  of the ECALL-halt protocol.
- **Map to a real PDK** (e.g. an open Sky130 flow) to turn the logic-depth proxy
  into an actual Fmax and area, and confirm the predicted net speedup.
- **AXI/Wishbone memory + a small cache**, replacing the idealized
  single-cycle SRAM model, which would make the pipeline's MEM stage timing
  realistic.

## Building the tests by hand

Each test program compiles to an ELF then a Verilog hex image the testbench
loads. The asm tests provide their own `_start`; the C benchmarks link with
`crt0.S` (sets up the stack, zeroes `.bss`, calls `main`, then `ECALL`-halts)
and `libgcc`. The linker script places `_start` at address 0 to match the reset
vector. See the `Makefile` rules under "Test-program build rules."
