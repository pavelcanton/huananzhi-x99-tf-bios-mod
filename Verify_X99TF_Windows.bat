@echo off
"%SystemRoot%\System32\chcp.com" 65001 <nul >nul
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="

:: Strictly read-only wrapper for Verify_X99TF_Windows.ps1
:: Hardened per-invocation positional & quoted allowlist CLI parser (no cmdcmdline mis-dispatch, no raw arg expansion)
set "HAS_ARGS=0"
set "VER_MODE=PostFlash"
set "VER_JSON=0"
set "ARG_BAD=0"
set "_PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "_BASE_TMP=%TEMP%"
if not defined _BASE_TMP set "_BASE_TMP=%TMP%"
if not defined _BASE_TMP set "_BASE_TMP=%SystemRoot%\Temp"
set "_CAP_FILE="
set "_CAP_OK=0"

:: Fast-path for zero arguments (no temp file needed, safe even under hostile/empty-quote args)
set "_D1=%~d1X"
setlocal EnableDelayedExpansion
if "!_D1!"=="X" (
    endlocal
    goto :vx_check_empty_q
)
endlocal
goto :vx_capture_args

:vx_check_empty_q
set _Q1=%1X
setlocal EnableDelayedExpansion
if "!_Q1!"=="X" (
    endlocal
    set "HAS_ARGS=0"
    set "VER_MODE=PostFlash"
    set "VER_JSON=0"
    set "ARG_BAD=0"
    goto :vx_args_done
)
endlocal
set "HAS_ARGS=1"
set "ARG_BAD=1"
goto :vx_args_done

:vx_capture_args
set "HAS_ARGS=1"
:: Create an exclusive 128-bit CSPRNG temp file with CreateNew (reparse-point safe)
for /f "usebackq delims=" %%F in (`call "%_PS_EXE%" -NoProfile -NonInteractive -InputFormat None -Command "$b=$env:_BASE_TMP; if(-not $b -or -not [IO.Directory]::Exists($b)){exit 2}; if(([IO.File]::GetAttributes($b) -band [IO.FileAttributes]::ReparsePoint) -ne 0){exit 2}; $rng=[Security.Cryptography.RandomNumberGenerator]::Create(); try{ for($i=0;$i -lt 8;$i++){ $buf=New-Object byte[] 16; $rng.GetBytes($buf); $name='x99vx_' + ([BitConverter]::ToString($buf).Replace('-','').ToLowerInvariant()) + '.tmp'; $p=[IO.Path]::Combine($b,$name); try{ $fs=[IO.File]::Open($p,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None); $fs.Close(); Write-Output $p; exit 0 } catch [IO.IOException] {} } exit 2 } finally { $rng.Dispose() }" 2^>nul`) do set "_CAP_FILE=%%F"
if not defined _CAP_FILE (
    set "ARG_BAD=1"
    goto :vx_args_done
)

:: Capture exact per-invocation %1..%4 safely via `for %%# in (1) do rem` (never executes metacharacters or expands raw args)
setlocal EnableExtensions DisableDelayedExpansion
set "PROMPT=:"
> "%_CAP_FILE%" (
    echo on
    for %%# in (1) do rem @1@%1@
    for %%# in (1) do rem @2@%2@
    for %%# in (1) do rem @3@%3@
    for %%# in (1) do rem @4@%4@
    @echo off
)
endlocal

set "_T1=BAD"
set "_T2=BAD"
set "_T3=BAD"
set "_T4=BAD"
set "_RAW="

for /f "usebackq delims=" %%K in ("%_CAP_FILE%") do (
    set "_RAW=%%K"
    call :vx_classify_raw
)
del /f /q "%_CAP_FILE%" >nul 2>&1
set "_CAP_FILE="

:: Reject 4th argument or any unrecognized token
if not "%_T4%"=="EMPTY" (
    set "ARG_BAD=1"
    goto :vx_args_done
)

set "_M_SET="
set "_J_SET=0"
set "_NEED_M=0"
for %%I in (1 2 3) do (
    call :vx_step_token _T%%I
)
if "%_NEED_M%"=="1" set "ARG_BAD=1"
if "%ARG_BAD%"=="0" (
    if defined _M_SET set "VER_MODE=%_M_SET%"
    set "VER_JSON=%_J_SET%"
)
goto :vx_args_done

