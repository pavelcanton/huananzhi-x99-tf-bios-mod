@echo off
"%SystemRoot%\System32\chcp.com" 65001 <nul >nul
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="

rem ============================================================================
rem Hardened per-invocation CLI argument parser (SEC-033 / UX-004):
rem - NEVER parses arguments from !cmdcmdline! (eliminates first-match mis-dispatch).
rem - Uses !cmdcmdline! ONLY to detect one-shot top-level `cmd /c` (for `exit 1` vs `exit /b 1`).
rem - NEVER expands untrusted %1/%2/%3/%* into executable command lines.
rem - Layer A: echo-on `for %%a in (4) do rem [n:%n]` into CSPRNG temp dir (zero RCE).
rem - Layer B (/q fallback): verbatim `\\?\` SearchPathW + post-verified exact raw check.
rem ============================================================================
set "HAS_ARGS=0"
set "REBAR_ACTION="
set "ARG_BAD=0"
set "IN_ONE_SHOT=0"
set "_F0=%~f0"
set "_SF0=%~sf0"
set "_NX0=%~nx0"
set "_SNX0=%~snx0"
set "_N0=%~n0"
set "cmdcmdline="
call :detect_oneshot

set "_D1=%~d1X"
set "_D2=%~d2X"
set "_D3=%~d3X"
setlocal EnableDelayedExpansion
if "!_D1!"=="X" (
    endlocal
    goto :pos_check_empty1
)
endlocal
goto :pos_has_arg1

:pos_check_empty1
set _Q1=%1X
setlocal EnableDelayedExpansion
if "!_Q1!"=="X" if "!_D2!"=="X" if "!_D3!"=="X" (
    endlocal & set "HAS_ARGS=0" & set "REBAR_ACTION=" & set "ARG_BAD=0"
    goto :args_checked
)
endlocal
goto :pos_bad

:pos_has_arg1
setlocal EnableDelayedExpansion
if not "!_D3!"=="X" (
    endlocal
    goto :pos_bad
)
endlocal
set _Q3=%3X
setlocal EnableDelayedExpansion
if not "!_Q3!"=="X" (
    endlocal
    goto :pos_bad
)
endlocal

set "_HAS2=1"
setlocal EnableDelayedExpansion
if "!_D2!"=="X" (
    endlocal
    goto :pos_check_empty2
)
endlocal
goto :pos_validate

:pos_check_empty2
set _Q2=%2X
setlocal EnableDelayedExpansion
if "!_Q2!"=="X" (
    endlocal & set "_HAS2=0"
    goto :pos_validate
)
endlocal
goto :pos_bad

:pos_validate
set "_SDIR="
for /f "usebackq delims=" %%D in (`call "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -InputFormat None -Command "try { $b=New-Object byte[] 16; $rng=[Security.Cryptography.RandomNumberGenerator]::Create(); try { $rng.GetBytes($b) } finally { $rng.Dispose() }; $hex=([BitConverter]::ToString($b).Replace('-','').ToLowerInvariant()); $d=[IO.Path]::Combine([IO.Path]::GetTempPath(),'x99rebar_' + $hex); if([IO.Directory]::Exists($d) -or [IO.File]::Exists($d)){throw 'exists'}; [void][IO.Directory]::CreateDirectory($d); if(([IO.File]::GetAttributes($d) -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'reparse'}; foreach($n in @('-Action','Enable','Disable','Status','Check')){ $fs=[IO.File]::Open([IO.Path]::Combine($d,$n),[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None); $fs.Dispose() }; try { $af=[IO.Path]::Combine($d,'-Action'); foreach($a in @('Enable','Disable','Status','Check')){ Set-Content -LiteralPath $af -Stream $a -Value '' -NoNewline -ErrorAction Stop } } catch {}; $d } catch {}" 2^>nul`) do set "_SDIR=%%D"
if not defined _SDIR goto :pos_bad

rem Layer A: exact raw positional capture via non-parenthesized `for ... do rem [n:%n]`
set "prompt=X"
(
    @echo on
    for %%a in (4) do rem [P]
    for %%a in (4) do rem [1:%1]
    for %%a in (4) do rem [2:%2]
    for %%a in (4) do rem [3:%3]
) >"%_SDIR%\a.txt"
@echo off
set "_L1="
set "_L2="
set "_L3="
set "_L4="
set "_L5="
for /f "usebackq delims=" %%L in ("%_SDIR%\a.txt") do (
    if not defined _L1 (
        set "_L1=%%L"
    ) else if not defined _L2 (
        set "_L2=%%L"
    ) else if not defined _L3 (
        set "_L3=%%L"
    ) else if not defined _L4 (
        set "_L4=%%L"
    ) else (
        set "_L5=EXTRA"
    )
)

setlocal EnableDelayedExpansion
if "!_L1!"=="Xrem [P] " goto :layer_a_check
if "!_L1!"=="Xrem [P]" goto :layer_a_check
endlocal
goto :layer_b_searchpath

:layer_a_check
set "_ACT="
if defined _L5 goto :layer_a_fail
if not "!_L4!"=="Xrem [3:] " if not "!_L4!"=="Xrem [3:]" goto :layer_a_fail
if not "!_L2:?=$!"=="!_L2!" goto :layer_a_fail
if not "!_L3:?=$!"=="!_L3!" goto :layer_a_fail
set "_T1=!_L2:"=?!"
set "_T2=!_L3:"=?!"
if "!_T1:~-1!"==" " set "_T1=!_T1:~0,-1!"
if "!_T2:~-1!"==" " set "_T2=!_T2:~0,-1!"
if "!_T2!"=="Xrem [2:]" (
    for %%P in (Enable:Enable Disable:Disable Status:Status Check:Status) do (
        for /f "tokens=1,2 delims=:" %%A in ("%%P") do (
            if /I "!_T1!"=="Xrem [1:%%A]" set "_ACT=%%B"
            if /I "!_T1!"=="Xrem [1:?%%A?]" set "_ACT=%%B"
            if /I "!_T1!"=="Xrem [1:-Action:%%A]" set "_ACT=%%B"
            if /I "!_T1!"=="Xrem [1:?-Action:%%A?]" set "_ACT=%%B"
            if /I "!_T1!"=="Xrem [1:-Action:?%%A?]" set "_ACT=%%B"
        )
    )
) else (
    set "_IS_FLAG=0"
    if /I "!_T1!"=="Xrem [1:-Action]" set "_IS_FLAG=1"
    if /I "!_T1!"=="Xrem [1:?-Action?]" set "_IS_FLAG=1"
    if "!_IS_FLAG!"=="1" (
        for %%P in (Enable:Enable Disable:Disable Status:Status Check:Status) do (
            for /f "tokens=1,2 delims=:" %%A in ("%%P") do (
                if /I "!_T2!"=="Xrem [2:%%A]" set "_ACT=%%B"
                if /I "!_T2!"=="Xrem [2:?%%A?]" set "_ACT=%%B"
            )
        )
    )
)
if defined _ACT (
    for %%V in ("!_ACT!") do endlocal & rd /s /q "%_SDIR%" >nul 2>&1 & set "HAS_ARGS=1" & set "REBAR_ACTION=%%~V" & set "ARG_BAD=0"
    goto :args_checked
)
:layer_a_fail
endlocal
rd /s /q "%_SDIR%" >nul 2>&1
goto :pos_bad

:layer_b_searchpath
rem Layer B (cmd.exe /q fallback): verbatim `\\?\` SearchPathW blocks `..`, trailing `.`, and ADS spoofing.
set "_VS=\\?\%_SDIR%"
set "_M1=%~$_VS:1"
set "_M2=%~$_VS:2"
rd /s /q "%_SDIR%" >nul 2>&1

setlocal EnableDelayedExpansion
set "_CAND_TOK1="
set "_CAND_ACT="
if "!_HAS2!"=="0" (
    for %%P in (Enable:Enable Disable:Disable Status:Status Check:Status -Action/Enable:Enable -Action/Disable:Disable -Action/Status:Status -Action/Check:Status) do (
        for /f "tokens=1,2 delims=:" %%A in ("%%P") do (
            set "_TOK=%%A"
            set "_TOK=!_TOK:/=:!"
            if /I "!_M1!"=="!_VS!\!_TOK!" (
                set "_CAND_TOK1=!_TOK!"
                set "_CAND_ACT=%%B"
            )
        )
    )
    if not defined _CAND_ACT (
        endlocal
        goto :pos_bad
    )
    for /f "tokens=1,2 delims=|" %%U in ("!_CAND_TOK1!|!_CAND_ACT!") do endlocal & set "_EXP1=%%U" & set "_EXP_ACT=%%V"
    rem Safe: verbatim `\\?\` SearchPathW already proved %1 has zero metachars/slashes/dots/extra-ADS
    set _R1=%1X
    setlocal EnableDelayedExpansion
    if not "!_R1:?=$!"=="!_R1!" (
        endlocal
        goto :pos_bad
    )
    set "_R1Q=!_R1:"=?!"
    set "_OK1=0"
    if /I "!_R1Q!"=="!_EXP1!X" set "_OK1=1"
    if /I "!_R1Q!"=="?!_EXP1!?X" set "_OK1=1"
    if "!_OK1!"=="1" (
        for %%V in ("!_EXP_ACT!") do endlocal & set "HAS_ARGS=1" & set "REBAR_ACTION=%%~V" & set "ARG_BAD=0"
        goto :args_checked
    )
    endlocal
    goto :pos_bad
)
if /I not "!_M1!"=="!_VS!\-Action" (
    endlocal
    goto :pos_bad
)
set "_CAND_TOK2="
for %%P in (Enable:Enable Disable:Disable Status:Status Check:Status) do (
    for /f "tokens=1,2 delims=:" %%A in ("%%P") do (
        if /I "!_M2!"=="!_VS!\%%A" (
            set "_CAND_TOK2=%%A"
            set "_CAND_ACT=%%B"
        )
    )
)
if not defined _CAND_ACT (
    endlocal
    goto :pos_bad
)
for /f "tokens=1,2 delims=|" %%U in ("!_CAND_TOK2!|!_CAND_ACT!") do endlocal & set "_EXP2=%%U" & set "_EXP_ACT=%%V"
set _R1=%1X
set _R2=%2X
setlocal EnableDelayedExpansion
if not "!_R1:?=$!"=="!_R1!" (
    endlocal
    goto :pos_bad
)
if not "!_R2:?=$!"=="!_R2!" (
    endlocal
    goto :pos_bad
)
set "_R1Q=!_R1:"=?!"
set "_R2Q=!_R2:"=?!"
set "_OK1=0"
set "_OK2=0"
if /I "!_R1Q!"=="-ActionX" set "_OK1=1"
if /I "!_R1Q!"=="?-Action?X" set "_OK1=1"
if /I "!_R2Q!"=="!_EXP2!X" set "_OK2=1"
if /I "!_R2Q!"=="?!_EXP2!?X" set "_OK2=1"
if "!_OK1!"=="1" if "!_OK2!"=="1" (
    for %%V in ("!_EXP_ACT!") do endlocal & set "HAS_ARGS=1" & set "REBAR_ACTION=%%~V" & set "ARG_BAD=0"
    goto :args_checked
)
endlocal

:pos_bad
set "HAS_ARGS=1"
set "REBAR_ACTION="
set "ARG_BAD=1"

:args_checked
if "%ARG_BAD%"=="1" (
    echo [ERROR] Недопустимые аргументы командной строки!
    echo         Invalid command-line arguments. Usage: Enable_ReBAR_Windows.bat [-Action Enable^|Disable^|Status^|Check]
    if "%IN_ONE_SHOT%"=="1" exit 1
    exit /b 1
)

pushd "%~dp0" >nul 2>&1
set "DIR_ERR=%errorlevel%"
if not "%DIR_ERR%"=="0" (
    echo [ERROR] Не удалось перейти в каталог скрипта!
    echo         Failed to switch to script directory!
    if "%HAS_ARGS%"=="0" pause
    exit /b 1
)

"%SystemRoot%\System32\fltmc.exe" >nul 2>&1
set "ADM_ERR=%errorlevel%"
if not "%ADM_ERR%"=="0" (
    echo [ERROR] Запустите Enable_ReBAR_Windows.bat от имени Администратора!
    echo         Run Enable_ReBAR_Windows.bat as Administrator!
    popd >nul 2>&1
    if "%HAS_ARGS%"=="0" pause
    exit /b 1
)

if defined REBAR_ACTION (
    "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File ".\Enable_ReBAR_Windows.ps1" -Action %REBAR_ACTION%
) else (
    "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File ".\Enable_ReBAR_Windows.ps1"
)
set "PS_ERR=%errorlevel%"
if not "%PS_ERR%"=="0" (
    echo [ERROR] Enable_ReBAR_Windows.ps1 завершился с ошибкой %PS_ERR%.
)
popd >nul 2>&1
if "%HAS_ARGS%"=="0" pause
exit /b %PS_ERR%

rem ============================================================================
rem Helper: detect top-level one-shot `cmd /c` targeting THIS script (exit 1 vs exit /b 1)
rem NEVER extracts or dispatches CLI arguments from !cmdcmdline!.
rem ============================================================================
:detect_oneshot
setlocal EnableDelayedExpansion
set "_CL=!cmdcmdline!"
if not defined _CL (
    endlocal
    exit /b 0
)
set "_M=!_CL:?=$!"
set "_M=!_M:"=?!"
:dos_tr1
if defined _M if "!_M:~0,1!"==" " (
    set "_M=!_M:~1!"
    goto :dos_tr1
)
if not defined _M (
    endlocal
    exit /b 0
)
if "!_M:~0,1!"=="?" (
    set "_M=!_M:~1!"
    if "!_M:?=!"=="!_M!" (
        endlocal
        exit /b 0
    )
    set "_M=!_M:*?=!"
) else (
    if "!_M: =!"=="!_M!" (
        endlocal
        exit /b 0
    )
    set "_M=!_M:* =!"
)
set "_CMD="
:dos_sw
if not defined _M (
    endlocal
    exit /b 0
)
if "!_M:~0,1!"==" " (
    set "_M=!_M:~1!"
    goto :dos_sw
)
if not "!_M:~0,1!"=="/" (
    endlocal
    exit /b 0
)
if /I "!_M:~0,2!"=="/c" (
    set "_CMD=!_M:~2!"
    goto :dos_cmd
)
if /I "!_M:~0,2!"=="/r" (
    set "_CMD=!_M:~2!"
    goto :dos_cmd
)
if /I "!_M:~0,2!"=="/k" (
    endlocal
    exit /b 0
)
if /I "!_M:~0,3!"=="/e:" goto :dos_col
if /I "!_M:~0,3!"=="/f:" goto :dos_col
if /I "!_M:~0,3!"=="/v:" goto :dos_col
if /I "!_M:~0,3!"=="/t:" goto :dos_col
set "_M=!_M:~2!"
goto :dos_sw

:dos_col
set "_M=!_M:~3!"
:dos_col_v
if not defined _M goto :dos_sw
if "!_M:~0,1!"==" " goto :dos_sw
if "!_M:~0,1!"=="/" goto :dos_sw
set "_M=!_M:~1!"
goto :dos_col_v

:dos_cmd
if not defined _CMD (
    endlocal
    exit /b 0
)
if "!_CMD:~0,1!"==" " (
    set "_CMD=!_CMD:~1!"
    goto :dos_cmd
)
if "!_CMD:~0,1!"=="?" set "_CMD=!_CMD:~1!"
:dos_cmd2
if defined _CMD if "!_CMD:~0,1!"==" " (
    set "_CMD=!_CMD:~1!"
    goto :dos_cmd2
)
if not defined _CMD (
    endlocal
    exit /b 0
)
set "_TOK="
if "!_CMD:~0,1!"=="?" (
    set "_T=!_CMD:~1!"
    if not "!_T:?=!"=="!_T!" (
        set "_R=!_T:*?=!"
        call :dos_strlen _T _TL
        call :dos_strlen _R _RL
        set /a "_CLEN=_TL - _RL - 1"
        if !_CLEN! GTR 0 for %%L in (!_CLEN!) do set "_TOK=!_T:~0,%%L!"
    ) else (
        set "_TOK=!_T!"
    )
) else (
    call :dos_tok0 _CMD _TOK
)
if not defined _TOK (
    endlocal
    exit /b 0
)
set "_C=!_TOK:/=\!"
:dos_norm
set "_P=!_C!"
set "_C=!_C:\\=\!"
set "_C=!_C:\.\=\!"
if not "!_C!"=="!_P!" goto :dos_norm
set "_IS_SELF=0"
if /I "!_C!"=="!_F0!" set "_IS_SELF=1"
if /I "!_C!"=="!_SF0!" set "_IS_SELF=1"
if /I "!_C!.bat"=="!_F0!" set "_IS_SELF=1"
if /I "!_C!.bat"=="!_SF0!" set "_IS_SELF=1"
if /I "!_C!"=="!_NX0!" set "_IS_SELF=1"
if /I "!_C!"=="!_SNX0!" set "_IS_SELF=1"
if /I "!_C!"=="!_N0!" set "_IS_SELF=1"
if /I "!_C!"==".\!_NX0!" set "_IS_SELF=1"
if /I "!_C!"==".\!_N0!" set "_IS_SELF=1"
if "!_IS_SELF!"=="1" (
    endlocal & set "IN_ONE_SHOT=1"
    exit /b 0
)
endlocal
exit /b 0

:dos_strlen
set "_SL=!%~1!"
if not defined _SL (set "%~2=0" & exit /b 0)
set "_LEN=1"
for %%P in (4096 2048 1024 512 256 128 64 32 16 8 4 2 1) do (
    if not "!_SL:~%%P,1!"=="" (
        set /a "_LEN+=%%P"
        set "_SL=!_SL:~%%P!"
    )
)
set "%~2=!_LEN!"
exit /b 0

:dos_tok0
set "_SU=!%~1!"
set "%~2="
set "_SUN=0"
set "_SUS=!_SU!"
:dos_t0_loop
if not defined _SUS goto :dos_t0_done
set "_CH=!_SUS:~0,1!"
if "!_CH!"==" " goto :dos_t0_done
if "!_CH!"=="&" goto :dos_t0_done
if "!_CH!"=="|" goto :dos_t0_done
if "!_CH!"==">" goto :dos_t0_done
if "!_CH!"=="<" goto :dos_t0_done
if "!_CH!"=="?" goto :dos_t0_done
set /a "_SUN+=1"
set "_SUS=!_SUS:~1!"
goto :dos_t0_loop
:dos_t0_done
if !_SUN! GTR 0 for %%L in (!_SUN!) do set "%~2=!_SU:~0,%%L!"
exit /b 0
