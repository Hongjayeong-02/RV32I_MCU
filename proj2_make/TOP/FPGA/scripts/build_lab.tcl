########################################
# build_lab.tcl : board-lab build of the RV32I MCU on CORE-5300 (Vivado 2022.2, batch)
#   same flow as build_fpga.tcl ; mcu_top RTL unchanged, wrapper mcu_fpga_core #(.LAB(1))
#   run from the fpga folder :
#     vivado -mode batch -source scripts/build_lab.tcl -tclargs [key=value ...]
#     (Windows : run_lab_builds.bat , or -tclargs ila | ps | 75 | 100)
#   keys (default) :
#     sys=50          clk_sys MHz (fmax runs : sys=75 , sys=100)
#     prog=d03_lab    firmware ROM (../SIM/PROG/<prog>/rv32_rom.v) ; uartsrc=ps needs prog=d03_labps
#     uartsrc=mmcm    UART clock : mmcm = clk_wiz clk_out2 48 MHz (same MMCM as clk_sys)
#                                  ps   = PS FCLK_CLK1 50 MHz (other oscillator / PLL : truly async CDC)
#     ila=0           1 : ILA on APB / bus-error / trap / IRQ nets (probes printed, out_lab/<tag>.ltx)
#     lab=1           0 : original wrapper behaviour
#   layout : repo (proj2_make/TOP/FPGA, RTL in ../RTL/MCU_V1) or PC copy (C:/fpga : rtl/ , rom/<prog>/)
#   out : vivado_<tag>/ , out_lab/<tag>.xsa .bit (.ltx) , reports_lab/<tag>_*.rpt
#         tag = lab_s<sys>_<uartsrc>[_ila]
########################################
array set A {sys 50 prog d03_lab uartsrc mmcm ila 0 lab 1}
# short words also work (Windows cmd splits arguments at '=') : ila | ps | mmcm | <number> = sys MHz
foreach kv $argv {
        set p [split $kv =]
        if {[llength $p] == 2}            { set A([lindex $p 0]) [lindex $p 1] } \
        elseif {$kv eq "ila"}             { set A(ila) 1 } \
        elseif {$kv in {ps mmcm}}         { set A(uartsrc) $kv } \
        elseif {[string is integer $kv]}  { set A(sys) $kv } \
        else { error "build_lab.tcl : unknown argument $kv" }
}
set SYS_MHZ $A(sys) ; set PROG $A(prog) ; set USRC $A(uartsrc) ; set ILA $A(ila) ; set LAB $A(lab)
if {$USRC eq "ps" && $PROG eq "d03_lab"} { puts "BUILD NOTE : uartsrc=ps -> prog d03_labps (BAUDDIV 26)" ; set PROG d03_labps }
set TAG lab_s${SYS_MHZ}_${USRC}[expr {$ILA ? "_ila" : ""}]
set ROOT [file normalize [file dirname [info script]]/..]
cd $ROOT
file mkdir out_lab reports_lab logs
puts "BUILD $TAG : clk_sys=$SYS_MHZ MHz prog=$PROG uartsrc=$USRC ila=$ILA lab=$LAB"

create_project mcu_$TAG vivado_$TAG -part xc7z010clg400-1 -force

