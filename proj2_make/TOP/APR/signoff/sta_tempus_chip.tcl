########################################
# Signoff STA (Tempus) : mcu_chip_top (chip v2, CLK_SYS 10 ns / CLK_UART 20.833 ns)
#   prerequisite (Innovus, once) : BEST SPEF, the chip flow writes WORST only
#     restoreDesign ChipFinish.dat mcu_chip_top ; setExtractRCMode -engine postRoute ; extractRC
#     rcOut -spef outputs/mcu_chip_top_best.spef -rc_corner BEST
#   run from APR/work_chip_v2p03 :
#   tempus -files ../signoff/sta_tempus_chip.tcl |& tee ../log/sta_tempus_chip.log
#   Same flow as UART V3 6_verify/sta_tempus (book vol.2 ch.10 Practice 0).
#   The P&R DB is only read, never saved.
########################################
set DESIGN mcu_chip_top
set RPT    reports/sta_tempus
file mkdir $RPT

## 1. P&R DB
read_design ChipFinish.dat $DESIGN

## 2. Parasitics : DB was saved without RC, so read SPEF per RC corner
read_spef -rc_corner WORST outputs/${DESIGN}_worst.spef
read_spef -rc_corner BEST  outputs/${DESIGN}_best.spef

## 3. Propagated clock (otherwise ideal clock waveform)
set_interactive_constraint_modes [all_constraint_modes -active]
set_propagated_clock [all_clocks]
set_interactive_constraint_modes {}

## 4. Full timing update (SPEF annotation is applied here)
update_timing -full

## 5. Checks
check_timing                       > $RPT/check_timing.rpt
check_timing -verbose              > $RPT/check_timing_v.rpt
report_annotated_parasitics        > $RPT/annot.rpt
report_analysis_coverage           > $RPT/coverage.rpt
report_analysis_coverage -verbose untested > $RPT/cov_untested.rpt

## 6. Setup (late, SS_WORST) / Hold (early, FF_BEST)
report_timing -late  -max_paths 5 -path_type full_clock > $RPT/setup.rpt
report_timing -early -max_paths 5 -path_type full_clock > $RPT/hold.rpt
report_analysis_summary            > $RPT/summary.rpt

## 7. Clock-domain view : worst path per clock group
report_timing -late  -clock_from CLK_SYS -clock_to CLK_SYS  > $RPT/setup_sys.rpt
report_timing -late  -clock_from CLK_UART -clock_to CLK_UART > $RPT/setup_uart.rpt
report_timing -early -clock_from CLK_SYS -clock_to CLK_SYS  > $RPT/hold_sys.rpt
report_timing -early -clock_from CLK_UART -clock_to CLK_UART > $RPT/hold_uart.rpt

## 8. CDC paths (set_max_delay = shorter period, hold false path)
report_timing -late -clock_from CLK_SYS  -clock_to CLK_UART > $RPT/cdc_sys2uart.rpt
report_timing -late -clock_from CLK_UART -clock_to CLK_SYS  > $RPT/cdc_uart2sys.rpt

puts "STA_TEMPUS_DONE : see $RPT"
