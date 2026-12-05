@echo off
"%SystemRoot%\System32\chcp.com" 65001 <nul >nul
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "SYS_DRIVE=%SystemDrive%"
if not defined SYS_DRIVE set "SYS_DRIVE=C:"

pushd "%~dp0" >nul 2>&1
set "DIR_ERR=%errorlevel%"
if not "%DIR_ERR%"=="0" (
    echo [ERROR] Не удалось перейти в каталог скрипта!
    echo         Failed to switch to script directory!
    pause
    exit /b 1
)
set "WORK_DIR=%CD%"
set "WORK_DIR_TRIM=%WORK_DIR%"
if "%WORK_DIR_TRIM:~-1%"=="\" set "WORK_DIR_TRIM=%WORK_DIR_TRIM:~0,-1%"

echo ============================================================================
echo   HUANANZHI X99-TF (GHX99015) - Modded BIOS v2.4 Flasher (Intel FPT)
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

if not exist "tools\fptw64.exe" (
    echo [ERROR] Не найден tools\fptw64.exe!
    echo         tools\fptw64.exe not found! Extract the full ZIP archive first.
    goto :exit_fail
)

:: Safety check #1: Strict per-field SMBIOS vendor + board check (synced with X99LiveAudit.psm1; rejects MAX/SE/II/2.0/REV/MINI/ULTRA/EXTREME/Q/GAMING/non-HUANANZHI clones!)
set "BOARD_CHK="
for /f "usebackq delims=" %%S in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "$errs=@(); $bb=$null; $bi=$null; try { $bb=@(Get-CimInstance Win32_BaseBoard -ErrorAction Stop) | Select-Object -First 1 } catch { $errs += ('BaseBoard: ' + $_.Exception.Message) }; try { $bi=@(Get-CimInstance Win32_BIOS -ErrorAction Stop) | Select-Object -First 1 } catch { $errs += ('BIOS: ' + $_.Exception.Message) }; $mfg=(([string]$bb.Manufacturer) -replace '\s+',' ').Trim(); $prod=(([string]$bb.Product) -replace '\s+',' ').Trim(); $bver=(([string]$bi.SMBIOSBIOSVersion) -replace '\s+',' ').Trim(); $bnam=(([string]$bi.Name) -replace '\s+',' ').Trim(); $fields=@($mfg,$prod,$bver,$bnam); $txt=(($fields | Where-Object { $_ }) -join ' ').Trim(); $bad=$false; $hasVendor=$false; $hasTf=$false; $hasGh=$false; foreach($f in $fields){ if(($f -match '(?<![A-Za-z0-9])X99-TF(?:[-_/.+][A-Za-z0-9]|[A-Za-z0-9]|\s*\()') -or ($f -match '(?<![A-Za-z0-9])X99-TF\s+(?:Q\d*|GAMING|PRO|PLUS|V\d+|MAX|SE|II|REV(?:\s*[A-Za-z0-9.]+)?|2\.0|MINI|ULTRA|EXTREME|D[34]|F\d+|S)(?![A-Za-z0-9])') -or ($f -match '(?<![A-Za-z0-9])GAMING(?![A-Za-z0-9])')){ $bad=$true }; if($f -match '(?<![A-Za-z0-9])HUANANZHI(?![A-Za-z0-9])'){ $hasVendor=$true }; if($f -match '(?<![A-Za-z0-9])X99-TF(?![A-Za-z0-9_/.+\-(])'){ $hasTf=$true }; if($f -match '(?<![A-Za-z0-9])GHX9901[45](?![A-Za-z0-9])'){ $hasGh=$true } }; $oemRe='\A(?:To be filled(?:\s+by\s+O\.?E\.?M\.?)?|Default string)?\z'; $isOemBlank=($mfg -match $oemRe) -and ($prod -match $oemRe); $ok=(-not $bad) -and (($hasVendor -and ($hasTf -or $hasGh)) -or ($isOemBlank -and $hasGh)); $re='[\r\n\x22\x25\x26\x21\x28\x29\x3C\x3E\x5E\x7C]'; if($ok){ 'OK' } elseif($txt -and $errs.Count -gt 0){ 'MISMATCH: ' + ($txt -replace $re,'_').Trim() + ' [WMI: ' + (($errs -join '; ') -replace $re,'_').Trim() + ']' } elseif($txt){ 'MISMATCH: ' + ($txt -replace $re,'_').Trim() } elseif($errs.Count -gt 0){ 'WMI_ERROR: ' + (($errs -join '; ') -replace $re,'_').Trim() } else { 'UNKNOWN (empty SMBIOS)' }" 2^>nul`) do set "BOARD_CHK=%%S"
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
echo        Прошивка чужой платы ^(X99-TF-Q / MAX / SE / II / 2.0 / REV / GAMING / клоны^) приведёт к кирпичу!
echo        Flashing an incompatible board ^(X99-TF-Q / MAX / SE / II / 2.0 / REV / GAMING / clones^) WILL BRICK IT!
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
:: Safety check #2: BitLocker protection check across ALL ready fixed drives (strict scalar fail-closed to UNKNOWN, NEVER fails open to OFF!)
set "BL_STATE=UNKNOWN"
for /f "usebackq delims=" %%L in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $d=if($env:SYS_DRIVE){$env:SYS_DRIVE.Trim()}else{'C:'}; if($d -notmatch '\A[A-Za-z]:\z'){throw 'invalid drive'}; $drives=New-Object System.Collections.Generic.List[string]; $drives.Add($d); $enumErr=$false; try { foreach($di in [IO.DriveInfo]::GetDrives()){ if($di.DriveType -ne [IO.DriveType]::Fixed -or -not $di.IsReady){continue}; $dl=$di.Name.Substring(0,2); if($dl -match '\A[A-Za-z]:\z' -and -not ($drives -contains $dl)){$drives.Add($dl)} } } catch { $enumErr=$true }; $hasBl=[bool](Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue); $final='OFF'; foreach($x in $drives){ $st=$null; $ambig=$false; if($hasBl){ try { $va=@(Get-BitLockerVolume -MountPoint $x -ErrorAction Stop); if($va.Count -eq 1 -and $null -ne $va[0] -and ($va[0].ProtectionStatus -isnot [Array])){ $p=$va[0].ProtectionStatus; if($p -eq 'On' -or $p -eq 1){$st='ON'} elseif($p -eq 'Off' -or $p -eq 0){$st='OFF'} else{$ambig=$true} } elseif($va.Count -gt 1){ foreach($vi in $va){ if($null -ne $vi -and ($vi.ProtectionStatus -eq 'On' -or $vi.ProtectionStatus -eq 1)){$st='ON'} }; if($null -eq $st){$ambig=$true} } } catch {} }; if($null -eq $st){ try { $wa=@(Get-CimInstance -Namespace 'root\CIMV2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -Filter ('DriveLetter=' + [char]39 + $x + [char]39) -ErrorAction Stop); if($wa.Count -eq 1 -and $null -ne $wa[0] -and ($wa[0].ProtectionStatus -isnot [Array])){ $wp=$wa[0].ProtectionStatus; if($wp -eq 1){$st='ON'} elseif($wp -eq 0 -and -not $ambig){$st='OFF'} else{$st='UNKNOWN'} } elseif($wa.Count -gt 1){ foreach($wi in $wa){ if($null -ne $wi -and $wi.ProtectionStatus -eq 1){$st='ON'} }; if($null -eq $st){$st='UNKNOWN'} } } catch {} }; if($null -eq $st){$st='UNKNOWN'}; if($st -eq 'ON'){$final='ON'; break}; if($st -ne 'OFF'){$final='UNKNOWN'} }; if($final -eq 'OFF' -and $enumErr){$final='UNKNOWN'}; $final } catch {'UNKNOWN'}" 2^>nul`) do set "BL_STATE=%%L"
if not defined BL_STATE set "BL_STATE=UNKNOWN"
call :warn_bitlocker

