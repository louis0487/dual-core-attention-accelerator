# Step 4 - Two Cores on Two Clocks

Fourth entry in the rebuild series. Step 3 built one core around hard SRAM macros. This
step puts two of those cores on one chip, each on its own clock, and makes them work on
one problem: each core holds half of the keys, the normalization of every row needs the
row sums of both cores, and so the cores pass their sums across the clock boundary
through an asynchronous handshake. The core is built once as a hard macro, bottom-up,
and the chip places it twice.

**Status: complete as a course deliverable.** The core is synthesized, placed and routed
as a macro, clean in the Innovus DRC, connectivity and antenna checks; the chip is
synthesized and placed and routed around two instances of it, also clean; and a zero-delay gate-level
simulation of the routed netlist, three levels deep, gets every row right on both cores:
the Q x K products, the normalized rows and norm x V. Timing is not closed, which the
course allows before step 5. Inside the core, setup WNS is -2.977 ns at 1.0 ns and 26
hold violations remain. The crossing between the cores meets its constraint in both
directions. Hold at the chip level is not checked at all, most likely because the
core's timing model has no hold arcs and the I/O delays are max-only; that gap is
described below and carried into step 5.

## What this step builds

The query vectors (`qdata.txt`) go to both cores; the sixteen keys are split between
them, eight in `kdata_core0.txt` and eight in `kdata_core1.txt`; each core computes the
products against its own keys. Normalization divides by the sum over all sixteen keys,
so each core needs the other core's row sums. The two cores run on unrelated clocks -
1.0 ns and 1.3 ns in the testbench - so passing those sums is a clock domain crossing.

The divisor follows `sfp_row.v:61`: each core's row sum is truncated by 7 bits before
the two are added, (S0 >> 7) + (S1 >> 7). The testbench model does the same.

The second check, norm x V, runs on the same hardware with different data (course FAQ
32): each core loads its `norm_coreN.txt` into the query memory and `vdata.txt` into
the key memory and computes on its own. Nothing is merged across the cores for it.
There is a single `vdata.txt` shared by both cores, so merging the two halves would not
mean anything, and doing it in hardware would need a second crossing, 160 bits wide.

Unlike the first version of this project, which clocked both cores from one clock, the
cores here really run on separate clocks. Every flip-flop inside a core is clocked by
that core's clock, and the top level holds no logic, only the wiring between the cores.

## The crossing

`verilog/sum_xchg.v` sits inside each core and holds one sender and one receiver.
Between the cores run two channels, one in each direction (`x01_*` from core 0 to core
1, `x10_*` back), each a 24-bit data bus, a request and an acknowledge: 52 wires in all.

The protocol is a four-phase handshake:

1. The instruction bit `inst[20]` (`sum_xfer`) tells the sender to send. On the next
   edge it loads the row sum into `tx_data`; one edge later it raises `tx_req`.
2. The receiver sees the request through a two-flop synchronizer (`verilog/sync.v`),
   captures `rx_data` and raises `rx_ack`.
3. The sender sees the acknowledge through its own synchronizer, drops the request and
   pops the sum it has just sent from its FIFO.
4. The receiver sees the request fall and drops the acknowledge.

Only the request and the acknowledge are synchronized. The data bus is not: it is loaded
a full cycle before the request rises and does not change again until the sender is
back in its idle state, after the acknowledge has fallen, so it is stable whenever the
receiver samples it.

The bus is 24 bits wide, but the receiver uses only bits 23 to 7 - `sfp_row.v:61`
truncates the incoming sum the same way it truncates its own - so 7 wires in each
direction are driven but never used. Narrowing the bus to 17 bits is noted for later.

The testbench (`verilog/fullchip_tb.v`) drives each core from its own driver on its own
clock. The two drivers meet only at barriers around each row's exchange, and a sender
waits a fixed 20 cycles after a send. Before the netlist work began, the testbench was
run against deliberately broken versions in a quick local simulator: with the received
sum held at zero, both cores get 0 of 8 normalized rows right, and with the wait cut to
2 cycles they get 6 and 3 of 8. It also passes with the clocks pushed to 1.0/4.6 ns and
3.7/1.3 ns.

## The core as a macro

### Synthesis

The step 3 flow: Design Compiler, with the SRAM macros entering as port-only stubs. The
SRAM macros themselves are step 3's; their gate netlists in `subckt/` are byte-identical
to step 3's.

| metric | value |
|---|---|
| Core cell area | 159,314.40 um2, macros excluded |
| ... of which the exchange (`sum_xchg`) | 510.12 um2, 0.32% |
| Total power | 46.7146 mW (45.3611 dynamic + 1.3535 leakage) |
| Worst slack at 1.0 ns | -3.090 ns |
| Clock loads | 4,644 |

