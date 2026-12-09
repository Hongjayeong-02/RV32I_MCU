## MCU chip output load sensitivity : 0.01 pF (SDC) vs 5 pF vs 10 pF
## run in APR/work_chip_v2p05 : tempus -files ../scripts_chip/sta_load_mcu.tcl -log tempus_load.log
set DESIGN mcu_chip_top
read_design ChipFinish.dat $DESIGN
read_spef -rc_corner WORST outputs/${DESIGN}_worst.spef
if {[file exists outputs/${DESIGN}_best.spef]} {
    read_spef -rc_corner BEST outputs/${DESIGN}_best.spef
}
set_interactive_constraint_modes [all_constraint_modes -active]
set_propagated_clock [all_clocks]
file mkdir rpt_load

foreach ld {0.01 5 10} {
    set_load $ld [all_outputs]
    update_timing -full
    report_timing -late -to [all_outputs] -max_paths 5 -path_type summary > rpt_load/r2o_${ld}pF.rpt
    report_constraint -drv_violation_type max_transition -all_violators > rpt_load/tran_${ld}pF.rpt
    report_constraint -drv_violation_type max_capacitance -all_violators > rpt_load/cap_${ld}pF.rpt
}
exit
