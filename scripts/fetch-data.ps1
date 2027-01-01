# Сваля големите архиви с данни (не са в git) от GitHub Releases — Windows версия на
# scripts/fetch-data.sh. Списъкът е в data/manifest.json.
#
# Употреба (от корена на репото, PowerShell):
#   .\scripts\fetch-data.ps1
#   .\scripts\fetch-data.ps1 -Force
#   .\scripts\fetch-data.ps1 -To C:\out\data
#   .\scripts\fetch-data.ps1 -Only besedi_sqlite.zip

param(
    [switch]$Force,
    [string]$To,
    [string[]]$Only
)

$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Manifest = Join-Path $Root "data\manifest.json"
$Cache = Join-Path $Root ".data-cache"

if (-not (Test-Path $Manifest)) { throw "Няма $Manifest" }
New-Item -ItemType Directory -Force -Path $Cache | Out-Null

# Напредъкът на Invoke-WebRequest е много бавен за големи файлове
$ProgressPreference = "SilentlyContinue"

$m = Get-Content -Raw -Encoding UTF8 $Manifest | ConvertFrom-Json

foreach ($f in $m.files) {
    if ($Only -and ($Only -notcontains $f.name)) { continue }

    $file = Join-Path $Cache $f.name
    $need = $true
    if (-not $Force -and (Test-Path $file)) {
        $have = (Get-FileHash -Algorithm SHA256 -Path $file).Hash.ToLower()
        if ($have -eq $f.sha256.ToLower()) { $need = $false }
        else { Write-Host "! $($f.name): различава се от manifest — свалям наново" }
    }

    if ($need) {
        $mb = [math]::Round($f.size / 1MB)
        Write-Host "-> Свалям $($f.name) ($mb MB) от GitHub Releases..."
        $part = "$file.part"
        Invoke-WebRequest -Uri $f.url -OutFile $part -UseBasicParsing
        $actual = (Get-FileHash -Algorithm SHA256 -Path $part).Hash.ToLower()
        if ($actual -ne $f.sha256.ToLower()) {
            Remove-Item -Force $part
            throw "$($f.name): sha256 не съвпада ($actual) — файлът е изтрит, опитай пак"
        }
        Move-Item -Force $part $file
        Write-Host "OK $($f.name) — свален и проверен"
    } else {
        Write-Host "OK $($f.name) — вече е налице (sha256 съвпада)"
    }

    if ($To) {
        New-Item -ItemType Directory -Force -Path $To | Out-Null
        Copy-Item -Force $file (Join-Path $To $f.name)
        Write-Host "  -> $To\$($f.name)"
    } else {
        foreach ($rel in $f.targets) {
            $dir = Join-Path $Root $rel
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            Copy-Item -Force $file (Join-Path $dir $f.name)
            Write-Host "  -> $rel\$($f.name)"
        }
    }
}

Write-Host "Готово. Данните са на местата си."
