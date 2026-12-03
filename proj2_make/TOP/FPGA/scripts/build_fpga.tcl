########################################
# build_fpga.tcl : RV32I MCU on CORE-5300 rev 2.1 (XC7Z010-1CLG400C, Vivado 2022.2, batch)
#   run from the fpga folder :
#     vivado -mode batch -source scripts/build_fpga.tcl -log logs/build.log -journal logs/build.jou
#   optional : -tclargs 100   (clk_sys MHz, default 50)
#   in  : ../RTL/MCU_V1 (mcu_chip_top.v not used), ../SIM/PROG/d02_fpga/rv32_rom.v,
#         src/mcu_fpga_core.v, src/mcu_fpga.xdc
#   out : vivado/ (project), out/mcu_fpga.xsa (bitstream included), reports/
########################################
set SYS_MHZ 50
if {[llength $argv] > 0} { set SYS_MHZ [lindex $argv 0] }
set ROOT [file normalize [file dirname [info script]]/..]
cd $ROOT
file mkdir out reports logs
puts "BUILD clk_sys = $SYS_MHZ MHz , root = $ROOT"

create_project mcu_fpga vivado -part xc7z010clg400-1 -force
# no board file for CORE-5300 : PS DDR / UART set below by hand

## ---------------- sources ----------------
set rtl [glob ../RTL/MCU_V1/*.v ../RTL/MCU_V1/uart_v4/*.v]
set rtl [lsearch -all -inline -not $rtl *mcu_chip_top.v]
add_files -norecurse $rtl
add_files -norecurse [glob ../RTL/MCU_V1/*.vh]
add_files -norecurse ../SIM/PROG/d02_fpga/rv32_rom.v src/mcu_fpga_core.v
set_property include_dirs [file normalize ../RTL/MCU_V1] [current_fileset]
add_files -fileset constrs_1 -norecurse src/mcu_fpga.xdc
update_compile_order -fileset sources_1

## ---------------- block design ----------------
create_bd_design design_1

# PS (CORE-5300 manual) : UART0 = MIO 14/15 (JTAG/SERIAL USB), UART1 = EMIO (to the MCU), no AXI
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 ps7
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
        -config {make_external "FIXED_IO, DDR" apply_board_preset "0" Master "Disable" Slave "Disable"} [get_bd_cells ps7]
set_property -dict [list \
        CONFIG.PCW_UART0_PERIPHERAL_ENABLE {1} CONFIG.PCW_UART0_UART0_IO {MIO 14 .. 15} \
        CONFIG.PCW_UART1_PERIPHERAL_ENABLE {1} CONFIG.PCW_UART1_UART1_IO {EMIO} \
        CONFIG.PCW_UART_PERIPHERAL_FREQMHZ {100} \
        CONFIG.PCW_UIPARAM_DDR_PARTNO {MT41J128M16 HA-125} CONFIG.PCW_UIPARAM_DDR_BUS_WIDTH {32 Bit} \
        CONFIG.PCW_UIPARAM_DDR_FREQ_MHZ {533.333333} CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {50} \
        CONFIG.PCW_USE_M_AXI_GP0 {0}] [get_bd_cells ps7]

# clocks : PL clk 50 MHz (U18) -> clk_sys (SYS_MHZ) , clk_uart 48 MHz
create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 clk_wiz
set_property -dict [list \
        CONFIG.PRIM_IN_FREQ {50.000} CONFIG.USE_RESET {false} \
        CONFIG.CLKOUT1_REQUESTED_OUT_FREQ $SYS_MHZ \
        CONFIG.CLKOUT2_USED {true} CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {48.000}] [get_bd_cells clk_wiz]

# MCU (RTL module reference)
create_bd_cell -type module -reference mcu_fpga_core core

# external ports
create_bd_port -dir I -type clk -freq_hz 50000000 sysclk
create_bd_port -dir I -from 3 -to 0 btn
create_bd_port -dir I -from 3 -to 0 sw
create_bd_port -dir O -from 3 -to 0 led
create_bd_port -dir O je_tx
create_bd_port -dir O je_rx
create_bd_port -dir O je_halt

connect_bd_net [get_bd_ports sysclk]          [get_bd_pins clk_wiz/clk_in1]
connect_bd_net [get_bd_pins clk_wiz/clk_out1] [get_bd_pins core/i_clkSys]
connect_bd_net [get_bd_pins clk_wiz/clk_out2] [get_bd_pins core/i_clkUart]
connect_bd_net [get_bd_pins clk_wiz/locked]   [get_bd_pins core/i_locked]
connect_bd_net [get_bd_ports btn]             [get_bd_pins core/i_btn]
connect_bd_net [get_bd_ports sw]              [get_bd_pins core/i_sw]
connect_bd_net [get_bd_pins core/o_led]       [get_bd_ports led]
connect_bd_net [get_bd_pins core/o_jeTx]      [get_bd_ports je_tx]
connect_bd_net [get_bd_pins core/o_jeRx]      [get_bd_ports je_rx]
connect_bd_net [get_bd_pins core/o_jeHalt]    [get_bd_ports je_halt]

# PS UART1 (EMIO) <-> MCU UART : pins inside the UART_1 interface
set p_tx [get_bd_pins -quiet ps7/UART1_TX]
set p_rx [get_bd_pins -quiet ps7/UART1_RX]
puts "BUILD PS UART1 pins : tx=$p_tx rx=$p_rx"
if {$p_tx eq "" || $p_rx eq ""} {
        puts "BUILD ERROR : ps7 UART1_TX / UART1_RX pin not found. pins of ps7 :"
        foreach p [get_bd_pins ps7/*] { puts "  $p" }
        foreach p [get_bd_intf_pins ps7/*] { puts "  (intf) $p" }
        error "UART1 EMIO pin name"
}
connect_bd_net $p_tx [get_bd_pins core/i_uartRx]
connect_bd_net [get_bd_pins core/o_uartTx] $p_rx

regenerate_bd_layout
validate_bd_design
save_bd_design
write_bd_tcl -force out/design_1_bd.tcl

set bd [get_files design_1.bd]
generate_target all $bd
set wrapper [make_wrapper -files $bd -top]
add_files -norecurse $wrapper
set_property top design_1_wrapper [current_fileset]
update_compile_order -fileset sources_1

## ---------------- synth / impl / bitstream ----------------
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} { error "synth_1 failed" }
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} { error "impl_1 failed" }

open_run impl_1
report_timing_summary -max_paths 10 -file reports/timing_summary.rpt
report_utilization -hierarchical -hierarchical_depth 3 -file reports/utilization_hier.rpt
report_utilization -file reports/utilization.rpt
report_clocks -file reports/clocks.rpt
report_cdc -file reports/cdc.rpt
report_power -file reports/power.rpt
report_drc -file reports/drc.rpt

write_hw_platform -fixed -include_bit -force out/mcu_fpga.xsa
file copy -force [glob vivado/mcu_fpga.runs/impl_1/*.bit] out/mcu_fpga.bit

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "BUILD DONE clk_sys=$SYS_MHZ MHz WNS=$wns WHS=$whs xsa=out/mcu_fpga.xsa"
