#Requires -RunAsAdministrator
param(
    [ValidateSet("Enable", "Disable", "Status", "Check")]
    [string]$Action = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not ('UefiVarReBar' -as [type])) {
    $code = @"
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;

public class UefiVarReBar {
    private const string ReBarGuid = "{a3c5b77a-c88f-4a93-bf1c-4a92a32c65ce}";

    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern bool GetFirmwareType(out uint FirmwareType);

    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern bool CloseHandle(IntPtr hObject);

    [DllImport("advapi32.dll", SetLastError=true)]
    public static extern bool OpenProcessToken(IntPtr ProcessHandle, uint DesiredAccess, out IntPtr TokenHandle);

    [DllImport("advapi32.dll", SetLastError=true, CharSet=CharSet.Auto)]
    public static extern bool LookupPrivilegeValue(string lpSystemName, string lpName, out long lpLuid);

    [StructLayout(LayoutKind.Sequential, Pack=4)]
    public struct TOKEN_PRIVILEGES { public int PrivilegeCount; public long Luid; public int Attributes; }

    [DllImport("advapi32.dll", SetLastError=true)]
    public static extern bool AdjustTokenPrivileges(IntPtr TokenHandle, bool DisableAllPrivileges, ref TOKEN_PRIVILEGES NewState, int BufferLength, IntPtr PreviousState, IntPtr ReturnLength);

    [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
    public static extern bool SetFirmwareEnvironmentVariable(string lpName, string lpGuid, byte[] pValue, uint nSize);

    [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
    public static extern uint GetFirmwareEnvironmentVariable(string lpName, string lpGuid, byte[] pBuffer, uint nSize);

    public static void EnablePrivilege() {
        IntPtr hToken;
        if (!OpenProcessToken(Process.GetCurrentProcess().Handle, 0x28, out hToken)) {
            throw new Win32Exception(Marshal.GetLastWin32Error());
        }
        try {
            TOKEN_PRIVILEGES tp = new TOKEN_PRIVILEGES { PrivilegeCount = 1, Attributes = 2 };
            if (!LookupPrivilegeValue(null, "SeSystemEnvironmentPrivilege", out tp.Luid)) {
                throw new Win32Exception(Marshal.GetLastWin32Error());
            }
            bool ok = AdjustTokenPrivileges(hToken, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
            int err = Marshal.GetLastWin32Error();
            if (!ok || err != 0) {
                throw new Win32Exception(err != 0 ? err : 1300);
            }
        } finally {
            CloseHandle(hToken);
        }
    }

    public static uint ReadReBar(out byte val, out int lastErr) {
        byte[] buf = new byte[64];
        uint len = GetFirmwareEnvironmentVariable("ReBarState", ReBarGuid, buf, (uint)buf.Length);
        lastErr = Marshal.GetLastWin32Error();
        if (len > 0) {
            val = buf[0];
            lastErr = 0;
        } else {
            val = 0;
        }
        return len;
    }

    public static bool WriteReBar(byte val, out int lastErr) {
        byte[] buf = new byte[] { val };
        bool ok = SetFirmwareEnvironmentVariable("ReBarState", ReBarGuid, buf, 1);
        lastErr = Marshal.GetLastWin32Error();
        if (ok) {
            lastErr = 0;
        }
        return ok;
    }
}
"@
    Add-Type -TypeDefinition $code
}

function Format-ReBarStatus([byte]$Value) {
    if ($Value -eq 0) {
        return "Disabled"
    }
    if ($Value -lt 0x20) {
        $capMb = ([uint64]1) -shl [int]$Value
        $capStr = if ($capMb -ge 1024) {
            "{0:0.##} GB" -f ($capMb / 1024.0)
        } else {
            "$capMb MB"
        }
        return "Enabled (capped at 2^$Value MB = $capStr)"
    }
    return "Enabled / Unlimited"
}

# Verify UEFI boot mode accurately on Windows 10/11 (kernel32!GetFirmwareType + $env:firmware_type + SecureBoot\State fallback)
$fwMode = "Unknown"
try {
    [uint32]$fwNum = 0
    if ([UefiVarReBar]::GetFirmwareType([ref]$fwNum)) {
        if ($fwNum -eq 2) { $fwMode = "UEFI" }
        elseif ($fwNum -eq 1) { $fwMode = "Legacy" }
    }
} catch {
    # Fallback for older Windows builds without kernel32!GetFirmwareType
    $null = $_.Exception.Message
}
if ($fwMode -eq "Unknown" -and $env:firmware_type) {
    if ($env:firmware_type -eq "UEFI") { $fwMode = "UEFI" }
    elseif ($env:firmware_type -eq "Legacy") { $fwMode = "Legacy" }
}
if ($fwMode -eq "Unknown" -and (Test-Path -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State")) {
    $fwMode = "UEFI"
}

if ($fwMode -ne "UEFI") {
    if ($fwMode -eq "Unknown") {
        Write-Output "[ERROR] Could not verify UEFI firmware mode (FirmwareType=Unknown)."
        Write-Output "        Ensure Windows is booted in UEFI mode (not Legacy CSM/MBR) and run as Administrator."
    } else {
        Write-Output "[ERROR] Windows is currently booted in Legacy BIOS (CSM/MBR) mode (FirmwareType=$fwMode)."
    }
    Write-Output "        To use ReBAR without reflashing (2-reboot Legacy -> UEFI sequence):"
    Write-Output "        1. Convert your OS drive to GPT (e.g. mbr2gpt) and prepare to boot in UEFI mode."
    Write-Output "        2. Reboot #1 in BIOS: Advanced -> CSM Configuration -> Video = UEFI -> F10 & Reboot."
    Write-Output "        3. Reboot #2 in BIOS: Advanced -> CSM Configuration -> CSM Support = Disabled (hides Video)"
    Write-Output "           & Advanced -> PCI Subsystem Settings -> Above 4G Decoding = Enabled -> F10."
    Write-Output "        4. Run this script again from UEFI Windows."
    exit 1
}

try {
    [UefiVarReBar]::EnablePrivilege()
} catch {
    Write-Output "[ERROR] Failed to acquire SeSystemEnvironmentPrivilege: $($_.Exception.Message)"
    exit 1
}

[byte]$curVal = 0
[int]$readErr = 0
$hadReadError = $false
$readLen = [UefiVarReBar]::ReadReBar([ref]$curVal, [ref]$readErr)
if ($readLen -eq 1) {
    Write-Output ("Current NVRAM ReBarState = 0x{0:X2} ({1})" -f $curVal, (Format-ReBarStatus $curVal))
} elseif ($readLen -gt 1) {
    Write-Output ("[WARN] Current NVRAM ReBarState has unexpected size {0} bytes (first byte = 0x{1:X2})." -f $readLen, $curVal)
    Write-Output "       ReBarDxe requires an exact 1-byte variable and treats >1B values as Disabled."
    Write-Output "       Run with -Action Enable (or -Action Disable) to rewrite ReBarState cleanly as 1 byte."
} elseif ($readErr -eq 122) {
    Write-Output "[WARN] Current NVRAM ReBarState exceeds 64 bytes (Win32 error 122)."
    Write-Output "       ReBarDxe requires an exact 1-byte variable and treats >1B values as Disabled."
    Write-Output "       Run with -Action Enable (or -Action Disable) to rewrite ReBarState cleanly as 1 byte."
} elseif ($readErr -eq 203) {
    Write-Output "Current NVRAM ReBarState is not set (variable does not exist yet)."
} else {
    $hadReadError = $true
    Write-Output "[ERROR] Could not read ReBarState (Win32 error $readErr)."
}

if ($hadReadError) {
    Write-Output "        Aborting without modifying UEFI NVRAM."
    exit 1
}

if (-not $Action) {
    Write-Output ""
    Write-Output "Select action:"
    Write-Output "  [1] Enable ReBAR (ReBarState = 0x20 / Unlimited)"
    Write-Output "  [2] Disable ReBAR (ReBarState = 0x00)"
    Write-Output "  [3] Exit (Status only)"
    $choice = Read-Host "Enter 1, 2 or 3"
    $trimmed = if ($null -ne $choice) { $choice.Trim() } else { "" }
    switch ($trimmed) {
        "1" { $Action = "Enable" }
        "2" { $Action = "Disable" }
        "3" { $Action = "Status" }
        default {
            Write-Output "[ERROR] Invalid selection '$choice'. Please enter 1, 2, or 3."
            exit 1
        }
    }
}

if ($Action -eq "Status" -or $Action -eq "Check") {
    exit 0
}

$target = if ($Action -eq "Enable") { [byte]0x20 } else { [byte]0x00 }
[int]$writeErr = 0
$ok = [UefiVarReBar]::WriteReBar($target, [ref]$writeErr)
if (-not $ok) {
    Write-Output "[ERROR] Failed to write ReBarState (Win32 error $writeErr)."
    exit 1
}

[byte]$verVal = 0
[int]$verErr = 0
$vLen = [UefiVarReBar]::ReadReBar([ref]$verVal, [ref]$verErr)
if ($vLen -eq 1 -and $verVal -eq $target) {
    Write-Output ("[OK] ReBarState successfully set to 0x{0:X2} ({1})!" -f $verVal, (Format-ReBarStatus $verVal))
    if ($Action -eq "Enable") {
        Write-Output "     Reboot your PC and ensure BIOS is configured (2-reboot sequence if switching from Legacy CSM):"
        Write-Output "     1. Advanced -> CSM Configuration -> Video = UEFI -> F10 & Reboot;"
        Write-Output "     2. Advanced -> CSM Configuration -> CSM Support = Disabled (hides Video)"
        Write-Output "        & Advanced -> PCI Subsystem Settings -> Above 4G Decoding = Enabled -> F10."
    } else {
        Write-Output "     Reboot your PC for the disabled ReBAR state to take effect."
    }
} else {
    Write-Output ("[ERROR] Verification mismatch after write (len={0}, val=0x{1:X2}, Win32 error {2})." -f $vLen, $verVal, $verErr)
    exit 1
}