echo Выберите стартовый профиль ^(в v2.4 андервольт, Ring, ядра, ОЗУ, MRRS и лимиты
echo можно в любой момент менять прямо в меню BIOS с сохранением по F10^):
echo Select starting profile ^(all OC/RAM/MRRS knobs remain live-editable via F10^):
echo.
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
set /p "PCHOICE=Введите номер профиля [1-2] / Enter profile [1-2]: "

setlocal EnableDelayedExpansion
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
echo   [3] Full UEFI+SB+TPM2.0 ^(TPM=ON,  SecureBoot=ON,  CSM=OFF, Above4G=ON,  ReBAR=0x20^)
echo.
echo ВНИМАНИЕ: Пункты Secure Boot и TPM в меню BIOS скрыты - выбирайте нужный
echo           режим здесь. В UEFI-сборках вшиты ключи MS 2011+2023, dbx (443)
echo           и чистый Community PK ^(уязвимость PKfail устранена^).
echo NOTE: Secure Boot and TPM menus are hidden in BIOS - choose mode here.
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
set "MDESC=Pure UEFI + ReBAR (0x20) + Secure Boot ON (2011+2023, no PKfail) + TPM 2.0 ON"
set "IS_UEFI_MODE=1"
goto :check_file

:check_file
:: Safety check #3: Warn if flashing Pure UEFI build when UEFI boot mode is NOT confirmed (Legacy or Unknown)
set "LEGACY_WARN=0"
if not "%IS_UEFI_MODE%"=="1" goto :check_bin
set "FW_TYPE=Unknown"
for /f "usebackq delims=" %%F in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "$m='Unknown'; try { $q=[char]34; Add-Type -MemberDefinition ('[DllImport('+$q+'kernel32.dll'+$q+',SetLastError=true)] public static extern bool GetFirmwareType(out uint t);') -Name FwChk -Namespace X99 -ErrorAction Stop; [uint32]$n=0; if([X99.FwChk]::GetFirmwareType([ref]$n)){ if($n -eq 2){$m='UEFI'} elseif($n -eq 1){$m='Legacy'} } } catch {}; if($m -eq 'Unknown' -and $env:firmware_type){ if($env:firmware_type -eq 'UEFI'){$m='UEFI'} elseif($env:firmware_type -eq 'Legacy'){$m='Legacy'} }; if($m -eq 'Unknown' -and (Test-Path -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State')){$m='UEFI'}; $m" 2^>nul`) do set "FW_TYPE=%%F"
if not defined FW_TYPE set "FW_TYPE=Unknown"
if /I not "%FW_TYPE%"=="UEFI" (
    set "LEGACY_WARN=1"
    call :warn_legacy_uefi
)

:check_bin
set "BIN_PATH=%PDIR%\%MTAG%\X99TF_GHX99015_%PTAG%_%MTAG%_8MB_FPT.bin"
set "BIN_REL_POSIX=%PDIR%/%MTAG%/X99TF_GHX99015_%PTAG%_%MTAG%_8MB_FPT.bin"
if not exist "%BIN_PATH%" (
    call :safe_echo "[ERROR] Файл не найден / File not found: " BIN_PATH
    goto :exit_fail
)

set "BIN_SIZE="
for %%A in ("%BIN_PATH%") do set "BIN_SIZE=%%~zA"
if not "%BIN_SIZE%"=="8388608" (
    echo [ERROR] Неверный размер файла %BIN_SIZE% байт ^(ожидалось 8388608^).
    echo         Invalid ROM size %BIN_SIZE% bytes ^(expected 8388608^).
    goto :exit_fail
)

:: Safety check #4: Mandatory strict SHA-256 verification against SHA256SUMS.txt (zero unverified bypasses!)
if not exist "SHA256SUMS.txt" (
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
echo [1/4] Проверка SPI-флешки через Intel FPT...
call :run_fpt INFO
if not "%FPT_RC%"=="0" (
    echo [ERROR] fptw64.exe -i завершился с ошибкой %FPT_RC%. Прошивка отменена.
    echo         On Windows 11 24H2+, temporarily disable Core Isolation / HVCI ^& VulnerableDriverBlocklist.
    goto :exit_fail
)

set "TS="
for /f "usebackq delims=" %%T in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "Get-Date -Format yyyyMMdd_HHmmss" 2^>nul`) do set "TS=%%T"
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
if "%FPT_RC%"=="0" if exist "%BACKUP_FULL_REL%" (
    for %%F in ("%BACKUP_FULL_REL%") do set "FULL_SIZE=%%~zF"
)
if defined FULL_SIZE if "%FULL_SIZE%"=="16777216" (
    set "HAS_FULL_BACKUP=1"
    call :hash_backup "%BACKUP_FULL_REL%" BACKUP_FULL_SHA
)
if "%HAS_FULL_BACKUP%"=="0" (
    if exist "%BACKUP_FULL_REL%" del /f /q "%BACKUP_FULL_REL%" >nul 2>&1
    echo [WARN] Полный 16 МБ дамп не разрешён платой ^(или размер не 16 МБ^) — продолжаю со снятием 8 МБ BIOS.
)

