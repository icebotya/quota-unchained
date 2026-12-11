$ErrorActionPreference = "Continue"
$cb = Join-Path $env:APPDATA "..\npm\codebuddy.cmd"
Write-Host "== quota-unchained verify =="
Write-Host ("codebuddy CLI: " + $(if (Test-Path $cb) { "OK" } else { "MISSING" }))
if (Test-Path $cb) {
    $out = & $cb -p "reply with exactly: READY" --model hy4flash-free 2>&1 | Out-String
    Write-Host ("CLI auth: " + $(if ($out -match "READY") { "OK" } else { "FAILED -> $($out.Trim())" }))
}
$prof = Join-Path $env:USERPROFILE ".dsh\profiles\desktop"
Write-Host ("plugin: " + $(if (Test-Path "$prof\node_modules\dsh-codebuddy-cli\package.json") { "OK" } else { "MISSING" }))
$pkg = Get-Content -Raw "$prof\package.json" | ConvertFrom-Json
Write-Host ("bundle: " + $(if ($pkg.dsh.profile.bundles -contains "dsh-codebuddy-cli") { "OK" } else { "MISSING" }))
$patch = Get-Content -Raw "$prof\cordis.patch.yml"
Write-Host ("disabled providers: " + ([regex]::Matches($patch, '(?m)^  disabled: true$').Count))
Write-Host ("default: " + $(if ($patch -match "provider:\s*codebuddy-cli" -and $patch -match "model:\s*hy4flash-free") { "OK" } else { "CHECK" }))
