########################################
# voltus_ir.tcl : static IR drop (Voltus XL license, run on a server that has it)
#   package layout (~/mcu_ir) :
#     scripts_chip/ pdk_mmmc_chip.tcl, mcu_chip_top.mmmc.view
#     lib/          modified PAD LEF (same as P&R)
#     syn/          mcu_chip_top_10ns.sdc
#     ir/           voltus_ir.tcl, ir_pdk_local.tcl (not committed)
#     work_ir/ir_<P>/ mcu_chip_top.v.gz, mcu_chip_top.def.gz, mcu_chip_top_worst.spef.gz
#   run from ~/mcu_ir/work_ir :
#     setenv PITCH 30 ; voltus -no_gui -files ../ir/voltus_ir.tcl -log ../log/voltus_30
#   Power / rail settings : static, vectorless (input activity 0.2), 0.9 V, threshold 10 %.
#     - voltage sources fixed at the 4 core power PADs (auto_fetch was optimistic for VDD, failed for VSS)
#     - gzip inputs, WORST SPEF only (rail view = FUNC_SS_WORST)
########################################
set P $env(PITCH)
set D ir_$P
set SDC  ../syn/mcu_chip_top_10ns.sdc
## PDK paths are kept out of the repo : ir_pdk_local.tcl defines
##   LEFS (tech LEF, std cell LEF, modified PAD LEF) and TCH (QRC tech file)
source ../ir/ir_pdk_local.tcl

## 1. design
read_lib -lef $LEFS
read_view_definition ../scripts_chip/mcu_chip_top.mmmc.view
read_verilog $D/mcu_chip_top.v.gz
set_top_module mcu_chip_top -ignore_undefined_cell
read_def $D/mcu_chip_top.def.gz
read_spef -rc_corner WORST $D/mcu_chip_top_worst.spef.gz

## 2. power (static, vectorless, same activity for every pitch)
file mkdir $D/power
set_power_analysis_mode -reset
set_power_analysis_mode -method static -analysis_view FUNC_SS_WORST -corner max \
    -create_binary_db true -write_static_currents true -honor_negative_energy true -ignore_control_signals true
set_power_output_dir -reset
set_power_output_dir $D/power
set_default_switching_activity -reset
set_default_switching_activity -input_activity 0.2 -period 10.0
read_activity_file -reset
set_power -reset
report_power -rail_analysis_format VS -outfile $D/power/mcu_chip_top.rpt

## 3. power-grid view (tech only, shared by every pitch)
if {![file exists pgv/techonly.cl]} {
    set_pg_library_mode -celltype techonly -default_area_cap 0.5 \
        -extraction_tech_file $TCH -power_pins {VDD 0.9} -ground_pins VSS
    generate_pg_library -output pgv
}

## 4. rail analysis
set_rail_analysis_mode -method static -power_switch_eco false -accuracy xd \
    -analysis_view FUNC_SS_WORST -power_grid_library pgv/techonly.cl \
    -enable_rlrp_analysis false -extraction_tech_file $TCH -vsrc_search_distance 50 \
    -ignore_shorts true -enable_manufacturing_effects false -report_via_current_direction false
set_pg_nets -net VDD -voltage 0.9 -threshold 0.81 -force
set_pg_nets -net VSS -voltage 0.0 -threshold 0.09 -force
set_rail_analysis_domain -name PD -pwrnets VDD -gndnets VSS

## voltage sources : PAD side end of the Metal3 iowire from each core power PAD
##   (PVDD_L/R, PVSS_L/R ; PAD placement is the same for every pitch)
set f [open $D/VDD.vsrc w]
puts $f "*vsrc_name x y layer_name"
puts $f "VDD_L 240.000 433.510 Metal3"
puts $f "VDD_R 760.000 433.530 Metal3"
close $f
set f [open $D/VSS.vsrc w]
puts $f "*vsrc_name x y layer_name"
puts $f "VSS_L 240.000 567.480 Metal3"
puts $f "VSS_R 760.000 567.480 Metal3"
close $f
set_power_pads -reset
set_power_pads -net VDD -format xy -file $D/VDD.vsrc
set_power_pads -net VSS -format xy -file $D/VSS.vsrc

set_power_data -reset
set_power_data -format current -scale 1 $D/power/static_VDD.ptiavg
set_power_data -format current -scale 1 $D/power/static_VSS.ptiavg
analyze_rail -type domain -results_directory $D/rail PD
puts "IR_RESULT pitch $P done : see $D/rail"
exit
