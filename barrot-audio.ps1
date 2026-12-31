#Requires -Version 5.1
#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Check a BARROT Bluetooth driver and optionally configure SBC/AAC/aptX Classic.
.DESCRIPTION
    Read-only by default. -Apply requires at least one codec setting.
    Checks known x64 machine-code signatures, call targets and an embedded patch.
    This is a conservative static check, not a guarantee of hardware compatibility.
    No downloads, driver replacement, or firmware writes are performed.
.EXAMPLE
    .\barrot-audio.ps1 -Check
.EXAMPLE
    .\barrot-audio.ps1 -Apply -SBC 76 -AAC 885 -AptX 885
.EXAMPLE
    .\barrot-audio.ps1 -Apply -SBC 76
.NOTES
    With no existing AMTU registry value, both AAC and AptX must be specified
    to change AMTU. A backup of exactly the changed values is created first.
    Restore it with: reg.exe import "FULL_PATH_TO_BACKUP.reg"
#>
[CmdletBinding()]
param(
    [switch]$Check,
    [switch]$Apply,
    [ValidateRange(2,76)][int]$SBC,
    [ValidateRange(400,885)][int]$AAC,
    [ValidateRange(400,885)][int]$AptX
)

$ErrorActionPreference = 'Stop'
$setSbc = $PSBoundParameters.ContainsKey('SBC')
$setAac = $PSBoundParameters.ContainsKey('AAC')
$setAptX = $PSBoundParameters.ContainsKey('AptX')
if ($Check -and $Apply) { throw 'Escolha -Check ou -Apply.' }
if (!$Apply -and ($setSbc -or $setAac -or $setAptX)) {
    throw 'Use -Apply para solicitar alteracoes.'
}
if ($Apply -and !$setSbc -and !$setAac -and !$setAptX) {
    throw 'Informe pelo menos um codec: -SBC, -AAC ou -AptX.'
}
if ($setSbc -and $SBC -eq 30) {
    throw 'MBP 30 e tratado como valor especial pelo driver analisado.'
}

