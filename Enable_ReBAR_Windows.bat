@echo off
"%SystemRoot%\System32\chcp.com" 65001 <nul >nul
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="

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

setlocal EnableDelayedExpansion
set "_CL=!cmdcmdline!"
if not defined _CL (
    endlocal
    goto :parse_positional
)

rem Neutralize literal '?' into non-allowlisted '$' before mapping '"' -> '?'
set "_M=!_CL:?=$!"
set "_M=!_M:"=?!"

:trim_cl_lead
if defined _M if "!_M:~0,1!"==" " (
    set "_M=!_M:~1!"
    goto :trim_cl_lead
)
if not defined _M (
    endlocal
    goto :parse_positional
)

rem Strip cmd.exe executable token (quoted or unquoted)
if "!_M:~0,1!"=="?" (
    set "_M=!_M:~1!"
    if "!_M:?=!"=="!_M!" (
        endlocal
        goto :parse_positional
    )
    set "_M=!_M:*?=!"
) else (
    if "!_M: =!"=="!_M!" (
        endlocal
        goto :parse_positional
    )
    set "_M=!_M:* =!"
)

rem Scan cmd.exe switches (supports /c, /r, /k and combined forms like /d/c, /s/c, /q/c, /d/k, /v:off/c)
set "_RUN_MODE="
set "_CMD="
:scan_cmd_switches
if not defined _M (
    endlocal
    goto :parse_positional
)
if "!_M:~0,1!"==" " (
    set "_M=!_M:~1!"
    goto :scan_cmd_switches
)
if not "!_M:~0,1!"=="/" (
    endlocal
    goto :parse_positional
)
if /I "!_M:~0,2!"=="/c" (
    set "_RUN_MODE=C"
    set "_CMD=!_M:~2!"
    goto :cmd_switch_done
)
if /I "!_M:~0,2!"=="/r" (
    set "_RUN_MODE=C"
    set "_CMD=!_M:~2!"
    goto :cmd_switch_done
)
if /I "!_M:~0,2!"=="/k" (
    set "_RUN_MODE=K"
    set "_CMD=!_M:~2!"
    goto :cmd_switch_done
)
if /I "!_M:~0,3!"=="/e:" goto :skip_colon_switch
if /I "!_M:~0,3!"=="/f:" goto :skip_colon_switch
if /I "!_M:~0,3!"=="/v:" goto :skip_colon_switch
if /I "!_M:~0,3!"=="/t:" goto :skip_colon_switch
set "_M=!_M:~2!"
goto :scan_cmd_switches

:skip_colon_switch
set "_M=!_M:~3!"
:skip_colon_val
if not defined _M goto :scan_cmd_switches
if "!_M:~0,1!"==" " goto :scan_cmd_switches
if "!_M:~0,1!"=="/" goto :scan_cmd_switches
set "_M=!_M:~1!"
goto :skip_colon_val

:cmd_switch_done
:trim_cmd_lead
if defined _CMD if "!_CMD:~0,1!"==" " (
    set "_CMD=!_CMD:~1!"
    goto :trim_cmd_lead
)
:trim_cmd_tail
if defined _CMD if "!_CMD:~-1!"==" " (
    set "_CMD=!_CMD:~0,-1!"
    goto :trim_cmd_tail
)
if not defined _CMD (
    endlocal
    goto :parse_positional
)

set "_OS=0"
if /I "!_RUN_MODE!"=="C" set "_OS=1"

rem Apply cmd.exe /c /k outer-quote stripping rule
if "!_CMD:~0,1!"=="?" if "!_CMD:~-1!"=="?" (
    set "_INNER=!_CMD:~1,-1!"
    if not defined _INNER (
        endlocal
        goto :parse_positional
    )
    if "!_INNER:?=!"=="!_INNER!" (
        call :check_this_script _INNER _MATCH
        if "!_MATCH!"=="1" (
            for %%V in ("!_OS!") do endlocal & set "HAS_ARGS=0" & set "REBAR_ACTION=" & set "ARG_BAD=0" & set "IN_ONE_SHOT=%%~V"
            goto :args_checked
        )
        set "_CMD=!_INNER!"
    ) else (
        set "_CMD=!_INNER!"
    )
)

