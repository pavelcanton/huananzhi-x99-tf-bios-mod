<div align="center">

# Техническая документация и аудит — Huananzhi X99-TF BIOS v2.4.2

**🇷🇺 Русский** · [🇬🇧 English](TECHNICAL.en.md) · [← Назад к README](../README.md)

[Архитектура](#1-архитектура-прошивки-и-бинарные-патчи) · [Карта настроек](#полная-карта-настроек-02_performance_oc-vs-01_safe_stock) · [IFR и NO-OP](#пункты-ifr-no-op-и-особенности-платформы) · [Потолок BIOS](#почему-v24x--безопасный-потолок-прошивки) · [Скрипты](#безопасность-скриптов-flashbat-enable_rebar_windows-и-verify_x99tf_windows) · [Верификация 10/10](#независимая-верификация-v242-1010-pass--c-uefitool-ne-alpha-76) · [История v2.0–v2.4.2](#полная-история-релизов-v20--v242) · [Первоисточники](#первоисточники-и-спецификации)

</div>

Этот документ содержит полную инженерную спецификацию финальной ветки прошивки **v2.4.2** (образы BIOS **v2.4**) для **HUANANZHI X99-TF (`GHX99015`)**. Экспериментальные Tier-2 опции (с рисками для POST/USB/TPM/памяти) намеренно исключены ради стабильности.

---

## 1. Архитектура прошивки и бинарные патчи

| Компонент / GUID | Бинарная модификация и проверяемый инвариант |
| :--- | :--- |
| **`NvramDxe` (`1807040D`) & `NvramSmm` (`447A1B58`)** | Патч проверки размера переменной `Setup`: `0x70 → 0x72` (`114 B`, `PE+0x77D5` / `PE+0x75B9`). Устраняет ложный `ResetToDefaults + BankSwap` при каждом ребуте и обеспечивает постоянное сохранение настроек по `F10`. |
| **`NalexOverclock` (`9C81BC4D`, V4.2) + `NalexOverclockPei`** | Анлок Turbo Boost + живые Core/CLR/SA оффсеты и аппаратный лок Ring/Uncore: запись `MSR 0x150` (`0x9E0`) строго перед `MSR 0x1AD..1AF` + `MSR 0x620` (`0x8A4`) + `Cave B` с авто-ограничением под потолок конкретного Xeon v3 и восстановлением через S3 BootScript. На Xeon v4 безопасно пропускается. |
| **`SmartFan V3 + S3 Fix` (`F217C2E9`)** | 4-байтный патч (`0x09A3/0x09DF = 0x50`, `0x050D/0x0591 = 0x35`): запись `T5` (`78 °C`) в регистр `CRITICAL_TEMP` (`0x35`) вместо `0x3A`, устранение скачка 100% на `70 °C` и сохранение кривой (`60→20%`, `66→40%`, `72→60%`, `75→80%`, `78→100%`) после сна S3. |
| **Secure Boot (`PK`/`KEK`/`db`/`dbx`)** | Полностью вычищен `DO NOT TRUST - AMI Test PK` (CVE-2024-8105 `PKfail`) и удалён дубликат `C246FBBF` (`dbtDefault` заменён `FFS_PAD`). Вшит одноразовый 2048-бит RSA `HUANANZHI X99-TF Community Platform Key` (`2026–2056`, приватный ключ затёрт нулями и удалён), сертификаты Microsoft `2011 + 2023`, база отзывов `dbx` (март 2026, 443 SHA-256) и нативные 43-байтные AMI AuthVar ExtHeaders (`0x20` + `<q os_time` + `32×0x00` + `0x002B`, `EFI_TIME <= 2037`). |
| **NVRAM и Clear CMOS (`FV00`/`FV01` + `9221315B`)** | В обеих ветках (`01_Safe_Stock` и `02_Performance_OC`) `FV0/FV1` и `StdDefaults` (`guids[0] = 4599D26F-1A11-49B8-B91F-858745CFF824`, 11 записей, синхрон с `9221315B` в FV0) 100% идентичны `01_Safe_Stock`. Личные/машинные NVAR (`Boot*`, `MemoryConfig*`, `RtkNvData`, `Timeout`, `PNP0501_0_NV`) очищены. |
| **Меню IFR, `AMITSE` и `_FIT_`** | 14 патчей `Platform` (29 928 IFR-операций) + 2 патча `Setup` (1 584 IFR-операции, открыт `Maximum Read Request` в `PCI Express Settings`, `AMITSE 0x09D3C`) + 25 разблокированных `$SPF` подменю. `Power Technology = Custom` по умолчанию (убрана ловушка сброса `PwrMgtCustConfig`). `_FIT_` указывает на `306F1`, `406F1 rev B000040`, `406F0` (без `306F2`, `sum32 == 0`). `CsmDxe` безусловно блокирует CSM при активном Secure Boot. |

---

## Полная карта настроек `02_Performance_OC` vs `01_Safe_Stock`

`01_Safe_Stock` байт-в-байт совпадает с фабричным `StdDefaults` (Clear CMOS). В `02_Performance_OC` поверх `01_Safe_Stock` изменены только перечисленные ниже проверенные параметры:

### Новинки v2.4 (5 проверенных оптимизаций из живой обкатки `V4.8`)

| Переменная / смещение | `01_Safe_Stock` (`StdDefaults`) | `02_Performance_OC` | Потребитель и аппаратный регистр |
| :--- | :---: | :---: | :--- |
| `IntelSetup[0x00AE]` (`APIC Physical Mode`) | `0` (Disabled) | **`1` (Enabled)** | `AcpiPlatform` → `FADT Flags[19]` |
| `IntelSetup[0x010F]` (`xHCI Mode`) | `2` (Auto) | **`3` (Smart Auto)** | `PchInitPeim` (`!= 1`, сохраняет работу USB BTCG) |
| `IntelSetup[0x133F]` (`PERF_P_LIMIT_EN`) | `1` (Enabled) | **`0` (Disabled)** | `CpuPolicy` / `PPM` → `CSR 0xA0240E4` |
| `IntelSetup[0x160A]` (`Workload Configuration`) | `0` (Balanced) | **`2` (I/O Sensitive)** | `CpuPolicy` / `PPM` → `MSR 0xA01[2:0] = 2` |
| `IntelSetup[0x1691]` (`FIVR Efficiency Management`) | `1` (Enabled) | **`0` (Disabled)** | `NalexOverclock` → `OC Mailbox 0x15 bit 1` (**`0x1690 = 1` FIVR Faults OVP/OCP строго ON**) |

### Оптимизации v2.3 (`V4.7` Group B1)

| Переменная / смещение | `01_Safe_Stock` (`StdDefaults`) | `02_Performance_OC` | Потребитель и аппаратный регистр |
| :--- | :---: | :---: | :--- |
| `IntelSetup[0x13A9]` (`Energy Efficient Turbo`) | `0` (Enable) | **`1` (Disable)** | `PpmInitialize` → `MSR 0x1FC[19] = 1` *(OR-only маска `0x981CFFE4` — откат требует холодного AC-цикла БП 10 сек!)* |
| `IntelSetup[0x160B]` (`Energy Performance BIAS / ALT_EPB`) | `7` (Balanced) | **`0` (Performance)** | `PpmInitialize` → `MSR 0xA01[6:3] = 0` |
| `IntelSetup[0x13A0]` (`Power/Performance Switch`) | `1` (Enable) | **`0` (Disable)** | `PpmInitialize` → `MSR 0x1FC[24] = 0` |
| `IntelSetup[0x139D]` (`Pkg C-State Latency Neg`) | `0` (Enable) | **`1` (Disable)** | `PpmInitialize` → `MSR 0x1FC[30] = 1` |
| `IntelSetup[0x1287]` (`DRAM VR Static Phase Shedding`) | `2` (Auto) | **`0` (Disable)** | `UncoreInitPeim` (полнофазный режим PS0 DDR4) |
| `IntelSetup[0x012B]` (`USB Trunk Clock Gating / BTCG`) | `1` (Enable) | **`0` (Disable)** | `PchInitPeim` → `RCBA+0x1100[15] = 0` (при `0x010F != 1`) |
| `UsbSupport[0x07]` (`Port 60/64 Emulation`) | `1` (Enable) | **`0` (Disable)** | `KbcEmul` / `KbcEmulDxe` / `Uhcd` (`Legacy USB [0x01]` не тронут) |

### Базовые оптимизации v2.1–v2.2 (`V4.4–V4.6`) и жёсткие аппаратные защиты

* **Андервольт и Ring (только `02_Performance_OC`):** Core `−50 mV` (`0x1644 = 50`, prefix `0x1646 = 1`), Ring `−40 mV` (`0x167F = 40`, prefix `0x1681 = 1`), `CLR Max OC Ratio = 30` (`0x167B = 30`).
* **C-States и IMC (только `02_Performance_OC`):** `Package C State limit = C0/C1` (`0x006C = 0`), `C3/C6/C1E = 0` (`0x006D/0x006E/0x0070`), `MC0/MC1 PKGC CLK GATE DISABLE = 1` (`0x1348/0x1349`, путь `CPU - Advanced PM Tuning → Program CSR_SAPMCTL`), `COD = 0` (`0x116E`), `Early Snoop = 1` (`0x1171`), `Open Page` (`0x11BC = 0`), `Turnaround Opt = 1` (`0x1296`), `CKE/OppSR/MDLL Off/MemThrottling/Patrol Scrub = 0`, `SATA/sSATA AHCI ALPM & LPM = 0`, `Maximum Read Request = 2048 B` (`Setup[0x0046] = 0x04`), `PCH PCIE Clock Gating = 0` (`0x01B4`), `USB Precondition = 1` (`0x0129`), `MemTest = 0` (`0x11EF`).
* **В обоих профилях (`01_Safe_Stock` / `StdDefaults` и `02_Performance_OC`):** **`Demand Scrub = Enable`** (`IntelSetup[0x11C5] = 1`; `Patrol Scrub = 1` в `01_Safe_Stock` / `StdDefaults` и `0` только в `02_Performance_OC`; в `UncoreInitPeim` скраббинг аппаратно маскируется флагом ECC — 0% нагрузки на не-ECC ОЗУ), `PL1/PL2/Tau = 200 W / 250 W / 56 s`, `IccMax = 1280`, `Pkg Clmp Lim1/2 = 0`, `Timeout = 3s`, `RAM & tREFI = Auto`, `All Cores = 0`.
* **Неизменяемые защитные инварианты (HARD GUARDS):**
  * `FIVR Faults (OVP/OCP) [0x1690] = 1` — аппаратная защита FIVR всегда включена.
  * `MSR Lock Control [0x0075] = 1` — блокирует `MSR 0x3A[0]` для работы `Intel VT-x` и `MSR 0xE2`.
  * `UFS [0x008D] = 0`, `Power Technology [0x135A] = 2`, `OS EPB [0x139F] = 0`, `xHCI HSX116 WA [0x0111] = 1`, `xHCI Mode [0x010F] != 1`.
  * `SATA/sSATA [0x012C/0x016B] = 1`, `SPI Lock anti-traps [0x00EE/0x00F0/0x00F1] = 0`, `x2APIC [0x0087] = 0`, `IIO DMA anti-traps [0x10A6/0x10A7] = 0`, `Fast Brk Snp/Int [0x13A5/0x13A6] = 1`, `BDX P-State Policy [0x177E] = 0`.

---

## Пункты IFR, NO-OP и особенности платформы

* **`CLR Min Ratio`** (`IntelSetup[0x17A7]`) игнорируется при `CLR Max OC Ratio > 0` (`NalexOverclock` фиксирует `MIN = MAX` через `MSR 0x620`).
* **`Energy efficient P-state`**, **`CPU VCCin Voltage Level`**, **`VccIo Voltage Control`**, **`VCCU Voltage Offset`** и **`AVX2 Negative Offset`** являются программными NO-OP на этой плате (у них нет исполняемых потребителей в бинарниках BIOS).
* **`Memory Voltage`** требует SVID-совместимый контроллер питания ОЗУ — на HUANANZHI X99-TF напряжение DDR4 аппаратно зафиксировано на `1.20 V`.
* **`Current Config = Disable`** (`0`, путь `CPU - Advanced PM Tuning → Program PP0_CURT_CFG_CTRL_MSR`) и **`Energy Performance Tuning`** (`CPU - Advanced PM Tuning → Energy Perf BIAS`, `0` = ОС управляет `MSR 0x1B0`) не следует менять без замеров.
* **`ReBarDxe`** настраивает PCIe BAR на холодном старте и опирается на драйвер GPU ОС после выхода из сна S3.

---

## Почему `v2.4.x` — безопасный потолок прошивки

После бинарного аудита модулей DXE/PEI/SMM и живой обкатки сборок `V4.4–V4.8` ветка **`v2.4.x`** считается **финальной (Feature-Complete / Maintenance-Only)**: дальнейшее «выжимание» настроек BIOS упирается в физику платформы Haswell-EP / C612 и резкий рост рисков:

* **Оставшиеся скрытые пункты напряжений/буста — NO-OP:** `VCCin`, `VccIo`, `VCCU`, `AVX2 Negative Offset`, `Energy efficient P-state` и `Memory Voltage` либо не имеют исполняемых потребителей в коде DXE/PEI, либо упираются в аппаратно фиксированное питание DDR4 `1.20 V` на плате.
* **Риск «кирпича» и отказов железа (исключённый Tier-2):** изменение `x2APIC [0x0087]`, `SPI Lock [0x00EE..0x00F1]`, `FIVR Faults OVP/OCP [0x1690]`, `xHCI HSX116 WA [0x0111]`, `UFS [0x008D]`, `IIO DMA [0x10A6/0x10A7]` или вшивание жёстких таймингов ОЗУ под чужие комплекты DDR4 несёт реальный риск потери POST, USB, PCIe, TPM, падения ПСП ОЗУ или аппаратного сбоя питания.
* **Дальнейший тюнинг лучше делать в BIOS Setup или на уровне ОС:** андервольт глубже `−50 / −40 мВ` и ручные тайминги ОЗУ (`tREFI`, `1T`) строго индивидуальны под конкретный экземпляр CPU и чипы памяти — их безопасно подбирать в открытом меню BIOS с гарантированным откатом через `JCMOS` в `01_Safe_Stock`.

---

## Безопасность скриптов (`flash.bat`, `Enable_ReBAR_Windows` и `Verify_X99TF_Windows`)

* **`Verify_X99TF_Windows.bat` / `.ps1` (v2.4.2, CRLF, strictly read-only):** `Set-StrictMode -Version Latest`, безопасный позиционный парсер аргументов (без `%*`/`%~1` и без `!cmdcmdline!`, через изолированный CSPRNG-захват per-invocation аргументов — работает в интерактивном `cmd.exe`, вложенном `call` и с кавычками), zero-mutation аудит PreFlash (строгий SMBIOS `HUANANZHI X99-TF`, HVCI/Blocklist, fail-safe BitLocker на всех фиксированных дисках, UEFI/GPT) и PostFlash (fail-closed контроль `SecureBootConfirmed`, `SetupMode`, `AuditMode`, строго 1 X.509 сертификата в `PK`, пининг DER/SPKI SHA-256 и `!IsExpired` для всех Microsoft 2023 CA, строгий UEFI 2.10 ESL-парсер `PK`/`KEK`/`db`/`dbx` с поддержкой `SignatureHeaderSize >= 0`, `SHA-256/384/512` и `EFI_CERT_X509_SHA256/384/512`, сканирование `PKfail` строго по доверенным хранилищам `PK`/`KEK`/`db`, TPM 2.0, микрокод `0x00`, и проверка встроенной PE PKCS#7 подписи `ESP bootmgfw.efi` на 2023 CA и отсутствие отзывов образа/цепочки сертификатов в живом `dbx`).

* **`flash.bat` (баннер `v2.4.2`, CRLF):** строгий allowlist SMBIOS вендора `HUANANZHI` и точного токена `X99-TF`/`GHX99014`/`GHX99015` (отклоняет `Q\d*`, `GAMING`, `MAX`, `SE`, `II`, `2.0`, `REV`, `V\d+`, `D3`/`D4`/`F8`/`S`/`T8`/`DELUXE` и клоны); проверка BitLocker на всех фиксированных дисках включая locked-тома (`IsReady=False`, `\A[A-Za-z]:\z`, fail-closed `ON`/`UNKNOWN` с обязательным подтверждением `BITLOCKER_OK`); привязка `WORK_DIR=%~dp0`, мьютекс `Global\X99TF_SPI_Flash_Lock`, закреплённые SHA-256 файлов `tools/` (`fptw64.exe`, `fparts.txt`, `idrvdll32e.DLL`, `pmxdll32e.DLL`), подтверждение `UEFI_OK` при прошивке UEFI/SB на Legacy/MBR; режим `[0]` / `/check` (и `/check /backup` для снятия бэкапов из CLI) со статически недостижимым `:step3_flash` и ненулевым кодом выхода при ошибках диагностики; обязательный 8 МБ Windows-восстанавливаемый бэкап (`_FVH` на `0x28`/`0x090028`, невырожденность, `.sha256`) + 16 МБ CH341A-дамп с проверкой Intel Flash Descriptor (`0x0FF0A55A`) и `_FVH`; запрет прошивки без точного совпадения в `SHA256SUMS.txt` (`\A([0-9a-fA-F]{64})\s+\*(.+)\z`) и повторная TOCTOU-проверка размера/хеша перед записью; совместимая с PowerShell 5.1 команда отката (`RESTORE_CMD` без `&&`, с `-bios -verify`); короткие относительные пути в `pushd tools` (исключает `Error 200`).
* **`Enable_ReBAR_Windows.bat` / `.ps1` (CRLF):** `Set-StrictMode -Version Latest`, `PSScriptAnalyzer 0/0/0` (вывод через `Write-Output` без `Write-Host`), поддержка `-Action Enable|Disable|Status|Check`, безопасный per-invocation разбор аргументов без `%*`/`%~1` и без извлечения аргументов из `!cmdcmdline!` — Layer A захватывает позиционные аргументы через негруппированный `for ... do rem` во временный каталог-сентинел `%TEMP%\x99rebar_<hex>` со 128-битным CSPRNG-именем (`CreateNew` + проверка reparse-point, немедленное удаление), а Layer B (для `/q`) использует verbatim `\\?\` `SearchPath` с пост-верификацией; проверка `GetFirmwareType` (вместо `PEFirmwareType`) и 1-байтного контракта `ReBarDxe` (`DataSize = 1`), fail-closed при ошибках чтения NVRAM.

---

## Независимая верификация v2.4.2 (10/10 PASS + C++ UEFITool NE alpha 76)

Все **6 сборок / 12 образов** и **30-файловый архив `v2.4.2`** прошли 10-ступенчатый независимый оффлайн-аудитор (`x99tf verify public`: `Capstone` для всех патчей Core + `V4.5–V4.8`, строгий `IFR`-парсер, `OpenSSL CMS` для `PKDefault`/`dbxDefault`, сверка `NVRAM`/`FV0`/`FV1`/`_FIT_`, детерминированный PKZip-аудит) и C++ **`UEFITool NE alpha 76`** (`UEFIExtract` + `UEFIFind`: **0** `PKfail`, **0** `dbtDefault`, **3/3** `StdDefaults`, **3/3** микрокодов).

### 1. Независимый 10-ступенчатый верификатор (10/10 PASS)
![v2.4.2 Release Verifier 10/10 PASS](v24_verifier_10of10.png)

### 2. Независимый C++ аудит `UEFITool NE alpha 76` (`UEFIExtract` + `UEFIFind`)
![v2.4.2 UEFITool NE alpha 76 Audit](v24_uefitool_ne_audit.png)

---

## Полная история релизов (`v2.0 – v2.4.2`)

* **v2.4.2:** (все 12 образов BIOS байт-в-байт идентичны `v2.4` и `v2.4.1`, тот же Community PK — только hardening утилит и лицензионный комплаенс) устранены fail-open проверки PostFlash в `Verify_X99TF_Windows.ps1`, добавлена проверка встроенной PE PKCS#7 подписи `bootmgfw.efi` на 2023 CA, пининг DER/SPKI SHA-256 + `!IsExpired`, разделение image/cert отзывов `dbx` (`EFI_CERT_X509_SHA256/384/512`, `EFI_CERT_X509`), поддержка UEFI 2.10 `SignatureHeaderSize >= 0` и KEK-2023 SVN `dbx`, безопасная обработка 0-байтных буферов/путей и приоритет ESP системного диска; усилены `flash.bat` (`WORK_DIR=%~dp0`, мьютекс `Global\X99TF_SPI_Flash_Lock`, проверка 16 МБ дампа `0x0FF0A55A` + `_FVH`, пининг SHA-256 `tools/`, `UEFI_OK`, фикс `%BAK_OK%` и ненулевого выхода `:diag_only`, locked BitLocker-тома) и `Enable_ReBAR_Windows.{bat,ps1}` (`-Action Check`, `Write-Output` `PSSA 0/0/0`, унифицированный 2-слойный per-invocation парсер без `!cmdcmdline!` во всех трёх `.bat`); обновлены `LICENSE` (все 5 скриптов в MIT, дословные лицензии Microsoft `BSD-2-Clause-Patent` и Intel Microcode, убрано устаревшее упоминание AMI certs), `.gitignore` (`backup_*.bin.sha256`), `.gitattributes` (`*.png binary`) и документация (`Patrol Scrub`, `flash.bat /check /backup`).

* **v2.4.1:** (все 12 образов BIOS байт-в-байт == `v2.4`, тот же Community PK) добавлен автономный read-only верификатор `Verify_X99TF_Windows.bat`/`.ps1` (PreFlash + PostFlash Secure Boot 2023 CA / `PKfail` / `bootmgfw.efi` `dbx`), добавлен режим `[0]` / `/check` и усиленные проверки SMBIOS/BitLocker в `flash.bat`, усилен `Enable_ReBAR_Windows.bat`, добавлено MIT-уведомление `xCuri0/ReBarUEFI` в `LICENSE`, добавлена таблица быстрого выбора сборки за 3 вопроса (`30` файлов в детерминированном ZIP).
* **v2.4:** в `02_Performance_OC` добавлены 5 проверенных на живом железе настроек `V4.8` (`0x00AE=1`, `0x010F=3`, `0x133F=0`, `0x160A=2`, `0x1691=0` при `0x1690=1`); добавлена проверка `V4.8` Capstone-потребителей в `verify_github_release_v2.py`; документация разделена на лёгкий пользовательский `README` и инженерный `docs/TECHNICAL*.md`; обновлён `flash.bat` (`v2.4`), свежие `docs/v24_*.png` и новый одноразовый Community PK (`28` файлов в ZIP).
* **v2.3:** в `02_Performance_OC` добавлены 7 универсальных настроек `V4.7` Group B1 (`0x13A9=1` EET Off с холодным AC-циклом, `0x160B=0` ALT_EPB, `0x13A0=0`, `0x139D=1`, `0x1287=0`, `0x012B=0`, `UsbSupport[0x07]=0`); усилены `flash.bat` (`\A[A-Za-z]:\z`, BitLocker на всех фиксированных дисках, двойной 8+16 МБ бэкап + `.sha256`) и `Enable_ReBAR_Windows.bat` (безопасный парсер аргументов без `%*`/`%~1` через `!cmdcmdline!` и резервный 128-битный CSPRNG-сентинел `%TEMP%\x99rebar_<hex>` в `:parse_positional`); добавлена 10-я ступень верификации (ZIP-паритет + C++ `UEFIExtract`).
* **v2.2:** открыт пункт `Maximum Read Request` в `PCI Express Settings`; в `02_Performance_OC` добавлены `MRRS = 2048 B`, `PCH PCIE Clock Gating = Disable`, `USB Precondition = Enable`, `MemTest = Disable`; в обоих профилях включён `Demand Scrub = Enable` (`0x11C5=1`); усилены `flash.bat` и `Enable_ReBAR_Windows.ps1`.
* **v2.1.2:** (образы байт-в-байт == `v2.1`) усилена безопасность `Enable_ReBAR_Windows.bat`/`.ps1` и `flash.bat`, вынесен полноценный английский `README.en.md`.
* **v2.1.1:** (образы байт-в-байт == `v2.1`) 1-байтный контракт `ReBarDxe`, 2-перезагрузочная инструкция Legacy → UEFI, фиксы `chcp`/SHA-256 сообщений в `flash.bat`.
* **v2.1:** исправлен `GUID_STD_DEFAULTS` (`4599D26F-...`, устранение Bank Swap при первом старте `02_Performance_OC`), возвращён `MSR Lock Control = Enable` (`0x0075 = 1`, фикс `Intel VT-x`), короткие относительные пути FPT в `flash.bat`.
* **v2.0:** переход на матрицу `2 профиля × 3 режима`, `NalexOverclock V4.2`, фикс `NvramDxe`/`NvramSmm` (`0x70 → 0x72`), `SmartFan V3 + S3 Fix` (`F217C2E9`), чистый Secure Boot 2011+2023 без `PKfail` и `dbx` 2026.

---

## Первоисточники и спецификации

* **Независимый инспектор UEFI-образов:** [LongSoft/UEFITool (`UEFIExtract` / `UEFIFind` NE)](https://github.com/LongSoft/UEFITool)
* **Ключи и ротация Secure Boot 2023 CA:** [Microsoft Learn — Windows Secure Boot Key Creation and Management](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/windows-secure-boot-key-creation-and-management-guidance)
* **Уязвимость `PKfail` (Binarly BRLY-2024-005):** [NVD — CVE-2024-8105](https://nvd.nist.gov/vuln/detail/CVE-2024-8105)
* **Чипсет Intel C612 (X99-TF, без встроенного fTPM):** [Intel ARK — Intel C612 Chipset](https://www.intel.com/content/www/us/en/products/sku/81759/intel-c612-chipset/specifications.html)