Power is a vectorless estimate and leaves out the macros. The worst path starts at the
read pointer of the normalizer's row-sum FIFO and ends in an `sfp_row` output register,
which by the RTL puts the single-cycle divider (`sfp_row.v:114-122`) on it: the same
path step 3 reported.

Before place-and-route, a post-synthesis simulation checks the mapped core: the
testbench wires two copies of it exactly as `fullchip.v` does (`+define+CORE_GLS`), with
behavioral memories behind the macro names. Every check passed.

### Floorplan, placement and clock tree

The core keeps step 3's die, 710 x 718 um around a 690 x 698 um core, and step 3's
macro arrangement. What changes is the pins: the 52 exchange pins join the north edge,
the receive group in the west half and the transmit group in the east half, on M2 at a
4 um pitch. All 299 pins are legal.

Clock tree synthesis finds 4,644 sinks: 4,641 flip-flops and 3 other sinks, presumably
the three macro clock pins. Skew after clock tree synthesis is 0.867 ns, with insertion
delays from 0.396 to 1.263 ns.

### Routing, and the step that was taken out

Routing starts from step 3's flow - `routeDesign`, then post-route setup and hold
optimization - and adds a post-route pass for design rule violations (max capacitance
and transition). The first version
ended with one more step, an incremental post-route optimization
(`optDesign -postRoute -incr`). It bought a little register-to-register setup slack,
-2.977 to -2.912 ns, and paid for it twice: the I/O paths got worse, -0.144 to -0.247
ns, and the hold violations, 28 after the first post-route optimization, stood at 1,140
at the end of the run, with the clock skew at 1.526 ns. The log shows the incremental
step sizing and inserting cells on clock paths, which reads like useful skew - capture
clocks pushed later to help setup, at the expense of hold - but that reading was not
verified, and hold was not measured just before the step, so its exact share is not
known either. A hold fix run afterwards brought the count down only to 630.

The step was removed, and routing was rerun from the clock tree database. The final
run ends with 26 hold violations.

### Results

Innovus 21.10-p004_1; setup at the worst-case corner, hold at the best-case corner.

| metric | value |
|---|---|
| Setup WNS / TNS | -2.977 ns / -1,727.5 ns over 2,713 of 7,544 paths |
| ... register-to-register | -2.977 ns / -1,720.1 ns over 2,580 of 7,029 paths |
| ... I/O paths | -0.144 ns / -7.394 ns over 133 of 892 paths |
| Hold WNS / TNS | -0.023 ns / -0.136 ns over 26 of 6,869 paths, all register-to-register |
| Instances | 68,314 |
| Core / die area | 481,620 / 509,780 um2 |
| Density | 64.924% |
| Clock skew / insertion delay | 1.032 ns / 0.378 to 1.410 ns (4,644 sinks) |
| Congestion overflow | 0.01% H, 0.00% V |
| Total power | 258.93 mW, default activity (0.2 on flops and inputs) |
| Max cap / transition / fanout / length violations | 0 |

Innovus checks: DRC 0, connectivity 0, antenna 0 (no foundry DRC or LVS run).

The setup picture is step 3's: the worst path at synthesis needs about four cycles of
logic in one (3.997 ns of arrival time), presumably the same divider path after routing,
though the post-route worst path was not read back. Fixing it is step 5 work. The two
power numbers are not comparable: they come from different tools, and the synthesis
number leaves out the macros.

### The abstract handed to the chip

`outputGen.tcl` writes the core's views for the chip-level flow:

- **LEF abstract** (`write_lef_abstract -specifyTopLayer 6 -stripePin -noCutObs
  -PGpinLayers {M6} -portForEachStripePin`): a 710 x 718 um block with 299 signal pins
  (212 on M2, 87 on M3) and the power and ground stripes exported as pins on M6, 33 ports
  each. Obstructions cover M1 to M6 only, which leaves M7 and M8 free for the chip to
  route over the core.
- **Antenna data** in the LEF, with gaps: 79 input pins carry no gate area and 7 output
  pins no diffusion area. Seven of the inputs are `rx_data[6:0]`, which drive nothing
  (verified against `sfp_row.v:61`); 72 more presumably lead straight to SRAM pins, and
  the SRAM macros carry no antenna data; the 7 outputs were not traced.
- **Timing models** for the worst and best corners, extracted from the routed core. They
  have setup arcs but **no hold arcs** - nor do the SRAM macro models from step 3, and
  extracting at the hold corner did not change that. Why was not investigated. The
  consequence shows up at the chip level.
