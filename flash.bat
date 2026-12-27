@echo off
"%SystemRoot%\System32\chcp.com" 65001 <nul >nul
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "SYS_DRIVE=%SystemDrive%"
if not defined SYS_DRIVE set "SYS_DRIVE=C:"

rem ============================================================================
rem Hardened per-invocation CLI argument parser (BUG-039 / SEC-033 / UX-004):
rem - Accepts empty (interactive menu) or /check [/backup] (also -check/--check, -backup/--backup).
rem - NEVER parses arguments from !cmdcmdline! (eliminates first-match mis-dispatch).
rem - Uses !cmdcmdline! ONLY to detect top-level one-shot `cmd /c` (for `exit 1` vs `exit /b 1`).
rem - Layer A: echo-on `for %%a in (4) do rem [n:%n]` into CSPRNG temp dir (zero RCE).
rem - Layer B (/q fallback): verbatim `\\?\` SearchPathW + post-verified exact raw check.
rem ============================================================================
set "CHECK_ONLY=0"
set "DO_CHECK_BACKUP=0"
set "NONINTERACTIVE=0"
set "ARG_BAD=0"
set "IN_ONE_SHOT=0"
set "_F0=%~f0"
set "_SF0=%~sf0"
set "_NX0=%~nx0"
set "_SNX0=%~snx0"
set "_N0=%~n0"
set "cmdcmdline="
call :fl_detect_oneshot

set "_D1=%~d1X"
set "_D2=%~d2X"
set "_D3=%~d3X"
setlocal EnableDelayedExpansion
if "!_D1!"=="X" (
    endlocal
    goto :fl_pos_empty1
)
endlocal
goto :fl_pos_has1

:fl_pos_empty1
set _Q1=%1X
setlocal EnableDelayedExpansion
if "!_Q1!"=="X" if "!_D2!"=="X" if "!_D3!"=="X" (
    endlocal & set "CHECK_ONLY=0" & set "DO_CHECK_BACKUP=0" & set "NONINTERACTIVE=0" & set "ARG_BAD=0"
    goto :fl_args_checked
)
endlocal
goto :fl_pos_bad

:fl_pos_has1
setlocal EnableDelayedExpansion
if not "!_D3!"=="X" (
    endlocal
    goto :fl_pos_bad
)
endlocal
set _Q3=%3X
setlocal EnableDelayedExpansion
if not "!_Q3!"=="X" (
    endlocal
    goto :fl_pos_bad
)
endlocal
set "_HAS2=1"
setlocal EnableDelayedExpansion
if "!_D2!"=="X" (
    endlocal
    goto :fl_pos_empty2
)
endlocal
goto :fl_pos_validate

:fl_pos_empty2
set _Q2=%2X
setlocal EnableDelayedExpansion
if "!_Q2!"=="X" (
    endlocal & set "_HAS2=0"
    goto :fl_pos_validate
)
endlocal
goto :fl_pos_bad

:fl_pos_validate
set "_SDIR="
for /f "usebackq delims=" %%D in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $b=New-Object byte[] 16; $rng=[Security.Cryptography.RandomNumberGenerator]::Create(); try { $rng.GetBytes($b) } finally { $rng.Dispose() }; $hex=([BitConverter]::ToString($b).Replace('-','').ToLowerInvariant()); $d=[IO.Path]::Combine([IO.Path]::GetTempPath(),'x99flash_' + $hex); if([IO.Directory]::Exists($d) -or [IO.File]::Exists($d)){throw 'exists'}; [void][IO.Directory]::CreateDirectory($d); if(([IO.File]::GetAttributes($d) -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'reparse'}; foreach($n in @('-check','--check','-backup','--backup')){ $fs=[IO.File]::Open([IO.Path]::Combine($d,$n),[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None); $fs.Dispose() }; $d } catch {}" 2^>nul`) do set "_SDIR=%%D"
if not defined _SDIR goto :fl_pos_bad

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
if "!_L1!"=="Xrem [P] " goto :fl_layer_a
if "!_L1!"=="Xrem [P]" goto :fl_layer_a
endlocal
goto :fl_layer_b

:fl_layer_a
if defined _L5 goto :fl_layer_a_fail
if not "!_L4!"=="Xrem [3:] " if not "!_L4!"=="Xrem [3:]" goto :fl_layer_a_fail
if not "!_L2:?=$!"=="!_L2!" goto :fl_layer_a_fail
if not "!_L3:?=$!"=="!_L3!" goto :fl_layer_a_fail
set "_T1=!_L2:"=?!"
set "_T2=!_L3:"=?!"
if "!_T1:~-1!"==" " set "_T1=!_T1:~0,-1!"
if "!_T2:~-1!"==" " set "_T2=!_T2:~0,-1!"
set "_OK1=0"
for %%A in (/check -check --check) do (
    if /I "!_T1!"=="Xrem [1:%%A]" set "_OK1=1"
    if /I "!_T1!"=="Xrem [1:?%%A?]" set "_OK1=1"
)
if not "!_OK1!"=="1" goto :fl_layer_a_fail
if "!_T2!"=="Xrem [2:]" (
    endlocal & rd /s /q "%_SDIR%" >nul 2>&1 & set "CHECK_ONLY=1" & set "DO_CHECK_BACKUP=0" & set "NONINTERACTIVE=1" & set "ARG_BAD=0"
    goto :fl_args_checked
)
set "_OK2=0"
for %%B in (/backup -backup --backup) do (
    if /I "!_T2!"=="Xrem [2:%%B]" set "_OK2=1"
    if /I "!_T2!"=="Xrem [2:?%%B?]" set "_OK2=1"
)
if "!_OK2!"=="1" (
    endlocal & rd /s /q "%_SDIR%" >nul 2>&1 & set "CHECK_ONLY=1" & set "DO_CHECK_BACKUP=1" & set "NONINTERACTIVE=1" & set "ARG_BAD=0"
    goto :fl_args_checked
)
:fl_layer_a_fail
endlocal
rd /s /q "%_SDIR%" >nul 2>&1
goto :fl_pos_bad

