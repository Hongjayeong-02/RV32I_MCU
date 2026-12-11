@echo off
REM run_lab_builds.bat : 4 board-lab builds in a row (Vivado 2022.2 batch), run from this FPGA folder
REM   usage : double-click, or in cmd : run_lab_builds.bat [path to vivado.bat]
set VIV=%1
if "%VIV%"=="" set VIV=C:\Xilinx\Vivado\2022.2\bin\vivado.bat
cd /d %~dp0
if not exist logs mkdir logs
echo ==== 1/4 ila (lab_s50_mmcm_ila) ====
call "%VIV%" -mode batch -nojournal -source scripts/build_lab.tcl -log logs/lab_ila.log -tclargs ila
echo ==== 2/4 ps (lab_s50_ps) ====
call "%VIV%" -mode batch -nojournal -source scripts/build_lab.tcl -log logs/lab_ps.log -tclargs ps
echo ==== 3/4 75 MHz ====
call "%VIV%" -mode batch -nojournal -source scripts/build_lab.tcl -log logs/lab_75.log -tclargs 75
echo ==== 4/4 100 MHz ====
call "%VIV%" -mode batch -nojournal -source scripts/build_lab.tcl -log logs/lab_100.log -tclargs 100
echo.
echo ==== summary ====
findstr /c:"BUILD DONE" /c:"ILA " /c:"ERROR" logs\lab_ila.log logs\lab_ps.log logs\lab_75.log logs\lab_100.log
pause