- A gate netlist written without the SRAM module definitions (`-excludeCellDef`), and
  the layout.

## The chip

### Synthesis

The core enters chip synthesis as a port-only stub (`verilog/core_macro_stub.v`, 299
bits), marked `dont_touch` and instantiated by name. `fullchip.v` passes it no
parameters, because the core's netlist has none left. The netlist holds the two core
instances and nothing else.

The constraints (`constraints/fullchip.sdc`) carry the crossing:

- Two clocks, `clk0` and `clk1`, both at 1.0 ns, declared asynchronous to each other with
  `set_clock_groups -asynchronous -allow_paths`.
- `set_max_delay 2.0` from each core instance to the other, so the 52 crossing wires
  stay short enough. What the protocol needs is that the data never arrives later than
  the request has had time to cross the receiver's synchronizer: about one sender cycle
  plus two receiver cycles, less the setup time, or about 3 ns with both clocks at 1.0 ns.
  That bound was derived from the RTL and not simulated; 2.0 ns leaves margin under it.
  Hold on these wires is safe by construction, since the data only changes after the
  acknowledge has fallen.
- `-allow_paths` is what keeps the max delay alive: per the command reference, an
  asynchronous clock group alone turns every crossing path into a false path, and a
  false path outranks a max delay. The case without `-allow_paths` was not run; with
  it, Innovus reports the crossing paths with a 2.0 ns path delay, so the constraint
  takes effect.
- Input and output delays of 0.2 ns per core side, and false paths from the two resets.

Synthesis printed no errors. Of its 178 warnings, 174 are one per input bit of the two
cores, raised by `set_driving_cell` on the input ports.

### Floorplan and pins

The die is 1520 x 788 um. The cores sit side by side at (30, 30) and (780, 30), both
unrotated, with a 40 um gap between them and a 40 um channel above them for the
crossing wires; each has a 5 um halo.

All 494 chip pins are placed: the 320 outputs on the south edge on M2 and the 174
inputs on the west edge on M3. Core 1's inputs enter on
the west edge too, each 2 um above the core 0 pin of the same name, and are meant to
cross over core 0 on the layers its abstract leaves free; M7 carries much of the
chip's wiring, which fits, though it was not traced net by net. The clock `clk1` is the
exception: it is routed on M3 and M4, so it cannot cross the core and goes around.

### The power grid, and how it got to zero

The chip has a core ring on M7 and M8, horizontal M7 stripes every 40 um, which via
down to the cores' M6 power pins, and vertical M8 stripes every 20 um above them.

The first grid failed verification with 359 DRC violations (350 minimum-step on M6 and 9
spacing on M7) and 55 connectivity errors, all on power and ground. (The connectivity
counts here leave out the 52 crossing nets, which are not routed until later.) The M8 stripe
pattern, started at a 30 um offset with a 20 um pitch, put a stripe right against the
edges of the cores at x = 740 and 780 um. Moving the pattern (start offset 17 um, stop offset 10 um) cleared every
minimum-step violation and left 22 spacing violations on M7 and 61 connectivity errors.

The rest came from the standard cell rails. The chip has rows in the gap and the
channel for the buffers that optimization adds, and by default `sroute` extends each
row's rail past the row end to the first M8 stripe it meets; next to a core, that
extension ran on M7 alongside the stripes. Telling `sroute` not to extend the rails cleared the DRC but left 854
connectivity errors - rail ends left open. What worked was a block ring around each
core, on M3 and M4 inside the halo, which gives every row end a target right next to
it. With it, `sroute` connected 810 rail ends, and the final chip verifies with 0 DRC,
0 connectivity and 0 antenna violations.

### Placement, clock tree and routing

The tools add the only standard cells on the chip, 157 cells and 195.12 um2 in the
final netlist; by instance name, 155 come from optimization and one from clock tree
synthesis. Which nets they sit on was not traced. Each clock drives a single sink,
the clock pin of its core, through at most one buffer; insertion delay is 0.002 ns on
`clk0` and 0.103 ns on `clk1`, whose port on the west edge is far from core 1. Routing
takes 27 seconds; M7 carries 50,622 um of the 122,619 um total.

### Results

| metric | value |
|---|---|
| Setup WNS / TNS | -0.270 ns / -35.343 ns over 299 of 528 paths |
| ... crossing paths (register-to-register) | +0.071 ns, 0 of 38 paths failing |
| ... I/O paths | -0.270 ns / -35.343 ns over 299 of 490 paths |
| Crossing, core 1 to core 0 / core 0 to core 1 | +0.071 ns / +0.441 ns against the 2.0 ns max delay |
| Hold | no paths checked - see below |
| Standard cells | 157, 195.12 um2 |
| Clock insertion delay | 0.002 ns (clk0) / 0.103 ns (clk1) |
| Total wire length | 122,619 um |
| Congestion overflow | 0.04% H, 0.00% V |
| Max cap / transition / fanout / length violations | 0 |

