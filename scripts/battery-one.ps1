# Servidor de um teste: le o nome do teste de args[0] e as extras de um JSON.
param([Parameter(Mandatory=$true)][string]$TestName)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot
$cfg = Get-Content -LiteralPath "battery-config\$TestName.json" -Raw | ConvertFrom-Json
$extra = @{}
foreach ($p in $cfg.extra.PSObject.Properties) { $extra[$p.Name] = [string]$p.Value }
& .\battery.ps1 -Label $TestName -Extra $extra 2>&1
