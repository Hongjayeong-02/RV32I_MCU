# MCU chip v2p04 : re-run CTS -> Route -> ChipFinish from v2p03 PlaceOpt
# only change vs v2p03 : explicit CCOpt slew target (SDC set_clock_transition 0.05 = ideal-clock value was taken as target)
# run : mkdir -p ~/PROJ2/proj2_make/TOP/APR/work_chip_v2p04 ; cd there
#       innovus -nowin -files ../scripts_chip/run_v2p04_cts.tcl -log ../log/apr_chip_v2p04
restoreDesign ../work_chip_v2p03/PlaceOpt.dat mcu_chip_top
puts "V2P04 topRoutingLayer = [getDesignMode -topRoutingLayer]"

set_ccopt_property target_max_trans 0.100
puts "V2P04 target_max_trans = [get_ccopt_property target_max_trans]"

source ../scripts_chip/3_PostCTSopt.tcl
source ../scripts_chip/4_RouteDesign_PowerAnalysis.tcl
source ../scripts_chip/5_ChipFinish.tcl

report_ccopt_clock_trees -file reports/v2p04_clock_trees.rpt
report_ccopt_skew_groups -file reports/v2p04_skew_groups.rpt
timeDesign -postRoute       -outDir reports/v2p04_final -prefix final
timeDesign -postRoute -hold -outDir reports/v2p04_final -prefix final
puts "V2P04 DONE"
exit
