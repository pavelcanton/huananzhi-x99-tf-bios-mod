#Requires -Version 5.1
<#
.SYNOPSIS
    Strictly read-only PreFlash / PostFlash Windows verifier for HUANANZHI X99-TF (GHX99015).
.DESCRIPTION
    Performs zero-mutation pre-flash platform readiness checks (SMBIOS, HVCI/Blocklist, BitLocker,
    UEFI/GPT) and post-flash Secure Boot / TPM 2.0 / uCode 0x00 / ESP bootmgfw.efi embedded PKCS#7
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
$script:EfiCertSha384Guid = [guid]'ff3e5307-9fd0-48c9-85f1-8ad56c701e01'
$script:EfiCertSha512Guid = [guid]'093e0fae-a6c4-4f50-9f1b-d41e2b89c19a'
$script:EfiCertX509Sha256Guid = [guid]'3bd2a492-96c0-4079-b420-fcf98ef103ed'
$script:EfiCertX509Sha384Guid = [guid]'7076876e-80c2-4ee6-aad2-28b349a6865b'
$script:EfiCertX509Sha512Guid = [guid]'446dbf63-2502-4cda-bcfa-2465d2b0fe9d'
$script:MsDbxSvnOwnerGuid = '9d132b6c-59d5-4388-ab1c-185cfcb2eb92'
$script:PkFailTextMarkers = @(('DO NOT ' + 'TRUST'), ('AMI Test ' + 'PK'), ('DO NOT ' + 'SHIP'))
$script:CompromisedPkDerSha256s = @('cca4e3f3170230030dc3e33d1e3fa7d1383de8b3367430892e93cbccde034ce0')
$script:CompromisedPkSpkiSha256s = @('e7be396aef09b18206ea7677afefd18e9f4a6dda336d5ed96e192915cad96d7f')
$script:PinnedMs2023Cas = @{
    Kek2023     = @{ Der = '3cd3f0309edae228767a976dd40d9f4affc4fbd5218f2e8cc3c9dd97e8ac6f9d'; Spki = '0f5b9c6e752dc238a09810a1e58cf25d82c532bffd34e82480195e8243892e1a' }
    WinUefi2023 = @{ Der = '076f1fea90ac29155ebf77c17682f75f1fdd1be196da302dc8461e350a9ae330'; Spki = 'b45bbdd94c9bf231bb8d9dbf47f6dc917fe7ebea7ef95aeede218d7e9d395f9a' }
    MsUefi2023  = @{ Der = 'f6124e34125bee3fe6d79a574eaa7b91c0e7bd9d929c1a321178efd611dad901'; Spki = 'f0f6d23f74457473749a72d5aa55b9efe491dd0bc3068905b019940abe8b5cc3' }
    OptRom2023  = @{ Der = 'e5be3e64c6e66a281457ecdece0d6d0787577aad2a3a0144262c10c14ba8d8f1'; Spki = '70b05022adf8de3061983894f3be9140205f84aaa49a860734337a45d9d93d4a' }
}
$script:WinReservedDevices = @('CON', 'PRN', 'AUX', 'NUL', 'CONIN$', 'CONOUT$', 'COM0', 'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9', 'LPT0', 'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9')
$script:MaxBootmgfwBytes = 33554432L

function Get-PropOrDefault {
    param($Obj, [Parameter(Mandatory)][string]$Name, $Default = $null)
    if ($null -ne $Obj -and $null -ne $Obj.PSObject.Properties[$Name]) { return $Obj.$Name }
    return $Default
}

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

function Get-HashHex {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes,
        [ValidateSet('SHA256', 'SHA384', 'SHA512')][string]$Algorithm = 'SHA256'
    )
    $h = [System.Security.Cryptography.HashAlgorithm]::Create($Algorithm)
    try {
        return ([System.BitConverter]::ToString($h.ComputeHash($Bytes)).Replace('-', '').ToLowerInvariant())
    } finally { $h.Dispose() }
}