:fl_layer_b
rem Layer B (cmd.exe /q fallback): verbatim `\\?\` SearchPathW blocks `..`, trailing `.`, and ADS spoofing.
set "_VS=\\?\%_SDIR%"
set "_M1=%~$_VS:1"
set "_M2=%~$_VS:2"
rd /s /q "%_SDIR%" >nul 2>&1
setlocal EnableDelayedExpansion
set "_CAND1="
if /I "!_M1!"=="!_VS!\-check" set "_CAND1=-check"
if /I "!_M1!"=="!_VS!\--check" set "_CAND1=--check"
if not defined _CAND1 (
    endlocal
    goto :fl_pos_bad
)
if "!_HAS2!"=="0" (
    for %%U in ("!_CAND1!") do endlocal & set "_EXP1=%%~U"
    set _R1=%1X
    setlocal EnableDelayedExpansion
    if not "!_R1:?=$!"=="!_R1!" (
        endlocal
        goto :fl_pos_bad
    )
    set "_R1Q=!_R1:"=?!"
    set "_OK1=0"
    if /I "!_R1Q!"=="!_EXP1!X" set "_OK1=1"
    if /I "!_R1Q!"=="?!_EXP1!?X" set "_OK1=1"
    if "!_OK1!"=="1" (
        endlocal & set "CHECK_ONLY=1" & set "DO_CHECK_BACKUP=0" & set "NONINTERACTIVE=1" & set "ARG_BAD=0"
        goto :fl_args_checked
    )
    endlocal
    goto :fl_pos_bad
)
set "_CAND2="
if /I "!_M2!"=="!_VS!\-backup" set "_CAND2=-backup"
if /I "!_M2!"=="!_VS!\--backup" set "_CAND2=--backup"
if not defined _CAND2 (
    endlocal
    goto :fl_pos_bad
)
for /f "tokens=1,2 delims=|" %%U in ("!_CAND1!|!_CAND2!") do endlocal & set "_EXP1=%%U" & set "_EXP2=%%V"
set _R1=%1X
set _R2=%2X
setlocal EnableDelayedExpansion
if not "!_R1:?=$!"=="!_R1!" (
    endlocal
    goto :fl_pos_bad
)
if not "!_R2:?=$!"=="!_R2!" (
    endlocal
    goto :fl_pos_bad
)
set "_R1Q=!_R1:"=?!"
set "_R2Q=!_R2:"=?!"
set "_OK1=0"
set "_OK2=0"
if /I "!_R1Q!"=="!_EXP1!X" set "_OK1=1"
if /I "!_R1Q!"=="?!_EXP1!?X" set "_OK1=1"
if /I "!_R2Q!"=="!_EXP2!X" set "_OK2=1"
if /I "!_R2Q!"=="?!_EXP2!?X" set "_OK2=1"
if "!_OK1!"=="1" if "!_OK2!"=="1" (
    endlocal & set "CHECK_ONLY=1" & set "DO_CHECK_BACKUP=1" & set "NONINTERACTIVE=1" & set "ARG_BAD=0"
    goto :fl_args_checked
)
endlocal

:fl_pos_bad
set "CHECK_ONLY=0"
set "DO_CHECK_BACKUP=0"
set "NONINTERACTIVE=1"
set "ARG_BAD=1"

:fl_args_checked
if "%ARG_BAD%"=="1" (
    echo [ERROR] Недопустимые аргументы командной строки!
    echo         Invalid command-line arguments. Usage: flash.bat [/check [/backup]]
    if "%IN_ONE_SHOT%"=="1" exit 1
    exit /b 1
)

rem SEC-033: Derive WORK_DIR exclusively from %~dp0 (NEVER shadowed %CD% env var!)
set "WORK_DIR=%~dp0"
set "WORK_DIR_TRIM=%WORK_DIR%"
if "%WORK_DIR_TRIM:~-1%"=="\" set "WORK_DIR_TRIM=%WORK_DIR_TRIM:~0,-1%"
pushd "%WORK_DIR%" >nul 2>&1
set "DIR_ERR=%errorlevel%"
if not "%DIR_ERR%"=="0" (
    echo [ERROR] Не удалось перейти в каталог скрипта!
    echo         Failed to switch to script directory!
    if "%NONINTERACTIVE%"=="1" exit /b 1
    pause
    exit /b 1
)

echo ============================================================================
echo   HUANANZHI X99-TF (GHX99015) - Modded BIOS v2.4.2 Flasher (Intel FPT)
echo ============================================================================
echo.

"%SystemRoot%\System32\fltmc.exe" >nul 2>&1
set "ADM_ERR=%errorlevel%"
if not "%ADM_ERR%"=="0" (
    echo [ERROR] Запустите flash.bat от имени Администратора!
    echo         Run flash.bat as Administrator!
    echo.
    goto :exit_fail
)

if not exist "%WORK_DIR_TRIM%\tools\fptw64.exe" (
    echo [ERROR] Не найден tools\fptw64.exe!
    echo         tools\fptw64.exe not found! Extract the full ZIP archive first.
    goto :exit_fail
)

:: Safety check #1 (HW-006): Strict SMBIOS vendor + exact board allowlist (fail closed on WMI errors; rejects X99-F8/T8/BD4/QD4/8M-F/TF-Q/MAX/SE/II/2.0/REV/GAMING/clones!)
set "BOARD_CHK="
for /f "usebackq delims=" %%S in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "$errs=@(); $bb=$null; $bi=$null; try { $bb=@(Get-CimInstance Win32_BaseBoard -ErrorAction Stop) | Select-Object -First 1 } catch { $errs += ('BaseBoard: ' + $_.Exception.Message) }; try { $bi=@(Get-CimInstance Win32_BIOS -ErrorAction Stop) | Select-Object -First 1 } catch { $errs += ('BIOS: ' + $_.Exception.Message) }; $mfg=if($null -ne $bb){(([string]$bb.Manufacturer) -replace '\s+',' ').Trim()}else{''}; $prod=if($null -ne $bb){(([string]$bb.Product) -replace '\s+',' ').Trim()}else{''}; $bver=if($null -ne $bi){(([string]$bi.SMBIOSBIOSVersion) -replace '\s+',' ').Trim()}else{''}; $bnam=if($null -ne $bi){(([string]$bi.Name) -replace '\s+',' ').Trim()}else{''}; $fields=@($mfg,$prod,$bver,$bnam); $txt=(($fields | Where-Object { $_ }) -join ' ').Trim(); $bad=$false; $hasVendor=$false; $hasTf=$false; $hasGh=$false; foreach($f in $fields){ if(($f -match '(?<![A-Za-z0-9])X99-TF(?:\s+(?!GHX9901[45]\z)\S|\S)') -or ($f -match '(?<![A-Za-z0-9])X99-TF\s+(?:Q\d*|GAMING|PRO|PLUS|V\d+|MAX|SE|II|REV(?:\s*[A-Za-z0-9.]+)?|2\.0|MINI|ULTRA|EXTREME|D[34]|F\d+|S|T\d+|VER|DELUXE)(?![A-Za-z0-9])') -or ($f -match '(?<![A-Za-z0-9])X99-(?:F8|T8|BD4|QD4|8M-F|AD4|CD4|ZD4|PD4|K9|CH8|RS9|P4)(?![A-Za-z0-9])') -or ($f -match '(?<![A-Za-z0-9])GAMING(?![A-Za-z0-9])')){ $bad=$true }; if($f -match '(?<![A-Za-z0-9])HUANANZHI(?![A-Za-z0-9])'){ $hasVendor=$true }; if($f -match '(?<![A-Za-z0-9])X99-TF(?:\z|\s+GHX9901[45]\z)'){ $hasTf=$true }; if($f -match '(?<![A-Za-z0-9])GHX9901[45](?![A-Za-z0-9])'){ $hasGh=$true } }; $oemRe='\A(?:To be filled(?:\s+by\s+O\.?E\.?M\.?)?|Default string)?\z'; $prodIsOemBlank=($prod -match $oemRe); $prodMatchesTf=($prod -match '\A(?:HUANANZHI\s+)?(?:X99-TF(?:\s+GHX9901[45])?|GHX9901[45])\z'); if(-not $prodIsOemBlank -and -not $prodMatchesTf){ $bad=$true }; $isOemBlank=($mfg -match $oemRe) -and $prodIsOemBlank; $ok=($errs.Count -eq 0) -and ($null -ne $bb) -and ($null -ne $bi) -and (-not $bad) -and (($hasVendor -and ($hasTf -or $hasGh)) -or ($isOemBlank -and $hasGh)); $re='[\r\n\x22\x25\x26\x21\x28\x29\x3C\x3E\x5E\x7C]'; if($ok){ 'OK' } elseif($txt -and $errs.Count -gt 0){ 'WMI_ERROR: ' + ($txt -replace $re,'_').Trim() + ' [WMI: ' + (($errs -join '; ') -replace $re,'_').Trim() + ']' } elseif($errs.Count -gt 0){ 'WMI_ERROR: ' + (($errs -join '; ') -replace $re,'_').Trim() } elseif($txt){ 'MISMATCH: ' + ($txt -replace $re,'_').Trim() } else { 'UNKNOWN (empty SMBIOS)' }" 2^>nul`) do set "BOARD_CHK=%%S"
if not defined BOARD_CHK set "BOARD_CHK=UNKNOWN (PowerShell/WMI unavailable)"
setlocal EnableDelayedExpansion
if "!BOARD_CHK!"=="OK" (
    endlocal
    goto :check_bitlocker
)
endlocal
echo [WARN] Плата по SMBIOS не распознана как HUANANZHI X99-TF ^(GHX99014/GHX99015^)!
echo        SMBIOS board was NOT verified as genuine HUANANZHI X99-TF ^(GHX99014/GHX99015^)!
call :safe_echo "       Обнаружено / Detected: " BOARD_CHK
if "%CHECK_ONLY%"=="1" goto :check_bitlocker
echo        Прошивка чужой платы ^(X99-TF-Q / F8 / T8 / BD4 / QD4 / 8M-F / MAX / SE / II / 2.0 / REV / GAMING / D4 / клоны^) приведёт к кирпичу!
echo        Flashing an incompatible board ^(X99-TF-Q / F8 / T8 / BD4 / QD4 / 8M-F / MAX / SE / II / 2.0 / REV / GAMING / D4 / clones^) WILL BRICK IT!
set "FORCE_BRD="
set /p "FORCE_BRD=Вы на 100%% уверены, что это X99-TF? Введите X99TF / Type X99TF to continue: "
setlocal EnableDelayedExpansion
if /I not "!FORCE_BRD!"=="X99TF" (
    endlocal
    echo Прошивка отменена ради безопасности. / Flashing aborted for safety.
    goto :exit_fail
)
endlocal
echo.

