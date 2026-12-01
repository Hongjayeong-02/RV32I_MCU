set_db library $::env(PWR_LIB)
read_netlist $::env(PWR_NET)
init_design -top mcu_top
read_sdc $::env(PWR_SDC)
read_tcf -tcf_instance dut act.tcf
report_power > pwr.rpt
