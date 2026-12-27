<div align="center">

# Huananzhi X99-TF — модифицированный BIOS v2.4.2

**Готовый пакет прошивок и утилит для HUANANZHI X99-TF (`GHX99015`, база [Koshak1013](https://github.com/Koshak1013/HuananzhiX99_BIOS_mods) от 25.05.2020)**

<p>
  <a href="https://github.com/pavelcanton/huananzhi-x99-tf-bios-mod/releases/latest"><img src="https://img.shields.io/badge/Release-v2.4.2_Latest-10b981?style=for-the-badge&logo=github" alt="Release v2.4.2 Latest"></a>
  <a href="#статус-проекта-финальная-ветка"><img src="https://img.shields.io/badge/Status-Feature_Complete-0ea5e9?style=for-the-badge" alt="Status Feature Complete"></a>
  <a href="docs/TECHNICAL.md"><img src="https://img.shields.io/badge/Audit-10%2F10_PASS-22c55e?style=for-the-badge" alt="Audit 10/10 PASS"></a>
  <a href="#проверка-качества-и-ключи-безопасности"><img src="https://img.shields.io/badge/Secure_Boot-2011%2B2023_%E2%80%A2_0_PKfail-3b82f6?style=for-the-badge" alt="Secure Boot 2011+2023 0 PKfail"></a>
  <a href="#какую-сборку-выбрать"><img src="https://img.shields.io/badge/Features-TPM_2.0_%2B_ReBAR-6366f1?style=for-the-badge" alt="TPM 2.0 + ReBAR"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-64748b?style=for-the-badge" alt="MIT License"></a>
</p>

**🇷🇺 Русский** · [🇬🇧 English](README.en.md) · [⚙️ Техническая документация и аудит](docs/TECHNICAL.md) · [⬇️ Скачать ZIP (v2.4.2)](https://github.com/pavelcanton/huananzhi-x99-tf-bios-mod/releases/latest)

[Статус](#статус-проекта-финальная-ветка) · [Новинки](#что-нового-в-v24--v241--v242) · [Что в архиве](#что-внутри-архива) · [Выбор сборки](#какую-сборку-выбрать) · [Чек-лист](#подготовка-перед-прошивкой-обязательный-чек-лист) · [Прошивка](#как-прошить) · [После прошивки](#что-сделать-после-прошивки) · [Тюнинг BIOS](#настройка-и-разгон-в-bios) · [TPM 2.0](#модуль-tpm-20) · [Проблемы](#если-что-то-пошло-не-так) · [Ключи и SHA-256](#проверка-качества-и-ключи-безопасности)

</div>

---

### Что вы получаете сразу после прошивки

* **Анлок Turbo Boost** для Xeon E5 v3 и **живой андервольт + фиксацию частоты Ring/Uncore прямо в меню BIOS** — все изменения реально сохраняются по `F10`.
* **Чистый Secure Boot (ключи Microsoft 2011 + 2023 + список отзывов `dbx` 2026)** без уязвимого тестового ключа `PKfail`, плюс готовые сборки с **TPM 2.0** и **Resizable BAR**.
* **Тихий и предсказуемый вентилятор CPU** — исправлен скачок до 100% на 70 °C и сброс кривой после сна S3.
* **Безопасная прошивка и верификация в Windows:** интерактивный `flash.bat` с режимом диагностики/бэкапа без записи SPI (`[0]` / `/check`) и автономный read-only верификатор `Verify_X99TF_Windows.bat`.
* **Гарантированный безопасный откат:** сброс CMOS перемычкой `JCMOS` всегда возвращает стабильный профиль `01_Safe_Stock`.

> [!TIP]
> **Скачать всё одним архивом:** [страница Releases](https://github.com/pavelcanton/huananzhi-x99-tf-bios-mod/releases/latest) → **`X99TF_GHX99015_BIOS_Pack_v2.4.2.zip`** *(30 файлов)*.
> Нужны точные адреса регистров, бинарные патчи, аудит `Capstone`/`IFR` и полная история версий `v2.0–v2.4.2`? Всё собрано в [`docs/TECHNICAL.md`](docs/TECHNICAL.md).

> [!CAUTION]
> **Только для HUANANZHI X99-TF (`GHX99014` / `GHX99015`)!** Не шейте на другие платы X99 (`X99-TF-Q`, `MAX`, `SE`, `Gaming`, Machinist, Kllisre, Qiyida и т.д.) — высокий риск «кирпича» с восстановлением только программатором.
>
> **Лимиты питания расшиты (`PL1 = 200 W`, `PL2 = 250 W`, `Tau = 56 s`).** На 10–18-ядерных Xeon под долгой нагрузкой обеспечьте обдув зоны VRM или снизьте `PL1` в меню BIOS (см. [Настройка и разгон в BIOS](#настройка-и-разгон-в-bios)).

---

## Статус проекта: Финальная ветка

> [!NOTE]
> **Ветка `v2.4.x` достигла безопасного потолка возможностей BIOS HUANANZHI X99-TF (`GHX99015`) — скорее всего, это финальная версия прошивки.**
>
> * Из стоковой базы и платформы Intel Haswell-EP / C612 уже выжаты все реальные, подтверждённые на живом железе и безопасные оптимизации (NVRAM `F10`, `NalexOverclock V4.2`, `SmartFan V3 + S3`, Secure Boot 2011+2023 без `PKfail`, ReBAR, MRRS и все проверенные регистры `V4.7`/`V4.8`).
> * Всё, что осталось нетронутым в меню BIOS, при бинарном разборе оказалось либо **программными пустышками (NO-OP)** без кода-потребителя, либо **рискованными Tier-2 флагами** с реальным шансом сломать POST, USB, TPM, стабильность ОЗУ или защиту FIVR — ради сомнительных долей процента рисковать стабильностью и «кирпичом» смысла нет (подробный разбор границы — в [`docs/TECHNICAL.md`](docs/TECHNICAL.md#почему-v24x--безопасный-потолок-прошивки)).
> * Проект переходит в режим **Feature-Complete / Maintenance-Only**: при необходимости возможны точечные обновления утилит или базы `dbx`, но новых экспериментальных модов BIOS не планируется. **Спасибо всем, кто скачивал, тестировал и пользовался проектом!**

---

## Что нового в v2.4 / v2.4.1 / v2.4.2

* **Патч надёжности и комплаенса `v2.4.2`** *(все 12 образов BIOS байт-в-байт идентичны `v2.4` и `v2.4.1` — перепрошиваться не нужно)*:
  * Усилен **`Verify_X99TF_Windows.ps1` / `.bat`**: fail-closed проверки PostFlash (отклонение `HashMismatch`, выключенного Secure Boot, `SetupMode=1`, `AuditMode=1`, мультисертификатного `PK`, отсутствующего `dbx`), проверка встроенной PE PKCS#7 подписи `bootmgfw.efi` на `Windows UEFI CA 2023` с пинингом DER/SPKI SHA-256, разделение отзывов образов и сертификатов (`EFI_CERT_X509_SHA256/384/512`, `EFI_CERT_X509`), сканирование `PKfail` строго по доверенным хранилищам (`PK`/`KEK`/`db`), приоритетный выбор ESP системного диска и безопасный позиционный парсер аргументов в `.bat` (работает в интерактивном `cmd.exe`, вложенном `call` и с кавычками).
  * Усилены **`flash.bat`** (жёсткая привязка `WORK_DIR=%~dp0`, мьютекс `Global\X99TF_SPI_Flash_Lock`, проверка заголовков 16 МБ CH341A-бэкапов `0x0FF0A55A` + `_FVH`, пининг SHA-256 файлов `tools/`, подтверждение `UEFI_OK` на Legacy/MBR, проверка locked-томов BitLocker и исправление `[0]`/`/check /backup`) и **`Enable_ReBAR_Windows.{bat,ps1}`** (`-Action Check`, `PSScriptAnalyzer 0/0/0`, унифицированный 2-слойный парсер аргументов без `!cmdcmdline!`).
  * Обновлён [`LICENSE`](LICENSE): в область MIT включены все 5 оригинальных скриптов, добавлены дословные лицензии Microsoft `secureboot_objects` (`BSD-2-Clause-Patent`) и Intel Microcode License, убрано устаревшее упоминание AMI Secure Boot сертификатов.
  * Уточнены документация (`docs/TECHNICAL.md`, `flash.bat /check /backup`) и правила `.gitignore` / `.gitattributes`.
* **Патч утилит и безопасности `v2.4.1`** *(все 12 образов BIOS байт-в-байт идентичны `v2.4` — если вы уже прошили `v2.4`, перепрошиваться не нужно)*:
  * Добавлен автономный read-only верификатор **`Verify_X99TF_Windows.bat`** (`.ps1`): до прошивки (`-Mode PreFlash`) проверяет SMBIOS, HVCI/Blocklist, BitLocker и UEFI/GPT; после прошивки (`-Mode PostFlash`) — живые ключи Secure Boot 2023 CA, отсутствие `PKfail`, TPM 2.0, микрокод `0x00` и сверку `ESP bootmgfw.efi` с живым `dbx`.
  * Усилен **`flash.bat`**: добавлен безопасный режим **`[0]` / `/check`** (только диагностика и снятие 8+16 МБ бэкапов без записи SPI), расширена защита SMBIOS от несовместимых плат и контроль BitLocker по всем фиксированным дискам.
  * Усилен парсер **`Enable_ReBAR_Windows.bat`**, добавлено MIT-уведомление **`xCuri0/ReBarUEFI`** в [`LICENSE`](LICENSE), обновлён детерминированный **30-файловый** ZIP и документация (`v2.0–v2.4.1`).
* **5 проверенных на живом железе оптимизаций BIOS `v2.4` в профиле `02_Performance_OC`** (`01_Safe_Stock` и откат по Clear CMOS остаются максимально консервативными):
  1. **Прямая маршрутизация прерываний (`APIC Physical Mode`)** — меньше накладных расходов при обработке IRQ.
  2. **Умная инициализация USB 3.0 (`xHCI Mode = Smart Auto`)** — быстрый и стабильный старт USB-портов без конфликта с оптимизациями питания.
  3. **Снято скрытое ограничение Turbo (`PERF_P_LIMIT = Disabled`)** — процессор не режет частоты по внутреннему P-state лимиту.
  4. **Приоритет отклика шины и кэша под нагрузкой ввода-вывода (`Workload Configuration = I/O Sensitive`)** — выше отзывчивость при работе NVMe, сети и видеокарты.
  5. **Отключено агрессивное энергосбережение встроенного регулятора CPU (`FIVR Efficiency Management = Disabled`)** — ровнее питание ядер при андервольте *(аппаратные защиты от перегрузки `OVP/OCP` строго сохранены)*.

---

## Что внутри архива

В детерминированном архиве **`X99TF_GHX99015_BIOS_Pack_v2.4.2.zip`** ровно **30 файлов**:

| Файл / папка | Назначение |
| :--- | :--- |
| **`01_Safe_Stock/`** и **`02_Performance_OC/`** | 6 сборок (12 образов BIOS): `*_8MB_FPT.bin` для Windows и `*_16MB_CH341A.bin` для программатора |
| **`flash.bat`** | Безопасный прошивальщик из Windows (SMBIOS/BitLocker/SHA-256 проверки, двойной бэкап 8+16 МБ, read-only режим `[0]` / `/check`) |
| **`Verify_X99TF_Windows.bat`** (+ `.ps1`) | Автономный read-only чекер Windows (`PreFlash` до прошивки и `PostFlash` после прошивки — Secure Boot 2023 CA, `PKfail`, TPM 2.0, `dbx`, uCode `0x00`) |
| **`Enable_ReBAR_Windows.bat`** (+ `.ps1`) | Включение/проверка Resizable BAR из Windows после перехода с `1_Legacy` на UEFI |
| **`SHA256SUMS.txt`** | Контрольные суммы SHA-256 всех 12 образов BIOS |
| **`tools/`** и **`docs/`** | Утилита Intel FPT (`fptw64.exe` + DLL) и инженерная документация [`docs/TECHNICAL.md`](docs/TECHNICAL.md) со скриншотами аудита |

---

## Какую сборку выбрать

Все прошивки разложены по схеме **`<профиль>/<режим>/`**. В каждой папке два файла:
* `*_8MB_FPT.bin` — **для прошивки из Windows** через `flash.bat`;
* `*_16MB_CH341A.bin` — **только для внешнего программатора** (чистый стоковый Flash Descriptor + Intel ME `9.1.37.1002` + BIOS).

### Быстрый выбор за 3 вопроса

1. **Какой у вас процессор?** Xeon E5 **v3** (Haswell-EP) → **`02_Performance_OC`**; Xeon E5 **v4** (Broadwell-EP) или максимальный сток → **`01_Safe_Stock`**.
2. **Системный диск GPT и видеокарта поддерживает UEFI GOP?** Да → **`2_UEFI_SB`** или **`3_UEFI_SB_TPM`**; если диск MBR (и не планируете `mbr2gpt`) или старая видеокарта без GOP → **`1_Legacy`**.
3. **Установлен ли физический 10-пиновый LPC-модуль TPM 2.0 в разъём `JLPC1`/`DEBUG1`?** *(На платформе Intel X99/C612 **нет встроенного fTPM**!)* Да → **`3_UEFI_SB_TPM`**; нет → **`2_UEFI_SB`**.

| Сборка (`<профиль>/<режим>`) | CPU | Диск / Видеокарта | Secure Boot + ReBAR | Аппаратный LPC TPM 2.0 | Кому подходит |
| :--- | :--- | :--- | :---: | :---: | :--- |
| **`01_Safe_Stock/1_Legacy`** | Xeon v4 / v3 (сток) | MBR / старая GPU | — | — | Максимально безопасный сток для MBR и видеокарт без GOP |
| **`01_Safe_Stock/2_UEFI_SB`** | Xeon v4 / v3 (сток) | GPT + UEFI GOP | ✅ | — | Стабильный сток с UEFI, Secure Boot и ReBAR без модуля TPM |
| **`01_Safe_Stock/3_UEFI_SB_TPM`** | Xeon v4 / v3 (сток) | GPT + UEFI GOP | ✅ | ✅ *(нужен LPC-модуль)* | Windows 11 + сток + физический модуль TPM 2.0 на `JLPC1` |
| **`02_Performance_OC/1_Legacy`** | Xeon v3 (анлок + UV) | MBR / старая GPU | — | — | Разгон/андервольт Xeon v3 на MBR-диске или GPU без GOP |
| **`02_Performance_OC/2_UEFI_SB`** | Xeon v3 (анлок + UV) | GPT + UEFI GOP | ✅ | — | **Популярный выбор для Xeon v3** без физического модуля TPM |
| **`02_Performance_OC/3_UEFI_SB_TPM`** | Xeon v3 (анлок + UV) | GPT + UEFI GOP | ✅ | ✅ *(нужен LPC-модуль)* | **Максимум для Xeon v3 + Windows 11** с модулем TPM 2.0 и античитами |

### Шаг 1. Выберите стартовый профиль

| Папка | Что включено сразу после прошивки | Кому подходит |
| :--- | :--- | :--- |
| **`01_Safe_Stock`** | Анлок Turbo Boost, без андервольта (`0 / 0 мВ`), динамический Ring, базовые C-States, память и контроллер памяти в `Auto`, все ядра активны | Максимальная стабильность «из коробки», **лучший выбор для Xeon E5 v4** или если хотите настроить всё вручную |
| **`02_Performance_OC`** | Анлок Turbo Boost, безопасный андервольт **`−50 мВ Core / −40 мВ Ring`**, лок Ring на максимум CPU (авто-ограничение под модель v3), отключённые глубокие C-States, быстрый старт POST, расширенный буфер чтения PCIe (`2048 B`), оптимизированный контроллер памяти, USB и питание CPU (включая новинки v2.3 + v2.4). **Частота и тайминги ОЗУ оставлены в `Auto`**, все ядра активны | **Рекомендуется для большинства Xeon E5 v3.** Мгновенный прирост отзывчивости и снижение задержек на любой памяти DDR4; сброс CMOS всегда вернёт `Safe Stock` |

> [!NOTE]
> Оба профиля используют один и тот же код BIOS — отличаются только стартовые настройки. Вы можете менять андервольт, Ring, C-States, MRRS и тайминги ОЗУ прямо в BIOS Setup без перепрошивки. Полная таблица отличий — в [`docs/TECHNICAL.md`](docs/TECHNICAL.md#полная-карта-настроек-02_performance_oc-vs-01_safe_stock).

### Шаг 2. Выберите режим загрузки

| Подпапка | Загрузка | Above 4G / ReBAR | Secure Boot (2011+2023) | TPM 2.0 | Когда выбирать |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **`1_Legacy`** | CSM (Legacy) | — | — | — | Windows на диске MBR, старая видеокарта без UEFI GOP |
| **`2_UEFI_SB`** | чистый UEFI | ✅ | ✅ | — | Windows 10/11 на диске GPT без аппаратного модуля TPM |
| **`3_UEFI_SB_TPM`** | чистый UEFI | ✅ | ✅ | ✅ | Windows 11 с физическим LPC-модулем TPM 2.0, античиты (Vanguard, FACEIT) |

> [!IMPORTANT]
> Меню Secure Boot и TPM в этом BIOS **скрыты** — нужный режим выбирается при прошивке.
> **На Intel X99 / C612 нет встроенного fTPM (Intel PTT отсутствует на Haswell/Broadwell-EP):** режим `3_UEFI_SB_TPM` требует **физический 10-пиновый LPC-модуль TPM 2.0** в разъёме `JLPC1`/`DEBUG1`. Если физического модуля нет — выбирайте `2_UEFI_SB`.

---

## Подготовка перед прошивкой (обязательный чек-лист)

1. **Распакуйте архив целиком в обычную папку на диске:** извлеките `X99TF_GHX99015_BIOS_Pack_v2.4.2.zip` локально (не запускайте `flash.bat` прямо из окна архиватора и не удаляйте `SHA256SUMS.txt`). Для быстрой pre-flight диагностики без прошивки запустите **`Verify_X99TF_Windows.bat -Mode PreFlash`** (или `flash.bat /check`; для снятия бэкапов из CLI добавьте **`flash.bat /check /backup`**).
2. **Windows 11 (24H2 / 25H2 / 26H2):** временно отключите **Безопасность Windows → Безопасность устройства → Изоляция ядра → Целостность памяти (HVCI)** и **Список заблокированных уязвимых драйверов Microsoft (`VulnerableDriverBlocklist`)**, затем перезагрузитесь. Иначе Windows заблокирует драйвер прошивальщика (`idrvdll32e.DLL`).
3. **BitLocker:** приостановите BitLocker или сохраните ключи восстановления для **всех** зашифрованных дисков (`C:`, `D:` и т.д.).
4. **Для `2_UEFI_SB` и `3_UEFI_SB_TPM` проверьте, что системный диск в формате GPT** (и видеокарта поддерживает UEFI GOP). При включённом Secure Boot режим CSM заблокирован, поэтому MBR-диск **не загрузится** — конвертируйте его **до прошивки** или выберите `1_Legacy`.
5. **После прошивки или сброса CMOS обязательно полностью обесточьте ПК на 10 секунд** (выключение + тумблер БП или кабель из розетки) — для корректного применения и отката энергосберегающих флагов CPU (`Energy Efficient Turbo`) нужна именно холодная перезагрузка по питанию.

### Как перевести диск из MBR в GPT (ДО прошивки UEFI-сборок)

Проверьте стиль разделов и номер системного диска в PowerShell:
```powershell
Get-Partition -DriveLetter C | Get-Disk
```
Если в столбце `PartitionStyle` указано **`MBR`**, сохраните важные файлы и выполните в `cmd` / PowerShell **от администратора** (подставьте ваш номер вместо `0`):
```bat
mbr2gpt /validate /disk:0 /allowFullOS
mbr2gpt /convert /disk:0 /allowFullOS
```
Если не хотите конвертировать — выбирайте сборку **`1_Legacy`**.

---

## Как прошить

### Из Windows — через `flash.bat` (рекомендуется)

1. Выполните чек-лист выше и запустите **`flash.bat`** от имени администратора *(можно начать с режима **`[0]`** или **`flash.bat /check /backup`** — полная диагностика и снятие бэкапов **без прошивки SPI**; `flash.bat /check` без `/backup` выполняет только диагностику без записи файлов бэкапа)*.
2. Выберите профиль (`1–2`) и режим загрузки (`1–3`).
3. Скрипт автоматически проверит модель платы, BitLocker (`ON`/`UNKNOWN` требуют явного ввода `BITLOCKER_OK`), снимет **8 МБ бэкап** (`backup_bios_8MB_<дата>.bin`) с проверкой UEFI-сигнатур `_FVH` и по возможности полный **16 МБ дамп** (`backup_full_16MB_<дата>.bin`) с файлами `.sha256`.
4. **Скопируйте бэкапы на флешку / в облако / на другой ПК**, затем введите `YES`.
5. Скрипт проверит целостность файла по `SHA256SUMS.txt`, прошьёт **только 8 МБ BIOS** (не трогая Flash Descriptor и Intel ME) и выполнит контрольную проверку.
   * **Быстрый откат 8 МБ бэкапа из Windows (пока ОС запущена, PowerShell от администратора из папки релиза):**
     ```powershell
     pushd tools; .\fptw64.exe -bios -f ..\backup_bios_8MB_<дата>.bin; if ($LASTEXITCODE -eq 0) { .\fptw64.exe -bios -verify ..\backup_bios_8MB_<дата>.bin }; popd
     ```
     *(Вариант для `cmd.exe` от администратора: `pushd tools` → `fptw64.exe -bios -f ..\backup_bios_8MB_<дата>.bin` → `if not errorlevel 1 fptw64.exe -bios -verify ..\backup_bios_8MB_<дата>.bin` → `popd`.)*
6. **Полностью выключите ПК и обесточьте блок питания на 10 секунд**, затем включите. Первый старт с тренировкой памяти займёт ~15–30 секунд.

### Программатором CH341A

Сначала снимите и сохраните свой оригинальный 16 МБ дамп, затем записывайте **`*_16MB_CH341A.bin`** на всю микросхему (`W25Q128` / `MX25L128`). **Никогда не шейте 16 МБ файл из Windows.**

---

## Что сделать после прошивки

### 1. Включить анлок Turbo Boost в Windows (для Xeon E5 v3)

Windows по умолчанию сама подгружает обновлённый микрокод, который отключает анлок. **На Windows 11 убедитесь, что Изоляция ядра (VBS / HVCI) выключена ДО переименования файла.** Выполните в PowerShell **от администратора**:

```powershell
takeown /f "C:\Windows\System32\mcupdate_GenuineIntel.dll"
icacls "C:\Windows\System32\mcupdate_GenuineIntel.dll" /grant "*S-1-5-32-544:F"
Rename-Item "C:\Windows\System32\mcupdate_GenuineIntel.dll" "mcupdate_GenuineIntel.dll.bak"
```

<details>
<summary>Вариант для <code>cmd</code> (от администратора)</summary>

```bat
takeown /f C:\Windows\System32\mcupdate_GenuineIntel.dll
icacls C:\Windows\System32\mcupdate_GenuineIntel.dll /grant *S-1-5-32-544:F
ren C:\Windows\System32\mcupdate_GenuineIntel.dll mcupdate_GenuineIntel.dll.bak
```

</details>

Перезагрузите ПК. Крупные обновления Windows, а также команды **`sfc /scannow`** и **`DISM /Online /Cleanup-Image /RestoreHealth`** восстанавливают этот файл — после них просто повторите переименование. В Linux отключите загрузку `intel-ucode` (или добавьте `dis_ucode_ldr`).

* **Как проверить:** запустите **CPU-Z** (*Bench → Stress CPU*) или **HWiNFO64** — все ядра должны держать максимальный Turbo Boost (в рамках лимитов питания), а в `02_Performance_OC` частота `LLC/Ring` держится стабильно без падений до `1200 МГц`.
* **Про WSL2 и античиты:** при микрокоде `0x00` держите VBS / HVCI выключенными; если нужны и античиты, и WSL2/Docker, сделайте два пункта загрузки через `bcdedit` (`hypervisorlaunchtype off` / `auto`).

### 2. Resizable BAR (ReBAR)

В сборках `2_UEFI_SB` и `3_UEFI_SB_TPM` **ReBAR уже включён**. Старые видеокарты без его поддержки (GTX 10/16, RTX 20) просто безопасно пропускаются.

Если вы ставили **`1_Legacy`**, а позже перевели диск на GPT и хотите включить UEFI + ReBAR:
1. В BIOS откройте `Advanced → CSM Configuration → Video = UEFI` → `F10` и **перезагрузитесь**.
2. Снова зайдите в BIOS: `Advanced → CSM Configuration → CSM Support = Disabled` и `Advanced → PCI Subsystem Settings → Above 4G Decoding = Enabled` → `F10` → загрузите Windows.
3. Запустите **`Enable_ReBAR_Windows.bat`** от имени администратора и перезагрузите ПК (поддерживаются флаги, например `Enable_ReBAR_Windows.bat -Action Status`).
4. Проверьте в **GPU-Z** (`Resizable BAR: Enabled`) или в Панели управления NVIDIA.

### 3. Проверка Secure Boot и системы (для `2_UEFI_SB` и `3_UEFI_SB_TPM`)

Запустите **`Verify_X99TF_Windows.bat`** от имени администратора *(строго режим чтения, никаких изменений ОС/UEFI/SPI)*: утилита проверит SMBIOS, живые `PK`/`KEK`/`db`/`dbx`, наличие всех ключей Microsoft 2023 CA, отсутствие `PKfail`, готовность TPM 2.0, микрокод `0x00` и убедится, что `EFI\Microsoft\Boot\bootmgfw.efi` не отозван в `dbx` *(для JSON-отчёта: `Verify_X99TF_Windows.bat -Mode PostFlash -Json`)*.

<details>
<summary>Ручная проверка в PowerShell (от администратора)</summary>

```powershell
Confirm-SecureBootUEFI
$pk  = [System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI -Name PK).Bytes)
$kek = [System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI -Name KEK).Bytes)
$db  = [System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI -Name db).Bytes)
[PSCustomObject]@{
  Community_PK   = ($pk -match 'HUANANZHI X99-TF Community Platform Key')
  AMI_Test_PK    = ($pk -match 'DO NOT TRUST|AMI Test PK|DO NOT SHIP')   # должно быть False
  KEK_2023       = ($kek -match 'KEK 2K CA 2023')
  Win_UEFI_2023  = ($db -match 'Windows UEFI CA 2023')
  MS_UEFI_2023   = ($db -match 'Microsoft UEFI CA 2023')
  OptROM_2023    = ($db -match 'Option ROM UEFI CA 2023')
  DBX_Bytes      = (Get-SecureBootUEFI -Name dbx).Bytes.Length  # 21292 (443 SHA-256)
}
```
Ожидаемо: `Confirm-SecureBootUEFI = True`, `AMI_Test_PK = False`, все флаги `*_2023 = True`, `Community_PK = True`, `DBX_Bytes = 21292`.

</details>

### 4. Верните защиты Windows после прошивки

После успешной прошивки драйвер Intel FPT (`idrvdll32e.DLL`) больше не нужен — обязательно восстановите временно отключённые защиты:
* **Список заблокированных уязвимых драйверов Microsoft (`VulnerableDriverBlocklist`):** включите обратно в **Безопасность Windows → Безопасность устройства → Изоляция ядра** (работает независимо от HVCI и не мешает анлоку Turbo Boost).
* **BitLocker:** возобновите защиту на всех дисках, где она была приостановлена (через панель управления BitLocker или в PowerShell от администратора: `Resume-BitLocker -MountPoint C:`).
* **Целостность памяти (HVCI):** включите обратно, если используете **Xeon E5 v4** или стоковый микрокод. На **Xeon E5 v3** с анлоком Turbo Boost (микрокод `0x00`) держите HVCI/VBS выключенными, оставив включённым `VulnerableDriverBlocklist`.

---

## Настройка и разгон в BIOS

Нажмите **`Del`** при включении. Все ключевые меню открыты, изменения сохраняются по `F10`.

| Что настраиваем | Где находится в BIOS | Рекомендация |
| :--- | :--- | :--- |
| **Андервольт ядер CPU** *(v3)* | `IntelRCSetup → OverClocking Feature → Processor` | `Offset Prefix = -`, начните с `Core Voltage Offset = 50` (`−50 мВ`). Удачные экземпляры держат `60–75 мВ` (двигайтесь по `5–10 мВ` с тестом в OCCT/играх). |
| **Лок и андервольт Ring / Uncore** *(v3)* | `IntelRCSetup → OverClocking Feature → CLR/Ring` | `CLR Max OC Ratio`: `30` = фиксация на максимуме вашего CPU (авто-ограничение под модель), `0` = динамическая частота. `Offset Prefix = -`, `CLR Voltage Offset = 40` (`−40 мВ`). Сильно снижает задержку кэша и ОЗУ. |
| **Лимит активных ядер** *(по желанию)* | `IntelRCSetup → Processor Configuration → Per-Socket Configuration → CPU Socket 0 Configuration → Cores Enabled` | `0` = все ядра. На 14–18-ядерных Xeon для игр иногда ставят `10–12` ядер ради более высокого буста и меньшего нагрева VRM. |
| **Лимиты мощности PL1 / PL2** | `IntelRCSetup → Advanced Power Management Configuration → SOCKET RAPL Config` | По умолчанию `200 W / 250 W / 56 s`. Если VRM сильно греется, снизьте `Long Dur Pwr Limit` (`PL1`) до `130–160 W`. |
| **Энергосбережение C-States** | `IntelRCSetup → Advanced Power Management Configuration → CPU C State Control` | Для минимума задержек: `Package C State limit = C0/C1`, `C3/C6/C1E = Disable` (уже выставлено в `02_Performance_OC`). |
| **Частота, тайминги и `tREFI` ОЗУ** | `IntelRCSetup → Memory Configuration → Memory Frequency` и `Memory Timings & Voltage Override` | Потолок DDR4: **2133 МГц** на Xeon v3 и **2400 МГц** на Xeon v4. Переключение `DIMM profile = MANUAL` открывает тайминги, `Command Timing` (`1N`/`2N`) и **`Refresh Rate`** (`tREFI`, можно поднять до **`32760`** при хорошем обдуве). **Осторожно:** в `MANUAL` уже вписаны 10 жёстких таймингов под чипы **Micron** (`tCL=12, tRP=12, tRCD=12, tRAS=28, tWR=12, tRFC=200, tRRD=4, tRTP=6, tFAW=16, tCWL=11`) — на другой памяти сначала сбросьте ненужные поля в `0` (`Auto`) или ослабьте до `F10`! |
| **PCIe и `Maximum Read Request`** | `Advanced → PCI Subsystem Settings → PCI Express Settings` | `Relaxed Ordering = Enabled`, `Extended Tag = Enabled`, `Maximum Read Request` (`2048 Bytes` в `02_Performance_OC`, `Auto` в `01_Safe_Stock`). |
| **Защита VRM (PROCHOT#)** | `IntelRCSetup → Advanced Power Management Configuration → CPU Thermal Management` | Оставьте `Bi-directional PROCHOT# = Bidirectional (normal input response)`. |
| **Кривая вентилятора CPU** | `Advanced → Hardware Monitor` | Точки `T1–T5`, `PWM1–PWM4`. `T5` (`78 °C`) корректно задаёт порог 100% оборотов и не сбрасывается после сна S3. |

> [!TIP]
> **Простой план тюнинга после прошивки `02_Performance_OC`:**
> 1. Погоняйте базовые `−50 / −40 мВ` + лок Ring в OCCT/играх 10–15 минут.
> 2. При желании попробуйте `−60 / −45 мВ` или `−65 / −45 мВ`; при BSOD ослабьте на `5–10 мВ`.
> 3. Для ОЗУ переключите `DIMM profile = MANUAL`, **сразу ослабьте или обнулите (`0`) предзаполненные тайминги Micron под вашу память**, поднимите `Refresh Rate` (`tREFI`) до `32760` и проверьте в **TestMem5 (Anta777)**.
> 4. Если после разгона чёрный экран — **обесточьте ПК на 10 секунд и замкните `JCMOS`**: BIOS чисто вернётся на `01_Safe_Stock` без программатора!

> [!WARNING]
> **Что лучше не трогать:**
> * **`UFS`** (`IntelRCSetup → Advanced Power Management Configuration`) — оставьте **`Enabled`** (иначе упадёт пропускная способность ОЗУ).
> * **`MSR Lock Control`** (`Processor Configuration`) — оставьте **`Enable`** (иначе отключается виртуализация `Intel VT-x`).
> * **`Fast Boot`** — оставьте **`Disabled`** (стабильная инициализация USB/PCIe/ReBAR).
> * **`Memory Voltage`** — на X99-TF напряжение DDR4 аппаратно зафиксировано на `1.20 V` и из BIOS не меняется. Подробный список неактивных (NO-OP) пунктов BIOS есть в [`docs/TECHNICAL.md`](docs/TECHNICAL.md#пункты-ifr-no-op-и-особенности-платформы).

### Живой ориентир производительности
Стенд: **Xeon E5-2696 v3 (`12C/24T`, `−65 / −45 мВ`, Ring `3000 МГц`)** + **4×8 ГБ ECC DDR4-2133 (`12-12-12-28-200-1T`, `tREFI=32760`)** + **RTX 5070 Ti (ReBAR 16 ГБ)**:
* **AIDA64 Cache & Memory:** `Read 65 977 МБ/с` | `Write 47 503 МБ/с` | `Copy 57 373 МБ/с` | `Latency 75.9 нс` | `L3 27.1 нс` | `Ring 3000 МГц` без просадок.
* **Задержка ОЗУ (256 МБ pointer-chase):** снижена с `110.4 нс` до **`95.2 нс` (`−15.2 нс`)**.

---

## Модуль TPM 2.0

* Проверен 10-контактный модуль **TPM-LPC-X2 (Infineon SLB9665)** — работает со сборками **`3_UEFI_SB_TPM`**.
* Разъём на плате подписан **`JLPC1`** или **`DEBUG1`**.
* Ставьте и снимайте модуль **только на полностью обесточенном ПК**, заранее сверив ключ (пустой пин) и `Pin 1`.
* Проверка в Windows: `Win + R` → `tpm.msc` (версия `2.0`, статус «готов к использованию») или `Get-Tpm` в PowerShell.

---

## Если что-то пошло не так

| Проблема | Причина | Решение |
| :--- | :--- | :--- |
| `fptw64.exe -i` в `flash.bat` выдаёт ошибку драйвера на Windows 11 | Активна Изоляция ядра (HVCI) или `VulnerableDriverBlocklist` | Отключите HVCI и список блокировки драйверов в Безопасности Windows, перезагрузитесь и запустите `flash.bat` снова |
| `flash.bat` показывает `BitLocker = UNKNOWN` | Служба/утилита BitLocker недоступна или есть том в неопределённом состоянии | Проверьте статус дисков вручную (`manage-bde -status`), сохраните ключи восстановления и только после этого подтвердите `BITLOCKER_OK` |
| `Verify_X99TF_Windows.bat` предупреждает, что `bootmgfw.efi` не подписан `2023 CA` | В UEFI ключи Microsoft 2023 уже активны, но Windows ещё не обновила загрузчик на ESP | Установите свежие обновления Windows Update и перезагрузитесь — Windows сама обновит `bootmgfw.efi` на версию 2023 CA |
| После `2_UEFI_SB` / `3_UEFI_SB_TPM` не видит загрузочный диск | Windows стоит на MBR (при Secure Boot режим CSM заблокирован) | Загрузитесь с флешки Windows / WinPE в UEFI и выполните `mbr2gpt /convert /disk:N`, либо прошейте `1_Legacy` |
| Чёрный экран после ручного разгона ОЗУ или андервольта | Слишком агрессивные тайминги или смещение напряжения | Обесточьте ПК на 10 секунд (выключите БП) и замкните `JCMOS` (или выньте батарейку на 1–2 мин) — плата откатится на `01_Safe_Stock`, сохранив ваш режим UEFI/SB/TPM |
| Синие экраны / зависания на `02_Performance_OC` (Xeon v3) | Конкретный экземпляр CPU не держит `−50 / −40 мВ` или макс. Ring | Зайдите в `OverClocking Feature` и ослабьте оффсет (например `−30 / −20 мВ` или `0 / 0`) либо поставьте `CLR Max OC Ratio = 0` → `F10`. После возврата `Energy Efficient Turbo` сделайте полный холодный цикл БП на 10 сек |
| Чёрный экран на старой видеокарте в UEFI | У видеокарты нет UEFI GOP | Используйте **`1_Legacy`** (прошейте с картой с GOP из Windows или через CH341A) |
| Флешка Ventoy / Linux пишет `Security Violation` | Загрузчик не подписан ключами Microsoft | В `MokManager` выберите `Enroll hash/key from disk` (для загрузчиков на базе `shim`); для неподписанных утилит без `shim` используйте `1_Legacy` |

---

## Проверка качества и ключи безопасности

Все **6 сборок (12 образов BIOS)** и **30-файловый детерминированный архив `v2.4.2`** прошли 10-ступенчатый оффлайн-аудит и проверку в C++ **`UEFITool NE alpha 76`** (**0** следов `PKfail`, **443** отзыва `dbx`, 100% побайтовое совпадение ZIP). Подробные скриншоты верификатора, карта регистров и методика проверки — в [`docs/TECHNICAL.md`](docs/TECHNICAL.md).

![v2.4.2 Verification Scorecard](docs/v24_scorecard.png)

* **Контрольные суммы всех 12 образов:** [`SHA256SUMS.txt`](SHA256SUMS.txt). Быстрая проверка в PowerShell:
  ```powershell
  Get-FileHash .\02_Performance_OC\3_UEFI_SB_TPM\*.bin -Algorithm SHA256
  ```
* **Отпечаток публичного ключа `HUANANZHI X99-TF Community Platform Key` (`PK`, 2026–2056):**
  * SHA-256 (DER): `b1fecc141eda830114a71025bdae4f75ebf0061434fb8ffc916d266feebc6295`
  * Приватный ключ создаётся на один раз во время сборки релиза и **сразу перезаписывается нулями и удаляется** — его нет ни в репозитории, ни у автора.

---

## Лицензия

Сборка и аудит: **pavelcanton**. Скрипты, документация и встроенный драйвер `ReBarDxe` ([`xCuri0/ReBarUEFI`](https://github.com/xCuri0/ReBarUEFI)) распространяются по лицензии **MIT** (см. [`LICENSE`](LICENSE)). Модули прошивки, Intel ME, микрокоды и утилита Intel FPT (`tools/`) принадлежат их правообладателям. Прошивайте на свой страх и риск.

<div align="center">
  <sub><a href="#huananzhi-x99-tf--модифицированный-bios-v242">↑ Наверх</a> · <a href="docs/TECHNICAL.md">Техническая документация</a> · <a href="README.en.md">English Version</a></sub>
</div>