echo       Снимаю обязательный 8 МБ регион BIOS ^(восстанавливаемый из Windows через FPT^)...
call :run_fpt DUMP8
if not "%FPT_RC%"=="0" (
    if exist "%BACKUP_BIOS_REL%" del /f /q "%BACKUP_BIOS_REL%" >nul 2>&1
    echo [ERROR] Не удалось снять 8 МБ бэкап ^(код %FPT_RC%^)! Прошивка отменена.
    goto :exit_fail
)

set "BAK_SIZE="
if exist "%BACKUP_BIOS_REL%" for %%B in ("%BACKUP_BIOS_REL%") do set "BAK_SIZE=%%~zB"
if not defined BAK_SIZE set "BAK_SIZE=0"
if not "%BAK_SIZE%"=="8388608" (
    if exist "%BACKUP_BIOS_REL%" del /f /q "%BACKUP_BIOS_REL%" >nul 2>&1
    echo [ERROR] Размер 8 МБ бэкапа некорректный ^(%BAK_SIZE% байт^). Битый файл удалён. Прошивка отменена.
    goto :exit_fail
)
call :hash_backup "%BACKUP_BIOS_REL%" BACKUP_BIOS_SHA

set "BACKUP_FILE=%BACKUP_BIOS%"
set "BACKUP_DESC=Регион BIOS 8 МБ (8388608 байт, восстанавливается из Windows FPT)"
if "%HAS_FULL_BACKUP%"=="1" (
    set "BACKUP_DESC=8 МБ BIOS (Windows FPT) + 16 МБ полный дамп (CH341A)"
)
set "RESTORE_CMD=pushd tools && fptw64.exe -bios -f ..\%BACKUP_BIOS_REL%"

