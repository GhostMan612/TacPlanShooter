# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
param(
    [string]$Version = "4.8-stable",
    [string]$InstallDir = "C:\Godot\4.8",
    [switch]$SkipTemplates,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$baseUrl = "https://github.com/godotengine/godot/releases/download/$Version"
$editorZip = "Godot_v${Version}_win64.exe.zip"
$templatesTpz = "Godot_v${Version}_export_templates.tpz"
$sumsFile = "SHA512-SUMS.txt"
$templateFolderName = $Version -replace "-", "."
$templatesDest = Join-Path $env:APPDATA "Godot\export_templates\$templateFolderName"
$staging = Join-Path $env:TEMP "godot-install-$Version"

Write-Output "[GODOT-4.8] Version:   $Version"
Write-Output "[GODOT-4.8] Install:   $InstallDir"
Write-Output "[GODOT-4.8] Templates: $templatesDest (skip=$SkipTemplates)"
Write-Output "[GODOT-4.8] Source:    $baseUrl"

if ($DryRun) {
    Write-Output "[GODOT-4.8] DRY-RUN OK (no files downloaded or written)"
    exit 0
}

New-Item -ItemType Directory -Path $staging -Force | Out-Null
New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

function Get-ExpectedSha512([string]$sumsPath, [string]$fileName) {
    foreach ($line in Get-Content -Path $sumsPath) {
        if ($line -match '^([0-9a-fA-F]{128})\s+\*?(.+)$') {
            if ($Matches[2].Trim() -eq $fileName) {
                return $Matches[1].ToLowerInvariant()
            }
        }
    }
    throw "SHA-512 entry not found for $fileName in $sumsPath"
}

function Download-File([string]$url, [string]$dest) {
    & curl.exe -fsSL --retry 3 --connect-timeout 30 -o $dest $url
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $dest)) {
        throw "Download failed ($LASTEXITCODE): $url"
    }
}

function Download-And-Verify([string]$fileName, [string]$sumsPath) {
    $url = "$baseUrl/$fileName"
    $dest = Join-Path $staging $fileName
    $expected = Get-ExpectedSha512 $sumsPath $fileName
    if (Test-Path $dest) {
        $cached = (Get-FileHash -Path $dest -Algorithm SHA512).Hash.ToLowerInvariant()
        if ($cached -eq $expected) {
            [Console]::Out.WriteLine("[GODOT-4.8] Cached SHA-512 verified OK: $fileName")
            return $dest
        }
        Remove-Item -Path $dest -Force -ErrorAction SilentlyContinue
    }
    [Console]::Out.WriteLine("[GODOT-4.8] Downloading $fileName ...")
    Download-File $url $dest
    $actual = (Get-FileHash -Path $dest -Algorithm SHA512).Hash.ToLowerInvariant()
    if ($actual -ne $expected) {
        Remove-Item -Path $dest -Force -ErrorAction SilentlyContinue
        throw "SHA-512 mismatch for ${fileName}: expected $expected, got $actual"
    }
    [Console]::Out.WriteLine("[GODOT-4.8] SHA-512 verified OK: $fileName")
    return $dest
}

$sumsDest = Join-Path $staging $sumsFile
Write-Output "[GODOT-4.8] Downloading $sumsFile ..."
Download-File "$baseUrl/$sumsFile" $sumsDest

$editorArchive = Download-And-Verify $editorZip $sumsDest
Write-Output "[GODOT-4.8] Extracting editor + console binary to $InstallDir ..."
& tar.exe -xf $editorArchive -C $InstallDir
if ($LASTEXITCODE -ne 0) { throw "tar extract failed for $editorArchive" }

$consoleExe = Join-Path $InstallDir "Godot_v${Version}_win64_console.exe"
if (-not (Test-Path $consoleExe)) {
    throw "Expected console binary missing after extract: $consoleExe"
}
$verOut = & $consoleExe --version 2>&1
Write-Output "[GODOT-4.8] Verified binary: $consoleExe -> $verOut"

if (-not $SkipTemplates) {
    $tpzArchive = Download-And-Verify $templatesTpz $sumsDest
    $tplTemp = Join-Path $staging "tpl_extract"
    if (Test-Path $tplTemp) { Remove-Item -Path $tplTemp -Recurse -Force }
    New-Item -ItemType Directory -Path $tplTemp -Force | Out-Null
    Write-Output "[GODOT-4.8] Extracting export templates to $templatesDest ..."
    & tar.exe -xf $tpzArchive -C $tplTemp
    if ($LASTEXITCODE -ne 0) { throw "tar extract failed for $tpzArchive" }
    New-Item -ItemType Directory -Path $templatesDest -Force | Out-Null
    $innerTemplates = Join-Path $tplTemp "templates"
    if (Test-Path $innerTemplates) {
        Copy-Item -Path (Join-Path $innerTemplates "*") -Destination $templatesDest -Recurse -Force
    } else {
        Copy-Item -Path (Join-Path $tplTemp "*") -Destination $templatesDest -Recurse -Force
    }
    $tplCount = (Get-ChildItem -Path $templatesDest -File).Count
    Write-Output "[GODOT-4.8] Export templates installed: $tplCount files in $templatesDest"
}

Write-Output "[GODOT-4.8] COMPLETE"