:check_bitlocker
:: Safety check #2 (HW-007): BitLocker protection check across ALL fixed volumes incl. locked (IsReady=False) & unlettered volumes (fail-closed to UNKNOWN, NEVER fails open to OFF!)
set "BL_STATE=UNKNOWN"
for /f "usebackq delims=" %%L in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $d=if($env:SYS_DRIVE){$env:SYS_DRIVE.Trim()}else{'C:'}; if($d -notmatch '\A[A-Za-z]:\z'){throw 'invalid drive'}; $drives=New-Object System.Collections.Generic.List[string]; $drives.Add($d); $enumErr=$false; try { foreach($di in [IO.DriveInfo]::GetDrives()){ if($di.DriveType -ne [IO.DriveType]::Fixed){continue}; $dl=$di.Name.Substring(0,2); if($dl -match '\A[A-Za-z]:\z' -and -not ($drives -contains $dl)){$drives.Add($dl)} } } catch { $enumErr=$true }; $hasBl=[bool](Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue); function EvalBl([object[]]$vs,[bool]$wmi){ if($null -eq $vs -or $vs.Count -eq 0){return 'NONE'}; $on=$false; $off=$false; $unk=$false; foreach($v in $vs){ if($null -eq $v -or -not $v.PSObject.Properties['ProtectionStatus']){$unk=$true; continue}; $p=$v.ProtectionStatus; if($null -eq $p -or ($p -is [Array])){$unk=$true; continue}; if($wmi){ if($p -eq 1 -or [string]$p -eq '1'){$on=$true} elseif($p -eq 0 -or [string]$p -eq '0'){$off=$true} else{$unk=$true} } else { if($p -eq 'On' -or ($p -isnot [bool] -and ($p -eq 1 -or [string]$p -eq '1'))){$on=$true} elseif($p -eq 'Off' -or ($p -isnot [bool] -and ($p -eq 0 -or [string]$p -eq '0'))){$off=$true} else{$unk=$true} } }; if($on){return 'ON'}; if($unk){return 'UNKNOWN'}; if($off){return 'OFF'}; return 'UNKNOWN' }; $final='OFF'; foreach($x in $drives){ $cSt='NONE'; if($hasBl){ try { $va=@(Get-BitLockerVolume -MountPoint $x -ErrorAction Stop); $cSt=EvalBl $va $false } catch { $cSt='ERR' } }; if($cSt -eq 'ON'){$final='ON'; break}; if($cSt -eq 'UNKNOWN'){$final='UNKNOWN'; continue}; $wSt='NONE'; try { $wa=@(Get-CimInstance -Namespace 'root\CIMV2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -Filter ('DriveLetter=' + [char]39 + $x + [char]39) -ErrorAction Stop); $wSt=EvalBl $wa $true } catch { $wSt='ERR' }; if($wSt -eq 'ON'){$final='ON'; break}; if($wSt -eq 'UNKNOWN'){$final='UNKNOWN'; continue}; $st=if($wSt -eq 'OFF'){'OFF'} elseif($cSt -eq 'OFF'){'OFF'} else{'UNKNOWN'}; if($st -ne 'OFF'){$final='UNKNOWN'} }; if($final -ne 'ON'){ if($hasBl){ try { $allBl=@(Get-BitLockerVolume -ErrorAction Stop | Where-Object { $null -ne $_ -and (-not $_.PSObject.Properties['VolumeType'] -or [string]$_.VolumeType -ne 'Removable') }); $sBl=EvalBl $allBl $false; if($sBl -eq 'ON'){$final='ON'} elseif($sBl -eq 'UNKNOWN'){$final='UNKNOWN'} } catch {} }; if($final -ne 'ON'){ try { $allWmi=@(Get-CimInstance -Namespace 'root\CIMV2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -ErrorAction Stop); $sWmi=EvalBl $allWmi $true; if($sWmi -eq 'ON'){$final='ON'} elseif($sWmi -eq 'UNKNOWN'){$final='UNKNOWN'} } catch {} } }; if($final -eq 'OFF' -and $enumErr){$final='UNKNOWN'}; $final } catch {'UNKNOWN'}" 2^>nul`) do set "BL_STATE=%%L"
if not defined BL_STATE set "BL_STATE=UNKNOWN"
call :warn_bitlocker
if "%CHECK_ONLY%"=="1" goto :diag_only

echo Выберите действие / стартовый профиль ^(в v2.4 андервольт, Ring, ядра, ОЗУ, MRRS и лимиты
echo можно в любой момент менять прямо в меню BIOS с сохранением по F10^):
echo Select action / starting profile ^(all OC/RAM/MRRS knobs remain live-editable via F10^):
echo.
echo   [0] Diagnostics ^& Backup Only ^(Read-Only / Zero Flash^)
echo                         ^(Только диагностика SMBIOS/HVCI/BitLocker/GPT/SHA256/FPT -i и бэкап; БЕЗ прошивки!^)
echo   [1] Safe Stock      - 0/0 mV, динамический Ring, C-States ON, IMC/MRRS Auto
echo                         ^(максимальная стабильность; лучший выбор для Xeon v4^)
echo                         ^(max stability; best choice for Xeon E5 v4^)
echo   [2] Performance OC  - -50/-40 mV, лок Ring на макс., C-States OFF, IMC,
echo                         MRRS 2048 B, PCH Clock Gating OFF, USB Precondition, MemTest OFF,
echo                         EET OFF ^(0x13A9^), ALT_EPB Perf, Pwr/Perf Sw OFF, PkgC Lat Neg OFF,
echo                         DRAM VR Phase Shed OFF, USB BTCG OFF, Port 60/64 OFF,
echo                         v2.4: APIC Phys, xHCI Smart Auto, PERF_P_LIMIT OFF, Workload I/O, FIVR Eff OFF
echo                         ^(РЕКОМЕНДУЕТСЯ для Xeon E5 v3; ОЗУ и tREFI в Auto;
echo                          Clear CMOS откатывает в Safe Stock — при откате EET 0x13A9 нужен
echo                          полный холодный AC-цикл с обесточиванием БП на 10 сек!^)
echo                         ^(Recommended for Xeon v3; reverting EET 0x13A9 / JCMOS requires 10s AC PSU off!^)
echo.
set "PCHOICE="
set /p "PCHOICE=Введите номер [0-2] / Enter option [0-2]: "

setlocal EnableDelayedExpansion
if "!PCHOICE!"=="0" (
    endlocal
    goto :diag_only
)
if "!PCHOICE!"=="1" (
    endlocal
    goto :prof1
)
if "!PCHOICE!"=="2" (
    endlocal
    goto :prof2
)
endlocal
echo [ERROR] Неверный выбор профиля. / Invalid profile selection.
goto :exit_fail

:prof1
set "PDIR=01_Safe_Stock"
set "PTAG=SafeStock"
set "PDESC=Safe Stock (0/0 mV, Dynamic Ring, C-States ON, IMC/RAM Auto, All Cores)"
goto :pick_mode

:prof2
set "PDIR=02_Performance_OC"
set "PTAG=PerfOC"
set "PDESC=Performance OC v2.4 (-50/-40 mV, Ring Lock, C-States OFF, MRRS 2048B, V4.7+V4.8: EET/PwrPerf/LatNeg/PhaseShed/BTCG/Port6064/PERF_P_LIMIT/FIVR-Eff OFF, APIC Phys, xHCI Smart Auto, Workload I/O, ALT_EPB=Perf)"
goto :pick_mode

:pick_mode
echo.
echo Выберите режим загрузки ^(память в Auto, SmartFan V3 + S3 Fix включен^):
echo Select boot mode ^(RAM Auto, SmartFan V3 + S3 Fix enabled^):
echo   [1] Legacy CSM          ^(TPM=OFF, SecureBoot=OFF, CSM=ON,  Above4G=OFF, ReBAR=0^)
echo   [2] UEFI + Secure Boot  ^(TPM=OFF, SecureBoot=ON,  CSM=OFF, Above4G=ON,  ReBAR=0x20^)
echo   [3] Full UEFI+SB+TPM2.0 ^(TPM=ON,  SecureBoot=ON,  CSM=OFF, Above4G=ON,  ReBAR=0x20; physical LPC TPM required — X99/C612 has NO fTPM!^)
echo.
echo ВНИМАНИЕ: Пункты Secure Boot и TPM в меню BIOS скрыты - выбирайте нужный
echo           режим здесь. На X99/C612 НЕТ встроенного fTPM: режим [3] требует
echo           физический 10-пин LPC-модуль TPM 2.0 ^(JLPC1/DEBUG1^); без модуля выбирайте [2].
echo           В UEFI-сборках вшиты ключи MS 2011+2023, dbx ^(443^) и чистый Community PK ^(0 PKfail^).
echo NOTE: Secure Boot and TPM menus are hidden in BIOS - choose mode here.
echo       X99/C612 has NO built-in fTPM: mode [3] requires a physical 10-pin LPC TPM 2.0 module.
echo.
set "MCHOICE="
set /p "MCHOICE=Введите номер режима [1-3] / Enter boot mode [1-3]: "

setlocal EnableDelayedExpansion
if "!MCHOICE!"=="1" (
    endlocal
    goto :mode1
)
if "!MCHOICE!"=="2" (
    endlocal
    goto :mode2
)
if "!MCHOICE!"=="3" (
    endlocal
    goto :mode3
)
endlocal
echo [ERROR] Неверный выбор режима. / Invalid boot mode selection.
goto :exit_fail

:mode1
set "MTAG=1_Legacy"
set "MDESC=Legacy CSM + No SecureBoot + No TPM (ReBAR can be enabled later in UEFI OS)"
set "IS_UEFI_MODE=0"
goto :check_file

:mode2
set "MTAG=2_UEFI_SB"
set "MDESC=Pure UEFI + ReBAR (0x20) + Secure Boot ON (2011+2023, no PKfail) + TPM OFF"
set "IS_UEFI_MODE=1"
goto :check_file

:mode3
set "MTAG=3_UEFI_SB_TPM"
set "MDESC=Pure UEFI + ReBAR (0x20) + Secure Boot ON (2011+2023, no PKfail) + Physical LPC TPM 2.0 ON"
set "IS_UEFI_MODE=1"
goto :check_file

:check_file
:: Safety check #3 (HW-009): Gate Pure UEFI/SB images on Legacy/MBR or unconfirmed hosts with :check_os_disk_style + explicit UEFI_OK token
set "LEGACY_WARN=0"
if not "%IS_UEFI_MODE%"=="1" goto :check_bin
call :probe_fw_type
call :check_os_disk_style
if /I not "%FW_TYPE%"=="UEFI" set "LEGACY_WARN=1"
if /I not "%OS_DISK_STYLE%"=="GPT" set "LEGACY_WARN=1"
if "%LEGACY_WARN%"=="1" (
    call :warn_legacy_uefi
    echo.
    set "UEFI_CONFIRM="
    set /p "UEFI_CONFIRM=Вы уверены, что система готова к Pure UEFI/GPT ^(%FW_DISK_SUMMARY%^)? Введите UEFI_OK / Type UEFI_OK: "
    setlocal EnableDelayedExpansion
    if /I not "!UEFI_CONFIRM!"=="UEFI_OK" (
        endlocal
        echo Прошивка отменена ради безопасности ^(Legacy/MBR + %MTAG%^). / Aborted for safety ^(Legacy/MBR + %MTAG%^).
        goto :exit_fail
    )
    endlocal
)

