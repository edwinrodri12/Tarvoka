# Windows counterpart of tools/run_isolated_godot_qa.py for local QA only.
# Each test gets a fresh disposable profile: APPDATA (where Godot on Windows
# stores user://) and XDG_DATA_HOME both point inside TARVOKA_QA_PROFILE, so
# tests/helpers/ExternalQaProfile.gd accepts it and real saves are untouched.
# Usage: powershell -File tools\run_isolated_godot_qa_windows.ps1 -Godot <exe> [-Timeout 390] tests/test_x.gd ...
[CmdletBinding(PositionalBinding=$false)]
param(
    [Parameter(Mandatory=$true)][string]$Godot,
    [int]$Timeout = 390,
    [string]$Project = "",
    [Parameter(ValueFromRemainingArguments=$true)][string[]]$Tests
)
if (-not $Project) { $Project = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path) }
$failed = 0
# Provenance for tests that check TARVOKA_QA_SOURCE (40-char commit), like the
# Linux runners do. Uses the project's own HEAD; left as-is if already set.
$source = $env:TARVOKA_QA_SOURCE
if (-not $source) {
    try { $source = (& git -C $Project rev-parse HEAD 2>$null | Out-String).Trim() } catch { $source = "" }
}
foreach ($test in $Tests) {
    $profile = Join-Path ([IO.Path]::GetTempPath()) ("tarvoka-qa-" + [guid]::NewGuid().ToString("N"))
    $data = Join-Path $profile "data"
    New-Item -ItemType Directory -Force (Join-Path $data "Godot\app_userdata") | Out-Null
    $fwdProfile = $profile -replace '\\','/'
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Godot
    $psi.Arguments = "--headless --path `"$Project`" --script $test"
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.EnvironmentVariables["TARVOKA_QA_PROFILE"] = $fwdProfile
    $psi.EnvironmentVariables["XDG_DATA_HOME"] = "$fwdProfile/data"
    $psi.EnvironmentVariables["APPDATA"] = $data
    if ($source) { $psi.EnvironmentVariables["TARVOKA_QA_SOURCE"] = $source }
    $proc = [System.Diagnostics.Process]::Start($psi)
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit($Timeout * 1000)) {
        $proc.Kill()
        Write-Output "$test TIMEOUT after $Timeout s"
        $failed++
        continue
    }
    $lines = ($outTask.Result + "`n" + $errTask.Result) -split "`r?`n"
    $errors = $lines | Where-Object { $_ -match "SCRIPT ERROR|Assertion failed|Parse Error|check failed|QA requires|profile changed" }
    $passes = $lines | Where-Object { $_ -match "^PASS" }
    $status = if ($proc.ExitCode -eq 0 -and -not $errors) { "OK" } else { "FAIL"; $failed++ }
    Write-Output ("{0} {1} exit={2} pass_lines={3}" -f $status, $test, $proc.ExitCode, @($passes).Count)
    $errors | Select-Object -First 4 | ForEach-Object { Write-Output "    $_" }
    if ($status -eq "FAIL" -and -not $errors) { $lines | Where-Object { $_.Trim() } | Select-Object -Last 6 | ForEach-Object { Write-Output "    $_" } }
    Remove-Item -Recurse -Force $profile -ErrorAction SilentlyContinue
}
exit $failed

