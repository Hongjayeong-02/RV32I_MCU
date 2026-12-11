@echo off
REM run_lab_ila.bat : rebuild only the ILA bitstream (lab_s50_mmcm_ila)
set VIV=%1
if "%VIV%"=="" set VIV=C:\Xilinx\Vivado\2022.2\bin\vivado.bat
cd /d %~dp0
if not exist logs mkdir logs
call "%VIV%" -mode batch -nojournal -source scripts/build_lab.tcl -log logs/lab_ila.log -tclargs ila
echo.
echo ==== summary ====
findstr /c:"BUILD DONE" /c:"ILA " /c:"ERROR:" logs\lab_ila.log
pause