# Find a filter attached to a currently present USB Bluetooth device.
$found = @(
    foreach ($device in Get-PnpDevice -Class Bluetooth -PresentOnly) {
        if ($device.InstanceId -notlike 'USB\*') { continue }
        $filters = (Get-PnpDeviceProperty -InstanceId $device.InstanceId `
            -KeyName 'DEVPKEY_Device_LowerFilters' -ErrorAction SilentlyContinue).Data
        foreach ($driver in $filters) {
            if ($driver -match '^brbtusb') {
                [PSCustomObject]@{ Device=$device.FriendlyName; ID=$device.InstanceId; Driver=$driver }
            }
        }
    }
)
if ($found.Count -ne 1) {
    throw 'Nenhum adaptador BARROT identificado ou mais de um encontrado.'
}
$driver = $found[0].Driver
$root = "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\$driver"
$service = "Registry::$root"
$image = (Get-ItemProperty -LiteralPath $service -Name ImagePath).ImagePath
$path = [Environment]::ExpandEnvironmentVariables($image).Trim('"')
if ($path.StartsWith('\??\')) { $path = $path.Substring(4) }
if ($path -match '^\\SystemRoot\\') {
    $path = Join-Path $env:SystemRoot ($path.Substring(12))
} elseif ($path -match '^System32\\') {
    $path = Join-Path $env:SystemRoot $path
}
Write-Host "Adaptador: $($found[0].Device)"
Write-Host "Driver: $driver"
Write-Host "Arquivo: $path"

# Parse the PE image and extract the executable .text section.
$bytes = [IO.File]::ReadAllBytes($path)
if ($bytes.Length -lt 64 -or [BitConverter]::ToUInt16($bytes,0) -ne 0x5A4D) {
    throw 'Arquivo PE invalido.'
}
$pe = [BitConverter]::ToInt32($bytes,60)
if ($pe -lt 0 -or $pe -gt ($bytes.Length - 24)) { throw 'Cabecalho PE invalido.' }
if ([BitConverter]::ToUInt32($bytes,$pe) -ne 0x4550 -or
    [BitConverter]::ToUInt16($bytes,$pe+4) -ne 0x8664) {
    throw 'Formato ou arquitetura do driver nao reconhecidos (requer x64).'
}
$sections = [BitConverter]::ToUInt16($bytes,$pe+6)
$table = $pe + 24 + [BitConverter]::ToUInt16($bytes,$pe+20)
if ($table + 40*$sections -gt $bytes.Length) { throw 'Tabela PE invalida.' }
$code = $null
for ($i=0; $i -lt $sections; $i++) {
    $header = $table + 40*$i
    $name = [Text.Encoding]::ASCII.GetString($bytes,$header,8).TrimEnd([char]0)
    if ($name -eq '.text') {
        $size = [BitConverter]::ToInt32($bytes,$header+16)
        $start = [BitConverter]::ToInt32($bytes,$header+20)
        if ($size -le 0 -or $start -lt 0 -or
            [long]$start + $size -gt $bytes.Length) { throw 'Secao .text invalida.' }
        $code = [byte[]]::new($size)
        [Array]::Copy($bytes,$start,$code,0,$size)
        break
    }
}
if (!$code) { throw 'Secao de codigo nao encontrada.' }

# Fingerprints of complete known routines; only reference displacement bytes
# are normalized. The patch is checked without any normalization.
function Find-Block {
    param(
        [byte[]]$Data,[string]$Name,[string]$Prefix,[int]$Length,
        [string]$Expected,[int[]]$Mask=@()
    )
    $hex = [BitConverter]::ToString($Data).Replace('-','')
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $hits = @(
            foreach ($match in [regex]::Matches($hex,$Prefix)) {
                if ($match.Index % 2 -ne 0) { continue }
                $position = [int]($match.Index/2)
                if ($position+$Length -gt $Data.Length) { continue }
                $chunk = [byte[]]::new($Length)
                [Array]::Copy($Data,$position,$chunk,0,$Length)
                foreach ($offset in $Mask) { [Array]::Clear($chunk,$offset,4) }
                $hash = [BitConverter]::ToString($sha.ComputeHash($chunk)).Replace('-','')
                if ($hash -eq $Expected) { $position }
            }
        )
    } finally { $sha.Dispose() }
    if ($hits.Count -ne 1) { throw "Rotina $Name nao reconhecida. Nenhuma alteracao realizada." }
    Write-Host "$Name : assinatura reconhecida" -ForegroundColor Green
    return [int]$hits[0]
}
$amtu = Find-Block -Data $code -Name 'AMTU' -Prefix '4C8BDC49895B104989731849897B2055' `
    -Length 531 -Expected '974A0D2715F6A75FAA444557FDA9B4F3DBC075AF44F39E3EB83CA321EFA85CC5' `
    -Mask @(30,45,60,85,107,132,143,189,195,224,235,241,256,267,290,307,355,361,390,401,407,486,502)
$mbp = Find-Block -Data $code -Name 'MBP' -Prefix '4C8BDC49895B104989731849897B2055' `
    -Length 504 -Expected 'DA905A086005CD7668D4EB165174D639D21000C85D19D32F2ABA28873784AB80' `
    -Mask @(29,85,113,122,133,181,187,217,228,234,249,260,283,300,348,354,384,395,401,459,475)
$hci = Find-Block -Data $code -Name 'Comando HCI' -Prefix '48895C24105556574154415541564157' `
    -Length 1199 -Expected '004EA82C8499DE2F5D72219374BE10B1C0410471C977A98876B63A995E0EB0F0' `
    -Mask @(31,52,83,94,111,118,135,141,207,237,254,289,306,374,381,387,472,483,489,500,511,517,535,548,580,596,607,646,706,721,745,770,781,816,840,887,1025,1045,1056,1062,1093,1107,1125,1132,1138,1168)
$patch = Find-Block -Data $bytes -Name 'Patch de firmware' -Prefix 'B5D9002050494348021A050885F55283' `
    -Length 15232 -Expected '46432CA48101BFCE92A45128C49B4AE6727022B56F187AE3C8B097EF7DB55E37'

function Get-RelativeTarget($base,$offset) {
    return ($base + $offset + 4 + [BitConverter]::ToInt32($code,$base+$offset))
}
if ((Get-RelativeTarget $amtu 486) -ne $hci -or (Get-RelativeTarget $mbp 459) -ne $hci) {
    throw 'Destinos HCI nao reconhecidos.'
}
$stringOffset = Get-RelativeTarget $amtu 45
if ($stringOffset -lt 0 -or $stringOffset+8 -gt $code.Length -or
    [Text.Encoding]::Unicode.GetString($code,$stringOffset,8) -ne 'AMTU') {
    throw 'Referencia AMTU nao reconhecida.'
}
$hex = [BitConverter]::ToString($code).Replace('-','')
$initialized = $false
foreach ($match in [regex]::Matches($hex,'488BCFE8[0-9A-F]{8}488BCFE8[0-9A-F]{8}')) {
    if ($match.Index % 2 -ne 0) { continue }
    $offset = [int]($match.Index/2)
    if ((Get-RelativeTarget $offset 4) -eq $mbp -and (Get-RelativeTarget $offset 12) -eq $amtu) {
        $initialized = $true
        break
    }
}
if (!$initialized) { throw 'Inicializacao dos parametros nao reconhecida.' }
Write-Host 'Verificacao estatica aprovada!' -ForegroundColor Green

# Stop here unless write mode is explicitly requested.
if (!$Apply) {
    Write-Host 'Modo de verificacao. Nenhuma configuracao foi alterada.'
    return
}

# Reconfirm the installed file and filter just before writing.
$sha = [Security.Cryptography.SHA256]::Create()
try { $referenceHash = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','') }
finally { $sha.Dispose() }
$device = Get-PnpDevice -InstanceId $found[0].ID -PresentOnly
$filters = (Get-PnpDeviceProperty -InstanceId $device.InstanceId `
    -KeyName 'DEVPKEY_Device_LowerFilters').Data
$currentImage = (Get-ItemProperty -LiteralPath $service -Name ImagePath).ImagePath
if ($filters -notcontains $driver -or $currentImage -ne $image -or
    (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $referenceHash) {
    throw 'O driver mudou durante a verificacao. Execute novamente.'
}

# Prepare exactly the requested changes.
$regKey = "$root\Parameters"
$key = "Registry::$regKey"
$old = if (Test-Path $key) { Get-Item -LiteralPath $key }
$changes = [ordered]@{}
if ($setSbc) { $changes['MBP'] = $SBC }
if ($setAac -or $setAptX) {
    if (!$setAac -or !$setAptX) {
        if (!$old -or ($old.GetValueNames() -notcontains 'AMTU')) {
            throw 'Sem AMTU configurado: informe -AAC e -AptX juntos na primeira alteracao.'
        }
        if ($old.GetValueKind('AMTU') -ne 'DWord') { throw 'AMTU possui tipo inesperado.' }
        $current = [BitConverter]::ToUInt32(
            [BitConverter]::GetBytes([int]($old.GetValue('AMTU'))),0)
        if (!$setAac) { $AAC = [int]($current -band 65535) }
        if (!$setAptX) { $AptX = [int](($current -shr 16) -band 65535) }
    }
    if ($AAC -lt 400 -or $AAC -gt 885 -or $AptX -lt 400 -or $AptX -gt 885) {
        throw 'O AMTU atual tem um campo fora do intervalo. Informe -AAC e -AptX juntos.'
    }
    $changes['AMTU'] = [int]($AAC + ($AptX * 65536))
}

# Back up only the affected values, including deletion markers for absent values.
$backup = "$env:USERPROFILE\BARROT-$driver-$(Get-Date -Format yyyyMMdd-HHmmss-fff).reg"
$lines = @('Windows Registry Editor Version 5.00','',"[$regKey]")
foreach ($name in $changes.Keys) {
    if ($old -and ($old.GetValueNames() -contains $name)) {
        if ($old.GetValueKind($name) -ne 'DWord') { throw "Tipo inesperado: $name" }
        $lines += ('"{0}"=dword:{1:x8}' -f $name,$old.GetValue($name))
    } else {
        $lines += ('"{0}"=-' -f $name)
    }
}
$lines += ''
Set-Content -LiteralPath $backup -Value $lines -Encoding Unicode
Write-Host "Backup: $backup"
Write-Host "Chave: $regKey"
if ($setSbc) { Write-Host "SBC MBP: $SBC" }
if ($setAac -or $setAptX) { Write-Host "AAC MTU: $AAC | aptX MTU: $AptX" }

try {
    if (!(Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
    foreach ($name in $changes.Keys) {
        New-ItemProperty -Path $key -Name $name -Value ($changes[$name]) `
            -PropertyType DWord -Force | Out-Null
    }
    $written = Get-Item -LiteralPath $key
    foreach ($name in $changes.Keys) {
        if ($written.GetValueKind($name) -ne 'DWord' -or
            $written.GetValue($name) -ne $changes[$name]) {
            throw "Falha na verificacao do valor $name."
        }
    }
} catch {
    reg.exe import $backup
    if ($LASTEXITCODE -ne 0) { throw "Falha na restauracao. Use o backup: $backup" }
    throw 'Falha ao aplicar. Valores anteriores restaurados.'
}
Write-Host 'Configuracoes aplicadas! Retire e reconecte o adaptador USB.' -ForegroundColor Green
Get-ItemProperty -Path $key | Select-Object MBP,AMTU
