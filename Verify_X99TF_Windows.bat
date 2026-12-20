@echo off
"%SystemRoot%\System32\chcp.com" 65001 <nul >nul
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="

:: Strictly read-only wrapper for Verify_X99TF_Windows.ps1
:: Hardened allowlist CLI parser — zero raw batch argument expansion!
set "HAS_ARGS=0"
set "VER_MODE=PostFlash"
set "VER_JSON=0"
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
    goto :vx_pos
)
set "_M=!_CL:?=$!"
set "_M=!_M:"=?!"
:vx_trim_l
if defined _M if "!_M:~0,1!"==" " (
    set "_M=!_M:~1!"
    goto :vx_trim_l
)
if not defined _M (
    endlocal
    goto :vx_pos
)
if "!_M:~0,1!"=="?" (
    set "_M=!_M:~1!"
    if "!_M:?=!"=="!_M!" (
        endlocal
        goto :vx_pos
    )
    set "_M=!_M:*?=!"
) else (
    if "!_M: =!"=="!_M!" (
        endlocal
        goto :vx_pos
    )
    set "_M=!_M:* =!"
)

set "_RUN_MODE="
set "_CMD="
:vx_scan_sw
if not defined _M (
    endlocal
    goto :vx_pos
)
if "!_M:~0,1!"==" " (
    set "_M=!_M:~1!"
    goto :vx_scan_sw
)
if not "!_M:~0,1!"=="/" (
    endlocal
    goto :vx_pos
)
if /I "!_M:~0,2!"=="/c" (
    set "_RUN_MODE=C"
    set "_CMD=!_M:~2!"
    goto :vx_sw_done
)
if /I "!_M:~0,2!"=="/r" (
    set "_RUN_MODE=C"
    set "_CMD=!_M:~2!"
    goto :vx_sw_done
)
if /I "!_M:~0,2!"=="/k" (
    set "_RUN_MODE=K"
    set "_CMD=!_M:~2!"
    goto :vx_sw_done
)
if /I "!_M:~0,3!"=="/e:" goto :vx_skip_col
if /I "!_M:~0,3!"=="/f:" goto :vx_skip_col
if /I "!_M:~0,3!"=="/v:" goto :vx_skip_col
if /I "!_M:~0,3!"=="/t:" goto :vx_skip_col
set "_M=!_M:~2!"
goto :vx_scan_sw

:vx_skip_col
set "_M=!_M:~3!"
:vx_skip_col_v
if not defined _M goto :vx_scan_sw
if "!_M:~0,1!"==" " goto :vx_scan_sw
if "!_M:~0,1!"=="/" goto :vx_scan_sw
set "_M=!_M:~1!"
goto :vx_skip_col_v

:vx_sw_done
:vx_tc_l
if defined _CMD if "!_CMD:~0,1!"==" " (
    set "_CMD=!_CMD:~1!"
    goto :vx_tc_l
)
:vx_tc_r
if defined _CMD if "!_CMD:~-1!"==" " (
    set "_CMD=!_CMD:~0,-1!"
    goto :vx_tc_r
)
if not defined _CMD (
    endlocal
    goto :vx_pos
)
set "_OS=0"
if /I "!_RUN_MODE!"=="C" set "_OS=1"
if "!_CMD:~0,1!"=="?" if "!_CMD:~-1!"=="?" (
    set "_INNER=!_CMD:~1,-1!"
    if not defined _INNER (
        endlocal
        goto :vx_pos
    )
    if "!_INNER:?=!"=="!_INNER!" (
        call :vx_check_this _INNER _MATCH
        if "!_MATCH!"=="1" (
            for %%V in ("!_OS!") do endlocal & set "HAS_ARGS=0" & set "VER_MODE=PostFlash" & set "VER_JSON=0" & set "ARG_BAD=0" & set "IN_ONE_SHOT=%%~V"
            goto :vx_args_done
        )
        set "_CMD=!_INNER!"
    ) else (
        set "_CMD=!_INNER!"
    )
)

