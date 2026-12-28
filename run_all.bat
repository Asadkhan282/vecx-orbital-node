@echo off
set IV=C:\iverilog\bin\iverilog.exe
set VVP=C:\iverilog\bin\vvp.exe

echo === [1/5] SEL Watchdog ===
%IV% -g2012 -o sel_sim sel_watchdog.sv tb_sel_watchdog.sv && %VVP% sel_sim || goto :fail

echo === [2/5] SECDED(13,8) ECC ===
%IV% -g2012 -o ecc_sim secded_13_8.sv tb_secded_13_8.sv && %VVP% ecc_sim || goto :fail

echo === [3/5] Slice Top Integration ===
%IV% -g2012 -o slice_sim sel_watchdog.sv secded_13_8.sv vecx_slice_top.sv tb_vecx_slice_top.sv && %VVP% slice_sim || goto :fail

echo === [4/5] Autonomous DRAM Scrubber ===
%IV% -g2012 -o scrub_sim secded_13_8.sv dram_scrubber.sv tb_dram_scrubber.sv && %VVP% scrub_sim || goto :fail

echo === [5/5] Thermal Throttle Controller ===
%IV% -g2012 -o therm_sim thermal_throttle_ctrl.sv tb_thermal_throttle_ctrl.sv && %VVP% therm_sim || goto :fail

echo.
echo ALL 5 VECX RTL TESTBENCHES PASSED.
pause
goto :eof

:fail
echo.
echo REGRESSION FAILED.
pause