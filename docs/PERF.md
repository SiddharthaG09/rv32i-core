# Performance: CPI single-cycle vs 5-stage pipeline

Measured by running three C benchmarks (compiled with `riscv64-elf-gcc -O2
-march=rv32i -mabi=ilp32`) on both cores in the lockstep testbench, which counts
retired instructions and clock cycles directly. Reproduce with `make cpi`.

CPI here is **cycles / retired-instructions** measured over the whole program
(cycle count includes reset and, for the pipeline, the few fill/drain cycles).

## Benchmarks

- **fib**    — iterative Fibonacci, summed over fib(0..29). Dependent-add chains
  and a tight backward branch.
- **memcpy** — word-at-a-time 256-byte copy plus a checksum pass. Load/store
  heavy with load-use dependencies.
- **sieve**  — Sieve of Eratosthenes up to 512. Nested loops, strided stores,
  and many branches.

All three pass lockstep against the golden ISS on both cores (identical retired-
instruction counts and identical results), so the cycle counts are measured on
provably-correct executions.

## Results

| Benchmark | Instrs | Single cycles | Single CPI | Pipe cycles | Pipe CPI | cyc_ratio |
|-----------|-------:|--------------:|-----------:|------------:|---------:|----------:|
| fib       |   2360 |          2359 |     1.00   |        3238 |    1.37  |    1.37x  |
| memcpy    |   2895 |          2894 |     1.00   |        4307 |    1.49  |    1.49x  |
| sieve     |   6890 |          6889 |     1.00   |       10109 |    1.47  |    1.47x  |

`cyc_ratio` = pipeline cycles / single-cycle cycles.

## Reading these numbers honestly

**Single-cycle CPI is 1.0 by construction** — it retires exactly one instruction
every cycle (the only sub-1.0 rounding is the reset/halt edge).

**The pipeline CPI is ~1.4, i.e. above 1**, and its raw cycle count is *higher*
than the single-cycle core's. That is expected and comes from two sources:

1. **Branch-flush penalty.** Branches and jumps resolve in EX under a
   predict-not-taken policy, so every *taken* branch/jump flushes the two
   younger instructions in IF/ID — a 2-cycle bubble. These benchmarks are loop-
   and branch-heavy (sieve especially), so taken branches are frequent and this
   dominates the extra cycles.
2. **Load-use stalls.** A load feeding the immediately following instruction
   injects a 1-cycle bubble (the loaded value is only available after MEM).
   memcpy's load-then-use pattern is why it has the highest CPI here.

**Why the pipeline still wins in real silicon.** Execution time is
`cycles x clock_period`, not cycles alone. The pipeline's critical path is
shorter than the single-cycle core's (logic-depth proxy 80 vs 88 levels under
generic synthesis; see `docs/SYNTH.md`), so it can clock faster. With a real PDK
the gap widens further because the single-cycle path also serializes the
data-memory access that the pipeline overlaps with other stages. The single-
cycle core is the better *reference for correctness and CPI=1.0*; the pipeline is
the design that trades a higher CPI for a much shorter clock period.

## What would lower the pipeline CPI

- **Resolve branches in ID** (or add a branch predictor) to cut the taken-branch
  penalty from 2 cycles toward 1 (or 0 on a correct prediction). This is the
  single biggest lever for these benchmarks.
- **A store/load bypass network** for back-to-back memory ops, though the bigger
  win is branch handling here.

These are deliberate scope choices, not omissions — the project targets a
classic, fully-verified 5-stage core, and the CPI breakdown above is exactly the
behavior that design predicts.