echo.
echo [OK] Резервные копии успешно созданы / Backups created:
call :safe_echo "     8 MB (Windows FPT) : " BACKUP_BIOS
call :safe_echo "     8 MB SHA-256       : " BACKUP_BIOS_SHA
if "%HAS_FULL_BACKUP%"=="1" (
    call :safe_echo "     16 MB (CH341A)     : " BACKUP_FULL
    call :safe_echo "     16 MB SHA-256      : " BACKUP_FULL_SHA
)
call :safe_echo "     Тип / Type         : " BACKUP_DESC
call :safe_echo "     Восстановление FPT : " RESTORE_CMD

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

if /I "%BL_STATE%"=="ON" (
    echo.
    echo [WARN] На одном из фиксированных дисков активен BitLocker!
    echo        BitLocker is ACTIVE on a fixed drive! Flashing UEFI/TPM/Secure Boot can trigger Recovery Key lock!
    set "BL_CONFIRM="
    set /p "BL_CONFIRM=Ключ восстановления BitLocker сохранён? Введите BITLOCKER_OK / Type BITLOCKER_OK: "
    setlocal EnableDelayedExpansion
    if /I not "!BL_CONFIRM!"=="BITLOCKER_OK" (
        endlocal
        echo Прошивка отменена из-за активного BitLocker. / Aborted due to active BitLocker.
        goto :exit_fail
    )
    endlocal
)

:: Close TOCTOU window: re-verify size and SHA-256 immediately before flashing
if not exist "%BIN_PATH%" (
    call :safe_echo "[ERROR] Файл прошивки исчез перед записью: " BIN_PATH
    goto :exit_fail
)
set "BIN_SIZE="
for %%A in ("%BIN_PATH%") do set "BIN_SIZE=%%~zA"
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
    echo [ERROR] Ошибка во время прошивки ^(код %FPT_RC%^)! НЕ перезагружайте ПК! / DO NOT REBOOT!
    echo         Повторите прошивку или восстановите 8 МБ бэкап, пока Windows запущена:
    call :safe_echo "         " RESTORE_CMD
    goto :exit_fail
)

echo.
echo [4/4] Контрольная верификация прошитого BIOS...
call :run_fpt VERIFY
if not "%FPT_RC%"=="0" (
    echo [ERROR] Верификация не пройдена ^(код %FPT_RC%^)! НЕ перезагружайте ПК, прошейте заново! / DO NOT REBOOT!
    echo         Команда восстановления 8 МБ бэкапа:
    call :safe_echo "         " RESTORE_CMD
    goto :exit_fail
)

