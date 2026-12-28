# MCU chip v2p06 : post-route hold ECO at flat OCV derate 0.95 / 1.05, from the v2p05 final DB (Innovus)
# commands = log/apr_chip_v2p06b_eco.cmd (final run). Step 1 (eco_before) comes from the first attempt
# (log/apr_chip_v2p06_eco.cmd : same DB and derate, timing report only ; that attempt used holdTargetSlack 0.005 and is not v2p06).
# run : mkdir -p ~/PROJ2/proj2_make/TOP/APR/work_chip_v2p06 ; cd there
#       innovus -nowin -files ../scripts_chip/run_v2p06_eco.tcl -log ../log/apr_chip_v2p06b_eco
# GDS (streamOut), DEF and summary are not regenerated here, so v2p06 has no PVS DRC / LVS.
file mkdir outputs reports
restoreDesign ../work_chip_v2p05/ChipFinish.dat mcu_chip_top
setDesignMode -topRoutingLayer Metal5
setAnalysisMode -analysisType onChipVariation -cppr both
setExtractRCMode -engine postRoute

## 1. before : hold, no derate and flat OCV derate 0.95 / 1.05
timeDesign -postRoute -hold -outDir reports/eco_before -prefix base
set_interactive_constraint_modes [all_constraint_modes -active]
set_timing_derate -early 0.95 -late 1.05
set_interactive_constraint_modes {}
timeDesign -postRoute -hold -outDir reports/eco_before -prefix d095

## 2. ECO : hold target slack 0 (derate stays on)
deleteFiller -prefix FILLER
setOptMode -holdTargetSlack 0
optDesign -postRoute -hold -outDir reports/eco_hold_opt
addFiller -cell {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1} -prefix FILLER

## 3. checks
checkPlace mcu_chip_top.checkPlace_eco.rpt
verify_drc -limit 1000 -report mcu_chip_top.eco_drc.rpt
verifyConnectivity -type all -error 1000 -warning 50 -report mcu_chip_top.eco_conn.rpt

## 4. after : derate 0.95 / 1.05, then no derate
timeDesign -postRoute -outDir reports/eco_after -prefix d095
report_constraint -drv_violation_type max_transition -all_violators
timeDesign -postRoute -hold -outDir reports/eco_after -prefix d095
set_interactive_constraint_modes [all_constraint_modes -active]
reset_timing_derate
set_interactive_constraint_modes {}
timeDesign -postRoute -outDir reports/eco_after -prefix d100
report_constraint -drv_violation_type max_transition -all_violators
timeDesign -postRoute -hold -outDir reports/eco_after -prefix d100

## 5. outputs for Tempus / GLS
saveNetlist -flat outputs/mcu_chip_top_pnr.v
saveNetlist outputs/mcu_chip_top_pnr_hier.v
write_sdf -view FUNC_SS_WORST -recrem split outputs/mcu_chip_top_pnr_max.sdf
write_sdf -view FUNC_FF_BEST  -recrem split outputs/mcu_chip_top_pnr_min.sdf
rcOut -spef outputs/mcu_chip_top_worst.spef -rc_corner WORST
rcOut -spef outputs/mcu_chip_top_best.spef  -rc_corner BEST
saveDesign ChipFinish
puts "V2P06 DONE"
exit
