@echo off
setlocal
set IV=C:\iverilog\bin\iverilog.exe
set VVP=C:\iverilog\bin\vvp.exe

echo ==================================================
echo   VecX Orbital Node - Full RTL Verification [6/6]
echo ==================================================

echo.
echo [1/6] sel_watchdog.sv (4-bit auto-sized timer)...
"%IV%" -g2012 -o sel_watchdog.vvp sel_watchdog.sv tb_sel_watchdog.sv || goto :fail
"%VVP%" sel_watchdog.vvp || goto :fail

echo.
echo [2/6] secded_13_8.sv (exhaustive 1-bit / 2-bit)...
"%IV%" -g2012 -o secded_13_8.vvp secded_13_8.sv tb_secded_13_8.sv || goto :fail
"%VVP%" secded_13_8.vvp || goto :fail

echo.
echo [3/6] vecx_slice_top.sv (slice integration)...
"%IV%" -g2012 -o vecx_slice_top.vvp secded_13_8.sv sel_watchdog.sv vecx_slice_top.sv tb_vecx_slice_top.sv || goto :fail
"%VVP%" vecx_slice_top.vvp || goto :fail

echo.
echo [4/6] dram_scrubber.sv (single-port SRAM alignment)...
"%IV%" -g2012 -o dram_scrubber.vvp secded_13_8.sv dram_scrubber.sv tb_dram_scrubber_check.sv || goto :fail
"%VVP%" dram_scrubber.vvp || goto :fail

echo.
echo [5/6] thermal_throttle_ctrl.sv (JEDEC hysteresis)...
"%IV%" -g2012 -o thermal_throttle_ctrl.vvp thermal_throttle_ctrl.sv tb_thermal_throttle_ctrl.sv || goto :fail
"%VVP%" thermal_throttle_ctrl.vvp || goto :fail

echo.
echo [6/6] vecx_node_top.sv (full-chip integration)...
"%IV%" -g2012 -o vecx_node_top.vvp secded_13_8.sv sel_watchdog.sv vecx_slice_top.sv dram_scrubber.sv thermal_throttle_ctrl.sv vecx_node_top.sv tb_vecx_node_top.sv || goto :fail
"%VVP%" vecx_node_top.vvp || goto :fail

echo.
echo ==================================================
echo   ALL 6/6 VECX RTL TEST SUITES PASSED
echo ==================================================
pause
exit /b 0

:fail
echo.
echo ERROR: Simulation failed. Check output above.
pause
exit /b 1