rem Scan segments (handling chained commands like: cd /d <dir> && Enable_ReBAR_Windows.bat -Action Status)
:scan_segment
:trim_seg_lead
if defined _CMD if "!_CMD:~0,1!"==" " (
    set "_CMD=!_CMD:~1!"
    goto :trim_seg_lead
)
if not defined _CMD (
    endlocal
    goto :parse_positional
)

set "_CAND="
set "_REST="
if "!_CMD:~0,1!"=="?" (
    set "_T=!_CMD:~1!"
    if "!_T:?=!"=="!_T!" (
        call :check_this_script _T _MATCH
        if "!_MATCH!"=="1" (
            endlocal & set "HAS_ARGS=1" & set "REBAR_ACTION=" & set "ARG_BAD=1" & set "IN_ONE_SHOT=1"
            goto :args_checked
        )
        endlocal
        goto :parse_positional
    )
    call :split_at_qmark _T _CAND _REST
) else (
    call :split_unquoted_tok0 _CMD _CAND _REST
)

if /I "!_CAND!"=="call" if defined _REST (
    set "_CMD=!_REST!"
    goto :scan_segment
)

call :check_this_script _CAND _MATCH
if "!_MATCH!"=="1" goto :found_this_script

if "!_CMD:&=!"=="!_CMD!" if "!_CMD:|=!"=="!_CMD!" (
    endlocal
    goto :parse_positional
)
call :advance_next_segment _CMD _HAS_NEXT
if "!_HAS_NEXT!"=="1" goto :scan_segment
endlocal
goto :parse_positional

:found_this_script
set "_ARGS="
set "_ODD_Q=0"
if defined _REST (
    set "_NEED_SCAN=0"
    if not "!_REST:?=!"=="!_REST!" set "_NEED_SCAN=1"
    if not "!_REST:&=!"=="!_REST!" set "_NEED_SCAN=1"
    if not "!_REST:|=!"=="!_REST!" set "_NEED_SCAN=1"
    if not "!_REST:>=!"=="!_REST!" set "_NEED_SCAN=1"
    if not "!_REST:<=!"=="!_REST!" set "_NEED_SCAN=1"
    if "!_NEED_SCAN!"=="0" (
        set "_ARGS=!_REST!"
    ) else (
        call :scan_rest_args _REST _ARGS _ODD_Q
    )
)
if "!_ODD_Q!"=="1" (
    endlocal & set "HAS_ARGS=1" & set "REBAR_ACTION=" & set "ARG_BAD=1" & set "IN_ONE_SHOT=1"
    goto :args_checked
)

set "_S=!_ARGS!"
:trim_lead_space
if defined _S if "!_S:~0,1!"==" " (
    set "_S=!_S:~1!"
    goto :trim_lead_space
)
:trim_tail_space
if defined _S if "!_S:~-1!"==" " (
    set "_S=!_S:~0,-1!"
    goto :trim_tail_space
)
if not defined _S (
    for %%V in ("!_OS!") do endlocal & set "HAS_ARGS=0" & set "REBAR_ACTION=" & set "ARG_BAD=0" & set "IN_ONE_SHOT=%%~V"
    goto :args_checked
)
:collapse_spaces
set "_PREV=!_S!"
set "_S=!_S:  = !"
if not "!_S!"=="!_PREV!" goto :collapse_spaces

if not "!_S:'=!"=="!_S!" (
    for %%V in ("!_OS!") do endlocal & set "HAS_ARGS=1" & set "REBAR_ACTION=" & set "ARG_BAD=1" & set "IN_ONE_SHOT=%%~V"
    goto :args_checked
)
set "_Q=!_S:?='!"

