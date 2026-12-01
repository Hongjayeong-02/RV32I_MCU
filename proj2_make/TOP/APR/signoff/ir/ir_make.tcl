########################################
# ir_make.tcl : MCU chip (v2) - stripe pitch variant -> DEF / netlist / SPEF for Voltus
#   run from APR/work_chip_v2p03 :
#     setenv PITCH 15 ; innovus -no_gui -files ../signoff/ir/ir_make.tcl -log ../log/ir_make_15
#   PITCH 30 = as built (no change). Other pitches : Metal8 stripes removed and re-added,
#   placement / signal routing untouched (signals stop at Metal5), DB is NOT saved.
########################################
set P $env(PITCH)
restoreDesign ChipFinish.dat mcu_chip_top
set OUT ../work_ir/ir_$P
file mkdir $OUT
if {$P != 30} {
    editDelete -type Special -net {VDD VSS} -shape STRIPE
    addStripe -nets {VDD VSS} -layer Metal8 -direction vertical \
              -width 1 -spacing 1 -set_to_set_distance $P \
              -start_from left -start_offset [expr {$P / 2.0}]
    sroute -connect {corePin} -nets {VDD VSS} \
           -allowJogging 1 -allowLayerChange 1 \
           -layerChangeRange {Metal1 Metal9} -corePinTarget {ring stripe}
}
verifyConnectivity -type special -nets {VDD VSS} -error 1000 -report $OUT/pg_conn.rpt
setExtractRCMode -engine postRoute
extractRC
rcOut -spef $OUT/mcu_chip_top_worst.spef -rc_corner WORST
rcOut -spef $OUT/mcu_chip_top_best.spef  -rc_corner BEST
saveNetlist $OUT/mcu_chip_top.v
defOut -floorplan -netlist -routing $OUT/mcu_chip_top.def
puts "IR_MAKE DONE $P"
exit