:check_bin
set "BIN_PATH=%PDIR%\%MTAG%\X99TF_GHX99015_%PTAG%_%MTAG%_8MB_FPT.bin"
set "BIN_ABS=%WORK_DIR_TRIM%\%BIN_PATH%"
set "BIN_REL_POSIX=%PDIR%/%MTAG%/X99TF_GHX99015_%PTAG%_%MTAG%_8MB_FPT.bin"
if not exist "%BIN_ABS%" (
    call :safe_echo "[ERROR] Файл не найден / File not found: " BIN_PATH
    goto :exit_fail
)

set "BIN_SIZE="
for %%A in ("%BIN_ABS%") do set "BIN_SIZE=%%~zA"
if not "%BIN_SIZE%"=="8388608" (
    echo [ERROR] Неверный размер файла %BIN_SIZE% байт ^(ожидалось 8388608^).
    echo         Invalid ROM size %BIN_SIZE% bytes ^(expected 8388608^).
    goto :exit_fail
)

:: Safety check #4: Mandatory strict SHA-256 verification against SHA256SUMS.txt (zero unverified bypasses!)
if not exist "%WORK_DIR_TRIM%\SHA256SUMS.txt" (
    echo.
    echo [ERROR] Файл SHA256SUMS.txt отсутствует! Прошивка без проверки SHA-256 запрещена!
    echo         SHA256SUMS.txt is missing! Unverified flashing without SHA-256 is blocked.
    goto :exit_fail
)
call :verify_sha256
if not "%SHA_CHK%"=="OK" (
    call :print_sha_error
    goto :exit_fail
)
echo [OK] SHA-256 прошивки подтверждён по SHA256SUMS.txt.

:step1_fpt
echo.
echo [1/4] Проверка подлинности Intel FPT и SPI-флешки...
call :verify_fpt_tools
if not "%FPT_PIN_CHK%"=="OK" (
    call :safe_echo "[ERROR] Проверка SHA-256 утилит tools\fptw64.exe/DLL не пройдена: " FPT_PIN_CHK
    echo         Pinned SHA-256 check failed for tools\fptw64.exe / companion DLLs! Flashing aborted.
    goto :exit_fail
)
call :run_fpt INFO
if not "%FPT_RC%"=="0" (
    if "%FPT_RC%"=="107" (
        echo [ERROR] Другой экземпляр прошивальщика уже активен ^(Global\X99TF_SPI_Flash_Lock занят^)!
        echo         Another SPI flash/dump instance is already running ^(Global\X99TF_SPI_Flash_Lock busy^)!
    ) else (
        echo [ERROR] fptw64.exe -i завершился с ошибкой %FPT_RC%. Прошивка отменена.
        echo         On Windows 11 24H2+, temporarily disable Core Isolation / HVCI ^& VulnerableDriverBlocklist.
    )
    goto :exit_fail
)

call :capture_spi_backups
if not "%BAK_OK%"=="1" goto :exit_fail

set "BACKUP_FILE=%BACKUP_BIOS%"
set "BACKUP_DESC=Регион BIOS 8 МБ (8388608 байт, _FVH OK, восстанавливается из Windows FPT)"
if "%HAS_FULL_BACKUP%"=="1" (
    set "BACKUP_DESC=8 МБ BIOS (Windows FPT, _FVH OK) + 16 МБ полный дамп (CH341A, FD+_FVH OK)"
)
set "RESTORE_CMD=pushd tools; .\fptw64.exe -bios -f ..\%BACKUP_BIOS_REL%; if ($LASTEXITCODE -eq 0) { .\fptw64.exe -bios -verify ..\%BACKUP_BIOS_REL% }; popd"

echo.
echo [OK] Резервные копии успешно созданы / Backups created:
call :safe_echo "     8 MB (Windows FPT) : " BACKUP_BIOS
call :safe_echo "     8 MB SHA-256       : " BACKUP_BIOS_SHA
if "%HAS_FULL_BACKUP%"=="1" (
    call :safe_echo "     16 MB (CH341A)     : " BACKUP_FULL
    call :safe_echo "     16 MB SHA-256      : " BACKUP_FULL_SHA
)
call :safe_echo "     Тип / Type         : " BACKUP_DESC
call :safe_echo "     Восстановление PS  : " RESTORE_CMD

echo.
echo ============================================================================
echo   ПЕРЕД ПРОШИВКОЙ ПРОВЕРЬТЕ И ПЕРЕНЕСИТЕ БЭКАП! / VERIFY ^& COPY BACKUP!
call :safe_echo "     Файл прошивки : " BIN_PATH
call :safe_echo "     Профиль       : " PDESC
call :safe_echo "     Режим         : " MDESC
call :safe_echo "     8 MB бэкап    : " BACKUP_BIOS
if "%HAS_FULL_BACKUP%"=="1" call :safe_echo "     16 MB бэкап   : " BACKUP_FULL
echo ============================================================================
echo   1. Перенесите/скопируйте бэкап ^(и .sha256^) на флешку / в облако / на другой ПК.
echo      Copy your backup ^(and .sha256^) to USB / cloud / another PC before continuing.
echo   2. НЕ выключайте ПК во время прошивки! / DO NOT power off during flashing!
call :warn_bitlocker
if "%LEGACY_WARN%"=="1" call :warn_legacy_uefi
echo.
set "CONFIRM="
set /p "CONFIRM=Бэкап сохранён отдельно и вы готовы шить? Введите YES / Type YES to flash: "
setlocal EnableDelayedExpansion
if /I not "!CONFIRM!"=="YES" (
    endlocal
    echo Прошивка отменена пользователем. Бэкап оставлен в:
    call :safe_echo "  " BACKUP_BIOS
    goto :exit_ok
)
endlocal

:: Fail-closed BitLocker confirmation gate: BOTH ON and UNKNOWN require explicit BITLOCKER_OK!
if /I not "%BL_STATE%"=="OFF" (
    echo.
    if /I "%BL_STATE%"=="ON" (
        echo [WARN] На одном из фиксированных дисков активен BitLocker!
        echo        BitLocker is ACTIVE on a fixed drive! Flashing UEFI/TPM/Secure Boot can trigger Recovery Key lock!
    ) else (
        call :safe_echo "[WARN] Статус BitLocker не подтверждён как OFF: BL_STATE=" BL_STATE
        echo        BitLocker status could NOT be verified as OFF ^(UNKNOWN^)! Flashing may trigger Recovery Key lock!
    )
    set "BL_CONFIRM="
    set /p "BL_CONFIRM=Ключ восстановления BitLocker сохранён? Введите BITLOCKER_OK / Type BITLOCKER_OK: "
    setlocal EnableDelayedExpansion
    if /I not "!BL_CONFIRM!"=="BITLOCKER_OK" (
        endlocal
        echo Прошивка отменена из-за статуса BitLocker ^(%BL_STATE%^). / Aborted due to BitLocker status ^(%BL_STATE%^).
        goto :exit_fail
    )
    endlocal
)

:: Close TOCTOU window: re-verify FPT pins, ROM size, and SHA-256 immediately before flashing
call :verify_fpt_tools
if not "%FPT_PIN_CHK%"=="OK" (
    call :safe_echo "[ERROR] Повторная проверка SHA-256 tools\fptw64.exe/DLL перед записью НЕ пройдена: " FPT_PIN_CHK
    goto :exit_fail
)
if not exist "%BIN_ABS%" (
    call :safe_echo "[ERROR] Файл прошивки исчез перед записью: " BIN_PATH
    goto :exit_fail
)
set "BIN_SIZE="
for %%A in ("%BIN_ABS%") do set "BIN_SIZE=%%~zA"
if not "%BIN_SIZE%"=="8388608" (
    echo [ERROR] Размер файла прошивки изменился ^(%BIN_SIZE% байт, ожидалось 8388608^)! Прошивка отменена.
    goto :exit_fail
)
call :verify_sha256
if not "%SHA_CHK%"=="OK" (
    echo [ERROR] Повторная проверка SHA-256 перед прошивкой НЕ пройдена!
    call :print_sha_error
    goto :exit_fail
)
echo [OK] Повторная проверка SHA-256 перед записью пройдена.

:step3_flash
echo.
call :safe_echo "[3/4] Прошивка (только 8 МБ BIOS-регион): " BIN_PATH
call :run_fpt FLASH
if not "%FPT_RC%"=="0" (
    if "%FPT_RC%"=="107" (
        echo [ERROR] Global\X99TF_SPI_Flash_Lock занят другим процессом! Прошивка отменена.
    ) else (
        echo [ERROR] Ошибка во время прошивки ^(код %FPT_RC%^)! НЕ перезагружайте ПК! / DO NOT REBOOT!
        echo         Повторите прошивку или восстановите 8 МБ бэкап, пока Windows запущена ^(PowerShell^):
        call :safe_echo "         " RESTORE_CMD
    )
    goto :exit_fail
)

