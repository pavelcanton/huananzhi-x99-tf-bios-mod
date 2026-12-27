<div align="center">

# Huananzhi X99-TF — Modded BIOS Pack v2.4.2

**Ready-to-flash firmware & tooling pack for HUANANZHI X99-TF (`GHX99015`, [Koshak1013](https://github.com/Koshak1013/HuananzhiX99_BIOS_mods) 2020-05-25 base)**

<p>
  <a href="https://github.com/pavelcanton/huananzhi-x99-tf-bios-mod/releases/latest"><img src="https://img.shields.io/badge/Release-v2.4.2_Latest-10b981?style=for-the-badge&logo=github" alt="Release v2.4.2 Latest"></a>
  <a href="#project-status-feature-complete"><img src="https://img.shields.io/badge/Status-Feature_Complete-0ea5e9?style=for-the-badge" alt="Status Feature Complete"></a>
  <a href="docs/TECHNICAL.en.md"><img src="https://img.shields.io/badge/Audit-10%2F10_PASS-22c55e?style=for-the-badge" alt="Audit 10/10 PASS"></a>
  <a href="#verification--key-transparency"><img src="https://img.shields.io/badge/Secure_Boot-2011%2B2023_%E2%80%A2_0_PKfail-3b82f6?style=for-the-badge" alt="Secure Boot 2011+2023 0 PKfail"></a>
  <a href="#choosing-a-build"><img src="https://img.shields.io/badge/Features-TPM_2.0_%2B_ReBAR-6366f1?style=for-the-badge" alt="TPM 2.0 + ReBAR"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-64748b?style=for-the-badge" alt="MIT License"></a>
</p>

[🇷🇺 Русский](README.md) · **🇬🇧 English** · [⚙️ Technical Reference & Audit](docs/TECHNICAL.en.md) · [⬇️ Download ZIP (v2.4.2)](https://github.com/pavelcanton/huananzhi-x99-tf-bios-mod/releases/latest)

[Status](#project-status-feature-complete) · [What's New](#whats-new-in-v24--v241--v242) · [Pack Contents](#whats-inside-the-pack) · [Choosing a Build](#choosing-a-build) · [Checklist](#pre-flash-checklist-mandatory-prerequisites) · [How to Flash](#how-to-flash) · [Post-Flash](#post-flash-steps) · [BIOS Tuning](#bios-tuning-guide) · [TPM 2.0](#tpm-20-module) · [Troubleshooting](#troubleshooting) · [Checksums & Keys](#verification--key-transparency)

</div>

---

### What You Get Out of the Box

* **Xeon E5 v3 Turbo Boost Unlock** plus **live CPU undervolting and Ring/Uncore frequency lock directly in BIOS Setup** — every change persists reliably via `F10`.
* **Clean Secure Boot (Microsoft 2011 + 2023 CAs + March 2026 `dbx` revocations)** completely free of the compromised `PKfail` test key, plus ready-to-flash **TPM 2.0** and **Resizable BAR** builds.
* **Quiet, predictable CPU fan control** — fixes the forced 100% fan ramp at 70 °C and fan curve reset after S3 sleep.
* **Safe Windows flashing & verification:** interactive `flash.bat` with zero-flash diagnostic/backup mode (`[0]` / `/check`) plus standalone read-only `Verify_X99TF_Windows.bat`.
* **Guaranteed safe recovery:** clearing CMOS via `JCMOS` always restores the ultra-stable `01_Safe_Stock` baseline.

> [!TIP]
> **Download everything in one archive:** [Releases page](https://github.com/pavelcanton/huananzhi-x99-tf-bios-mod/releases/latest) → **`X99TF_GHX99015_BIOS_Pack_v2.4.2.zip`** *(30 files)*.
> Looking for register offsets, binary patches, `Capstone`/`IFR` verification details, and full `v2.0–v2.4.2` changelog? See [`docs/TECHNICAL.en.md`](docs/TECHNICAL.en.md).

> [!CAUTION]
> **For HUANANZHI X99-TF (`GHX99014` / `GHX99015`) ONLY!** Do not flash onto other X99 boards (`X99-TF-Q`, `MAX`, `SE`, `Gaming`, Machinist, Kllisre, Qiyida, etc.) — high risk of bricking requiring an external SPI programmer.
>
> **Power limits are unlocked (`PL1 = 200 W`, `PL2 = 250 W`, `Tau = 56 s`).** On 10–18-core Xeons under sustained load, ensure active VRM cooling or lower `PL1` inside BIOS Setup (see [BIOS Tuning Guide](#bios-tuning-guide)).

---

## Project Status: Feature-Complete

> [!NOTE]
> **The `v2.4.x` branch has reached the safe firmware ceiling of HUANANZHI X99-TF (`GHX99015`) — this is most likely the final major BIOS release.**
>
> * Every real, hardware-verified, safe optimization on Intel Haswell-EP / C612 is already built in and verified (NVRAM `F10` persistence, `NalexOverclock V4.2`, `SmartFan V3 + S3`, clean 2011+2023 Secure Boot with `0 PKfail`, ReBAR, MRRS, and all live-proven `V4.7`/`V4.8` register tweaks).
> * Every remaining untouched AMI IFR knob was audited at binary level and confirmed to be either a **firmware NO-OP** (zero executable consumer) or a **high-risk Tier-2 flag** carrying POST, USB, TPM, DRAM, or FIVR safety hazards — pushing further would risk bricking or instability for negligible gains (see [`docs/TECHNICAL.en.md`](docs/TECHNICAL.en.md#why-v24x-is-the-safe-firmware-ceiling)).
> * The project now enters **Feature-Complete / Maintenance-Only** mode: targeted tooling fixes or future `dbx` refreshes may still happen if needed, but no further experimental BIOS mods are planned. **Thank you to everyone who downloaded, tested, and used these builds!**

---

## What's New in v2.4 / v2.4.1 / v2.4.2

* **Reliability & Compliance Patch `v2.4.2`** *(all 12 BIOS ROM binaries are byte-for-byte identical to `v2.4` and `v2.4.1` — no need to reflash)*:
  * Hardened **`Verify_X99TF_Windows.ps1` / `.bat`**: fail-closed PostFlash checks (rejecting `HashMismatch`, disabled Secure Boot, `SetupMode=1`, `AuditMode=1`, multi-cert `PK`, or missing `dbx`), embedded PE PKCS#7 inspection for `Windows UEFI CA 2023` with pinned DER/SPKI SHA-256 hashes, full separation of image vs certificate revocations (`EFI_CERT_X509_SHA256/384/512`, `EFI_CERT_X509`), `PKfail` scanning strictly limited to trust stores (`PK`/`KEK`/`db`), OS-disk-preferred ESP lookup, and safe per-invocation positional/quoted CLI parsing in `.bat` (works in interactive `cmd.exe`, nested `call`, and quoted invocations).
  * Hardened **`flash.bat`** (`WORK_DIR=%~dp0` anchor, `Global\X99TF_SPI_Flash_Lock` mutex, 16 MB CH341A backup header validation `0x0FF0A55A` + `_FVH`, pinned SHA-256 verification of `tools/`, `UEFI_OK` Legacy/MBR gate, locked BitLocker volume checks, and `[0]`/`/check /backup` fixes) and **`Enable_ReBAR_Windows.{bat,ps1}`** (`-Action Check`, `PSScriptAnalyzer 0/0/0`, unified 2-layer per-invocation parser without `!cmdcmdline!` extraction).
  * Updated [`LICENSE`](LICENSE): enumerated all 5 original scripts in the MIT scope, added verbatim Microsoft `secureboot_objects` (`BSD-2-Clause-Patent`) and Intel Microcode License notices, and removed the stale AMI Secure Boot certificate reference.
  * Fixed documentation inaccuracies (`docs/TECHNICAL.en.md`, `flash.bat /check /backup`) and updated `.gitignore` / `.gitattributes`.
* **Tooling & Security Patch `v2.4.1`** *(all 12 BIOS ROM binaries are byte-for-byte identical to `v2.4` — no need to reflash if you are already running `v2.4`)*:
  * Added standalone read-only Windows verifier **`Verify_X99TF_Windows.bat`** (`.ps1`): `-Mode PreFlash` audits SMBIOS, HVCI/Blocklist, BitLocker, and UEFI/GPT; `-Mode PostFlash` validates live Secure Boot 2023 CAs, zero `PKfail`, TPM 2.0, CPU microcode `0x00`, and `ESP bootmgfw.efi` Authenticode/live-`dbx` non-revocation.
  * Hardened **`flash.bat`** with zero-flash **`[0]` / `/check`** diagnostic & dual 8+16 MB backup mode and stricter SMBIOS/BitLocker guards across all fixed drives.
  * Hardened **`Enable_ReBAR_Windows.bat`** CLI parsing, added the **`xCuri0/ReBarUEFI`** MIT license notice to [`LICENSE`](LICENSE), updated the deterministic **30-file** ZIP pack, and refreshed docs (`v2.0–v2.4.1`).
* **5 live-proven `v2.4` hardware optimizations promoted into `02_Performance_OC`** (`01_Safe_Stock` and Clear CMOS rollback remain conservative):
  1. **Direct interrupt delivery (`APIC Physical Mode`)** — lower interrupt routing overhead.
  2. **Smart USB 3.0 handoff (`xHCI Mode = Smart Auto`)** — faster, cleaner USB initialization without conflicting with power optimizations.
  3. **Hidden Turbo cap removed (`PERF_P_LIMIT = Disabled`)** — prevents internal P-state ceiling throttling.
  4. **I/O-responsive Ring/Uncore behavior (`Workload Configuration = I/O Sensitive`)** — snappier response under NVMe, networking, and GPU bursts.
  5. **Cleaner CPU rail transients (`FIVR Efficiency Management = Disabled`)** — steadier voltage delivery under undervolting *(hardware `OVP/OCP` FIVR Faults protection remains strictly ON)*.

---

## What's Inside the Pack

The deterministic **`X99TF_GHX99015_BIOS_Pack_v2.4.2.zip`** archive contains exactly **30 files**:

| File / Folder | Purpose |
| :--- | :--- |
| **`01_Safe_Stock/`** & **`02_Performance_OC/`** | 6 builds (12 BIOS images): `*_8MB_FPT.bin` for Windows flashing and `*_16MB_CH341A.bin` for external programmers |
| **`flash.bat`** | Hardened Windows flasher (SMBIOS/BitLocker/SHA-256 guards, mandatory 8+16 MB backups, read-only `[0]` / `/check` mode) |
| **`Verify_X99TF_Windows.bat`** (+ `.ps1`) | Standalone read-only Windows verifier (`PreFlash` pre-flight & `PostFlash` Secure Boot 2023 CA / `PKfail` / TPM 2.0 / `dbx` / uCode `0x00`) |
| **`Enable_ReBAR_Windows.bat`** (+ `.ps1`) | Enables or checks Resizable BAR from Windows after migrating `1_Legacy` installs to UEFI |
| **`SHA256SUMS.txt`** | SHA-256 checksum manifest for all 12 BIOS binaries |
| **`tools/`** & **`docs/`** | Intel FPT (`fptw64.exe` + DLLs) and engineering reference [`docs/TECHNICAL.en.md`](docs/TECHNICAL.en.md) with audit captures |

---

## Choosing a Build

Folder layout: **`<profile>/<mode>/`**, each containing two binaries:
* `*_8MB_FPT.bin` — **for flashing from Windows** using `flash.bat`;
* `*_16MB_CH341A.bin` — **for external SPI programmers only** (clean stock Flash Descriptor + Intel ME `9.1.37.1002` + BIOS).

### Quick Pick in 3 Questions

1. **Which CPU do you run?** Xeon E5 **v3** (Haswell-EP) → **`02_Performance_OC`**; Xeon E5 **v4** (Broadwell-EP) or pure stock baseline → **`01_Safe_Stock`**.
2. **Is your OS drive GPT and does your GPU support UEFI GOP?** Yes → **`2_UEFI_SB`** or **`3_UEFI_SB_TPM`**; MBR drive (without `mbr2gpt`) or legacy non-GOP GPU → **`1_Legacy`**.
3. **Do you have a physical 10-pin LPC TPM 2.0 module installed on `JLPC1`/`DEBUG1`?** *(Intel X99/C612 has **NO built-in fTPM**!)* Yes → **`3_UEFI_SB_TPM`**; No → **`2_UEFI_SB`**.

| Build (`<profile>/<mode>`) | CPU | Disk / GPU | Secure Boot + ReBAR | Physical LPC TPM 2.0 | Best Use Case |
| :--- | :--- | :--- | :---: | :---: | :--- |
| **`01_Safe_Stock/1_Legacy`** | Xeon v4 / v3 (stock) | MBR / legacy GPU | — | — | Safest stock baseline for MBR installs or non-GOP GPUs |
| **`01_Safe_Stock/2_UEFI_SB`** | Xeon v4 / v3 (stock) | GPT + UEFI GOP | ✅ | — | Stock stability with UEFI, Secure Boot, and ReBAR (no TPM header) |
| **`01_Safe_Stock/3_UEFI_SB_TPM`** | Xeon v4 / v3 (stock) | GPT + UEFI GOP | ✅ | ✅ *(LPC module req.)* | Windows 11 + stock stability + physical TPM 2.0 on `JLPC1` |
| **`02_Performance_OC/1_Legacy`** | Xeon v3 (unlock + UV) | MBR / legacy GPU | — | — | Tuned Xeon v3 performance on MBR disks or non-GOP GPUs |
| **`02_Performance_OC/2_UEFI_SB`** | Xeon v3 (unlock + UV) | GPT + UEFI GOP | ✅ | — | **Most popular Xeon v3 build** without a physical TPM module |
| **`02_Performance_OC/3_UEFI_SB_TPM`** | Xeon v3 (unlock + UV) | GPT + UEFI GOP | ✅ | ✅ *(LPC module req.)* | **Full Xeon v3 + Windows 11 build** with LPC TPM 2.0 & anti-cheats |

### Step 1. Pick Your Starting Profile

| Folder | Active Right After Flashing | Best For |
| :--- | :--- | :--- |
| **`01_Safe_Stock`** | Turbo Boost Unlock, no undervolt (`0 / 0 mV`), dynamic Ring, standard C-States, RAM & memory controller on `Auto`, all cores enabled | Maximum out-of-the-box stability, **best choice for Xeon E5 v4**, or tuning from scratch |
| **`02_Performance_OC`** | Turbo Boost Unlock, safe **`−50 mV Core / −40 mV Ring`** undervolt, auto-clamped max Ring lock (Xeon v3), deep C-States OFF, faster POST, PCIe `2048 B` read request size, tuned memory controller, USB, and CPU power delivery (including all v2.3 + v2.4 tweaks). **RAM speed & timings stay on `Auto`**, all cores enabled | **Recommended for most Xeon E5 v3 CPUs.** Instant latency & responsiveness boost on any DDR4 kit; Clear CMOS always reverts to `Safe Stock` |

> [!NOTE]
> Both profiles share identical BIOS code — only starting settings differ. You can edit voltages, Ring lock, C-States, MRRS, or RAM timings anytime in BIOS Setup without reflashing. Full byte-level comparison: [`docs/TECHNICAL.en.md`](docs/TECHNICAL.en.md#complete-02_performance_oc-vs-01_safe_stock-settings-map).

### Step 2. Pick Your Boot Mode

| Subfolder | Boot Mode | Above 4G / ReBAR | Secure Boot (2011+2023) | TPM 2.0 | Use Case |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **`1_Legacy`** | CSM (Legacy) | — | — | — | MBR Windows installs, older GPUs without UEFI GOP |
| **`2_UEFI_SB`** | Pure UEFI | ✅ | ✅ | — | GPT Windows 10/11 without a hardware TPM module |
| **`3_UEFI_SB_TPM`** | Pure UEFI | ✅ | ✅ | ✅ | Windows 11 with physical LPC TPM 2.0 module, anti-cheats (Vanguard, FACEIT) |

> [!IMPORTANT]
> Secure Boot and TPM menus are **hidden** in this BIOS — choose your desired boot mode when flashing.
> **Intel X99 / C612 has NO built-in fTPM (Intel PTT is absent on Haswell/Broadwell-EP):** `3_UEFI_SB_TPM` requires a **physical 10-pin LPC TPM 2.0 module** on the `JLPC1`/`DEBUG1` header. Without a physical module, choose `2_UEFI_SB`.

---

## Pre-Flash Checklist (Mandatory Prerequisites)

1. **Extract the entire ZIP archive to a local folder:** unpack `X99TF_GHX99015_BIOS_Pack_v2.4.2.zip` completely (never run `flash.bat` from inside an archive preview, and keep `SHA256SUMS.txt` next to it). For quick read-only pre-flight checks before flashing, run **`Verify_X99TF_Windows.bat -Mode PreFlash`** (or `flash.bat /check`; append **`/backup`** — `flash.bat /check /backup` — to also capture SPI backups from CLI).
2. **Windows 11 (24H2 / 25H2 / 26H2):** temporarily disable **Windows Security → Device Security → Core Isolation → Memory Integrity (HVCI)** and **Microsoft Vulnerable Driver Blocklist (`VulnerableDriverBlocklist`)**, then reboot. Otherwise Windows blocks Intel FPT's driver (`idrvdll32e.DLL`).
3. **BitLocker:** suspend BitLocker or save Recovery Keys for **all** encrypted fixed drives (`C:`, `D:`, etc.).
4. **Before flashing `2_UEFI_SB` or `3_UEFI_SB_TPM`, verify your OS drive uses GPT** (and your GPU supports UEFI GOP). CSM is locked out while Secure Boot is enabled, so MBR drives **will not boot** — convert **before flashing** or pick `1_Legacy`.
5. **Perform a full 10-second PSU AC power-off cycle after flashing or Clear CMOS** (shut down + flip PSU switch or unplug power for 10s) so CPU power flags (`Energy Efficient Turbo`) latch or clear cleanly.

### Converting MBR to GPT (BEFORE Flashing UEFI Modes)

Check your OS disk number and partition style in PowerShell:
```powershell
Get-Partition -DriveLetter C | Get-Disk
```
If `PartitionStyle` is **`MBR`**, back up important data and run in an elevated `cmd` / PowerShell (replace `0` with your disk number):
```bat
mbr2gpt /validate /disk:0 /allowFullOS
mbr2gpt /convert /disk:0 /allowFullOS
```
Prefer not to convert? Choose **`1_Legacy`**.

---

## How to Flash

### From Windows — `flash.bat` (Recommended)

1. Complete the checklist above and run **`flash.bat`** as Administrator *(tip: pick option **`[0]`** or run **`flash.bat /check /backup`** first for full read-only diagnostics and backups with **zero SPI writes**; `flash.bat /check` alone runs diagnostics without writing backup files)*.
2. Select your profile (`1–2`) and boot mode (`1–3`).
3. The script verifies the motherboard and BitLocker (both `ON` and `UNKNOWN` require typing `BITLOCKER_OK`), captures an **8 MB Windows-restorable backup** (`backup_bios_8MB_<timestamp>.bin`) validated for UEFI `_FVH` headers plus a full **16 MB CH341A dump** (`backup_full_16MB_<timestamp>.bin`, when supported), and saves `.sha256` checksums.
4. **Copy both backups to a USB stick / cloud / another PC**, then type `YES`.
5. The script verifies SHA-256 against `SHA256SUMS.txt`, flashes **only the 8 MB BIOS region** (leaving Flash Descriptor and Intel ME untouched), and runs full verification.
   * **Restoring the 8 MB backup from Windows (while OS is running, elevated PowerShell from the release folder):**
     ```powershell
     pushd tools; .\fptw64.exe -bios -f ..\backup_bios_8MB_<timestamp>.bin; if ($LASTEXITCODE -eq 0) { .\fptw64.exe -bios -verify ..\backup_bios_8MB_<timestamp>.bin }; popd
     ```
     *(Elevated `cmd.exe` equivalent: `pushd tools` → `fptw64.exe -bios -f ..\backup_bios_8MB_<timestamp>.bin` → `if not errorlevel 1 fptw64.exe -bios -verify ..\backup_bios_8MB_<timestamp>.bin` → `popd`.)*
6. **Power off completely and disconnect PSU AC power for 10 seconds**, then boot. First memory training takes ~15–30 seconds.

### External CH341A Programmer

Dump and save your original 16 MB SPI chip first, then write **`*_16MB_CH341A.bin`** to the full chip (`W25Q128` / `MX25L128`). **Never flash a 16 MB file from Windows.**

---

## Post-Flash Steps

### 1. Enable Xeon E5 v3 Turbo Boost Unlock in Windows

Windows loads a microcode update by default that disables Turbo Boost Unlock. **On Windows 11, confirm Core Isolation (VBS / HVCI) is disabled BEFORE renaming the file.** Run in elevated PowerShell:

```powershell
takeown /f "C:\Windows\System32\mcupdate_GenuineIntel.dll"
icacls "C:\Windows\System32\mcupdate_GenuineIntel.dll" /grant "*S-1-5-32-544:F"
Rename-Item "C:\Windows\System32\mcupdate_GenuineIntel.dll" "mcupdate_GenuineIntel.dll.bak"
```

<details>
<summary>Alternative for <code>cmd</code> (Administrator)</summary>

```bat
takeown /f C:\Windows\System32\mcupdate_GenuineIntel.dll
icacls C:\Windows\System32\mcupdate_GenuineIntel.dll /grant *S-1-5-32-544:F
ren C:\Windows\System32\mcupdate_GenuineIntel.dll mcupdate_GenuineIntel.dll.bak
```

</details>

Reboot. Major Windows updates as well as **`sfc /scannow`** and **`DISM /Online /Cleanup-Image /RestoreHealth`** restore this file — simply rename it again afterward. On Linux, skip `intel-ucode` (or pass `dis_ucode_ldr`).

* **Verify:** run **CPU-Z** (*Bench → Stress CPU*) or **HWiNFO64** — all cores should hit full all-core Turbo Boost (up to power limits), and on `02_Performance_OC` `LLC/Ring` stays locked without dropping to `1200 MHz`.
* **WSL2 & anti-cheats:** keep VBS / HVCI disabled under microcode `0x00`; if you need both anti-cheats and WSL2/Docker, create two `bcdedit` boot entries (`hypervisorlaunchtype off` / `auto`).

### 2. Resizable BAR (ReBAR)

`2_UEFI_SB` and `3_UEFI_SB_TPM` ship with **ReBAR already enabled**. Older GPUs without ReBAR support (GTX 10/16, RTX 20) are safely skipped.

If you flashed **`1_Legacy`** and later migrated to GPT/UEFI, follow this 2-reboot sequence:
1. In BIOS go to `Advanced → CSM Configuration → Video = UEFI` → press `F10` and **reboot**.
2. Re-enter BIOS: set `Advanced → CSM Configuration → CSM Support = Disabled` and `Advanced → PCI Subsystem Settings → Above 4G Decoding = Enabled` → `F10` → boot Windows.
3. Run **`Enable_ReBAR_Windows.bat`** as Administrator and reboot (CLI flags supported, e.g. `Enable_ReBAR_Windows.bat -Action Status`).
4. Verify in **GPU-Z** (`Resizable BAR: Enabled`) or NVIDIA Control Panel.

### 3. Verify Secure Boot & Platform State (`2_UEFI_SB` & `3_UEFI_SB_TPM`)

Run **`Verify_X99TF_Windows.bat`** as Administrator *(strictly read-only — zero OS/UEFI/SPI writes)*: it checks SMBIOS, live `PK`/`KEK`/`db`/`dbx`, Microsoft 2023 CA presence, zero `PKfail`, TPM 2.0 readiness, microcode `0x00`, and confirms `EFI\Microsoft\Boot\bootmgfw.efi` is not revoked in live `dbx` *(for JSON output: `Verify_X99TF_Windows.bat -Mode PostFlash -Json`)*.

<details>
<summary>Manual verification snippet for elevated PowerShell</summary>

```powershell
Confirm-SecureBootUEFI
$pk  = [System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI -Name PK).Bytes)
$kek = [System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI -Name KEK).Bytes)
$db  = [System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI -Name db).Bytes)
[PSCustomObject]@{
  Community_PK   = ($pk -match 'HUANANZHI X99-TF Community Platform Key')
  AMI_Test_PK    = ($pk -match 'DO NOT TRUST|AMI Test PK|DO NOT SHIP')   # must be False
  KEK_2023       = ($kek -match 'KEK 2K CA 2023')
  Win_UEFI_2023  = ($db -match 'Windows UEFI CA 2023')
  MS_UEFI_2023   = ($db -match 'Microsoft UEFI CA 2023')
  OptROM_2023    = ($db -match 'Option ROM UEFI CA 2023')
  DBX_Bytes      = (Get-SecureBootUEFI -Name dbx).Bytes.Length  # 21292 (443 SHA-256)
}
```
Expected: `Confirm-SecureBootUEFI = True`, `AMI_Test_PK = False`, all `*_2023 = True`, `Community_PK = True`, `DBX_Bytes = 21292`.

</details>

### 4. Re-enable Windows Security Protections After Flashing

Once flashing is complete, Intel FPT's kernel driver (`idrvdll32e.DLL`) is no longer needed — restore the security protections you temporarily disabled:
* **Microsoft Vulnerable Driver Blocklist (`VulnerableDriverBlocklist`):** re-enable it immediately under **Windows Security → Device Security → Core Isolation** (it works independently of HVCI and does not interfere with Turbo Boost Unlock).
* **BitLocker:** resume BitLocker protection on every fixed drive where you suspended it (via BitLocker Control Panel or elevated PowerShell: `Resume-BitLocker -MountPoint C:`).
* **Memory Integrity (HVCI):** re-enable if you use **Xeon E5 v4** or stock CPU microcode. On **Xeon E5 v3** using microcode `0x00` Turbo Boost Unlock, keep HVCI/VBS disabled while leaving `VulnerableDriverBlocklist` enabled.

---

## BIOS Tuning Guide

Press **`Del`** at startup. All key menus are unlocked and edits persist on `F10`.

| What to Tune | BIOS Menu Path | Recommendation |
| :--- | :--- | :--- |
| **CPU Core Undervolt** *(v3)* | `IntelRCSetup → OverClocking Feature → Processor` | `Offset Prefix = -`, start at `Core Voltage Offset = 50` (`−50 mV`). Good samples handle `60–75 mV` (step by `5–10 mV` + test in OCCT/games). |
| **Ring / Uncore Lock & Undervolt** *(v3)* | `IntelRCSetup → OverClocking Feature → CLR/Ring` | `CLR Max OC Ratio`: `30` = locks Ring to your CPU's fused max (auto-clamped per SKU), `0` = dynamic. `Offset Prefix = -`, `CLR Voltage Offset = 40` (`−40 mV`). Cuts L3/RAM latency sharply. |
| **Core Count Limit** *(optional)* | `IntelRCSetup → Processor Configuration → Per-Socket Configuration → CPU Socket 0 Configuration → Cores Enabled` | `0` = all cores. On 14–18-core Xeons for gaming, limiting to `10–12` cores can sustain higher clocks with less VRM heat. |
| **Power Limits PL1 / PL2** | `IntelRCSetup → Advanced Power Management Configuration → SOCKET RAPL Config` | Default `200 W / 250 W / 56 s`. If VRM runs hot, lower `Long Dur Pwr Limit` (`PL1`) to `130–160 W`. |
| **C-States** | `IntelRCSetup → Advanced Power Management Configuration → CPU C State Control` | Lowest latency: `Package C State limit = C0/C1`, `C3/C6/C1E = Disable` (pre-set in `02_Performance_OC`). |
| **RAM Speed, Timings & `tREFI`** | `IntelRCSetup → Memory Configuration → Memory Frequency` & `Memory Timings & Voltage Override` | Hardware DDR4 cap: **2133 MHz** (Xeon v3) / **2400 MHz** (Xeon v4). Switching `DIMM profile = MANUAL` unlocks timings, `Command Timing` (`1N`/`2N`), and **`Refresh Rate`** (`tREFI`, raise to **`32760`** with airflow). **Caution:** `MANUAL` pre-fills 10 tight **Micron** timings (`tCL=12, tRP=12, tRCD=12, tRAS=28, tWR=12, tRFC=200, tRRD=4, tRTP=6, tFAW=16, tCWL=11`) — on non-Micron kits, reset unwanted fields to `0` (`Auto`) or loosen them before pressing `F10`! |
| **PCIe & `Maximum Read Request`** | `Advanced → PCI Subsystem Settings → PCI Express Settings` | `Relaxed Ordering = Enabled`, `Extended Tag = Enabled`, `Maximum Read Request` (`2048 Bytes` in `02_Performance_OC`, `Auto` in `01_Safe_Stock`). |
| **VRM Thermal Guard (PROCHOT#)** | `IntelRCSetup → Advanced Power Management Configuration → CPU Thermal Management` | Keep `Bi-directional PROCHOT# = Bidirectional (normal input response)`. |
| **CPU Fan Curve** | `Advanced → Hardware Monitor` | Points `T1–T5`, `PWM1–PWM4`. `T5` (`78 °C`) sets the 100% threshold cleanly and survives S3 sleep. |

> [!TIP]
> **Simple tuning workflow after flashing `02_Performance_OC`:**
> 1. Stress-test the baseline `−50 / −40 mV` + Ring lock in OCCT/games for 10–15 minutes.
> 2. Optionally push to `−60 / −45 mV` or `−65 / −45 mV`; back off `5–10 mV` if you see a BSOD.
> 3. For RAM, switch `DIMM profile = MANUAL`, **immediately loosen or zero (`0`) the pre-filled Micron timings for your kit**, raise `Refresh Rate` (`tREFI`) to `32760`, and validate with **TestMem5 (Anta777)**.
> 4. Black screen after tweaking? **Unplug PSU for 10 seconds and short `JCMOS`** — BIOS cleanly rolls back to `01_Safe_Stock` without a programmer!

> [!WARNING]
> **Settings best left alone:**
> * **`UFS`** (`IntelRCSetup → Advanced Power Management Configuration`) — keep **`Enabled`** (disabling cuts memory bandwidth).
> * **`MSR Lock Control`** (`Processor Configuration`) — keep **`Enable`** (required for hardware `Intel VT-x`).
> * **`Fast Boot`** — keep **`Disabled`** (ensures clean USB/PCIe/ReBAR init).
> * **`Memory Voltage`** — DDR4 voltage on X99-TF is hardware-fixed at `1.20 V` and cannot be raised from BIOS. See the full list of firmware NO-OPs in [`docs/TECHNICAL.en.md`](docs/TECHNICAL.en.md#ifr-menu-notes--firmware-no-ops).

### Real Hardware Benchmark Reference
Test system: **Xeon E5-2696 v3 (`12C/24T`, `−65 / −45 mV`, Ring `3000 MHz`)** + **4×8 GB ECC DDR4-2133 (`12-12-12-28-200-1T`, `tREFI=32760`)** + **RTX 5070 Ti (16 GB ReBAR)**:
* **AIDA64 Cache & Memory:** `Read 65,977 MB/s` | `Write 47,503 MB/s` | `Copy 57,373 MB/s` | `Latency 75.9 ns` | `L3 27.1 ns` | `Ring 3000 MHz` rock-solid.
* **256 MB pointer-chase RAM latency:** dropped from `110.4 ns` to **`95.2 ns` (`−15.2 ns`)**.

---

## TPM 2.0 Module

* Verified 10-pin module: **TPM-LPC-X2 (Infineon SLB9665)** — works with **`3_UEFI_SB_TPM`**.
* Board header is labeled **`JLPC1`** or **`DEBUG1`**.
* Install or remove **only with AC power completely disconnected**, matching the missing key pin and `Pin 1`.
* Verify in Windows: `Win + R` → `tpm.msc` (spec `2.0`, ready for use) or `Get-Tpm` in PowerShell.

---

## Troubleshooting

| Issue | Cause | Fix |
| :--- | :--- | :--- |
| `fptw64.exe -i` in `flash.bat` fails to load driver on Windows 11 | Core Isolation (HVCI) or `VulnerableDriverBlocklist` is active | Disable HVCI and Vulnerable Driver Blocklist in Windows Security, reboot, and re-run `flash.bat` |
| `flash.bat` reports `BitLocker = UNKNOWN` | BitLocker tool/service is unavailable or a volume state is indeterminate | Check drive status manually (`manage-bde -status`), back up Recovery Keys, then confirm `BITLOCKER_OK` |
| `Verify_X99TF_Windows.bat` warns that `bootmgfw.efi` is not `2023 CA`-signed | UEFI 2023 CAs are active, but Windows has not yet updated the ESP bootloader | Install latest Windows Updates and reboot — Windows automatically updates `bootmgfw.efi` to the 2023 CA binary |
| Boot drive not detected after `2_UEFI_SB` / `3_UEFI_SB_TPM` | Windows is installed on MBR (CSM is locked out under Secure Boot) | Boot a UEFI Windows / WinPE USB and run `mbr2gpt /convert /disk:N`, or flash `1_Legacy` |
| Black screen after manual RAM / undervolt edits | Unstable timings or voltage offset | Disconnect PSU AC power for 10 seconds and short `JCMOS` (or pull CMOS battery for 1–2 min) — reverts cleanly to `01_Safe_Stock` while keeping your UEFI/SB/TPM mode |
| BSODs / freezes on `02_Performance_OC` (Xeon v3) | CPU sample cannot hold `−50 / −40 mV` or max Ring lock | Open `OverClocking Feature`, relax offsets (e.g. `−30 / −20 mV` or `0 / 0`) or set `CLR Max OC Ratio = 0` → `F10`. After reverting `Energy Efficient Turbo`, perform a 10s PSU AC-off cycle |
| Black screen on an older GPU in UEFI mode | GPU lacks UEFI GOP | Use **`1_Legacy`** (flash using a GOP-capable GPU or CH341A programmer) |
| Ventoy / Linux USB shows `Security Violation` | Third-party bootloader is not Microsoft-signed | Use `Enroll hash/key from disk` in `MokManager` (for `shim`-based loaders), or use `1_Legacy` for unsigned standalone `.efi` tools |

---

## Verification & Key Transparency

All **6 builds (12 BIOS binaries)** and the **30-file deterministic `v2.4.2` archive** pass a 10-stage independent offline verifier plus C++ **`UEFITool NE alpha 76`** inspection (**0** `PKfail` hits, **443** `dbx` revocations, 100% byte-exact ZIP parity). Full verifier captures, register maps, and audit methodology are in [`docs/TECHNICAL.en.md`](docs/TECHNICAL.en.md).

![v2.4.2 Verification Scorecard](docs/v24_scorecard.png)

* **SHA-256 checksums for all 12 images:** [`SHA256SUMS.txt`](SHA256SUMS.txt). Verify in PowerShell:
  ```powershell
  Get-FileHash .\02_Performance_OC\3_UEFI_SB_TPM\*.bin -Algorithm SHA256
  ```
* **Public certificate fingerprint for `HUANANZHI X99-TF Community Platform Key` (`PK`, 2026–2056):**
  * SHA-256 (DER): `b1fecc141eda830114a71025bdae4f75ebf0061434fb8ffc916d266feebc6295`
  * The private key is generated ephemerally during release build and **permanently zero-overwritten and shredded** immediately after signing — never stored in this repo or by the author.

---

## License

Built and audited by **pavelcanton**. Scripts, documentation, and the bundled `ReBarDxe` driver ([`xCuri0/ReBarUEFI`](https://github.com/xCuri0/ReBarUEFI)) are **MIT**-licensed (see [`LICENSE`](LICENSE)). Firmware modules, Intel ME, microcodes, and Intel FPT (`tools/`) belong to their respective copyright holders. Provided as is; flash at your own risk.

<div align="center">
  <sub><a href="#huananzhi-x99-tf--modded-bios-pack-v242">↑ Back to Top</a> · <a href="docs/TECHNICAL.en.md">Technical Reference</a> · <a href="README.md">Русская версия</a></sub>
</div>
