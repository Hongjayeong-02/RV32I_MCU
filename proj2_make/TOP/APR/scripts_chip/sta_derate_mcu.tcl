########################################
# Flat OCV derate sweep : mcu_chip_top (Tempus, sign-off views only)
#   run in the APR work directory that holds ChipFinish.dat and outputs/*.spef :
#   tempus -files ../scripts_chip/sta_derate_mcu.tcl -log tempus_derate.log
#   The P&R DB is only read, never saved.
#
#   set_analysis_view is never called (switching views changed the FF hold result
#   in this Tempus version, so the sign-off views FUNC_SS_WORST / FUNC_FF_BEST stay as loaded).
#   derate (early / late) : 1.00/1.00  0.97/1.03  0.95/1.05  0.90/1.10
########################################
set DESIGN mcu_chip_top
set OUT    rpt_derate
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

foreach {tag e l} {d100 1.00 1.00  d097 0.97 1.03  d095 0.95 1.05  d090 0.90 1.10} {
    set_timing_derate -early $e -late $l
    update_timing -full
    report_timing -late  -max_paths 1 -path_type full_clock > $OUT/setup_${tag}.rpt
    report_timing -early -max_paths 1 -path_type full_clock > $OUT/hold_${tag}.rpt
    report_analysis_summary > $OUT/summary_${tag}.rpt
    puts "DERATE $tag done"
}

puts "STA_DERATE_DONE : see $OUT"
exit