echo.
echo [4/4] Контрольная верификация прошитого BIOS...
call :run_fpt VERIFY
if not "%FPT_RC%"=="0" (
    echo [ERROR] Верификация не пройдена ^(код %FPT_RC%^)! НЕ перезагружайте ПК, прошейте заново! / DO NOT REBOOT!
    echo         Команда восстановления 8 МБ бэкапа ^(PowerShell^):
    call :safe_echo "         " RESTORE_CMD
    goto :exit_fail
)

echo.
echo ============================================================================
echo   ГОТОВО! Прошивка и верификация прошли на 100%%! / DONE! 100%% VERIFIED!
call :safe_echo "  8 MB бэкап (FPT) : " BACKUP_BIOS
call :safe_echo "  8 MB SHA-256     : " BACKUP_BIOS_SHA
if "%HAS_FULL_BACKUP%"=="1" call :safe_echo "  16 MB (CH341A)   : " BACKUP_FULL
call :safe_echo "  Откат (PS 5.1)  : " RESTORE_CMD
echo   Выключите ПК полностью и обесточьте БП на 10 сек ^(холодный AC-цикл^), затем включите.
echo   Power off completely and disconnect PSU AC power for 10s ^(cold AC cycle^), then boot.
echo   Первый запуск и тренировка RAM займут ~15-30 сек.
echo   После прошивки верните VulnerableDriverBlocklist и BitLocker ^(см. README^).
echo   Подсказка: сброс CMOS ^(JCMOS^) безопасно вернёт Safe Stock; при откате EET ^(0x13A9^,
echo   MSR 0x1FC[19] OR-only^) или после JCMOS ОБЯЗАТЕЛЕН холодный AC-цикл БП на 10 сек!
echo   Tip: JCMOS reverts to Safe Stock; reverting EET ^(0x13A9^) ALWAYS needs a 10s PSU AC-off cycle!
echo ============================================================================
goto :exit_ok

:: ============================================================================
:: Read-Only Diagnostics & Backup Mode ([0] or /check) — :step3_flash UNREACHABLE
:: ============================================================================
:diag_only
set "DIAG_FAIL=0"
echo.
echo ============================================================================
echo   [0] РЕЖИМ ДИАГНОСТИКИ И БЭКАПА ^(READ-ONLY / ZERO FLASH^)
echo       DIAGNOSTICS ^& BACKUP ONLY MODE ^(READ-ONLY / ZERO SPI WRITES^)
echo ============================================================================
call :safe_echo "  [1/6] SMBIOS Board      : " BOARD_CHK
setlocal EnableDelayedExpansion
if not "!BOARD_CHK!"=="OK" (
    endlocal & set "DIAG_FAIL=1"
) else (
    endlocal
)
call :check_hvci_blocklist
call :safe_echo "  [2/6] HVCI / Blocklist  : " HVCI_CHK
call :safe_echo "  [3/6] BitLocker Status  : " BL_STATE
call :probe_fw_type
call :check_os_disk_style
call :safe_echo "  [4/6] Firmware / Disk   : " FW_DISK_SUMMARY
call :verify_all_sha256
call :safe_echo "  [5/6] SHA256SUMS.txt    : " ALL_SHA_CHK
setlocal EnableDelayedExpansion
if /I not "!ALL_SHA_CHK:~0,2!"=="OK" (
    endlocal & set "DIAG_FAIL=1"
) else (
    endlocal
)
echo   [6/6] Intel FPT Probe ^(read-only -i^)...
call :verify_fpt_tools
if not "%FPT_PIN_CHK%"=="OK" (
    call :safe_echo "        [ERROR] FPT binary SHA-256 pin mismatch: " FPT_PIN_CHK
    set "FPT_RC=1"
    set "DIAG_FAIL=1"
) else (
    call :run_fpt INFO
)
if "%FPT_RC%"=="0" (
    echo         [OK] fptw64.exe -i succeeded ^(RC=0^).
) else (
    set "DIAG_FAIL=1"
    if "%FPT_RC%"=="107" (
        echo         [WARN] Global\X99TF_SPI_Flash_Lock busy ^(another SPI session active^).
    ) else (
        echo         [WARN] fptw64.exe -i returned exit code %FPT_RC% ^(disable HVCI ^& VulnerableDriverBlocklist temporarily^).
    )
)

set "WANT_BAK=0"
if "%NONINTERACTIVE%"=="1" (
    if "%DO_CHECK_BACKUP%"=="1" (
        if "%FPT_RC%"=="0" (
            set "WANT_BAK=1"
        ) else (
            set "DIAG_FAIL=1"
            echo [ERROR] Запрошенный /backup пропущен из-за ошибки Intel FPT ^(RC=%FPT_RC%^).
        )
    )
) else (
    if "%FPT_RC%"=="0" (
        echo.
        set "BAK_ANS="
        set /p "BAK_ANS=Снять read-only бэкапы SPI 16 МБ + 8 МБ с .sha256? [Y/N] / Capture read-only SPI backups? [Y/N]: "
        setlocal EnableDelayedExpansion
        if /I "!BAK_ANS!"=="Y" (
            endlocal & set "WANT_BAK=1"
        ) else (
            endlocal
        )
    )
)
if not "%WANT_BAK%"=="1" goto :diag_after_bak
call :capture_spi_backups
if "%BAK_OK%"=="1" (
    echo [OK] Read-only бэкапы сохранены / Read-only backups saved:
    call :safe_echo "     8 MB (Windows FPT) : " BACKUP_BIOS
    call :safe_echo "     8 MB SHA-256       : " BACKUP_BIOS_SHA
    if "%HAS_FULL_BACKUP%"=="1" (
        call :safe_echo "     16 MB (CH341A)     : " BACKUP_FULL
        call :safe_echo "     16 MB SHA-256      : " BACKUP_FULL_SHA
    )
) else (
    set "DIAG_FAIL=1"
    echo [WARN] Снятие бэкапов завершилось с ошибкой ^(прошивка НЕ выполнялась^).
)

:diag_after_bak
echo.
if "%DIAG_FAIL%"=="1" (
    echo ============================================================================
    echo   DIAGNOSTICS FAILED — ZERO FLASH PERFORMED ^(READ-ONLY MODE^).
    echo ============================================================================
    goto :exit_fail
)
echo ============================================================================
echo   DIAGNOSTICS COMPLETE — ZERO FLASH PERFORMED ^(READ-ONLY MODE^).
echo ============================================================================
goto :exit_ok