:vx_scan_seg
:vx_ts_l
if defined _CMD if "!_CMD:~0,1!"==" " (
    set "_CMD=!_CMD:~1!"
    goto :vx_ts_l
)
if not defined _CMD (
    endlocal
    goto :vx_pos
)
set "_CAND="
set "_REST="
if "!_CMD:~0,1!"=="?" (
    set "_T=!_CMD:~1!"
    if "!_T:?=!"=="!_T!" (
        call :vx_check_this _T _MATCH
        if "!_MATCH!"=="1" (
            endlocal & set "HAS_ARGS=1" & set "ARG_BAD=1" & set "IN_ONE_SHOT=1"
            goto :vx_args_done
        )
        endlocal
        goto :vx_pos
    )
    call :vx_split_q _T _CAND _REST
) else (
    call :vx_split_u _CMD _CAND _REST
)
if /I "!_CAND!"=="call" if defined _REST (
    set "_CMD=!_REST!"
    goto :vx_scan_seg
)
call :vx_check_this _CAND _MATCH
if "!_MATCH!"=="1" goto :vx_found
if "!_CMD:&=!"=="!_CMD!" if "!_CMD:|=!"=="!_CMD!" (
    endlocal
    goto :vx_pos
)
call :vx_next_seg _CMD _HN
if "!_HN!"=="1" goto :vx_scan_seg
endlocal
goto :vx_pos

:vx_found
set "_ARGS="
set "_ODD_Q=0"
if defined _REST (
    set "_NS=0"
    if not "!_REST:?=!"=="!_REST!" set "_NS=1"
    if not "!_REST:&=!"=="!_REST!" set "_NS=1"
    if not "!_REST:|=!"=="!_REST!" set "_NS=1"
    if not "!_REST:>=!"=="!_REST!" set "_NS=1"
    if not "!_REST:<=!"=="!_REST!" set "_NS=1"
    if "!_NS!"=="0" (
        set "_ARGS=!_REST!"
    ) else (
        call :vx_scan_rest _REST _ARGS _ODD_Q
    )
)
if "!_ODD_Q!"=="1" (
    endlocal & set "HAS_ARGS=1" & set "ARG_BAD=1" & set "IN_ONE_SHOT=1"
    goto :vx_args_done
)
set "_S=!_ARGS!"
:vx_al
if defined _S if "!_S:~0,1!"==" " (set "_S=!_S:~1!" & goto :vx_al)
:vx_ar
if defined _S if "!_S:~-1!"==" " (set "_S=!_S:~0,-1!" & goto :vx_ar)
if not defined _S (
    for %%V in ("!_OS!") do endlocal & set "HAS_ARGS=0" & set "VER_MODE=PostFlash" & set "VER_JSON=0" & set "ARG_BAD=0" & set "IN_ONE_SHOT=%%~V"
    goto :vx_args_done
)
:vx_cs
set "_PR=!_S!"
set "_S=!_S:  = !"
if not "!_S!"=="!_PR!" goto :vx_cs
if not "!_S:'=!"=="!_S!" (
    for %%V in ("!_OS!") do endlocal & set "HAS_ARGS=1" & set "ARG_BAD=1" & set "IN_ONE_SHOT=%%~V"
    goto :vx_args_done
)
set "_Q=!_S:?='!"
set "_MM="
set "_MJ=0"
if /I "!_Q!"=="-Json" (set "_MM=PostFlash" & set "_MJ=1")
if /I "!_Q!"=="PreFlash" (set "_MM=PreFlash" & set "_MJ=0")
if /I "!_Q!"=="PostFlash" (set "_MM=PostFlash" & set "_MJ=0")
for %%M in (PreFlash PostFlash) do (
    if /I "!_Q!"=="-Mode %%M" (set "_MM=%%M" & set "_MJ=0")
    if /I "!_Q!"=="-Mode:%%M" (set "_MM=%%M" & set "_MJ=0")
    if /I "!_Q!"=="-Mode %%M -Json" (set "_MM=%%M" & set "_MJ=1")
    if /I "!_Q!"=="-Mode:%%M -Json" (set "_MM=%%M" & set "_MJ=1")
    if /I "!_Q!"=="-Json -Mode %%M" (set "_MM=%%M" & set "_MJ=1")
    if /I "!_Q!"=="-Json -Mode:%%M" (set "_MM=%%M" & set "_MJ=1")
)
if defined _MM (
    for /f "tokens=1,2,3 delims=:" %%A in ("!_MM!:!_MJ!:!_OS!") do endlocal & set "HAS_ARGS=1" & set "VER_MODE=%%A" & set "VER_JSON=%%B" & set "ARG_BAD=0" & set "IN_ONE_SHOT=%%C"
    goto :vx_args_done
)
for %%V in ("!_OS!") do endlocal & set "HAS_ARGS=1" & set "ARG_BAD=1" & set "IN_ONE_SHOT=%%~V"
goto :vx_args_done

