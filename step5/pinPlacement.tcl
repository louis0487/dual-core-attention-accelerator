# Pin placement - Stage B, pins lined up with the macro pins they drive.
#
# Positions follow initialFloorplan.tcl: core 690 x 698 inside a 10 um margin,
# psum_mem at (20,20), qmem at (20,118), kmem at (20,418), 10 um halos.
#
# Direction along an edge: in Stage A, counterclockwise on the bottom edge and
# clockwise on the top edge both put index 0 at the left. Going round the same
# rectangle, clockwise on the left edge runs bottom to top and counterclockwise
# runs top to bottom. Every list below is built in index order, so index 0 is
# the pin at the start point.

# The end of qmem's left edge where D[0] lands after the rotation, top or
# bottom, read off the same orient_probe table as ori_qk.
set qk_d0_end "top"
if {$qk_d0_end ne "top" && $qk_d0_end ne "bottom"} {
    puts "pinPlacement: ERROR - set qk_d0_end to top or bottom from the orient_probe table first"
    return
}

setPinAssignMode -pinEditInBatch true

# out[159:0] on the bottom edge at the 4 um pitch of psum_mem's Q pins. Both
# groups are centred on x = 355, the die centre and the macro centre, so each
# out[i] sits straight under Q[i].
set out0_pins {}
set out1_pins {}
for {set i 0} {$i < 160} {incr i} { lappend out0_pins "out0\[$i\]" }
for {set i 0} {$i < 160} {incr i} { lappend out1_pins "out1\[$i\]" }
editPin -pinWidth 0.1 -pinDepth 0.52 -fixOverlap 1 -unit MICRON -spreadDirection counterclockwise -side Bottom -layer 2 -spreadType start -start {67 0} -spacing 4 -pin $out0_pins
editPin -pinWidth 0.1 -pinDepth 0.52 -fixOverlap 1 -unit MICRON -spreadDirection counterclockwise -side Bottom -layer 2 -spreadType start -start {817 0} -spacing 4 -pin $out1_pins


# mem_in[63:0] drives D on both 64 bit macros. Centre the group on the channel
# between them, y = 408, which spans 282 to 534, and start it at the end where
# D[0] sits, so every bit runs the same way into both macros.
set mem0_pins {}
for {set i 0} {$i < 64} {incr i} { lappend mem0_pins "mem_in0\[$i\]" }
if {$qk_d0_end eq "top"} {
    editPin -fixOverlap 1 -unit MICRON -side Left -layer 3 -spacing 4 -spreadType start -start {0 564} -spreadDirection counterclockwise -pin $mem0_pins
} else {
    editPin -fixOverlap 1 -unit MICRON -side Left -layer 3 -spacing 4 -spreadType start -start {0 282} -spreadDirection clockwise -pin $mem0_pins
}
set mem1_pins {}
for {set i 0} {$i < 64} {incr i} { lappend mem1_pins "mem_in1\[$i\]" }
if {$qk_d0_end eq "top"} {
    editPin -fixOverlap 1 -unit MICRON -side Left -layer 3 -spacing 4 -spreadType start -start {0 566} -spreadDirection counterclockwise -pin $mem1_pins
} else {
    editPin -fixOverlap 1 -unit MICRON -side Left -layer 3 -spacing 4 -spreadType start -start {0 282} -spreadDirection clockwise -pin $mem1_pins
}
# inst[15:12] is the address of qmem and kmem, and the Stage A critical path
# starts at the address pin. Keep these four just above mem_in, between the
# address pins of the two macros.
set addr0_pins {}
for {set i 12} {$i < 16} {incr i} { lappend addr0_pins "inst0\[$i\]" }
editPin -fixOverlap 1 -unit MICRON -side Left -layer 3 -spacing 4 -spreadType start -start {0 568} -spreadDirection clockwise -pin $addr0_pins
set addr1_pins {}
for {set i 12} {$i < 16} {incr i} { lappend addr1_pins "inst1\[$i\]" }
editPin -fixOverlap 1 -unit MICRON -side Left -layer 3 -spacing 4 -spreadType start -start {0 570} -spreadDirection clockwise -pin $addr1_pins

# The rest beside psum_mem, whose address is inst[11:8].
set ctrl0_pins {clk0 reset0}
for {set i 0} {$i < 21} {incr i} {
    if {$i < 12 || $i > 15} { lappend ctrl0_pins "inst0\[$i\]" }
}
editPin -fixOverlap 1 -unit MICRON -side Left -layer 3 -spacing 4 -spreadType start -start {0 50} -spreadDirection clockwise -pin $ctrl0_pins
set ctrl1_pins {clk1 reset1}
for {set i 0} {$i < 21} {incr i} {
    if {$i < 12 || $i > 15} { lappend ctrl1_pins "inst1\[$i\]" }
}
editPin -fixOverlap 1 -unit MICRON -side Left -layer 3 -spacing 4 -spreadType start -start {0 52} -spreadDirection clockwise -pin $ctrl1_pins

setPinAssignMode -pinEditInBatch false
