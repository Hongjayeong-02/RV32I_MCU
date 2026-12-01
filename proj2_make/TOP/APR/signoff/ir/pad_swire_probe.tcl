########################################
# pad_swire_probe.tcl : list special wires where the core power PADs meet the core
#   run from APR/work_ir :
#     innovus -no_gui -files ../ir/pad_swire_probe.tcl -log ../log/pad_swire_probe
#   output : pad_swires.txt  (net shape layer box)
#   PAD boxes (v2p03) : PVDD_L/R y 429-489 , PVSS_L/R y 512-572 , PAD inner edge x = 240 / 760
########################################
restoreDesign ../work_chip_v2p03/ChipFinish.dat mcu_chip_top

set fo [open pad_swires.txt w]
foreach a {{230 420 250 580} {750 420 770 580}} {
    puts $fo "## area $a"
    foreach w [dbQuery -area $a -objType sWire] {
        set n [dbGet $w.net.name]
        if {$n eq "VDD" || $n eq "VSS"} {
            puts $fo "$n [dbGet $w.shape] [dbGet $w.layer.name] [dbGet $w.box]"
        }
    }
}
close $fo
puts "PROBE_DONE : pad_swires.txt"
exit