:vx_pos
set "_D1=%~d1X"
setlocal EnableDelayedExpansion
if "!_D1!"=="X" (
    endlocal
    goto :vx_pos_empty
)
endlocal
set "HAS_ARGS=1"
set "ARG_BAD=1"
set "IN_ONE_SHOT=0"
goto :vx_args_done

:vx_pos_empty
set _Q1=%1X
setlocal EnableDelayedExpansion
if "!_Q1!"=="X" (
    endlocal & set "HAS_ARGS=0" & set "VER_MODE=PostFlash" & set "VER_JSON=0" & set "ARG_BAD=0" & set "IN_ONE_SHOT=0"
    goto :vx_args_done
)
endlocal
set "HAS_ARGS=1"
set "ARG_BAD=1"
set "IN_ONE_SHOT=0"

:vx_args_done
if "%ARG_BAD%"=="1" (
    echo [ERROR] Invalid arguments. Usage: Verify_X99TF_Windows.bat [-Mode PreFlash^|PostFlash] [-Json]
    if "%IN_ONE_SHOT%"=="1" exit 1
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

:vx_check_this
set "%~2=0"
set "_CTS=!%~1!"
if not defined _CTS exit /b 0
set "_C_BS=!_CTS:/=\!"
:vx_norm_bs
set "_C_PREV=!_C_BS!"
set "_C_BS=!_C_BS:\\=\!"
set "_C_BS=!_C_BS:\.\=\!"
if not "!_C_BS!"=="!_C_PREV!" goto :vx_norm_bs
if /I "!_C_BS!"=="!_F0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!"=="!_SF0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!.bat"=="!_F0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!"=="!_NX0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!"=="!_N0!" (set "%~2=1" & exit /b 0)
if /I "!_C_BS!"==".\!_NX0!" (set "%~2=1" & exit /b 0)
if "!_C_BS:\=!"=="!_C_BS!" exit /b 0
set "_TAIL=!_C_BS!"
:vx_tail_bs
if not "!_TAIL:\=!"=="!_TAIL!" (set "_TAIL=!_TAIL:*\=!" & goto :vx_tail_bs)
if /I "!_TAIL!"=="!_NX0!" (set "%~2=1" & exit /b 0)
if /I "!_TAIL!"=="!_N0!" (set "%~2=1" & exit /b 0)
exit /b 0

:vx_strlen
set "_SL=!%~1!"
if not defined _SL (set "%~2=0" & exit /b 0)
set "_LEN=1"
for %%P in (4096 2048 1024 512 256 128 64 32 16 8 4 2 1) do (
    if not "!_SL:~%%P,1!"=="" (set /a "_LEN+=%%P" & set "_SL=!_SL:~%%P!")
)
set "%~2=!_LEN!"
exit /b 0

:vx_split_q
set "_SQ=!%~1!"
set "%~2="
set "%~3="
if not defined _SQ exit /b 0
if "!_SQ:~0,1!"=="?" (set "%~3=!_SQ:~1!" & exit /b 0)
set "_SQR=!_SQ:*?=!"
set "%~3=!_SQR!"
if not defined _SQR (set "%~2=!_SQ:~0,-1!" & exit /b 0)
call :vx_strlen _SQ _SQLEN
call :vx_strlen _SQR _SQRLEN
set /a "_SQCLEN=_SQLEN - _SQRLEN - 1"
for %%L in (!_SQCLEN!) do set "%~2=!_SQ:~0,%%L!"
exit /b 0

:vx_split_u
set "_SU=!%~1!"
set "%~2="
set "%~3="
if not defined _SU exit /b 0
set "_SUN=0"
set "_SUS=!_SU!"
:vx_su_loop
if not defined _SUS goto :vx_su_done
set "_SUCH=!_SUS:~0,1!"
if "!_SUCH!"==" " goto :vx_su_done
if "!_SUCH!"=="&" goto :vx_su_done
if "!_SUCH!"=="|" goto :vx_su_done
if "!_SUCH!"==">" goto :vx_su_done
if "!_SUCH!"=="<" goto :vx_su_done
if "!_SUCH!"=="?" goto :vx_su_done
set /a "_SUN+=1"
set "_SUS=!_SUS:~1!"
goto :vx_su_loop
:vx_su_done
if !_SUN! GTR 0 for %%L in (!_SUN!) do set "%~2=!_SU:~0,%%L!"
for %%L in (!_SUN!) do set "%~3=!_SU:~%%L!"
exit /b 0

:vx_next_seg
set "_AN=!%~1!"
set "%~2=0"
set "_ANQ=0"
:vx_an_loop
if not defined _AN exit /b 0
set "_ANCH=!_AN:~0,1!"
if "!_ANCH!"=="?" (
    if "!_ANQ!"=="0" (set "_ANQ=1") else (set "_ANQ=0")
    set "_AN=!_AN:~1!"
    goto :vx_an_loop
)
if "!_ANQ!"=="0" (
    if "!_ANCH!"=="&" (
        set "_AN=!_AN:~1!"
        if defined _AN if "!_AN:~0,1!"=="&" set "_AN=!_AN:~1!"
        set "%~1=!_AN!" & set "%~2=1" & exit /b 0
    )
    if "!_ANCH!"=="|" (
        set "_AN=!_AN:~1!"
        if defined _AN if "!_AN:~0,1!"=="|" set "_AN=!_AN:~1!"
        set "%~1=!_AN!" & set "%~2=1" & exit /b 0
    )
)
set "_AN=!_AN:~1!"
goto :vx_an_loop

:vx_scan_rest
set "_SR=!%~1!"
set "%~2="
set "%~3=0"
set "_SRQ=0"
set "_SR_ESC=0"
set "_SR_PREV= "
set "_SRN=0"
set "_SRS=!_SR!"
:vx_sr_loop
if not defined _SRS goto :vx_sr_done
set "_SRCH=!_SRS:~0,1!"
if "!_SR_ESC!"=="1" (
    set "_SR_ESC=0" & set "_SR_PREV=!_SRCH!" & set /a "_SRN+=1" & set "_SRS=!_SRS:~1!" & goto :vx_sr_loop
)
if "!_SRCH!"=="?" (
    if "!_SRQ!"=="0" (set "_SRQ=1") else (set "_SRQ=0")
    set "_SR_PREV=?" & set /a "_SRN+=1" & set "_SRS=!_SRS:~1!" & goto :vx_sr_loop
)
if "!_SRQ!"=="0" (
    if "!_SRCH!"=="^" (
        set "_SR_ESC=1" & set "_SR_PREV=^" & set /a "_SRN+=1" & set "_SRS=!_SRS:~1!" & goto :vx_sr_loop
    )
    if "!_SRCH!"=="&" goto :vx_sr_done
    if "!_SRCH!"=="|" goto :vx_sr_done
    if "!_SRCH!"==">" goto :vx_sr_done
    if "!_SRCH!"=="<" goto :vx_sr_done
    if "!_SR_PREV!"==" " (
        set "_SRNXT=!_SRS:~1,1!"
        if "!_SRNXT!"==">" for %%D in (0 1 2 3 4 5 6 7 8 9) do if "!_SRCH!"=="%%D" goto :vx_sr_done
        if "!_SRNXT!"=="<" for %%D in (0 1 2 3 4 5 6 7 8 9) do if "!_SRCH!"=="%%D" goto :vx_sr_done
    )
)
set "_SR_PREV=!_SRCH!"
set /a "_SRN+=1"
set "_SRS=!_SRS:~1!"
goto :vx_sr_loop
:vx_sr_done
set "%~3=!_SRQ!"
if !_SRN! GTR 0 for %%L in (!_SRN!) do set "%~2=!_SR:~0,%%L!"
exit /b 0
