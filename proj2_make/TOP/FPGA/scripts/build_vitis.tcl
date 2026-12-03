########################################
# build_vitis.tcl : platform + relay app from out/mcu_fpga.xsa (Vitis 2022.2, XSCT)
#   run from the fpga folder (Vitis 2022.2 command prompt) :
#     xsct scripts/build_vitis.tcl
#   out : vitis_ws/relay/Debug/relay.elf
########################################
set ROOT [file normalize [file dirname [info script]]/..]
cd $ROOT
setws vitis_ws
platform create -name mcu_plat -hw out/mcu_fpga.xsa -proc ps7_cortexa9_0 -os standalone
platform generate
app create -name relay -platform mcu_plat -domain standalone_domain -template {Empty Application(C)}
importsources -name relay -path sw/relay.c
app build -name relay
puts "VITIS DONE : [glob -nocomplain vitis_ws/relay/Debug/*.elf]"
