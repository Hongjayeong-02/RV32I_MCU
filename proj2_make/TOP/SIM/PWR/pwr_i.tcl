set_db library /GPDK045/digital/gsclib045_all_v4.4/gsclib045/timing/slow_vdd1v0_basicCells.lib
read_netlist $::env(PWR_NET)
init_design -top mcu_top
read_sdc $::env(PWR_SDC)
read_tcf -tcf_instance dut act.tcf
report_power > pwr.rpt