echo.
echo ============================================================================
echo   ГОТОВО! Прошивка и верификация прошли на 100%%! / DONE! 100%% VERIFIED!
call :safe_echo "  8 MB бэкап (FPT) : " BACKUP_BIOS
call :safe_echo "  8 MB SHA-256     : " BACKUP_BIOS_SHA
if "%HAS_FULL_BACKUP%"=="1" call :safe_echo "  16 MB (CH341A)   : " BACKUP_FULL
call :safe_echo "  Откат из Windows : " RESTORE_CMD
echo   Выключите ПК полностью и обесточьте БП на 10 сек ^(холодный AC-цикл^), затем включите.
echo   Power off completely and disconnect PSU AC power for 10s ^(cold AC cycle^), then boot.
echo   Первый запуск и тренировка RAM займут ~15-30 сек.
echo   Подсказка: сброс CMOS ^(JCMOS^) безопасно вернёт Safe Stock; при откате EET ^(0x13A9^,
echo   MSR 0x1FC[19] OR-only^) или после JCMOS ОБЯЗАТЕЛЕН холодный AC-цикл БП на 10 сек!
echo   Tip: JCMOS reverts to Safe Stock; reverting EET ^(0x13A9^) ALWAYS needs a 10s PSU AC-off cycle!
echo ============================================================================
goto :exit_ok

:run_fpt
set "FPT_RC=1"
pushd tools >nul 2>&1
set "DIR_ERR=%errorlevel%"
if not "%DIR_ERR%"=="0" (
    echo [ERROR] Не удалось перейти в каталог tools!
    exit /b 1
)
if /I "%~1"=="INFO" fptw64.exe -i
if /I "%~1"=="DUMP16" fptw64.exe -d "..\%BACKUP_FULL_REL%"
if /I "%~1"=="DUMP8" fptw64.exe -bios -d "..\%BACKUP_BIOS_REL%"
if /I "%~1"=="FLASH" fptw64.exe -bios -f "..\%BIN_PATH%"
if /I "%~1"=="VERIFY" fptw64.exe -bios -verify "..\%BIN_PATH%"
set "FPT_RC=%errorlevel%"
popd
exit /b 0

:hash_backup
set "BAK_HASH_REL=%~1"
set "_BAK_SHA=UNKNOWN"
for /f "usebackq delims=" %%H in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $dir=$env:WORK_DIR; $rel=$env:BAK_HASH_REL; $fp=[IO.Path]::Combine($dir,$rel); $sha=[Security.Cryptography.SHA256]::Create(); try { $fs=[IO.File]::OpenRead($fp); try { $h=[BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-','').ToLowerInvariant() } finally { $fs.Dispose() } } finally { $sha.Dispose() }; [IO.File]::WriteAllText($fp + '.sha256', $h + ' *' + $rel + [Environment]::NewLine, [Text.UTF8Encoding]::new($false)); $h } catch { 'UNKNOWN' }" 2^>nul`) do set "_BAK_SHA=%%H"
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
call :safe_echo "[WARN] Режим загрузки текущей Windows НЕ подтверждён как UEFI: FW_TYPE=" FW_TYPE
echo        Current Windows boot mode is NOT confirmed as UEFI!
echo        После прошивки %MTAG% ^(CSM=OFF, Secure Boot=ON^) MBR-диск в Legacy-режиме
echo        не загрузится ^(CsmDxe блокирует CSM при Secure Boot^) — сделайте mbr2gpt или выберите 1_Legacy!
echo        MBR disks will NOT boot under %MTAG% — run mbr2gpt BEFORE flashing or pick 1_Legacy!
exit /b 0

:verify_sha256
set "SHA_CHK=ERR"
for /f "usebackq delims=" %%H in (`call "%PS_EXE%" -NoProfile -InputFormat None -Command "try { $dir=$env:WORK_DIR; $rel=$env:BIN_REL_POSIX; $bin=[IO.Path]::Combine($dir,$env:BIN_PATH); $sf=[IO.Path]::Combine($dir,'SHA256SUMS.txt'); $m=@(); foreach($l in [IO.File]::ReadAllLines($sf)){ if($l -match '\A([0-9a-fA-F]{64})\s+\*(.+)\z' -and $Matches[2] -ceq $rel){ $m += $Matches[1].ToLowerInvariant() } }; if($m.Count -eq 0){ 'MISSING' } elseif($m.Count -gt 1){ 'DUPLICATE' } else { $sha=[Security.Cryptography.SHA256]::Create(); try { $fs=[IO.File]::OpenRead($bin); try { $ah=[BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-','').ToLowerInvariant() } finally { $fs.Dispose() } } finally { $sha.Dispose() }; if($m[0] -ceq $ah){ 'OK' } else { 'BAD' } } } catch { 'ERR' }" 2^>nul`) do set "SHA_CHK=%%H"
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
pause
exit /b 0

:exit_fail
popd >nul 2>&1
pause
exit /b 1
