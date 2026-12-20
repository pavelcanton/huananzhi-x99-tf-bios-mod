#Requires -Version 5.1
<#
.SYNOPSIS
    Strictly read-only PreFlash / PostFlash Windows verifier for HUANANZHI X99-TF (GHX99015).
.DESCRIPTION
    Performs zero-mutation pre-flash platform readiness checks (SMBIOS, HVCI/Blocklist, BitLocker,
    UEFI/GPT) and post-flash Secure Boot / TPM 2.0 / uCode 0x00 / ESP bootmgfw.efi Authenticode
    2023-CA & live dbx non-revocation verification. Supports -Mode PreFlash|PostFlash and -Json.
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [ValidateSet('PreFlash', 'PostFlash')]
    [string]$Mode = 'PostFlash',
    [switch]$Json,
    [ValidatePattern('\A[0-9a-fA-F]{64}\z')]
    [string]$ExpectedCommunityPkSha256 = 'b1fecc141eda830114a71025bdae4f75ebf0061434fb8ffc916d266feebc6295',
    [string]$BootmgfwPath = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:EfiCertX509Guid = [guid]'a5c059a1-94e4-4aa7-87b5-ab155c2bf072'
$script:EfiCertSha256Guid = [guid]'c1c41626-504c-4092-aca9-41f936934328'
$script:EfiCertX509Sha256Guid = [guid]'3bd2a492-96c0-4079-b420-fcf98ef103ed'
$script:PkFailTextMarkers = @(('DO NOT ' + 'TRUST'), ('AMI Test ' + 'PK'), ('DO NOT ' + 'SHIP'))
$script:CompromisedPkDerSha256s = @('cca4e3f3170230030dc3e33d1e3fa7d1383de8b3367430892e93cbccde034ce0')
$script:CompromisedPkSpkiSha256s = @('e7be396aef09b18206ea7677afefd18e9f4a6dda336d5ed96e192915cad96d7f')

function Get-SafeRegistryValue {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try {
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop
        try {
            if ($key.GetValueNames() -notcontains $Name) { return $null }
            $val = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($val -is [byte[]]) { return , $val }
            return $val
        } finally { $key.Close() }
    } catch {
        $null = $_.Exception.Message
        return $null
    }
}

function Get-Sha256Hex {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([System.BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '').ToLowerInvariant())
    } finally { $sha.Dispose() }
}

function Read-DerTlv {
    param([Parameter(Mandatory)][byte[]]$Buf, [Parameter(Mandatory)][int]$Offset, [Parameter(Mandatory)][int]$Limit)
    if ($Offset -lt 0 -or ($Offset + 2) -gt $Limit) { throw 'Truncated DER TLV' }
    $tag = [int]$Buf[$Offset]
    $lb = [int]$Buf[$Offset + 1]
    if ($lb -lt 0x80) {
        $len = $lb; $vs = $Offset + 2
    } else {
        $nb = $lb -band 0x7F
        if ($nb -lt 1 -or $nb -gt 4 -or ($Offset + 2 + $nb) -gt $Limit) { throw 'Unsupported DER length' }
        if ($Buf[$Offset + 2] -eq 0) { throw 'Non-minimal DER length encoding' }
        if ($nb -eq 4 -and ($Buf[$Offset + 2] -band 0x80) -ne 0) { throw 'DER length exceeds Int32 range' }
        $len = 0
        for ($i = 0; $i -lt $nb; $i++) { $len = ($len -shl 8) -bor [int]$Buf[$Offset + 2 + $i] }
        if ($len -lt 0x80) { throw 'Non-minimal DER length encoding' }
        $vs = $Offset + 2 + $nb
    }
    $ve = $vs + $len
    if ($len -lt 0 -or $ve -lt $vs -or $ve -gt $Limit) { throw 'DER length out of bounds' }
    return [PSCustomObject]@{ Tag = $tag; Start = $Offset; ValStart = $vs; End = $ve }
}

function Get-X509SpkiDer {
    param([Parameter(Mandatory)][byte[]]$CertDer)
    $outer = Read-DerTlv -Buf $CertDer -Offset 0 -Limit $CertDer.Length
    if ($outer.Tag -ne 0x30 -or $outer.End -ne $CertDer.Length) { throw 'Not a DER X.509 SEQUENCE' }
    $tbs = Read-DerTlv -Buf $CertDer -Offset $outer.ValStart -Limit $outer.End
    if ($tbs.Tag -ne 0x30) { throw 'Missing TBSCertificate SEQUENCE' }
    $pos = $tbs.ValStart
    $first = Read-DerTlv -Buf $CertDer -Offset $pos -Limit $tbs.End
    if ($first.Tag -eq 0xA0) { $pos = $first.End }
    for ($step = 0; $step -lt 5; $step++) {
        $tlv = Read-DerTlv -Buf $CertDer -Offset $pos -Limit $tbs.End
        $pos = $tlv.End
    }
    $spki = Read-DerTlv -Buf $CertDer -Offset $pos -Limit $tbs.End
    if ($spki.Tag -ne 0x30) { throw 'Missing SubjectPublicKeyInfo SEQUENCE' }
    $spkiLen = $spki.End - $spki.Start
    $out = New-Object byte[] $spkiLen
    [System.Buffer]::BlockCopy($CertDer, $spki.Start, $out, 0, $spkiLen)
    return , $out
}

function Test-BytesContainsPattern {
    param([Parameter(Mandatory)][byte[]]$Haystack, [Parameter(Mandatory)][byte[]]$Needle)
    $nLen = $Needle.Length
    if ($nLen -eq 0 -or $Haystack.Length -lt $nLen) { return $false }
    $limit = $Haystack.Length - $nLen
    for ($i = 0; $i -le $limit; $i++) {
        $match = $true
        for ($j = 0; $j -lt $nLen; $j++) {
            if ($Haystack[$i + $j] -ne $Needle[$j]) { $match = $false; break }
        }
        if ($match) { return $true }
    }
    return $false
}