Innovus checks: DRC 0, connectivity 0, antenna 0 (no foundry DRC or LVS run). The
antenna check cannot see into the core pins whose areas are missing from the abstract.

### What the chip numbers say

**The crossing closes.** Each direction, from one core to the other, has 19 timed
paths - the 17 data bits the receiver uses, that channel's request, and the acknowledge
of the opposite channel - and 38 is exactly the register-to-register path count. The worst is core 1's `tx_data[23]` into core 0, at +0.071 ns; the
other direction has +0.441 ns. The 7 unused data bits in each direction are not timed.

**The I/O failures come from the core.** The failing paths run from a core's `out`
pins to the chip outputs: the core's clock-to-output delay plus the 0.2 ns output delay
does not fit in 1.0 ns, and the clock latency at the chip level adds to it.

**Hold is not checked at the chip level.** The hold report finds 0 paths, not 0
violations. Two things likely leave it with nothing to check: the core's timing model
has no hold arcs, so the crossing paths have no hold check at the capturing core, and
the input and output delays are set for max only. Step 5 has to close this, either with
timing models that carry hold arcs or with an interface logic model of the core.

**Chip-level power is not reported.** The top-level power report covers only the top's
own cells and wiring, 1.895 mW; the core's timing model presumably carries none of the
core's internal power.

## Gate-level simulation

| run | netlist | delays | each core: Q x K / normalized / norm x V |
|---|---|---|---|
| RTL | RTL + macro behavioral model | none | 8/8, 8/8, 8/8 |
| post-synthesis | two mapped cores + behavioral memories | none | 8/8, 8/8, 8/8 |
| routed, three levels | routed chip + routed core + SRAM macro netlists | none | 8/8, 8/8, 8/8 |

Xcelium 22.03-s001, clocks at 1.0 and 1.3 ns. The routed run is zero-delay with a 20 ps
floor on sequential primitives, so that data and clock never reach a flip-flop at the
same instant. It shows that the routed netlist does what the RTL does; it claims nothing
about timing, which rests on static timing analysis. No SDF-annotated run was made in
this step: the chip has no hold check yet, and annotated simulation belongs with the
timing work of step 5.

The routed run is three netlists deep: the chip netlist instantiates the core twice, the
core netlist instantiates the SRAM macros, and step 3's SRAM gate netlists fill those in.
Two lessons from earlier steps shaped it:

- The chip netlist is written without a definition of `core` (`-excludeCellDef`). An
  empty module of that name would shadow the real core, as the empty SRAM modules did in
  step 3. The simulation log shows every library file in use (no `LIBNOU`), and its
  warnings point into the routed core netlist, so the real core was simulated.
- The core netlist is hierarchical, not flattened. Step 1 had to flatten its netlist
  because a hierarchical write left dangling nets; here the hierarchical netlist passes
  every check, so no flattening was needed for this one.

![GLS overview](../figs/step4_gls_overview.png)

The whole run, 0 to 545.6 ns. Each core resets, computes Q x K and reads it out,
exchanges row sums and divides, reads out the normalized rows, resets again and runs
norm x V. Core 1 runs on the slower clock and finishes later. `out0` and `out1` read X
until the first read of the output memory, which updates its output only on a read.

![The crossing](../figs/step4_gls_xchg.png)

The first row exchange, 132.8 to 145.5 ns. The upper `sum_xfer` belongs to core 0 and
the lower to core 1. Core 0 to core 1 (`x01`): data at 133.52 ns, request up at 134.52,
acknowledge up at 137.17, request down at 139.52, acknowledge down at 142.37. Core 1 to
core 0 (`x10`): data at 134.57, request up at 135.87, acknowledge up at 138.52, request
down at 142.37, acknowledge down at 144.52. Every edge sits 20 ps after an edge of the
clock that drives it - the sender's clock for the data and the request, the receiver's
for the acknowledge - and every wait is three edges of the other side's clock: two
synchronizer stages and one state register. The data settles a cycle before its request
and holds while the request is up. One detail shows why the synchronizer is there: core
0 raises its request at 134.52 ns and core 1's clock samples it at 134.55 ns, 30 ps
later. A zero-delay simulation takes that cleanly. In silicon it is the case the first
synchronizer stage exists for: that stage may go metastable, and the second stage gives
it a cycle to settle.

