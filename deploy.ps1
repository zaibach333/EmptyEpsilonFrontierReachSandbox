# Copies the Frontier Reach scenario into an EmptyEpsilon install.
# Usage:  powershell -ExecutionPolicy Bypass -File deploy.ps1 [-EEPath "D:\Games\EmptyEpsilon"]
# Run it on the machine that hosts the game (the server). Clients don't need the files.
#
# Everything the game needs is in the "install" folder, laid out like EmptyEpsilon's own
# folder (scripts\ and resources\), so this just merges it into the game folder.
# It also rebuilds the shareable zip in install\ from the same files.
param(
    [string]$EEPath = "C:\Program Files (x86)\Steam\steamapps\common\EmptyEpsilon"
)
$ErrorActionPreference = "Stop"
if (-not (Test-Path (Join-Path $EEPath "scripts"))) {
    Write-Error "EmptyEpsilon scripts folder not found under $EEPath. Pass -EEPath."
}
$src = Join-Path $PSScriptRoot "install"
$files = Get-ChildItem -Path $src -Recurse -File | Where-Object { $_.Extension -ne ".zip" }

# Rebuild the zip (written to a temporary name first, so a failure keeps the old one)
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = Join-Path $src "EmptyEpsilonFrontierReachSandbox.zip"
$tmp = "$zip.tmp"
if (Test-Path $tmp) { Remove-Item $tmp -Force }
$archive = [System.IO.Compression.ZipFile]::Open($tmp, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($f in $files) {
        $name = $f.FullName.Substring($src.Length + 1).Replace("\", "/")
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $f.FullName, $name)
    }
} finally {
    $archive.Dispose()
}
Move-Item -Path $tmp -Destination $zip -Force
Write-Host "Rebuilt $zip ($($files.Count) files)"

foreach ($f in $files) {
    $rel = $f.FullName.Substring($src.Length + 1)
    $dst = Join-Path $EEPath $rel
    New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
    Copy-Item -Path $f.FullName -Destination $dst -Force
}
$lua = ($files | Where-Object { $_.Extension -eq ".lua" }).Count
$ogg = ($files | Where-Object { $_.Extension -eq ".ogg" }).Count
Write-Host "Copied $lua scripts and $ogg voice clips into $EEPath"
Write-Host "Done. Start EmptyEpsilon, choose '[Custom] Frontier Reach' in the scenario list."
