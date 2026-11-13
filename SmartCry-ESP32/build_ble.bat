@echo off
echo ========================================
echo SmartCry BLE Only - Build Script
echo ========================================
echo.

cd /d %~dp0

echo [1/4] Cleaning old build...
call idf.py fullclean

echo.
echo [2/4] Reconfiguring with BLE...
call idf.py reconfigure

echo.
echo [3/4] Building project...
call idf.py build

echo.
echo [4/4] Build complete!
echo.
echo ========================================
echo To flash: idf.py -p COMX flash monitor
echo ========================================
pause
