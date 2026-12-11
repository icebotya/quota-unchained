# QUOTA-UNCHAINED installer
# Idempotent: skips steps already done, always backs up before modifying.
param(
    [string] $Profile = "desktop",
    [string] $Model = "hy4flash-free",
    [switch] $SkipPackageInstall
)

$ErrorActionPreference = "Stop"
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"

$home = Join-Path $env:USERPROFILE ".dsh"
$prof = Join-Path $home "profiles\$Profile"
$pkgJson = Join-Path $prof "package.json"
$patchYml = Join-Path $prof "cordis.patch.yml"
$nmDir = Join-Path $prof "node_modules"

function Backup([string] $path) {
    if (Test-Path $path) { Copy-Item $path "$path.bak-$stamp" -Force }
}

function Say($msg) { Write-Host "[quota-unchained] $msg" }

if (!(Test-Path $pkgJson)) { throw "profile not found: $pkgJson" }
if (!(Test-Path "$env:APPDATA\..\LocalAppData")) { } # no-op, keeps Windows path helper quiet

# ---- 1. Install dsh-codebuddy-cli into a staging dir + junction into profile ----
$stage = Join-Path $PWD ".quota-unchained-pkgs"
if (!$SkipPackageInstall) {
    Say "installing dsh-codebuddy-cli into $stage"
    New-Item -ItemType Directory -Force $stage | Out-Null
    if (!(Test-Path (Join-Path $stage "node_modules\dsh-codebuddy-cli\package.json"))) {
        & "C:\Program Files\nodejs\npm.cmd" install --prefix $stage dsh-codebuddy-cli --no-audit --no-fund
        if ($LASTEXITCODE -ne 0) { throw "npm install failed" }
    }
}

$src = Join-Path $stage "node_modules\dsh-codebuddy-cli"
$dst = Join-Path $nmDir "dsh-codebuddy-cli"
if (!(Test-Path $src)) { throw "staged plugin missing at $src" }
if (!(Test-Path $dst)) {
    New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
    & cmd /c mklink /J $dst $src | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "junction failed for $dst" }
    Say "junction created: $dst -> $src"
} else { Say "junction already present" }

# ---- 2. Patch profile package.json (deps + bundles) ----
Backup $pkgJson
$json = Get-Content -Raw $pkgJson | ConvertFrom-Json
$deps = $json.dependencies
if ($null -eq $deps) { $deps = [ordered]@{}; $json | Add-Member -NotePropertyName dependencies -NotePropertyValue $deps }
if (!$deps.PSObject.Properties["dsh-codebuddy-cli"]) { $deps | Add-Member -NotePropertyName "dsh-codebuddy-cli" -NotePropertyValue "^0.4.15" }
$bundles = $json.dsh.profile.bundles
if ($bundles -notcontains "dsh-codebuddy-cli") { $bundles += "dsh-codebuddy-cli" }
$json | ConvertTo-Json -Depth 20 | Set-Content -Encoding UTF8 $pkgJson
Say "package.json updated (backup .bak-$stamp)"

# ---- 3. Patch cordis.patch.yml: disabled broken providers + default model ----
Backup $patchYml
$txt = Get-Content -Raw -Encoding UTF8 $patchYml
$crlf = $txt.Contains("`r`n")
$nl = if ($crlf) { "`r`n" } else { "`n" }

$disabled = @("dsh-connect-workbuddy", "provider-qoder", "our-free-model", "llm-trae")
foreach ($id in $disabled) {
    $pat = "(?m)^(  name:\s+.*)$nl(  config:)"
    $replacement = "`$1$nl  disabled: true$nl`$2"
    # targeted: only within the entry whose id equals $id
    $lines = $txt -split "`r?`n"
    for ($i = 0; $i -lt $lines.Count - 1; $i++) {
        if ($lines[$i] -eq "- id: $id" -and $lines[$i + 1] -match "^  name:" -and $lines[$i + 2] -notmatch "disabled:") {
            $arr = [System.Collections.Generic.List[string]]$lines
            $arr.Insert($i + 2, "  disabled: true")
            $lines = $arr.ToArray()
        }
    }
    $txt = ($lines -join $nl)
}

# add disabled entries that are not present as top-level entries
$haveIds = @()
foreach ($l in ($txt -split "`r?`n")) { if ($l -match "^- id:\s+(.+)$") { $haveIds += $Matches[1] } }
foreach ($pair in @(@("our-free-model", "dsh-our-free-model"), @("llm-trae", "@lament_z/dsh-trae-connect"))) {
    if ($haveIds -notcontains $pair[0]) {
        if (!$txt.EndsWith($nl)) { $txt += $nl }
        $txt += "- id: $($pair[0])$nl  name: $($pair[1])$nl  disabled: true$nl"
    }
}

# default model
$txt = [regex]::Replace($txt, '(?m)^(\s*)provider:\s+.*$', "`${1}provider: codebuddy-cli")
$txt = [regex]::Replace($txt, '(?m)^(\s*)model:\s+.*$', "`${1}model: $Model", 1)

Set-Content -Encoding UTF8 -Path $patchYml -Value $txt -NoNewline
Say "cordis.patch.yml updated (backup .bak-$stamp)"

Say "DONE. Restart DSH completely, then pick codebuddy-cli/$Model."
