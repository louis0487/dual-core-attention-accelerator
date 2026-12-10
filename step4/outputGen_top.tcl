# The chip layout only references the macros. Merge their Stage A layouts in,
# or the GDS has three empty cells (streamOut -merge, innovusTCR p.1669).
set macro_gds "./subckt/core.gds2"
foreach f $macro_gds {
    if {![file readable $f]} {
        puts "outputGen: ERROR - cannot read $f; copy the Stage A GDS into ./subckt first"
        return
    }
}
streamOut ${design}.gds2 -merge $macro_gds
verifyProcessAntenna -report ${design}_final_antt.rpt
defOut -netlist -routing ${design}.def
saveNetlist ${design}.pnr.v -excludeCellDef {core}