function Test-PkFailMarkersAndDenylist {
    param(
        [Parameter(Mandatory)][byte[]]$RawBytes,
        [AllowEmptyCollection()][object[]]$ParsedCerts = @()
    )
    $hits = New-Object System.Collections.Generic.List[string]
    $lowRaw = [byte[]]($RawBytes | ForEach-Object { if ($_ -ge 65 -and $_ -le 90) { [byte]($_ + 32) } else { $_ } })
    foreach ($m in $script:PkFailTextMarkers) {
        $ml = $m.ToLowerInvariant()
        $variants = @(
            @{ Enc = 'ASCII'; Bytes = [System.Text.Encoding]::ASCII.GetBytes($ml) },
            @{ Enc = 'UTF-16LE'; Bytes = [System.Text.Encoding]::Unicode.GetBytes($ml) },
            @{ Enc = 'UTF-16BE'; Bytes = [System.Text.Encoding]::BigEndianUnicode.GetBytes($ml) }
        )
        foreach ($v in $variants) {
            if (Test-BytesContainsPattern -Haystack $lowRaw -Needle $v.Bytes) { $hits.Add("Marker:$m($($v.Enc))") }
        }
    }
    foreach ($c in @($ParsedCerts)) {
        if ($null -eq $c) { continue }
        if ($script:CompromisedPkDerSha256s -contains $c.Sha256) { $hits.Add("DenylistDER:$($c.Sha256)") }
        if ($script:CompromisedPkSpkiSha256s -contains $c.SpkiSha256) { $hits.Add("DenylistSPKI:$($c.SpkiSha256)") }
    }
    return [PSCustomObject]@{ Clean = ($hits.Count -eq 0); Hits = [string[]]$hits.ToArray() }
}

function ConvertFrom-UefiEslCertEntry {
    param([Parameter(Mandatory)][byte[]]$DerBytes, [Parameter(Mandatory)][string]$OwnerGuid)
    $sha256 = Get-Sha256Hex -Bytes $DerBytes
    $spkiBytes = Get-X509SpkiDer -CertDer $DerBytes
    $spkiSha256 = Get-Sha256Hex -Bytes $spkiBytes
    $cert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new([byte[]]$DerBytes)
    try {
        $nowUtc = [System.DateTime]::UtcNow
        $notBeforeUtc = $cert.NotBefore.ToUniversalTime()
        $notAfterUtc = $cert.NotAfter.ToUniversalTime()
        return [PSCustomObject]@{
            Subject    = [string]$cert.Subject
            Issuer     = [string]$cert.Issuer
            OwnerGuid  = $OwnerGuid
            Sha256     = $sha256
            SpkiSha256 = $spkiSha256
            NotBefore  = $notBeforeUtc.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
            NotAfter   = $notAfterUtc.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
            IsExpired  = ($nowUtc -gt $notAfterUtc)
        }
    } finally { $cert.Reset() }
}

function ConvertFrom-UefiEsl {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    $certs = New-Object System.Collections.Generic.List[object]
    $hashes = New-Object System.Collections.Generic.List[string]
    $pos = 0; $listCount = 0
    while ($pos -lt $Bytes.Length) {
        if (($pos + 28) -gt $Bytes.Length) { throw "Truncated UEFI ESL header at offset $pos" }
        $gBuf = New-Object byte[] 16
        [System.Buffer]::BlockCopy($Bytes, $pos, $gBuf, 0, 16)
        $sigType = [guid]::new($gBuf)
        $listSz = [System.BitConverter]::ToUInt32($Bytes, $pos + 16)
        $hdrSz = [System.BitConverter]::ToUInt32($Bytes, $pos + 20)
        $sigSz = [System.BitConverter]::ToUInt32($Bytes, $pos + 24)
        if ($listSz -lt 28 -or $hdrSz -ne 0 -or $sigSz -le 16 -or ($pos + $listSz) -gt $Bytes.Length) {
            throw "Invalid UEFI ESL sizes at offset $pos (list=$listSz hdr=$hdrSz sig=$sigSz)"
        }
        $dataLen = $listSz - 28 - $hdrSz
        if (($dataLen % $sigSz) -ne 0 -or $dataLen -eq 0) { throw "Misaligned UEFI ESL payload at offset $pos" }
        $cur = $pos + 28 + $hdrSz; $listEnd = $pos + $listSz
        while ($cur -lt $listEnd) {
            $ownBuf = New-Object byte[] 16
            [System.Buffer]::BlockCopy($Bytes, $cur, $ownBuf, 0, 16)
            $ownerStr = ([guid]::new($ownBuf)).ToString()
            $payloadLen = [int]($sigSz - 16)
            $payload = New-Object byte[] $payloadLen
            [System.Buffer]::BlockCopy($Bytes, $cur + 16, $payload, 0, $payloadLen)
            if ($sigType -eq $script:EfiCertX509Guid) {
                $certs.Add((ConvertFrom-UefiEslCertEntry -DerBytes $payload -OwnerGuid $ownerStr))
            } elseif ($sigType -eq $script:EfiCertSha256Guid) {
                if ($payloadLen -ne 32) { throw "Invalid EFI_CERT_SHA256 entry length $payloadLen" }
                $hashes.Add(([System.BitConverter]::ToString($payload).Replace('-', '').ToLowerInvariant()))
            } elseif ($sigType -eq $script:EfiCertX509Sha256Guid) {
                if ($payloadLen -ne 48) { throw "Invalid EFI_CERT_X509_SHA256 entry length $payloadLen" }
                $hashes.Add(([System.BitConverter]::ToString($payload, 0, 32).Replace('-', '').ToLowerInvariant()))
            } else {
                throw "Unsupported UEFI ESL SignatureType: $sigType"
            }
            $cur += [int]$sigSz
        }
        $listCount++; $pos += [int]$listSz
    }
    if ($listCount -eq 0) { throw 'Empty UEFI ESL buffer' }
    return [PSCustomObject]@{ Lists = $listCount; Certs = [object[]]$certs.ToArray(); Sha256Hashes = [string[]]$hashes.ToArray() }
}