:capture_spi_backups
set "BAK_OK=0"
set "TS="
for /f "usebackq delims=" %%T in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "$b=New-Object byte[] 4; $r=[Security.Cryptography.RandomNumberGenerator]::Create(); try { $r.GetBytes($b) } finally { $r.Dispose() }; (Get-Date -Format 'yyyyMMdd_HHmmss') + '_p' + $PID + '_' + ([BitConverter]::ToString($b).Replace('-','').ToLowerInvariant())" 2^>nul`) do set "TS=%%T"
if not defined TS set "TS=manual_%RANDOM%_%RANDOM%"
set "BACKUP_FULL_REL=backup_full_16MB_%TS%.bin"
set "BACKUP_BIOS_REL=backup_bios_8MB_%TS%.bin"
set "BACKUP_FULL=%WORK_DIR_TRIM%\%BACKUP_FULL_REL%"
set "BACKUP_BIOS=%WORK_DIR_TRIM%\%BACKUP_BIOS_REL%"
set "HAS_FULL_BACKUP=0"
set "FULL_SIZE="
set "BACKUP_FULL_SHA="
set "BACKUP_BIOS_SHA="

echo.
echo [2/4] Снятие резервных копий текущего BIOS ^(16 МБ CH341A + обязательный 8 МБ для Windows FPT^)...
echo       Пробую снять ПОЛНЫЙ 16 МБ дамп ^(FD + ME + BIOS^)...
call :run_fpt DUMP16
if "%FPT_RC%"=="0" if exist "%BACKUP_FULL%" (
    for %%F in ("%BACKUP_FULL%") do set "FULL_SIZE=%%~zF"
)
if defined FULL_SIZE if "%FULL_SIZE%"=="16777216" (
    call :validate_backup_16mb "%BACKUP_FULL_REL%"
    setlocal EnableDelayedExpansion
    if "!FULL_VALID!"=="OK" (
        endlocal
        call :hash_backup "%BACKUP_FULL_REL%" BACKUP_FULL_SHA
        setlocal EnableDelayedExpansion
        if exist "!BACKUP_FULL!.sha256" if /I not "!BACKUP_FULL_SHA!"=="UNKNOWN" if not "!BACKUP_FULL_SHA!"=="" (
            endlocal & set "HAS_FULL_BACKUP=1"
        ) else (
            endlocal
        )
    ) else (
        endlocal
    )
)
if "%HAS_FULL_BACKUP%"=="0" (
    if exist "%BACKUP_FULL%" del /f /q "%BACKUP_FULL%" >nul 2>&1
    if exist "%BACKUP_FULL%.sha256" del /f /q "%BACKUP_FULL%.sha256" >nul 2>&1
    set "BACKUP_FULL_SHA="
    echo [WARN] Полный 16 МБ дамп не разрешён платой или не прошёл валидацию FD/_FVH/SHA-256 — продолжаю со снятием 8 МБ BIOS.
)

echo       Снимаю обязательный 8 МБ регион BIOS ^(восстанавливаемый из Windows через FPT^)...
call :run_fpt DUMP8
if not "%FPT_RC%"=="0" (
    if exist "%BACKUP_BIOS%" del /f /q "%BACKUP_BIOS%" >nul 2>&1
    echo [ERROR] Не удалось снять 8 МБ бэкап ^(код %FPT_RC%^)! Прошивка отменена.
    exit /b 1
)

set "BAK_SIZE="
if exist "%BACKUP_BIOS%" for %%B in ("%BACKUP_BIOS%") do set "BAK_SIZE=%%~zB"
if not defined BAK_SIZE set "BAK_SIZE=0"
if not "%BAK_SIZE%"=="8388608" (
    if exist "%BACKUP_BIOS%" del /f /q "%BACKUP_BIOS%" >nul 2>&1
    echo [ERROR] Размер 8 МБ бэкапа некорректный ^(%BAK_SIZE% байт^). Битый файл удалён. Прошивка отменена.
    exit /b 1
)
call :validate_backup_8mb "%BACKUP_BIOS_REL%"
if not "%BAK_VALID%"=="OK" (
    if exist "%BACKUP_BIOS%" del /f /q "%BACKUP_BIOS%" >nul 2>&1
    call :safe_echo "[ERROR] 8 МБ бэкап повреждён или пустой (_FVH/данные): " BAK_VALID
    echo         Corrupt/all-0xFF/all-0x00 8 MB backup deleted. Flashing aborted.
    exit /b 1
)
call :hash_backup "%BACKUP_BIOS_REL%" BACKUP_BIOS_SHA
set "BAK_SHA_OK=0"
if exist "%BACKUP_BIOS%.sha256" if /I not "%BACKUP_BIOS_SHA%"=="UNKNOWN" if not "%BACKUP_BIOS_SHA%"=="" set "BAK_SHA_OK=1"
if not "%BAK_SHA_OK%"=="1" (
    echo [ERROR] Не удалось вычислить или записать SHA-256 ^(.sha256^) для 8 МБ бэкапа! Прошивка отменена.
    echo         Failed to hash or write .sha256 sidecar for 8 MB backup! Flashing aborted.
    exit /b 1
)
set "BAK_OK=1"
exit /b 0

:validate_backup_16mb
set "FULL_VAL_REL=%~1"
set "FULL_VALID=ERR"
for /f "usebackq delims=" %%V in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $fp=[IO.Path]::Combine($env:WORK_DIR_TRIM,$env:FULL_VAL_REL); $fi=Get-Item -LiteralPath $fp -ErrorAction Stop; if($fi.Length -ne 16777216){'BAD:SIZE'; return}; $fs=[IO.File]::OpenRead($fp); try { $fd=New-Object byte[] 4; [void]$fs.Seek(0x10,[IO.SeekOrigin]::Begin); if($fs.Read($fd,0,4) -ne 4){'BAD:EOF_FD'; return}; if([BitConverter]::ToUInt32($fd,0) -ne [uint32]0x0FF0A55A){'BAD:MISSING_FD_SIG'; return}; $sig1=New-Object byte[] 4; [void]$fs.Seek(0x800028,[IO.SeekOrigin]::Begin); if($fs.Read($sig1,0,4) -ne 4){'BAD:EOF1'; return}; $sig2=New-Object byte[] 4; [void]$fs.Seek(0x890028,[IO.SeekOrigin]::Begin); if($fs.Read($sig2,0,4) -ne 4){'BAD:EOF2'; return}; $fvh=[Text.Encoding]::ASCII.GetBytes('_FVH'); for($i=0;$i -lt 4;$i++){ if($sig1[$i] -ne $fvh[$i] -or $sig2[$i] -ne $fvh[$i]){'BAD:MISSING_FVH'; return} }; $buf1=New-Object byte[] 4096; [void]$fs.Seek(0x800048,[IO.SeekOrigin]::Begin); [void]$fs.Read($buf1,0,4096); $buf2=New-Object byte[] 4096; [void]$fs.Seek(0x890048,[IO.SeekOrigin]::Begin); [void]$fs.Read($buf2,0,4096); $ok1=$false; foreach($b in $buf1){ if($b -ne 0 -and $b -ne 255){$ok1=$true; break} }; $ok2=$false; foreach($b in $buf2){ if($b -ne 0 -and $b -ne 255){$ok2=$true; break} }; if(-not $ok1 -or -not $ok2){'BAD:DEGENERATE_BODY'; return}; 'OK' } finally { $fs.Dispose() } } catch { 'BAD:EXCEPTION' }" 2^>nul`) do set "FULL_VALID=%%V"
if not defined FULL_VALID set "FULL_VALID=ERR"
exit /b 0

:validate_backup_8mb
set "BAK_VAL_REL=%~1"
set "BAK_VALID=ERR"
for /f "usebackq delims=" %%V in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $fp=[IO.Path]::Combine($env:WORK_DIR_TRIM,$env:BAK_VAL_REL); $fi=Get-Item -LiteralPath $fp -ErrorAction Stop; if($fi.Length -ne 8388608){'BAD:SIZE'; return}; $fs=[IO.File]::OpenRead($fp); try { $sig1=New-Object byte[] 4; [void]$fs.Seek(0x28,[IO.SeekOrigin]::Begin); if($fs.Read($sig1,0,4) -ne 4){'BAD:EOF1'; return}; $sig2=New-Object byte[] 4; [void]$fs.Seek(0x90028,[IO.SeekOrigin]::Begin); if($fs.Read($sig2,0,4) -ne 4){'BAD:EOF2'; return}; $fvh=[Text.Encoding]::ASCII.GetBytes('_FVH'); for($i=0;$i -lt 4;$i++){ if($sig1[$i] -ne $fvh[$i] -or $sig2[$i] -ne $fvh[$i]){'BAD:MISSING_FVH'; return} }; $buf1=New-Object byte[] 4096; [void]$fs.Seek(0x48,[IO.SeekOrigin]::Begin); [void]$fs.Read($buf1,0,4096); $buf2=New-Object byte[] 4096; [void]$fs.Seek(0x90048,[IO.SeekOrigin]::Begin); [void]$fs.Read($buf2,0,4096); $ok1=$false; foreach($b in $buf1){ if($b -ne 0 -and $b -ne 255){$ok1=$true; break} }; $ok2=$false; foreach($b in $buf2){ if($b -ne 0 -and $b -ne 255){$ok2=$true; break} }; if(-not $ok1 -or -not $ok2){'BAD:DEGENERATE_BODY'; return}; 'OK' } finally { $fs.Dispose() } } catch { 'BAD:EXCEPTION' }" 2^>nul`) do set "BAK_VALID=%%V"
if not defined BAK_VALID set "BAK_VALID=ERR"
exit /b 0