## ---------------- sources ----------------
# RTL / ROM : repo layout (../RTL/MCU_V1 , ../SIM/PROG/<prog>) or the PC copy layout (rtl/ , rom/<prog>/)
proc rglob {dir pat} {
        set r [glob -nocomplain -directory $dir $pat]
        foreach d [glob -nocomplain -type d -directory $dir *] { set r [concat $r [rglob $d $pat]] }
        return $r
}
if {[file isdirectory rtl]} { set RTLDIR rtl } else { set RTLDIR ../RTL/MCU_V1 }
set rtl [rglob $RTLDIR *.v]
set rtl [lsearch -all -inline -not $rtl *mcu_chip_top.v]
set rtl [lsearch -all -inline -not $rtl *rv32_rom.v]
set rtl [lsearch -all -inline -not $rtl *mcu_fpga_core.v]
set rtl [lsearch -all -inline -not $rtl */tb_*]
set vh  [rglob $RTLDIR *.vh]
set ROMV ""
foreach c [list rom/$PROG/rv32_rom.v ../SIM/PROG/$PROG/rv32_rom.v] { if {[file exists $c]} { set ROMV $c ; break } }
if {$ROMV eq ""} { error "ROM for $PROG not found : put it at rom/$PROG/rv32_rom.v" }
puts "BUILD RTL $RTLDIR : [llength $rtl] .v , [llength $vh] .vh ; ROM $ROMV"
add_files -norecurse $rtl
if {[llength $vh]} { add_files -norecurse $vh }
add_files -norecurse $ROMV src/mcu_fpga_core.v
set incs {}
foreach f $vh { lappend incs [file normalize [file dirname $f]] }
set_property include_dirs [lsort -unique [concat [file normalize $RTLDIR] $incs]] [current_fileset]
add_files -fileset constrs_1 -norecurse src/mcu_fpga_lab.xdc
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
if {$USRC eq "ps"} {
        set_property -dict [list CONFIG.PCW_EN_CLK1_PORT {1} CONFIG.PCW_FPGA1_PERIPHERAL_FREQMHZ {50}] [get_bd_cells ps7]
}

# clocks : PL clk 50 MHz (U18) -> clk_sys (SYS_MHZ) , clk_uart 48 MHz
create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 clk_wiz
set_property -dict [list \
        CONFIG.PRIM_IN_FREQ {50.000} CONFIG.USE_RESET {false} \
        CONFIG.CLKOUT1_REQUESTED_OUT_FREQ $SYS_MHZ \
        CONFIG.CLKOUT2_USED {true} CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {48.000}] [get_bd_cells clk_wiz]

# MCU (RTL module reference)
create_bd_cell -type module -reference mcu_fpga_core core
set_property CONFIG.LAB $LAB [get_bd_cells core]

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
if {$USRC eq "ps"} {
        connect_bd_net [get_bd_pins ps7/FCLK_CLK1] [get_bd_pins core/i_clkUart]
} else {
        connect_bd_net [get_bd_pins clk_wiz/clk_out2] [get_bd_pins core/i_clkUart]
}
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
write_bd_tcl -force out_lab/${TAG}_bd.tcl

set bd [get_files design_1.bd]
if {$ILA} {
        # one global synthesis (no OOC IP runs) and no flattening : RTL net names stay findable
        set_property synth_checkpoint_mode None $bd
        set_property STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY none [get_runs synth_1]
}
generate_target all $bd
set wrapper [make_wrapper -files $bd -top]
add_files -norecurse $wrapper
set_property top design_1_wrapper [current_fileset]
update_compile_order -fileset sources_1