:vx_classify_raw
:: Classifies `_RAW` (captured `:rem @N@<arg>@ `) directly under DelayedExpansion into safe enum `_T1.._T4`
:: Never performs `%_RAW%` expansion (zero risk of metacharacter injection via `set`)
setlocal EnableDelayedExpansion
set "_S=!_RAW!"
if not defined _S (
    endlocal
    exit /b 0
)
if not "!_S:~0,6!"==":rem @" (
    endlocal
    exit /b 0
)
set "_SLOT=!_S:~6,1!"
if not "!_SLOT!"=="1" if not "!_SLOT!"=="2" if not "!_SLOT!"=="3" if not "!_SLOT!"=="4" (
    endlocal
    exit /b 0
)
if not "!_S:~7,1!"=="@" (
    endlocal
    exit /b 0
)
if "!_S:~-1!"==" " set "_S=!_S:~0,-1!"
set "_OUT=BAD"
if "!_S:~-1!"=="@" (
    set "_V=!_S:~8,-1!"
    if not defined _V (
        set "_OUT=EMPTY"
    ) else if "!_V:'=!"=="!_V!" (
        set "_Q=!_V:"='!"
        if /I "!_Q!"=="-Mode" set "_OUT=MODE_FLAG"
        if /I "!_Q!"=="'-Mode'" set "_OUT=MODE_FLAG"
        if /I "!_Q!"=="-Mode:PreFlash" set "_OUT=MODE_PRE"
        if /I "!_Q!"=="'-Mode:PreFlash'" set "_OUT=MODE_PRE"
        if /I "!_Q!"=="-Mode:'PreFlash'" set "_OUT=MODE_PRE"
        if /I "!_Q!"=="-Mode:PostFlash" set "_OUT=MODE_POST"
        if /I "!_Q!"=="'-Mode:PostFlash'" set "_OUT=MODE_POST"
        if /I "!_Q!"=="-Mode:'PostFlash'" set "_OUT=MODE_POST"
        if /I "!_Q!"=="PreFlash" set "_OUT=PRE"
        if /I "!_Q!"=="'PreFlash'" set "_OUT=PRE"
        if /I "!_Q!"=="PostFlash" set "_OUT=POST"
        if /I "!_Q!"=="'PostFlash'" set "_OUT=POST"
        if /I "!_Q!"=="-Json" set "_OUT=JSON"
        if /I "!_Q!"=="'-Json'" set "_OUT=JSON"
    )
)
for /f "tokens=1,2 delims=:" %%A in ("!_SLOT!:!_OUT!") do (
    endlocal
    set "_T%%A=%%B"
)
exit /b 0

:vx_step_token
if "%ARG_BAD%"=="1" exit /b 0
setlocal EnableDelayedExpansion
set "_TK=!%~1!"
if "!_TK!"=="EMPTY" (
    endlocal
    exit /b 0
)
if "!_TK!"=="BAD" (
    endlocal
    set "ARG_BAD=1"
    exit /b 0
)
if "%_NEED_M%"=="1" (
    if "!_TK!"=="PRE" (
        endlocal
        set "_M_SET=PreFlash"
        set "_NEED_M=0"
        exit /b 0
    )
    if "!_TK!"=="POST" (
        endlocal
        set "_M_SET=PostFlash"
        set "_NEED_M=0"
        exit /b 0
    )
    endlocal
    set "ARG_BAD=1"
    exit /b 0
)
if "!_TK!"=="MODE_FLAG" (
    if defined _M_SET (
        endlocal
        set "ARG_BAD=1"
        exit /b 0
    )
    endlocal
    set "_NEED_M=1"
    exit /b 0
)
if "!_TK!"=="MODE_PRE" (
    if defined _M_SET (
        endlocal
        set "ARG_BAD=1"
        exit /b 0
    )
    endlocal
    set "_M_SET=PreFlash"
    exit /b 0
)
if "!_TK!"=="MODE_POST" (
    if defined _M_SET (
        endlocal
        set "ARG_BAD=1"
        exit /b 0
    )
    endlocal
    set "_M_SET=PostFlash"
    exit /b 0
)
if "!_TK!"=="PRE" (
    if defined _M_SET (
        endlocal
        set "ARG_BAD=1"
        exit /b 0
    )
    endlocal
    set "_M_SET=PreFlash"
    exit /b 0
)
if "!_TK!"=="POST" (
    if defined _M_SET (
        endlocal
        set "ARG_BAD=1"
        exit /b 0
    )
    endlocal
    set "_M_SET=PostFlash"
    exit /b 0
)
if "!_TK!"=="JSON" (
    if "%_J_SET%"=="1" (
        endlocal
        set "ARG_BAD=1"
        exit /b 0
    )
    endlocal
    set "_J_SET=1"
    exit /b 0
)
endlocal
set "ARG_BAD=1"
exit /b 0

:vx_args_done
if defined _CAP_FILE del /f /q "%_CAP_FILE%" >nul 2>&1
if "%ARG_BAD%"=="1" (
    echo [ERROR] Invalid arguments. Usage: Verify_X99TF_Windows.bat [-Mode PreFlash^|PostFlash] [-Json]
    exit /b 1
)

pushd "%~dp0" >nul 2>&1
if not "%errorlevel%"=="0" (
    echo [ERROR] Failed to switch to script directory!
    if "%HAS_ARGS%"=="0" pause
    exit /b 1
)
if "%VER_JSON%"=="1" (
    "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File ".\Verify_X99TF_Windows.ps1" -Mode %VER_MODE% -Json
) else (
    "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File ".\Verify_X99TF_Windows.ps1" -Mode %VER_MODE%
)
set "PS_ERR=%errorlevel%"
popd >nul 2>&1
if "%HAS_ARGS%"=="0" pause
exit /b %PS_ERR%
