<div align="center">

# Technical Reference & Verification Audit — Huananzhi X99-TF BIOS v2.4.2

[🇷🇺 Русский](TECHNICAL.md) · **🇬🇧 English** · [← Back to README](../README.en.md)

[Architecture](#1-firmware-architecture--binary-patches) · [Settings Map](#complete-02_performance_oc-vs-01_safe_stock-settings-map) · [IFR & NO-OPs](#ifr-menu-notes--firmware-no-ops) · [Firmware Ceiling](#why-v24x-is-the-safe-firmware-ceiling) · [Script Hardening](#script-hardening-details-flashbat-enable_rebar_windows--verify_x99tf_windows) · [10/10 Verification](#independent-v242-verification-1010-pass--c-uefitool-ne-alpha-76) · [Changelog v2.0–v2.4.2](#full-release-changelog-v20--v242) · [References](#primary-references)

</div>

This document holds the full engineering specification for the final **HUANANZHI X99-TF (`GHX99015`) Modded BIOS Pack v2.4.2** (**v2.4** ROM binaries). Experimental Tier-2 knobs carrying POST/USB/TPM/memory risks are intentionally excluded for reliability.

---

## 1. Firmware Architecture & Binary Patches

| Component / GUID | Binary Modification & Verified Invariant |
| :--- | :--- |
| **`NvramDxe` (`1807040D`) & `NvramSmm` (`447A1B58`)** | Patched `Setup` variable size check `0x70 → 0x72` (`114 B`, `PE+0x77D5` / `PE+0x75B9`). Eliminates false `ResetToDefaults + BankSwap` on reboot so every BIOS Setup edit persists via `F10`. |
| **`NalexOverclock` (`9C81BC4D`, V4.2) + `NalexOverclockPei`** | Turbo Boost Unlock + live Core/CLR/SA offsets and hardware Ring/Uncore lock: writes `MSR 0x150` (`0x9E0`) strictly before `MSR 0x1AD..1AF` + `MSR 0x620` (`0x8A4`) + `Cave B` auto-clamped to each Xeon v3 SKU ceiling with S3 BootScript persistence. Safely skipped on Xeon v4. |
| **`SmartFan V3 + S3 Fix` (`F217C2E9`)** | 4-byte patch (`0x09A3/0x09DF = 0x50`, `0x050D/0x0591 = 0x35`): writes `T5` (`78 °C`) to `CRITICAL_TEMP` (`0x35`) instead of `0x3A`, removing the hidden 100% fan ramp at `70 °C` and preserving the curve (`60→20%`, `66→40%`, `72→60%`, `75→80%`, `78→100%`) across S3 sleep. |
| **Secure Boot (`PK`/`KEK`/`db`/`dbx`)** | Compromised `DO NOT TRUST - AMI Test PK` (CVE-2024-8105 `PKfail`) completely purged; duplicate `C246FBBF` (`dbtDefault`) replaced with `FFS_PAD`. Signed with an ephemeral 2048-bit RSA `HUANANZHI X99-TF Community Platform Key` (`2026–2056`, private key zero-overwritten and shredded immediately), Microsoft `2011 + 2023` CAs, March 2026 Microsoft `dbx` (443 SHA-256 revocations), and native 43-byte AMI AuthVar ExtHeaders (`0x20` + `<q os_time` + `32×0x00` + `0x002B`, `EFI_TIME <= 2037`). |
| **NVRAM & Clear CMOS (`FV00`/`FV01` + `9221315B`)** | Across both `01_Safe_Stock` and `02_Performance_OC`, `FV0`/`FV1` and `StdDefaults` (`guids[0] = 4599D26F-1A11-49B8-B91F-858745CFF824`, 11 records, synced with FV0 `9221315B`) are byte-for-byte identical to `01_Safe_Stock`. Machine-specific NVARs (`Boot*`, `MemoryConfig*`, `RtkNvData`, `Timeout`, `PNP0501_0_NV`) are sanitized. |
| **IFR Menus, `AMITSE` & `_FIT_`** | 14 `Platform` patches (29,928 IFR ops) + 2 `Setup` patches (1,584 IFR ops, unhiding `Maximum Read Request` in `PCI Express Settings`, `AMITSE 0x09D3C`) + 25 unlocked `$SPF` submenus. `Power Technology = Custom` default (removes `PwrMgtCustConfig` reset trap). `_FIT_` points to `306F1`, `406F1 rev B000040`, `406F0` (no `306F2`, `sum32 == 0`). `CsmDxe` unconditionally blocks CSM while Secure Boot is enabled. |

---

## Complete `02_Performance_OC` vs `01_Safe_Stock` Settings Map

`01_Safe_Stock` is byte-for-byte identical to factory `StdDefaults` (Clear CMOS). `02_Performance_OC` applies only the verified deltas below on top of `01_Safe_Stock`:

### New in v2.4 (5 Live-Proven `V4.8` Optimizations)

| Variable / Offset | `01_Safe_Stock` (`StdDefaults`) | `02_Performance_OC` | Binary Consumer & Hardware Register |
| :--- | :---: | :---: | :--- |
| `IntelSetup[0x00AE]` (`APIC Physical Mode`) | `0` (Disabled) | **`1` (Enabled)** | `AcpiPlatform` → `FADT Flags[19]` |
| `IntelSetup[0x010F]` (`xHCI Mode`) | `2` (Auto) | **`3` (Smart Auto)** | `PchInitPeim` (`!= 1`, preserves USB BTCG guard) |
| `IntelSetup[0x133F]` (`PERF_P_LIMIT_EN`) | `1` (Enabled) | **`0` (Disabled)** | `CpuPolicy` / `PPM` → `CSR 0xA0240E4` |
| `IntelSetup[0x160A]` (`Workload Configuration`) | `0` (Balanced) | **`2` (I/O Sensitive)** | `CpuPolicy` / `PPM` → `MSR 0xA01[2:0] = 2` |
| `IntelSetup[0x1691]` (`FIVR Efficiency Management`) | `1` (Enabled) | **`0` (Disabled)** | `NalexOverclock` → `OC Mailbox 0x15 bit 1` (**`0x1690 = 1` FIVR Faults OVP/OCP strictly ON**) |

### Promoted in v2.3 (`V4.7` Group B1)

| Variable / Offset | `01_Safe_Stock` (`StdDefaults`) | `02_Performance_OC` | Binary Consumer & Hardware Register |
| :--- | :---: | :---: | :--- |
| `IntelSetup[0x13A9]` (`Energy Efficient Turbo`) | `0` (Enable) | **`1` (Disable)** | `PpmInitialize` → `MSR 0x1FC[19] = 1` *(OR-only mask `0x981CFFE4` — reverting requires a 10s cold PSU AC-off cycle!)* |
| `IntelSetup[0x160B]` (`Energy Performance BIAS / ALT_EPB`) | `7` (Balanced) | **`0` (Performance)** | `PpmInitialize` → `MSR 0xA01[6:3] = 0` |
| `IntelSetup[0x13A0]` (`Power/Performance Switch`) | `1` (Enable) | **`0` (Disable)** | `PpmInitialize` → `MSR 0x1FC[24] = 0` |
| `IntelSetup[0x139D]` (`Pkg C-State Latency Neg`) | `0` (Enable) | **`1` (Disable)** | `PpmInitialize` → `MSR 0x1FC[30] = 1` |
| `IntelSetup[0x1287]` (`DRAM VR Static Phase Shedding`) | `2` (Auto) | **`0` (Disable)** | `UncoreInitPeim` (full-phase PS0 DDR4 rail mode) |
| `IntelSetup[0x012B]` (`USB Trunk Clock Gating / BTCG`) | `1` (Enable) | **`0` (Disable)** | `PchInitPeim` → `RCBA+0x1100[15] = 0` (when `0x010F != 1`) |
| `UsbSupport[0x07]` (`Port 60/64 Emulation`) | `1` (Enable) | **`0` (Disable)** | `KbcEmul` / `KbcEmulDxe` / `Uhcd` (`Legacy USB [0x01]` untouched) |

### v2.1–v2.2 Baseline (`V4.4–V4.6`) & Hard Safety Guards

* **Undervolt & Ring (`02_Performance_OC` only):** Core `−50 mV` (`0x1644 = 50`, prefix `0x1646 = 1`), Ring `−40 mV` (`0x167F = 40`, prefix `0x1681 = 1`), `CLR Max OC Ratio = 30` (`0x167B = 30`).
* **C-States & IMC (`02_Performance_OC` only):** `Package C State limit = C0/C1` (`0x006C = 0`), `C3/C6/C1E = 0` (`0x006D/0x006E/0x0070`), `MC0/MC1 PKGC CLK GATE DISABLE = 1` (`0x1348/0x1349`, path `CPU - Advanced PM Tuning → Program CSR_SAPMCTL`), `COD = 0` (`0x116E`), `Early Snoop = 1` (`0x1171`), `Open Page` (`0x11BC = 0`), `Turnaround Opt = 1` (`0x1296`), `CKE/OppSR/MDLL Off/MemThrottling/Patrol Scrub = 0`, `SATA/sSATA AHCI ALPM & LPM = 0`, `Maximum Read Request = 2048 B` (`Setup[0x0046] = 0x04`), `PCH PCIE Clock Gating = 0` (`0x01B4`), `USB Precondition = 1` (`0x0129`), `MemTest = 0` (`0x11EF`).
* **Enabled across both profiles (`01_Safe_Stock` / `StdDefaults` and `02_Performance_OC`):** **`Demand Scrub = Enable`** (`IntelSetup[0x11C5] = 1`; `Patrol Scrub = 1` in `01_Safe_Stock` / `StdDefaults` and `0` only in `02_Performance_OC`; hardware-masked by ECC capability in `UncoreInitPeim` — 0% overhead on non-ECC UDIMMs), `PL1/PL2/Tau = 200 W / 250 W / 56 s`, `IccMax = 1280`, `Pkg Clmp Lim1/2 = 0`, `Timeout = 3s`, `RAM & tREFI = Auto`, `All Cores = 0`.
* **Immutable Hardware Safety Guards (HARD GUARDS):**
  * `FIVR Faults (OVP/OCP) [0x1690] = 1` — hardware FIVR protection always ON.
  * `MSR Lock Control [0x0075] = 1` — locks `MSR 0x3A[0]` so hardware `Intel VT-x` and `MSR 0xE2` work.
  * `UFS [0x008D] = 0`, `Power Technology [0x135A] = 2`, `OS EPB [0x139F] = 0`, `xHCI HSX116 WA [0x0111] = 1`, `xHCI Mode [0x010F] != 1`.
  * `SATA/sSATA [0x012C/0x016B] = 1`, `SPI Lock anti-traps [0x00EE/0x00F0/0x00F1] = 0`, `x2APIC [0x0087] = 0`, `IIO DMA anti-traps [0x10A6/0x10A7] = 0`, `Fast Brk Snp/Int [0x13A5/0x13A6] = 1`, `BDX P-State Policy [0x177E] = 0`.

---

## IFR Menu Notes & Firmware NO-OPs

* **`CLR Min Ratio`** (`IntelSetup[0x17A7]`) is ignored whenever `CLR Max OC Ratio > 0` (`NalexOverclock` sets `MIN = MAX` in `MSR 0x620`).
* **`Energy efficient P-state`**, **`CPU VCCin Voltage Level`**, **`VccIo Voltage Control`**, **`VCCU Voltage Offset`**, and **`AVX2 Negative Offset`** are firmware NO-OPs on this board (zero executable consumers).
* **`Memory Voltage`** requires an SVID-capable DRAM VR — on HUANANZHI X99-TF, DDR4 voltage is hardware-fixed at `1.20 V`.
* **`Current Config = Disable`** (`0`, path `CPU - Advanced PM Tuning → Program PP0_CURT_CFG_CTRL_MSR`) and **`Energy Performance Tuning`** (`CPU - Advanced PM Tuning → Energy Perf BIAS`, `0` = OS controls `MSR 0x1B0`) should be left at defaults.
* **`ReBarDxe`** programs PCIe BARs on cold boot and relies on the OS GPU driver across S3 wake.

---

## Why `v2.4.x` Is the Safe Firmware Ceiling

Following binary-level DXE/PEI/SMM audits and live testing across `V4.4–V4.8`, the **`v2.4.x`** line is considered **Feature-Complete / Maintenance-Only** — pushing further inside the BIOS hits both Haswell-EP / C612 hardware limits and a steep safety cliff:

* **Remaining hidden voltage/boost menus are NO-OPs:** `VCCin`, `VccIo`, `VCCU`, `AVX2 Negative Offset`, `Energy efficient P-state`, and `Memory Voltage` either have zero executable DXE/PEI consumers or hit the board's hardware-fixed `1.20 V` DDR4 rail.
* **Excluded Tier-2 brick & stability hazards:** altering `x2APIC [0x0087]`, `SPI Lock [0x00EE..0x00F1]`, `FIVR Faults OVP/OCP [0x1690]`, `xHCI HSX116 WA [0x0111]`, `UFS [0x008D]`, `IIO DMA [0x10A6/0x10A7]`, or hardcoding tight RAM timings for unknown DIMM kits introduces real POST, USB, PCIe, TPM, bandwidth-regression, or power-rail risks.
* **Per-sample tuning belongs in BIOS Setup or the OS:** deeper undervolting past `−50 / −40 mV` and manual DRAM timings (`tREFI`, `1T`) are silicon-specific — tune them safely in the unlocked BIOS Setup with guaranteed `JCMOS` rollback to `01_Safe_Stock`.

---

## Script Hardening Details (`flash.bat`, `Enable_ReBAR_Windows`, & `Verify_X99TF_Windows`)

* **`Verify_X99TF_Windows.bat` / `.ps1` (v2.4.2, CRLF, strictly read-only):** `Set-StrictMode -Version Latest`, hardened per-invocation positional & quoted argument parser (zero raw `%*`/`%~1` and zero `!cmdcmdline!` mis-dispatch, via isolated CSPRNG temp capture — works reliably in interactive `cmd.exe`, nested `call`, and quoted CLI invocations), zero-mutation PreFlash diagnostics (strict `HUANANZHI X99-TF` SMBIOS, HVCI/Blocklist, fail-safe all-fixed-drive BitLocker, UEFI/GPT) and PostFlash checks (fail-closed `SecureBootConfirmed`, `SetupMode`, `AuditMode`, strict single-cert `PK` ESL, DER/SPKI SHA-256 pinning + `!IsExpired` for all Microsoft 2023 CAs, UEFI 2.10 ESL parsing of `PK`/`KEK`/`db`/`dbx` supporting `SignatureHeaderSize >= 0`, `SHA-256/384/512`, and `EFI_CERT_X509_SHA256/384/512`, `PKfail` scanning strictly limited to trust stores `PK`/`KEK`/`db`, TPM 2.0, microcode `0x00`, and embedded PE PKCS#7 inspection of `ESP bootmgfw.efi` for Windows UEFI CA 2023 and image/chain non-revocation against live `dbx`).

* **`flash.bat` (banner `v2.4.2`, CRLF):** strict `HUANANZHI` vendor + exact `X99-TF`/`GHX99014`/`GHX99015` SMBIOS allowlist (rejects `Q\d*`, `GAMING`, `MAX`, `SE`, `II`, `2.0`, `REV`, `V\d+`, `D3`/`D4`/`F8`/`S`/`T8`/`DELUXE`, and clones); BitLocker check across all fixed drives including locked (`IsReady=False`) volumes (`\A[A-Za-z]:\z`, fail-closed on both `ON` and `UNKNOWN` requiring `BITLOCKER_OK`); `WORK_DIR=%~dp0` anchor, `Global\X99TF_SPI_Flash_Lock` mutex, pinned SHA-256 checks for `tools/` (`fptw64.exe`, `fparts.txt`, `idrvdll32e.DLL`, `pmxdll32e.DLL`), `UEFI_OK` gate when flashing UEFI/SB images on Legacy/MBR hosts; read-only `[0]` / `/check` (and `/check /backup` to also capture SPI backups from CLI) mode with `:step3_flash` statically unreachable and non-zero failure exits; mandatory 8 MB Windows-restorable backup verified for `_FVH` signatures (`0x28` & `0x090028`), non-degeneracy, and `.sha256` + 16 MB CH341A dump validated for Intel Flash Descriptor (`0x0FF0A55A`) and `_FVH`; blocks flashing without exact `SHA256SUMS.txt` match (`\A([0-9a-fA-F]{64})\s+\*(.+)\z`) plus pre-flash TOCTOU re-check; PowerShell 5.1-safe `RESTORE_CMD` (zero `&&`, includes `-bios -verify`); single short relative `pushd tools` call (eliminates FPT `Error 200`).
* **`Enable_ReBAR_Windows.bat` / `.ps1` (CRLF):** `Set-StrictMode -Version Latest`, `PSScriptAnalyzer 0/0/0` (`Write-Output`, zero `Write-Host`), supports `-Action Enable|Disable|Status|Check`, hardened per-invocation argument parsing without `%*`/`%~1` and without extracting arguments from `!cmdcmdline!` — Layer A captures positional tokens via non-parenthesized `for ... do rem` inside an ephemeral 128-bit CSPRNG sentinel directory `%TEMP%\x99rebar_<hex>` (`CreateNew` + reparse-point check, deleted immediately), while Layer B (`/q` fallback) uses verbatim `\\?\` `SearchPath` with post-verification; `GetFirmwareType` detection (replacing `PEFirmwareType`), strict 1-byte `ReBarDxe` contract (`DataSize = 1`), and fail-closed NVRAM error handling.

---

## Independent v2.4.2 Verification (10/10 PASS + C++ UEFITool NE alpha 76)

All **6 builds / 12 binaries** and the **30-file `v2.4.2` archive** passed the 10-stage independent offline verifier (`x99tf verify public`: `Capstone` covering Core + `V4.5–V4.8` consumers, strict `IFR` parser, `OpenSSL CMS` for `PKDefault`/`dbxDefault`, `NVRAM`/`FV0`/`FV1`/`_FIT_` integrity, deterministic PKZip raw-layout parity) and C++ **`UEFITool NE alpha 76`** (`UEFIExtract` + `UEFIFind`: **0** `PKfail` hits, **0** `dbtDefault`, **3/3** `StdDefaults`, **3/3** Intel microcodes).

### 1. Independent 10-Point Release Verifier (10/10 PASS)
![v2.4.2 Release Verifier 10/10 PASS](v24_verifier_10of10.png)

### 2. Independent C++ `UEFITool NE alpha 76` Audit (`UEFIExtract` + `UEFIFind`)
![v2.4.2 UEFITool NE alpha 76 Audit](v24_uefitool_ne_audit.png)

---

## Full Release Changelog (`v2.0 – v2.4.2`)

* **v2.4.2:** (all 12 BIOS ROM binaries bit-exact identical to `v2.4` and `v2.4.1`, same Community PK — tooling & compliance hardening only) closed PostFlash fail-open checks in `Verify_X99TF_Windows.ps1`, added embedded PE PKCS#7 verification for Windows UEFI CA 2023, DER/SPKI SHA-256 + `!IsExpired` CA pinning, separate image vs certificate `dbx` revocations (`EFI_CERT_X509_SHA256/384/512`, `EFI_CERT_X509`), UEFI 2.10 `SignatureHeaderSize >= 0` & KEK-2023 SVN `dbx` support, 0-byte/path-safety guards, and OS-disk-preferred ESP discovery; hardened `flash.bat` (`WORK_DIR=%~dp0`, `Global\X99TF_SPI_Flash_Lock` mutex, 16 MB `0x0FF0A55A` + `_FVH` validation, pinned `tools/` SHA-256 checks, `UEFI_OK` gate, `%BAK_OK%` & `:diag_only` exit fixes, locked BitLocker volumes) and `Enable_ReBAR_Windows.{bat,ps1}` (`-Action Check`, `Write-Output` `PSSA 0/0/0`, unified 2-layer per-invocation parser across all three `.bat` launchers without `!cmdcmdline!` extraction); updated `LICENSE` (all 5 scripts in MIT scope, verbatim Microsoft `BSD-2-Clause-Patent` and Intel Microcode License notices, removed stale AMI cert reference), `.gitignore` (`backup_*.bin.sha256`), `.gitattributes` (`*.png binary`), and documentation (`Patrol Scrub`, `flash.bat /check /backup`).

* **v2.4.1:** (all 12 BIOS ROM binaries byte-for-byte identical to `v2.4`, same Community PK) bundled standalone read-only `Verify_X99TF_Windows.bat`/`.ps1` (PreFlash + PostFlash Secure Boot 2023 CA / `PKfail` / `bootmgfw.efi` `dbx`), added `[0]` / `/check` read-only mode & stricter SMBIOS/BitLocker checks in `flash.bat`, hardened `Enable_ReBAR_Windows.bat`, added `xCuri0/ReBarUEFI` MIT notice to `LICENSE`, and added the 3-question quick-pick build table (**30** files in deterministic ZIP).
* **v2.4:** promoted 5 live-proven `V4.8` optimizations into `02_Performance_OC` (`0x00AE=1`, `0x010F=3`, `0x133F=0`, `0x160A=2`, `0x1691=0` with `0x1690=1` guard); added `V4.8` Capstone consumer checks to `verify_github_release_v2.py`; streamlined user-facing `README.md`/`README.en.md` and moved deep engineering reference into `docs/TECHNICAL*.md`; updated `flash.bat` (`v2.4`), sterile `docs/v24_*.png` captures, and fresh ephemeral Community PK (**28** files in ZIP).
* **v2.3:** promoted 7 universal `V4.7` Group B1 optimizations into `02_Performance_OC` (`0x13A9=1` EET Off with cold AC-cycle caveat, `0x160B=0` ALT_EPB, `0x13A0=0`, `0x139D=1`, `0x1287=0`, `0x012B=0`, `UsbSupport[0x07]=0`); hardened `flash.bat` (`\A[A-Za-z]:\z`, all-fixed-drive BitLocker check, mandatory dual 8+16 MB backup + `.sha256`) and `Enable_ReBAR_Windows.bat` (safe argument validation with zero `%*`/`%~1` via `!cmdcmdline!` plus ephemeral 128-bit CSPRNG `%TEMP%\x99rebar_<hex>` sentinel directory in `:parse_positional`); added stage 10 ZIP-parity + C++ `UEFIExtract` verification.
* **v2.2:** unhidden `Maximum Read Request` in `PCI Express Settings`; added `MRRS = 2048 B`, `PCH PCIE Clock Gating = Disable`, `USB Precondition = Enable`, `MemTest = Disable` in `02_Performance_OC`; enabled `Demand Scrub = Enable` (`0x11C5=1`) across both profiles; hardened `flash.bat` and `Enable_ReBAR_Windows.ps1`.
* **v2.1.2:** (ROM binaries byte-for-byte identical to `v2.1`) security hardening in `Enable_ReBAR_Windows.bat`/`.ps1` and `flash.bat`; split full English documentation into `README.en.md`.
* **v2.1.1:** (ROM binaries byte-for-byte identical to `v2.1`) strict 1-byte `ReBarDxe` contract, 2-reboot Legacy → UEFI guide, `chcp`/SHA-256 diagnostics in `flash.bat`.
* **v2.1:** fixed `GUID_STD_DEFAULTS` (`4599D26F-...`, preventing first-boot Bank Swap on `02_Performance_OC`), restored `MSR Lock Control = Enable` (`0x0075 = 1`, fixing `Intel VT-x`), short relative FPT paths in `flash.bat`.
* **v2.0:** moved to `2 profiles × 3 modes` matrix, `NalexOverclock V4.2`, `NvramDxe`/`NvramSmm` (`0x70 → 0x72`) persistence fix, `SmartFan V3 + S3 Fix` (`F217C2E9`), clean 2011+2023 Secure Boot without `PKfail` + 2026 `dbx`.

---

## Primary References

* **Independent UEFI Firmware Inspector:** [LongSoft/UEFITool (`UEFIExtract` / `UEFIFind` NE)](https://github.com/LongSoft/UEFITool)
* **Windows Secure Boot & 2023 CA Servicing:** [Microsoft Learn — Windows Secure Boot Key Creation and Management](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/windows-secure-boot-key-creation-and-management-guidance)
* **`PKfail` Vulnerability (Binarly BRLY-2024-005):** [NVD — CVE-2024-8105](https://nvd.nist.gov/vuln/detail/CVE-2024-8105)
* **Intel C612 Chipset (X99-TF, no built-in fTPM):** [Intel ARK — Intel C612 Chipset](https://www.intel.com/content/www/us/en/products/sku/81759/intel-c612-chipset/specifications.html)