:verify_fpt_tools
set "FPT_PIN_CHK=ERR"
for /f "usebackq delims=" %%P in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $pins=[ordered]@{ 'fparts.txt'='bdfa0e3bcb17185892978d563055ae3e3f2cb3548b080cc7ef78e06b92363c96'; 'fptw64.exe'='b7e942e903f5f6bba84c3e9294edc8cc097c1173ca249a41a4cca1ab9e15a697'; 'idrvdll32e.DLL'='65a34921ede066338d9717ddfa134b54294bb81509d40061d2f4bc441fc392c5'; 'pmxdll32e.DLL'='1882c65036142fee6b89042e2b7bf383aaa8e151b65942f5b74c03ab5cc4e5f9' }; $tdir=[IO.Path]::Combine($env:WORK_DIR_TRIM,'tools'); if(-not (Test-Path -LiteralPath $tdir -PathType Container)){'MISSING_TOOLS_DIR'; return}; $sha=[Security.Cryptography.SHA256]::Create(); try { foreach($k in $pins.Keys){ $fp=[IO.Path]::Combine($tdir,$k); if(-not (Test-Path -LiteralPath $fp -PathType Leaf)){'MISSING:' + $k; return}; $it=Get-Item -LiteralPath $fp -Force -ErrorAction Stop; if(($it.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){'REPARSE:' + $k; return}; $fs=[IO.File]::OpenRead($fp); try { $h=[BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-','').ToLowerInvariant() } finally { $fs.Dispose() }; if($h -cne $pins[$k]){'BAD_SHA256:' + $k; return} } } finally { $sha.Dispose() }; 'OK' } catch { 'ERR' }" 2^>nul`) do set "FPT_PIN_CHK=%%P"
if not defined FPT_PIN_CHK set "FPT_PIN_CHK=ERR"
exit /b 0

:check_hvci_blocklist
set "HVCI_CHK=UNKNOWN"
for /f "usebackq delims=" %%H in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $hReg='OFF'; try { $k=Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -Name Enabled -ErrorAction Stop; if($k.Enabled -eq 1){$hReg='ON'} } catch {}; $hRun='OFF'; try { $dg=Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard -ErrorAction Stop | Select-Object -First 1; if($null -ne $dg -and $dg.SecurityServicesRunning -contains 2){$hRun='ON'} } catch { $hRun='UNKNOWN' }; $bl='DEFAULT_ON'; try { $c=Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Config' -Name VulnerableDriverBlocklistEnable -ErrorAction Stop; if($c.VulnerableDriverBlocklistEnable -eq 0){$bl='OFF'} elseif($c.VulnerableDriverBlocklistEnable -eq 1){$bl='ON'} } catch {}; 'HVCI_Reg=' + $hReg + ', HVCI_Running=' + $hRun + ', VulnerableDriverBlocklist=' + $bl } catch { 'UNKNOWN' }" 2^>nul`) do set "HVCI_CHK=%%H"
if not defined HVCI_CHK set "HVCI_CHK=UNKNOWN"
exit /b 0

:probe_fw_type
set "FW_TYPE=Unknown"
for /f "usebackq delims=" %%F in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "$m='Unknown'; try { $q=[char]34; Add-Type -MemberDefinition ('[DllImport('+$q+'kernel32.dll'+$q+',SetLastError=true)] public static extern bool GetFirmwareType(out uint t);') -Name FwChk -Namespace X99 -ErrorAction Stop; [uint32]$n=0; if([X99.FwChk]::GetFirmwareType([ref]$n)){ if($n -eq 2){$m='UEFI'} elseif($n -eq 1){$m='Legacy'} } } catch {}; if($m -eq 'Unknown' -and $env:firmware_type){ if($env:firmware_type -eq 'UEFI'){$m='UEFI'} elseif($env:firmware_type -eq 'Legacy'){$m='Legacy'} }; if($m -eq 'Unknown' -and (Test-Path -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State')){$m='UEFI'}; $m" 2^>nul`) do set "FW_TYPE=%%F"
if not defined FW_TYPE set "FW_TYPE=Unknown"
exit /b 0

:check_os_disk_style
set "OS_DISK_STYLE=Unknown"
for /f "usebackq delims=" %%G in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $d=if($env:SYS_DRIVE){$env:SYS_DRIVE.Trim()}else{'C:'}; if($d -notmatch '\A[A-Za-z]:\z'){throw 'bad'}; $dl=$d.Substring(0,1); $st='Unknown'; if(Get-Command Get-Partition -ErrorAction SilentlyContinue){ try { $dk=Get-Partition -DriveLetter $dl -ErrorAction Stop | Get-Disk -ErrorAction Stop | Select-Object -First 1; if($null -ne $dk -and $dk.PartitionStyle){ $st=[string]$dk.PartitionStyle } } catch {} }; $st } catch { 'Unknown' }" 2^>nul`) do set "OS_DISK_STYLE=%%G"
if not defined OS_DISK_STYLE set "OS_DISK_STYLE=Unknown"
set "FW_DISK_SUMMARY=FW_TYPE=%FW_TYPE%, OS_DISK=%OS_DISK_STYLE% (%SYS_DRIVE%)"
exit /b 0

:verify_all_sha256
set "ALL_SHA_CHK=ERR"
for /f "usebackq delims=" %%A in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $dir=[IO.Path]::GetFullPath($env:WORK_DIR_TRIM); $dirPfx=$dir.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar; $sf=[IO.Path]::Combine($dir,'SHA256SUMS.txt'); if(-not (Test-Path -LiteralPath $sf -PathType Leaf)){'MISSING_MANIFEST'; return}; $lines=[IO.File]::ReadAllLines($sf); $seen=New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase); $ok=0; $bad=0; $miss=0; $sha=[Security.Cryptography.SHA256]::Create(); try { foreach($l in $lines){ if([string]::IsNullOrWhiteSpace($l)){continue}; if($l -notmatch '\A([0-9a-fA-F]{64})\s+\*(.+)\z'){'BAD_FORMAT'; return}; $exp=$Matches[1].ToLowerInvariant(); $rel=$Matches[2]; if($rel.StartsWith('/') -or $rel.StartsWith('\') -or $rel.Contains(':') -or $rel -match '(?:\A|[\\/])\.\.?(?:[\\/]|\z)'){'UNSAFE_PATH'; return}; $normRel=$rel.Replace('\','/'); if(-not $seen.Add($normRel)){'DUPLICATE'; return}; $fp=[IO.Path]::GetFullPath([IO.Path]::Combine($dir,$rel.Replace('/',[IO.Path]::DirectorySeparatorChar))); if(-not $fp.StartsWith($dirPfx,[StringComparison]::OrdinalIgnoreCase)){'UNSAFE_PATH'; return}; if(-not (Test-Path -LiteralPath $fp -PathType Leaf)){$miss++; continue}; $it=Get-Item -LiteralPath $fp -Force -ErrorAction Stop; if(($it.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){'UNSAFE_PATH'; return}; $fs=[IO.File]::OpenRead($fp); try { $ah=[BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-','').ToLowerInvariant() } finally { $fs.Dispose() }; if($ah -ceq $exp){$ok++} else {$bad++} } } finally { $sha.Dispose() }; if($seen.Count -eq 0){'EMPTY'} elseif($bad -eq 0 -and $miss -eq 0){'OK (' + $ok + '/' + $seen.Count + ' verified)'} else {'FAIL (ok=' + $ok + ', bad=' + $bad + ', missing=' + $miss + ')'} } catch { 'ERR' }" 2^>nul`) do set "ALL_SHA_CHK=%%A"
if not defined ALL_SHA_CHK set "ALL_SHA_CHK=ERR"
exit /b 0

:run_fpt
set "FPT_RC=1"
set "FPT_OP=%~1"
set "FPT_MUTEX_RC=1"
"%PS_EXE%" -NoProfile -InputFormat None -Command "try { $m=New-Object System.Threading.Mutex($false,'Global\X99TF_SPI_Flash_Lock'); $got=$false; try { try { $got=$m.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $got=$true }; if(-not $got){ exit 107 }; exit 0 } finally { if($got){ try { $m.ReleaseMutex() } catch {} }; $m.Dispose() } } catch [System.UnauthorizedAccessException] { exit 107 } catch { exit 107 }" >nul 2>&1
set "FPT_MUTEX_RC=%errorlevel%"
if not "%FPT_MUTEX_RC%"=="0" (
    set "FPT_RC=%FPT_MUTEX_RC%"
    exit /b 0
)
pushd "%WORK_DIR%" >nul 2>&1
if not "%errorlevel%"=="0" (
    echo [ERROR] Не удалось перейти в каталог скрипта!
    exit /b 1
)
pushd tools >nul 2>&1
set "DIR_ERR=%errorlevel%"
if not "%DIR_ERR%"=="0" (
    popd >nul 2>&1
    echo [ERROR] Не удалось перейти в каталог tools!
    exit /b 1
)
"%PS_EXE%" -NoProfile -InputFormat None -Command "try { $m=New-Object System.Threading.Mutex($false,'Global\X99TF_SPI_Flash_Lock'); $got=$false; try { try { $got=$m.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $got=$true }; if(-not $got){ exit 107 }; $op=$env:FPT_OP; $exe=[IO.Path]::Combine($env:WORK_DIR_TRIM,'tools','fptw64.exe'); $tdir=[IO.Path]::Combine($env:WORK_DIR_TRIM,'tools'); $fa=@(); if($op -ieq 'INFO'){ $fa=@('-i') } elseif($op -ieq 'DUMP16'){ $fa=@('-d', ('..' + [IO.Path]::DirectorySeparatorChar + $env:BACKUP_FULL_REL)) } elseif($op -ieq 'DUMP8'){ $fa=@('-bios', '-d', ('..' + [IO.Path]::DirectorySeparatorChar + $env:BACKUP_BIOS_REL)) } elseif($op -ieq 'FLASH'){ $fa=@('-bios', '-f', $env:BIN_ABS) } elseif($op -ieq 'VERIFY'){ $fa=@('-bios', '-verify', $env:BIN_ABS) } else { exit 99 }; $psi=New-Object System.Diagnostics.ProcessStartInfo; $psi.FileName=$exe; $psi.WorkingDirectory=$tdir; $psi.UseShellExecute=$false; $psi.RedirectStandardOutput=$true; $psi.RedirectStandardError=$true; $psi.CreateNoWindow=$true; $qs=[string][char]34; $psi.Arguments=(@($fa | ForEach-Object { if($_ -match '[\s\x22]') { $qs + ($_.Replace($qs,('\'+$qs))) + $qs } else { $_ } }) -join ' '); $p=[System.Diagnostics.Process]::Start($psi); $seT=$p.StandardError.ReadToEndAsync(); $so=$p.StandardOutput.ReadToEnd(); $se=$seT.GetAwaiter().GetResult(); $p.WaitForExit(); if($so){ Write-Output $so.TrimEnd() }; if($se){ [Console]::Error.Write($se) }; $rc=[int]$p.ExitCode; if($op -ieq 'INFO' -and $rc -eq 0){ $all=$so + [Environment]::NewLine + $se; $okChip=($all -match '(?i)(?:C610|C612|Wellsburg|8D44)'); $okSpi=($all -match '(?i)(?:16384\s*KB|131072\s*Kb|MX25L128|0xC22018)'); $okBios=($all -match '(?i)(?:0x0*800000.*0x0*FFFFFF|BIOS\s*Region.*0x0*800000|Flash\s+Descriptor:\s*Valid)'); if(-not $okSpi -and (-not $okChip -or -not $okBios)){ Write-Output '[ERROR] FPT -i did not confirm expected 16 MB SPI / C612 / BIOS region!'; exit 108 } }; exit $rc } finally { if($got){ try { $m.ReleaseMutex() } catch {} }; $m.Dispose() } } catch [System.UnauthorizedAccessException] { exit 107 } catch { Write-Output ('[ERROR] ' + $_.Exception.Message); exit 1 }"
set "FPT_RC=%errorlevel%"
popd >nul 2>&1
popd >nul 2>&1
exit /b 0

:hash_backup
set "BAK_HASH_REL=%~1"
set "_BAK_SHA=UNKNOWN"
for /f "usebackq delims=" %%H in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $dir=$env:WORK_DIR_TRIM; $rel=$env:BAK_HASH_REL; $fp=[IO.Path]::Combine($dir,$rel); $sha=[Security.Cryptography.SHA256]::Create(); try { $fs=[IO.File]::OpenRead($fp); try { $h=[BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-','').ToLowerInvariant() } finally { $fs.Dispose() } } finally { $sha.Dispose() }; [IO.File]::WriteAllText($fp + '.sha256', $h + ' *' + $rel + [Environment]::NewLine, [Text.UTF8Encoding]::new($false)); $h } catch { 'UNKNOWN' }" 2^>nul`) do set "_BAK_SHA=%%H"
if not defined _BAK_SHA set "_BAK_SHA=UNKNOWN"
set "%~2=%_BAK_SHA%"
exit /b 0

:warn_bitlocker
if /I "%BL_STATE%"=="ON" (
    echo.
    call :safe_echo "[WARN] На фиксированном диске включён BitLocker (проверены все диски), системный: " SYS_DRIVE
    echo        BitLocker is ACTIVE on a fixed drive! Suspend BitLocker or back up Recovery Keys
    echo        перед прошивкой BIOS/UEFI/TPM, иначе Windows запросит Recovery Key после ребута!
    echo.
) else if /I not "%BL_STATE%"=="OFF" (
    echo.
    call :safe_echo "[WARN] Не удалось определить статус BitLocker на диске: " SYS_DRIVE
    call :safe_echo "       Статус проверки: " BL_STATE
    echo        Could not verify BitLocker status — confirm manually or save Recovery Keys!
    echo.
)
exit /b 0

:warn_legacy_uefi
echo.
call :safe_echo "[WARN] Режим загрузки или стиль диска НЕ подтверждены как UEFI + GPT: " FW_DISK_SUMMARY
echo        Current Windows boot mode / OS disk style is NOT confirmed as UEFI + GPT!
echo        После прошивки %MTAG% ^(CSM=OFF, Secure Boot=ON^) MBR-диск в Legacy-режиме
echo        не загрузится ^(CsmDxe блокирует CSM при Secure Boot^) — сделайте mbr2gpt или выберите 1_Legacy!
echo        MBR disks will NOT boot under %MTAG% — run mbr2gpt BEFORE flashing or pick 1_Legacy!
exit /b 0

:verify_sha256
set "SHA_CHK=ERR"
for /f "usebackq delims=" %%H in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $dir=$env:WORK_DIR_TRIM; $rel=$env:BIN_REL_POSIX; $bin=$env:BIN_ABS; $sf=[IO.Path]::Combine($dir,'SHA256SUMS.txt'); $m=@(); foreach($l in [IO.File]::ReadAllLines($sf)){ if($l -match '\A([0-9a-fA-F]{64})\s+\*(.+)\z' -and $Matches[2] -ieq $rel){ $m += $Matches[1].ToLowerInvariant() } }; if($m.Count -eq 0){ 'MISSING' } elseif($m.Count -gt 1){ 'DUPLICATE' } else { $sha=[Security.Cryptography.SHA256]::Create(); try { $fs=[IO.File]::OpenRead($bin); try { $ah=[BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-','').ToLowerInvariant() } finally { $fs.Dispose() } } finally { $sha.Dispose() }; if($m[0] -ceq $ah){ 'OK' } else { 'BAD' } } } catch { 'ERR' }" 2^>nul`) do set "SHA_CHK=%%H"
if not defined SHA_CHK set "SHA_CHK=ERR"
exit /b 0

:print_sha_error
if /I "%SHA_CHK%"=="BAD" (
    echo [ERROR] Контрольная сумма не совпадает — файл повреждён!
) else if /I "%SHA_CHK%"=="MISSING" (
    echo [ERROR] Запись для этого файла не найдена в SHA256SUMS.txt!
) else if /I "%SHA_CHK%"=="DUPLICATE" (
    echo [ERROR] Обнаружены дублирующиеся записи в SHA256SUMS.txt — манифест повреждён!
    echo         Duplicate entries detected in SHA256SUMS.txt!
) else (
    echo [ERROR] Ошибка проверки SHA-256!
)
call :safe_echo "        Файл: " BIN_PATH
echo         Статус проверки: %SHA_CHK%. Прошивка отменена.
exit /b 0

:safe_echo
setlocal EnableDelayedExpansion
set "_pfx=%~1"
set "_val=!%~2!"
echo(!_pfx!!_val!
endlocal
exit /b 0

:exit_ok
popd >nul 2>&1
if "%NONINTERACTIVE%"=="1" exit /b 0
pause
exit /b 0

:exit_fail
popd >nul 2>&1
if "%NONINTERACTIVE%"=="1" exit /b 1
pause
exit /b 1

rem ============================================================================
rem Helper: detect top-level one-shot `cmd /c` targeting THIS script (exit 1 vs exit /b 1)
rem NEVER extracts or dispatches CLI arguments from !cmdcmdline!.
rem ============================================================================
:fl_detect_oneshot
setlocal EnableDelayedExpansion
set "_CL=!cmdcmdline!"
if not defined _CL (
    endlocal
    exit /b 0
)
set "_M=!_CL:?=$!"
set "_M=!_M:"=?!"
:fl_dos_tr1
if defined _M if "!_M:~0,1!"==" " (
    set "_M=!_M:~1!"
    goto :fl_dos_tr1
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
:fl_dos_sw
if not defined _M (
    endlocal
    exit /b 0
)
if "!_M:~0,1!"==" " (
    set "_M=!_M:~1!"
    goto :fl_dos_sw
)
if not "!_M:~0,1!"=="/" (
    endlocal
    exit /b 0
)
if /I "!_M:~0,2!"=="/c" (
    set "_CMD=!_M:~2!"
    goto :fl_dos_cmd
)
if /I "!_M:~0,2!"=="/r" (
    set "_CMD=!_M:~2!"
    goto :fl_dos_cmd
)
if /I "!_M:~0,2!"=="/k" (
    endlocal
    exit /b 0
)
if /I "!_M:~0,3!"=="/e:" goto :fl_dos_col
if /I "!_M:~0,3!"=="/f:" goto :fl_dos_col
if /I "!_M:~0,3!"=="/v:" goto :fl_dos_col
if /I "!_M:~0,3!"=="/t:" goto :fl_dos_col
set "_M=!_M:~2!"
goto :fl_dos_sw

:fl_dos_col
set "_M=!_M:~3!"
:fl_dos_col_v
if not defined _M goto :fl_dos_sw
if "!_M:~0,1!"==" " goto :fl_dos_sw
if "!_M:~0,1!"=="/" goto :fl_dos_sw
set "_M=!_M:~1!"
goto :fl_dos_col_v

:fl_dos_cmd
if not defined _CMD (
    endlocal
    exit /b 0
)
if "!_CMD:~0,1!"==" " (
    set "_CMD=!_CMD:~1!"
    goto :fl_dos_cmd
)
if "!_CMD:~0,1!"=="?" set "_CMD=!_CMD:~1!"
:fl_dos_cmd2
if defined _CMD if "!_CMD:~0,1!"==" " (
    set "_CMD=!_CMD:~1!"
    goto :fl_dos_cmd2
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
        call :fl_dos_strlen _T _TL
        call :fl_dos_strlen _R _RL
        set /a "_CLEN=_TL - _RL - 1"
        if !_CLEN! GTR 0 for %%L in (!_CLEN!) do set "_TOK=!_T:~0,%%L!"
    ) else (
        set "_TOK=!_T!"
    )
) else (
    call :fl_dos_tok0 _CMD _TOK
)
if not defined _TOK (
    endlocal
    exit /b 0
)
set "_C=!_TOK:/=\!"
:fl_dos_norm
set "_P=!_C!"
set "_C=!_C:\\=\!"
set "_C=!_C:\.\=\!"
if not "!_C!"=="!_P!" goto :fl_dos_norm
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

:fl_dos_strlen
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

:fl_dos_tok0
set "_SU=!%~1!"
set "%~2="
set "_SUN=0"
set "_SUS=!_SU!"
:fl_dos_t0_loop
if not defined _SUS goto :fl_dos_t0_done
set "_CH=!_SUS:~0,1!"
if "!_CH!"==" " goto :fl_dos_t0_done
if "!_CH!"=="&" goto :fl_dos_t0_done
if "!_CH!"=="|" goto :fl_dos_t0_done
if "!_CH!"==">" goto :fl_dos_t0_done
if "!_CH!"=="<" goto :fl_dos_t0_done
if "!_CH!"=="?" goto :fl_dos_t0_done
set /a "_SUN+=1"
set "_SUS=!_SUS:~1!"
goto :fl_dos_t0_loop
:fl_dos_t0_done
if !_SUN! GTR 0 for %%L in (!_SUN!) do set "%~2=!_SU:~0,%%L!"
exit /b 0