set "_MATCH_ACT="
for %%P in (Enable:Enable Disable:Disable Status:Status Check:Status) do (
    for /f "tokens=1,2 delims=:" %%A in ("%%P") do (
        if /I "!_Q!"=="-Action %%A" set "_MATCH_ACT=%%B"
        if /I "!_Q!"=="-Action '%%A'" set "_MATCH_ACT=%%B"
        if /I "!_Q!"=="'-Action' %%A" set "_MATCH_ACT=%%B"
        if /I "!_Q!"=="'-Action' '%%A'" set "_MATCH_ACT=%%B"
        if /I "!_Q!"=="-Action:%%A" set "_MATCH_ACT=%%B"
        if /I "!_Q!"=="'-Action:%%A'" set "_MATCH_ACT=%%B"
        if /I "!_Q!"=="-Action:'%%A'" set "_MATCH_ACT=%%B"
        if /I "!_Q!"=="%%A" set "_MATCH_ACT=%%B"
        if /I "!_Q!"=="'%%A'" set "_MATCH_ACT=%%B"
    )
)
if defined _MATCH_ACT (
    for /f "tokens=1,2 delims=:" %%U in ("!_MATCH_ACT!:!_OS!") do endlocal & set "HAS_ARGS=1" & set "REBAR_ACTION=%%U" & set "ARG_BAD=0" & set "IN_ONE_SHOT=%%V"
    goto :args_checked
)
for %%V in ("!_OS!") do endlocal & set "HAS_ARGS=1" & set "REBAR_ACTION=" & set "ARG_BAD=1" & set "IN_ONE_SHOT=%%~V"
goto :args_checked

