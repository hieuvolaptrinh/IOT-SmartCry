@echo off
echo ========================================
echo SmartCry BLE - Fix and Build
echo ========================================
echo.

cd /d %~dp0

echo Checking ESP-IDF environment...
where idf.py >nul 2>&1
if %errorlevel% neq 0 (
    echo ERROR: ESP-IDF not found!
    echo.
    echo Please run this from ESP-IDF Command Prompt:
    echo 1. Open "ESP-IDF 5.5 CMD" from Start Menu
    echo 2. Navigate to: cd /d d:\IT\IOT-SmartCry\SmartCry-ESP32
    echo 3. Run: idf.py fullclean
    echo 4. Run: idf.py menuconfig
    echo    - Go to: Component config - Bluetooth
    echo    - Press Y to enable Bluetooth
    echo    - Press S to save, then Q to quit
    echo 5. Run: idf.py build
    echo.
    pause
    exit /b 1
)

echo.
echo [1/4] Cleaning...
call idf.py fullclean

echo.
echo [2/4] Setting menuconfig to enable Bluetooth...
echo Please do:
echo   Component config - Bluetooth - [*] Bluetooth
echo   Press S to save, Q to quit
echo.
pause
call idf.py menuconfig

echo.
echo [3/4] Building...
call idf.py build

echo.
echo [4/4] Done!
echo.
echo To flash: idf.py -p COMX flash monitor
echo.
pause
