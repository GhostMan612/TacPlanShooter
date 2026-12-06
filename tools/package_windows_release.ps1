# TacPlanShooter — package a Windows Desktop export into a versioned release ZIP.
#
# Input:  dist/TacPlanShooter.exe, produced by
#           godot --headless --path . --export-release "Windows Desktop" dist/TacPlanShooter.exe
#         The preset embeds the .pck (binary_format/embed_pck=true), so normally no
#         sibling .pck exists. If one does exist (a build made with embed off), it is
#         packaged alongside the .exe instead of being silently dropped.
# Output: dist/TacPlan-<version>-win64.zip
#         dist/SHA256SUMS.txt — "<hash> <name>" (ASCII), one line, for the ZIP.
#         The renamed .exe (and .pck, if any) stay in dist/ next to the ZIP.
# Usage:  powershell -File tools/package_windows_release.ps1 -Version 1.0.1
#         CI calls it with the tag version, leading 'v' stripped (see PR-P2 release.yml).
param([Parameter(Mandatory = $true)][string]$Version)

$ErrorActionPreference = "Stop"

$Version = $Version.TrimStart('v')
if ($Version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$') {
    throw "Invalid -Version '$Version' — expected SemVer like 1.0.1"
}

$toolsDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $toolsDir
$dist = Join-Path $root "dist"

$exe = Join-Path $dist "TacPlanShooter.exe"
if (-not (Test-Path $exe)) {
    throw "Missing $exe — export first: godot --headless --path . --export-release 'Windows Desktop' dist/TacPlanShooter.exe"
}
$pck = Join-Path $dist "TacPlanShooter.pck"
$hasPck = Test-Path $pck

$exeName = "TacPlan-$Version-win64.exe"
$pckName = "TacPlan-$Version-win64.pck"
$zipName = "TacPlan-$Version-win64.zip"

$renamedExe = Join-Path $dist $exeName
Move-Item -Force $exe $renamedExe
$files = @($renamedExe)
if ($hasPck) {
    $renamedPck = Join-Path $dist $pckName
    Move-Item -Force $pck $renamedPck
    $files += $renamedPck
}
else {
    Write-Output "No sibling .pck found — single-file exe (embed_pck=true); packaging exe only."
}

$zip = Join-Path $dist $zipName
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path $files -DestinationPath $zip

$exeHash = (Get-FileHash $renamedExe -Algorithm SHA256).Hash
Write-Output "$exeName $((Get-Item $renamedExe).Length) bytes SHA256=$exeHash"
if ($hasPck) {
    $pckHash = (Get-FileHash $renamedPck -Algorithm SHA256).Hash
    Write-Output "$pckName $((Get-Item $renamedPck).Length) bytes SHA256=$pckHash"
}
$zipHash = (Get-FileHash $zip -Algorithm SHA256).Hash
Write-Output "$zipName $((Get-Item $zip).Length) bytes SHA256=$zipHash"

$sums = Join-Path $dist "SHA256SUMS.txt"
"$zipHash $zipName" | Out-File -FilePath $sums -Encoding ascii
Write-Output "Wrote $sums"
