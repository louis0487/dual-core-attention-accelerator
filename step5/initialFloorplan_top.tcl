set ori_pmem "MX"
set ori_qk   "R270"
if {$ori_pmem eq "" || $ori_qk eq ""} {
    puts "initialFloorplan: ERROR - set ori_pmem and ori_qk from the orient_probe tables first"
    return
}

floorPlan -site core -d 1520 788 30.0 30.0 30.0 30.0

globalNetConnect VDD -type pgpin -pin VDD -inst * -verbose
globalNetConnect VSS -type pgpin -pin VSS -inst * -verbose

# Lower left corner of each macro, in die coordinates. Exact instance names, not
# a wildcard: the archived tcl/step3 script took the first match of *qmem*, got
# an ordinary cell, and its macro placement did nothing without an error.
# placeInstance snaps to the nearest site and fixes the instance by default
# (innovusTCR p.2397).
placeInstance core_instance0     30 30 R0
placeInstance core_instance1     780 30 R0

# Halos only after placement: the manual defines them on the current
# orientation (p.761).
foreach m {core_instance0 core_instance1} {
    addHaloToBlock 5 5 5 5 $m
}

# No standard cell rows under the macros (cutRow with no options cuts them at
# every block, p.880), so sroute lays no M1 rails over their obstruction.
cutRow

# Power planning
addRing -spacing {top 2 bottom 2 left 2 right 2} -width {top 3 bottom 3 left 3 right 3} -layer {top M7 bottom M7 left M8 right M8} -center 1 -type core_rings -nets {VSS VDD}

addRing -spacing {top 1 bottom 1 left 1 right 1} -width {top 1 bottom 1 left 1 right 1} -layer {top M3 bottom M3 left M4 right M4} -offset 1 -type block_rings -around each_block -nets {VSS VDD}
# The step1 stripes were on M4, and the macro abstracts obstruct M1-M4, so no
# stripe may cross a macro below M5. The macro power pins are its M4 stripes
# (write_lef_abstract -stripePin -PGpinLayers 4), and a stripe that crosses a
# block power pin gets a via onto it by default (-skip_via_on_pin defaults to
# Standardcell only, p.2806). So power comes from above, across each macro's
# pins:
#   M6 vertical   - across qmem and kmem, whose M4 pins turn horizontal with
#                   the rotation; also feeds the standard cell rails, at the
#                   20 um pitch the step1 M4 stripes used
#   M5 horizontal - across psum_mem, whose M4 pins stay vertical after a flip
# Offset 30 puts the first sets over the macros, M6 inside x 20-99 and M5
# inside y 20-98. The manual measures the offset from the boundary of the
# stripe area without saying whether that is the core edge or the ring, so
# check in the GUI that every macro has a VDD/VSS pair across it.
addStripe -nets {VDD VSS} -layer M7 -direction horizontal -width 2 -spacing 2 -set_to_set_distance 40 -start_from bottom -start_offset 30 -stacked_via_bottom_layer M1 -stacked_via_top_layer M8
addStripe -nets {VDD VSS} -layer M8 -direction vertical -width 2 -spacing 2 -set_to_set_distance 20 -start_from left -start_offset 17 -stop_offset 10 -stacked_via_bottom_layer M1 -stacked_via_top_layer M8

# Only the standard cell follow pins. The macro pins are already tied in by the
# stripe vias; left to its default, sroute tries all five kinds (p.2862).
sroute -connect {corePin}
saveDesign ${design}_initial.enc

timeDesign -preplace -prefix ${design}_preplace
