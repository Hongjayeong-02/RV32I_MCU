########################################
# hold violating paths at flat OCV derate 0.95 / 1.05 : mcu_chip_top (Tempus, sign-off views only)
#   run in the APR work directory that holds ChipFinish.dat and outputs/*.spef :
#   tempus -files ../scripts_chip/sta_hold4_mcu.tcl -log tempus_hold4.log
#   The P&R DB is only read, never saved.
#   set_analysis_view is never called (same reason as sta_derate_mcu.tcl).
########################################
set DESIGN mcu_chip_top
set OUT    rpt_hold4
file mkdir $OUT

read_design ChipFinish.dat $DESIGN
read_spef -rc_corner WORST outputs/${DESIGN}_worst.spef
read_spef -rc_corner BEST  outputs/${DESIGN}_best.spef

set_interactive_constraint_modes [all_constraint_modes -active]
set_propagated_clock [all_clocks]
set_interactive_constraint_modes {}

if {[catch {set_analysis_mode -analysisType onChipVariation -cppr both} msg]} {
    puts "WARN analysis_mode : $msg"
}

set_timing_derate -early 0.95 -late 1.05
update_timing -full
report_timing -early -max_paths 6 -nworst 1 -path_type full_clock > $OUT/hold_d095_top6.rpt
report_analysis_summary > $OUT/summary_d095.rpt

puts "STA_HOLD4_DONE : see $OUT"
exit
