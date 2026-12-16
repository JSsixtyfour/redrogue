# Compresses nightly report folders older than -Days with Windows file compression (LZX). Every file keeps
# its path, contents and dates and opens as before, so baselines, dashboard links and replay states still
# work; zipping them would break all three. Nothing is deleted, and files already compressed are skipped.
# Called by nightly_windows.ps1 after each full run. It is safe to run alone:
#   powershell -ExecutionPolicy Bypass -File nightly_compress.ps1
param(
    [string]$Reports = (Join-Path $env:USERPROFILE 'redrogue_nightly_reports'),
    [ValidateRange(1, 3650)][int]$Days = 14
)

$ErrorActionPreference = 'Stop'
$cutoff = (Get-Date).Date.AddDays(-$Days)
$done = 0
$failed = @()

foreach ($night in Get-ChildItem -LiteralPath $Reports -Directory) {
    # The age comes from the folder's name: later edits to a report change the folder's own date.
    if ($night.Name -notmatch '^(\d{4}-\d{2}-\d{2})_') { continue }
    $date = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($Matches[1], 'yyyy-MM-dd', [cultureinfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::None, [ref]$date)) { continue }
    if ($date -ge $cutoff) { continue }
    & "$env:SystemRoot\System32\compact.exe" /c "/s:$($night.FullName)" /a /i /q /exe:lzx | Out-Null
    if ($LASTEXITCODE -eq 0) { $done++ } else { $failed += $night.Name }
}

Write-Output "Compression: $done night(s) older than $Days days are compressed."
foreach ($name in $failed) { Write-Output "Compression error: compact.exe failed on $name" }