![GLS readout](../figs/step4_gls_readout.png)

The checking signals of both testbench drivers over the whole run. Below `out0` and
`out1`, `pmem_rd`, `pass_cnt` and `errors` belong to core 0's driver, and the same three
in reverse order to core 1's. Each core shows three readouts - Q x K,
normalized, norm x V - in which the memory is read for 8 consecutive cycles and the pass
counter climbs from 0 to 8, while the error counter stays at 0. The run of 8 reads right
after the first readout is the first normalization pass, which reads the row sums and
checks nothing. The counters read x until the first readout initializes them.

## Open items for step 5

- Setup inside the core: -2.977 ns, presumably the single-cycle divider.
- 26 hold violations inside the core, and no hold check at all at the chip level.
- The chip's I/O paths, which inherit the core's clock-to-output delay.
- Timing models without hold arcs, and the antenna gaps in the core abstract.
- The constraints have no clock uncertainty. The flow has worst- and best-case views
  only - there is no typical RC table, and the macro timing models exist for worst and
  best case only - while the course states the step 5 setup target at the typical
  corner.
- Narrowing the crossing bus to the 17 bits that are used.

## Files

```
step4/
  run_dc_sram.tcl, *_sram.tcl   the SRAM macro flow, carried over from step 3
  run_dc.tcl                    core synthesis with the SRAM stubs
  loadDesignTech_core.tcl       core place-and-route setup, SRAM views from subckt/
  initialFloorplan_core.tcl     core size, macro placement, halos, power
  pinPlacement_core.tcl         core pins, exchange pins on the north edge
  placement_core.tcl            core placement
  clock.tcl, route.tcl          clock tree and routing, shared by core and chip
  reportDesign.tcl              the core numbers above - run before outputGen
  outputGen.tcl                 core abstract, timing models, netlist, layout
  run_dc_top.tcl                chip synthesis with the core stub
  loadDesignTech.tcl            chip setup, core views from subckt/
  initialFloorplan_top.tcl      die, core placement, rings, stripes, block rings
  pinPlacement.tcl              chip pins
  placement_top.tcl             chip placement
  reportDesign_top.tcl          the chip numbers above, crossing paths included
  outputGen_top.tcl             chip netlist (no core definition) and merged layout
  constraints/                  core.sdc, fullchip.sdc (two clocks, the crossing),
                                sram64.sdc, sram160.sdc
  run_gui                       simulation wrapper (RTL / core / chip / clock knobs)
  orient_probe.tcl, pin_check.tcl, abstract_check.sh, checkNetlist.tcl,
  check_setup.sh, flatOut.tcl, clean_pnr.sh, cmpnl.sh   tools carried over from step 3
  *.txt                         input vectors supplied by the course
  verilog/
    core.v, fullchip.v          one core; two cores wired to each other
    sum_xchg.v, sync.v          the crossing: handshake and synchronizer
    core_macro_stub.v           port-only core for chip synthesis - never simulated
    sram_macro_stub.v           port-only SRAMs for core synthesis - never simulated
    sram_macro_model.v          behavioral SRAMs for RTL and post-synthesis simulation
    fullchip_tb.v               two drivers on two clocks, three checks per core
    ...                         the step 3 design
```

## Running it

The core, in `dc_shell` and then in `innovus`:

```
source run_dc.tcl                         (dc_shell; then move core.out.v into netlist/)
CORE=1 NO_SDF=1 ./run_gui                 post-synthesis check of the mapped core
```

Then in `innovus`, source `loadDesignTech_core.tcl`, `initialFloorplan_core.tcl`,
`pinPlacement_core.tcl`, `placement_core.tcl`, `clock.tcl`, `route.tcl`,
`reportDesign.tcl` and `outputGen.tcl`, in that order. Copy `core.lef`, `core_WC.lib`,
`core_BC.lib`, `core.pnr.v` and `core.gds2` into `subckt/`.

The chip: `source run_dc_top.tcl` in `dc_shell` and move the netlist into `netlist/`;
then in `innovus` source `loadDesignTech.tcl`, `initialFloorplan_top.tcl`,
`pinPlacement.tcl`, `placement_top.tcl`, `clock.tcl`, `route.tcl`,
`reportDesign_top.tcl` and `outputGen_top.tcl`. Then, back in the shell:

```
NO_SDF=1 ./run_gui 2>&1 | tee gls.log     three-level zero-delay simulation
```

No netlists, SDF, macro views, databases or tool reports are tracked in this
repository: they all derive from the foundry libraries and stay out of the public tree.
The figures show only testbench signals and the crossing wires, under their RTL names.