function Get-Sha256Hex {
    param([Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes)
    return (Get-HashHex -Bytes $Bytes -Algorithm 'SHA256')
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

function Get-X509TbsDer {
    param([Parameter(Mandatory)][byte[]]$CertDer)
    $outer = Read-DerTlv -Buf $CertDer -Offset 0 -Limit $CertDer.Length
    if ($outer.Tag -ne 0x30 -or $outer.End -ne $CertDer.Length) { throw 'Not a DER X.509 SEQUENCE' }
    $tbs = Read-DerTlv -Buf $CertDer -Offset $outer.ValStart -Limit $outer.End
    if ($tbs.Tag -ne 0x30) { throw 'Missing TBSCertificate SEQUENCE' }
    $tbsLen = $tbs.End - $tbs.Start
    $out = New-Object byte[] $tbsLen
    [System.Buffer]::BlockCopy($CertDer, $tbs.Start, $out, 0, $tbsLen)
    return , $out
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
    param([Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Haystack, [Parameter(Mandatory)][byte[]]$Needle)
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
        [Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$RawBytes,
        [AllowEmptyCollection()][object[]]$ParsedCerts = @()
    )
    $hits = New-Object System.Collections.Generic.List[string]
    if ($RawBytes.Length -gt 0) {
        $lowRaw = New-Object byte[] $RawBytes.Length
        for ($i = 0; $i -lt $RawBytes.Length; $i++) {
            $b = $RawBytes[$i]
            $lowRaw[$i] = if ($b -ge 65 -and $b -le 90) { [byte]($b + 32) } else { $b }
        }
        foreach ($m in $script:PkFailTextMarkers) {
            $ml = $m.ToLowerInvariant()
            foreach ($enc in @(
                @{ Name = 'ASCII'; Bytes = [System.Text.Encoding]::ASCII.GetBytes($ml) },
                @{ Name = 'UTF-16LE'; Bytes = [System.Text.Encoding]::Unicode.GetBytes($ml) },
                @{ Name = 'UTF-16BE'; Bytes = [System.Text.Encoding]::BigEndianUnicode.GetBytes($ml) }
            )) {
                if (Test-BytesContainsPattern -Haystack $lowRaw -Needle $enc.Bytes) { $hits.Add("Marker:$m($($enc.Name))") }
            }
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
    $spkiSha256 = Get-Sha256Hex -Bytes (Get-X509SpkiDer -CertDer $DerBytes)
    $tbsDer = Get-X509TbsDer -CertDer $DerBytes
    $cert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new([byte[]]$DerBytes)
    try {
        $notBeforeUtc = $cert.NotBefore.ToUniversalTime()
        $notAfterUtc = $cert.NotAfter.ToUniversalTime()
        return [PSCustomObject]@{
            Subject    = [string]$cert.Subject
            Issuer     = [string]$cert.Issuer
            OwnerGuid  = $OwnerGuid
            Sha256     = $sha256
            SpkiSha256 = $spkiSha256
            TbsSha256  = (Get-HashHex -Bytes $tbsDer -Algorithm 'SHA256')
            TbsSha384  = (Get-HashHex -Bytes $tbsDer -Algorithm 'SHA384')
            TbsSha512  = (Get-HashHex -Bytes $tbsDer -Algorithm 'SHA512')
            NotBefore  = $notBeforeUtc.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
            NotAfter   = $notAfterUtc.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
            IsExpired  = ([System.DateTime]::UtcNow -gt $notAfterUtc)
        }
    } finally { $cert.Reset() }
}

function Add-UefiEslSignatureEntry {
    param(
        [Parameter(Mandatory)][guid]$SigType,
        [Parameter(Mandatory)][string]$OwnerGuid,
        [Parameter(Mandatory)][byte[]]$Payload,
        [Parameter(Mandatory)]$Acc
    )
    $pLen = $Payload.Length
    $Acc.TotalEntries++
    if ($OwnerGuid -ieq $script:MsDbxSvnOwnerGuid) { $Acc.SvnEntries++ }
    if ($SigType -eq $script:EfiCertX509Guid) {
        $Acc.Certs.Add((ConvertFrom-UefiEslCertEntry -DerBytes $Payload -OwnerGuid $OwnerGuid))
        return
    }
    $Acc.NonX509Count++
    if ($SigType -eq $script:EfiCertSha256Guid) {
        if ($pLen -ne 32) { throw "Invalid EFI_CERT_SHA256 entry length $pLen" }
        $Acc.ImgSha256.Add(([System.BitConverter]::ToString($Payload).Replace('-', '').ToLowerInvariant()))
    } elseif ($SigType -eq $script:EfiCertSha384Guid) {
        if ($pLen -ne 48) { throw "Invalid EFI_CERT_SHA384 entry length $pLen" }
        $Acc.ImgSha384.Add(([System.BitConverter]::ToString($Payload).Replace('-', '').ToLowerInvariant()))
    } elseif ($SigType -eq $script:EfiCertSha512Guid) {
        if ($pLen -ne 64) { throw "Invalid EFI_CERT_SHA512 entry length $pLen" }
        $Acc.ImgSha512.Add(([System.BitConverter]::ToString($Payload).Replace('-', '').ToLowerInvariant()))
    } elseif ($SigType -eq $script:EfiCertX509Sha256Guid) {
        if ($pLen -ne 48) { throw "Invalid EFI_CERT_X509_SHA256 entry length $pLen" }
        $Acc.TbsSha256.Add(([System.BitConverter]::ToString($Payload, 0, 32).Replace('-', '').ToLowerInvariant()))
    } elseif ($SigType -eq $script:EfiCertX509Sha384Guid) {
        if ($pLen -ne 64) { throw "Invalid EFI_CERT_X509_SHA384 entry length $pLen" }
        $Acc.TbsSha384.Add(([System.BitConverter]::ToString($Payload, 0, 48).Replace('-', '').ToLowerInvariant()))
    } elseif ($SigType -eq $script:EfiCertX509Sha512Guid) {
        if ($pLen -ne 80) { throw "Invalid EFI_CERT_X509_SHA512 entry length $pLen" }
        $Acc.TbsSha512.Add(([System.BitConverter]::ToString($Payload, 0, 64).Replace('-', '').ToLowerInvariant()))
    } else {
        throw "Unsupported UEFI ESL SignatureType: $SigType"
    }
}

function ConvertFrom-UefiEsl {
    param([Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes)
    $acc = [PSCustomObject]@{
        Certs = (New-Object System.Collections.Generic.List[object]); TotalEntries = 0; SvnEntries = 0; NonX509Count = 0
        ImgSha256 = (New-Object System.Collections.Generic.List[string]); ImgSha384 = (New-Object System.Collections.Generic.List[string]); ImgSha512 = (New-Object System.Collections.Generic.List[string])
        TbsSha256 = (New-Object System.Collections.Generic.List[string]); TbsSha384 = (New-Object System.Collections.Generic.List[string]); TbsSha512 = (New-Object System.Collections.Generic.List[string])
    }
    [int64]$pos = 0L; [int64]$bufLen = [int64]$Bytes.Length; $listCount = 0
    while ($pos -lt $bufLen) {
        if (($pos + 28L) -gt $bufLen) { throw "Truncated UEFI ESL header at offset $pos" }
        $gBuf = New-Object byte[] 16
        [System.Buffer]::BlockCopy($Bytes, [int]$pos, $gBuf, 0, 16)
        $sigType = [guid]::new($gBuf)
        [int64]$listSz = [System.BitConverter]::ToUInt32($Bytes, [int]$pos + 16)
        [int64]$hdrSz = [System.BitConverter]::ToUInt32($Bytes, [int]$pos + 20)
        [int64]$sigSz = [System.BitConverter]::ToUInt32($Bytes, [int]$pos + 24)
        [int64]$hdrTotal = 28L + $hdrSz; [int64]$listEnd = $pos + $listSz
        if ($listSz -lt 28L -or $hdrTotal -ge $listSz -or $sigSz -le 16L -or $listEnd -gt $bufLen) {
            throw "Invalid UEFI ESL sizes at offset $pos (list=$listSz hdr=$hdrSz sig=$sigSz)"
        }
        [int64]$dataLen = $listSz - $hdrTotal
        if (($dataLen % $sigSz) -ne 0L -or $dataLen -le 0L) { throw "Misaligned UEFI ESL payload at offset $pos" }
        [int64]$cur = $pos + $hdrTotal
        while ($cur -lt $listEnd) {
            $ownBuf = New-Object byte[] 16
            [System.Buffer]::BlockCopy($Bytes, [int]$cur, $ownBuf, 0, 16)
            $pLen = [int]($sigSz - 16L)
            $payload = New-Object byte[] $pLen
            [System.Buffer]::BlockCopy($Bytes, [int]($cur + 16L), $payload, 0, $pLen)
            Add-UefiEslSignatureEntry -SigType $sigType -OwnerGuid ([guid]::new($ownBuf)).ToString() -Payload $payload -Acc $acc
            $cur += $sigSz
        }
        $listCount++; $pos = $listEnd
    }
    if ($listCount -eq 0) { throw 'Empty UEFI ESL buffer' }
    $img256 = [string[]]$acc.ImgSha256.ToArray(); $tbs256 = [string[]]$acc.TbsSha256.ToArray()
    return [PSCustomObject]@{
        Lists = $listCount; TotalEntries = $acc.TotalEntries; SvnEntries = $acc.SvnEntries; NonX509Count = $acc.NonX509Count
        Certs = [object[]]$acc.Certs.ToArray()
        ImageSha256Hashes = $img256; ImageSha384Hashes = [string[]]$acc.ImgSha384.ToArray(); ImageSha512Hashes = [string[]]$acc.ImgSha512.ToArray()
        CertTbsSha256s = $tbs256; CertTbsSha384s = [string[]]$acc.TbsSha384.ToArray(); CertTbsSha512s = [string[]]$acc.TbsSha512.ToArray()
        Sha256Hashes = [string[]](@($img256) + @($tbs256))
    }
}

function Test-PinnedCertPresent {
    param(
        [AllowEmptyCollection()][object[]]$Certs,
        [Parameter(Mandatory)][string]$DerSha256,
        [Parameter(Mandatory)][string]$SpkiSha256
    )
    foreach ($c in @($Certs)) {
        if ($null -eq $c) { continue }
        if ($c.Sha256 -ceq $DerSha256 -and $c.SpkiSha256 -ceq $SpkiSha256 -and (-not $c.IsExpired)) { return $true }
    }
    return $false
}

function Test-X99SmbiosIdentity {
    $bb = $null; $bi = $null; $wmiErr = $false
    try { $bb = @(Get-CimInstance -ClassName Win32_BaseBoard -ErrorAction Stop) | Select-Object -First 1 } catch { $null = $_.Exception.Message; $wmiErr = $true }
    try { $bi = @(Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop) | Select-Object -First 1 } catch { $null = $_.Exception.Message; $wmiErr = $true }
    $mfg = if ($null -ne $bb) { (([string]$bb.Manufacturer) -replace '\s+', ' ').Trim() } else { '' }
    $prod = if ($null -ne $bb) { (([string]$bb.Product) -replace '\s+', ' ').Trim() } else { '' }
    $bver = if ($null -ne $bi) { (([string]$bi.SMBIOSBIOSVersion) -replace '\s+', ' ').Trim() } else { '' }
    $bnam = if ($null -ne $bi) { (([string]$bi.Name) -replace '\s+', ' ').Trim() } else { '' }
    $fields = @($mfg, $prod, $bver, $bnam)
    $summary = (($fields | Where-Object { $_ }) -join ' ').Trim()
    $oemRe = '\A(?:To be filled(?:\s+by\s+O\.?E\.?M\.?)?|Default string)?\z'
    $badRe = '(?<![A-Za-z0-9])(?:X99-(?:F\d+|T\d+|BD\d+|QD\d+|8M(?:-F)?|TF-Q|TF\s+(?!GHX9901[45]\z)\S|TF[^\s])|GAMING)(?![A-Za-z0-9])'
    $hasBad = $false
    foreach ($f in $fields) { if ($f -match $badRe) { $hasBad = $true } }
    $vendorOk = ($mfg -match '\AHUANANZHI\z')
    $vendorBlank = ($mfg -match $oemRe)
    $prodExactTf = ($prod -match '\A(?:HUANANZHI\s+)?(?:X99-TF(?:\s+GHX9901[45])?|GHX9901[45])\z')
    $prodBlank = ($prod -match $oemRe)
    $hasGh = ($bver -match '(?<![A-Za-z0-9])GHX9901[45](?![A-Za-z0-9])') -or ($bnam -match '(?<![A-Za-z0-9])GHX9901[45](?![A-Za-z0-9])')
    $ok = (-not $wmiErr) -and (-not $hasBad) -and ($null -ne $bb) -and ($null -ne $bi) -and (
        ($vendorOk -and $prodExactTf) -or (($vendorOk -or $vendorBlank) -and $prodBlank -and $hasGh)
    )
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
        HvciRegistryEnabled       = ($null -ne $hvciReg -and [int]$hvciReg -eq 1)
        HvciRunning               = $hvciRunning
        VulnerableDriverBlocklist = $blEnabled
    }
}

function ConvertTo-BitLockerTriState {
    param($Volume)
    if ($null -eq $Volume) { return 'UNKNOWN' }
    $lk = Get-PropOrDefault -Obj $Volume -Name 'LockStatus' -Default $null
    if ($lk -eq 'Locked' -or $lk -eq 1) { return 'ON' }
    $p = Get-PropOrDefault -Obj $Volume -Name 'ProtectionStatus' -Default $null
    if ($p -is [System.Array]) {
        foreach ($item in $p) { if ($item -eq 'On' -or $item -eq 1) { return 'ON' } }
        return 'UNKNOWN'
    }
    if ($p -eq 'On' -or $p -eq 1) { return 'ON' }
    if ($p -eq 'Off' -or $p -eq 0) {
        $vs = Get-PropOrDefault -Obj $Volume -Name 'VolumeStatus' -Default $null
        if ($null -ne $vs -and $vs -ne 'FullyDecrypted' -and $vs -ne 0) { return 'UNKNOWN' }
        return 'OFF'
    }
    return 'UNKNOWN'
}

function Get-SingleDriveBitLockerStatus {
    param([Parameter(Mandatory)][string]$DriveLetter, [bool]$HasBlCmdlet)
    $st = 'UNKNOWN'; $ambig = $false
    if ($HasBlCmdlet) {
        try {
            $va = @(Get-BitLockerVolume -MountPoint $DriveLetter -ErrorAction Stop)
            foreach ($vi in $va) { if ((ConvertTo-BitLockerTriState -Volume $vi) -eq 'ON') { return 'ON' } }
            if ($va.Count -eq 1 -and (ConvertTo-BitLockerTriState -Volume $va[0]) -eq 'OFF') { $st = 'OFF' }
            elseif ($va.Count -ge 1) { $ambig = $true }
        } catch { $null = $_.Exception.Message }
    }
    if ($st -eq 'UNKNOWN') {
        try {
            $wa = @(Get-CimInstance -Namespace 'root\CIMV2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -Filter "DriveLetter='$DriveLetter'" -ErrorAction Stop)
            foreach ($wi in $wa) { if ((ConvertTo-BitLockerTriState -Volume $wi) -eq 'ON') { return 'ON' } }
            if (-not $ambig -and $wa.Count -eq 1 -and (ConvertTo-BitLockerTriState -Volume $wa[0]) -eq 'OFF') { $st = 'OFF' }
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
            if ($di.DriveType -ne [System.IO.DriveType]::Fixed) { continue }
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
        if (-not ('Win32.X99VerifyFwType' -as [type])) {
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
            if ($null -ne $bp -and $bp.Type) { $style = if ([string]$bp.Type -like 'GPT:*') { 'GPT' } else { 'MBR' } }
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
    $is20 = ($present -and $ready -and $enabled -and ($spec -like '2.0*'))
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
        UefiSecureBootEnabled    = if ($null -ne $sbEn) { [int]$sbEn -eq 1 } else { $null }
        UefiCa2023Status         = if ($null -ne $caStatus) { [string]$caStatus } else { $null }
        UefiCa2023Error          = if ($null -ne $caErr) { [int]$caErr } else { $null }
        WindowsUefiCa2023Capable = if ($null -ne $caCap) { [int]$caCap } else { $null }
        AvailableUpdates         = if ($null -ne $avail) { [int]$avail } else { $null }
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

function Get-TrustStorePkFailAudit {
    param([Parameter(Mandatory)][object[]]$TrustStorePairs)
    $hits = New-Object System.Collections.Generic.List[string]; $anyPresent = $false
    foreach ($sp in $TrustStorePairs) {
        if ($null -eq $sp.Raw) { continue }
        $anyPresent = $true
        $certs = if ($null -ne $sp.Parsed) { $sp.Parsed.Certs } else { @() }
        $r = Test-PkFailMarkersAndDenylist -RawBytes $sp.Raw -ParsedCerts $certs
        foreach ($h in $r.Hits) { $hits.Add("$($sp.Name):$h") }
    }
    if (-not $anyPresent) { return [PSCustomObject]@{ Clean = $null; Hits = @() } }
    return [PSCustomObject]@{ Clean = ($hits.Count -eq 0); Hits = [string[]]$hits.ToArray() }
}

function Get-LiveSecureBootStoreAudit {
    param([Parameter(Mandatory)][string]$ExpectedPkSha256)
    $sbConfirmed = $null
    try {
        if (Get-Command Confirm-SecureBootUEFI -ErrorAction SilentlyContinue) { $sbConfirmed = [bool](Confirm-SecureBootUEFI -ErrorAction Stop) }
    } catch { $null = $_.Exception.Message }
    $pkRaw = Get-UefiVariableBytesSafe -Name 'PK'; $kekRaw = Get-UefiVariableBytesSafe -Name 'KEK'
    $dbRaw = Get-UefiVariableBytesSafe -Name 'db'; $dbxRaw = Get-UefiVariableBytesSafe -Name 'dbx'
    $pkParsed = if ($null -ne $pkRaw) { try { ConvertFrom-UefiEsl -Bytes $pkRaw } catch { $null } } else { $null }
    $kekParsed = if ($null -ne $kekRaw) { try { ConvertFrom-UefiEsl -Bytes $kekRaw } catch { $null } } else { $null }
    $dbParsed = if ($null -ne $dbRaw) { try { ConvertFrom-UefiEsl -Bytes $dbRaw } catch { $null } } else { $null }
    $dbxParsed = $null; $dbxParseError = $null
    if ($null -ne $dbxRaw) { try { $dbxParsed = ConvertFrom-UefiEsl -Bytes $dbxRaw } catch { $dbxParseError = $_.Exception.Message } }
    $pkFail = Get-TrustStorePkFailAudit -TrustStorePairs @(
        @{ Name = 'PK'; Raw = $pkRaw; Parsed = $pkParsed },
        @{ Name = 'KEK'; Raw = $kekRaw; Parsed = $kekParsed },
        @{ Name = 'db'; Raw = $dbRaw; Parsed = $dbParsed }
    )
    $pkCnt = if ($null -ne $pkParsed) { $pkParsed.Certs.Count } else { 0 }
    $pkNonX509 = if ($null -ne $pkParsed) { $pkParsed.NonX509Count } else { 0 }
    $pkSha = if ($pkCnt -ge 1) { $pkParsed.Certs[0].Sha256 } else { $null }
    $pinMatch = ($pkCnt -eq 1 -and $pkNonX509 -eq 0 -and (-not $pkParsed.Certs[0].IsExpired) -and $pkSha -ceq $ExpectedPkSha256.ToLowerInvariant())
    $kekC = if ($null -ne $kekParsed) { $kekParsed.Certs } else { @() }
    $dbC = if ($null -ne $dbParsed) { $dbParsed.Certs } else { @() }
    $p = $script:PinnedMs2023Cas
    return [PSCustomObject]@{
        SecureBootConfirmed = $sbConfirmed; ModeFlags = (Get-UefiModeFlagSet); Servicing = (Get-SecureBootServicingState)
        PkDerSha256 = $pkSha; CommunityPkPinMatch = $pinMatch; PkFail = $pkFail
        PkCertCount = $pkCnt; PkNonX509Count = $pkNonX509
        HasKek2023 = (Test-PinnedCertPresent -Certs $kekC -DerSha256 $p.Kek2023.Der -SpkiSha256 $p.Kek2023.Spki)
        HasWinUefi2023 = (Test-PinnedCertPresent -Certs $dbC -DerSha256 $p.WinUefi2023.Der -SpkiSha256 $p.WinUefi2023.Spki)
        HasMsUefi2023 = (Test-PinnedCertPresent -Certs $dbC -DerSha256 $p.MsUefi2023.Der -SpkiSha256 $p.MsUefi2023.Spki)
        HasOptRom2023 = (Test-PinnedCertPresent -Certs $dbC -DerSha256 $p.OptRom2023.Der -SpkiSha256 $p.OptRom2023.Spki)
        DbxPresent = ($null -ne $dbxRaw)
        DbxEntryCount = if ($null -ne $dbxParsed) { $dbxParsed.TotalEntries } else { 0 }
        DbxSvnCount = if ($null -ne $dbxParsed) { $dbxParsed.SvnEntries } else { 0 }
        DbxHashCount = if ($null -ne $dbxParsed) { $dbxParsed.ImageSha256Hashes.Count } else { 0 }
        DbxHashes = if ($null -ne $dbxParsed) { $dbxParsed.ImageSha256Hashes } else { @() }
        DbxImageSha384Hashes = if ($null -ne $dbxParsed) { $dbxParsed.ImageSha384Hashes } else { @() }
        DbxImageSha512Hashes = if ($null -ne $dbxParsed) { $dbxParsed.ImageSha512Hashes } else { @() }
        DbxCertTbsSha256Hashes = if ($null -ne $dbxParsed) { $dbxParsed.CertTbsSha256s } else { @() }
        DbxCertTbsSha384Hashes = if ($null -ne $dbxParsed) { $dbxParsed.CertTbsSha384s } else { @() }
        DbxCertTbsSha512Hashes = if ($null -ne $dbxParsed) { $dbxParsed.CertTbsSha512s } else { @() }
        DbxCertDerSha256s = if ($null -ne $dbxParsed) { [string[]]@($dbxParsed.Certs | ForEach-Object { $_.Sha256 }) } else { @() }
        DbxParseError = $dbxParseError
        UefiVarsAccessible = ($null -ne $pkRaw -and $null -ne $kekRaw -and $null -ne $dbRaw)
    }
}

function Get-PeLayoutInfo {
    param([Parameter(Mandatory)][byte[]]$PeBytes)
    [int64]$fileLen = [int64]$PeBytes.Length
    if ($fileLen -lt 0x80L -or $PeBytes[0] -ne 0x4D -or $PeBytes[1] -ne 0x5A) { throw 'Not a valid MZ/PE binary' }
    [int64]$peOff = [System.BitConverter]::ToUInt32($PeBytes, 0x3C)
    if ($peOff -lt 0x40L -or ($peOff + 24L) -gt $fileLen) { throw 'Invalid e_lfanew offset' }
    if ($PeBytes[$peOff] -ne 0x50 -or $PeBytes[$peOff + 1] -ne 0x45 -or $PeBytes[$peOff + 2] -ne 0 -or $PeBytes[$peOff + 3] -ne 0) { throw 'Missing PE signature' }
    $numSec = [int][System.BitConverter]::ToUInt16($PeBytes, [int]$peOff + 6)
    [int64]$optSz = [System.BitConverter]::ToUInt16($PeBytes, [int]$peOff + 20)
    [int64]$optOff = $peOff + 24L
    if (($optOff + $optSz) -gt $fileLen) { throw 'Truncated PE optional header' }
    $magic = [System.BitConverter]::ToUInt16($PeBytes, [int]$optOff)
    if ($magic -ne 0x010B -and $magic -ne 0x020B) { throw "Unsupported PE magic 0x$($magic.ToString('X4'))" }
    [int64]$rvaCntOff = if ($magic -eq 0x010B) { $optOff + 92L } else { $optOff + 108L }
    if (($rvaCntOff + 4L) -gt ($optOff + $optSz)) { throw 'Truncated PE NumberOfRvaAndSizes' }
    [int64]$numRva = [System.BitConverter]::ToUInt32($PeBytes, [int]$rvaCntOff)
    if ($numRva -lt 5L) { throw "PE NumberOfRvaAndSizes ($numRva) < 5" }
    [int64]$chkOff = $optOff + 64L; [int64]$secDirOff = $rvaCntOff + 36L
    if (($secDirOff + 8L) -gt ($optOff + $optSz) -or ($secDirOff + 8L) -gt $fileLen) { throw 'Truncated PE data directories' }
    [int64]$sizeOfHdrs = [System.BitConverter]::ToUInt32($PeBytes, [int]$optOff + 60)
    if ($sizeOfHdrs -lt ($secDirOff + 8L) -or $sizeOfHdrs -gt $fileLen) { throw 'Invalid PE SizeOfHeaders' }
    [int64]$secTable = $optOff + $optSz
    if (($secTable + ([int64]$numSec * 40L)) -gt $fileLen) { throw 'Truncated PE section table' }
    [int64]$certOff = [System.BitConverter]::ToUInt32($PeBytes, [int]$secDirOff)
    [int64]$certSz = [System.BitConverter]::ToUInt32($PeBytes, [int]$secDirOff + 4)
    if (($certOff -eq 0L) -ne ($certSz -eq 0L)) { throw 'Inconsistent PE certificate table header' }
    if ($certSz -gt 0L -and ($certOff -lt $sizeOfHdrs -or ($certOff + $certSz) -gt $fileLen)) { throw 'PE certificate table out of bounds' }
    $secs = New-Object System.Collections.Generic.List[object]
    for ($i = 0; $i -lt $numSec; $i++) {
        [int64]$e = $secTable + ([int64]$i * 40L)
        [int64]$rSz = [System.BitConverter]::ToUInt32($PeBytes, [int]$e + 16)
        [int64]$rPtr = [System.BitConverter]::ToUInt32($PeBytes, [int]$e + 20)
        if ($rSz -gt 0L) {
            if (($rPtr + $rSz) -gt $fileLen) { throw 'PE section OOB' }
            if ($certSz -gt 0L -and $rPtr -lt ($certOff + $certSz) -and ($rPtr + $rSz) -gt $certOff) { throw 'PE section overlaps certificate table' }
            $secs.Add([PSCustomObject]@{ Ptr = $rPtr; Sz = $rSz })
        }
    }
    return [PSCustomObject]@{
        FileLen = $fileLen; ChkOff = $chkOff; SecDirOff = $secDirOff; SizeOfHdrs = $sizeOfHdrs
        CertOff = $certOff; CertSz = $certSz; Sections = @($secs | Sort-Object Ptr)
    }
}

function Get-PeAuthenticodeHash {
    param(
        [Parameter(Mandatory)][byte[]]$PeBytes,
        [ValidateSet('SHA256', 'SHA384', 'SHA512')][string]$Algorithm = 'SHA256'
    )
    $pe = Get-PeLayoutInfo -PeBytes $PeBytes
    $h = [System.Security.Cryptography.HashAlgorithm]::Create($Algorithm)
    try {
        [void]$h.TransformBlock($PeBytes, 0, [int]$pe.ChkOff, $PeBytes, 0)
        [void]$h.TransformBlock($PeBytes, [int]($pe.ChkOff + 4L), [int]($pe.SecDirOff - ($pe.ChkOff + 4L)), $PeBytes, [int]($pe.ChkOff + 4L))
        [void]$h.TransformBlock($PeBytes, [int]($pe.SecDirOff + 8L), [int]($pe.SizeOfHdrs - ($pe.SecDirOff + 8L)), $PeBytes, [int]($pe.SecDirOff + 8L))
        [int64]$sumBytes = $pe.SizeOfHdrs
        foreach ($s in $pe.Sections) {
            [void]$h.TransformBlock($PeBytes, [int]$s.Ptr, [int]$s.Sz, $PeBytes, [int]$s.Ptr)
            $sumBytes += $s.Sz
        }
        if ($pe.CertSz -gt 0L) {
            if ($sumBytes -gt $pe.CertOff) { throw 'PE sections overlap certificate table' }
            if ($pe.CertOff -gt $sumBytes) {
                [void]$h.TransformBlock($PeBytes, [int]$sumBytes, [int]($pe.CertOff - $sumBytes), $PeBytes, [int]$sumBytes)
            }
            [int64]$afterCert = $pe.CertOff + $pe.CertSz
            if ($pe.FileLen -gt $afterCert) {
                [void]$h.TransformBlock($PeBytes, [int]$afterCert, [int]($pe.FileLen - $afterCert), $PeBytes, [int]$afterCert)
            }
        } elseif ($pe.FileLen -gt $sumBytes) {
            [void]$h.TransformBlock($PeBytes, [int]$sumBytes, [int]($pe.FileLen - $sumBytes), $PeBytes, [int]$sumBytes)
        }
        [void]$h.TransformFinalBlock([byte[]]@(), 0, 0)
        return ([System.BitConverter]::ToString($h.Hash).Replace('-', '').ToLowerInvariant())
    } finally { $h.Dispose() }
}

function Get-PeAuthenticodeSha256 {
    param([Parameter(Mandatory)][byte[]]$PeBytes)
    return (Get-PeAuthenticodeHash -PeBytes $PeBytes -Algorithm 'SHA256')
}

function Read-SpcIndirectDigest {
    param([Parameter(Mandatory)][byte[]]$ContentBytes)
    $outer = Read-DerTlv -Buf $ContentBytes -Offset 0 -Limit $ContentBytes.Length
    if ($outer.Tag -ne 0x30 -or $outer.End -ne $ContentBytes.Length) { throw 'Invalid SpcIndirectDataContent' }
    $spcData = Read-DerTlv -Buf $ContentBytes -Offset $outer.ValStart -Limit $outer.End
    $digestInfo = Read-DerTlv -Buf $ContentBytes -Offset $spcData.End -Limit $outer.End
    if ($digestInfo.Tag -ne 0x30) { throw 'Missing DigestInfo SEQUENCE' }
    $algSeq = Read-DerTlv -Buf $ContentBytes -Offset $digestInfo.ValStart -Limit $digestInfo.End
    $oidTlv = Read-DerTlv -Buf $ContentBytes -Offset $algSeq.ValStart -Limit $algSeq.End
    if ($oidTlv.Tag -ne 0x06) { throw 'Missing DigestInfo OID' }
    $oidHex = ([System.BitConverter]::ToString($ContentBytes, $oidTlv.ValStart, $oidTlv.End - $oidTlv.ValStart).Replace('-', '').ToLowerInvariant())
    $alg = switch ($oidHex) {
        '608648016503040201' { 'SHA256' }
        '608648016503040202' { 'SHA384' }
        '608648016503040203' { 'SHA512' }
        default { throw "Unsupported Authenticode digest OID: $oidHex" }
    }
    $digTlv = Read-DerTlv -Buf $ContentBytes -Offset $algSeq.End -Limit $digestInfo.End
    if ($digTlv.Tag -ne 0x04) { throw 'Missing DigestInfo OCTET STRING' }
    $digHex = ([System.BitConverter]::ToString($ContentBytes, $digTlv.ValStart, $digTlv.End - $digTlv.ValStart).Replace('-', '').ToLowerInvariant())
    return [PSCustomObject]@{ Algorithm = $alg; DigestHex = $digHex }
}

function Get-EmbeddedPkcs7BlobList {
    param([Parameter(Mandatory)][byte[]]$PeBytes)
    $pe = Get-PeLayoutInfo -PeBytes $PeBytes
    $blobs = New-Object System.Collections.Generic.List[byte[]]
    if ($pe.CertSz -lt 8L) { return , ([byte[][]]$blobs.ToArray()) }
    [int64]$pos = $pe.CertOff; [int64]$end = $pe.CertOff + $pe.CertSz
    while (($pos + 8L) -le $end) {
        [int64]$dwLen = [System.BitConverter]::ToUInt32($PeBytes, [int]$pos)
        $wType = [System.BitConverter]::ToUInt16($PeBytes, [int]$pos + 6)
        if ($dwLen -lt 8L -or ($pos + $dwLen) -gt $end) { throw 'Truncated WIN_CERTIFICATE entry' }
        if ($wType -eq 2 -and $dwLen -gt 8L) {
            $pk = New-Object byte[] ([int]($dwLen - 8L))
            [System.Buffer]::BlockCopy($PeBytes, [int]($pos + 8L), $pk, 0, $pk.Length)
            $blobs.Add($pk)
        }
        [int64]$step = ($dwLen + 7L) -band (-bnot 7L)
        if ($step -le 0L) { break }
        $pos += $step
    }
    return , ([byte[][]]$blobs.ToArray())
}

function ConvertTo-ChainCertInfo {
    param([Parameter(Mandatory)][System.Security.Cryptography.X509Certificates.X509Certificate2]$Cert)
    $raw = [byte[]]$Cert.RawData
    $tbs = Get-X509TbsDer -CertDer $raw
    return [PSCustomObject]@{
        Subject    = [string]$Cert.Subject
        Issuer     = [string]$Cert.Issuer
        Sha256     = (Get-HashHex -Bytes $raw -Algorithm 'SHA256')
        SpkiSha256 = (Get-HashHex -Bytes (Get-X509SpkiDer -CertDer $raw) -Algorithm 'SHA256')
        TbsSha256  = (Get-HashHex -Bytes $tbs -Algorithm 'SHA256')
        TbsSha384  = (Get-HashHex -Bytes $tbs -Algorithm 'SHA384')
        TbsSha512  = (Get-HashHex -Bytes $tbs -Algorithm 'SHA512')
        IsExpired  = ([System.DateTime]::UtcNow -gt $Cert.NotAfter.ToUniversalTime())
    }
}

function Test-EmbeddedSignerInfo {
    param(
        [Parameter(Mandatory)]$SignerInfo,
        [Parameter(Mandatory)]$ExtraCerts,
        [Parameter(Mandatory)][bool]$HashMatched,
        [Parameter(Mandatory)][string]$WinVerifyStatus
    )
    $sigOk = $false
    if ($HashMatched) { try { $SignerInfo.CheckSignature($true); $sigOk = $true } catch { $null = $_.Exception.Message } }
    $chainCerts = New-Object System.Collections.Generic.List[object]
    $chainValid = $false
    if ($null -ne $SignerInfo.Certificate) {
        $ch = [System.Security.Cryptography.X509Certificates.X509Chain]::new()
        try {
            $ch.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::NoCheck
            [void]$ch.ChainPolicy.ExtraStore.AddRange($ExtraCerts)
            $built = $ch.Build($SignerInfo.Certificate)
            foreach ($el in $ch.ChainElements) { $chainCerts.Add((ConvertTo-ChainCertInfo -Cert $el.Certificate)) }
            if ($built) { $chainValid = $true }
            else {
                $hardErrs = @($ch.ChainStatus | Where-Object { $_.Status -ne [System.Security.Cryptography.X509Certificates.X509ChainStatusFlags]::NotTimeValid -and $_.Status -ne [System.Security.Cryptography.X509Certificates.X509ChainStatusFlags]::NotTimeNested })
                $chainValid = ($hardErrs.Count -eq 0 -and $WinVerifyStatus -eq 'Valid')
            }
        } finally { $ch.Reset() }
    }
    $cArr = [object[]]$chainCerts.ToArray()
    $p2023 = $script:PinnedMs2023Cas.WinUefi2023
    $has2023 = (Test-PinnedCertPresent -Certs $cArr -DerSha256 $p2023.Der -SpkiSha256 $p2023.Spki)
    $status = if (-not $HashMatched -or -not $sigOk) { 'HashMismatch' } elseif (-not $chainValid) { 'NotTrusted' } elseif ($WinVerifyStatus -ne 'Valid') { $WinVerifyStatus } else { 'Valid' }
    return [PSCustomObject]@{
        Status = $status; SignerSubject = if ($null -ne $SignerInfo.Certificate) { [string]$SignerInfo.Certificate.Subject } else { '' }
        SignerIssuer = if ($null -ne $SignerInfo.Certificate) { [string]$SignerInfo.Certificate.Issuer } else { '' }
        SignedBy2023Ca = ($status -eq 'Valid' -and $has2023); ChainCerts = $cArr
        ChainSubjects = [string[]]@($cArr | ForEach-Object { $_.Subject })
    }
}

function Expand-SignedCmsList {
    param([Parameter(Mandatory)][byte[]]$Pkcs7Der)
    Add-Type -AssemblyName System.Security -ErrorAction Stop
    $out = New-Object System.Collections.Generic.List[object]
    $cms = New-Object System.Security.Cryptography.Pkcs.SignedCms
    $cms.Decode($Pkcs7Der)
    $out.Add($cms)
    foreach ($si in $cms.SignerInfos) {
        foreach ($ua in $si.UnsignedAttributes) {
            if ($ua.Oid.Value -ne '1.3.6.1.4.1.311.2.4.1') { continue }
            foreach ($val in $ua.Values) {
                $nested = New-Object System.Security.Cryptography.Pkcs.SignedCms
                $nested.Decode($val.RawData)
                $out.Add($nested)
            }
        }
    }
    return [object[]]$out.ToArray()
}

function Get-BootmgfwChainSummary {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [AllowEmptyCollection()][byte[]]$PeBytes = @(),
        $AuthHashes = $null
    )
    $winSig = Get-AuthenticodeSignature -LiteralPath $FilePath -ErrorAction Stop
    $winSt = [string]$winSig.Status
    $bytes = if ($PeBytes.Length -gt 0) { $PeBytes } else { [System.IO.File]::ReadAllBytes($FilePath) }
    $hashes = if ($null -ne $AuthHashes) { $AuthHashes } else {
        [PSCustomObject]@{ SHA256 = (Get-PeAuthenticodeHash -PeBytes $bytes -Algorithm 'SHA256'); SHA384 = (Get-PeAuthenticodeHash -PeBytes $bytes -Algorithm 'SHA384'); SHA512 = (Get-PeAuthenticodeHash -PeBytes $bytes -Algorithm 'SHA512') }
    }
    $blobs = Get-EmbeddedPkcs7BlobList -PeBytes $bytes
    if ($blobs.Length -eq 0) {
        return [PSCustomObject]@{ Status = 'NotSigned'; SignerSubject = ''; SignerIssuer = ''; SignedBy2023Ca = $false; ChainSubjects = @(); ChainCerts = @() }
    }
    $allCerts = New-Object System.Collections.Generic.List[object]; $results = New-Object System.Collections.Generic.List[object]
    foreach ($blob in $blobs) {
        foreach ($cms in (Expand-SignedCmsList -Pkcs7Der $blob)) {
            $hashOk = $false
            if ($cms.ContentInfo.ContentType.Value -eq '1.3.6.1.4.1.311.2.1.4') {
                $dig = Read-SpcIndirectDigest -ContentBytes $cms.ContentInfo.Content
                $expected = Get-PropOrDefault -Obj $hashes -Name $dig.Algorithm -Default $null
                $hashOk = ($null -ne $expected -and $dig.DigestHex -ceq $expected)
            }
            foreach ($si in $cms.SignerInfos) {
                $r = Test-EmbeddedSignerInfo -SignerInfo $si -ExtraCerts $cms.Certificates -HashMatched $hashOk -WinVerifyStatus $winSt
                $results.Add($r)
                foreach ($cc in $r.ChainCerts) { $allCerts.Add($cc) }
            }
        }
    }
    $anyHashBad = (@($results | Where-Object { $_.Status -eq 'HashMismatch' }).Count -gt 0)
    $best = $results | Where-Object { $_.SignedBy2023Ca } | Select-Object -First 1
    if ($null -eq $best) { $best = $results | Where-Object { $_.Status -eq 'Valid' } | Select-Object -First 1 }
    if ($null -eq $best) { $best = $results | Select-Object -First 1 }
    $finalSt = if ($anyHashBad) { 'HashMismatch' } elseif ($null -ne $best) { $best.Status } else { 'NotSigned' }
    return [PSCustomObject]@{
        Status = $finalSt; SignerSubject = if ($null -ne $best) { $best.SignerSubject } else { '' }
        SignerIssuer = if ($null -ne $best) { $best.SignerIssuer } else { '' }
        SignedBy2023Ca = ($finalSt -eq 'Valid' -and $null -ne $best -and $best.SignedBy2023Ca)
        ChainSubjects = if ($null -ne $best) { $best.ChainSubjects } else { @() }
        ChainCerts = [object[]]$allCerts.ToArray()
    }
}

function Test-NoReparseAncestor {
    param([Parameter(Mandatory)][string]$TargetPath)
    $isVol = ($TargetPath -match '\A\\\\\?\\Volume\{[0-9a-fA-F-]{36}\}\\')
    $cur = if ($isVol) { $TargetPath.TrimEnd('\', '/') } else { [System.IO.Path]::GetFullPath($TargetPath).TrimEnd('\', '/') }
    while (-not [string]::IsNullOrWhiteSpace($cur)) {
        if ($cur -match '\A(?:[A-Za-z]:|\\\\\?\\Volume\{[0-9a-fA-F-]{36}\})\z') { break }
        if ([System.IO.File]::Exists($cur) -or [System.IO.Directory]::Exists($cur)) {
            $attr = [System.IO.File]::GetAttributes($cur)
            if (($attr -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { return $false }
        }
        $parent = [System.IO.Path]::GetDirectoryName($cur)
        if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $cur) { break }
        $cur = $parent.TrimEnd('\', '/')
    }
    return $true
}

function Test-SafeBootmgfwPath {
    param([Parameter(Mandatory)][string]$CandidatePath, [switch]$AllowVolumeGuid)
    if ([string]::IsNullOrWhiteSpace($CandidatePath) -or $CandidatePath -match '[\x00-\x1F*]') { return $false }
    $isVol = ($CandidatePath -match '\A\\\\\?\\Volume\{[0-9a-fA-F-]{36}\}\\')
    if ($isVol) {
        if (-not $AllowVolumeGuid) { return $false }
        $rest = $CandidatePath.Substring($CandidatePath.IndexOf('}\') + 2)
    } else {
        if ($CandidatePath -match '\A(?:\\\\|//)' -or $CandidatePath.Contains('?')) { return $false }
        $rest = $CandidatePath -replace '\A[A-Za-z]:', ''
    }
    if ($rest.Contains(':') -or $rest.Contains('?')) { return $false }
    foreach ($seg in ($rest -split '[\\/]+')) {
        if ([string]::IsNullOrWhiteSpace($seg)) { continue }
        $stem = ($seg.TrimEnd(' ', '.') -split '\.')[0].ToUpperInvariant()
        if ($script:WinReservedDevices -contains $stem) { return $false }
    }
    return (Test-NoReparseAncestor -TargetPath $CandidatePath)
}

function Resolve-EspBootmgfwPath {
    param([string]$OverridePath = '')
    if (-not [string]::IsNullOrWhiteSpace($OverridePath)) { return $OverridePath }
    if (-not (Get-Command Get-Partition -ErrorAction SilentlyContinue)) { return $null }
    try {
        $osDisk = $null
        try {
            $dl = $(if ($env:SystemDrive) { $env:SystemDrive.Trim() } else { 'C:' }).Substring(0, 1)
            $osPart = Get-Partition -DriveLetter $dl -ErrorAction Stop | Select-Object -First 1
            if ($null -ne $osPart) { $osDisk = $osPart.DiskNumber }
        } catch { $null = $_.Exception.Message }
        $esps = @(Get-Partition -ErrorAction Stop | Where-Object { $_.GptType -ieq '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}' })
        if ($esps.Count -eq 0) { return $null }
        $ordered = @(
            $esps | Sort-Object @{ Expression = { if ($null -ne $osDisk -and $_.DiskNumber -eq $osDisk) { 0 } else { 1 } } }, DiskNumber, PartitionNumber
        )
        foreach ($esp in $ordered) {
            foreach ($ap in @($esp.AccessPaths)) {
                if ([string]::IsNullOrWhiteSpace($ap)) { continue }
                $cand = Join-Path $ap 'EFI\Microsoft\Boot\bootmgfw.efi'
                if ([System.IO.File]::Exists($cand)) { return $cand }
            }
        }
    } catch { $null = $_.Exception.Message }
    return $null
}

function Test-BootmgfwDbxRevocation {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$ImageDigests,
        [AllowEmptyCollection()][object[]]$ChainCerts = @(),
        [AllowEmptyCollection()][string[]]$DbxImageHashes = @(),
        [AllowEmptyCollection()][string[]]$DbxCertTbsHashes = @(),
        [AllowEmptyCollection()][string[]]$DbxCertDerSha256s = @()
    )
    $imgSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($h in @($DbxImageHashes)) { if (-not [string]::IsNullOrWhiteSpace($h)) { [void]$imgSet.Add($h) } }
    foreach ($d in @($ImageDigests)) { if (-not [string]::IsNullOrWhiteSpace($d) -and $imgSet.Contains($d)) { return $true } }
    $tbsSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($h in @($DbxCertTbsHashes)) { if (-not [string]::IsNullOrWhiteSpace($h)) { [void]$tbsSet.Add($h) } }
    $derSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($h in @($DbxCertDerSha256s)) { if (-not [string]::IsNullOrWhiteSpace($h)) { [void]$derSet.Add($h) } }
    foreach ($c in @($ChainCerts)) {
        if ($null -eq $c) { continue }
        $der = Get-PropOrDefault -Obj $c -Name 'Sha256' -Default $null
        if ($der -and $derSet.Contains($der)) { return $true }
        foreach ($k in @('TbsSha256', 'TbsSha384', 'TbsSha512')) {
            $th = Get-PropOrDefault -Obj $c -Name $k -Default $null
            if ($th -and $tbsSet.Contains($th)) { return $true }
        }
    }
    return $false
}

function Get-BootmgfwErrorResult {
    param([bool]$Found, [bool]$AccessDenied, $Path, [Parameter(Mandatory)][string]$Status, $FileSha256 = $null)
    return [PSCustomObject]@{
        Found = $Found; AccessDenied = $AccessDenied; Path = $Path; FileSha256 = $FileSha256; AuthenticodeSha256 = $null
        SignatureStatus = $Status; SignerSubject = ''; SignerIssuer = ''
        SignedBy2023Ca = $false; RevokedInDbx = $false; Ok = $false
    }
}

function Test-EspBootmgfwTrust {
    param(
        [string]$BootmgfwPath = '',
        [AllowEmptyCollection()][string[]]$DbxHashes = @(),
        [AllowEmptyCollection()][string[]]$DbxCertTbsHashes = @(),
        [AllowEmptyCollection()][string[]]$DbxCertDerSha256s = @()
    )
    $isOverride = -not [string]::IsNullOrWhiteSpace($BootmgfwPath)
    $resolved = Resolve-EspBootmgfwPath -OverridePath $BootmgfwPath
    if ([string]::IsNullOrWhiteSpace($resolved)) { return (Get-BootmgfwErrorResult -Found $false -AccessDenied $false -Path $resolved -Status 'NotFound') }
    if (-not (Test-SafeBootmgfwPath -CandidatePath $resolved -AllowVolumeGuid:(-not $isOverride))) {
        return (Get-BootmgfwErrorResult -Found $false -AccessDenied $false -Path $resolved -Status 'UnsafePath')
    }
    if (-not [System.IO.File]::Exists($resolved)) { return (Get-BootmgfwErrorResult -Found $false -AccessDenied $false -Path $resolved -Status 'NotFound') }
    try {
        $fi = [System.IO.FileInfo]::new($resolved)
        if ($fi.Length -gt $script:MaxBootmgfwBytes) { return (Get-BootmgfwErrorResult -Found $true -AccessDenied $false -Path $resolved -Status 'FileTooLarge') }
        $raw = [System.IO.File]::ReadAllBytes($resolved)
    } catch { $null = $_.Exception.Message; return (Get-BootmgfwErrorResult -Found $true -AccessDenied $true -Path $resolved -Status 'AccessDenied') }
    if ($raw.Length -eq 0) {
        return (Get-BootmgfwErrorResult -Found $true -AccessDenied $false -Path $resolved -Status 'EmptyFile' -FileSha256 (Get-Sha256Hex -Bytes $raw))
    }
    $fileSha = try { Get-Sha256Hex -Bytes $raw } catch { $null }
    $file384 = try { Get-HashHex -Bytes $raw -Algorithm 'SHA384' } catch { $null }
    $file512 = try { Get-HashHex -Bytes $raw -Algorithm 'SHA512' } catch { $null }
    $authSha = try { Get-PeAuthenticodeSha256 -PeBytes $raw } catch { $null }
    $auth384 = try { Get-PeAuthenticodeHash -PeBytes $raw -Algorithm 'SHA384' } catch { $null }
    $auth512 = try { Get-PeAuthenticodeHash -PeBytes $raw -Algorithm 'SHA512' } catch { $null }
    $authSet = [PSCustomObject]@{ SHA256 = $authSha; SHA384 = $auth384; SHA512 = $auth512 }
    $sigInfo = try { Get-BootmgfwChainSummary -FilePath $resolved -PeBytes $raw -AuthHashes $authSet } catch {
        [PSCustomObject]@{ Status = 'Error'; SignerSubject = ''; SignerIssuer = ''; SignedBy2023Ca = $false; ChainSubjects = @(); ChainCerts = @() }
    }
    $chainCerts = @(Get-PropOrDefault -Obj $sigInfo -Name 'ChainCerts' -Default @())
    $imgDigests = @($fileSha, $file384, $file512, $authSha, $auth384, $auth512) | Where-Object { $null -ne $_ }
    $revoked = Test-BootmgfwDbxRevocation -ImageDigests $imgDigests -ChainCerts $chainCerts -DbxImageHashes $DbxHashes -DbxCertTbsHashes $DbxCertTbsHashes -DbxCertDerSha256s $DbxCertDerSha256s
    $finalStatus = if ($null -eq $authSha) { 'InvalidPe' } else { [string]$sigInfo.Status }
    $ok = (-not $revoked) -and ($null -ne $authSha) -and ($finalStatus -eq 'Valid') -and [bool]$sigInfo.SignedBy2023Ca
    return [PSCustomObject]@{
        Found = $true; AccessDenied = $false; Path = $resolved; FileSha256 = $fileSha; AuthenticodeSha256 = $authSha
        SignatureStatus = $finalStatus; SignerSubject = $sigInfo.SignerSubject; SignerIssuer = $sigInfo.SignerIssuer
        SignedBy2023Ca = ($null -ne $authSha -and [bool]$sigInfo.SignedBy2023Ca); RevokedInDbx = [bool]$revoked; Ok = [bool]$ok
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

function Add-PostFlashSecureBootFinding {
    param(
        [Parameter(Mandatory)]$Sb,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Failures,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Warnings
    )
    $sbConf = Get-PropOrDefault -Obj $Sb -Name 'SecureBootConfirmed' -Default $null
    $setupMode = Get-PropOrDefault -Obj $Sb.ModeFlags -Name 'SetupMode' -Default $null
    $auditMode = Get-PropOrDefault -Obj $Sb.ModeFlags -Name 'AuditMode' -Default $null
    $svcSbEn = Get-PropOrDefault -Obj $Sb.Servicing -Name 'UefiSecureBootEnabled' -Default $null
    if ($sbConf -ne $true) { $Failures.Add("Secure Boot is not enabled/confirmed (SecureBootConfirmed=$sbConf).") }
    if ($svcSbEn -eq $false) { $Failures.Add('Registry UEFISecureBootEnabled is False (Secure Boot disabled).') }
    if ($setupMode -eq 1) { $Failures.Add('UEFI SetupMode=1 (Secure Boot keys not enforced).') }
    if ($auditMode -eq 1) { $Failures.Add('UEFI AuditMode=1 (Secure Boot is in audit-only mode, not enforcing).') }
    if ($Sb.PkFail.Clean -eq $false) { $Failures.Add("PKfail detected in live trust stores: $($Sb.PkFail.Hits -join ', ')") }
    if ($Sb.UefiVarsAccessible) {
        $pkCnt = Get-PropOrDefault -Obj $Sb -Name 'PkCertCount' -Default 1
        $pkNonX = Get-PropOrDefault -Obj $Sb -Name 'PkNonX509Count' -Default 0
        if ($pkCnt -ne 1 -or $pkNonX -gt 0) { $Failures.Add("Live PK ESL must contain exactly 1 X.509 cert and 0 non-X509 hashes (Certs=$pkCnt, NonX509=$pkNonX).") }
        if (-not $Sb.CommunityPkPinMatch) { $Failures.Add("Live PK DER SHA-256 ($($Sb.PkDerSha256)) does not match pinned Community PK.") }
        if (-not $Sb.HasKek2023 -or -not $Sb.HasWinUefi2023 -or -not $Sb.HasMsUefi2023 -or -not $Sb.HasOptRom2023) {
            $Failures.Add('Missing required pinned non-expired Microsoft 2023 Secure Boot CA certificate(s) in KEK/db.')
        }
        $dbxErr = Get-PropOrDefault -Obj $Sb -Name 'DbxParseError' -Default $null
        $dbxEntries = Get-PropOrDefault -Obj $Sb -Name 'DbxEntryCount' -Default $Sb.DbxHashCount
        $dbxPresent = Get-PropOrDefault -Obj $Sb -Name 'DbxPresent' -Default ($dbxEntries -gt 0)
        if ($dbxErr) { $Failures.Add("Live dbx failed strict UEFI ESL parsing (fail-closed): $dbxErr") }
        elseif (-not $dbxPresent -or $dbxEntries -lt 1) { $Failures.Add("Live dbx is missing, unreadable, or empty (Present=$dbxPresent, Entries=$dbxEntries).") }
    } else {
        $Failures.Add('Live UEFI variables PK/KEK/db unavailable (fail-closed; run elevated under UEFI boot).')
    }
    if ($Sb.Servicing.UefiCa2023Status -ne 'Updated') {
        $Warnings.Add("UEFICA2023Status is '$($Sb.Servicing.UefiCa2023Status)' (expected 'Updated').")
    }
}

function Add-PostFlashFinding {
    param(
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Failures,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Warnings
    )
    $boot = $State.Boot; $tpm = $State.Tpm; $ucode = $State.Ucode
    Add-PostFlashSecureBootFinding -Sb $State.Sb -Failures $Failures -Warnings $Warnings
    $bootDenied = Get-PropOrDefault -Obj $boot -Name 'AccessDenied' -Default $false
    $bootOk = Get-PropOrDefault -Obj $boot -Name 'Ok' -Default ($boot.SignatureStatus -eq 'Valid' -and $boot.SignedBy2023Ca -and (-not $boot.RevokedInDbx))
    if ($boot.RevokedInDbx) {
        $Failures.Add("ESP bootmgfw.efi is REVOKED in live dbx! (AuthSHA256=$($boot.AuthenticodeSha256))")
    } elseif (-not $boot.Found -or $bootDenied) {
        $Failures.Add("ESP bootmgfw.efi not readable ($($boot.SignatureStatus); run elevated on UEFI GPT system).")
    } elseif ($boot.SignatureStatus -ne 'Valid') {
        $Failures.Add("ESP bootmgfw.efi signature is not Valid (Status=$($boot.SignatureStatus)).")
    } elseif (-not $boot.SignedBy2023Ca -or -not $bootOk) {
        $Failures.Add("ESP bootmgfw.efi failed Windows UEFI CA 2023 trust check (Status=$($boot.SignatureStatus), Signed2023=$($boot.SignedBy2023Ca), Issuer=$($boot.SignerIssuer)).")
    }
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
    $dbxImg = @($sb.DbxHashes) + @(Get-PropOrDefault -Obj $sb -Name 'DbxImageSha384Hashes' -Default @()) + @(Get-PropOrDefault -Obj $sb -Name 'DbxImageSha512Hashes' -Default @())
    $dbxTbs = @(Get-PropOrDefault -Obj $sb -Name 'DbxCertTbsSha256Hashes' -Default @()) + @(Get-PropOrDefault -Obj $sb -Name 'DbxCertTbsSha384Hashes' -Default @()) + @(Get-PropOrDefault -Obj $sb -Name 'DbxCertTbsSha512Hashes' -Default @())
    $dbxDer = @(Get-PropOrDefault -Obj $sb -Name 'DbxCertDerSha256s' -Default @())
    $boot = Test-EspBootmgfwTrust -BootmgfwPath $BootmgfwPath -DbxHashes $dbxImg -DbxCertTbsHashes $dbxTbs -DbxCertDerSha256s $dbxDer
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
    $lines.Add("2023 CA Svc : Status=$($Report.SecureBoot.Servicing.UefiCa2023Status) Capable=$($Report.SecureBoot.Servicing.WindowsUefiCa2023Capable) SetupMode=$($Report.SecureBoot.ModeFlags.SetupMode) Audit=$($Report.SecureBoot.ModeFlags.AuditMode) Deployed=$($Report.SecureBoot.ModeFlags.DeployedMode)")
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
