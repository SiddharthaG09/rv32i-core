#!/usr/bin/env bash
# run_synth.sh -- yosys generic synthesis of both cores, emitting docs/SYNTH.md.
#
# Pipeline: sv2v (SystemVerilog -> Verilog-2005, since yosys 0.66's native
# frontend has no package/enum support) then yosys `synth -flatten`, map to a
# technology-independent AND/OR/XOR/NOT cell set via abc, and report cell +
# flip-flop counts and the longest combinational path (logic depth) as an
# Fmax proxy. Absolute Fmax needs a real PDK; logic depth is a defensible
# relative comparison under identical mapping.
#
# Usage: synth/run_synth.sh <build_dir> <rtl_dir> <docs_out>
set -euo pipefail

BUILD="$1"
RTL="$2"
OUT="$3"
SYN="$BUILD/synth"
mkdir -p "$SYN"

PKG_AND_UTIL="$RTL/rv32i_pkg.sv $RTL/datapath_util.sv $RTL/regfile.sv \
  $RTL/alu.sv $RTL/imm_gen.sv $RTL/control.sv"

# Convert each core (plus shared modules) to flat Verilog-2005.
sv2v $PKG_AND_UTIL "$RTL/core_single.sv"   > "$SYN/core_single.v"
sv2v $PKG_AND_UTIL "$RTL/core_pipeline.sv" > "$SYN/core_pipeline.v"

# Run yosys for one core; writes "<top>.stat" and "<top>.ltp".
run_one() {
  local top="$1"
  yosys >"$SYN/$top.log" 2>&1 <<EOF
read_verilog $SYN/$top.v
hierarchy -top $top
synth -top $top -flatten
abc -g AND,OR,XOR
tee -o $SYN/$top.stat stat
tee -o $SYN/$top.ltp ltp -noff
EOF
}

run_one core_single
run_one core_pipeline

# Extract a metric from a stat file.
cells_of()  { grep -E '^\s+[0-9]+ cells' "$SYN/$1.stat" | head -1 | awk '{print $1}'; }
wires_of()  { grep -E '^\s+[0-9]+ wires' "$SYN/$1.stat" | head -1 | awk '{print $1}'; }
# Sum all flip-flop primitives (any cell type containing DFF).
ff_of()     { grep -E '\$_[A-Z]*DFF' "$SYN/$1.stat" | awk '{s+=$1} END{print s+0}'; }
gate_of()   { grep -E "\\\$_$2_" "$SYN/$1.stat" | head -1 | awk '{print $1+0}'; }
depth_of()  { grep -iE 'Longest topological path' "$SYN/$1.ltp" | sed -n 's/.*length=\([0-9]*\).*/\1/p'; }

S_CELLS=$(cells_of core_single);   P_CELLS=$(cells_of core_pipeline)
S_WIRES=$(wires_of core_single);   P_WIRES=$(wires_of core_pipeline)
S_FF=$(ff_of core_single);         P_FF=$(ff_of core_pipeline)
S_DEPTH=$(depth_of core_single);   P_DEPTH=$(depth_of core_pipeline)
S_AND=$(gate_of core_single AND);  P_AND=$(gate_of core_pipeline AND)
S_OR=$(gate_of core_single OR);    P_OR=$(gate_of core_pipeline OR)
S_XOR=$(gate_of core_single XOR);  P_XOR=$(gate_of core_pipeline XOR)
S_NOT=$(gate_of core_single NOT);  P_NOT=$(gate_of core_pipeline NOT)

# Relative Fmax proxy from logic depth (shorter path => higher Fmax).
RATIO=$(awk "BEGIN{printf \"%.2f\", $S_DEPTH/$P_DEPTH}")

cat > "$OUT" <<MD
# Synthesis results

Technology-independent (generic) synthesis with **yosys $(yosys -V 2>/dev/null | sed -n 's/.*Yosys \([0-9.]*\).*/\1/p')**.
Because yosys 0.66's native Verilog frontend does not support SystemVerilog
packages/enums, the RTL is first converted to Verilog-2005 with **sv2v
$(sv2v --version 2>/dev/null)**, then run through \`synth -flatten\` and mapped to a
generic AND/OR/XOR/NOT cell set via \`abc\`. There is no target PDK, so absolute
area (um^2) and Fmax (MHz) are intentionally **not** claimed; the numbers below
are gate counts and **logic depth** (the longest combinational path, in mapped
cells) as a defensible *relative* timing proxy under identical mapping.

Reproduce: \`make synth\`.

## Cell counts (flattened, generic mapping)

| Metric                         | Single-cycle | 5-stage pipeline |
|--------------------------------|-------------:|-----------------:|
| Total cells                    | ${S_CELLS} | ${P_CELLS} |
| Flip-flops (all DFF variants)  | ${S_FF} | ${P_FF} |
| AND cells                      | ${S_AND} | ${P_AND} |
| OR cells                       | ${S_OR} | ${P_OR} |
| XOR cells                      | ${S_XOR} | ${P_XOR} |
| NOT cells                      | ${S_NOT} | ${P_NOT} |
| Wires                          | ${S_WIRES} | ${P_WIRES} |

The register file dominates the flip-flop count in both cores (31 x 32 = 992
bits). The pipeline adds the IF/ID/EX/MEM/WB pipeline registers, which is why it
has ~${P_FF} flip-flops vs ~${S_FF} and somewhat more combinational logic
(forwarding muxes and the hazard unit).

## Critical-path proxy (longest combinational path, mapped cells)

| Core             | Logic depth (levels) |
|------------------|---------------------:|
| Single-cycle     | ${S_DEPTH} |
| 5-stage pipeline | ${P_DEPTH} |

The single-cycle core's path runs fetch -> decode -> ALU -> data-memory address
-> load extend -> writeback mux all in one cycle, so it is the longer path
(${S_DEPTH} levels). The pipeline splits that work across stages, shortening the
worst stage to ${P_DEPTH} levels -> about **${RATIO}x** the relative clock-rate
headroom under this generic mapping.

## What this means with the CPI numbers

The pipeline has CPI > 1 (~1.4 on the branch-heavy C benchmarks; see
\`docs/PERF.md\`) while the single-cycle core is CPI = 1.0. Raw cycle counts thus
favor single-cycle. But execution time = cycles x clock period, and the
pipeline's shorter critical path (proxy above) lets it clock faster. A real PDK
would widen the depth gap further, because the single-cycle path also serializes
the SRAM access that the pipeline overlaps. With a balanced 5-stage split the
classic expectation is a net speedup despite the higher CPI; the exact crossover
depends on the PDK and memory timing, which this generic flow does not model.
MD

echo "[synth] wrote $OUT"
echo "  single:   cells=$S_CELLS ff=$S_FF depth=$S_DEPTH"
echo "  pipeline: cells=$P_CELLS ff=$P_FF depth=$P_DEPTH"