rem ============================================================================
rem Safe positional fallback for interactive cmd.exe and nested batch 'call'
rem NEVER expands raw %1/%2/%3/%~1/%~2/%* into any command; uses SearchPath on a
rem 128-bit CSPRNG ephemeral sentinel directory so metachars can never execute.
rem ============================================================================
:parse_positional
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
rem Guarded by %~d1=="": raw %1 is mathematically guaranteed to be empty, ", or "" (zero metachars possible)
set _Q1=%1X
setlocal EnableDelayedExpansion
if "!_Q1!"=="X" (
    if "!_D2!"=="X" if "!_D3!"=="X" (
        endlocal & set "HAS_ARGS=0" & set "REBAR_ACTION=" & set "ARG_BAD=0" & set "IN_ONE_SHOT=0"
        goto :args_checked
    )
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
goto :pos_create_sentinels

:pos_check_empty2
set _Q2=%2X
setlocal EnableDelayedExpansion
if "!_Q2!"=="X" (
    endlocal & set "_HAS2=0"
    goto :pos_create_sentinels
)
endlocal
goto :pos_bad

:pos_create_sentinels
set "_SDIR="
for /f "usebackq delims=" %%D in (`call "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -InputFormat None -Command "try { $b=New-Object byte[] 16; $rng=[Security.Cryptography.RandomNumberGenerator]::Create(); try { $rng.GetBytes($b) } finally { $rng.Dispose() }; $hex=([BitConverter]::ToString($b).Replace('-','').ToLowerInvariant()); $d=[IO.Path]::Combine([IO.Path]::GetTempPath(),'x99rebar_' + $hex); if([IO.Directory]::Exists($d) -or [IO.File]::Exists($d)){throw 'exists'}; [void][IO.Directory]::CreateDirectory($d); if(([IO.File]::GetAttributes($d) -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'reparse'}; foreach($n in @('-Action','Enable','Disable','Status','Check')){ $fs=[IO.File]::Open([IO.Path]::Combine($d,$n),[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None); $fs.Dispose() }; try { $af=[IO.Path]::Combine($d,'-Action'); foreach($a in @('Enable','Disable','Status','Check')){ Set-Content -LiteralPath $af -Stream $a -Value '' -NoNewline -ErrorAction Stop } } catch {}; $d } catch {}" 2^>nul`) do set "_SDIR=%%D"
if not defined _SDIR goto :pos_bad

set "_M1=%~$_SDIR:1"
set "_M2=%~$_SDIR:2"
rd /s /q "%_SDIR%" >nul 2>&1

setlocal EnableDelayedExpansion
if "!_HAS2!"=="0" (
    for %%P in (Enable:Enable Disable:Disable Status:Status Check:Status -Action/Enable:Enable -Action/Disable:Disable -Action/Status:Status -Action/Check:Status) do (
        for /f "tokens=1,2 delims=:" %%A in ("%%P") do (
            set "_TOK=%%A"
            set "_TOK=!_TOK:/=:!"
            if /I "!_M1!"=="!_SDIR!\!_TOK!" (
                endlocal & set "HAS_ARGS=1" & set "REBAR_ACTION=%%B" & set "ARG_BAD=0" & set "IN_ONE_SHOT=0"
                goto :args_checked
            )
        )
    )
    endlocal
    goto :pos_bad
)
if /I not "!_M1!"=="!_SDIR!\-Action" (
    endlocal
    goto :pos_bad
)
for %%P in (Enable:Enable Disable:Disable Status:Status Check:Status) do (
    for /f "tokens=1,2 delims=:" %%A in ("%%P") do (
        if /I "!_M2!"=="!_SDIR!\%%A" (
            endlocal & set "HAS_ARGS=1" & set "REBAR_ACTION=%%B" & set "ARG_BAD=0" & set "IN_ONE_SHOT=0"
            goto :args_checked
        )
    )
)
endlocal
goto :pos_bad

:pos_bad
set "HAS_ARGS=1"
set "REBAR_ACTION="
set "ARG_BAD=1"
set "IN_ONE_SHOT=0"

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
rem Internal delayed-expansion helpers (only called with hardcoded variable names)
rem ============================================================================
:check_this_script
set "%~2=0"
set "_CTS=!%~1!"
if not defined _CTS exit /b 0
set "_C_BS=!_CTS:/=\!"
:norm_cts_bs
set "_C_PREV=!_C_BS!"
set "_C_BS=!_C_BS:\\=\!"
set "_C_BS=!_C_BS:\.\=\!"
if not "!_C_BS!"=="!_C_PREV!" goto :norm_cts_bs
if /I "!_C_BS!"=="!_F0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!"=="!_SF0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!.bat"=="!_F0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!.bat"=="!_SF0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!"=="!_NX0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!"=="!_SNX0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!"=="!_N0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!"==".\!_NX0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!"==".\!_N0!" (set "%~2=1" & exit /b 0)
if "!_C_BS:\=!"=="!_C_BS!" exit /b 0
if not "!_C_BS::=!"=="!_C_BS!" (
    if /I not "!_C_BS:~0,2!"=="!_F0:~0,2!" exit /b 0
)
set "_TAIL=!_C_BS!"
:strip_tail_bs
if not "!_TAIL:\=!"=="!_TAIL!" (
    set "_TAIL=!_TAIL:*\=!"
    goto :strip_tail_bs
)
if /I "!_TAIL!"=="!_NX0!" (set "%~2=1" & exit /b 0)
if /I "!_TAIL!"=="!_SNX0!" (set "%~2=1" & exit /b 0)
if /I "!_TAIL!"=="!_N0!" (set "%~2=1" & exit /b 0)
exit /b 0

:strlen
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

:split_at_qmark
set "_SQ=!%~1!"
set "%~2="
set "%~3="
if not defined _SQ exit /b 0
if "!_SQ:~0,1!"=="?" (
    set "%~3=!_SQ:~1!"
    exit /b 0
)
set "_SQR=!_SQ:*?=!"
set "%~3=!_SQR!"
if not defined _SQR (
    set "%~2=!_SQ:~0,-1!"
    exit /b 0
)
call :strlen _SQ _SQLEN
call :strlen _SQR _SQRLEN
set /a "_SQCLEN=_SQLEN - _SQRLEN - 1"
for %%L in (!_SQCLEN!) do set "%~2=!_SQ:~0,%%L!"
exit /b 0

:split_unquoted_tok0
set "_SU=!%~1!"
set "%~2="
set "%~3="
if not defined _SU exit /b 0
if "!_SU:&=!"=="!_SU!" if "!_SU:|=!"=="!_SU!" if "!_SU:?=!"=="!_SU!" if "!_SU:>=!"=="!_SU!" if "!_SU:<=!"=="!_SU!" (
    if "!_SU: =!"=="!_SU!" (
        set "%~2=!_SU!"
        exit /b 0
    )
    set "_SUR=!_SU:* =!"
    set "%~3=!_SUR!"
    call :strlen _SU _SULEN
    call :strlen _SUR _SURLEN
    set /a "_SUCLEN=_SULEN - _SURLEN - 1"
    for %%L in (!_SUCLEN!) do set "%~2=!_SU:~0,%%L!"
    exit /b 0
)
set "_SUN=0"
set "_SUS=!_SU!"
:su_loop
if not defined _SUS goto :su_done
set "_SUCH=!_SUS:~0,1!"
if "!_SUCH!"==" " goto :su_done
if "!_SUCH!"=="&" goto :su_done
if "!_SUCH!"=="|" goto :su_done
if "!_SUCH!"==">" goto :su_done
if "!_SUCH!"=="<" goto :su_done
if "!_SUCH!"=="?" goto :su_done
set /a "_SUN+=1"
set "_SUS=!_SUS:~1!"
goto :su_loop
:su_done
if !_SUN! GTR 0 for %%L in (!_SUN!) do set "%~2=!_SU:~0,%%L!"
for %%L in (!_SUN!) do set "%~3=!_SU:~%%L!"
exit /b 0

:advance_next_segment
set "_AN=!%~1!"
set "%~2=0"
set "_ANQ=0"
:an_loop
if not defined _AN exit /b 0
set "_ANCH=!_AN:~0,1!"
if "!_ANCH!"=="?" (
    if "!_ANQ!"=="0" (set "_ANQ=1") else (set "_ANQ=0")
    set "_AN=!_AN:~1!"
    goto :an_loop
)
if "!_ANQ!"=="0" (
    if "!_ANCH!"=="&" (
        set "_AN=!_AN:~1!"
        if defined _AN if "!_AN:~0,1!"=="&" set "_AN=!_AN:~1!"
        set "%~1=!_AN!"
        set "%~2=1"
        exit /b 0
    )
    if "!_ANCH!"=="|" (
        set "_AN=!_AN:~1!"
        if defined _AN if "!_AN:~0,1!"=="|" set "_AN=!_AN:~1!"
        set "%~1=!_AN!"
        set "%~2=1"
        exit /b 0
    )
)
set "_AN=!_AN:~1!"
goto :an_loop

:scan_rest_args
set "_SR=!%~1!"
set "%~2="
set "%~3=0"
set "_SRQ=0"
set "_SR_ESC=0"
set "_SR_PREV= "
set "_SRN=0"
set "_SRS=!_SR!"
:sr_loop
if not defined _SRS goto :sr_done
set "_SRCH=!_SRS:~0,1!"
if "!_SR_ESC!"=="1" (
    set "_SR_ESC=0"
    set "_SR_PREV=!_SRCH!"
    set /a "_SRN+=1"
    set "_SRS=!_SRS:~1!"
    goto :sr_loop
)
if "!_SRCH!"=="?" (
    if "!_SRQ!"=="0" (set "_SRQ=1") else (set "_SRQ=0")
    set "_SR_PREV=?"
    set /a "_SRN+=1"
    set "_SRS=!_SRS:~1!"
    goto :sr_loop
)
if "!_SRQ!"=="0" (
    if "!_SRCH!"=="^" (
        set "_SR_ESC=1"
        set "_SR_PREV=^"
        set /a "_SRN+=1"
        set "_SRS=!_SRS:~1!"
        goto :sr_loop
    )
    if "!_SRCH!"=="&" goto :sr_done
    if "!_SRCH!"=="|" goto :sr_done
    if "!_SRCH!"==">" goto :sr_done
    if "!_SRCH!"=="<" goto :sr_done
    if "!_SR_PREV!"==" " (
        set "_SRNXT=!_SRS:~1,1!"
        if "!_SRNXT!"==">" (
            for %%D in (0 1 2 3 4 5 6 7 8 9) do if "!_SRCH!"=="%%D" goto :sr_done
        )
        if "!_SRNXT!"=="<" (
            for %%D in (0 1 2 3 4 5 6 7 8 9) do if "!_SRCH!"=="%%D" goto :sr_done
        )
    )
)
set "_SR_PREV=!_SRCH!"
set /a "_SRN+=1"
set "_SRS=!_SRS:~1!"
goto :sr_loop
:sr_done
set "%~3=!_SRQ!"
if !_SRN! GTR 0 for %%L in (!_SRN!) do set "%~2=!_SR:~0,%%L!"
exit /b 0
