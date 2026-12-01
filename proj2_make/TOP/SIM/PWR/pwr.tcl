# Genus power with simulation activity (TCF)
#   run from SIM/PWR/<base|cg> :
#     setenv PWR_LIB <std cell SS .lib> ; setenv PWR_NET <netlist> ; setenv PWR_SDC <sdc>
#     genus -files ../pwr.tcl -log pwr
#   act.tcf comes from ../tcf.tcl (zero-delay GLS of the same netlist, firmware p03_uart)
set_db library $::env(PWR_LIB)
read_netlist $::env(PWR_NET)
init_design -top mcu_top
read_sdc $::env(PWR_SDC)
read_tcf -tcf_instance dut act.tcf
report_power > pwr.rpt
exit
