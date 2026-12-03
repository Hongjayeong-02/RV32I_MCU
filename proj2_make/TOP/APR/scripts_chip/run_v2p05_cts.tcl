# MCU chip v2p05 : re-run CTS -> Route -> ChipFinish from v2p03 PlaceOpt
# change vs v2p03 : explicit CCOpt slew target 0.1 ns + leaf max_fanout 32 (v2p04 : target only -> 708 pins at 0.113 ns, RAM flops)
# run : mkdir -p ~/PROJ2/proj2_make/TOP/APR/work_chip_v2p05 ; cd there
#       innovus -nowin -files ../scripts_chip/run_v2p05_cts.tcl -log ../log/apr_chip_v2p05
restoreDesign ../work_chip_v2p03/PlaceOpt.dat mcu_chip_top
puts "V2P05 topRoutingLayer = [getDesignMode -topRoutingLayer]"

set_ccopt_property target_max_trans 0.100
set_ccopt_property max_fanout 32
puts "V2P05 target_max_trans = [get_ccopt_property target_max_trans] max_fanout = [get_ccopt_property max_fanout]"

source ../scripts_chip/3_PostCTSopt.tcl
source ../scripts_chip/4_RouteDesign_PowerAnalysis.tcl
source ../scripts_chip/5_ChipFinish.tcl

report_ccopt_clock_trees -file reports/v2p05_clock_trees.rpt
report_ccopt_skew_groups -file reports/v2p05_skew_groups.rpt
timeDesign -postRoute       -outDir reports/v2p05_final -prefix final
timeDesign -postRoute -hold -outDir reports/v2p05_final -prefix final
puts "V2P05 DONE"
exit
