param(
    [string]$IdfPath = "$PSScriptRoot/../.venv/esp-idf",
    [string]$IdfToolsPath = "$PSScriptRoot/../.venv/idf-tools",
    [string]$BuildDirectory = 'build-recall'
)
$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path "$PSScriptRoot/../SmartCry-ESP32").Path
$env:IDF_PATH = (Resolve-Path -LiteralPath $IdfPath).Path
$env:IDF_TOOLS_PATH = (Resolve-Path -LiteralPath $IdfToolsPath).Path
$pythonEnvironment = Join-Path $env:IDF_TOOLS_PATH 'python_env/idf5.5_py3.12_env'
$python = Join-Path $pythonEnvironment 'Scripts/python.exe'
if (-not (Test-Path -LiteralPath $python)) { throw 'Install the ESP-IDF 5.5 Python environment first.' }
$env:IDF_PYTHON_ENV_PATH = $pythonEnvironment
$toolDirectories = @(
    (Join-Path $pythonEnvironment 'Scripts'),
    (Join-Path $env:IDF_TOOLS_PATH 'tools/xtensa-esp-elf/esp-14.2.0_20260121/xtensa-esp-elf/bin'),
    (Join-Path $env:IDF_TOOLS_PATH 'tools/esp32ulp-elf/2.38_20240113/esp32ulp-elf/bin'),
    (Join-Path $env:IDF_TOOLS_PATH 'tools/cmake/3.30.2/bin'),
    (Join-Path $env:IDF_TOOLS_PATH 'tools/ninja/1.12.1')
)
$env:PATH = ($toolDirectories -join ';') + ';' + $env:PATH
$env:PYTHONPATH = ''
$env:PYTHONUNBUFFERED = '1'
$env:IDF_TARGET = 'esp32s3'
# Keep Python/Keras/tool temporary files within the workspace on restricted hosts.
$buildTemp = Join-Path $projectRoot $BuildDirectory
New-Item -ItemType Directory -Path $buildTemp -Force | Out-Null
$env:TEMP = $buildTemp
$env:TMP = $buildTemp
Push-Location -LiteralPath $projectRoot
try {
    & $python (Join-Path $env:IDF_PATH 'tools/idf.py') -B $BuildDirectory -D IDF_TARGET=esp32s3 build
    if ($LASTEXITCODE -ne 0) { throw "ESP-IDF build failed with exit code $LASTEXITCODE" }
    $appBinary = Get-Item -LiteralPath (Join-Path $buildTemp 'SmartCry-ESP32.bin')
    $versionCmake = Get-Content -LiteralPath (Join-Path $env:IDF_PATH 'tools/cmake/version.cmake') -Raw
    $versionParts = foreach ($part in @('MAJOR', 'MINOR', 'PATCH')) {
        $match = [regex]::Match($versionCmake, "set\(IDF_VERSION_$part\s+(\d+)\)")
        if (-not $match.Success) { throw "Cannot read ESP-IDF version part $part" }
        $match.Groups[1].Value
    }
    $idfVersion = $versionParts -join '.'
    $integration = Get-Content -LiteralPath (Join-Path $projectRoot 'main/cry_integration.json') -Raw | ConvertFrom-Json
    $validation = [ordered]@{
        target = 'esp32s3'
        idf_version = $idfVersion
        build_success = $true
        app_bytes = $appBinary.Length
        app_sha256 = (Get-FileHash -LiteralPath $appBinary.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        model_sha256 = (Get-FileHash -LiteralPath (Join-Path $projectRoot 'main/smartcry_model.tflite') -Algorithm SHA256).Hash.ToLowerInvariant()
        build_directory = $BuildDirectory
        source_run = $integration.source_run
        psram_enabled = [bool](Select-String -LiteralPath (Join-Path $projectRoot 'sdkconfig') -Pattern '^CONFIG_SPIRAM=y$' -Quiet)
        hardware_validated = $false
        flashed = $false
    }
    $validation | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $projectRoot 'build_validation.json') -Encoding utf8
} finally { Pop-Location }
