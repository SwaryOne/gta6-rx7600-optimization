# Ponte entre o backend Python e o play.ps1. Constroi o hashtable -More a partir de JSON.
param(
    [string]$Switches = '',
    [string]$OptionsFile = '',
    [string]$KlbfDir = ''
)
$ErrorActionPreference = 'Continue'
if (-not $KlbfDir) { $KlbfDir = $env:KLBF_DIR }
if (-not $KlbfDir) { $KlbfDir = (Get-Location).Path }
Set-Location $KlbfDir

$more = @{}
if ($OptionsFile -and (Test-Path -LiteralPath $OptionsFile)) {
    $cfg = Get-Content -LiteralPath $OptionsFile -Raw | ConvertFrom-Json
    foreach ($token in ([string]$cfg.options).Trim() -split '\s+') {
        if (-not $token) { continue }
        $i = $token.IndexOf('=')
        if ($i -gt 0) { $more[$token.Substring(0,$i)] = $token.Substring($i+1) }
    }
}

$params = @{ More = $more }
$tokens = @($Switches -split '\|' | Where-Object { $_ })
for ($i=0; $i -lt $tokens.Count; $i++) {
    $name = $tokens[$i].TrimStart('-')
    if ($i+1 -lt $tokens.Count -and -not $tokens[$i+1].StartsWith('-')) {
        $params[$name] = $tokens[++$i]
    } else {
        $params[$name] = [switch]$true
    }
}

& .\play.ps1 @params 2>&1
