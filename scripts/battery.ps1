# Bateria de A/B: textura / VRAM / memoria compartilhada.
# Cada teste: 5 min de benchmark, mesmo save, uma variavel mudada por vez.
param(
    [Parameter(Mandatory=$true)][string]$Label,
    [string]$BenchLength = 'Short',
    [hashtable]$Extra = @{}
)
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot

$base = @{
    KLBF_SHRINK_KEPT='0'; KLBF_SNAPSHOT_POOL_MB='256'; VICTORY_STAGING_REST_MS='250'
    KLBF_BUFFER_POOL='1'; KLBF_DSTORAGE_CACHE_MB='0'; VICTORY_DSTORAGE_STAGING_MB='128'
    VICTORY_MEMORY_MAP='0'; KLBF_PRIORITY='1'; VICTORY_AFFINITY='free'
    VICTORY_DSTORAGE_WORKERS='physical'; KLBF_WC_HOST_SKIP='1'; KLBF_LAZY_COMPARE_MB='64'
    KLBF_LAZY_NARROW='1'; VICTORY_CLEAN_STAMP='1'; KLBF_REFRESH_COALESCE='1'
    VICTORY_AHEAD_SEARCH='1'; KLBF_APU_ASYNC='1'; KLBF_LOD_SCALE='0.3'
    KLBF_SMALL_CULL='3'; KLBF_VEHICLE_LOD_BIAS='1'
    VICTORY_THIN='0'; KLBF_FAST_RECORD='1'   # base estavel consolidada
}
foreach ($k in $Extra.Keys) { $base[$k] = [string]$Extra[$k] }
$keys = ($base.Keys | Sort-Object | ForEach-Object { "$_=$($base[$_])" }) -join ' '
Write-Host "BATTERY=$Label LEN=$BenchLength KEYS=$keys"

& .\play.ps1 -Fsr -FsrVersion '3.1' -FrameGen -Hooks -TexTrim -Memory 'light' `
    -Bench -BenchLength $BenchLength -BenchPlayer $Label -NoPrecompile -More $base 2>&1 |
    Tee-Object -Variable out

Write-Host "BATTERY=$Label FINISHED"