function Test-X99SmbiosIdentity {
    $bb = $null; $bi = $null
    try { $bb = @(Get-CimInstance -ClassName Win32_BaseBoard -ErrorAction Stop) | Select-Object -First 1 } catch { $null = $_.Exception.Message }
    try { $bi = @(Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop) | Select-Object -First 1 } catch { $null = $_.Exception.Message }
    $mfg = if ($null -ne $bb) { (([string]$bb.Manufacturer) -replace '\s+', ' ').Trim() } else { '' }
    $prod = if ($null -ne $bb) { (([string]$bb.Product) -replace '\s+', ' ').Trim() } else { '' }
    $bver = if ($null -ne $bi) { (([string]$bi.SMBIOSBIOSVersion) -replace '\s+', ' ').Trim() } else { '' }
    $bnam = if ($null -ne $bi) { (([string]$bi.Name) -replace '\s+', ' ').Trim() } else { '' }
    $fields = @($mfg, $prod, $bver, $bnam)
    $summary = (($fields | Where-Object { $_ }) -join ' ').Trim()
    $bad = $false; $hasVendor = $false; $hasTf = $false; $hasGh = $false
    foreach ($f in $fields) {
        if (($f -match '(?<![A-Za-z0-9])X99-TF(?:\s+(?!GHX9901[45]\z)\S|[^\s])') -or
            ($f -match '(?<![A-Za-z0-9])GAMING(?![A-Za-z0-9])')) { $bad = $true }
        if ($f -match '(?<![A-Za-z0-9])HUANANZHI(?![A-Za-z0-9])') { $hasVendor = $true }
        if ($f -match '(?<![A-Za-z0-9])X99-TF(?:\z|\s+GHX9901[45]\z)') { $hasTf = $true }
        if ($f -match '(?<![A-Za-z0-9])GHX9901[45](?![A-Za-z0-9])') { $hasGh = $true }
    }
    $oemRe = '\A(?:To be filled(?:\s+by\s+O\.?E\.?M\.?)?|Default string)?\z'
    $isOemBlank = ($mfg -match $oemRe) -and ($prod -match $oemRe)
    $ok = (-not $bad) -and (($hasVendor -and ($hasTf -or $hasGh)) -or ($isOemBlank -and $hasGh))
    return [PSCustomObject]@{ Ok = [bool]$ok; Manufacturer = $mfg; Product = $prod; BiosVersion = $bver; BiosName = $bnam; Summary = $summary }
}

function Get-HvciAndBlocklistState {
    $hvciReg = Get-SafeRegistryValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -Name 'Enabled'
    $blReg = Get-SafeRegistryValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Config' -Name 'VulnerableDriverBlocklistEnable'
    $hvciRunning = $null
    try {
        $dg = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard -ErrorAction Stop | Select-Object -First 1
        if ($null -ne $dg) { $hvciRunning = [bool](@($dg.SecurityServicesRunning) -contains 2) }
    } catch { $null = $_.Exception.Message }
    $blEnabled = if ($null -eq $blReg) { $true } else { ([int]$blReg -ne 0) }
    return [PSCustomObject]@{
        HvciRegistryEnabled      = ($null -ne $hvciReg -and [int]$hvciReg -eq 1)
        HvciRunning              = $hvciRunning
        VulnerableDriverBlocklist = $blEnabled
    }
}

