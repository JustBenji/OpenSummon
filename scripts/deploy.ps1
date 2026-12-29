# OpenSummon deploy script: mirrors OpenSummon\ to WoW Forever AddOns\OpenSummon\.
param(
    [string]$TargetDir = ""
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$SourceDir = Join-Path $RepoRoot "OpenSummon"
$TocPath = Join-Path $SourceDir "OpenSummon.toc"

if ([string]::IsNullOrWhiteSpace($TargetDir)) {
    if (-not [string]::IsNullOrWhiteSpace($env:WOW_FOREVER_ADDONS)) {
        $TargetDir = Join-Path $env:WOW_FOREVER_ADDONS "OpenSummon"
    } else {
        $TargetDir = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\OpenSummon"
    }
}
$TargetDir = $TargetDir.TrimEnd('\', '/')

if (-not (Test-Path $SourceDir)) {
    throw "Source folder missing: $SourceDir"
}
if (-not (Test-Path $TocPath)) {
    throw "TOC file missing: $TocPath"
}

$AddOnsParent = Split-Path -Parent $TargetDir
if ([string]::IsNullOrWhiteSpace($AddOnsParent) -or -not (Test-Path $AddOnsParent)) {
    throw "WoW Forever AddOns folder not found: $AddOnsParent. Pass -TargetDir `"<WoW>\_forever_\Interface\AddOns\OpenSummon`" or set `$env:WOW_FOREVER_ADDONS."
}
if ((Split-Path -Leaf $TargetDir) -ne "OpenSummon") {
    throw "TargetDir must end with \OpenSummon to avoid deleting unrelated files: $TargetDir"
}

# Parse file list from .toc
$TocFiles = Get-Content $TocPath | Where-Object {
    $_ -and -not $_.TrimStart().StartsWith("#")
} | ForEach-Object { $_.Trim() }

foreach ($rel in $TocFiles) {
    $srcFile = Join-Path $SourceDir $rel
    if (-not (Test-Path $srcFile)) {
        throw "Missing TOC-listed source file: $srcFile"
    }
}

# Ensure clean target mirror (strictly inside AddOns\OpenSummon)
if (Test-Path $TargetDir) {
    Get-ChildItem -Path $TargetDir -Force | Remove-Item -Recurse -Force
} else {
    New-Item -ItemType Directory -Path $TargetDir | Out-Null
}

Copy-Item -Path (Join-Path $SourceDir "*") -Destination $TargetDir -Recurse -Force

# Verify every TOC-listed file landed
$TotalBytes = 0
$Verified = 0
foreach ($rel in $TocFiles) {
    $dstFile = Join-Path $TargetDir $rel
    if (-not (Test-Path $dstFile)) {
        throw "Deploy verification failed, missing: $dstFile"
    }
    $TotalBytes += (Get-Item $dstFile).Length
    $Verified++
}
$TotalBytes += (Get-Item (Join-Path $TargetDir "OpenSummon.toc")).Length

Write-Host "Deployed OpenSummon cleanly to: $TargetDir"
Write-Host "Verified TOC files: $Verified | Total size: $TotalBytes bytes ($([Math]::Round($TotalBytes / 1024, 1)) KB)"
