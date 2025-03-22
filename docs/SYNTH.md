# Synthesis results

Technology-independent (generic) synthesis with **yosys 0.66**.
Because yosys 0.66's native Verilog frontend does not support SystemVerilog
packages/enums, the RTL is first converted to Verilog-2005 with **sv2v
sv2v 0.0.13**, then run through `synth -flatten` and mapped to a
generic AND/OR/XOR/NOT cell set via `abc`. There is no target PDK, so absolute
area (um^2) and Fmax (MHz) are intentionally **not** claimed; the numbers below
are gate counts and **logic depth** (the longest combinational path, in mapped
cells) as a defensible *relative* timing proxy under identical mapping.

Reproduce: `make synth`.

## Cell counts (flattened, generic mapping)

| Metric                         | Single-cycle | 5-stage pipeline |
|--------------------------------|-------------:|-----------------:|
| Total cells                    | 10271 | 11593 |
| Flip-flops (all DFF variants)  | 1025 | 1634 |
| AND cells                      | 4769 | 5099 |
| OR cells                       | 3905 | 4294 |
| XOR cells                      | 221 | 308 |
| NOT cells                      | 344 | 251 |
| Wires                          | 16616 | 17594 |

The register file dominates the flip-flop count in both cores (31 x 32 = 992
bits). The pipeline adds the IF/ID/EX/MEM/WB pipeline registers, which is why it
has ~1634 flip-flops vs ~1025 and somewhat more combinational logic
(forwarding muxes and the hazard unit).

## Critical-path proxy (longest combinational path, mapped cells)

| Core             | Logic depth (levels) |
|------------------|---------------------:|
| Single-cycle     | 88 |
| 5-stage pipeline | 80 |

The single-cycle core's path runs fetch -> decode -> ALU -> data-memory address
-> load extend -> writeback mux all in one cycle, so it is the longer path
(88 levels). The pipeline splits that work across stages, shortening the
worst stage to 80 levels -> about **1.10x** the relative clock-rate
headroom under this generic mapping.

## What this means with the CPI numbers

The pipeline has CPI > 1 (~1.4 on the branch-heavy C benchmarks; see
`docs/PERF.md`) while the single-cycle core is CPI = 1.0. Raw cycle counts thus
favor single-cycle. But execution time = cycles x clock period, and the
pipeline's shorter critical path (proxy above) lets it clock faster. A real PDK
would widen the depth gap further, because the single-cycle path also serializes
the SRAM access that the pipeline overlaps. With a balanced 5-stage split the
classic expectation is a net speedup despite the higher CPI; the exact crossover
depends on the PDK and memory timing, which this generic flow does not model.