function Get-SingleDriveBitLockerStatus {
    param([Parameter(Mandatory)][string]$DriveLetter, [bool]$HasBlCmdlet)
    $st = 'UNKNOWN'
    if ($HasBlCmdlet) {
        try {
            $va = @(Get-BitLockerVolume -MountPoint $DriveLetter -ErrorAction Stop)
            if ($va.Count -eq 1 -and $null -ne $va[0]) {
                if ($va[0].ProtectionStatus -eq 'On' -or $va[0].ProtectionStatus -eq 1) { $st = 'ON' }
                elseif ($va[0].ProtectionStatus -eq 'Off' -or $va[0].ProtectionStatus -eq 0) { $st = 'OFF' }
            } elseif ($va.Count -gt 1 -and (@($va | Where-Object { $_.ProtectionStatus -eq 'On' -or $_.ProtectionStatus -eq 1 }).Count -gt 0)) { $st = 'ON' }
        } catch { $null = $_.Exception.Message }
    }
    if ($st -eq 'UNKNOWN') {
        try {
            $wa = @(Get-CimInstance -Namespace 'root\CIMV2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -Filter "DriveLetter='$DriveLetter'" -ErrorAction Stop)
            if ($wa.Count -eq 1 -and $null -ne $wa[0]) {
                if ($wa[0].ProtectionStatus -eq 1) { $st = 'ON' } elseif ($wa[0].ProtectionStatus -eq 0) { $st = 'OFF' }
            }
        } catch { $null = $_.Exception.Message }
    }
    return $st
}

function Get-AllFixedDrivesBitLockerState {
    $sysDrv = if ($env:SystemDrive) { $env:SystemDrive.Trim() } else { 'C:' }
    if ($sysDrv -notmatch '\A[A-Za-z]:\z') { return [PSCustomObject]@{ State = 'UNKNOWN'; Drives = @() } }
    $drives = New-Object System.Collections.Generic.List[string]; $drives.Add($sysDrv)
    $enumErr = $false
    try {
        foreach ($di in [System.IO.DriveInfo]::GetDrives()) {
            if ($di.DriveType -ne [System.IO.DriveType]::Fixed -or -not $di.IsReady) { continue }
            $dl = $di.Name.Substring(0, 2)
            if ($dl -match '\A[A-Za-z]:\z' -and -not ($drives -contains $dl)) { $drives.Add($dl) }
        }
    } catch { $null = $_.Exception.Message; $enumErr = $true }
    $hasBl = [bool](Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue)
    $final = 'OFF'; $details = New-Object System.Collections.Generic.List[object]
    foreach ($x in $drives) {
        $st = Get-SingleDriveBitLockerStatus -DriveLetter $x -HasBlCmdlet $hasBl
        $details.Add([PSCustomObject]@{ Drive = $x; Status = $st })
        if ($st -eq 'ON') { $final = 'ON' } elseif ($st -ne 'OFF' -and $final -ne 'ON') { $final = 'UNKNOWN' }
    }
    if ($final -eq 'OFF' -and $enumErr) { $final = 'UNKNOWN' }
    return [PSCustomObject]@{ State = $final; Drives = [object[]]$details.ToArray() }
}

function Get-FirmwareAndOsDiskState {
    $fw = 'Unknown'
    try {
        if (-not ('X99VerifyFwType' -as [type])) {
            Add-Type -MemberDefinition '[DllImport("kernel32.dll", SetLastError=true)] public static extern bool GetFirmwareType(out uint t);' -Name 'X99VerifyFwType' -Namespace 'Win32' -ErrorAction Stop
        }
        [uint32]$t = 0
        if ([Win32.X99VerifyFwType]::GetFirmwareType([ref]$t)) {
            if ($t -eq 2) { $fw = 'UEFI' } elseif ($t -eq 1) { $fw = 'Legacy' }
        }
    } catch { $null = $_.Exception.Message }
    if ($fw -eq 'Unknown' -and (Test-Path -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State')) { $fw = 'UEFI' }
    $style = 'Unknown'
    try {
        $dl = $(if ($env:SystemDrive) { $env:SystemDrive.Trim() } else { 'C:' }).Substring(0, 1)
        if (Get-Command Get-Partition -ErrorAction SilentlyContinue) {
            $disk = Get-Partition -DriveLetter $dl -ErrorAction Stop | Get-Disk -ErrorAction Stop | Select-Object -First 1
            if ($null -ne $disk -and $disk.PartitionStyle) { $style = [string]$disk.PartitionStyle }
        }
    } catch { $null = $_.Exception.Message }
    if ($style -eq 'Unknown') {
        try {
            $bp = Get-CimInstance -ClassName Win32_DiskPartition -Filter 'BootPartition=True' -ErrorAction Stop | Select-Object -First 1
            if ($null -ne $bp -and $bp.Type) {
                if ([string]$bp.Type -like 'GPT:*') { $style = 'GPT' } else { $style = 'MBR' }
            }
        } catch { $null = $_.Exception.Message }
    }
    return [PSCustomObject]@{ FirmwareType = $fw; OsDiskPartitionStyle = $style }
}

function Get-CpuMicrocodeState {
    $raw = Get-SafeRegistryValue -Path 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0' -Name 'Update Revision'
    $rev = $null; $hex = 'Unknown'
    if ($raw -is [byte[]] -and $raw.Length -ge 8) {
        $rev = [System.BitConverter]::ToUInt32($raw, 4)
        $hex = ('0x{0:X2}' -f $rev)
    } elseif ($raw -is [byte[]] -and $raw.Length -ge 4) {
        $rev = [System.BitConverter]::ToUInt32($raw, 0)
        $hex = ('0x{0:X2}' -f $rev)
    }
    return [PSCustomObject]@{ UpdateRevision = $rev; UpdateRevisionHex = $hex; IsMicrocodeZero = ($null -ne $rev -and $rev -eq 0) }
}

function Get-Tpm20State {
    $present = $false; $ready = $false; $enabled = $false; $spec = 'Unknown'
    try {
        if (Get-Command Get-Tpm -ErrorAction SilentlyContinue) {
            $t = Get-Tpm -ErrorAction Stop
            if ($null -ne $t) { $present = [bool]$t.TpmPresent; $ready = [bool]$t.TpmReady; $enabled = [bool]$t.TpmEnabled }
        }
    } catch { $null = $_.Exception.Message }
    try {
        $w = Get-CimInstance -Namespace 'root\CIMV2\Security\MicrosoftTpm' -ClassName Win32_Tpm -ErrorAction Stop | Select-Object -First 1
        if ($null -ne $w -and $w.SpecVersion) { $spec = [string]$w.SpecVersion }
    } catch { $null = $_.Exception.Message }
    $is20 = ($present -and $ready -and ($spec -eq 'Unknown' -or $spec -like '2.0*'))
    return [PSCustomObject]@{ Present = $present; Ready = $ready; Enabled = $enabled; SpecVersion = $spec; IsTpm20Ready = $is20 }
}

function Get-SecureBootServicingState {
    $stPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State'
    $svPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\Servicing'
    $sbEn = Get-SafeRegistryValue -Path $stPath -Name 'UEFISecureBootEnabled'
    $caStatus = Get-SafeRegistryValue -Path $svPath -Name 'UEFICA2023Status'
    $caErr = Get-SafeRegistryValue -Path $svPath -Name 'UEFICA2023Error'
    $caCap = Get-SafeRegistryValue -Path $svPath -Name 'WindowsUEFICA2023Capable'
    $avail = Get-SafeRegistryValue -Path $svPath -Name 'AvailableUpdates'
    return [PSCustomObject]@{
        UefiSecureBootEnabled   = if ($null -ne $sbEn) { [int]$sbEn -eq 1 } else { $null }
        UefiCa2023Status        = if ($null -ne $caStatus) { [string]$caStatus } else { $null }
        UefiCa2023Error         = if ($null -ne $caErr) { [int]$caErr } else { $null }
        WindowsUefiCa2023Capable = if ($null -ne $caCap) { [int]$caCap } else { $null }
        AvailableUpdates        = if ($null -ne $avail) { [int]$avail } else { $null }
    }
}

function Get-UefiModeFlagSet {
    $res = @{ SetupMode = $null; AuditMode = $null; DeployedMode = $null }
    if (-not (Get-Command Get-SecureBootUEFI -ErrorAction SilentlyContinue)) { return [PSCustomObject]$res }
    foreach ($name in @('SetupMode', 'AuditMode', 'DeployedMode')) {
        try {
            $v = Get-SecureBootUEFI -Name $name -ErrorAction Stop
            if ($null -ne $v -and $v.Bytes -is [byte[]] -and $v.Bytes.Length -ge 1) { $res[$name] = [int]$v.Bytes[0] }
        } catch { $null = $_.Exception.Message }
    }
    return [PSCustomObject]$res
}

function Get-UefiVariableBytesSafe {
    param([Parameter(Mandatory)][string]$Name)
    if (-not (Get-Command Get-SecureBootUEFI -ErrorAction SilentlyContinue)) { return $null }
    try {
        $v = Get-SecureBootUEFI -Name $Name -ErrorAction Stop
        if ($null -ne $v -and $v.Bytes -is [byte[]]) { return , [byte[]]$v.Bytes }
    } catch { $null = $_.Exception.Message }
    return $null
}

function Get-LiveSecureBootStoreAudit {
    param([Parameter(Mandatory)][string]$ExpectedPkSha256)
    $sbConfirmed = $null
    try {
        if (Get-Command Confirm-SecureBootUEFI -ErrorAction SilentlyContinue) { $sbConfirmed = [bool](Confirm-SecureBootUEFI -ErrorAction Stop) }
    } catch { $null = $_.Exception.Message }
    $modeFlags = Get-UefiModeFlagSet
    $servicing = Get-SecureBootServicingState
    $pkRaw = Get-UefiVariableBytesSafe -Name 'PK'; $kekRaw = Get-UefiVariableBytesSafe -Name 'KEK'
    $dbRaw = Get-UefiVariableBytesSafe -Name 'db'; $dbxRaw = Get-UefiVariableBytesSafe -Name 'dbx'
    $pkParsed = if ($null -ne $pkRaw) { try { ConvertFrom-UefiEsl -Bytes $pkRaw } catch { $null } } else { $null }
    $kekParsed = if ($null -ne $kekRaw) { try { ConvertFrom-UefiEsl -Bytes $kekRaw } catch { $null } } else { $null }
    $dbParsed = if ($null -ne $dbRaw) { try { ConvertFrom-UefiEsl -Bytes $dbRaw } catch { $null } } else { $null }
    $dbxParsed = $null; $dbxParseError = $null
    if ($null -ne $dbxRaw) {
        try { $dbxParsed = ConvertFrom-UefiEsl -Bytes $dbxRaw } catch { $dbxParseError = $_.Exception.Message }
    }
    $pkFailHits = New-Object System.Collections.Generic.List[string]
    $storePairs = @(
        @{ Name = 'PK'; Raw = $pkRaw; Parsed = $pkParsed },
        @{ Name = 'KEK'; Raw = $kekRaw; Parsed = $kekParsed },
        @{ Name = 'db'; Raw = $dbRaw; Parsed = $dbParsed },
        @{ Name = 'dbx'; Raw = $dbxRaw; Parsed = $dbxParsed }
    )
    foreach ($sp in $storePairs) {
        if ($null -eq $sp.Raw) { continue }
        $r = Test-PkFailMarkersAndDenylist -RawBytes $sp.Raw -ParsedCerts $(if ($null -ne $sp.Parsed) { $sp.Parsed.Certs } else { @() })
        foreach ($h in $r.Hits) { $pkFailHits.Add("$($sp.Name):$h") }
    }
    $pkFail = if ($null -ne $pkRaw -or $null -ne $kekRaw -or $null -ne $dbRaw -or $null -ne $dbxRaw) {
        [PSCustomObject]@{ Clean = ($pkFailHits.Count -eq 0); Hits = [string[]]$pkFailHits.ToArray() }
    } else { [PSCustomObject]@{ Clean = $null; Hits = @() } }
    $pkSha = if ($null -ne $pkParsed -and $pkParsed.Certs.Count -ge 1) { $pkParsed.Certs[0].Sha256 } else { $null }
    $pinMatch = ($null -ne $pkSha -and $pkSha -ceq $ExpectedPkSha256.ToLowerInvariant())
    $kekSubs = if ($null -ne $kekParsed) { @($kekParsed.Certs | ForEach-Object { $_.Subject }) } else { @() }
    $dbSubs = if ($null -ne $dbParsed) { @($dbParsed.Certs | ForEach-Object { $_.Subject }) } else { @() }
    return [PSCustomObject]@{
        SecureBootConfirmed = $sbConfirmed; ModeFlags = $modeFlags; Servicing = $servicing
        PkDerSha256 = $pkSha; CommunityPkPinMatch = $pinMatch; PkFail = $pkFail
        PkCertCount = if ($null -ne $pkParsed) { $pkParsed.Certs.Count } else { 0 }
        HasKek2023 = (@($kekSubs | Where-Object { $_ -match 'KEK 2K CA 2023' }).Count -gt 0)
        HasWinUefi2023 = (@($dbSubs | Where-Object { $_ -match 'Windows UEFI CA 2023' }).Count -gt 0)
        HasMsUefi2023 = (@($dbSubs | Where-Object { $_ -match 'Microsoft UEFI CA 2023' }).Count -gt 0)
        HasOptRom2023 = (@($dbSubs | Where-Object { $_ -match 'Option ROM UEFI CA 2023' }).Count -gt 0)
        DbxHashCount = if ($null -ne $dbxParsed) { $dbxParsed.Sha256Hashes.Count } else { 0 }
        DbxHashes = if ($null -ne $dbxParsed) { $dbxParsed.Sha256Hashes } else { @() }
        DbxParseError = $dbxParseError
        UefiVarsAccessible = ($null -ne $pkRaw -and $null -ne $kekRaw -and $null -ne $dbRaw)
    }
}

function Get-PeAuthenticodeSha256 {
    param([Parameter(Mandatory)][byte[]]$PeBytes)
    if ($PeBytes.Length -lt 0x80 -or $PeBytes[0] -ne 0x4D -or $PeBytes[1] -ne 0x5A) { throw 'Not a valid MZ/PE binary' }
    $peOff = [System.BitConverter]::ToInt32($PeBytes, 0x3C)
    if ($peOff -lt 0x40 -or ($peOff + 0x18) -gt $PeBytes.Length) { throw 'Invalid e_lfanew offset' }
    if ($PeBytes[$peOff] -ne 0x50 -or $PeBytes[$peOff + 1] -ne 0x45 -or $PeBytes[$peOff + 2] -ne 0 -or $PeBytes[$peOff + 3] -ne 0) { throw 'Missing PE signature' }
    $numSec = [int][System.BitConverter]::ToUInt16($PeBytes, $peOff + 6)
    $optSz = [int][System.BitConverter]::ToUInt16($PeBytes, $peOff + 20)
    $optOff = $peOff + 24
    if (($optOff + $optSz) -gt $PeBytes.Length) { throw 'Truncated PE optional header' }
    $magic = [System.BitConverter]::ToUInt16($PeBytes, $optOff)
    if ($magic -ne 0x010B -and $magic -ne 0x020B) { throw "Unsupported PE magic 0x$($magic.ToString('X4'))" }
    $ddBase = if ($magic -eq 0x010B) { $optOff + 96 } else { $optOff + 112 }
    $chkOff = $optOff + 64
    $secDirOff = $ddBase + 32
    if (($secDirOff + 8) -gt ($optOff + $optSz) -or ($secDirOff + 8) -gt $PeBytes.Length) { throw 'Truncated PE data directories' }
    $sizeOfHdrs = [int][System.BitConverter]::ToUInt32($PeBytes, $optOff + 60)
    if ($sizeOfHdrs -lt ($secDirOff + 8) -or $sizeOfHdrs -gt $PeBytes.Length) { throw 'Invalid PE SizeOfHeaders' }
    $secTable = $optOff + $optSz
    if (($secTable + ($numSec * 40)) -gt $PeBytes.Length) { throw 'Truncated PE section table' }
    $certTblOff = [int][System.BitConverter]::ToUInt32($PeBytes, $secDirOff)
    $certTblSz = [int][System.BitConverter]::ToUInt32($PeBytes, $secDirOff + 4)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        [void]$sha.TransformBlock($PeBytes, 0, $chkOff, $PeBytes, 0)
        [void]$sha.TransformBlock($PeBytes, $chkOff + 4, $secDirOff - ($chkOff + 4), $PeBytes, $chkOff + 4)
        [void]$sha.TransformBlock($PeBytes, $secDirOff + 8, $sizeOfHdrs - ($secDirOff + 8), $PeBytes, $secDirOff + 8)
        $secs = New-Object System.Collections.Generic.List[object]
        for ($i = 0; $i -lt $numSec; $i++) {
            $e = $secTable + ($i * 40)
            $rSz = [int][System.BitConverter]::ToUInt32($PeBytes, $e + 16)
            $rPtr = [int][System.BitConverter]::ToUInt32($PeBytes, $e + 20)
            if ($rSz -lt 0 -or $rPtr -lt 0) { throw 'Negative PE section range' }
            if ($rSz -gt 0) { $secs.Add([PSCustomObject]@{ Ptr = $rPtr; Sz = $rSz }) }
        }
        $sumBytes = $sizeOfHdrs
        foreach ($s in ($secs | Sort-Object Ptr)) {
            if (($s.Ptr + $s.Sz) -gt $PeBytes.Length) { throw 'PE section OOB' }
            [void]$sha.TransformBlock($PeBytes, $s.Ptr, $s.Sz, $PeBytes, $s.Ptr)
            $sumBytes += $s.Sz
        }
        $tailLimit = if ($certTblOff -gt 0 -and $certTblSz -gt 0) { $certTblOff } else { $PeBytes.Length }
        if ($tailLimit -gt $sumBytes) {
            [void]$sha.TransformBlock($PeBytes, $sumBytes, $tailLimit - $sumBytes, $PeBytes, $sumBytes)
        }
        [void]$sha.TransformFinalBlock([byte[]]@(), 0, 0)
        return ([System.BitConverter]::ToString($sha.Hash).Replace('-', '').ToLowerInvariant())
    } finally { $sha.Dispose() }
}

function Resolve-EspBootmgfwPath {
    param([string]$OverridePath = '')
    if (-not [string]::IsNullOrWhiteSpace($OverridePath)) { return $OverridePath }
    if (-not (Get-Command Get-Partition -ErrorAction SilentlyContinue)) { return $null }
    try {
        $esp = Get-Partition -ErrorAction Stop | Where-Object { $_.GptType -ieq '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}' } | Select-Object -First 1
        if ($null -eq $esp) { return $null }
        foreach ($ap in @($esp.AccessPaths)) {
            if ([string]::IsNullOrWhiteSpace($ap)) { continue }
            $cand = Join-Path $ap 'EFI\Microsoft\Boot\bootmgfw.efi'
            if ([System.IO.File]::Exists($cand)) { return $cand }
        }
    } catch { $null = $_.Exception.Message }
    return $null
}

function Get-BootmgfwChainSummary {
    param([Parameter(Mandatory)][string]$FilePath)
    $sig = Get-AuthenticodeSignature -LiteralPath $FilePath -ErrorAction Stop
    $signerSubj = if ($null -ne $sig.SignerCertificate) { [string]$sig.SignerCertificate.Subject } else { '' }
    $signerIss = if ($null -ne $sig.SignerCertificate) { [string]$sig.SignerCertificate.Issuer } else { '' }
    $chainSubs = New-Object System.Collections.Generic.List[string]
    if ($null -ne $sig.SignerCertificate) {
        $chain = [System.Security.Cryptography.X509Certificates.X509Chain]::new()
        try {
            $chain.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::NoCheck
            [void]$chain.Build($sig.SignerCertificate)
            foreach ($el in $chain.ChainElements) { $chainSubs.Add([string]$el.Certificate.Subject) }
        } finally { $chain.Reset() }
    }
    $allTxt = (@($signerSubj, $signerIss) + @($chainSubs.ToArray())) -join ' | '
    $signed2023 = ($allTxt -match 'Windows UEFI CA 2023')
    return [PSCustomObject]@{
        Status        = [string]$sig.Status
        SignerSubject = $signerSubj
        SignerIssuer  = $signerIss
        SignedBy2023Ca = [bool]$signed2023
        ChainSubjects = [string[]]$chainSubs.ToArray()
    }
}

function Test-EspBootmgfwTrust {
    param(
        [string]$BootmgfwPath = '',
        [AllowEmptyCollection()][string[]]$DbxHashes = @()
    )
    $resolved = Resolve-EspBootmgfwPath -OverridePath $BootmgfwPath
    if ([string]::IsNullOrWhiteSpace($resolved) -or -not [System.IO.File]::Exists($resolved)) {
        return [PSCustomObject]@{
            Found = $false; AccessDenied = $false; Path = $resolved; FileSha256 = $null; AuthenticodeSha256 = $null
            SignatureStatus = 'NotFound'; SignerSubject = ''; SignerIssuer = ''
            SignedBy2023Ca = $false; RevokedInDbx = $false; Ok = $false
        }
    }
    try {
        $raw = [System.IO.File]::ReadAllBytes($resolved)
    } catch {
        $null = $_.Exception.Message
        return [PSCustomObject]@{
            Found = $true; AccessDenied = $true; Path = $resolved; FileSha256 = $null; AuthenticodeSha256 = $null
            SignatureStatus = 'AccessDenied'; SignerSubject = ''; SignerIssuer = ''
            SignedBy2023Ca = $false; RevokedInDbx = $false; Ok = $false
        }
    }
    $fileSha = Get-Sha256Hex -Bytes $raw
    $authSha = try { Get-PeAuthenticodeSha256 -PeBytes $raw } catch { $null }
    $dbxSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($h in @($DbxHashes)) { if (-not [string]::IsNullOrWhiteSpace($h)) { [void]$dbxSet.Add($h) } }
    $revoked = ($dbxSet.Contains($fileSha) -or ($null -ne $authSha -and $dbxSet.Contains($authSha)))
    $sigInfo = try { Get-BootmgfwChainSummary -FilePath $resolved } catch {
        [PSCustomObject]@{ Status = 'Error'; SignerSubject = ''; SignerIssuer = ''; SignedBy2023Ca = $false; ChainSubjects = @() }
    }
    $ok = (-not $revoked) -and ($sigInfo.Status -eq 'Valid') -and $sigInfo.SignedBy2023Ca
    return [PSCustomObject]@{
        Found = $true; AccessDenied = $false; Path = $resolved; FileSha256 = $fileSha; AuthenticodeSha256 = $authSha
        SignatureStatus = $sigInfo.Status; SignerSubject = $sigInfo.SignerSubject; SignerIssuer = $sigInfo.SignerIssuer
        SignedBy2023Ca = [bool]$sigInfo.SignedBy2023Ca; RevokedInDbx = [bool]$revoked; Ok = [bool]$ok
    }
}

function Add-PreFlashFinding {
    param(
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Failures,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Warnings
    )
    if (-not $State.Smbios.Ok) { $Failures.Add("SMBIOS board is not verified HUANANZHI X99-TF (GHX99014/15): $($State.Smbios.Summary)") }
    if ($State.Hvci.HvciRegistryEnabled -or $State.Hvci.HvciRunning -eq $true) { $Warnings.Add('HVCI (Memory Integrity) is enabled; disable temporarily before Intel FPT flashing.') }
    if ($State.Hvci.VulnerableDriverBlocklist) { $Warnings.Add('Microsoft VulnerableDriverBlocklist is enabled; disable temporarily before Intel FPT flashing and re-enable after.') }
    if ($State.BitLocker.State -ne 'OFF') { $Warnings.Add("BitLocker state is $($State.BitLocker.State); suspend BitLocker or save Recovery Keys across all fixed drives.") }
    if ($State.FwDisk.FirmwareType -ne 'UEFI' -or $State.FwDisk.OsDiskPartitionStyle -ne 'GPT') {
        $Warnings.Add("Firmware=$($State.FwDisk.FirmwareType), OS Disk=$($State.FwDisk.OsDiskPartitionStyle); convert MBR->GPT before flashing 2_UEFI_SB/3_UEFI_SB_TPM.")
    }
}

function Add-PostFlashFinding {
    param(
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Failures,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Warnings
    )
    $sb = $State.Sb; $boot = $State.Boot; $tpm = $State.Tpm; $ucode = $State.Ucode
    if ($sb.PkFail.Clean -eq $false) { $Failures.Add("PKfail detected in live PK: $($sb.PkFail.Hits -join ', ')") }
    if ($sb.UefiVarsAccessible) {
        if (-not $sb.CommunityPkPinMatch) { $Failures.Add("Live PK DER SHA-256 ($($sb.PkDerSha256)) does not match pinned Community PK.") }
        if ($sb.ModeFlags.SetupMode -eq 1) { $Failures.Add('UEFI SetupMode=1 (Secure Boot keys not enforced).') }
        if (-not $sb.HasKek2023 -or -not $sb.HasWinUefi2023 -or -not $sb.HasMsUefi2023 -or -not $sb.HasOptRom2023) {
            $Failures.Add('Missing required Microsoft 2023 Secure Boot CA certificate(s) in KEK/db.')
        }
        if ($sb.PSObject.Properties['DbxParseError'] -and $sb.DbxParseError) {
            $Failures.Add("Live dbx failed strict UEFI ESL parsing (fail-closed): $($sb.DbxParseError)")
        } elseif ($sb.DbxHashCount -lt 443) { $Warnings.Add("Live dbx contains $($sb.DbxHashCount) SHA-256 entries (< 443 baseline).") }
    } else { $Warnings.Add('Live UEFI variables PK/KEK/db/dbx unavailable (run elevated under UEFI boot).') }
    if ($sb.Servicing.UefiSecureBootEnabled -eq $true -and $sb.Servicing.UefiCa2023Status -ne 'Updated') {
        $Warnings.Add("UEFICA2023Status is '$($sb.Servicing.UefiCa2023Status)' (expected 'Updated').")
    }
    if ($boot.RevokedInDbx) { $Failures.Add("ESP bootmgfw.efi is REVOKED in live dbx! (AuthSHA256=$($boot.AuthenticodeSha256))") }
    elseif (-not $boot.Found -or ($boot.PSObject.Properties['AccessDenied'] -and $boot.AccessDenied)) {
        $Warnings.Add("ESP bootmgfw.efi not readable ($($boot.SignatureStatus); run elevated on UEFI GPT system).")
    }
    elseif (-not $boot.SignedBy2023Ca) { $Warnings.Add("ESP bootmgfw.efi is not yet signed by Windows UEFI CA 2023 (Status=$($boot.SignatureStatus), Issuer=$($boot.SignerIssuer)).") }
    if (-not $tpm.IsTpm20Ready) { $Warnings.Add("TPM 2.0 not ready (Present=$($tpm.Present), Ready=$($tpm.Ready), Spec=$($tpm.SpecVersion)).") }
    if (-not $ucode.IsMicrocodeZero) { $Warnings.Add("CPU microcode is $($ucode.UpdateRevisionHex) (expected 0x00 for Xeon E5 v3 unlock).") }
}

function Invoke-X99WindowsVerification {
    param(
        [ValidateSet('PreFlash', 'PostFlash')][string]$Mode = 'PostFlash',
        [string]$ExpectedCommunityPkSha256 = 'b1fecc141eda830114a71025bdae4f75ebf0061434fb8ffc916d266feebc6295',
        [string]$BootmgfwPath = ''
    )
    $failures = New-Object System.Collections.Generic.List[string]
    $warnings = New-Object System.Collections.Generic.List[string]
    $smbios = Test-X99SmbiosIdentity
    $hvci = Get-HvciAndBlocklistState
    $bl = Get-AllFixedDrivesBitLockerState
    $fwDisk = Get-FirmwareAndOsDiskState
    $ucode = Get-CpuMicrocodeState
    $tpm = Get-Tpm20State
    $sb = Get-LiveSecureBootStoreAudit -ExpectedPkSha256 $ExpectedCommunityPkSha256
    $boot = Test-EspBootmgfwTrust -BootmgfwPath $BootmgfwPath -DbxHashes $sb.DbxHashes
    if ($Mode -eq 'PreFlash') {
        Add-PreFlashFinding -State ([PSCustomObject]@{ Smbios = $smbios; Hvci = $hvci; BitLocker = $bl; FwDisk = $fwDisk }) -Failures $failures -Warnings $warnings
    } else {
        if (-not $smbios.Ok) { $warnings.Add("SMBIOS mismatch: $($smbios.Summary)") }
        Add-PostFlashFinding -State ([PSCustomObject]@{ Sb = $sb; Boot = $boot; Tpm = $tpm; Ucode = $ucode }) -Failures $failures -Warnings $warnings
    }
    return [PSCustomObject]@{
        SchemaVersion = '1.0'
        Mode          = $Mode
        ReadOnly      = $true
        CapturedUtc   = [System.DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
        Ok            = ($failures.Count -eq 0)
        Failures      = [string[]]$failures.ToArray()
        Warnings      = [string[]]$warnings.ToArray()
        Smbios        = $smbios
        HvciBlocklist = $hvci
        BitLocker     = $bl
        FirmwareDisk  = $fwDisk
        Microcode     = $ucode
        Tpm           = $tpm
        SecureBoot    = $sb
        EspBootmgfw   = $boot
    }
}

function Format-X99VerificationText {
    param([Parameter(Mandatory)]$Report)
    $lines = New-Object System.Collections.Generic.List[string]
    $badge = if ($Report.Ok) { 'PASS' } else { 'FAIL' }
    $lines.Add("=== HUANANZHI X99-TF Windows Read-Only Verifier ($($Report.Mode)) [$badge] ===")
    $lines.Add("SMBIOS      : Ok=$($Report.Smbios.Ok) ($($Report.Smbios.Summary))")
    $lines.Add("Firmware/OS : $($Report.FirmwareDisk.FirmwareType) / $($Report.FirmwareDisk.OsDiskPartitionStyle) | BitLocker=$($Report.BitLocker.State)")
    $lines.Add("HVCI/Block  : Reg=$($Report.HvciBlocklist.HvciRegistryEnabled) Running=$($Report.HvciBlocklist.HvciRunning) Blocklist=$($Report.HvciBlocklist.VulnerableDriverBlocklist)")
    $lines.Add("Microcode   : $($Report.Microcode.UpdateRevisionHex) (uCode0=$($Report.Microcode.IsMicrocodeZero)) | TPM2.0=$($Report.Tpm.IsTpm20Ready) ($($Report.Tpm.SpecVersion))")
    $lines.Add("Secure Boot : Confirmed=$($Report.SecureBoot.SecureBootConfirmed) PinMatch=$($Report.SecureBoot.CommunityPkPinMatch) PKfailClean=$($Report.SecureBoot.PkFail.Clean) dbx=$($Report.SecureBoot.DbxHashCount)")
    $lines.Add("2023 CA Svc : Status=$($Report.SecureBoot.Servicing.UefiCa2023Status) Capable=$($Report.SecureBoot.Servicing.WindowsUefiCa2023Capable) SetupMode=$($Report.SecureBoot.ModeFlags.SetupMode) Deployed=$($Report.SecureBoot.ModeFlags.DeployedMode)")
    $lines.Add("bootmgfw.efi: Found=$($Report.EspBootmgfw.Found) Status=$($Report.EspBootmgfw.SignatureStatus) Signed2023CA=$($Report.EspBootmgfw.SignedBy2023Ca) RevokedInDbx=$($Report.EspBootmgfw.RevokedInDbx)")
    foreach ($f in @($Report.Failures)) { $lines.Add("  [FAIL] $f") }
    foreach ($w in @($Report.Warnings)) { $lines.Add("  [WARN] $w") }
    return [string[]]$lines.ToArray()
}

if ($MyInvocation.InvocationName -eq '.') { return }

$report = Invoke-X99WindowsVerification -Mode $Mode -ExpectedCommunityPkSha256 $ExpectedCommunityPkSha256 -BootmgfwPath $BootmgfwPath
if ($Json) {
    Write-Output ($report | ConvertTo-Json -Depth 8)
} else {
    Format-X99VerificationText -Report $report | ForEach-Object { Write-Output $_ }
}
if (-not $report.Ok) { exit 1 }
exit 0