## ---------------- synth / impl / bitstream ----------------
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} { error "synth_1 failed" }
if {$ILA} {
        # ---------------- ILA : find the nets in the synthesized design, write a debug XDC ----------------
        open_run synth_1 -name synth_1
        set clk [get_nets -quiet -of_objects [get_pins -hier -filter {NAME =~ */core/i_clkSys}]]
        # net:<pattern> = nets by name ; pin:<pattern> = nets on those hierarchical pins
        # (combinational regs such as r_trap have no net of their own : take the csr input pins)
        # PSLVERR : the UART o_pslverr net could not be connected (Chipscope 16-213) -> bridge output
        #           w_apbErr = PSLVERR of the selected slave, same cycle
        set want {
                psel     net:*/u_mcu/w_psel*
                penable  net:*/u_mcu/w_penable
                pwrite   net:*/u_mcu/w_pwrite
                paddr    net:*/u_mcu/w_paddr*
                apbErr   net:*/u_mcu/w_apbErr
                dErr     net:*/u_mcu/w_dErr
                irqExt   net:*/u_mcu/w_irqExt
                gpioIrq  net:*/u_mcu/w_gpioIrq
                uartIrq  net:*/u_mcu/w_uartIrq
                trap     pin:*/u_mcu/u_core/u_csr/i_trap
                cause    pin:*/u_mcu/u_core/u_csr/i_trapCause*
                tval     pin:*/u_mcu/u_core/u_csr/i_trapTval*
                mcause   net:*/u_mcu/u_core/u_csr/r_mcauseCode*
                gpioOut  net:*/u_mcu/o_gpioOut*
        }
        set dbg [open src/mcu_fpga_ila_$TAG.xdc w]
        puts $dbg "## generated by build_lab.tcl ila=1 : ILA on clk_sys, depth 2048"
        puts $dbg "create_debug_core u_ila_0 ila"
        puts $dbg "set_property C_DATA_DEPTH 2048 \[get_debug_cores u_ila_0\]"
        puts $dbg "set_property C_INPUT_PIPE_STAGES 0 \[get_debug_cores u_ila_0\]"
        puts $dbg "set_property port_width 1 \[get_debug_ports u_ila_0/clk\]"
        puts $dbg "connect_debug_port u_ila_0/clk \[get_nets {[lindex $clk 0]}\]"
        set k 0
        foreach {name spec} $want {
                set kind [lindex [split $spec :] 0]
                set pat  [join [lrange [split $spec :] 1 end] :]
                if {$kind eq "pin"} {
                        set raw [get_nets -quiet -of_objects [get_pins -quiet -hier -filter "NAME =~ \"$pat\""]]
                } else {
                        set raw [get_nets -quiet -hier -filter "NAME =~ \"$pat\""]
                }
                # only nets that are really driven by logic (no constants, no dangling names)
                set nets {}
                foreach n $raw {
                        if {[get_property -quiet TYPE $n] ne "" && [get_property -quiet TYPE $n] ne "SIGNAL"} continue
                        if {[llength [get_pins -quiet -leaf -of_objects $n -filter {DIRECTION == OUT}]] == 0 &&
                            [llength [get_ports -quiet -of_objects $n -filter {DIRECTION == IN}]] == 0} continue
                        lappend nets [get_property NAME $n]
                }
                set nets [lsort -unique -dictionary $nets]
                puts "ILA $name : [llength $nets] nets ($spec , [llength $raw] found)"
                if {[llength $nets] == 0} continue
                if {$k > 0} { puts $dbg "create_debug_port u_ila_0 probe" }
                puts $dbg "set_property port_width [llength $nets] \[get_debug_ports u_ila_0/probe$k\]"
                puts $dbg "connect_debug_port u_ila_0/probe$k \[get_nets {$nets}\]"
                puts $dbg "## probe$k = $name"
                incr k
        }
        close $dbg
        close_design
        if {$k == 0} { error "ILA : no probe nets found (see ILA lines above)" }
        add_files -fileset constrs_1 -norecurse src/mcu_fpga_ila_$TAG.xdc
        set_property used_in_synthesis false [get_files src/mcu_fpga_ila_$TAG.xdc]
        puts "ILA : $k probes -> src/mcu_fpga_ila_$TAG.xdc"
}
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} { error "impl_1 failed" }

open_run impl_1
report_timing_summary -max_paths 10 -file reports_lab/${TAG}_timing_summary.rpt
report_utilization -hierarchical -hierarchical_depth 3 -file reports_lab/${TAG}_utilization_hier.rpt
report_utilization -file reports_lab/${TAG}_utilization.rpt
report_clocks -file reports_lab/${TAG}_clocks.rpt
report_cdc -file reports_lab/${TAG}_cdc.rpt
report_power -file reports_lab/${TAG}_power.rpt
report_drc -file reports_lab/${TAG}_drc.rpt

write_hw_platform -fixed -include_bit -force out_lab/$TAG.xsa
file copy -force [glob vivado_$TAG/mcu_$TAG.runs/impl_1/*.bit] out_lab/$TAG.bit
if {$ILA} { write_debug_probes -force out_lab/$TAG.ltx }

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "BUILD DONE $TAG WNS=$wns WHS=$whs xsa=out_lab/$TAG.xsa"
