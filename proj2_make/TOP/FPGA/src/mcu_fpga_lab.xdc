## mcu_fpga_lab.xdc : mcu_fpga.xdc for the LAB build (scripts/build_lab.tcl)
##   same pins ; CDC clocks taken from the core clock pins so it works for uartsrc=mmcm and =ps
##   M17 = GPIO_OUT[1] stimulus , M18 = GPIO_OUT[0] ISR mark (LAB wrapper)
## CORE-5300 rev 2.1 (XC7Z010-1CLG400C)
## pins from the CORE-5300 PIN card ; port names = design_1_wrapper ports
## IOSTANDARD : LVCMOS33 assumed for the PL user I/O banks

## PL clock 50 MHz (clk_wiz PRIM_IN_FREQ = 50 ; create_clock comes from the clk_wiz IP XDC)
set_property -dict { PACKAGE_PIN U18 IOSTANDARD LVCMOS33 } [get_ports sysclk]

## PL switches SW0..SW3  (SW3 = 1 : MCU RX held idle, PL-only run)
set_property -dict { PACKAGE_PIN W14 IOSTANDARD LVCMOS33 } [get_ports {sw[0]}]
set_property -dict { PACKAGE_PIN Y14 IOSTANDARD LVCMOS33 } [get_ports {sw[1]}]
set_property -dict { PACKAGE_PIN T16 IOSTANDARD LVCMOS33 } [get_ports {sw[2]}]
set_property -dict { PACKAGE_PIN U17 IOSTANDARD LVCMOS33 } [get_ports {sw[3]}]

## PL push buttons : PB0 = MCU reset, PB1 = GPIO_IN[3] (button IRQ)
set_property -dict { PACKAGE_PIN V15 IOSTANDARD LVCMOS33 } [get_ports {btn[0]}]
set_property -dict { PACKAGE_PIN W15 IOSTANDARD LVCMOS33 } [get_ports {btn[1]}]
## btn[2], btn[3] : FND digit 2 / 3 pins used as harmless inputs (not driven by the design)
set_property -dict { PACKAGE_PIN T12 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {btn[2]}]
set_property -dict { PACKAGE_PIN U12 IOSTANDARD LVCMOS33 PULLDOWN true } [get_ports {btn[3]}]

## PL LEDs = GPIO_OUT[3:0]
set_property -dict { PACKAGE_PIN P15 IOSTANDARD LVCMOS33 } [get_ports {led[0]}]
set_property -dict { PACKAGE_PIN P16 IOSTANDARD LVCMOS33 } [get_ports {led[1]}]
set_property -dict { PACKAGE_PIN N20 IOSTANDARD LVCMOS33 } [get_ports {led[2]}]
set_property -dict { PACKAGE_PIN P20 IOSTANDARD LVCMOS33 } [get_ports {led[3]}]

## oscilloscope probes on the CAMERA header (Select SW = CAMERA)
##   FPGA -> camera direction pins : XCLK / RESET / PWDN
set_property -dict { PACKAGE_PIN G15 IOSTANDARD LVCMOS33 } [get_ports je_tx]
set_property -dict { PACKAGE_PIN M17 IOSTANDARD LVCMOS33 } [get_ports je_rx]
set_property -dict { PACKAGE_PIN M18 IOSTANDARD LVCMOS33 } [get_ports je_halt]

## asynchronous inputs / scope and LED outputs : no timing requirement
set_false_path -from [get_ports {sw[*] btn[*]}]
set_false_path -to   [get_ports {led[*] je_tx je_rx je_halt}]

## clk_sys <-> clk_uart CDC : same rule as the ASIC SDC (max_delay, datapath only)
##   clocks found from the MCU clock pins : clk_wiz clk_out2 (uartsrc=mmcm) or PS FCLK_CLK1 (uartsrc=ps)
set CSYS  [get_clocks -of_objects [get_pins -hier -filter {NAME =~ */core/i_clkSys}]]
set CUART [get_clocks -of_objects [get_pins -hier -filter {NAME =~ */core/i_clkUart}]]
set_max_delay -datapath_only -from $CSYS  -to $CUART 10.000
set_max_delay -datapath_only -from $CUART -to $CSYS  10.000
